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

public class Objects.Item : Objects.BaseObject {
    public string content { get; set; default = ""; }
    public string description { get; set; default = ""; }
    public string added_at { get; set; default = new GLib.DateTime.now_local ().to_string (); }
    public string completed_at { get; set; default = ""; }
    public string updated_at { get; set; default = ""; }
    public string calendar_event_uid { get; set; default = ""; }
    public string deadline_date { get; set; default = ""; }

    string _section_id = "";
    public string section_id {
        get { return _section_id; }
        set {
            _section_id = value;
            _section.set (null);
        }
    }

    string _project_id = "";
    public string project_id {
        get { return _project_id; }
        set {
            _project_id = value;
            _project.set (null);
        }
    }

    public static uint parent_revision = 0;

    string _parent_id = "";
    public string parent_id {
        get { return _parent_id; }
        set {
            if (_parent_id != value) {
                parent_revision++;
            }

            _parent_id = value;
            _parent.set (null);
        }
    }
    private string? _extra_data = "";
    public string extra_data {
        get {
            if (_extra_data == null) {
                _extra_data = Services.Database.get_default ().get_item_extra_data (id);
            }
            return _extra_data;
        }
        set {
            _extra_data = value;
            _extra_data_object = null;
            extra_data_parsed = false;
        }
    }

    // Store loads the searchable task fields up front, but CalDAV payloads are only
    // needed when a task is opened, edited or synced.
    public void defer_extra_data () {
        _extra_data = null;
        extra_data_parsed = false;
        _extra_data_object = null;
    }

    public ItemType item_type { get; set; default = ItemType.TASK; }
    public string responsible_uid { get; set; default = ""; }

    public Objects.DueDate due { get; set; default = new Objects.DueDate (); }
    public Gee.ArrayList<Objects.Label> labels { get; set; default = new Gee.ArrayList<Objects.Label> (); }

    public Gee.ArrayList<Objects.Label> get_labels_list () {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();

        foreach (Objects.Label label in labels) {
            return_value.add (label);
        }

        return return_value;
    }

    public int priority { get; set; default = Constants.PRIORITY_4; }

    public bool activate_name_editable { get; set; default = false; }

    string _short_content;
    public string short_content {
        get {
            _short_content = Util.get_default ().get_short_name (content);
            return _short_content;
        }
    }

    public string priority_icon {
        get {
            if (priority == Constants.PRIORITY_1) {
                return "planner-priority-1";
            } else if (priority == Constants.PRIORITY_2) {
                return "planner-priority-2";
            } else if (priority == Constants.PRIORITY_3) {
                return "planner-priority-3";
            } else {
                return "planner-flag";
            }
        }
    }

    public string priority_color {
        get {
            if (priority == Constants.PRIORITY_1) {
                return "#ff7066";
            } else if (priority == Constants.PRIORITY_2) {
                return "#ff9914";
            } else if (priority == Constants.PRIORITY_3) {
                return "#5297ff";
            } else {
                return "@text_color";
            }
        }
    }

    public string priority_text {
        get {
            if (priority == Constants.PRIORITY_1) {
                return _("Priority 1: high");
            } else if (priority == Constants.PRIORITY_2) {
                return _("Priority 2: medium");
            } else if (priority == Constants.PRIORITY_3) {
                return _("Priority 3: low");
            } else {
                return _("Priority 4: none");
            }
        }
    }

    public int child_order { get; set; default = 0; }
    public int day_order { get; set; default = 0; }
    public bool just_duplicated = false;
    public bool checked { get; set; default = false; }
    public bool is_deleted { get; set; default = false; }
    public bool is_trash { get; set; default = false; }

    private bool _collapsed = false;
    public bool collapsed {
        get {
            return _collapsed;
        }

        set {
            _collapsed = value;
            collapsed_change ();
        }
    }

    public bool pinned { get; set; default = false; }
    public string pinned_icon {
        get {
            return pinned ? "planner-pin-tack" : "planner-pinned";
        }
    }

    public bool completed {
        get {
            return checked;
        }
    }

    public bool has_due {
        get {
            return due != null && due.datetime != null;
        }
    }

    public bool has_time {
        get {
            if (due.datetime == null) {
                return false;
            }

            return Utils.Datetime.has_time (due.datetime);
        }
    }

    GLib.DateTime _completed_date;
    public GLib.DateTime completed_date {
        get {
            _completed_date = Utils.Datetime.get_date_from_string (completed_at);
            return _completed_date;
        }
    }

    public bool has_parent {
        get {
            return _parent_id != null && _parent_id != "";
        }
    }

    public bool has_section {
        get {
            return _section_id != null && _section_id != "";
        }
    }

    bool _show_item = true;
    public bool show_item {
        set {
            _show_item = value;
            show_item_changed ();
        }

        get {
            return _show_item;
        }
    }

    bool extra_data_parsed = false;
    Json.Object ? _extra_data_object = null;

    private Json.Object ? get_extra_data_object () {
        if (!extra_data_parsed) {
            _extra_data_object = Utils.JsonUtils.get_object (extra_data);
            extra_data_parsed = true;
        }

        return _extra_data_object;
    }

    private string get_extra_data_member (string member) {
        var json_object = get_extra_data_object ();

        if (json_object != null && json_object.has_member (member) && !json_object.get_null_member (member)) {
            return json_object.get_string_member (member);
        }

        return "";
    }

    string _ical_url = "";
    public string ical_url {
        get {
            var json_object = get_extra_data_object ();

            // Nothing writes "ics" any more; kept for databases written by older versions.
            if (json_object != null && json_object.has_member ("ics")) {
                _ical_url = "%s/%s".printf (project.calendar_url, json_object.get_string_member ("ics"));
            } else {
                _ical_url = get_extra_data_member ("ical_url");
            }
            return _ical_url;
        }
    }

    string _calendar_data = "";
    public string calendar_data {
        get {
            _calendar_data = get_extra_data_member ("calendar-data");
            return _calendar_data;
        }
    }

    string _etag = "";
    public string etag {
        get {
            _etag = get_extra_data_member ("etag");
            return _etag;
        }
    }

    // Last due date the server returned (YYYY-MM-DD), to send "due" only when it changes.
    public string google_due {
        owned get {
            return get_extra_data_member ("google_due");
        }
    }

    public string google_position {
        owned get {
            return get_extra_data_member ("google_position");
        }
    }

    GLib.DateTime _added_datetime;
    string _added_at_cached = "";
    public GLib.DateTime added_datetime {
        get {
            if (_added_at_cached != added_at) {
                _added_datetime = new GLib.DateTime.from_iso8601 (added_at, new GLib.TimeZone.local ());
                _added_at_cached = added_at;
            }
            return _added_datetime;
        }
    }

    GLib.DateTime _updated_datetime;
    string _updated_at_cached = "";
    public GLib.DateTime updated_datetime {
        get {
            if (_updated_at_cached != updated_at) {
                _updated_datetime = new GLib.DateTime.from_iso8601 (updated_at, new GLib.TimeZone.local ());
                _updated_at_cached = updated_at;
            }
            return _updated_datetime;
        }
    }

    GLib.DateTime? _deadline_datetime;
    string _deadline_date_cached = "";
    public GLib.DateTime? deadline_datetime {
        get {
            if (!has_deadline) {
                return null;
            }
            if (_deadline_date_cached != deadline_date) {
                _deadline_datetime = new GLib.DateTime.from_iso8601 (deadline_date, new GLib.TimeZone.local ());
                _deadline_date_cached = deadline_date;
            }
            return _deadline_datetime;
        }
    }

    public bool has_deadline {
        get {
            return deadline_date != "";
        }
    }

    Json.Builder _builder;
    public Json.Builder builder {
        get {
            if (_builder == null) {
                _builder = new Json.Builder ();
            }

            return _builder;
        }
    }

    // The Store owns related models; a back-reference must not retain their child caches.
    GLib.WeakRef _parent = GLib.WeakRef (null);
    public Objects.Item parent {
        owned get {
            var related = (Objects.Item) _parent.get ();
            if (related == null && _parent_id != null && _parent_id != "") {
                related = Services.Store.instance ().get_item (_parent_id);
                _parent.set (related);
            }
            return related;
        }
    }

    GLib.WeakRef _project = GLib.WeakRef (null);
    public Objects.Project project {
        owned get {
            var related = (Objects.Project) _project.get ();
            if (related == null && _project_id != null && _project_id != "") {
                related = Services.Store.instance ().get_project (_project_id);
                _project.set (related);
            }
            return related;
        }
    }

    GLib.WeakRef _section = GLib.WeakRef (null);
    public Objects.Section section {
        owned get {
            var related = (Objects.Section) _section.get ();
            if (related == null && _section_id != null && _section_id != "") {
                related = Services.Store.instance ().get_section (_section_id);
                _section.set (related);
            }
            return related;
        }
    }

    Gee.ArrayList<Objects.Item> _items;
    bool _items_loaded = false;
    public Gee.ArrayList<Objects.Item> items {
        get {
            if (!_items_loaded) {
                _items = Services.Store.instance ().get_subitems (this);
                _items.sort ((a, b) => {
                    if (a.child_order > b.child_order) return 1;
                    if (a.child_order == b.child_order) return 0;
                    return -1;
                });
                _items_loaded = true;
            }
            return _items;
        }
    }

    public void invalidate_subitems () {
        _items_loaded = false;
        _items = null;
        _items_uncomplete = null;
    }

    Gee.ArrayList<Objects.Item> _items_uncomplete;
    public Gee.ArrayList<Objects.Item> items_uncomplete {
        get {
            if (_items_uncomplete == null) {
                _items_uncomplete = Services.Store.instance ().get_subitems_uncomplete (this);
            }
            return _items_uncomplete;
        }
    }

    Gee.ArrayList<Objects.Reminder> _reminders;
    public Gee.ArrayList<Objects.Reminder> reminders {
        get {
            _reminders = Services.Store.instance ().get_reminders_by_item (this);
            return _reminders;
        }
    }

    Gee.ArrayList<Objects.Attachment> _attachments;
    public Gee.ArrayList<Objects.Attachment> attachments {
        get {
            _attachments = Services.Store.instance ().get_attachments_by_item (this);
            return _attachments;
        }
    }

    public signal void item_label_added (Objects.Label label);
    public signal void item_label_deleted (Objects.Label label);
    public signal void item_added (Objects.Item item);
    public signal void reminder_added (Objects.Reminder reminder);
    public signal void reminder_deleted (Objects.Reminder reminder);
    public signal void show_item_changed ();
    public signal void collapsed_change ();
    public signal void attachment_added (Objects.Attachment attachment);
    public signal void attachment_deleted (Objects.Attachment attachment);
    public signal void pin_updated ();

    public Item.from_json (Json.Node node) {
        id = node.get_object ().get_string_member ("id");
        project_id = node.get_object ().get_string_member ("project_id");
        content = node.get_object ().get_string_member ("content");
        description = node.get_object ().get_string_member ("description");
        checked = node.get_object ().get_boolean_member ("checked");
        priority = (int32) node.get_object ().get_int_member ("priority");
        is_deleted = node.get_object ().get_boolean_member ("is_deleted");
        added_at = node.get_object ().get_string_member ("added_at");
        labels = get_labels_from_json (node);
        child_order = (int32) node.get_object ().get_int_member ("child_order");

        if (!node.get_object ().get_null_member ("section_id")) {
            section_id = node.get_object ().get_string_member ("section_id");
        } else {
            section_id = "";
        }

        if (!node.get_object ().get_null_member ("parent_id")) {
            parent_id = node.get_object ().get_string_member ("parent_id");
        } else {
            parent_id = "";
        }

        if (!node.get_object ().get_null_member ("completed_at")) {
            completed_at = node.get_object ().get_string_member ("completed_at");
        } else {
            completed_at = "";
        }

        if (!node.get_object ().get_null_member ("due")) {
            due.update_from_todoist_json (node.get_object ().get_object_member ("due"));
        } else {
            due.reset ();
        }

        if (!node.get_object ().get_null_member ("responsible_uid")) {
            responsible_uid = node.get_object ().get_string_member ("responsible_uid");
        } else {
            responsible_uid = "";
        }

    }

    public void update_from_json (Json.Node node) {
        project_id = node.get_object ().get_string_member ("project_id");
        content = node.get_object ().get_string_member ("content");
        description = node.get_object ().get_string_member ("description");
        checked = node.get_object ().get_boolean_member ("checked");
        priority = (int32) node.get_object ().get_int_member ("priority");
        is_deleted = node.get_object ().get_boolean_member ("is_deleted");
        added_at = node.get_object ().get_string_member ("added_at");
        check_labels (get_labels_maps_from_json (node));
        child_order = (int32) node.get_object ().get_int_member ("child_order");

        if (!node.get_object ().get_null_member ("section_id")) {
            section_id = node.get_object ().get_string_member ("section_id");
        } else {
            section_id = "";
        }

        if (!node.get_object ().get_null_member ("parent_id")) {
            parent_id = node.get_object ().get_string_member ("parent_id");
        } else {
            parent_id = "";
        }

        if (!node.get_object ().get_null_member ("completed_at")) {
            completed_at = node.get_object ().get_string_member ("completed_at");
        } else {
            completed_at = "";
        }

        if (!node.get_object ().get_null_member ("due")) {
            due.update_from_todoist_json (node.get_object ().get_object_member ("due"));
        } else {
            due.reset ();
        }

        if (!node.get_object ().get_null_member ("responsible_uid")) {
            responsible_uid = node.get_object ().get_string_member ("responsible_uid");
        } else {
            responsible_uid = "";
        }
    }

    public Item.from_google_task_json (Json.Node node, string _project_id) {
        id = node.get_object ().get_string_member ("id");
        update_from_google_task_json (node, _project_id);
    }

    public void update_from_google_task_json (Json.Node node, string _project_id) {
        var object = node.get_object ();

        project_id = _project_id;
        section_id = "";
        content = google_string (object, "title");
        description = google_string (object, "notes");
        parent_id = google_string (object, "parent");
        checked = google_string (object, "status") == "completed";

        if (checked) {
            var completed = parse_google_datetime (google_string (object, "completed"));
            completed_at = (completed ?? new GLib.DateTime.now_local ()).to_string ();
        } else {
            completed_at = "";
        }

        string due_string = google_string (object, "due");
        if (due_string.length >= 10) {
            due.date = due_string.substring (0, 10);
        } else {
            due.reset ();
        }

        update_google_extra_data (node);
    }

    public void update_google_extra_data (Json.Node node) {
        var object = node.get_object ();
        string due_string = google_string (object, "due");

        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("google_position");
        builder.add_string_value (google_string (object, "position"));
        builder.set_member_name ("etag");
        builder.add_string_value (google_string (object, "etag"));
        builder.set_member_name ("google_due");
        builder.add_string_value (due_string.length >= 10 ? due_string.substring (0, 10) : "");
        builder.end_object ();

        var generator = new Json.Generator ();
        generator.set_root (builder.get_root ());
        extra_data = generator.to_data (null);
    }

    private static string google_string (Json.Object object, string member) {
        if (object.has_member (member) && !object.get_null_member (member)) {
            return object.get_string_member (member);
        }

        return "";
    }

    private static GLib.DateTime? parse_google_datetime (string value) {
        if (value == "") {
            return null;
        }

        var datetime = new GLib.DateTime.from_iso8601 (value, null);
        return datetime != null ? datetime.to_local () : null;
    }

    public Item.from_import_json (Json.Node node, Gee.ArrayList<Objects.Label> _labels = new Gee.ArrayList<Objects.Label> ()) {
        id = node.get_object ().get_string_member ("id");
        content = node.get_object ().get_string_member ("content");
        description = node.get_object ().get_string_member ("description");
        added_at = node.get_object ().get_string_member ("added_at");
        completed_at = node.get_object ().get_string_member ("completed_at");
        updated_at = node.get_object ().get_string_member ("updated_at");
        section_id = node.get_object ().get_string_member ("section_id");
        project_id = node.get_object ().get_string_member ("project_id");
        parent_id = node.get_object ().get_string_member ("parent_id");
        priority = (int32) node.get_object ().get_int_member ("priority");
        child_order = (int32) node.get_object ().get_int_member ("child_order");
        checked = node.get_object ().get_boolean_member ("checked");
        is_deleted = node.get_object ().get_boolean_member ("is_deleted");
        day_order = (int32) node.get_object ().get_int_member ("day_order");
        due.update_from_json (Services.Database.get_default ().get_due_parameter (node.get_object ().get_string_member ("due")));
        collapsed = node.get_object ().get_boolean_member ("collapsed");
        pinned = node.get_object ().get_boolean_member ("pinned");

        if (_labels.size <= 0) {
            labels = get_labels_from_json (node);
        } else {
            labels = get_labels_from_labels_json (node, _labels);
        }

        if (node.get_object ().has_member ("deadline_date")) {
            deadline_date = node.get_object ().get_string_member ("deadline_date");
        }

        if (node.get_object ().has_member ("item_type")) {
            item_type = ItemType.parse (node.get_object ().get_string_member ("item_type"));
        }

        if (node.get_object ().has_member ("extra_data")) {
            extra_data = node.get_object ().get_string_member ("extra_data");
        }
    }

    public Item.from_vtodo (string data, string _ical_url, string _project_id) {
        project_id = _project_id;
        patch_from_vtodo (data, _ical_url);
    }

    public void update_from_vtodo (string data, string _ical_url) {
        patch_from_vtodo (data, _ical_url, true);
    }

    private void patch_from_vtodo (string data, string _ical_url, bool is_update = false) {
        ICal.Component ical = ICal.Parser.parse_string (data);
        ICal.Component ? ical_vtodo = ical.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);

        id = ical.get_uid ();
        content = ical.get_summary ();

        if (ical.get_description () != null) {
            description = ical.get_description ();
        }

        ICal.Property ? priority_property = ical_vtodo.get_first_property (ICal.PropertyKind.PRIORITY_PROPERTY);
        if (priority_property != null) {
            int _priority = priority_property.get_priority ();
            if (_priority <= 0) {
                priority = Constants.PRIORITY_4;
            } else if (_priority >= 1 && _priority <= 4) {
                priority = Constants.PRIORITY_1;
            } else if (_priority == 5) {
                priority = Constants.PRIORITY_2;
            } else if (_priority > 5 && _priority <= 9) {
                priority = Constants.PRIORITY_3;
            } else {
                priority = Constants.PRIORITY_4;
            }
        } else {
            priority = Constants.PRIORITY_4;
        }

        // DTSTART + DUE: date and deadline. DUE alone: the date, or the deadline when Planify marked it so.
        // Without DTSTART, a DUE written by other apps stays the date, as before.
        var start_time = get_caldav_time (ical, ical_vtodo, ICal.PropertyKind.DTSTART_PROPERTY);
        var due_time = get_caldav_time (ical, ical_vtodo, ICal.PropertyKind.DUE_PROPERTY);
        bool has_start_time = start_time != null && !start_time.is_null_time ();
        bool has_due_time = due_time != null && !due_time.is_null_time ();
        bool due_is_deadline = has_due_time &&
            (has_start_time || find_x_property (ical_vtodo, DUE_IS_DEADLINE_PROPERTY) != null);

        string date_value = "";
        if (has_start_time) {
            date_value = Utils.Datetime.ical_to_date_time_local (start_time).to_string ();
        } else if (has_due_time && !due_is_deadline) {
            date_value = Utils.Datetime.ical_to_date_time_local (due_time).to_string ();
        }

        if (date_value != "") {
            due.date = date_value;
        } else if (is_update) {
            due.reset ();
        }

        if (due_is_deadline) {
            deadline_date = Utils.Datetime.ical_to_date_time_local (due_time).to_string ();
        } else if (is_update && calendar_has_deadline (calendar_data)) {
            // Only cleared when the server copy had one: deadlines set before they were synced
            // are still local, and are sent the next time the task is saved.
            deadline_date = "";
        }

        ICal.Property ? rrule_property = ical_vtodo.get_first_property (ICal.PropertyKind.RRULE_PROPERTY);
        if (rrule_property != null) {
            Utils.Datetime.recurrence_to_due (rrule_property.get_rrule (), due);
        }

        ICal.Property ? related_to_property = ical_vtodo.get_first_property (ICal.PropertyKind.RELATEDTO_PROPERTY);
        if (related_to_property != null) {
            string related_id = related_to_property.get_relatedto ();
            ICal.ParameterReltype reltype = ICal.ParameterReltype.PARENT;
            ICal.Parameter ? reltype_parameter = related_to_property.get_first_parameter (ICal.ParameterKind.RELTYPE_PARAMETER);

            if (reltype_parameter != null) {
                reltype = reltype_parameter.get_reltype ();
            }

            if (related_id == id) {
                warning ("Item/Task %s has a direct self-reference", id);
                parent_id = "";
                section_id = "";
            } else {
                // Check if RELATED-TO points to a section or a parent item
                Objects.Section ? related_section = Services.Store.instance ().get_section (related_id);
                if (related_section != null) {
                    section_id = related_id;
                    parent_id = "";
                } else if (reltype == ICal.ParameterReltype.PARENT) {
                    parent_id = related_id;
                    section_id = "";
                }
            }
        } else {
            parent_id = "";
        }

        ICal.Property ? percent_property = ical_vtodo.get_first_property (ICal.PropertyKind.PERCENTCOMPLETE_PROPERTY);
        bool is_percent_complete = percent_property != null && percent_property.get_percentcomplete () == 100;

        if (ical.get_status () == ICal.PropertyStatus.COMPLETED || is_percent_complete) {
            checked = true;
            ICal.Property ? completed_property = ical_vtodo.get_first_property (ICal.PropertyKind.COMPLETED_PROPERTY);
            if (completed_property != null) {
                completed_at = Utils.Datetime.get_date_only (
                    Utils.Datetime.ical_to_date_time_local (completed_property.get_completed ())
                ).to_string ();
            } else {
                completed_at = Utils.Datetime.get_date_only (new GLib.DateTime.now_local ()).to_string ();
            }
        } else {
            checked = false;
            completed_at = "";
        }

        ICal.Property ? sort_order_property = find_x_property (ical_vtodo, "X-APPLE-SORT-ORDER");
        if (sort_order_property != null) {
            var sort_order_str = sort_order_property.get_value_as_string ();
            if (sort_order_str != null) {
                child_order = int.parse (sort_order_str);
            }
        } else {
            // Items without an X-APPLE-SORT-ORDER must use the time in seconds
            // since 2001-01-01-00:00:00 (978307200L) as their sort order
           ICal.Property ? created_property = ical_vtodo.get_first_property (ICal.PropertyKind.CREATED_PROPERTY);
            if (created_property != null) {
                var create_time = (long) created_property.get_created ().as_timet ();
                child_order = (int)(create_time - 978307200L);
            } else {
                // TODO should probably emit a warning that manual sorting will not work?
            }
        }

        ICal.Property ? pinned_property = find_x_property (ical_vtodo, "X-PINNED");
        if (pinned_property != null) {
            var pinned_str = pinned_property.get_value_as_string ();
            if (pinned_str != null) {
                pinned = bool.parse (pinned_str);
            }
        } else {
            pinned = false;
        }

        extra_data = Util.generate_extra_data (_ical_url, "", data);

        if (is_update) {
            sync_reminders_from_vtodo (ical_vtodo);
        }

        #if WITH_EVOLUTION
        ECal.Component ecal = new ECal.Component.from_icalcomponent (ical_vtodo);

        if (is_update) {
            check_labels (get_labels_maps_from_caldav (ecal.get_categories_list ()));
        } else {
            labels = get_caldav_categories (ecal.get_categories_list ());
        }
        #endif
        // TODO: Reimplement without ECAL
    }

    private static ICal.Property ? find_x_property (ICal.Component component, string x_name) {
        ICal.Property ? prop = component.get_first_property (ICal.PropertyKind.X_PROPERTY);
        while (prop != null) {
            if (prop.get_x_name () == x_name) {
                return prop;
            }
            prop = component.get_next_property (ICal.PropertyKind.X_PROPERTY);
        }
        return null;
    }

    internal void import_batched_reminders () {
        var data = calendar_data;
        if (data == "") {
            return;
        }

        // A duplicate UID must not apply its alarms to the stored task.
        if (Services.Store.instance ().get_item (id) != this) {
            return;
        }
        var calendar = ICal.Parser.parse_string (data);
        var todo = calendar?.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        if (todo != null && todo.get_uid () == id &&
            todo.get_first_component (ICal.ComponentKind.VALARM_COMPONENT) != null) {
            sync_reminders_from_vtodo (todo);
        }
    }

    public void sync_reminders_from_vtodo (ICal.Component vtodo) {
        var server_datetimes = new Gee.HashSet<string> ();

        ICal.Component ? valarm = vtodo.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        while (valarm != null) {
            ICal.Property ? trigger_prop = valarm.get_first_property (ICal.PropertyKind.TRIGGER_PROPERTY);
            if (trigger_prop != null) {
                ICal.Parameter ? value_param = trigger_prop.get_first_parameter (ICal.ParameterKind.VALUE_PARAMETER);
                bool is_datetime = value_param != null && value_param.get_value () == ICal.ParameterValue.DATETIME;

                if (is_datetime) {
                    var trigger = trigger_prop.get_trigger ();
                    if (trigger != null) {
                        var trigger_time = trigger.get_time ();
                        if (!trigger_time.is_null_time ()) {
                            var dt = Utils.Datetime.ical_to_date_time_local (trigger_time);
                            // Past alarms still count as present on the server, so a
                            // fired reminder kept for a recurring task isn't deleted.
                            // A rescheduled timer may store the same instant with a different offset.
                            server_datetimes.add (dt.to_utc ().to_string ());

                            if (dt.compare (new GLib.DateTime.now_local ()) > 0) {
                                var reminder = new Objects.Reminder ();
                                reminder.item_id = id;
                                // Without an id, every imported reminder shared the same "" key.
                                reminder.id = Util.get_default ().generate_id (reminder);
                                reminder.reminder_type = ReminderType.ABSOLUTE;
                                reminder.due.date = dt.to_string ();
                                add_reminder_if_not_exists (reminder, id != "");
                            }
                        }
                    }
                }
            }
            valarm = vtodo.get_next_component (ICal.ComponentKind.VALARM_COMPONENT);
        }

        // Iterate over a copy: deleting a reminder emits signals that rebuild the list.
        var current = new Gee.ArrayList<Objects.Reminder> ();
        current.add_all (reminders);
        foreach (var existing in current) {
            if (existing.reminder_type == ReminderType.ABSOLUTE && existing.datetime != null &&
                !server_datetimes.contains (existing.datetime.to_utc ().to_string ())) {
                Services.Store.instance ().delete_reminder (existing, false);
            }
        }
    }

    private Gee.ArrayList<Objects.Label> get_caldav_categories (GLib.SList<string> categories_list) {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();

        foreach (string category in categories_list) {
            Objects.Label label = Services.Store.instance ().get_label_by_name (category, true, project.source_id);
            if (label == null) {
                label = new Objects.Label ();
                label.id = Util.get_default ().generate_id (label);
                label.name = category;
                label.color = Util.get_default ().get_random_color ();
                label.source_id = project.source_id;
                Services.Store.instance ().insert_label (label);
            }

            return_value.add (label);
        }

        return return_value;
    }

    // Takes the fields another process (the CLI) may have saved for this task.
    public void update_from_item (Objects.Item saved) {
        content = saved.content;
        description = saved.description;
        priority = saved.priority;
        due.update_from_json (Services.Database.get_default ().get_due_parameter (saved.due.to_string ()));
        deadline_date = saved.deadline_date;
        checked = saved.checked;
        completed_at = saved.completed_at;
        pinned = saved.pinned;
        project_id = saved.project_id;
        section_id = saved.section_id;
        parent_id = saved.parent_id;
        child_order = saved.child_order;
        day_order = saved.day_order;
        updated_at = saved.updated_at;
        // Holds the server's etag after the CLI sent the change; a stale one gives conflicts.
        extra_data = saved.extra_data;

        var saved_labels = new Gee.HashMap<string, Objects.Label> ();
        foreach (Objects.Label label in saved.labels) {
            if (label != null) {
                saved_labels[label.id] = label;
            }
        }
        check_labels (saved_labels);
    }

    public void check_labels (Gee.HashMap<string, Objects.Label> new_labels) {
        foreach (var entry in new_labels.entries) {
            if (get_label (entry.key) == null) {
                add_label_if_not_exists (entry.value);
            }
        }

        foreach (var label in get_labels_list ()) {
            if (!new_labels.has_key (label.id)) {
                delete_item_label (label.id);
            }
        }
    }

    public Gee.ArrayList<Objects.Label> get_labels_from_json (Json.Node node) {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();
        foreach (unowned Json.Node element in node.get_object ().get_array_member ("labels").get_elements ()) {
            Objects.Label label = Services.Store.instance ().get_label_by_name (element.get_string (), true, project.source_id);
            return_value.add (label);
        }
        return return_value;
    }

    public Gee.ArrayList<Objects.Label> get_labels_from_labels_json (Json.Node node, Gee.ArrayList<Objects.Label> labels_list) {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();
        foreach (unowned Json.Node element in node.get_object ().get_array_member ("labels").get_elements ()) {
            Objects.Label label = get_label_by_name (element.get_string (), labels_list);
            return_value.add (label);
        }
        return return_value;
    }

    private Objects.Label ? get_label_by_name (string name, Gee.ArrayList<Objects.Label> labels_list) {
        foreach (var label in labels_list) {
            if (label.name.down () == name.down ()) {
                return label;
            }
        }

        return null;
    }

    public Gee.HashMap<string, Objects.Label> get_labels_maps_from_json (Json.Node node) {
        Gee.HashMap<string, Objects.Label> return_value = new Gee.HashMap<string, Objects.Label> ();
        foreach (unowned Json.Node element in node.get_object ().get_array_member ("labels").get_elements ()) {
            Objects.Label label = Services.Store.instance ().get_label_by_name (element.get_string (), true, project.source_id);
            return_value[label.id] = label;
        }
        return return_value;
    }

    public Gee.HashMap<string, Objects.Label> get_labels_maps_from_caldav (GLib.SList<string> categories_list) {
        Gee.HashMap<string, Objects.Label> return_value = new Gee.HashMap<string, Objects.Label> ();

        foreach (string category in categories_list) {
            Objects.Label label = Services.Store.instance ().get_label_by_name (category, true, project.source_id);
            if (label == null) {
                label = new Objects.Label ();
                label.id = Util.get_default ().generate_id (label);
                label.name = category;
                label.color = Util.get_default ().get_random_color ();
                label.source_id = project.source_id;
                Services.Store.instance ().insert_label (label);
            }

            return_value[label.id] = label;
        }

        return return_value;
    }

    // Adds missing labels from the stored CATEGORIES; returns whether any were added.
    public bool restore_labels_from_calendar_data () {
        bool restored = false;

        #if WITH_EVOLUTION
        if (calendar_data == "" || project == null) {
            return false;
        }

        ICal.Component ? ical = ICal.Parser.parse_string (calendar_data);
        if (ical == null) {
            return false;
        }

        ICal.Component ? ical_vtodo = ical.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        if (ical_vtodo == null) {
            return false;
        }

        ECal.Component ecal = new ECal.Component.from_icalcomponent (ical_vtodo);
        foreach (Objects.Label label in get_labels_maps_from_caldav (ecal.get_categories_list ()).values) {
            if (get_label (label.id) == null) {
                add_label_if_not_exists (label);
                restored = true;
            }
        }
        #endif

        return restored;
    }

    public void set_section (Objects.Section section) {
        _section.set (section);
    }

    public void set_parent (Objects.Item item) {
        _parent.set (item);
    }

    /**
     * Whether this item may be dropped onto @target to become its subtask. Refuses the item
     * itself and any of this item's own descendants, which would make a cycle. A target in
     * another project is fine: the drop moves the item there first.
     */
    public bool can_become_subtask_of (Objects.Item target) {
        if (target.id == id) {
            return false;
        }

        var visited = new Gee.HashSet<string> ();
        for (Objects.Item ? ancestor = target.parent; ancestor != null; ancestor = ancestor.parent) {
            if (ancestor.id == id) {
                return false;
            }

            // A pre-existing cycle further up must not hang the walk.
            if (!visited.add (ancestor.id)) {
                break;
            }
        }

        return true;
    }

    public void set_project (Objects.Project project) {
        _project.set (project);
    }

    public override string get_add_json (string temp_id, string uuid) {
        return get_update_json (uuid, temp_id);
    }

    public string get_check_json (string uuid, string type, string? sync_token = null) {
        builder.reset ();

        builder.begin_object ();

        if (sync_token != null) {
            builder.set_member_name ("sync_token");
            builder.add_string_value (sync_token);
            builder.set_member_name ("resource_types");
            builder.begin_array ();
            builder.add_string_value ("items");
            builder.end_array ();
        }

        builder.set_member_name ("commands");

        builder.begin_array ();
        builder.begin_object ();

        // Set type
        builder.set_member_name ("type");
        builder.add_string_value (type);

        builder.set_member_name ("uuid");
        builder.add_string_value (uuid);

        builder.set_member_name ("args");
        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        builder.end_object ();
        builder.end_object ();
        builder.end_array ();
        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public void update_local () {
        Services.Store.instance ().update_item (this, "");
    }

    public void update (string update_id = "") {
        if (update_timeout_id != 0) {
            GLib.Source.remove (update_timeout_id);
        }

        update_timeout_id = Timeout.add (Constants.UPDATE_TIMEOUT, () => {
            update_timeout_id = 0;
            _do_update (update_id, false);
            return GLib.Source.REMOVE;
        });
    }

    public void update_async_timeout (string update_id = "") {
        if (update_timeout_id != 0) {
            GLib.Source.remove (update_timeout_id);
        }

        update_timeout_id = Timeout.add (Constants.UPDATE_TIMEOUT, () => {
            update_timeout_id = 0;
            _do_update (update_id, true);
            return GLib.Source.REMOVE;
        });
    }

    public void update_async (string update_id = "") {
        _do_update (update_id, true);
    }

    private void _do_update (string update_id, bool show_loading) {
        if (show_loading) loading = true;

        if (project.source_type == SourceType.LOCAL) {
            Services.Store.instance ().update_item (this, update_id);
            if (show_loading) loading = false;
        } else if (project.source_type == SourceType.TODOIST) {
            Services.Todoist.get_default ().update.begin (this, (obj, res) => {
                Services.Todoist.get_default ().update.end (res);
                Services.Store.instance ().update_item (this, update_id);
                if (show_loading) loading = false;
            });
        } else if (project.source_type == SourceType.GOOGLE_TASKS) {
            Services.GoogleTasks.get_default ().update_task.begin (this, (obj, res) => {
                HttpResponse response = Services.GoogleTasks.get_default ().update_task.end (res);

                if (response.status) {
                    Services.Store.instance ().update_item (this, update_id);
                } else {
                    Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
                }

                if (show_loading) loading = false;
            });
        } else if (project.source_type == SourceType.CALDAV) {
            if (project.is_deck) {
                _update_deck.begin (update_id);
            } else {
                var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
                caldav_client.add_item.begin (this, true, (obj, res) => {
                    HttpResponse response = caldav_client.add_item.end (res);

                    if (response.status) {
                        Services.Store.instance ().update_item (this, update_id);
                    } else if (response.error_code == 412) {
                        Services.EventBus.get_default ().send_conflict_toast (project.source);
                    }

                    if (show_loading) loading = false;
                });
            }
        }
    }

    public void update_pin (bool _pinned) {
        pinned = _pinned;
        _update_pin ();
    }

    private void _update_pin () {
        if (project.source_type == SourceType.CALDAV) {
            if (project.is_deck) {
                _update_deck.begin ("");
                Services.Store.instance ().update_item_pin (this);
            } else {
                loading = true;
                var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
                caldav_client.add_item.begin (this, true, (obj, res) => {
                    HttpResponse response = caldav_client.add_item.end (res);

                    if (response.status) {
                        Services.Store.instance ().update_item_pin (this);
                    }

                    loading = false;
                });
            }
        } else {
            Services.Store.instance ().update_item_pin (this);
        }
    }

    public Objects.Reminder ? add_reminder_if_not_exists (Objects.Reminder reminder, bool insert_db = true) {
        Objects.Reminder ? return_value = null;
        lock (_reminders) {
            return_value = get_reminder (reminder);
            if (return_value == null) {
                if (insert_db) {
                    Services.Store.instance ().insert_reminder (reminder);
                } else {
                    reminder_added (reminder);
                }

                _add_reminder (reminder);
            }
            return return_value;
        }
    }

    private Objects.Reminder ? get_reminder (Objects.Reminder reminder) {
        Objects.Reminder ? return_value = null;
        lock (_reminders) {
            // Use the getter: _reminders is null until the list is loaded (e.g. a task
            // that was never shown gets a new reminder during sync).
            // A null date compares equal to any other; a reminder without a time matches none.
            var reminder_datetime = reminder.datetime;
            foreach (var _reminder in reminders) {
                var other = _reminder.datetime;
                if (reminder_datetime != null && other != null && reminder_datetime.compare (other) == 0) {
                    return_value = _reminder;
                    break;
                }
            }
        }
        return return_value;
    }

    private void _add_reminder (Objects.Reminder reminder) {
        if (_reminders == null) {
            _reminders = new Gee.ArrayList<Objects.Reminder> ();
        }

        _reminders.add (reminder);
    }

    public Objects.Attachment ? add_attachment_if_not_exists (Objects.Attachment attachment) {
        Objects.Attachment ? return_value = null;
        lock (_attachments) {
            return_value = get_attachment (attachment);
            if (return_value == null) {
                Services.Store.instance ().insert_attachment (attachment);
                add_attachment (attachment);
            }

            return return_value;
        }
    }

    private Objects.Attachment ? get_attachment (Objects.Attachment attachment) {
        Objects.Attachment ? return_value = null;
        lock (_attachments) {
            foreach (var _attachment in _attachments) {
                if (_attachment.file_path == attachment.file_path) {
                    return_value = _attachment;
                    break;
                }
            }
        }

        return return_value;
    }

    private void add_attachment (Objects.Attachment attachment) {
        _attachments.add (attachment);
    }

    // Labels
    public Objects.Label add_label_if_not_exists (Objects.Label label) {
        Objects.Label ? return_value = null;
        return_value = get_label (label.id);
        if (return_value == null) {
            return_value = label;
            Services.Store.instance ().item_label_added (return_value);
            add_item_label (return_value);
        }

        return return_value;
    }

    public Objects.Label ? get_label (string id) {
        Objects.Label ? return_value = null;

        foreach (var label in labels) {
            if (label.id == id) {
                return_value = label;
                break;
            }
        }

        return return_value;
    }

    public bool has_label (string id) {
        if (get_label (id) == null) {
            return false;
        }

        return true;
    }

    public bool has_labels () {
        return labels.size > 0;
    }

    public void add_item_label (Objects.Label label) {
        if (labels == null) {
            labels = new Gee.ArrayList<Objects.Label> ();
        }

        labels.add (label);
        item_label_added (label);
    }

    public void clean_labels () {
        labels.clear ();
    }

    public Objects.Label ? delete_item_label (string id) {
        Objects.Label ? return_value = null;
        return_value = get_label (id);

        if (return_value != null) {
            labels.remove (return_value);

            Services.Store.instance ().item_label_deleted (return_value);
            item_label_deleted (return_value);
        }

        return return_value;
    }

    public string to_move_json (string type, string move_id) {
        builder.reset ();

        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        builder.set_member_name ("type");
        builder.add_string_value (type);

        builder.set_member_name (type);
        if (Services.Database.get_default ().curTempIds_exists (move_id)) {
            builder.add_string_value (Services.Database.get_default ().get_temp_id (move_id));
        } else {
            builder.add_string_value (move_id);
        }

        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public string get_move_item (string uuid, string type, string move_id) {
        builder.reset ();

        builder.begin_object ();
        builder.set_member_name ("commands");

        builder.begin_array ();
        builder.begin_object ();

        builder.set_member_name ("type");
        builder.add_string_value ("item_move");

        builder.set_member_name ("uuid");
        builder.add_string_value (uuid);

        builder.set_member_name ("args");
        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        builder.set_member_name (type);
        builder.add_string_value (move_id);

        builder.end_object ();
        builder.end_object ();
        builder.end_array ();
        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public override string get_update_json (string uuid, string ? temp_id = null) {
        builder.reset ();

        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("commands");
        builder.begin_array ();
        builder.begin_object ();

        builder.set_member_name ("type");
        builder.add_string_value (temp_id == null ? "item_update" : "item_add");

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

            if (parent_id != "") {
                builder.set_member_name ("parent_id");
                builder.add_string_value (parent_id);
            }

            if (section_id != "") {
                builder.set_member_name ("section_id");
                builder.add_string_value (section_id);
            }
        }

        builder.set_member_name ("content");
        builder.add_string_value (content);

        builder.set_member_name ("description");
        builder.add_string_value (description);

        builder.set_member_name ("child_order");
        builder.add_int_value (child_order);

        builder.set_member_name ("priority");
        if (priority == 0) {
            builder.add_int_value (Constants.PRIORITY_4);
        } else {
            builder.add_int_value (priority);
        }

        if (has_due) {
            builder.set_member_name ("due");
            builder.begin_object ();

            builder.set_member_name ("string");
            builder.add_string_value (Utils.Datetime.due_to_todoist_natural_language (due));

            builder.set_member_name ("date");
            builder.add_string_value (due.date);

            builder.end_object ();
        } else {
            builder.set_member_name ("due");
            builder.add_null_value ();
        }

        if (has_deadline) {
            builder.set_member_name ("deadline");
            builder.begin_object ();

            builder.set_member_name ("date");
            builder.add_string_value (Utils.Datetime.get_todoist_datetime_format (deadline_datetime));

            builder.end_object ();
        } else {
            builder.set_member_name ("deadline");
            builder.add_null_value ();
        }

        builder.set_member_name ("labels");
        builder.begin_array ();
        foreach (Objects.Label label in labels) {
            builder.add_string_value (label.name);
        }
        builder.end_array ();
        builder.end_object ();
        builder.end_object ();
        builder.end_array ();
        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);
        return generator.to_data (null);
    }

    public override string to_json () {
        builder.reset ();

        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        builder.set_member_name ("project_id");
        if (Services.Database.get_default ().curTempIds_exists (project_id)) {
            builder.add_string_value (Services.Database.get_default ().get_temp_id (project_id));
        } else {
            builder.add_string_value (project_id);
        }

        if (section_id != "") {
            builder.set_member_name ("section_id");
            if (Services.Database.get_default ().curTempIds_exists (section_id)) {
                builder.add_string_value (Services.Database.get_default ().get_temp_id (section_id));
            } else {
                builder.add_string_value (section_id);
            }
        }

        if (parent_id != "") {
            builder.set_member_name ("parent_id");
            if (Services.Database.get_default ().curTempIds_exists (parent_id)) {
                builder.add_string_value (Services.Database.get_default ().get_temp_id (parent_id));
            } else {
                builder.add_string_value (parent_id);
            }
        }

        builder.set_member_name ("content");
        builder.add_string_value (Util.get_default ().get_encode_text (content));

        builder.set_member_name ("description");
        builder.add_string_value (Util.get_default ().get_encode_text (description));

        builder.set_member_name ("priority");
        if (priority == 0) {
            builder.add_int_value (Constants.PRIORITY_4);
        } else {
            builder.add_int_value (priority);
        }

        if (has_due) {
            builder.set_member_name ("due");
            builder.begin_object ();

            builder.set_member_name ("date");
            builder.add_string_value (due.date);
            
            builder.set_member_name ("string");
            builder.add_string_value (Utils.Datetime.due_to_todoist_natural_language (due));

            builder.end_object ();
        } else {
            builder.set_member_name ("due");
            builder.add_null_value ();
        }

        builder.set_member_name ("labels");
        builder.begin_array ();
        foreach (Objects.Label label in labels) {
            builder.add_string_value (label.id);
        }
        builder.end_array ();
        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public string to_vtodo () {
        ICal.Component ical = new ICal.Component.vtodo ();
        ICal.Component ? original_calendar = calendar_data != "" ? ICal.Parser.parse_string (calendar_data) : null;
        ICal.Component ? original = original_calendar != null ?
            original_calendar.get_first_component (ICal.ComponentKind.VTODO_COMPONENT) : null;

        ical.set_uid (id);
        ical.set_dtstamp (new ICal.Time.current_with_zone (ICal.Timezone.get_utc_timezone ()));

        var added_datetime = new GLib.DateTime.from_iso8601 (added_at, new GLib.TimeZone.utc ());
        if (added_datetime != null) {
            #if IS_LIBICAL4
            ical.add_property (new ICal.Property.created (new ICal.Time.from_timet_with_zone ((time_t) added_datetime.to_unix (), false, ICal.Timezone.get_utc_timezone ())));
            #else
            ical.add_property (new ICal.Property.created (new ICal.Time.from_timet_with_zone ((time_t) added_datetime.to_unix (), 0, ICal.Timezone.get_utc_timezone ())));
            #endif
        }

        ical.set_summary (content);
        ical.set_description (description);

        if (pinned) {
            var pinned_property = new ICal.Property (ICal.PropertyKind.X_PROPERTY);
            pinned_property.set_x_name ("X-PINNED");
            pinned_property.set_x (pinned.to_string ());
            ical.add_property (pinned_property);
        }

        // With a deadline, the date is the start (DTSTART) and the deadline is DUE, as Nextcloud Tasks shows them.
        bool writes_deadline = has_deadline && deadline_datetime != null;
        if (has_due) {
            var date_kind = writes_deadline ? ICal.PropertyKind.DTSTART_PROPERTY : ICal.PropertyKind.DUE_PROPERTY;
            ical.add_property (build_caldav_time_property (date_kind, due.datetime, original_calendar, original));
        }

        if (writes_deadline) {
            ical.add_property (build_caldav_time_property (
                ICal.PropertyKind.DUE_PROPERTY, deadline_datetime, original_calendar, original
            ));

            if (!has_due) {
                var marker = new ICal.Property (ICal.PropertyKind.X_PROPERTY);
                marker.set_x_name (DUE_IS_DEADLINE_PROPERTY);
                marker.set_x ("TRUE");
                ical.add_property (marker);
            }
        }

        if (has_due) {
            if (due.is_recurring) {
                var rrule = new ICal.Recurrence ();

                if (due.recurrency_type == RecurrencyType.MINUTELY) {
                    rrule.set_freq (ICal.RecurrenceFrequency.MINUTELY_RECURRENCE);
                } else if (due.recurrency_type == RecurrencyType.HOURLY) {
                    rrule.set_freq (ICal.RecurrenceFrequency.HOURLY_RECURRENCE);
                } else if (due.recurrency_type == RecurrencyType.EVERY_DAY) {
                    rrule.set_freq (ICal.RecurrenceFrequency.DAILY_RECURRENCE);
                } else if (due.recurrency_type == RecurrencyType.EVERY_WEEK) {
                    rrule.set_freq (ICal.RecurrenceFrequency.WEEKLY_RECURRENCE);

                    Array<short> values = new Array<short> ();
                    short val;

                    if (due.recurrency_weeks != null && due.recurrency_weeks.split (",").length > 0) {
                        if (due.recurrency_weeks.contains ("1")) {
                            val = (short) 2;
                            values.append_val (val);
                        }

                        if (due.recurrency_weeks.contains ("2")) {
                            val = (short) 3;
                            values.append_val (val);
                        }

                        if (due.recurrency_weeks.contains ("3")) {
                            val = (short) 4;
                            values.append_val (val);
                        }

                        if (due.recurrency_weeks.contains ("4")) {
                            val = (short) 5;
                            values.append_val (val);
                        }

                        if (due.recurrency_weeks.contains ("5")) {
                            val = (short) 6;
                            values.append_val (val);
                        }

                        if (due.recurrency_weeks.contains ("6")) {
                            val = (short) 7;
                            values.append_val (val);
                        }

                        if (due.recurrency_weeks.contains ("7")) {
                            val = (short) 1;
                            values.append_val (val);
                        }
                    }

                    #if IS_LIBICAL4
                    rrule.set_by_array (ICal.RecurrenceByRule.BY_DAY, values);
                    #else
                    rrule.set_by_day_array (values);
                    #endif
                } else if (due.recurrency_type == RecurrencyType.EVERY_MONTH) {
                    rrule.set_freq (ICal.RecurrenceFrequency.MONTHLY_RECURRENCE);
                    if (due.recurrency_last_day_of_month) {
                        #if IS_LIBICAL4
                        var values = new GLib.Array<short> ();
                        short minus_one = -1;
                        values.append_val (minus_one);
                        rrule.set_by_array (ICal.RecurrenceByRule.BY_MONTH_DAY, values);
                        #else
                        var values = new GLib.Array<short> ();
                        short minus_one = -1;
                        short array_max = (short) ICal.RecurrenceArrayMaxValues.RECURRENCE_ARRAY_MAX;
                        values.append_val (minus_one);
                        values.append_val (array_max);
                        rrule.set_by_month_day_array (values);
                        #endif
                    }
                } else if (due.recurrency_type == RecurrencyType.EVERY_YEAR) {
                    rrule.set_freq (ICal.RecurrenceFrequency.YEARLY_RECURRENCE);
                }

                rrule.set_interval ((short) due.recurrency_interval);

                if (due.recurrency_count > 0) {
                    rrule.set_count (due.recurrency_count);
                }

                if (due.recurrency_end != "") {
                    ICal.Time until_icaltime = Utils.Datetime.datetimes_to_icaltime (
                        due.end_datetime,
                        null,
                        null
                    );

                    rrule.set_until (until_icaltime);
                }

                var rrule_property = new ICal.Property.rrule (rrule);
                ical.add_property (rrule_property);
            }
        }

        if (parent_id != "") {
            ical.add_property (new ICal.Property.relatedto (parent_id));
        } else if (section_id != "" && project.source_type == SourceType.CALDAV) {
            ical.add_property (new ICal.Property.relatedto (section_id));
        }

        if (checked) {
            ical.set_status (ICal.PropertyStatus.COMPLETED);
            ical.add_property (new ICal.Property.percentcomplete (100));
            // RFC requires Date-Time (https://datatracker.ietf.org/doc/html/rfc5545#section-3.8.2.1)
            // Nextcloud also accepted .today () which didn't include the Timezone, but Radicale and probably other CalDAV implementations want Date-Time
            #if IS_LIBICAL4
            ical.add_property (new ICal.Property.completed (new ICal.Time.from_timet_with_zone ((time_t) new GLib.DateTime.now_utc ().to_unix (), false, ICal.Timezone.get_utc_timezone ())));
            #else
            ical.add_property (new ICal.Property.completed (new ICal.Time.from_timet_with_zone ((time_t) new GLib.DateTime.now_utc ().to_unix (), 0, ICal.Timezone.get_utc_timezone ())));
            #endif
        } else {
            ical.set_status (ICal.PropertyStatus.NEEDSACTION);
        }

        var _priority = 0;
        if (priority == Constants.PRIORITY_4) {
            _priority = 0;
        } else if (priority == Constants.PRIORITY_1) {
            _priority = 1;
        } else if (priority == Constants.PRIORITY_2) {
            _priority = 5;
        } else if (priority == Constants.PRIORITY_3) {
            _priority = 9;
        } else {
            _priority = 0;
        }

        ical.add_property (new ICal.Property.priority (_priority));

        if (labels.size > 0) {
            ical.add_property (new ICal.Property.categories (get_labels_names (labels)));
        }

        var child_order_property = new ICal.Property (ICal.PropertyKind.X_PROPERTY);
        child_order_property.set_x_name ("X-APPLE-SORT-ORDER");
        child_order_property.set_x (child_order.to_string ());
        ical.add_property (child_order_property);

        var vtodo_string = ical.as_ical_string ();
        var valarms = build_valarm_strings (original);
        if (valarms != "") {
            int end = vtodo_string.last_index_of ("END:VTODO");
            vtodo_string = vtodo_string.splice (end, end, valarms);
        }

        var timezones = new StringBuilder ();
        if (original_calendar != null) {
            var timezone = original_calendar.get_first_component (ICal.ComponentKind.VTIMEZONE_COMPONENT);
            while (timezone != null) {
                timezones.append (timezone.as_ical_string ());
                timezone = original_calendar.get_next_component (ICal.ComponentKind.VTIMEZONE_COMPONENT);
            }
        }

        var result = "%s%s%s%s".printf (
            "BEGIN:VCALENDAR\nVERSION:2.0\nPRODID:-//Planify App (https://github.com/alainm23/planify)\n",
            timezones.str,
            vtodo_string,
            "END:VCALENDAR\n"
        );

        return result;
    }

    // Marks a DUE that holds a deadline without a date, so it isn't read back as the date.
    private const string DUE_IS_DEADLINE_PROPERTY = "X-PLANIFY-DUE-IS-DEADLINE";

    private static bool calendar_has_deadline (string data) {
        if (data == "") {
            return false;
        }

        ICal.Component ? calendar = ICal.Parser.parse_string (data);
        ICal.Component ? vtodo = calendar != null ?
            calendar.get_first_component (ICal.ComponentKind.VTODO_COMPONENT) : null;
        if (vtodo == null || vtodo.get_first_property (ICal.PropertyKind.DUE_PROPERTY) == null) {
            return false;
        }

        return vtodo.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY) != null ||
               find_x_property (vtodo, DUE_IS_DEADLINE_PROPERTY) != null;
    }

    private static ICal.Time ? get_caldav_time (ICal.Component calendar, ICal.Component vtodo, ICal.PropertyKind kind) {
        var property = vtodo.get_first_property (kind);
        if (property == null) {
            return null;
        }

        var time = kind == ICal.PropertyKind.DTSTART_PROPERTY ? property.get_dtstart () : property.get_due ();
        var tzid = property.get_first_parameter (ICal.ParameterKind.TZID_PARAMETER);
        if (tzid != null && !time.is_date ()) {
            var zone = calendar.get_timezone (tzid.get_tzid ()) ??
                ICal.Timezone.get_builtin_timezone (tzid.get_tzid ());
            if (zone != null) {
                time.set_timezone (zone);
            }
        }
        return time;
    }

    private static ICal.Property new_caldav_time_property (ICal.PropertyKind kind, ICal.Time time) {
        if (kind == ICal.PropertyKind.DTSTART_PROPERTY) {
            return new ICal.Property.dtstart (time);
        }

        return new ICal.Property.due (time);
    }

    // Keeps the server's property, or at least its time zone, when the value didn't change.
    private ICal.Property build_caldav_time_property (ICal.PropertyKind kind, GLib.DateTime date,
                                                      ICal.Component ? calendar, ICal.Component ? original) {
        bool has_time = Utils.Datetime.has_time (date);
        var time = Utils.Datetime.datetimes_to_icaltime (date, has_time ? date : null, null);
        if (original != null) {
            var original_time = get_caldav_time (calendar, original, kind);
            if (original_time != null && !original_time.is_null_time ()) {
                var property = original.get_first_property (kind);
                if (Utils.Datetime.ical_to_date_time_local (original_time).compare (date) == 0) {
                    return property.clone ();
                }

                var zone = original_time.get_timezone ();
                if (has_time && zone != null) {
                    #if IS_LIBICAL4
                    time = new ICal.Time.from_timet_with_zone ((time_t) date.to_unix (), false, zone);
                    #else
                    time = new ICal.Time.from_timet_with_zone ((time_t) date.to_unix (), 0, zone);
                    #endif
                    var tzid = property.get_first_parameter (ICal.ParameterKind.TZID_PARAMETER);
                    if (tzid != null) {
                        // TZID values contain local wall time, without a UTC suffix.
                        time.set_timezone (null);
                    }
                    var result = new_caldav_time_property (kind, time);
                    if (tzid != null) {
                        result.add_parameter (tzid.clone ());
                    }
                    return result;
                }
            }
        }
        return new_caldav_time_property (kind, time);
    }

    // Store only explicit edits alongside the cached version. A successful
    // upload or a fresh import replaces extra_data, retiring these changes.
    private const string ALARM_CHANGES = "alarm-changes";

    internal string? with_alarm_change (Objects.Reminder reminder, GLib.DateTime? previous, GLib.DateTime? next) {
        if (calendar_data == "") return null;
        var old = reminder.reminder_type == ReminderType.RELATIVE ? offset_alarm_time (reminder) : previous;
        if (old == null) return null;
        // Do not mutate the cached object before the database commits.
        var data = Utils.JsonUtils.get_object (extra_data);
        if (!data.has_member (ALARM_CHANGES)) data.set_object_member (ALARM_CHANGES, new Json.Object ());
        var changes = data.get_object_member (ALARM_CHANGES);
        if (!changes.has_member (reminder.id)) {
            var change = new Json.Object ();
            change.set_string_member ("from", old.to_utc ().format ("%Y%m%dT%H%M%SZ"));
            changes.set_object_member (reminder.id, change);
        }
        changes.get_object_member (reminder.id).set_string_member ("to", next == null ? "" : next.to_utc ().format ("%Y%m%dT%H%M%SZ"));
        var root = new Json.Node (Json.NodeType.OBJECT);
        root.set_object (data);
        return Json.to_string (root, false);
    }

    // Advance to the last physical line of an RFC 5545 content line.
    private static string alarm_line (string[] lines, ref int i) {
        var logical = new StringBuilder (lines[i]);
        while (i + 1 < lines.length && (lines[i + 1].has_prefix (" ") || lines[i + 1].has_prefix ("\t"))) {
            logical.append (lines[++i].substring (1));
        }
        return logical.str;
    }

    // A delivery timer is not an alarm definition. Several definitions can
    // share one timer, and past alarms may have no timer at all. Keep the
    // original lines: libical can turn an empty DESCRIPTION into X-LIC-ERROR.
    private Gee.ArrayList<string> calendar_alarms () {
        var alarms = new Gee.ArrayList<string> ();
        bool in_task = false;
        StringBuilder? alarm = null;
        var lines = calendar_data.replace ("\r\n", "\n").split ("\n");
        for (int i = 0; i < lines.length; i++) {
            // Delimiters can be folded too. Unfold only for comparison;
            // keep every physical line of the original component for output.
            int start = i;
            string line = alarm_line (lines, ref i);
            if (!in_task) {
                in_task = line.ascii_casecmp ("BEGIN:VTODO") == 0;
                continue;
            }
            if (line.ascii_casecmp ("END:VTODO") == 0) break;
            if (line.ascii_casecmp ("BEGIN:VALARM") == 0) alarm = new StringBuilder ();
            if (alarm == null) continue;
            for (int j = start; j <= i; j++) alarm.append (lines[j]).append ("\r\n");
            if (line.ascii_casecmp ("END:VALARM") == 0) {
                alarms.add (alarm.str);
                alarm = null;
            }
        }
        return alarms;
    }

    // Planify projects an offset timer as an absolute alarm. Follow its UID,
    // not an arbitrary alarm that happens to be at the task's due time.
    private GLib.DateTime? offset_alarm_time (Objects.Reminder reminder) {
        var calendar = ICal.Parser.parse_string (calendar_data);
        var todo = calendar?.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        if (todo == null || todo.get_uid () != id) return null;
        var alarm = todo.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        while (alarm != null) {
            if (alarm.get_uid () == reminder.id) {
                var trigger = alarm.get_first_property (ICal.PropertyKind.TRIGGER_PROPERTY);
                return trigger == null ? null : new GLib.DateTime.from_iso8601 (trigger.get_value_as_string (), null);
            }
            alarm = todo.get_next_component (ICal.ComponentKind.VALARM_COMPONENT);
        }

        // Older versions emitted a plain DISPLAY with no UID. Require the
        // previous offset and the original timed anchor, not the new date.
        var kind = todo.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY) != null ?
            ICal.PropertyKind.DTSTART_PROPERTY : ICal.PropertyKind.DUE_PROPERTY;
        var anchor = get_caldav_time (calendar, todo, kind);
        if (anchor == null || anchor.is_date () || anchor.is_null_time ()) return null;
        var old = Utils.Datetime.ical_to_date_time_local (anchor).add_minutes (-reminder.mm_offset);
        if (reminder.saved_time != null && !reminder.saved_time.equal (old)) return null;
        string trigger_line = "TRIGGER;VALUE=DATE-TIME:" + old.to_utc ().format ("%Y%m%dT%H%M%SZ");
        foreach (var raw in calendar_alarms ()) {
            var lines = raw.split ("\r\n");
            var logical = new Gee.ArrayList<string> ();
            for (int i = 0; i < lines.length - 1; i++) {
                logical.add (alarm_line (lines, ref i));
            }
            if (logical.size == 5 && logical.contains (trigger_line) && logical.contains ("ACTION:DISPLAY") &&
                logical.any_match ((line) => line.has_prefix ("DESCRIPTION:"))) return old;
        }
        return null;
    }

    // Apply edits to the original set, never to the result of a previous
    // edit: e.g. two recurring reminders may both move forward by a day.
    private Gee.HashMap<string, string> alarm_changes (Gee.Map<string, string> offsets) {
        var edits = new Gee.HashMap<string, string> ();
        var data = get_extra_data_object ();
        if (data.has_member (ALARM_CHANGES)) {
            var changes = data.get_object_member (ALARM_CHANGES);
            foreach (var key in changes.get_members ()) {
                var edit = changes.get_object_member (key);
                edits[edit.get_string_member ("from")] = edit.get_string_member ("to");
            }
        }
        foreach (var row in reminders) {
            if (row.datetime == null) continue;
            string stamp = row.datetime.to_utc ().format ("%Y%m%dT%H%M%SZ");
            if (row.reminder_type == ReminderType.RELATIVE) {
                var previous = offset_alarm_time (row);
                if (previous != null && !previous.equal (row.datetime)) {
                    string from = previous.to_utc ().format ("%Y%m%dT%H%M%SZ");
                    edits[from] = stamp;
                    offsets[from] = row.id;
                }
            } else if (edits[stamp] == "" && !edits.values.contains (stamp)) {
                // Deleted and re-added before the next save: keep its metadata.
                edits.unset (stamp);
            }
        }
        return edits;
    }

    private static string? move_alarm (string raw, string from, string to, string? uid) {
        var lines = raw.split ("\r\n");
        int begin = 0;
        alarm_line (lines, ref begin);
        for (int i = begin + 1; i < lines.length; i++) {
            int start = i;
            string line = alarm_line (lines, ref i);
            if (!line.ascii_up ().has_prefix ("TRIGGER;") || !line.has_suffix (":" + from)) continue;

            // Both UTC values have the same width. Walk the suffix backwards
            // across folds, leaving continuation whitespace and parameters intact.
            int remaining = to.length;
            for (int j = i; j >= start && remaining > 0; j--) {
                int count = int.min (remaining, lines[j].length - (j == start ? 0 : 1));
                remaining -= count;
                lines[j] = lines[j].substring (0, lines[j].length - count) + to.substring (remaining, count);
            }
            if (uid != null) {
                // A legacy offset needs its UID after the entire BEGIN line.
                lines[begin + 1] = new ICal.Property.uid (uid).as_ical_string () + lines[begin + 1];
            }
            return string.joinv ("\r\n", lines);
        }
        return null;
    }

    private string build_valarm_strings (ICal.Component? original) {
        var sb = new StringBuilder ();
        var represented = new Gee.HashSet<string> ();
        if (original != null) {
            var alarms = calendar_alarms ();
            var offsets = new Gee.HashMap<string, string> ();
            var edits = alarm_changes (offsets);
            var editable = new Gee.HashMap<string, int> ();
            for (int i = 0; i < alarms.size; i++) {
                var alarm = ICal.Parser.parse_string (alarms[i]);
                var trigger = alarm?.get_first_property (ICal.PropertyKind.TRIGGER_PROPERTY);
                var value = trigger?.get_first_parameter (ICal.ParameterKind.VALUE_PARAMETER);
                if (value == null || value.get_value () != ICal.ParameterValue.DATETIME) continue;
                var time = trigger.get_trigger ()?.get_time ();
                if (time == null || time.is_null_time ()) continue;
                // Match the importer's delivery time even for non-UTC input;
                // count it as occupied but do not edit the unsupported form.
                string stamp = Utils.Datetime.ical_to_date_time_local (time).to_utc ().format ("%Y%m%dT%H%M%SZ");
                // One delivery row cannot identify a particular duplicate.
                if (!represented.add (stamp)) {
                    editable.unset (stamp);
                    continue;
                }
                var action = alarm.get_first_property (ICal.PropertyKind.ACTION_PROPERTY);
                if (edits.has_key (stamp) && trigger.get_value_as_string () == stamp &&
                    alarm.count_errors () == 0 && action != null &&
                    action.get_action () == ICal.PropertyAction.DISPLAY &&
                    alarm.count_properties (ICal.PropertyKind.TRIGGER_PROPERTY) == 1 &&
                    alarm.count_properties (ICal.PropertyKind.ACTION_PROPERTY) == 1 &&
                    alarm.count_properties (ICal.PropertyKind.REPEAT_PROPERTY) == 0 &&
                    alarm.count_properties (ICal.PropertyKind.DURATION_PROPERTY) == 0) {
                    if (alarm.get_uid () != null) offsets.unset (stamp);
                    editable[stamp] = i;
                }
            }
            represented.remove_all (editable.keys);
            foreach (var entry in editable.entries) {
                int index = entry.value;
                string to = edits[entry.key];
                if (to == "") {
                    alarms[index] = "";
                } else {
                    var moved = move_alarm (alarms[index], entry.key, to, offsets[entry.key]);
                    if (moved == null) continue;
                    alarms[index] = moved;
                    represented.add (to);
                }
            }
            foreach (var raw in alarms) sb.append (raw);
        }
        foreach (var reminder in reminders) {
            var dt = reminder.datetime;
            if (dt == null) continue;
            string stamp = dt.to_utc ().format ("%Y%m%dT%H%M%SZ");
            if (represented.contains (stamp)) continue;
            sb.append ("BEGIN:VALARM\r\n");
            if (reminder.reminder_type == ReminderType.RELATIVE) {
                sb.append (new ICal.Property.uid (reminder.id).as_ical_string ());
            }
            sb.append ("TRIGGER;VALUE=DATE-TIME:%s\r\n".printf (stamp));
            sb.append ("ACTION:DISPLAY\r\n");
            sb.append (new ICal.Property.description (content).as_ical_string ());
            sb.append ("END:VALARM\r\n");
        }
        return sb.str;
    }

    public Objects.Item add_item_if_not_exists (Objects.Item new_item, bool insert = true) {
        Objects.Item ? return_value = null;
        lock (_items) {
            return_value = get_item (new_item.id);
            if (return_value == null) {
                new_item.set_parent (this);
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
        invalidate_subitems ();
        // Invalidation clears the backing list. Rebuild it before appending.
        items.add (item);
    }

    public string to_clipboard_text () {
        var text = new StringBuilder ();

        text.append ("[%s] %s".printf (checked ? "x" : " ", content));

        if (priority != Constants.PRIORITY_4) {
            text.append (" (P%d)".printf (5 - priority));
        }

        if (has_due) {
            text.append (" · %s".printf (Utils.Datetime.get_relative_date_from_date (due.datetime)));
        }

        if (has_deadline) {
            text.append (" · %s %s".printf (_("Deadline:"), Utils.Datetime.get_relative_time_from_date (deadline_datetime)));
        }

        if (labels.size > 0) {
            var label_names = new StringBuilder ();
            foreach (Objects.Label label in labels) {
                if (label_names.len > 0) {
                    label_names.append (", ");
                }
                label_names.append (label.name);
            }
            text.append (" @%s".printf (label_names.str));
        }

        if (description != null && description.strip () != "") {
            text.append ("\n    %s".printf (description.strip ()));
        }

        return text.str;
    }

    public void copy_clipboard () {
        Gdk.Clipboard clipboard = Gdk.Display.get_default ().get_clipboard ();
        clipboard.set_text (to_clipboard_text ());
        Services.EventBus.get_default ().send_toast (
            Util.get_default ().create_toast (_("Task copied to clipboard"))
        );
    }

    public string get_ics_content () {
        return calendar_data != null && calendar_data != "" ? calendar_data : to_vtodo ();
    }

    public void export_ics (Gtk.Window window) {
        if (project.source_type != SourceType.CALDAV) return;

        var content = get_ics_content ();
        var file_dialog = new Gtk.FileDialog ();
        file_dialog.initial_name = "%s.ics".printf (id);

        var filter = new Gtk.FileFilter ();
        filter.add_pattern ("*.ics");
        filter.set_filter_name (_("iCalendar Files"));
        var filters = new ListStore (typeof (Gtk.FileFilter));
        filters.append (filter);
        file_dialog.filters = filters;
        file_dialog.default_filter = filter;

        file_dialog.save.begin (window, null, (obj, res) => {
            try {
                var file = file_dialog.save.end (res);
                if (!file.get_basename ().down ().has_suffix (".ics")) {
                    file = File.new_for_path (file.get_path () + ".ics");
                }
                var stream = file.replace (null, false, FileCreateFlags.NONE, null);
                stream.write (content.data, null);
                stream.close (null);
                Services.EventBus.get_default ().send_toast (
                    Util.get_default ().create_toast (_("Task exported successfully"))
                );
            } catch (Error e) {
                debug ("Error exporting .ics: %s", e.message);
            }
        });
    }

    public Objects.Item generate_copy () {
        var new_item = new Objects.Item ();
        new_item.id = Util.get_default ().generate_id (new_item);
        new_item.content = content;
        new_item.description = description;
        new_item.pinned = pinned;
        new_item.due = due;
        new_item.priority = priority;

        return new_item;
    }

    public Objects.Item duplicate () {
        var new_item = new Objects.Item ();
        new_item.content = content;
        new_item.description = description;
        new_item.due = due.duplicate ();
        new_item.pinned = pinned;
        new_item.priority = priority;
        new_item.labels = labels;
        new_item.item_type = item_type;
        return new_item;
    }

    public void delete_item () {
        delete_item_async.begin ((obj, res) => {
            HttpResponse response = delete_item_async.end (res);
            if (!response.status) {
                Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            }
        });
    }

    public async HttpResponse delete_item_async () {
        if (project.source_type == SourceType.LOCAL) {
            Services.Store.instance ().delete_item (this);
            return new HttpResponse () { status = true };
        }

        HttpResponse response;
        loading = true;

        if (project.source_type == SourceType.TODOIST) {
            response = yield Services.Todoist.get_default ().delete (this);
        } else if (project.source_type == SourceType.GOOGLE_TASKS) {
            response = yield Services.GoogleTasks.get_default ().delete_task (this);
        } else if (project.is_deck) {
            response = yield Services.Deck.Core.get_default ().delete_card (this);
        } else {
            response = yield delete_caldav ();
        }

        loading = false;

        if (response.status) {
            Services.Store.instance ().delete_item (this);
        }

        return response;
    }

    private async HttpResponse delete_caldav () {
        var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);

        try {
            yield delete_subitems_caldav (this, caldav_client);
        } catch (Error e) {
            return new HttpResponse () { error = e.message };
        }

        return yield caldav_client.delete_item (this);
    }

    private async void delete_subitems_caldav (Objects.Item item, Services.CalDAV.CalDAVClient caldav_client) throws Error {
        foreach (Objects.Item subitem in Services.Store.instance ().get_subitems (item)) {
            yield delete_subitems_caldav (subitem, caldav_client);

            var response = yield caldav_client.delete_item (subitem);

            if (!response.status) {
                throw new IOError.FAILED (response.error);
            }

            Services.Store.instance ().delete_item (subitem);
        }
    }

    public string get_labels_names (Gee.ArrayList<Objects.Label> labels) {
        string return_value = "";

        foreach (Objects.Label label in labels) {
            return_value += label.name.replace (",", "\\,") + ",";
        }

        if (return_value.length > 0) {
            return_value = return_value.substring (0, return_value.length - 1);
        }

        return return_value;
    }

    public void set_recurrency (Objects.DueDate duedate) {
        if (due.is_recurrency_equal (duedate)) {
            return;
        }

        due.recurrence_string = "";

        if (duedate.recurrency_type == RecurrencyType.MINUTELY ||
            duedate.recurrency_type == RecurrencyType.HOURLY) {
            if (!has_due) {
                due.date = Utils.Datetime.get_todoist_datetime_format (
                    new DateTime.now_local ()
                );
            }
        } else if (duedate.recurrency_type == RecurrencyType.EVERY_DAY ||
                   duedate.recurrency_type == RecurrencyType.EVERY_MONTH ||
                   duedate.recurrency_type == RecurrencyType.EVERY_YEAR) {
            if (!has_due) {
                due.date = Utils.Datetime.get_todoist_datetime_format (
                    Utils.Datetime.get_today_format_date ()
                );
            }
        } else if (duedate.recurrency_type == RecurrencyType.EVERY_WEEK) {
            if (duedate.has_weeks) {
                GLib.DateTime due_selected = Utils.Datetime.get_today_format_date ();
                if (has_due) {
                    due_selected = due.datetime;
                }

                int day_of_week = due_selected.get_day_of_week ();
                int next_day = Utils.Datetime.get_next_day_of_week_from_recurrency_week (due_selected, duedate);
                GLib.DateTime due_date = null;

                if (day_of_week == next_day) {
                    due_date = due_selected;
                } else {
                    due_date = Utils.Datetime.next_recurrency_week (due_selected, duedate);
                }

                due.date = Utils.Datetime.get_todoist_datetime_format (due_date);
            } else {
                if (!has_due) {
                    due.date = Utils.Datetime.get_todoist_datetime_format (
                        Utils.Datetime.get_today_format_date ()
                    );
                }
            }
        }

        due.is_recurring = duedate.is_recurring;
        due.recurrency_type = duedate.recurrency_type;
        due.recurrency_interval = duedate.recurrency_interval;
        due.recurrency_weeks = duedate.recurrency_weeks;
        due.recurrency_count = duedate.recurrency_count;
        due.recurrency_end = duedate.recurrency_end;

        update_async ("");
    }

    public async GLib.DateTime? update_next_recurrency () {
        GLib.DateTime base_datetime = due.datetime;

        if (due.recurrency_from_completion) {
            // Repeat from the completion date: anchor the next occurrence to today,
            // keeping the original due time-of-day so a task due at 09:00 stays at 09:00.
            var now = new GLib.DateTime.now_local ();
            base_datetime = new GLib.DateTime.local (
                now.get_year (),
                now.get_month (),
                now.get_day_of_month (),
                due.datetime.get_hour (),
                due.datetime.get_minute (),
                due.datetime.get_second ()
            );
        }

        GLib.DateTime previous_due = due.datetime;
        var next_recurrency = Utils.Datetime.next_recurrency (base_datetime, due);
        due.date = Utils.Datetime.get_todoist_datetime_format (next_recurrency);

        // Before saving, so CalDAV sends the reminders with their new time.
        shift_absolute_reminders (previous_due, due.datetime);
        shift_deadline (previous_due, due.datetime);

        if (due.end_type == RecurrencyEndType.AFTER) {
            due.recurrency_count = due.recurrency_count - 1;
        }

        foreach (Objects.Item subitem in Services.Store.instance ().get_subitems (this)) {
            if (subitem.checked) {
                bool old_checked = subitem.checked;
                subitem.checked = false;
                subitem.completed_at = "";
                subitem.update_async ();
                Services.EventBus.get_default ().checked_toggled (subitem, old_checked);
            }
        }

        if (project.source_type == SourceType.LOCAL) {
            Services.Store.instance ().update_item (this);
        } else if (project.source_type == SourceType.TODOIST) {
            loading = true;
            var response = yield Services.Todoist.get_default ().close_item (this);
            loading = false;
            if (response.status) {
                Services.Store.instance ().update_item (this);
            } else {
                return null;
            }
        } else if (project.source_type == SourceType.CALDAV) {
            loading = true;
            if (project.is_deck) {
                yield _update_deck ();
                Services.Store.instance ().update_item (this);
            } else {
                var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
                var response = yield caldav_client.add_item (this, true);
                if (response.status) {
                    Services.Store.instance ().update_item (this);
                } else {
                    loading = false;
                    return null;
                }
            }
            loading = false;
        }

        return due.datetime;
    }

    /*
     * Moves the fixed-time reminders with the task to its next occurrence, keeping
     * the same distance from the due date. Relative reminders follow the due date
     * on their own. Todoist keeps reminders on its server, so they are left alone.
     */
    private void shift_absolute_reminders (GLib.DateTime previous_due, GLib.DateTime next_due) {
        if (project.source_type == SourceType.TODOIST) {
            return;
        }

        foreach (Objects.Reminder reminder in reminders) {
            if (reminder.reminder_type != ReminderType.ABSOLUTE || reminder.due.datetime == null) {
                continue;
            }

            var offset = reminder.due.datetime.difference (previous_due);
            reminder.due.date = Utils.Datetime.get_todoist_datetime_format (next_due.add (offset));
            Services.Store.instance ().update_reminder (reminder);
        }
    }

    /*
     * Moves the deadline with the task to its next occurrence, by the same number
     * of days as the date, so it keeps the same distance from it. Counted in days
     * so a daylight saving change doesn't move it to another day.
     */
    private void shift_deadline (GLib.DateTime previous_due, GLib.DateTime next_due) {
        if (!has_deadline || deadline_datetime == null) {
            return;
        }

        var diff = Utils.Datetime.get_date_only (next_due).difference (Utils.Datetime.get_date_only (previous_due));
        int days = (int) ((diff >= 0 ? diff + TimeSpan.DAY / 2 : diff - TimeSpan.DAY / 2) / TimeSpan.DAY);

        if (days != 0) {
            deadline_date = deadline_datetime.add_days (days).to_string ();
        }
    }

    public void move (Objects.Project project, string _section_id, bool notify = true) {
        if (project.source_type == SourceType.CALDAV && project.is_deck) {
            loading = true;
            sensitive = false;

            if (project.id == project_id) {
                // Same board, just move between stacks
                string old_section = section_id;
                section_id = _section_id;
                move_deck.begin (old_section, (obj, res) => {
                    move_deck.end (res);
                    loading = false;
                    sensitive = true;
                });
            } else {
                // Different board: create on new, delete from old
                move_deck_cross_board.begin (project, _section_id, notify, (obj, res) => {
                    move_deck_cross_board.end (res);
                    loading = false;
                    sensitive = true;
                });
            }

            return;
        }

        move_to.begin (project, _section_id, notify);
    }

    /**
     * Moves the item to @project (not a Deck board), waiting for the backend. Returns whether
     * the move went through; on failure an error toast has already been shown.
     */
    public async bool move_to (Objects.Project project, string _section_id, bool notify = true) {
        if (project.source_type == SourceType.LOCAL && this.project.source_type != SourceType.GOOGLE_TASKS) {
            _move (project.id, _section_id, notify);
            return true;
        }

        if (project.source_type == SourceType.GOOGLE_TASKS || this.project.source_type == SourceType.GOOGLE_TASKS) {
            return yield move_google (project, _section_id, notify);
        }

        loading = true;
        sensitive = false;

        bool moved = false;
        if (project.source_type == SourceType.TODOIST) {
            string move_id = project.id;
            string move_type = "project_id";
            if (_section_id != "") {
                move_type = "section_id";
                move_id = _section_id;
            }

            var response = yield Services.Todoist.get_default ().move_item (this, move_type, move_id);
            if (response.status) {
                _move (project.id, _section_id, notify);
                moved = true;
            } else {
                Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            }
        } else if (project.source_type == SourceType.CALDAV) {
            moved = yield move_caldav_recursive (project, _section_id, notify);
        }

        loading = false;
        // A row that stays in view (All Tasks, or after an error) would otherwise stay greyed out.
        sensitive = true;
        return moved;
    }

    private async bool move_google (Objects.Project destination, string _section_id, bool notify = true) {
        if (destination.source_id != this.project.source_id) {
            yield Util.get_default ().move_backend_type_item (this, destination, "", notify);
            return true;
        }

        if (destination.id == project_id) {
            return true;
        }

        loading = true;
        sensitive = false;

        string old_project_id = project_id;
        var response = yield Services.GoogleTasks.get_default ().move_task (this, old_project_id, "", "", destination.id);

        loading = false;
        sensitive = true;

        if (!response.status) {
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            return false;
        }

        _move (destination.id, "", notify);
        
        Services.GoogleTasks.get_default ().sync.begin (destination.source);
        return true;
    }

    private async bool move_caldav_recursive (Objects.Project project, string _section_id, bool notify = true) {
        var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
        bool moved = false;

        try {
            // Each project is its own calendar: only MOVE the resource when the
            // project changes. Within the same project the URL stays the same, and
            // the server rejects a MOVE onto itself.
            bool same_project = project.id == project_id;

            if (!same_project) {
                var response = yield caldav_client.move_item (this, project);

                if (!response.status) {
                    throw new IOError.FAILED (response.error);
                }
            }

            // The section and parent are stored as RELATED-TO in the VTODO, so the
            // server copy has to be updated when either of them changes.
            string old_parent_id = this.parent_id;
            string old_section_id = this.section_id;
            if (old_parent_id != "" || old_section_id != _section_id) {
                parent_id = "";
                section_id = _section_id;
                var response = yield caldav_client.add_item (this, true);

                // _move () below sets the section and notifies the views with the old one.
                section_id = old_section_id;

                if (!response.status) {
                    parent_id = old_parent_id;
                    throw new IOError.FAILED (response.error);
                }

                if (old_parent_id != "") {
                    Services.EventBus.get_default ().item_moved (this, project_id, section_id, old_parent_id);
                }
            }

            if (!same_project) {
                yield move_all_subitems_caldav (this, project, caldav_client);
            }

            _move (project.id, _section_id, notify);
            moved = true;
        } catch (Error e) {
            Services.EventBus.get_default ().send_error_toast (0, e.message);
        }

        show_item = true;
        return moved;
    }

    private async void move_all_subitems_caldav (Objects.Item item, Objects.Project project, Services.CalDAV.CalDAVClient caldav_client) throws Error {
        foreach (Objects.Item subitem in Services.Store.instance ().get_subitems (item)) {
            var response = yield caldav_client.move_item (subitem, project);

            if (!response.status) {
                throw new IOError.FAILED (response.error);
            }

            yield move_all_subitems_caldav (subitem, project, caldav_client);
        }
    }

    private void _move (string _project_id, string _section_id, bool notify = true) {
        string old_project_id = this.project_id;
        string old_section_id = this.section_id;
        string old_parent_id = this.parent_id;

        this.project_id = _project_id;
        this.section_id = _section_id;
        this.parent_id = "";

        Services.Store.instance ().move_item (this, old_project_id, old_section_id, old_parent_id);
        Services.EventBus.get_default ().item_moved (this, old_project_id, old_section_id, old_parent_id);
        Services.EventBus.get_default ().drag_n_drop_active (old_project_id, false);

        if (notify) {
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("Moved to %s").printf (project.name))
            );
        }
    }

    public bool was_archived () {
        return was_archived_internal (null);
    }

    private bool was_archived_internal (Gee.Set<string>? visited) {
        if (has_parent && _parent_id != id) { // Check for direct self-reference
            var parent_item = parent;
            if (parent_item != null) {
                // Prevent infinite recursion with circular references; only tasks with a
                // parent need to keep track of where they have been.
                Gee.Set<string> seen = visited ?? new Gee.HashSet<string> ();
                if (seen.contains (id)) {
                    warning ("Item/Task %s has a circular reference", id);
                    return false;
                }

                seen.add (id);
                return parent_item.was_archived_internal (seen);
            }
        }

        if (has_section) {
            var section_item = section;
            if (section_item != null) {
                return section_item.was_archived ();
            }
        }

        var project_item = project;
        if (project_item != null) {
            return project_item.is_archived;
        }

        return false;
    }

    public bool exists_project (Objects.Project project) {
        return _project_id == project.id;
    }

    public string to_markdown (int level = 0) {
        string text = "%*s- %s%s%s\n".printf (level * 2, "", checked ? "[x]" : "[ ]", Utils.Datetime.get_markdown_format_date (this), content);

        foreach (Objects.Item item in items) {
            text += item.to_markdown (level + 1);
        }

        return text;
    }

    public void update_date (GLib.DateTime ? datetime) {
        due.date = datetime == null ? "" : Utils.Datetime.get_todoist_datetime_format (datetime);
        update_due (due);
    }

    public void update_due (Objects.DueDate duedate) {
        if (!duedate.is_recurring || duedate.recurrency_type == RecurrencyType.NONE
            || !due.is_recurrency_equal (duedate)) {
            due.recurrence_string = "";
        }
        
        due.date = duedate.date;
        due.is_recurring = duedate.is_recurring;
        due.recurrency_type = duedate.recurrency_type;
        due.recurrency_interval = duedate.recurrency_interval;
        due.recurrency_weeks = duedate.recurrency_weeks;
        due.recurrency_count = duedate.recurrency_count;
        due.recurrency_end = duedate.recurrency_end;
        due.recurrency_last_day_of_month = duedate.recurrency_last_day_of_month;


        if (Services.Settings.get_default ().get_boolean ("automatic-reminders-enabled") && has_time) {
            remove_all_relative_reminders ();

            var reminder = new Objects.Reminder ();
            reminder.mm_offset = Util.get_reminders_mm_offset ();
            reminder.reminder_type = ReminderType.RELATIVE;
            // The final update_async below saves both the date and the reminder.
            add_reminder_internal (reminder, false);
        }

        if (due.date == "") {
            due.reset ();
            remove_all_relative_reminders ();
        }

        if (!has_time) {
            remove_all_relative_reminders ();
        }

        update_async ("");
    }

    public void add_reminder (Objects.Reminder reminder) {
        add_reminder_internal (reminder, true);
    }

    private void add_reminder_internal (Objects.Reminder reminder, bool sync_caldav) {
        reminder.item_id = id;

        if (project.source_type == SourceType.TODOIST) {
            Services.Todoist.get_default ().add.begin (reminder, (obj, res) => {
                HttpResponse response = Services.Todoist.get_default ().add.end (res);
                loading = false;

                if (response.status) {
                    reminder.id = response.data;
                } else {
                    reminder.id = Util.get_default ().generate_id (reminder);
                }

                add_reminder_if_not_exists (reminder);
            });
        } else {
            reminder.id = Util.get_default ().generate_id (reminder);
            add_reminder_if_not_exists (reminder);

            if (sync_caldav && project.source_type == SourceType.CALDAV && !project.is_deck) {
                update_async ();
            }
        }
    }

    public void add_reminder_events (Objects.Reminder reminder) {
        Services.Store.instance ().reminder_added (reminder);
        Services.Store.instance ().reminders.add (reminder);
        reminder.item.reminder_added (reminder);
        _add_reminder (reminder);
    }

    private void remove_all_relative_reminders () {
        foreach (Objects.Reminder reminder in reminders) {
            if (reminder.reminder_type == ReminderType.RELATIVE) {
                reminder.delete ();
            }
        }
    }

    public async HttpResponse complete_item (bool old_checked, bool completion_only = true) {
        HttpResponse response = new HttpResponse ();

        if (project.source_type == SourceType.LOCAL) {
            Services.Store.instance ().complete_item (this, old_checked);
            response.status = true;

            return response;
        }

        if (project.source_type == SourceType.GOOGLE_TASKS) {
            loading = true;
            response = yield Services.GoogleTasks.get_default ().update_task (this);
            loading = false;

            // Google completes the subtasks together with their parent, but reopening a
            // parent leaves them as they are.
            if (response.status) {
                Services.Store.instance ().complete_item (this, old_checked, checked);
            }

            return response;
        }

        loading = true;

        if (project.source_type == SourceType.TODOIST) {
            response = yield Services.Todoist.get_default ().complete_item (this);
        } else if (project.source_type == SourceType.CALDAV && project.is_deck) {
            response = yield _complete_deck_item ();
        } else {
            var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
            response = yield caldav_client.complete_item (this, completion_only);
        }

        loading = false;

        if (response.status) {
            bool complete_subitems = project.source_type != SourceType.CALDAV;
            Services.Store.instance ().complete_item (this, old_checked, complete_subitems);
            if (project.source_type == SourceType.CALDAV) {
                foreach (Objects.Item subitem in Services.Store.instance ().get_subitems (this)) {
                    subitem.checked = checked;
                    subitem.completed_at = completed_at;
                    subitem.complete_item.begin (old_checked);
                }
            }
        } else if (response.error_code == 412) {
            loading = false;
            Services.EventBus.get_default ().send_conflict_toast (project.source);
        }

        return response;
    }

    public void update_labels (Gee.HashMap<string, Objects.Label> new_labels) {
        bool update = false;

        foreach (var entry in new_labels.entries) {
            if (get_label (entry.key) == null) {
                add_label_if_not_exists (entry.value);
                update = true;
            }
        }

        foreach (var label in get_labels_list ()) {
            if (!new_labels.has_key (label.id)) {
                delete_item_label (label.id);
                update = true;
            }
        }

        if (!update) {
            return;
        }

        update_async ();
    }

    public void to_string () {
        print ("_________________________________\n");
        print ("ID: %s\n", id);
        print ("Content: %s\n", content);
        print ("Description: %s\n", description);
        print ("Project ID: %s\n", project_id);
        print ("Section ID: %s\n", section_id);
        print ("Parent ID: %s\n", parent_id);
        print ("Priority: %d (%s)\n", priority, priority_text);
        print ("Checked: %s\n", checked ? "true" : "false");
        print ("Pinned: %s\n", pinned ? "true" : "false");
        print ("Has Due: %s\n", has_due ? "true" : "false");
        if (has_due) {
            print ("Due Date: %s\n", due.date);
        }
        print ("Child Order: %d\n", child_order);
        print ("Added At: %s\n", added_at);
        print ("Completed At: %s\n", completed_at);
        print ("Labels: %d\n", labels.size);
        foreach (var label in labels) {
            print ("  - %s\n", label.name);
        }
        print ("---------------------------------\n");
    }

    private async void _update_deck (string update_id = "") {
        var response = yield Services.Deck.Core.get_default ().save_card (this);
        if (response.status) {
            Services.Store.instance ().update_item (this, update_id);
        }

        loading = false;
    }


    private async HttpResponse _complete_deck_item () {
        return yield Services.Deck.Core.get_default ().save_card (this);
    }

    // Moves the card to the stack of its current section. The caller sets section_id first.
    public async void move_deck (string old_section_id) {
        var response = yield Services.Deck.Core.get_default ().move_card (this);
        if (response.status) {
            Services.Store.instance ().move_item (this, project_id, old_section_id, "");
            Services.EventBus.get_default ().item_moved (this, project_id, old_section_id, "");
        }
    }

    // Deck.Core creates the card on the target board and deletes the old one (or keeps
    // both steps for the next sync when offline), and moves the task locally.
    private async void move_deck_cross_board (Objects.Project target_project, string _section_id, bool notify) {
        string old_project_id = project_id;
        string old_section_id = section_id;

        var response = yield Services.Deck.Core.get_default ().move_card_to_board (this, target_project, _section_id);

        if (response.status) {
            Services.Store.instance ().move_item (this, old_project_id, old_section_id, "");
            Services.EventBus.get_default ().item_moved (this, old_project_id, old_section_id, "");
        } else {
            Services.EventBus.get_default ().send_error_toast (0, response.error);
        }
    }
}
