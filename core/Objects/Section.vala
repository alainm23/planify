/*
 * Copyright © 2023 Alain M. (https://github.com/alainm23/planify)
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
 * Authored by: Alain M. <alainmh23@gmail.com>
 */

public class Objects.Section : Objects.BaseObject {
    public string project_id { get; set; default = ""; }
    public string archived_at { get; set; default = ""; }
    public string added_at { get; set; default = new GLib.DateTime.now_local ().to_string (); }
    public int section_order { get; set; default = 0; }
    public bool collapsed { get; set; default = true; }
    public bool is_deleted { get; set; default = false; }
    public bool is_archived { get; set; default = false; }
    public string description { get; set; default = ""; }
    public bool hidded { get; set; default = false; }

    private string _extra_data = "";
    public string extra_data {
        get {
            return _extra_data;
        }
        set {
            _extra_data = value;
            extra_data_read = false;
        }
    }

    private bool extra_data_read = false;
    private void read_extra_data () {
        if (extra_data_read) {
            return;
        }

        var json = Util.parse_json_object (extra_data);
        _ical_url = json.get_string_member_with_default ("ical_url", "");
        _etag = json.get_string_member_with_default ("etag", "");
        _deck_stack_id = (int) json.get_int_member_with_default ("deck_stack_id", 0);
        extra_data_read = true;
    }

    public static string CALDAV_PREFIX = "List : ";

    private string _ical_url = "";
    public string ical_url {
        get {
            read_extra_data ();
            return _ical_url;
        }
    }

    private string _etag = "";
    public string etag {
        get {
            read_extra_data ();
            return _etag;
        }
    }

    private int _deck_stack_id = 0;
    public int deck_stack_id {
        get {
            read_extra_data ();
            return _deck_stack_id;
        }
    }

    public bool is_caldav_section {
        get {
            return project != null && project.source_type == SourceType.CALDAV;
        }
    }

    // Tmp
    public bool activate_name_editable { get; set; default = false; }

    string _short_name;
    public string short_name {
        get {
            _short_name = Util.get_default ().get_short_name (name);
            return _short_name;
        }
    }

    // The Store owns related models; a back-reference must not retain their child caches.
    GLib.WeakRef _project = GLib.WeakRef (null);
    public Objects.Project project {
        owned get {
            var related = (Objects.Project) _project.get ();
            if (related == null || related.id != project_id) {
                related = Services.Store.instance ().get_project (project_id);
                _project.set (related);
            }
            return related;
        }
    }

    Gee.ArrayList<Objects.Item> _items;
    public Gee.ArrayList<Objects.Item> items {
        get {
            _items = Services.Store.instance ().get_items_by_baseobject (this);
            _items.sort ((a, b) => {
                if (a.child_order > b.child_order) {
                    return 1;
                }
                if (a.child_order == b.child_order) {
                    return 0;
                }

                return -1;
            });
            return _items;
        }
    }

    int ? _section_count = null;
    public int section_count {
        get {
            if (_section_count == null) {
                _section_count = update_section_count ();
            }

            return _section_count;
        }

        set {
            _section_count = value;
        }
    }

    public signal void section_count_updated ();

    public signal void item_added (Objects.Item item);
    public signal void item_deleted (Objects.Item item);

    construct {
        Services.EventBus.get_default ().checked_toggled.connect ((item) => {
            if (item.section_id == id) {
                update_count ();
            }
        });

        item_deleted.connect ((item) => {
            update_count ();
        });

        item_added.connect ((item) => {
            update_count ();
        });

        Services.EventBus.get_default ().item_moved.connect ((item, old_project_id, old_section_id) => {
            if (item.project_id == project_id) {
                update_count ();
            }
        });

        Services.Store.instance ().item_deleted.connect ((item) => {
            if (item.project_id == project_id) {
                update_count ();
            }
        });

        Services.Store.instance ().item_added.connect ((item) => {
            if (item.project_id == project_id) {
                update_count ();
            }
        });

        Services.Store.instance ().item_moved.connect ((item, old_project_id, old_section_id, old_parent_id) => {
            if (item.project_id == project_id) {
                update_count ();
            }
        });
    }

    private uint count_id = 0;

    protected override void cancel_pending_timers () {
        base.cancel_pending_timers ();

        if (count_id != 0) {
            GLib.Source.remove (count_id);
            count_id = 0;
        }
    }

    public new void update_count () {
        if (count_id != 0) {
            return;
        }

        count_id = GLib.Timeout.add_full (GLib.Priority.DEFAULT_IDLE, 80, () => {
            count_id = 0;
            _section_count = update_section_count ();
            section_count_updated ();
            return GLib.Source.REMOVE;
        });
    }

    public Section.no_section () {
        id = "";
        name = _("No Section");
    }

    public Section.from_json (Json.Node node) {
        id = node.get_object ().get_string_member ("id");
        update_from_json (node);
    }

    public Section.from_import_json (Json.Node node) {
        id = node.get_object ().get_string_member ("id");
        name = node.get_object ().get_string_member ("name");
        archived_at = node.get_object ().get_string_member ("archived_at");
        added_at = node.get_object ().get_string_member ("added_at");
        project_id = node.get_object ().get_string_member ("project_id");
        section_order = (int32) node.get_object ().get_int_member ("section_order");
        is_deleted = node.get_object ().get_boolean_member ("is_deleted");
        is_archived = node.get_object ().get_boolean_member ("is_archived");

        if (node.get_object ().has_member ("collapsed")) {
            collapsed = node.get_object ().get_boolean_member ("collapsed");
        } else if (node.get_object ().has_member ("is_collapsed")) {
            collapsed = node.get_object ().get_boolean_member ("is_collapsed");
        }

        if (node.get_object ().has_member ("extra_data")) {
            extra_data = node.get_object ().get_string_member ("extra_data");
        }
    }

    public void update_from_json (Json.Node node) {
        project_id = node.get_object ().get_string_member ("project_id");
        name = node.get_object ().get_string_member ("name");
        added_at = node.get_object ().get_string_member ("added_at");
        section_order = (int32) node.get_object ().get_int_member ("section_order");
        is_deleted = node.get_object ().get_boolean_member ("is_deleted");
        is_archived = node.get_object ().get_boolean_member ("is_archived");

        if (!node.get_object ().get_null_member ("archived_at")) {
            archived_at = node.get_object ().get_string_member ("archived_at");
        }
    }

    public void set_project (Objects.Project project) {
        _project.set (project);
    }

    public Objects.Item add_item_if_not_exists (Objects.Item new_item, bool insert = true) {
        Objects.Item ? return_value = null;
        lock (_items) {
            return_value = get_item (new_item.id);
            if (return_value == null) {
                new_item.set_section (this);
                add_item (new_item);
                Services.Store.instance ().insert_item (new_item, insert);
                return_value = new_item;
            }
            return return_value;
        }
    }

    public Objects.Item ? get_item (string id) {
        Objects.Item ? return_value = null;
        lock (_items) {
            foreach (var item in items) {
                if (item.id == id) {
                    return_value = item;
                    break;
                }
            }
        }
        return return_value;
    }

    public void add_item (Objects.Item item) {
        this._items.add (item);
    }

    public void update (bool cloud = true) {
        if (update_timeout_id != 0) {
            GLib.Source.remove (update_timeout_id);
        }

        update_timeout_id = Timeout.add (Constants.UPDATE_TIMEOUT, () => {
            update_timeout_id = 0;

            Services.Store.instance ().update_section (this);
            if (project.source_type == SourceType.TODOIST && cloud) {
                Services.Todoist.get_default ().update.begin (this, (obj, res) => {
                    Services.Todoist.get_default ().update.end (res);
                });
            } else if (project.source_type == SourceType.CALDAV && cloud) {
                if (project.is_deck) {
                    Services.Deck.Core.get_default ().save_stack.begin (this, (obj, res) => {
                        Services.Deck.Core.get_default ().save_stack.end (res);
                    });
                } else {
                    var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
                    caldav_client.add_section.begin (this, true, (obj, res) => {
                        caldav_client.add_section.end (res);
                    });
                }
            }

            return GLib.Source.REMOVE;
        });
    }

    public void update_local () {
        Services.Store.instance ().update_section (this);
    }

    public override string get_update_json (string uuid, string ? temp_id = null) {
        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("commands");
        builder.begin_array ();
        builder.begin_object ();

        // Set type
        builder.set_member_name ("type");
        builder.add_string_value (temp_id == null ? "section_update" : "section_add");

        builder.set_member_name ("uuid");
        builder.add_string_value (uuid);

        if (temp_id != null) {
            builder.set_member_name ("temp_id");
            builder.add_string_value (temp_id);
        }

        builder.set_member_name ("args");
        builder.begin_object ();

        if (temp_id == null) {
            builder.set_member_name ("id");
            builder.add_string_value (id);
        }

        if (temp_id != null) {
            builder.set_member_name ("project_id");
            builder.add_string_value (project_id);
        }

        builder.set_member_name ("name");
        builder.add_string_value (Util.get_default ().get_encode_text (name));

        builder.end_object ();

        builder.end_object ();
        builder.end_array ();
        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public override string get_add_json (string temp_id, string uuid) {
        return get_update_json (uuid, temp_id);
    }

    public override string to_json () {
        var builder = new Json.Builder ();
        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        builder.set_member_name ("project_id");
        if (Services.Database.get_default ().curTempIds_exists (project_id)) {
            builder.add_string_value (Services.Database.get_default ().get_temp_id (project_id));
        } else {
            builder.add_string_value (project_id);
        }

        builder.set_member_name ("name");
        builder.add_string_value (Util.get_default ().get_encode_text (name));

        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public override string get_move_json (string uuid, string new_project_id) {
        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("commands");
        builder.begin_array ();
        builder.begin_object ();

        // Set type
        builder.set_member_name ("type");
        builder.add_string_value ("section_move");

        builder.set_member_name ("uuid");
        builder.add_string_value (uuid);

        builder.set_member_name ("args");
        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        builder.set_member_name ("project_id");
        builder.add_string_value (new_project_id);

        builder.end_object ();
        builder.end_object ();
        builder.end_array ();
        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    private int update_section_count () {
        // The "No Section" placeholder has neither an id nor a project to count.
        if (id == "" && project == null) {
            return 0;
        }

        int pending_tasks = 0;
        var items = id == "" ? Services.Store.instance ().get_items_by_baseobject (project) : Services.Store.instance ().get_items_by_baseobject (this);
        foreach (Objects.Item item in items) {
            if (!item.checked && !item.was_archived ()) {
                pending_tasks++;
                pending_tasks += get_subitem_size (item);
            }
        }

        return pending_tasks;
    }

    private int get_subitem_size (Objects.Item item) {
        int size = item.items_uncomplete.size;

        if (size <= 0) {
            return 0;
        }

        int count = size;

        foreach (Objects.Item subitem in item.items_uncomplete) {
            count += get_subitem_size (subitem);
        }

        return count;
    }

    public Objects.Section duplicate () {
        var new_section = new Objects.Section ();
        new_section.name = name;
        new_section.color = color;
        new_section.description = description;
        return new_section;
    }

    public void delete_section (Gtk.Window window) {
        var dialog = new Adw.AlertDialog (
            _ ("Delete Section %s").printf (name),
            _ ("This can not be undone")
        );

        dialog.add_response ("cancel", _ ("Cancel"));
        dialog.add_response ("delete", _ ("Delete"));
        dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present (window);

        dialog.response.connect ((response) => {
            if (response == "delete") {
                delete_section_async.begin ((obj, res) => {
                    HttpResponse delete_response = delete_section_async.end (res);
                    if (!delete_response.status) {
                        Services.EventBus.get_default ().send_error_toast (delete_response.error_code, delete_response.error);
                    }
                });
            }
        });
    }

    public bool can_move {
        get {
            return project.source_type == SourceType.LOCAL || project.source_type == SourceType.TODOIST;
        }
    }

    public async void move_to_project (string new_project_id) {
        if (!can_move || new_project_id == project_id) {
            return;
        }

        if (project.source_type == SourceType.TODOIST) {
            loading = true;
            var response = yield Services.Todoist.get_default ().move_project_section (this, new_project_id);
            loading = false;

            if (!response.status) {
                Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
                return;
            }
        }

        string old_project_id = project_id;
        project_id = new_project_id;
        Services.Store.instance ().move_section (this, old_project_id);
    }

    public async HttpResponse delete_section_async () {
        HttpResponse response;

        if (project.source_type == SourceType.TODOIST) {
            loading = true;
            response = yield Services.Todoist.get_default ().delete (this);
            Services.Store.instance ().delete_section (this);
        } else if (project.source_type == SourceType.CALDAV) {
            loading = true;
            if (project.is_deck) {
                response = yield Services.Deck.Core.get_default ().delete_stack (this);
            } else {
                var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
                response = yield _delete_caldav_section (caldav_client);
            }

            if (response.status) {
                Services.Store.instance ().delete_section (this);
            }
        } else {
            Services.Store.instance ().delete_section (this);
            response = new HttpResponse () { status = true };
        }

        loading = false;
        return response;
    }

    public void archive_section (Gtk.Window window) {
        var dialog = new Adw.AlertDialog (
            _ ("Archive?"),
            _ ("This will archive %s and all its tasks.").printf (name)
        );

        dialog.add_response ("cancel", _ ("Cancel"));
        dialog.add_response ("archive", _ ("Archive"));
        dialog.close_response = "cancel";
        dialog.set_response_appearance ("archive", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present (window);

        dialog.response.connect ((response) => {
            if (response == "archive") {
                is_archived = true;
                Services.Store.instance ().archive_section (this);
            }
        });
    }

    public void unarchive_section () {
        is_archived = false;
        Services.Store.instance ().archive_section (this);
    }

    public bool was_archived () {
        if (project.is_archived) {
            return true;
        }

        return is_archived;
    }

    public string to_vtodo () {
        ICal.Component ical = new ICal.Component.vtodo ();
        ical.set_uid (id);
        ical.set_dtstamp (new ICal.Time.current_with_zone (ICal.Timezone.get_utc_timezone ()));
        ical.set_summary (CALDAV_PREFIX + name);
        ical.set_status (ICal.PropertyStatus.NEEDSACTION);

        return "%s%s%s".printf (
            "BEGIN:VCALENDAR\nVERSION:2.0\nPRODID:-//Planify App (https://github.com/alainm23/planify)\n",
            ical.as_ical_string (),
            "END:VCALENDAR\n"
        );
    }

    public void patch_from_vtodo (string data, string _ical_url) {
        ICal.Component ical = ICal.Parser.parse_string (data);
        id = ical.get_uid ();
        var summary = ical.get_summary ();
        if (summary != null && summary.has_prefix (CALDAV_PREFIX)) {
            name = summary.substring (CALDAV_PREFIX.length).strip ();
        } else {
            name = summary ?? "";
        }
        extra_data = Util.generate_extra_data (_ical_url, "", ical.as_ical_string ());
    }

    public static bool is_vtodo_section (string summary) {
        if (CALDAV_PREFIX == null) {
            return false;
        }
        return summary != null && summary.has_prefix (CALDAV_PREFIX);
    }

    private async HttpResponse _delete_caldav_section (Services.CalDAV.CalDAVClient caldav_client) {
        try {
            foreach (Objects.Item item in items) {
                yield delete_item_caldav_recursive (item, caldav_client);
            }
        } catch (Error e) {
            return new HttpResponse () { error = e.message };
        }

        return yield caldav_client.delete_section (this);
    }

    private async void delete_item_caldav_recursive (Objects.Item item, Services.CalDAV.CalDAVClient caldav_client) throws Error {
        foreach (Objects.Item subitem in Services.Store.instance ().get_subitems (item)) {
            yield delete_item_caldav_recursive (subitem, caldav_client);
        }

        yield caldav_client.delete_item (item);
    }
}
