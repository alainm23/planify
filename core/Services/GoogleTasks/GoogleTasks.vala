/*
 * Copyright © 2026 Alain M. (https://github.com/alainm23/planify)
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public
 * License as published by the Free Software Foundation; either
 * version 3 of the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * General Public License for more details.
 *
 * You should have received a copy of the GNU General Public
 * License along with this program; if not, write to the
 * Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
 * Boston, MA 02110-1301 USA
 */

/*
 * Google Tasks accounts: sign-in, and a valid access token for each request. Syncing
 * tasks lists and tasks is added on top of this.
 */

public class Services.GoogleTasks : GLib.Object {
    private const string USERINFO_URL = "https://www.googleapis.com/oauth2/v2/userinfo";
    private const int64 REFRESH_MARGIN_SECONDS = 60;

    private Soup.Session session;
    private Services.GoogleTasksAuth auth;

    private Gee.HashSet<string> syncing_sources = new Gee.HashSet<string> ();

    private const int UPDATED_MIN_MARGIN_SECONDS = 60;

    private GLib.DateTime? last_server_date = null;

    private static GoogleTasks? _instance;
    public static GoogleTasks get_default () {
        if (_instance == null) {
            _instance = new GoogleTasks ();
        }

        return _instance;
    }

    public GoogleTasks () {
        session = new Soup.Session () {
            timeout = Constants.SOUP_TIMEOUT
        };
        session.user_agent = Constants.SOUP_USER_AGENT;
        auth = new Services.GoogleTasksAuth (session);
    }

    /*
     * Signs in with the browser and adds the account. Returns status 409 when the
     * account is already added.
     */
    public async HttpResponse login (GLib.Cancellable? cancellable = null) {
        var response = new HttpResponse ();
        Services.LogService.get_default ().info ("GoogleTasks", "Starting sign-in");

        try {
            var tokens = yield auth.authorize (cancellable);

            var data = new Objects.SourceGoogleTasksData ();
            apply_tokens (data, tokens);

            if (data.refresh_token == "") {
                throw new GLib.IOError.FAILED ("Google didn't return a refresh token");
            }

            yield load_user_info (data);

            if (Services.Store.instance ().source_google_tasks_exists (data.user_email)) {
                response.error_code = 409;
                response.error = _("This Google account is already added");
                return response;
            }

            var source = new Objects.Source ();
            source.id = Util.get_default ().generate_id ();
            source.source_type = SourceType.GOOGLE_TASKS;
            source.display_name = data.user_email;
            source.sync_server = true;
            source.data = data;

            Services.Store.instance ().insert_source (source);
            yield download_avatar (source);

            sync.begin (source);

            response.status = true;
            Services.LogService.get_default ().info ("GoogleTasks", "Account added");
        } catch (Error e) {
            bool cancelled = e is GLib.IOError.CANCELLED;

            if (!cancelled) {
                Services.LogService.get_default ().error ("GoogleTasks", "Sign-in failed: %s".printf (e.message));
            }

            response.error_code = cancelled ? -1 : 0;
            response.error = e.message;
        }

        return response;
    }

    public async void sync (Objects.Source source) {
        if (source.id in syncing_sources) {
            Services.LogService.get_default ().info ("GoogleTasks", "Sync already in progress, skipping");
            return;
        }

        syncing_sources.add (source.id);
        source.sync_started ();
        Services.LogService.get_default ().info ("GoogleTasks", "Starting sync");

        try {
            var data = source.google_tasks_data;
            string updated_min = data.last_updated_min;

            var new_list_ids = yield sync_tasklists (source);

            var sync_time = (last_server_date ?? new GLib.DateTime.now_utc ()).add_seconds (-UPDATED_MIN_MARGIN_SECONDS);

            foreach (Objects.Project project in Services.Store.instance ().get_projects_by_source (source.id)) {
                bool full = updated_min == "" || new_list_ids.contains (project.id);
                yield sync_tasks (source, project, full ? "" : updated_min);
            }

            data.last_updated_min = sync_time.to_utc ().format_iso8601 ();
            source.save ();

            source.sync_status = null;
            source.last_sync = new GLib.DateTime.now_local ().to_string ();
            source.sync_finished ();
            Services.LogService.get_default ().info ("GoogleTasks", "Sync completed successfully");
        } catch (Error e) {
            Services.LogService.get_default ().error ("GoogleTasks", "Sync failed: %s".printf (e.message));

            if (!(e is GLib.IOError.PERMISSION_DENIED)) {
                source.sync_status = null;
                source.sync_failed ();
            }
        }

        syncing_sources.remove (source.id);
    }

    private async Gee.HashSet<string> sync_tasklists (Objects.Source source) throws GLib.Error {
        var new_list_ids = new Gee.HashSet<string> ();
        var server_lists = new Gee.ArrayList<Json.Node> ();
        string? page_token = null;

        do {
            string url = "%s/users/@me/lists?maxResults=100".printf (Constants.GOOGLE_TASKS_API);
            if (page_token != null) {
                url += "&pageToken=%s".printf (GLib.Uri.escape_string (page_token, null, false));
            }

            var root = yield get_json (source, url);

            if (root.has_member ("items")) {
                foreach (unowned Json.Node node in root.get_array_member ("items").get_elements ()) {
                    server_lists.add (node.copy ());
                }
            }

            page_token = root.has_member ("nextPageToken") ? root.get_string_member ("nextPageToken") : null;
        } while (page_token != null);

        Services.LogService.get_default ().debug ("GoogleTasks", "Found %d task lists".printf (server_lists.size));

        var server_ids = new Gee.HashSet<string> ();
        foreach (var node in server_lists) {
            server_ids.add (node.get_object ().get_string_member ("id"));
        }

        foreach (Objects.Project local_project in Services.Store.instance ().get_projects_by_source (source.id)) {
            if (!server_ids.contains (local_project.id)) {
                Services.LogService.get_default ().info ("GoogleTasks", "Removing task list deleted on the server");
                yield Services.Store.instance ().delete_project (local_project);
            }
        }

        foreach (var node in server_lists) {
            string id = node.get_object ().get_string_member ("id");
            Objects.Project? project = Services.Store.instance ().get_project (id);

            if (project == null) {
                project = new Objects.Project.from_google_tasklist_json (node);
                project.source_id = source.id;
                Services.Store.instance ().insert_project (project);
                new_list_ids.add (id);
            } else if (project.name != node.get_object ().get_string_member ("title")) {
                project.update_from_google_tasklist_json (node);
                Services.Store.instance ().update_project (project);
            }
        }

        return new_list_ids;
    }

    private async void sync_tasks (Objects.Source source, Objects.Project project, string updated_min) throws GLib.Error {
        var server_tasks = new Gee.ArrayList<Json.Node> ();
        string? page_token = null;

        do {
            string url = "%s/lists/%s/tasks?maxResults=100&showCompleted=true&showHidden=true".printf (
                Constants.GOOGLE_TASKS_API, GLib.Uri.escape_string (project.id, null, false)
            );

            if (updated_min != "") {
                url += "&showDeleted=true&updatedMin=%s".printf (GLib.Uri.escape_string (updated_min, null, false));
            }

            if (page_token != null) {
                url += "&pageToken=%s".printf (GLib.Uri.escape_string (page_token, null, false));
            }

            var root = yield get_json (source, url);

            if (root.has_member ("items")) {
                foreach (unowned Json.Node node in root.get_array_member ("items").get_elements ()) {
                    server_tasks.add (node.copy ());
                }
            }

            page_token = root.has_member ("nextPageToken") ? root.get_string_member ("nextPageToken") : null;
        } while (page_token != null);

        Services.LogService.get_default ().debug ("GoogleTasks", "List '%s': %d tasks received".printf (project.name, server_tasks.size));

        if (server_tasks.size == 0) {
            return;
        }

        var store = Services.Store.instance ();
        var new_tasks = new Gee.ArrayList<Objects.Item> ();
        var batch_ids = new Gee.HashSet<string> ();
        int applied = 0;

        foreach (var node in server_tasks) {
            var object = node.get_object ();
            string id = object.get_string_member ("id");
            bool deleted = object.has_member ("deleted") && object.get_boolean_member ("deleted");
            Objects.Item? item = store.get_item (id);

            if (deleted) {
                if (item != null) {
                    store.delete_item (item);
                    applied++;
                }
                continue;
            }

            batch_ids.add (id);

            if (item == null) {
                new_tasks.add (new Objects.Item.from_google_task_json (node, project.id));
                applied++;
                continue;
            }

            if (item.loading) {
                continue;
            }

            string etag = object.has_member ("etag") ? object.get_string_member ("etag") : "";
            if (etag != "" && etag == item.etag) {
                continue;
            }

            applied++;

            string old_project_id = item.project_id;
            string old_section_id = item.section_id;
            string old_parent_id = item.parent_id;
            bool old_checked = item.checked;

            item.update_from_google_task_json (node, project.id);
            store.update_item (item);

            if (old_project_id != item.project_id || old_section_id != item.section_id || old_parent_id != item.parent_id) {
                if (old_project_id != item.project_id) {
                    store.clear_project_cache (old_project_id);
                    store.clear_project_cache (item.project_id);
                }

                Services.EventBus.get_default ().item_moved (item, old_project_id, old_section_id, old_parent_id);
            }

            if (old_checked != item.checked) {
                store.complete_item (item, old_checked, false);
            }
        }

        Services.LogService.get_default ().debug ("GoogleTasks", "List '%s': %d changes applied".printf (project.name, applied));

        if (applied == 0) {
            return;
        }

        apply_order (project, new_tasks);

        new_tasks.sort ((a, b) => {
            return (a.parent_id == "" ? 0 : 1) - (b.parent_id == "" ? 0 : 1);
        });

        foreach (Objects.Item item in new_tasks) {
            if (item.parent_id != "") {
                Objects.Item? parent = store.get_item (item.parent_id);
                if (parent != null) {
                    parent.add_item_if_not_exists (item);
                    continue;
                }

                Services.LogService.get_default ().warn ("GoogleTasks", "Parent task not found, adding as top-level task");
                item.parent_id = "";
            }

            project.add_item_if_not_exists (item);
        }
    }
    
    private void apply_order (Objects.Project project, Gee.ArrayList<Objects.Item> new_tasks) {
        var groups = new Gee.HashMap<string, Gee.ArrayList<Objects.Item>> ();

        var all = new Gee.ArrayList<Objects.Item> ();
        all.add_all (Services.Store.instance ().get_items_by_project (project));
        all.add_all (new_tasks);

        foreach (Objects.Item item in all) {
            if (!groups.has_key (item.parent_id)) {
                groups[item.parent_id] = new Gee.ArrayList<Objects.Item> ();
            }
            groups[item.parent_id].add (item);
        }

        foreach (var siblings in groups.values) {
            siblings.sort ((a, b) => {
                string pa = a.google_position != "" ? a.google_position : "~";
                string pb = b.google_position != "" ? b.google_position : "~";
                return strcmp (pa, pb);
            });

            for (int i = 0; i < siblings.size; i++) {
                Objects.Item item = siblings[i];
                if (item.child_order == i) {
                    continue;
                }

                item.child_order = i;
                if (!new_tasks.contains (item)) {
                    Services.Store.instance ().update_item (item);
                }
            }
        }
    }

    private async Json.Object get_json (Objects.Source source, string url) throws GLib.Error {
        return yield request (source, "GET", url);
    }

    /*
     * Authenticated request to the Google Tasks API. Retries once with a new token on 401.
     * Throws IOError.NOT_FOUND on 404. Returns an empty object when there is no body.
     */
    private async Json.Object request (Objects.Source source, string method, string url,
                                       Json.Object? body = null, bool retried = false) throws GLib.Error {
        string token = yield get_access_token (source);

        var message = new Soup.Message (method, url);
        message.request_headers.append ("Authorization", "Bearer %s".printf (token));

        if (body != null) {
            var generator = new Json.Generator ();
            var root = new Json.Node (Json.NodeType.OBJECT);
            root.set_object (body);
            generator.set_root (root);
            message.set_request_body_from_bytes ("application/json", new GLib.Bytes (generator.to_data (null).data));
        } else if (method == "POST") {
            // Google rejects a POST without Content-Length (411), and tasks.move has no body.
            message.set_request_body_from_bytes (null, new GLib.Bytes (new uint8[0]));
        }

        GLib.Bytes bytes;
        try {
            bytes = yield session.send_and_read_async (message, GLib.Priority.DEFAULT, null);
        } catch (Error e) {
            throw new GLib.IOError.NOT_CONNECTED ("Request failed: %s".printf (e.message));
        }

        string? date_header = message.response_headers.get_one ("Date");
        if (date_header != null) {
            var server_date = Soup.date_time_new_from_http_string (date_header);
            if (server_date != null) {
                last_server_date = server_date;
            }
        }

        if (message.status_code == 401 && !retried) {
            source.google_tasks_data.expires_at = 0;
            return yield request (source, method, url, body, true);
        }

        if (message.status_code == 404) {
            throw new GLib.IOError.NOT_FOUND ("HTTP 404");
        }

        if (message.status_code < 200 || message.status_code >= 300) {
            throw new GLib.IOError.FAILED ("HTTP %u".printf (message.status_code));
        }

        if (bytes.get_size () == 0) {
            return new Json.Object ();
        }

        var parser = new Json.Parser ();
        parser.load_from_data ((string) bytes.get_data (), (ssize_t) bytes.get_size ());
        return parser.get_root ().get_object ();
    }

    public async HttpResponse add_task (Objects.Item item) {
        var response = new HttpResponse ();

        string url = "%s/lists/%s/tasks".printf (Constants.GOOGLE_TASKS_API, escape (item.project_id));
        if (item.parent_id != "") {
            url += "?parent=%s".printf (escape (item.parent_id));
        }

        try {
            var task = yield request (item.project.source, "POST", url, build_task_body (item, true));
            item.id = task.get_string_member ("id");
            apply_server_task (item, task);
            response.status = true;
        } catch (Error e) {
            set_error (response, "add task", e);
        }

        return response;
    }

    // PATCH with title, notes and status. The due date is only sent when it changed, so a
    // time set in Google's apps (which the API doesn't expose) isn't dropped.
    public async HttpResponse update_task (Objects.Item item) {
        var response = new HttpResponse ();

        string url = "%s/lists/%s/tasks/%s".printf (Constants.GOOGLE_TASKS_API, escape (item.project_id), escape (item.id));

        try {
            var task = yield request (item.project.source, "PATCH", url, build_task_body (item, false));
            apply_server_task (item, task);
            response.status = true;
        } catch (Error e) {
            set_error (response, "update task", e);
        }

        return response;
    }

    /*
     * Moves a task with tasks.move: under a new parent (empty for top level), after a sibling
     * (empty for first), and optionally to another list of the same account.
     */
    public async HttpResponse move_task (Objects.Item item, string from_list_id, string parent_id,
                                         string previous_id, string to_list_id = "") {
        var response = new HttpResponse ();

        var query = new Gee.ArrayList<string> ();
        if (parent_id != "") {
            query.add ("parent=%s".printf (escape (parent_id)));
        }

        if (previous_id != "") {
            query.add ("previous=%s".printf (escape (previous_id)));
        }

        if (to_list_id != "") {
            query.add ("destinationTasklist=%s".printf (escape (to_list_id)));
        }

        string url = "%s/lists/%s/tasks/%s/move".printf (Constants.GOOGLE_TASKS_API, escape (from_list_id), escape (item.id));
        if (query.size > 0) {
            url += "?" + string.joinv ("&", query.to_array ());
        }

        try {
            var task = yield request (item.project.source, "POST", url);

            if (task.has_member ("id") && task.get_string_member ("id") != item.id) {
                Services.LogService.get_default ().warn ("GoogleTasks", "The task id changed after a move");
            }

            apply_server_task (item, task);
            response.status = true;
        } catch (Error e) {
            set_error (response, "move task", e);
        }

        return response;
    }

    public async HttpResponse add_list (Objects.Project project) {
        var response = new HttpResponse ();

        var body = new Json.Object ();
        body.set_string_member ("title", project.name);

        try {
            var list = yield request (project.source, "POST", "%s/users/@me/lists".printf (Constants.GOOGLE_TASKS_API), body);
            project.id = list.get_string_member ("id");
            response.status = true;
        } catch (Error e) {
            set_error (response, "add task list", e);
        }

        return response;
    }

    public async HttpResponse update_list (Objects.Project project) {
        var response = new HttpResponse ();

        var body = new Json.Object ();
        body.set_string_member ("title", project.name);

        string url = "%s/users/@me/lists/%s".printf (Constants.GOOGLE_TASKS_API, escape (project.id));

        try {
            yield request (project.source, "PATCH", url, body);
            response.status = true;
        } catch (Error e) {
            set_error (response, "update task list", e);
        }

        return response;
    }

    public async HttpResponse delete_list (Objects.Project project) {
        var response = new HttpResponse ();

        string url = "%s/users/@me/lists/%s".printf (Constants.GOOGLE_TASKS_API, escape (project.id));

        try {
            yield request (project.source, "DELETE", url);
            response.status = true;
        } catch (Error e) {
            if (e is GLib.IOError.NOT_FOUND) {
                response.status = true;
            } else {
                set_error (response, "delete task list", e);

                if (!(e is GLib.IOError.NOT_CONNECTED)) {
                    response.error = _("Google didn't delete this list. The default list can't be deleted.");
                }
            }
        }

        return response;
    }

    public async HttpResponse delete_task (Objects.Item item) {
        var response = new HttpResponse ();

        string url = "%s/lists/%s/tasks/%s".printf (Constants.GOOGLE_TASKS_API, escape (item.project_id), escape (item.id));

        try {
            yield request (item.project.source, "DELETE", url);
            response.status = true;
        } catch (Error e) {
            if (e is GLib.IOError.NOT_FOUND) {
                // Already gone on the server.
                response.status = true;
            } else {
                set_error (response, "delete task", e);
            }
        }

        return response;
    }

    private Json.Object build_task_body (Objects.Item item, bool is_new) {
        var body = new Json.Object ();
        body.set_string_member ("title", item.content);
        body.set_string_member ("notes", item.description);

        if (item.checked) {
            body.set_string_member ("status", "completed");
        } else {
            body.set_string_member ("status", "needsAction");
            body.set_null_member ("completed");
        }

        string due = item.has_due ? item.due.date.substring (0, 10) : "";
        if (is_new || due != item.google_due) {
            if (due != "") {
                body.set_string_member ("due", "%sT00:00:00.000Z".printf (due));
            } else {
                body.set_null_member ("due");
            }
        }

        return body;
    }

    // Keeps the server's id-independent fields (etag, position, due) without touching
    // what the user edited locally.
    private void apply_server_task (Objects.Item item, Json.Object task) {
        var node = new Json.Node (Json.NodeType.OBJECT);
        node.set_object (task);
        item.update_google_extra_data (node);
    }

    private void set_error (HttpResponse response, string action, Error e) {
        Services.LogService.get_default ().error ("GoogleTasks", "Failed to %s: %s".printf (action, e.message));
        bool offline = e is GLib.IOError.NOT_CONNECTED;
        response.error_code = offline ? 0 : 400;
        response.error = offline ? _("No connection. Check your network and try again.") : e.message;
    }

    private static string escape (string value) {
        return GLib.Uri.escape_string (value, null, false);
    }

    /*
     * The access token for a request, refreshed first when it's about to expire. When
     * the refresh token is no longer valid, the account is marked as needing to sign in
     * again and IOError.PERMISSION_DENIED is thrown.
     */
    public async string get_access_token (Objects.Source source) throws GLib.Error {
        var data = source.google_tasks_data;
        int64 now = GLib.get_real_time () / GLib.TimeSpan.SECOND;

        if (data.access_token != "" && data.expires_at - REFRESH_MARGIN_SECONDS > now) {
            return data.access_token;
        }

        try {
            var tokens = yield auth.refresh (data.refresh_token);
            apply_tokens (data, tokens);
            source.save ();
            return data.access_token;
        } catch (Error e) {
            if (e is GLib.IOError.PERMISSION_DENIED) {
                Services.LogService.get_default ().warn ("GoogleTasks", "Sign-in expired, re-login required");
                source.sync_status = new SyncStatus (
                    SyncErrorType.AUTH_EXPIRED,
                    _("Authentication Expired"),
                    _("Your Google session has expired. Please remove and re-add your account in Preferences.")
                );
                source.sync_failed (source.sync_status);
            }

            throw e;
        }
    }

    public async bool download_avatar (Objects.Source source) {
        var data = source.google_tasks_data;
        if (data == null || data.user_avatar == "" || source.avatar_path == "") {
            return false;
        }

        string url = data.user_avatar;
        int size_index = url.last_index_of ("=s");
        if (size_index > 0) {
            url = url.substring (0, size_index) + "=s256-c";
        }

        try {
            var message = new Soup.Message ("GET", url);
            var bytes = yield session.send_and_read_async (message, GLib.Priority.DEFAULT, null);

            if (message.status_code != 200) {
                Services.LogService.get_default ().warn ("GoogleTasks", "Could not download avatar: HTTP %u".printf (message.status_code));
                return false;
            }

            var file = GLib.File.new_for_path (Util.get_default ().get_avatar_path (source.avatar_path));
            var parent = file.get_parent ();
            if (parent != null && !parent.query_exists ()) {
                parent.make_directory_with_parents ();
            }

            string? etag;
            yield file.replace_contents_bytes_async (bytes, null, false, GLib.FileCreateFlags.REPLACE_DESTINATION, null, out etag);
            return true;
        } catch (Error e) {
            Services.LogService.get_default ().warn ("GoogleTasks", "Could not download avatar: %s".printf (e.message));
            return false;
        }
    }

    // Stores the tokens of a token response. A refresh response has no refresh token,
    // so the one already stored is kept.
    private void apply_tokens (Objects.SourceGoogleTasksData data, Json.Object tokens) {
        data.access_token = tokens.get_string_member ("access_token");

        if (tokens.has_member ("refresh_token")) {
            data.refresh_token = tokens.get_string_member ("refresh_token");
        }

        int64 expires_in = tokens.has_member ("expires_in") ? tokens.get_int_member ("expires_in") : 3600;
        data.expires_at = GLib.get_real_time () / GLib.TimeSpan.SECOND + expires_in;
    }

    private async void load_user_info (Objects.SourceGoogleTasksData data) throws GLib.Error {
        var message = new Soup.Message ("GET", USERINFO_URL);
        message.request_headers.append ("Authorization", "Bearer %s".printf (data.access_token));

        var stream = yield session.send_and_read_async (message, GLib.Priority.HIGH, null);
        if (message.status_code != 200) {
            throw new GLib.IOError.FAILED ("Could not read the Google account: HTTP %u".printf (message.status_code));
        }

        var parser = new Json.Parser ();
        parser.load_from_data ((string) stream.get_data (), (ssize_t) stream.get_size ());
        var user = parser.get_root ().get_object ();

        data.user_id = user.has_member ("id") ? user.get_string_member ("id") : "";
        data.user_email = user.has_member ("email") ? user.get_string_member ("email") : "";
        data.user_name = user.has_member ("name") ? user.get_string_member ("name") : data.user_email;
        data.user_avatar = user.has_member ("picture") ? user.get_string_member ("picture") : "";
    }
}
