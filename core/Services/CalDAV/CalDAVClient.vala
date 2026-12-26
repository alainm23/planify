/*
 * Copyright © 2025 Alain M. (https://github.com/alainm23/planify)
 * Copyright © 2025 byquanton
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
 *
 * Authored by: byquanton
 */


public class Services.CalDAV.CalDAVClient : Services.CalDAV.WebDAVClient {

    public CalDAVClient (Soup.Session session, string base_url, string username, string password, bool ignore_ssl = false, GLib.TlsCertificate? client_certificate = null) {
        base (session, base_url, username, password, ignore_ssl, client_certificate);
    }

    /*
     * Offline support for tasks and sections
     *
     * When the server can't be reached, a task write is applied locally and remembered
     * in the Queue table (one row per task and kind), then sent at the start of the next
     * sync, before reading the server. Rows don't store the request body: the task is
     * uploaded with its state at that moment, so several offline edits become one PUT.
     *   - caldav_put: create or update the task (also completes it and changes its
     *     section or parent, which are part of the VTODO).
     *   - caldav_move: move the resource to the task's current calendar. args keeps the
     *     url it had on the server.
     *   - caldav_delete: delete the resource. args keeps its url, as the task is gone.
     * Sections are VTODOs too, with their own kinds:
     *   - caldav_section_put: create or update the section.
     *   - caldav_section_delete: delete the section. Its tasks get their own
     *     caldav_delete rows, queued before it.
     * Section uploads are sent before the rest, so a task created offline in a section
     * created offline never points at a section the server doesn't have yet.
     * Calendars (projects) have their own kinds too:
     *   - caldav_project_put: create the calendar (args has "create") or update its name
     *     and color. The url is chosen by Planify, so a calendar created offline already
     *     has it and its tasks can be built on it.
     *   - caldav_project_delete: delete the calendar. args keeps its url.
     * Calendar uploads are sent first of all, then sections, then the rest.
     * On a conflict (412) the server version wins.
     */

    private const string PENDING_PUT = "caldav_put";
    private const string PENDING_MOVE = "caldav_move";
    private const string PENDING_DELETE = "caldav_delete";
    private const string PENDING_SECTION_PUT = "caldav_section_put";
    private const string PENDING_SECTION_DELETE = "caldav_section_delete";
    private const string PENDING_PROJECT_PUT = "caldav_project_put";
    private const string PENDING_PROJECT_DELETE = "caldav_project_delete";

    private Gee.HashSet<string> pending_project_ids = new Gee.HashSet<string> ();
    private Gee.HashSet<string> pending_deleted_project_urls = new Gee.HashSet<string> ();

    private Gee.HashSet<string> pending_item_ids = new Gee.HashSet<string> ();
    private Gee.HashSet<string> pending_deleted_ids = new Gee.HashSet<string> ();

    // Account sync visits the lists in sequence. One conflicting UID must not
    // prevent us from reaching the list that may report its removal.
    private Gee.HashSet<string> uid_conflicts = new Gee.HashSet<string> ();

    internal SyncStatus? uid_conflict_status () {
        if (uid_conflicts.is_empty) {
            return null;
        }
        return new SyncStatus (
            SyncErrorType.SERVER_ERROR,
            _("Task ID conflict"),
            _("Some tasks share an identifier with another task. Planify kept the existing tasks and will retry on the next sync.")
        );
    }

    private void defer_conflict (Objects.Project project) {
        if (uid_conflicts.add (project.id)) {
            Services.LogService.get_default ().warn ("CalDAV", "Deferring tasks with conflicting UIDs");
        }
    }

    private Gee.HashSet<string> pending_section_ids = new Gee.HashSet<string> ();
    private Gee.HashSet<string> pending_deleted_section_ids = new Gee.HashSet<string> ();

    private static bool is_pending_kind (string query) {
        return query == PENDING_PUT || query == PENDING_MOVE || query == PENDING_DELETE ||
               query == PENDING_SECTION_PUT || query == PENDING_SECTION_DELETE ||
               query == PENDING_PROJECT_PUT || query == PENDING_PROJECT_DELETE;
    }

    private static string project_put_uuid (Objects.Project project) {
        return "%s-%s".printf (PENDING_PROJECT_PUT, project.id);
    }

    private bool is_project_create_pending (Objects.Project project) {
        foreach (Objects.Queue q in Services.Database.get_default ().get_all_queue (project.source_id)) {
            if (q.uuid == project_put_uuid (project)) {
                return Utils.JsonUtils.get_bool (q.args, "create");
            }
        }

        return false;
    }

    private void queue_project_put (Objects.Project project, bool create) {
        var queue = new Objects.Queue ();
        queue.uuid = project_put_uuid (project);
        queue.object_id = project.id;
        queue.query = PENDING_PROJECT_PUT;
        queue.args = "{\"create\": %s}".printf (create.to_string ());
        queue.source_id = project.source_id;

        Services.Database.get_default ().insert_queue (queue);
        pending_project_ids.add (project.id);
        Services.LogService.get_default ().info ("CalDAV", "Offline, %s kept for later: '%s'".printf (PENDING_PROJECT_PUT, project.name));
    }

    private void forget_project_put (Objects.Project project) {
        Services.Database.get_default ().remove_queue (project_put_uuid (project));
        pending_project_ids.remove (project.id);
    }

    public static bool is_offline_error (GLib.Error e) {
        if (e is GLib.IOError.NOT_CONNECTED) {
            return true;
        }

        // Server temporarily down (proxy error, maintenance mode, gateway timeout).
        return "HTTP 502" in e.message || "HTTP 503" in e.message || "HTTP 504" in e.message;
    }

    /*
     * Fills the error of a failed request. When the server can't be reached, the code
     * of the GLib error (e.g. 45 for NOT_CONNECTED) is not an HTTP code, so it isn't
     * shown, and the message says what happened.
     */
    private void set_request_error (HttpResponse response, GLib.Error e) {
        if (is_offline_error (e)) {
            response.offline = true;
            response.error_code = 0;
            response.error = _("Couldn't reach the server. Check your connection and try again.") + "\n\n" + e.message;
        } else {
            response.error_code = e.code;
            response.error = e.message;
        }
    }

    private void add_pending_row (string kind, string object_id, string source_id, string label, string args) {
        var queue = new Objects.Queue ();
        queue.uuid = "%s-%s".printf (kind, object_id);
        queue.object_id = object_id;
        queue.query = kind;
        queue.args = args;
        queue.source_id = source_id;

        Services.Database.get_default ().insert_queue (queue);
        Services.LogService.get_default ().info ("CalDAV", "Offline, %s kept for later: '%s'".printf (kind, label));
    }

    private void add_pending (string kind, Objects.Item item, string args = "") {
        add_pending_row (kind, item.id, item.project.source_id, item.content, args);
    }

    private void queue_section_put (Objects.Section section) {
        add_pending_row (PENDING_SECTION_PUT, section.id, section.project.source_id, section.name, "");
        pending_section_ids.add (section.id);
    }

    private void forget_pending_section (Objects.Section section) {
        Services.Database.get_default ().remove_queue ("%s-%s".printf (PENDING_SECTION_PUT, section.id));
        pending_section_ids.remove (section.id);
    }

    private void queue_section_delete (Objects.Section section) {
        forget_pending_section (section);

        if (section.ical_url == "") {
            return;
        }

        add_pending_row (PENDING_SECTION_DELETE, section.id, section.project.source_id, section.name,
                         Util.generate_extra_data (section.ical_url, "", ""));
        pending_deleted_section_ids.add (section.id);
    }

    private void queue_put (Objects.Item item) {
        add_pending (PENDING_PUT, item);
        pending_item_ids.add (item.id);
    }

    private void queue_move (Objects.Item item) {
        if (item.ical_url == "") {
            // Never uploaded: the pending PUT creates it in its current calendar.
            queue_put (item);
            return;
        }

        add_pending (PENDING_MOVE, item, Util.generate_extra_data (item.ical_url, "", ""));
        pending_item_ids.add (item.id);
    }

    private void forget_pending (Objects.Item item) {
        Services.Database.get_default ().remove_queue ("%s-%s".printf (PENDING_PUT, item.id));
        Services.Database.get_default ().remove_queue ("%s-%s".printf (PENDING_MOVE, item.id));
        pending_item_ids.remove (item.id);
    }

    private void queue_delete (Objects.Item item) {
        // Whatever was pending for this task doesn't matter any more.
        forget_pending (item);

        if (item.ical_url == "") {
            // Created offline and never uploaded: nothing to delete on the server.
            return;
        }

        add_pending (PENDING_DELETE, item, Util.generate_extra_data (item.ical_url, "", ""));
        pending_deleted_ids.add (item.id);
    }

    private void reload_pending (Objects.Source source) {
        pending_item_ids.clear ();
        pending_deleted_ids.clear ();
        pending_section_ids.clear ();
        pending_deleted_section_ids.clear ();
        pending_project_ids.clear ();
        pending_deleted_project_urls.clear ();

        foreach (Objects.Queue q in Services.Database.get_default ().get_all_queue (source.id)) {
            if (q.query == PENDING_PROJECT_PUT) {
                pending_project_ids.add (q.object_id);
            } else if (q.query == PENDING_PROJECT_DELETE) {
                pending_deleted_project_urls.add (Utils.JsonUtils.get_string (q.args, "ical_url"));
            }

            if (q.query == PENDING_PUT || q.query == PENDING_MOVE) {
                pending_item_ids.add (q.object_id);
            } else if (q.query == PENDING_DELETE) {
                pending_deleted_ids.add (q.object_id);
            } else if (q.query == PENDING_SECTION_PUT) {
                pending_section_ids.add (q.object_id);
            } else if (q.query == PENDING_SECTION_DELETE) {
                pending_deleted_section_ids.add (q.object_id);
            }
        }
    }

    /*
     * Sends the writes kept while offline, in order. Stops at the first one the server
     * can't take yet (still offline); the rest waits for the next sync.
     */
    public async void flush_pending (Objects.Source source) {
        reload_pending (source);

        var project_puts = new Gee.ArrayList<Objects.Queue> ();
        var section_puts = new Gee.ArrayList<Objects.Queue> ();
        var others = new Gee.ArrayList<Objects.Queue> ();
        foreach (Objects.Queue q in Services.Database.get_default ().get_all_queue (source.id)) {
            if (q.query == PENDING_PROJECT_PUT) {
                project_puts.add (q);
            } else if (q.query == PENDING_SECTION_PUT) {
                section_puts.add (q);
            } else if (is_pending_kind (q.query)) {
                others.add (q);
            }
        }

        var pending = new Gee.ArrayList<Objects.Queue> ();
        pending.add_all (project_puts);
        pending.add_all (section_puts);
        pending.add_all (others);

        if (pending.size <= 0) {
            return;
        }

        Services.LogService.get_default ().info ("CalDAV", "Sending %d changes made offline".printf (pending.size));

        foreach (Objects.Queue q in pending) {
            bool sent = yield flush_pending_row (q);
            if (!sent) {
                Services.LogService.get_default ().warn ("CalDAV", "Keeping pending changes for the next sync");
                break;
            }

            Services.Database.get_default ().remove_queue (q.uuid);
        }

        reload_pending (source);
    }

    private async bool flush_pending_section (Objects.Queue q) {
        Objects.Section? section = Services.Store.instance ().get_section (q.object_id);
        if (section == null || section.project == null || section.project.is_deck) {
            return true;
        }

        HttpResponse response = yield put_section (section, true, false);

        if (response.offline) {
            return false;
        }

        if (response.status) {
            Services.Store.instance ().update_section (section);
        } else if (response.error_code == 412) {
            Services.LogService.get_default ().warn ("CalDAV", "Conflict for section '%s', keeping the server version".printf (section.name));
            Services.EventBus.get_default ().send_conflict_toast (section.project.source);
        } else {
            Services.LogService.get_default ().warn ("CalDAV", "Offline section upload failed for '%s', dropping it: %s".printf (section.name, response.error));
        }

        return true;
    }

    private async bool flush_pending_project (Objects.Queue q) {
        Objects.Project? project = Services.Store.instance ().get_project (q.object_id);
        if (project == null || project.is_deck) {
            return true;
        }

        HttpResponse response;
        if (Utils.JsonUtils.get_bool (q.args, "create")) {
            response = yield mkcol_project (project);
        } else {
            response = yield proppatch_project (project);
        }

        if (response.offline) {
            return false;
        }

        if (response.status) {
            Services.Store.instance ().update_project (project);
        } else {
            Services.LogService.get_default ().warn ("CalDAV", "Offline calendar upload failed for '%s', dropping it: %s".printf (project.name, response.error));
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
        }

        return true;
    }

    // Returns false only when the server is still unreachable, so the row is kept.
    private async bool flush_pending_row (Objects.Queue q) {
        if (q.query == PENDING_SECTION_PUT) {
            return yield flush_pending_section (q);
        }

        if (q.query == PENDING_PROJECT_PUT) {
            return yield flush_pending_project (q);
        }

        if (q.query == PENDING_DELETE || q.query == PENDING_SECTION_DELETE || q.query == PENDING_PROJECT_DELETE) {
            string url = Utils.JsonUtils.get_string (q.args, "ical_url");
            try {
                yield send_request ("DELETE", url, "", null, null, null,
                                    { Soup.Status.NO_CONTENT, Soup.Status.OK, Soup.Status.MULTI_STATUS,
                                      Soup.Status.NOT_FOUND });
            } catch (Error e) {
                if (is_offline_error (e)) {
                    return false;
                }

                Services.LogService.get_default ().warn ("CalDAV", "Offline delete failed, dropping it: %s".printf (e.message));
            }

            return true;
        }

        Objects.Item? item = Services.Store.instance ().get_item (q.object_id);
        if (item == null || item.project == null || item.project.is_deck) {
            // Deleted or moved out of CalDAV meanwhile: nothing to send.
            return true;
        }

        HttpResponse response;
        if (q.query == PENDING_MOVE) {
            // Already moved by a later write, or moved back to the calendar it is in.
            string destination = GLib.Path.build_path ("/", item.project.calendar_url, "%s.ics".printf (item.id));
            if (item.ical_url != Utils.JsonUtils.get_string (q.args, "ical_url") || item.ical_url == destination) {
                return true;
            }

            response = yield move_item_internal (item, item.project, false);
        } else {
            response = yield put_item (item, true, false);
        }

        if (response.offline || response.keep_pending) {
            return false;
        }

        if (response.status) {
            // Keep the new url and etag from the server.
            Services.Store.instance ().update_item (item);
        } else if (response.error_code == 412) {
            // Changed on another device too: the server version wins on the next read.
            Services.LogService.get_default ().warn ("CalDAV", "Conflict for '%s', keeping the server version".printf (item.content));
            Services.EventBus.get_default ().send_conflict_toast (item.project.source);
        } else {
            Services.LogService.get_default ().warn ("CalDAV", "Offline %s failed for '%s', dropping it: %s".printf (q.query, item.content, response.error));
        }

        return true;
    }


    public async string? get_principal_url (GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().info ("CalDAV", "Fetching principal URL");
        var xml = """<?xml version="1.0" encoding="utf-8"?>
                        <propfind xmlns="DAV:">
                            <prop>
                                <current-user-principal/>
                            </prop>
                        </propfind>
        """;

        var multi_status = yield propfind ("", xml, "0", cancellable);

        foreach (var response in multi_status.responses ()) {
            var link = response.get_prop ("current-user-principal")?.get_child ("href")?.get_text ();
            if (link != null) {
                return get_absolute_url (link);
            }
        }

        return null;
    }

    public async string? get_calendar_home (string principal_url, GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().info ("CalDAV", "Fetching calendar home");
        var xml = """<?xml version="1.0" encoding="utf-8"?>
                        <propfind xmlns="DAV:" xmlns:cal="urn:ietf:params:xml:ns:caldav">
                            <prop>
                                <cal:calendar-home-set/>
                            </prop>
                        </propfind>
        """;


        var multi_status = yield propfind (principal_url, xml, "0", cancellable);

        foreach (var response in multi_status.responses ()) {
            var link = response.get_prop ("calendar-home-set")?.get_child ("href")?.get_text ();
            if (link != null) {
                return get_absolute_url (link);
            }
        }
        return null;
    }


    public async void update_userdata (string principal_url, Objects.Source source, GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().info ("CalDAV", "Updating user data");
        var xml = """<?xml version="1.0" encoding="utf-8"?>
                    <d:propfind xmlns:d="DAV:" xmlns:s="http://sabredav.org/ns">
                        <d:prop>
                            <d:displayname/>
                            <s:email-address/>
                        </d:prop>
                    </d:propfind>
        """;

        var multi_status = yield propfind (principal_url, xml, "0", cancellable);

        foreach (var response in multi_status.responses ()) {
            var name = response.get_prop ("displayname")?.get_text ();
            if (name != null) {
                source.caldav_data.user_displayname = name;
            }

            var email = response.get_prop ("email-address")?.get_text ();
            if (email != null) {
                source.caldav_data.user_email = email;
            }
        }

        if (source.caldav_data.user_email != null && source.caldav_data.user_email != "") {
            source.display_name = source.caldav_data.user_email;
            return;
        }

        if (source.caldav_data.user_displayname != null && source.caldav_data.user_displayname != "") {
            source.display_name = source.caldav_data.user_displayname;
            return;
        }

        source.display_name = _ ("CalDAV");
    }

    public async Gee.ArrayList<Objects.Project> fetch_project_list (Objects.Source source, GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().info ("CalDAV", "Fetching project list");
        uid_conflicts.clear ();
        var xml = """<?xml version='1.0' encoding='utf-8'?>
                    <d:propfind xmlns:d="DAV:" xmlns:ical="http://apple.com/ns/ical/" xmlns:cal="urn:ietf:params:xml:ns:caldav">
                        <d:prop>
                            <d:resourcetype />
                            <d:displayname />
                            <d:sync-token />
                            <ical:calendar-color />
                            <cal:supported-calendar-component-set />
                        </d:prop>
                    </d:propfind>
        """;


        var multi_status = yield propfind (source.caldav_data.calendar_home_url, xml, "1", cancellable);

        Gee.ArrayList<Objects.Project> projects = new Gee.ArrayList<Objects.Project> ();

        foreach (var response in multi_status.responses ()) {
            string? href = response.href;

            if (is_vtodo_calendar (response)) {
                var project = new Objects.Project.from_response (response, get_absolute_url (href));
                project.source_id = source.id;

                // Deck boards are handled by DeckClient, never via CalDAV
                if (project.is_deck) {
                    continue;
                }

                projects.add (project);
            }
        }

        return projects;
    }


    public async void sync (Objects.Source source, GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().info ("CalDAV", "Syncing project list");
        uid_conflicts.clear ();
        var xml = """<?xml version='1.0' encoding='utf-8'?>
                    <d:propfind xmlns:d="DAV:" xmlns:ical="http://apple.com/ns/ical/" xmlns:cal="urn:ietf:params:xml:ns:caldav" xmlns:nc="http://nextcloud.com/ns">
                        <d:prop>
                            <d:resourcetype />
                            <d:displayname />
                            <d:sync-token />
                            <ical:calendar-color />
                            <cal:supported-calendar-component-set />
                            <nc:deleted-at/>
                        </d:prop>
                    </d:propfind>
        """;

        var multi_status = yield propfind (source.caldav_data.calendar_home_url, xml, "1", cancellable);
        var responses = multi_status.responses ();

        // Delete CalDAV Generic
        var server_urls = new Gee.HashSet<string> ();
        foreach (var response in responses) {
            if (response.href != null) {
                server_urls.add (get_absolute_url (response.href));
            }
        }

        var local_projects = Services.Store.instance ().get_projects_by_source (source.id);
        foreach (Objects.Project local_project in local_projects) {
            // Deck projects are managed by DeckClient, never delete them here
            if (local_project.is_deck) {
                continue;
            }

            if (local_project.id in pending_project_ids) {
                continue;
            }

            if (!server_urls.contains (local_project.calendar_url)) {
                yield Services.Store.instance ().delete_project (local_project);
            }
        }

        foreach (var response in responses) {
            string? href = response.href;

            // Nextcloud marks Calendars in the Trash Bin with "deleted-calendar"
            bool is_deleted = response.get_prop ("resourcetype")?.get_child ("deleted-calendar") != null;

            if (is_deleted) {
                Services.LogService.get_default ().info ("CalDAV", "Removing project locally marked as deleted on the server");
                Objects.Project ? project = Services.Store.instance ().get_project_via_url (get_absolute_url (href));
                if (project != null) {
                    yield Services.Store.instance ().delete_project (project);
                }

                continue;
            }

            if (is_vtodo_calendar (response) && href != null && response.get_prop ("displayname") != null) {
                var project_url = get_absolute_url (href);

                if (project_url in pending_deleted_project_urls) {
                    continue;
                }

                // Deck boards are always handled by DeckClient, skip in CalDAV
                if ("deck--board" in project_url.down ()) {
                    Objects.Project ? deck_project = Services.Store.instance ().get_project_via_url (project_url);
                    if (deck_project != null) {
                        yield Services.Store.instance ().delete_project (deck_project);
                    }
                    continue;
                }

                Objects.Project ? project = Services.Store.instance ().get_project_via_url (project_url);

                if (project == null) {
                    Services.LogService.get_default ().info ("CalDAV", "Discovered new project, fetching items");
                    project = new Objects.Project.from_response (response, project_url);
                    project.source_id = source.id;

                    Services.Store.instance ().insert_project (project);
                    yield fetch_items_for_project (project, cancellable);
                } else if (!(project.id in pending_project_ids)) {
                    project.update_from_response (response, false);
                    Services.Store.instance ().update_project (project);
                }
            }
        }
    }

    private async void fetch_project_details (Objects.Project project, GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().debug ("CalDAV", "Fetching project details");
        var xml = """<?xml version='1.0' encoding='utf-8'?>
                    <d:propfind xmlns:d="DAV:" xmlns:ical="http://apple.com/ns/ical/" xmlns:cal="urn:ietf:params:xml:ns:caldav">
                        <d:prop>
                            <d:resourcetype />
                            <d:displayname />
                            <d:sync-token />
                            <ical:calendar-color />
                            <cal:supported-calendar-component-set />
                        </d:prop>
                    </d:propfind>
        """;

        var multi_status = yield propfind (project.calendar_url, xml, "1", cancellable);

        foreach (var response in multi_status.responses ()) {
            if (is_vtodo_calendar (response)) {
                project.update_from_response (response, false);
                Services.Store.instance ().update_project (project);
                return;
            }
        }
    }

    public delegate void ProgressCallback (int current, int total, string message);

    public async void fetch_items_for_project (Objects.Project project, GLib.Cancellable cancellable, owned ProgressCallback? progress_callback = null) throws GLib.Error {
        Services.LogService.get_default ().info ("CalDAV", "Fetching items for project");

        var xml = """<?xml version="1.0" encoding="utf-8"?>
        <cal:calendar-query xmlns:d="DAV:" xmlns:cal="urn:ietf:params:xml:ns:caldav">
            <d:prop>
                <d:getetag/>
                <d:displayname/>
                <d:owner/>
                <d:sync-token/>
                <d:current-user-privilege-set/>
                <d:resourcetype/>
                <cal:calendar-data/>
            </d:prop>
            <cal:filter>
                <cal:comp-filter name="VCALENDAR">
                    <cal:comp-filter name="VTODO">
                    </cal:comp-filter>
                </cal:comp-filter>
            </cal:filter>
        </cal:calendar-query>
        """;

        var multi_status = yield report (project.calendar_url, xml, "1", cancellable);
        yield apply_item_report (project, multi_status, (owned) progress_callback);
    }

    protected async void apply_item_report (Objects.Project project, WebDAVMultiStatus multi_status,
                                            owned ProgressCallback? progress_callback = null) {
        uid_conflicts.remove (project.id);
        SourceFunc callback = apply_item_report.callback;
        var responses = sections_first (multi_status.responses ());

        if (progress_callback != null) {
            progress_callback (0, responses.size, _ ("Loading tasks for %s…").printf (project.name));
        }

        project.freeze_update = true;

        int index = 0;
        var items_list = new Gee.ArrayList<Objects.Item> ();

        Idle.add (() => {
            if (index >= responses.size) {
                if (progress_callback != null) {
                    progress_callback (responses.size, responses.size, _ ("Loaded tasks for %s…").printf (project.name));
                }
                Idle.add ((owned) callback);
                return false;
            }

            var response = responses[index];
            string? href = response.href;

            var calendar_data = response.get_prop ("calendar-data");
            if (calendar_data != null) {
                string etag = response.get_prop ("getetag")?.get_text () ?? "";
                upsert_vtodo_content (project, get_absolute_url (href), etag, calendar_data.text_content, items_list);
            } else {
                Services.LogService.get_default ().warn ("CalDAV", "calendar_data is null");
            }

            if (progress_callback != null && index % 10 == 0) {
                progress_callback (index, responses.size, _ ("Syncing task %d of %d").printf (index, responses.size));
            }

            index++;

            if (index >= responses.size) {
                if (progress_callback != null) {
                    progress_callback (responses.size, responses.size, _ ("Loaded tasks for %s…").printf (project.name));
                }
                Idle.add ((owned) callback);
                return false;
            }
            return true;
        });
        yield;

        // Recheck for records staged twice or inserted between idle callbacks.
        // INSERT OR IGNORE alone still leaves two objects in the Store.
        var seen = new Gee.HashSet<string> ();
        foreach (var existing in Services.Store.instance ().items) {
            seen.add (existing.id);
        }
        var batch = new Gee.ArrayList<Objects.Item> ();
        foreach (var item in items_list) {
            if (seen.add (item.id)) {
                batch.add (item);
            } else {
                defer_conflict (project);
            }
        }
        project.add_items_batched (batch);

        // The discovery token already covers everything in this initial import.
        // Force an ETag scan next time rather than losing the deferred resource.
        if (project.id in uid_conflicts) {
            project.sync_id = "";
        }
        project.freeze_update = false;
        project.count_update ();
        Services.Store.instance ().update_project (project);
    }

    public async void sync_tasklist (Objects.Project project, GLib.Cancellable cancellable) throws GLib.Error {
        try {
            yield sync_project_changes (project, cancellable);
        } catch (Error e) {
            // Don't leave the project looking like it's still syncing
            project.loading = false;
            project.freeze_update = false;
            throw e;
        }
    }

    private async void sync_project_changes (Objects.Project project, GLib.Cancellable cancellable) throws GLib.Error {
        if (project.is_deck || project.is_archived) {
            Services.LogService.get_default ().debug ("CalDAV", "Skipping sync for %s project".printf (project.is_archived ? "archived" : "deck"));
            return;
        }

        uid_conflicts.remove (project.id);
        Services.LogService.get_default ().info ("CalDAV", "Syncing tasklist");

        var xml = """<?xml version='1.0' encoding='utf-8'?>
        <d:sync-collection xmlns:d="DAV:">
            <d:sync-token>%s</d:sync-token>
            <d:sync-level>1</d:sync-level>
            <d:prop>
                <d:getetag/>
                <d:getcontenttype/>
            </d:prop>
        </d:sync-collection>
        """.printf (project.sync_id);

        project.loading = true;
        project.sync_started ();

        yield fetch_project_details (project, cancellable);

        Services.LogService.get_default ().debug ("CalDAV", "sync_id after fetch_project_details: '%s'".printf (project.sync_id ?? "(null)"));

        if (project.sync_id == null || project.sync_id == "") {
            Services.LogService.get_default ().warn ("CalDAV", "No sync-token from server, falling back to etag-based sync for '%s'".printf (project.name));
            project.freeze_update = false;
            yield etag_sync_project (project, cancellable);
            project.loading = false;
            return;
        }

        WebDAVMultiStatus multi_status;
        try {
            multi_status = yield report (project.calendar_url, xml, "1", cancellable);
        } catch (Error e) {
            if (e is GLib.IOError.CANCELLED) {
                throw e;
            }
            // sync-collection fails with a 412 Precondition Failed on Vikunja (but it sends a sync-token?)

            Services.LogService.get_default ().warn ("CalDAV", "sync-collection failed, falling back to ETag sync: %s".printf (e.message));
            project.freeze_update = false;
            yield etag_sync_project (project, cancellable);
            project.loading = false;
            return;
        }
        project.freeze_update = true;

        var deferred_tasks = new Gee.ArrayList<DeferredVTodo> ();
        foreach (WebDAVResponse response in multi_status.responses ()) {
            string? href = response.href;
            var url = get_absolute_url (href);

            if (is_collection_url (project, url)) {
                continue;
            }

            if (response.status == Soup.Status.NOT_FOUND) {
                Objects.Item? item = find_resource (project, url);
                if (item != null && !(item.id in pending_item_ids)) {
                    Services.Store.instance ().delete_item (item);
                }

                continue;
            }

            if (response.status != Soup.Status.NONE) {
                Services.LogService.get_default ().warn ("CalDAV", "Skipping %s with status %u".printf (url, response.status));
                continue;
            }

            bool has_component_parameter = false;
            bool is_vtodo = false;

            var getcontenttype = response.get_prop ("getcontenttype");
            if (getcontenttype != null) {
                has_component_parameter = getcontenttype.text_content.down ().contains ("component");
                is_vtodo = getcontenttype.text_content.down ().contains ("vtodo");
            }

            if (!has_component_parameter) {
                Services.LogService.get_default ().debug ("CalDAV", "No 'component' parameter present in getcontenttype.");
                // See https://datatracker.ietf.org/doc/html/rfc5545#section-8.1 -> The component parameter is optional. If it is not present, the iCal data must always be fetched and parsed.
            }

            if (!has_component_parameter || is_vtodo) {
                string etag = response.get_prop ("getetag")?.get_text () ?? "";

                var fetched = yield get_vtodo_by_url (url, cancellable);
                upsert_or_defer_vtodo (project, url, etag, fetched.data, deferred_tasks);
            }
        }

        upsert_deferred_vtodos (project, deferred_tasks);

        // The destination may be synced before the old calendar reports a
        // deletion. Replay the delta after the owner has been reconciled.
        var sync_token = project.id in uid_conflicts ? project.sync_id :
            multi_status.root.get_child ("sync-token")?.get_text ();
        if (sync_token != null && sync_token != project.sync_id) {
            project.sync_id = sync_token;
            project.update_local ();
        } else if (sync_token == null) {
            // Some CalDAV providers do not support sync-token. Keep token empty
            // so subsequent syncs always take the ETag fallback path.
            project.sync_id = "";
            project.update_local ();
        }

        project.loading = false;
        project.freeze_update = false;
        project.count_update ();
        Services.Store.instance ().update_project (project);
    }


    /**
    * Adds or updates items in a project based on VTODO content from a CalDAV server.
    *
    * If @batched_items is provided, all new items are added to this list instead of
    * being added directly to the project.
    *
    */
    private void upsert_vtodo_content (Objects.Project project, string url, string etag, string vtodo_content,
                                       Gee.ArrayList<Objects.Item>? batched_items = null, Gee.Set<string>? server_urls = null) {
        ICal.Component? vcalendar = new ICal.Component.from_string (vtodo_content);

        if (vcalendar == null) {
            Services.LogService.get_default ().warn ("CalDAV", "Skipping an entry with invalid calendar data: %s".printf (url));
            return;
        }

        ICal.Component vtodo_comp = vcalendar.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        while (vtodo_comp != null) {
            string uid = vtodo_comp.get_uid ();
            string summary = vtodo_comp.get_summary () ?? "";

            if (uid != null && uid != "") {
                // Check if this VTODO is a section (starts with "List : ")
                if (Objects.Section.is_vtodo_section (summary)) {
                    upsert_section_from_vtodo (project, url, etag, vtodo_content);
                } else {
                    Objects.Item? item = Services.Store.instance ().get_item (uid);

                    // UID alone cannot distinguish a copy in another calendar
                    // from a move. Never retarget the incumbent or its ETag.
                    // A full ETag scan can also prove both URLs still exist.
                    bool duplicate = item != null && (!owns_item (project, item) ||
                        (server_urls != null && item.ical_url != url && item.ical_url in server_urls));
                    if (duplicate || has_foreign_parent (project, vtodo_comp)) {
                        defer_conflict (project);
                    } else if (uid in pending_item_ids || uid in pending_deleted_ids) {
                        // Changed or deleted offline and not sent yet: the local version wins.
                        Services.LogService.get_default ().debug ("CalDAV", "Skipping a task with offline changes");
                    } else if (item != null) {
                        string old_project_id = item.project_id;
                        string old_section_id = item.section_id;
                        string old_parent_id = item.parent_id;
                        bool old_checked = item.checked;

                        item.update_from_vtodo (vtodo_content, url, etag);
                        item.project_id = project.id;
                        Services.Store.instance ().update_item (item);

                        if (old_project_id != item.project_id || old_section_id != item.section_id || old_parent_id != item.parent_id) {
                            Services.EventBus.get_default ().item_moved (item, old_project_id, old_section_id, old_parent_id);
                        }

                        if (old_checked != item.checked) {
                            Services.Store.instance ().complete_item (item, old_checked);
                        }
                    } else {
                        var new_item = new Objects.Item.from_vtodo (vtodo_content, url, project.id);
                        new_item.extra_data = Util.generate_extra_data (url, etag, vtodo_content);

                        if (batched_items != null) {
                            batched_items.add (new_item);
                        } else {
                            if (new_item.has_parent) {
                                Objects.Item ? parent_item = new_item.parent;
                                if (parent_item != null) {
                                    parent_item.add_item_if_not_exists (new_item);
                                } else {
                                    project.add_item_if_not_exists (new_item);
                                }
                            } else if (new_item.section_id != "" && new_item.section != null) {
                                new_item.section.add_item_if_not_exists (new_item);
                            } else {
                                project.add_item_if_not_exists (new_item);
                            }
                            new_item.sync_reminders_from_vtodo (vtodo_comp);
                        }
                    }
                }
            }
            vtodo_comp = vcalendar.get_next_component (ICal.ComponentKind.VTODO_COMPONENT);
        }
    }

    private class DeferredVTodo : GLib.Object {
        public string url;
        public string etag;
        public string data;
    }

    /*
     * A task in a section points at the section's entry with RELATED-TO, and is only
     * linked to it when that section is already known. The server returns entries in no
     * particular order, so sections are applied before the tasks of the same response;
     * otherwise a task read first ends up as a subtask of a missing task and is hidden.
     */
    private bool is_section_vtodo (string? vtodo_content) {
        if (vtodo_content == null) {
            return false;
        }

        ICal.Component? vcalendar = new ICal.Component.from_string (vtodo_content);
        if (vcalendar == null) {
            return false;
        }

        ICal.Component? vtodo_comp = vcalendar.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        return vtodo_comp != null && Objects.Section.is_vtodo_section (vtodo_comp.get_summary ());
    }

    private Gee.ArrayList<WebDAVResponse> sections_first (Gee.ArrayList<WebDAVResponse> responses) {
        var sections = new Gee.ArrayList<WebDAVResponse> ();
        var others = new Gee.ArrayList<WebDAVResponse> ();

        foreach (var response in responses) {
            if (is_section_vtodo (response.get_prop ("calendar-data")?.text_content)) {
                sections.add (response);
            } else {
                others.add (response);
            }
        }

        sections.add_all (others);
        return sections;
    }

    private void upsert_or_defer_vtodo (Objects.Project project, string url, string etag, string vtodo_content,
                                        Gee.ArrayList<DeferredVTodo> deferred_tasks) {
        if (is_section_vtodo (vtodo_content)) {
            upsert_vtodo_content (project, url, etag, vtodo_content);
            return;
        }

        deferred_tasks.add (new DeferredVTodo () {
            url = url,
            etag = etag,
            data = vtodo_content
        });
    }

    private void upsert_deferred_vtodos (Objects.Project project, Gee.ArrayList<DeferredVTodo> deferred_tasks,
                                         Gee.Set<string>? server_urls = null) {
        foreach (var task in deferred_tasks) {
            upsert_vtodo_content (project, task.url, task.etag, task.data, null, server_urls);
        }
    }

    private void upsert_section_from_vtodo (Objects.Project project, string url, string etag, string vtodo_content) {
        ICal.Component? vcalendar = new ICal.Component.from_string (vtodo_content);
        if (vcalendar == null) return;

        ICal.Component vtodo_comp = vcalendar.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        if (vtodo_comp == null) return;

        string uid = vtodo_comp.get_uid ();
        if (uid == null || uid == "") return;

        // Changed or deleted offline and not sent yet: the local version wins.
        if (uid in pending_section_ids || uid in pending_deleted_section_ids) {
            Services.LogService.get_default ().debug ("CalDAV", "Skipping section %s, it has offline changes not sent yet".printf (uid));
            return;
        }

        Objects.Section ? section = Services.Store.instance ().get_section (uid);

        if (section != null) {
            section.patch_from_vtodo (vtodo_content, url);
            section.extra_data = Util.generate_extra_data (url, etag, vtodo_content);
            section.project_id = project.id;
            Services.Store.instance ().update_section (section);
            Services.LogService.get_default ().debug ("CalDAV", "Updated section '%s'".printf (section.name));
        } else {
            var new_section = new Objects.Section ();
            new_section.project_id = project.id;
            new_section.patch_from_vtodo (vtodo_content, url);
            new_section.extra_data = Util.generate_extra_data (url, etag, vtodo_content);
            Services.Store.instance ().insert_section (new_section);
            Services.LogService.get_default ().debug ("CalDAV", "Inserted new section '%s'".printf (new_section.name));
        }
    }


    // Item.patch_from_vtodo resolves RELATED-TO by UID. A child of a deferred
    // task must not be attached to its namesake in another list.
    private bool has_foreign_parent (Objects.Project project, ICal.Component todo) {
        var relation = todo.get_first_property (ICal.PropertyKind.RELATEDTO_PROPERTY);
        if (relation == null) {
            return false;
        }
        var id = relation.get_relatedto ();
        if (id == null || id == "" || id == todo.get_uid ()) {
            return false;
        }
        var section = Services.Store.instance ().get_section (id);
        if (section != null) {
            return section.project_id != project.id;
        }
        var reltype = relation.get_first_parameter (ICal.ParameterKind.RELTYPE_PARAMETER);
        if (reltype != null && reltype.get_reltype () != ICal.ParameterReltype.PARENT) {
            return false;
        }
        var parent = Services.Store.instance ().get_item (id);
        return parent != null && !owns_item (project, parent);
    }

    private bool owns_item (Objects.Project project, Objects.Item item) {
        var owner = item.project;
        return owner != null && owner.id == project.id && owner.source_id == project.source_id &&
               owner.source_type == SourceType.CALDAV && !owner.is_deck;
    }

    // Two accounts can subscribe to the same calendar URL. A tombstone or
    // matching ETag in one list says nothing about another list's cache.
    private Objects.Item? find_resource (Objects.Project project, string url) {
        foreach (var item in Services.Store.instance ().get_items_by_project (project)) {
            if (item.ical_url == url && owns_item (project, item)) {
                return item;
            }
        }
        return null;
    }

    private async void etag_sync_project (Objects.Project project, GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().info ("CalDAV", "ETag sync for '%s'".printf (project.name));

        // Step 1: fetch {url → etag} from server (lightweight, no calendar-data)
        var xml = """<?xml version="1.0" encoding="utf-8"?>
        <cal:calendar-query xmlns:d="DAV:" xmlns:cal="urn:ietf:params:xml:ns:caldav">
            <d:prop>
                <d:getetag/>
            </d:prop>
            <cal:filter>
                <cal:comp-filter name="VCALENDAR">
                    <cal:comp-filter name="VTODO"/>
                </cal:comp-filter>
            </cal:filter>
        </cal:calendar-query>
        """;

        var multi_status = yield report (project.calendar_url, xml, "1", cancellable);

        // Build server map: url → etag
        var server_map = new Gee.HashMap<string, string> ();
        foreach (var response in multi_status.responses ()) {
            if (response.href == null || response.status != Soup.Status.NONE) continue;
            var url = get_absolute_url (response.href);
            if (is_collection_url (project, url)) continue;
            server_map[url] = response.get_prop ("getetag")?.get_text () ?? "";
        }

        Services.LogService.get_default ().debug ("CalDAV", "Project has %d items".printf (server_map.size));
        project.freeze_update = true;


        try {
            // Step 2: delete local items and sections no longer on server
            var stale_items = new Gee.ArrayList<Objects.Item> ();
            foreach (var local_item in Services.Store.instance ().get_items_by_project (project)) {
                // A task moved here offline still has its old url until the move is sent.
                if (local_item.ical_url != "" && !server_map.has_key (local_item.ical_url) &&
                    !(local_item.id in pending_item_ids)) {
                    stale_items.add (local_item);
                }
            }
            foreach (var stale_item in stale_items) {
                Services.LogService.get_default ().debug ("CalDAV", "Deleting stale item: %s".printf (stale_item.content));
                Services.Store.instance ().delete_item (stale_item);
            }

            var stale_sections = new Gee.ArrayList<Objects.Section> ();
            foreach (var local_section in Services.Store.instance ().get_sections_by_project (project)) {
                if (local_section.ical_url != "" && !server_map.has_key (local_section.ical_url) &&
                    !(local_section.id in pending_section_ids)) {
                    stale_sections.add (local_section);
                }
            }
            foreach (var stale_section in stale_sections) {
                Services.LogService.get_default ().debug ("CalDAV", "Deleting stale section: %s".printf (stale_section.name));
                Services.Store.instance ().delete_section (stale_section);
            }
            // Step 3: fetch and update only changed/new items
            var deferred_tasks = new Gee.ArrayList<DeferredVTodo> ();
            foreach (var entry in server_map.entries) {
                string url = entry.key;
                string server_etag = entry.value;

                Objects.Item? local_item = find_resource (project, url);
                if (local_item != null && server_etag != "" && local_item.etag == server_etag) {
                    // ETag matches, skip
                    continue;
                }

                var fetched = yield get_vtodo_by_url (url, cancellable);
                upsert_or_defer_vtodo (project, url, server_etag, fetched.data, deferred_tasks);
            }

            upsert_deferred_vtodos (project, deferred_tasks, server_map.keys);
        } finally {
            project.freeze_update = false;
            project.count_update ();
            Services.Store.instance ().update_project (project);
        }
    }

    // iCloud lists the calendar collection itself among the REPORT results; it isn't a task.
    private bool is_collection_url (Objects.Project project, string url) {
        return project.calendar_url != "" && url_path (url) == url_path (project.calendar_url);
    }

    // Compares paths only: iCloud answers from a different host (p401-caldav.icloud.com).
    private static string url_path (string url) {
        string path = url;
        try {
            path = GLib.Uri.parse (url, GLib.UriFlags.NONE).get_path ();
        } catch (Error e) {}

        path = GLib.Uri.unescape_string (path) ?? path;
        while (path.has_suffix ("/")) {
            path = path.substring (0, path.length - 1);
        }

        return path;
    }

    private async HttpResponse get_vtodo_by_url (string url, GLib.Cancellable cancellable) throws GLib.Error {
        return yield send_request ("GET", url, "", null, null, cancellable, { Soup.Status.OK });
    }

    public async void update_sync_token (Objects.Project project, GLib.Cancellable cancellable) throws GLib.Error {
        Services.LogService.get_default ().debug ("CalDAV", "Updating sync token");
        var xml = """<?xml version="1.0" encoding="utf-8"?>
        <d:propfind xmlns:d="DAV:">
            <d:prop>
                <d:sync-token/>
            </d:prop>
        </d:propfind>
        """;

        var multi_status = yield propfind (project.calendar_url, xml, "1", cancellable);

        foreach (var response in multi_status.responses ()) {
            var sync_token = response.get_prop ("sync-token");
            if (sync_token != null) {
                project.sync_id = sync_token.text_content;
                project.update_local ();
            }
        }
    }

    public async HttpResponse create_project (Objects.Project project) {
        var response = yield mkcol_project (project);

        if (response.offline) {
            queue_project_put (project, true);
            response.status = true;
        }

        return response;
    }

    public async HttpResponse update_project (Objects.Project project) {
        if (is_project_create_pending (project)) {
            return new HttpResponse () { status = true, offline = true };
        }

        var response = yield proppatch_project (project);

        if (response.offline) {
            queue_project_put (project, false);
            response.status = true;
        }

        return response;
    }

    private async HttpResponse mkcol_project (Objects.Project project) {
        Services.LogService.get_default ().info ("CalDAV", "Creating project");
        var xml = """<?xml version="1.0" encoding="utf-8"?>
            <d:mkcol xmlns:d="DAV:" xmlns:ical="http://apple.com/ns/ical/" xmlns:oc="http://owncloud.org/ns" xmlns:cal="urn:ietf:params:xml:ns:caldav">
            <d:set>
                <d:prop>
                    <d:resourcetype>
                        <d:collection/>
                        <cal:calendar/>
                    </d:resourcetype>
                    <d:displayname>%s</d:displayname>
                    <ical:calendar-color>%s</ical:calendar-color>
                    <oc:calendar-enabled>1</oc:calendar-enabled>
                    <cal:supported-calendar-component-set >
                        <cal:comp name="VTODO"/>
                    </cal:supported-calendar-component-set>
                </d:prop>
            </d:set>
        </d:mkcol>
        """.printf (project.name, project.color_hex);

        if (project.calendar_url == "") {
            string calendar_home = project.source.caldav_data.calendar_home_url;
            if (!calendar_home.has_suffix ("/")) {
                calendar_home += "/";
            }

            var calendar_url = GLib.Uri.resolve_relative (calendar_home, project.id, GLib.UriFlags.NONE);
            if (!calendar_url.has_suffix ("/")) {
                calendar_url += "/";
            }
            project.calendar_url = calendar_url;
        }

        HttpResponse response = new HttpResponse ();

        try {
            yield send_request ("MKCOL", project.calendar_url, "application/xml", xml, null, null,
                                { Soup.Status.CREATED, Soup.Status.OK });
            forget_project_put (project);
            response.status = true;
        } catch (Error e) {
            if ("HTTP 405" in e.message) {
                Services.LogService.get_default ().info ("CalDAV", "Calendar already exists, updating it instead");
                return yield proppatch_project (project);
            }

            if ("HTTP 403" in e.message || "HTTP 404" in e.message || "not a CalDAV response" in e.message) {
                Services.LogService.get_default ().warn ("CalDAV", "Server does not allow creating calendars via CalDAV: %s".printf (e.message));
                project.calendar_url = "";
                response.error_code = "HTTP 404" in e.message ? 404 : 403;
                response.error = _("This server does not allow creating projects via CalDAV. Please create it directly from your calendar provider's website.");
            } else {
                Services.LogService.get_default ().error ("CalDAV", "Failed to create project: %s".printf (e.message));
                set_request_error (response, e);
            }
        }

        return response;
    }

    private async HttpResponse proppatch_project (Objects.Project project) {
        Services.LogService.get_default ().info ("CalDAV", "Updating project");
        var xml = """<?xml version="1.0" encoding="utf-8"?>
        <d:propertyupdate xmlns:d="DAV:" xmlns:ical="http://apple.com/ns/ical/">
            <d:set>
                <d:prop>
                    <d:displayname>%s</d:displayname>
                    <ical:calendar-color>%s</ical:calendar-color>
                </d:prop>
            </d:set>
        </d:propertyupdate>
        """.printf (project.name, project.color_hex);

        HttpResponse response = new HttpResponse ();

        try {
            yield send_request ("PROPPATCH", project.calendar_url, "application/xml", xml, null, null,
                                    { Soup.Status.MULTI_STATUS });

            forget_project_put (project);
            response.status = true;
        } catch (Error e) {
            Services.LogService.get_default ().error ("CalDAV", "Failed to update project: %s".printf (e.message));
            set_request_error (response, e);
        }

        return response;
    }

    public async HttpResponse delete_project (Objects.Project project) {
        HttpResponse response = new HttpResponse ();

        if (is_project_create_pending (project)) {
            forget_project_put (project);
            response.status = true;
            return response;
        }

        Services.LogService.get_default ().info ("CalDAV", "Deleting project");

        try {
            // NOT_FOUND counts as success, as for sections and items: a calendar already removed
            // on the server would otherwise leave a project that cannot be deleted here.
            yield send_request ("DELETE", project.calendar_url, "text/calendar", null, null, null,
                                { Soup.Status.NO_CONTENT, Soup.Status.MULTI_STATUS, Soup.Status.OK,
                                  Soup.Status.NOT_FOUND });
            forget_project_put (project);
            response.status = true;
        } catch (Error e) {
            if (is_offline_error (e)) {
                forget_project_put (project);
                add_pending_row (PENDING_PROJECT_DELETE, project.id, project.source_id, project.name,
                                 Util.generate_extra_data (project.calendar_url, "", ""));
                pending_deleted_project_urls.add (project.calendar_url);
                response.offline = true;
                response.status = true;
                return response;
            }

            if ("HTTP 403" in e.message) {
                Services.LogService.get_default ().warn ("CalDAV", "Server does not allow deleting calendars via CalDAV");
                response.error_code = 403;
                response.error = _("This server does not allow deleting projects via CalDAV. Please delete it directly from your calendar provider's website.");
            } else if ("HTTP 405" in e.message) {
                Services.LogService.get_default ().warn ("CalDAV", "Server does not support project deletion via CalDAV");
                response.error_code = 405;
                response.error = _("This server does not support deleting projects via CalDAV. Please delete it from the server directly.");
            } else {
                Services.LogService.get_default ().error ("CalDAV", "Failed to delete project: %s".printf (e.message));
                set_request_error (response, e);
            }
        }

        return response;
    }

    /*
     * With @allow_offline, a write the server can't receive now is kept for the next
     * sync and reported as done, so the change is applied locally. flush_pending passes
     * false to see the real result.
     */
    public async HttpResponse add_item (Objects.Item item, bool update = false) {
        return yield put_item (item, update, true);
    }

    private Objects.Item put_owner (Objects.Item item) {
        var stored = Services.Store.instance ().get_item (item.id);
        return stored != null && stored.project_id == item.project_id ? stored : item;
    }

    private bool acknowledge_item_put (Objects.Item item, Objects.Item owner, uint64 version,
                                       string url, string etag, string body, Json.Object? sent, Json.Object offsets) {
        var current = Utils.CalDAVAlarms.owns_alarms (owner) ? Utils.CalDAVAlarms.changes (owner.extra_data) : null;
        // A REPORT observed while this PUT was in flight owns the newer cache.
        if (owner.caldav_cache_version != version) {
            // A detached caller still has the task fields it sent. Do not copy
            // the newer cache and validator onto that older representation.
            return current == null;
        }
        var extra = Utils.CalDAVAlarms.acknowledge (url, etag, body, sent, current);
        extra = Utils.CalDAVAlarms.cache_offsets (item, extra, offsets);
        bool save_offsets = (offsets.get_size () != 0 || Utils.CalDAVAlarms.owned_offsets (owner.extra_data) != null) &&
            Services.Store.instance ().get_item (item.id) == owner;
        if ((sent != null || current != null || save_offsets) && !Services.Database.get_default ().save_alarm_cache (item.id, extra)) {
            warning ("Could not persist the acknowledged CalDAV alarm cache for task %s", item.id);
            return false;
        }
        owner.extra_data = extra;
        owner.caldav_cache_version++;
        item.extra_data = extra;
        return Utils.CalDAVAlarms.changes (extra) == null;
    }

    private HttpResponse reject_stale_put (Objects.Item owner) {
        owner.release_caldav_put ();
        return new HttpResponse () {
            error_code = 412,
            error = _("Task was modified on another device. Please sync to get the latest version.")
        };
    }

    private string prepare_item_put (Objects.Item item, Objects.Item owner, string url,
                                     Json.Object? sent, Json.Object offsets) {
        var body = item.to_vtodo_with_offsets (offsets);
        if (Utils.CalDAVAlarms.owns_alarms (owner)) {
            owner.alarm_put_sources = Utils.CalDAVAlarms.written_sources (item, body, sent);
            owner.alarm_put_offsets = new Utils.CalDAVAlarms.OffsetPut (item.id, url, body, offsets);
        }
        return body;
    }

    // allow_offline lives here and not in add_item: an extra default parameter there
    // would take the callback of add_item.begin (item, true, callback) calls.
    private async HttpResponse put_item (Objects.Item item, bool update, bool allow_offline) {
        var owner = put_owner (item);
        uint64 before_wait = owner.caldav_cache_version;
        yield owner.acquire_caldav_put ();
        uint64 version = owner.caldav_cache_version;
        // The Store object has the new task fields as well as the new ETag.
        // A detached snapshot has neither; never revalidate only its cache.
        if (item != owner && version != before_wait) return reject_stale_put (owner);
        // A task created offline has no url yet: its first upload is a creation.
        update = update && item.ical_url != "";

        Services.LogService.get_default ().info ("CalDAV", update ? "Updating item" : "Adding item");
        var url = update ? item.ical_url : GLib.Path.build_path ("/", item.project.calendar_url, "%s.ics".printf (item.id));
        bool scoped = Utils.CalDAVAlarms.owns_alarms (owner);
        var sent_alarms = scoped ? Utils.CalDAVAlarms.changes (item.extra_data) : null;
        var offsets = new Json.Object ();
        var body = prepare_item_put (item, owner, url, sent_alarms, offsets);

        // NO_CONTENT on a creation too: a retry of an upload the server got, but whose
        // answer was lost (timeout), overwrites the same resource.
        var expected = update ? new Soup.Status[]{ Soup.Status.NO_CONTENT, Soup.Status.CREATED, Soup.Status.OK }
                              : new Soup.Status[]{ Soup.Status.CREATED, Soup.Status.OK, Soup.Status.NO_CONTENT };

        HttpResponse response = new HttpResponse ();

        try {
            HashTable<string, string>? headers = null;
            if (update && item.etag != null && item.etag != "") {
                headers = new HashTable<string, string> (str_hash, str_equal);
                headers.insert ("If-Match", item.etag);
            }
            var result = yield send_request ("PUT", url, "text/calendar", body, null, null, expected, headers);
            response.keep_pending = !acknowledge_item_put (item, owner, version, url, result.etag ?? "", body, sent_alarms, offsets);
            if (!response.keep_pending) Services.Database.get_default ().remove_queue ("%s-%s".printf (PENDING_PUT, item.id));
            response.status = true;
        } catch (Error e) {
            if (is_offline_error (e)) {
                response.offline = true;
                if (allow_offline) {
                    queue_put (item);
                    response.status = true;
                } else {
                    response.error = e.message;
                }
            } else if ("HTTP 412" in e.message) {
                Services.LogService.get_default ().warn ("CalDAV", "Conflict detected (412), re-fetching item");
                response.error_code = 412;
                response.error = _("Task was modified on another device. Please sync to get the latest version.");
            } else {
                Services.LogService.get_default ().error ("CalDAV", "Failed to %s item: %s".printf (update ? "update" : "add", e.message));
                set_request_error (response, e);
            }
        } finally {
            owner.release_caldav_put ();
        }

        return response;
    }

    private async bool already_completed (string url, string uid) {
        try {
            var fetched = yield get_vtodo_by_url (url, new GLib.Cancellable ());
            var calendar = ICal.Parser.parse_string (fetched.data);
            if (calendar == null || calendar.count_components (ICal.ComponentKind.VTODO_COMPONENT) != 1) {
                return false;
            }

            var todo = calendar.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
            var percent = todo.get_first_property (ICal.PropertyKind.PERCENTCOMPLETE_PROPERTY);
            return todo.count_properties (ICal.PropertyKind.UID_PROPERTY) == 1 && todo.get_uid () == uid &&
                todo.count_properties (ICal.PropertyKind.RECURRENCEID_PROPERTY) == 0 &&
                todo.count_properties (ICal.PropertyKind.STATUS_PROPERTY) == 1 &&
                todo.get_status () == ICal.PropertyStatus.COMPLETED &&
                todo.count_properties (ICal.PropertyKind.PERCENTCOMPLETE_PROPERTY) <= 1 &&
                (percent == null || percent.get_percentcomplete () == 100);
        } catch (Error e) {
            // A failed read cannot turn a rejected write into an offline upload.
            return false;
        }
    }

    public async HttpResponse complete_item (Objects.Item item, bool completion_only = true) {
        if (item.ical_url == "") {
            // Created offline and not uploaded yet: upload it with its new status.
            return yield add_item (item);
        }

        var owner = put_owner (item);
        uint64 before_wait = owner.caldav_cache_version;
        yield owner.acquire_caldav_put ();
        uint64 version = owner.caldav_cache_version;
        if (item != owner && version != before_wait) return reject_stale_put (owner);
        Services.LogService.get_default ().info ("CalDAV", "Completing item");
        string url = item.ical_url;
        string uid = item.id;
        bool completing = item.checked;
        bool scoped = Utils.CalDAVAlarms.owns_alarms (owner);
        var sent_alarms = scoped ? Utils.CalDAVAlarms.changes (item.extra_data) : null;
        var offsets = new Json.Object ();
        var body = prepare_item_put (item, owner, url, sent_alarms, offsets);

        HttpResponse response = new HttpResponse ();

        try {
            HashTable<string, string>? headers = null;
            if (item.etag != null && item.etag != "") {
                headers = new HashTable<string, string> (str_hash, str_equal);
                headers.insert ("If-Match", item.etag);
            }
            var result = yield send_request ("PUT", url, "text/calendar", body, null, null, { Soup.Status.NO_CONTENT, Soup.Status.CREATED, Soup.Status.OK }, headers);
            response.keep_pending = !acknowledge_item_put (item, owner, version, url, result.etag ?? "", body, sent_alarms, offsets);
            response.status = true;
        } catch (Error e) {
            // The first line is the request failure; the rest is arbitrary server text.
            if ("HTTP 412" in e.message.split ("\n", 2)[0]) {
                // A second client may have completed the task already. Check only
                // that fact; keep the old ETag until sync imports all other changes.
                // Never retry the old body with the new representation's ETag.
                if (completion_only && completing && (yield already_completed (url, uid)) &&
                    item.checked && item.id == uid && item.ical_url == url) {
                    response.status = true;
                } else {
                    response.error_code = 412;
                    response.error = _("Task was modified on another device. Please sync to get the latest version.");
                }
            } else if (is_offline_error (e)) {
                // Sent later as a normal upload of the task, which includes its status.
                response.offline = true;
                queue_put (item);
                response.status = true;
            } else {
                Services.LogService.get_default ().error ("CalDAV", "Failed to complete item: %s".printf (e.message));
                set_request_error (response, e);
            }
        } finally {
            owner.release_caldav_put ();
        }

        return response;
    }


    public async HttpResponse move_item (Objects.Item item, Objects.Project destination_project) {
        return yield move_item_internal (item, destination_project, true);
    }

    private async HttpResponse move_item_internal (Objects.Item item, Objects.Project destination_project, bool allow_offline) {
        HttpResponse response = new HttpResponse ();

        if (item.ical_url == "") {
            // Created offline and not uploaded yet: the pending PUT creates it in the
            // calendar it belongs to then.
            queue_put (item);
            response.status = true;
            return response;
        }

        Services.LogService.get_default ().info ("CalDAV", "Moving item to another project");
        string uid = item.id;
        string source = item.ical_url;
        var destination = GLib.Path.build_path ("/", destination_project.calendar_url, "%s.ics".printf (uid));

        var headers = new HashTable<string,string> (str_hash, str_equal);
        headers.insert ("Destination", destination);

        try {
            yield send_request ("MOVE", source, "", null, null, null, { Soup.Status.NO_CONTENT, Soup.Status.CREATED }, headers);
            // Only transfer the cache of the resource we actually moved. A
            // REPORT may have updated the item to another resource meanwhile.
            if (item.id == uid && item.ical_url == source) {
                var previous = item.extra_data;
                var moved = Utils.CalDAVAlarms.recache (destination, "", item.calendar_data,
                    Utils.CalDAVAlarms.changes (previous));
                item.extra_data = Utils.CalDAVAlarms.cache_offsets (item, moved, Utils.CalDAVAlarms.owned_offsets (previous));
                item.caldav_cache_version++;
            }
            response.status = true;
        } catch (Error e) {
            if (e is GLib.IOError.NOT_CONNECTED) {
                response.offline = true;
                if (allow_offline) {
                    queue_move (item);
                    response.status = true;
                } else {
                    response.error = e.message;
                }
            } else if ("HTTP 502" in e.message || "HTTP 405" in e.message || "HTTP 501" in e.message) {
                // Every WebDAV server has to support MOVE (RFC 4918, 9.9). When it answers
                // like this, the server or a proxy in front of it is set up wrongly
                Services.LogService.get_default ().error ("CalDAV", "Failed to move item: %s".printf (e.message));
                response.error_code = e.code;
                response.error = _("The server did not accept moving the task to another list. If you connect through a reverse proxy, check that it passes on the Host and X-Forwarded-* headers and allows MOVE.") +
                                 "\n\n" + e.message;
            } else {
                Services.LogService.get_default ().error ("CalDAV", "Failed to move item: %s".printf (e.message));
                set_request_error (response, e);
            }
        }

        return response;
    }

    public async HttpResponse delete_item (Objects.Item item) {
        return yield delete_item_internal (item, true);
    }


    private async HttpResponse delete_item_internal (Objects.Item item, bool allow_offline) {
        HttpResponse response = new HttpResponse ();

        if (item.ical_url == "") {
            // Created offline and never uploaded: nothing to delete on the server. Its
            // pending upload is dropped here, or when it runs and the task is gone.
            if (allow_offline) {
                queue_delete (item);
            }
            response.status = true;
            return response;
        }

        Services.LogService.get_default ().info ("CalDAV", "Deleting item");

        try {
            // NOT_FOUND counts as success, as for sections: an item already deleted elsewhere would
            // otherwise be undeletable here.
            yield send_request ("DELETE", item.ical_url, "", null, null, null,
                                { Soup.Status.NO_CONTENT, Soup.Status.OK, Soup.Status.NOT_FOUND });

            response.status = true;
            // Deleted on the server: an upload kept from before is no longer needed.
            forget_pending (item);
        } catch (Error e) {
            if (allow_offline && is_offline_error (e)) {
                response.offline = true;
                queue_delete (item);
                response.status = true;
                return response;
            }

            Services.LogService.get_default ().error ("CalDAV", "Failed to delete item: %s".printf (e.message));
            set_request_error (response, e);
        }


        return response;
    }

    public async HttpResponse add_section (Objects.Section section, bool update = false) {
        return yield put_section (section, update, true);
    }

    private async HttpResponse put_section (Objects.Section section, bool update, bool allow_offline) {
        update = update && section.ical_url != "";

        Services.LogService.get_default ().info ("CalDAV", update ? "Updating section" : "Adding section");
        var url = update ? section.ical_url : GLib.Path.build_path ("/", section.project.calendar_url, "%s.ics".printf (section.id));
        var body = section.to_vtodo ();
        var expected = update ? new Soup.Status[]{ Soup.Status.NO_CONTENT, Soup.Status.CREATED, Soup.Status.OK }
                              : new Soup.Status[]{ Soup.Status.CREATED, Soup.Status.OK, Soup.Status.NO_CONTENT };

        HttpResponse response = new HttpResponse ();

        try {
            HashTable<string, string>? headers = null;
            if (update && section.etag != null && section.etag != "") {
                headers = new HashTable<string, string> (str_hash, str_equal);
                headers.insert ("If-Match", section.etag);
            }
            var result = yield send_request ("PUT", url, "text/calendar", body, null, null, expected, headers);
            section.extra_data = Util.generate_extra_data (url, result.etag ?? "", body);

            forget_pending_section (section);
            response.status = true;
        } catch (Error e) {
            if (allow_offline && is_offline_error (e)) {
                response.offline = true;
                queue_section_put (section);
                response.status = true;
                return response;
            }

            Services.LogService.get_default ().error ("CalDAV", "Failed to %s section: %s".printf (update ? "update" : "add", e.message));
            set_request_error (response, e);
        }

        return response;
    }

    public async HttpResponse delete_section (Objects.Section section) {
        HttpResponse response = new HttpResponse ();

        if (section.ical_url == "") {
            queue_section_delete (section);
            response.status = true;
            return response;
        }

        Services.LogService.get_default ().info ("CalDAV", "Deleting section");

        try {
            // NOT_FOUND counts as success: the section's VTODO may already have been deleted from
            // another client, and treating that as a failure leaves a section that can never be
            // removed here — the delete is refused every time because the server has nothing left
            // to delete.
            yield send_request ("DELETE", section.ical_url, "", null, null, null,
                                { Soup.Status.NO_CONTENT, Soup.Status.OK, Soup.Status.NOT_FOUND });
            forget_pending_section (section);
            response.status = true;
        } catch (Error e) {
            if (is_offline_error (e)) {
                response.offline = true;
                queue_section_delete (section);
                response.status = true;
                return response;
            }

            Services.LogService.get_default ().error ("CalDAV", "Failed to delete section: %s".printf (e.message));
            set_request_error (response, e);
        }

        return response;
    }



    private bool is_vtodo_calendar (WebDAVResponse response) {
        if (response.get_prop ("resourcetype")?.get_child ("calendar") == null) {
            return false;
        }

        var calendar_comps = response.get_prop ("supported-calendar-component-set")?.get_children ("comp");
        if (calendar_comps == null) {
            return false;
        }

        foreach (var calendar_comp in calendar_comps) {
            if (calendar_comp.get_attribute ("name") == "VTODO") {
                return true;
            }
        }

        return false;
    }
}