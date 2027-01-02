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

public class Objects.Project : Objects.BaseObject {
    public bool freeze_update { get; set; default = false; }
    public string parent_id { get; set; default = ""; }
    public string due_date { get; set; default = ""; }
    public string emoji { get; set; default = ""; }
    public string description { get; set; default = ""; }
    public ProjectIconStyle icon_style { get; set; default = ProjectIconStyle.PROGRESS; }
    public SourceType backend_type { get; set; default = SourceType.NONE; }
    public bool inbox_project { get; set; default = false; }
    public bool team_inbox { get; set; default = false; }
    public bool is_deleted { get; set; default = false; }
    public bool is_archived { get; set; default = false; }
    public bool is_favorite { get; set; default = false; }
    public bool shared { get; set; default = false; }
    public bool collapsed { get; set; default = false; }
    public bool inbox_section_hidded { get; set; default = false; }
    public string sync_id { get; set; default = ""; }
    public string source_id { get; set; default = SourceType.LOCAL.to_string (); }
    public string calendar_url { get; set; default = ""; }
    public string calendar_source_uid { get; set; default = ""; }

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
        // Not the same as an id above 0: a board created offline has the id 0 until it is sent.
        has_deck_board = json.has_member ("deck_board_id");
        _deck_board_id = (int) json.get_int_member_with_default ("deck_board_id", 0);
        extra_data_read = true;
    }

    private bool has_deck_board = false;
    private int _deck_board_id = 0;
    public int deck_board_id {
        get {
            read_extra_data ();
            return _deck_board_id;
        }
    }

    public MarkdownSetting markdown_setting { get; set; default = MarkdownSetting.GLOBAL_DEFAULT; }

    public bool is_markdown_enabled {
        get {
            switch (markdown_setting) {
                case MarkdownSetting.ENABLED: return true;
                case MarkdownSetting.DISABLED: return false;
                default: return Services.Settings.get_default ().settings.get_boolean ("enable-markdown-formatting");
            }
        }
    }

    bool _show_completed = false;
    public bool show_completed {
        get {
            return _show_completed;
        }

        set {
            _show_completed = value;
            show_completed_changed ();
        }
    }

    ProjectViewStyle _view_style = ProjectViewStyle.LIST;
    public ProjectViewStyle view_style {
        get {
            return _view_style;
        }

        set {
            _view_style = value;
            view_style_changed ();
        }
    }

    SortedByType _sorted_by = SortedByType.MANUAL;
    public SortedByType sorted_by {
        get {
            return _sorted_by;
        }

        set {
            _sorted_by = value;
            sorted_by_changed ();
        }
    }

    SortOrderType _sort_order = SortOrderType.ASC;
    public SortOrderType sort_order {
        get {
            return _sort_order;
        }

        set {
            _sort_order = value;
            sort_order_changed ();
        }
    }

    public SourceType source_type {
        get {
            Objects.Source? project_source = source;
            if (project_source != null) {
                return project_source.source_type;
            }

            // Sin fuente ni tipo persistido, el proyecto se trata como local (comportamiento previo).
            return backend_type == SourceType.NONE ? SourceType.LOCAL : backend_type;
        }
    }

    Objects.Source ? _source;
    public new Objects.Source source {
        get {
            _source = Services.Store.instance ().get_source (source_id);
            return _source;
        }
    }

    string _color_hex;
    public string color_hex {
        get {
            _color_hex = Util.get_default ().get_color (color);
            return _color_hex;
        }
    }

    public int child_order { get; set; default = 0; }

    string _view_id;
    public new string view_id {
        get {
            _view_id = "project-%s".printf (id_string);
            return _view_id;
        }
    }

    string _parent_id_string;
    public string parent_id_string {
        get {
            _parent_id_string = parent_id.to_string ();
            return _parent_id_string;
        }
    }

    string _short_name;
    public string short_name {
        get {
            _short_name = Util.get_default ().get_short_name (name);
            return _short_name;
        }
    }

    public bool is_inbox_project {
        get {
            return id == Services.Settings.get_default ().settings.get_string ("local-inbox-project-id");
        }
    }

    Gee.ArrayList<Objects.Section> _sections = null;
    public Gee.ArrayList<Objects.Section> sections {
        get {
            if (_sections == null) {
                _sections = Services.Store.instance ().get_sections_by_project (this);
            }

            return _sections;
        }
    }

    Gee.ArrayList<Objects.Item> _items;
    public Gee.ArrayList<Objects.Item> items {
        get {
            _items = Services.Store.instance ().get_items_by_baseobject (this);
            _items.sort ((a, b) => {
                int comparison = a.child_order - b.child_order;
                return sort_order == SortOrderType.ASC ? comparison : -comparison;
            });

            return _items;
        }
    }

    Gee.ArrayList<Objects.Item> _items_checked;
    public Gee.ArrayList<Objects.Item> items_checked {
        get {
            _items_checked = Services.Store.instance ().get_items_checked_by_project (this);
            return _items_checked;
        }
    }

    Gee.ArrayList<Objects.Item> _all_items;
    public Gee.ArrayList<Objects.Item> all_items {
        get {
            _all_items = Services.Store.instance ().get_items_by_project (this);
            return _all_items;
        }
    }

    Gee.ArrayList<Objects.Item> _items_pinned;
    public Gee.ArrayList<Objects.Item> items_pinned {
        get {
            _items_pinned = Services.Store.instance ().get_items_by_project_pinned (this);
            return _items_pinned;
        }
    }

    Gee.ArrayList<Objects.Project> _subprojects;
    private Gee.ArrayList<Objects.Project> subprojects {
        get {
            _subprojects = Services.Store.instance ().get_subprojects (this);
            return _subprojects;
        }
    }

    // The Store owns related models; a back-reference must not retain their child caches.
    GLib.WeakRef _parent = GLib.WeakRef (null);
    public Objects.Project parent {
        owned get {
            var related = (Objects.Project) _parent.get ();
            if (related == null || related.id != parent_id) {
                related = Services.Store.instance ().get_project (parent_id);
                _parent.set (related);
            }
            return related;
        }
    }

    public signal void section_added (Objects.Section section);
    public signal void item_added (Objects.Item item);
    public signal void item_deleted (Objects.Item item);
    public signal void show_completed_changed ();
    public signal void sort_order_changed ();
    public signal void sorted_by_changed ();
    public signal void section_sort_order_changed ();
    public signal void view_style_changed ();
    public signal void sync_started ();

    private bool _show_multi_select = false;
    public bool show_multi_select {
        set {
            _show_multi_select = value;
            show_multi_select_change ();
        }

        get {
            return _show_multi_select;
        }
    }

    public bool is_deck {
        get {
            if ("deck--board" in calendar_url.down ()) {
                return true;
            }

            read_extra_data ();
            return has_deck_board;
        }
    }

    public signal void loading_changed (bool value);
    public signal void show_multi_select_change ();

    construct {
        Services.EventBus.get_default ().checked_toggled.connect ((item) => {
            if (item.project_id == id) {
                count_update ();
            }
        });

        Services.Store.instance ().item_deleted.connect ((item) => {
            if (item.project_id == id) {
                count_update ();
            }
        });

        Services.Store.instance ().item_added.connect ((item) => {
            if (item.project_id == id) {
                count_update ();
            }
        });

        Services.EventBus.get_default ().item_moved.connect ((item, old_project_id) => {
            if (item.project_id == id || old_project_id == id) {
                count_update ();
            }
        });

        Services.Store.instance ().section_moved.connect ((section, old_project_id) => {
            if (section.project_id == id || old_project_id == id) {
                count_update ();
            }
        });

        Services.Store.instance ().item_archived.connect ((item) => {
            if (item.project_id == id) {
                count_update ();
            }
        });

        Services.Store.instance ().item_unarchived.connect ((item) => {
            if (item.project_id == id) {
                count_update ();
            }
        });
    }

    public Project.from_json (Json.Node node) {
        id = node.get_object ().get_string_member ("id");
        update_from_json (node);
        backend_type = SourceType.TODOIST;
    }

    public Project.from_google_tasklist_json (Json.Node node) {
        id = node.get_object ().get_string_member ("id");
        update_from_google_tasklist_json (node);
        backend_type = SourceType.GOOGLE_TASKS;
    }

    public Project.from_response (Services.CalDAV.WebDAVResponse response, string url) {
        id = Util.get_default ().generate_id (this); // THIS ID is INTERNAL and no longer used for requests
        calendar_url = url;
        update_from_response (response);
        backend_type = SourceType.CALDAV;
    }

    public void update_from_response (Services.CalDAV.WebDAVResponse response, bool update_sync_token = true) {
        var displayname = response.get_prop ("displayname");
        if (displayname != null) {
            name = displayname.text_content;
        }

        var calendar_color = response.get_prop ("calendar-color");
        if (calendar_color != null) {
            color = calendar_color.text_content;
        }

        if (update_sync_token) {
            var sync_token = response.get_prop ("sync-token");
            if (sync_token != null) {
                sync_id = sync_token.text_content;
            }
        }
    }

    public Project.from_import_json (Json.Node node) {
        id = node.get_object ().get_string_member ("id");
        name = node.get_object ().get_string_member ("name");
        color = node.get_object ().get_string_member ("color");
        backend_type = SourceType.parse (node.get_object ().get_string_member ("backend_type"));
        inbox_project = node.get_object ().get_boolean_member ("inbox_project");
        team_inbox = node.get_object ().get_boolean_member ("team_inbox");
        child_order = (int32) node.get_object ().get_int_member ("child_order");
        is_deleted = node.get_object ().get_boolean_member ("is_deleted");
        is_archived = node.get_object ().get_boolean_member ("is_archived");
        is_favorite = node.get_object ().get_boolean_member ("is_favorite");
        shared = node.get_object ().get_boolean_member ("shared");
        view_style = node.get_object ().get_string_member ("view_style") == "board" ? ProjectViewStyle.BOARD : ProjectViewStyle.LIST;
        sort_order = (int32) node.get_object ().get_int_member ("sort_order");
        parent_id = node.get_object ().get_string_member ("parent_id");
        collapsed = node.get_object ().get_boolean_member ("collapsed");
        icon_style = node.get_object ().get_string_member ("icon_style") == "progress" ? ProjectIconStyle.PROGRESS : ProjectIconStyle.EMOJI;
        emoji = node.get_object ().get_string_member ("emoji");
        show_completed = node.get_object ().get_boolean_member ("show_completed");
        description = node.get_object ().get_string_member ("description");
        due_date = node.get_object ().get_string_member ("due_date");

        if (node.get_object ().has_member ("source_id")) {
            source_id = node.get_object ().get_string_member ("source_id");
        }

        if (node.get_object ().has_member ("calendar_url")) {
            calendar_url = node.get_object ().get_string_member ("calendar_url");
        }

        if (node.get_object ().has_member ("markdown_setting")) {
            markdown_setting = MarkdownSetting.parse (node.get_object ().get_string_member ("markdown_setting"));
        }

        if (node.get_object ().has_member ("extra_data")) {
            extra_data = node.get_object ().get_string_member ("extra_data");
        }
    }

    public void update_from_json (Json.Node node) {
        name = node.get_object ().get_string_member ("name");

        if (!node.get_object ().get_null_member ("color")) {
            color = node.get_object ().get_string_member ("color");
        }

        if (!node.get_object ().get_null_member ("is_deleted")) {
            is_deleted = node.get_object ().get_boolean_member ("is_deleted");
        }

        if (!node.get_object ().get_null_member ("is_archived")) {
            is_archived = node.get_object ().get_boolean_member ("is_archived");
        }

        if (!node.get_object ().get_null_member ("is_favorite")) {
            is_favorite = node.get_object ().get_boolean_member ("is_favorite");
        }

        if (!node.get_object ().get_null_member ("child_order")) {
            child_order = (int32) node.get_object ().get_int_member ("child_order");
        }

        if (!node.get_object ().get_null_member ("parent_id")) {
            parent_id = node.get_object ().get_string_member ("parent_id");
        } else {
            parent_id = "";
        }

        if (node.get_object ().has_member ("team_inbox") && !node.get_object ().get_null_member ("team_inbox")) {
            team_inbox = node.get_object ().get_boolean_member ("team_inbox");
        }

        if (node.get_object ().has_member ("inbox_project") && !node.get_object ().get_null_member ("inbox_project")) {
            inbox_project = node.get_object ().get_boolean_member ("inbox_project");
        }

        if (node.get_object ().has_member ("description") && !node.get_object ().get_null_member ("description")) {
            description = node.get_object ().get_string_member ("description");
        }

        // Todoist API v1 renamed "shared" to "is_shared".
        if (node.get_object ().has_member ("is_shared")) {
            shared = node.get_object ().get_boolean_member ("is_shared");
        } else if (node.get_object ().has_member ("shared")) {
            shared = node.get_object ().get_boolean_member ("shared");
        }

        view_style = node.get_object ().get_string_member ("view_style") == "board" ?
                     ProjectViewStyle.BOARD : ProjectViewStyle.LIST;
    }

    public void update_from_google_tasklist_json (Json.Node node) {
        name = node.get_object ().get_string_member ("title");
    }

    public void update_local () {
        Services.Store.instance ().update_project (this);
    }

    public void update (bool use_timeout = true, bool show_loading = true) {
        if (update_timeout_id != 0) {
            GLib.Source.remove (update_timeout_id);
        }

        uint timeout = Constants.UPDATE_TIMEOUT;
        if (use_timeout) {
            timeout = 0;
        }

        update_timeout_id = Timeout.add (timeout, () => {
            update_timeout_id = 0;

            var type = source_type;
            if (type == SourceType.LOCAL || type == SourceType.GOOGLE_TASKS) {
                Services.Store.instance ().update_project (this);
            } else if (type == SourceType.TODOIST) {
                if (show_loading) {
                    loading = true;
                }

                Services.Todoist.get_default ().update.begin (this, (obj, res) => {
                    Services.Todoist.get_default ().update.end (res);
                    Services.Store.instance ().update_project (this);
                    loading = false;
                });
            } else if (type == SourceType.CALDAV) {
                if (show_loading) {
                    loading = true;
                }
                
                if (is_deck) {
                    Services.Deck.Core.get_default ().save_board.begin (this, (obj, res) => {
                        Services.Deck.Core.get_default ().save_board.end (res);
                        Services.Store.instance ().update_project (this);
                        loading = false;
                    });
                } else {
                    var caldav_client = Services.CalDAV.Core.get_default ().get_client (source);
                    caldav_client.update_project.begin (this, (obj, res) => {
                        caldav_client.update_project.end (res);
                        Services.Store.instance ().update_project (this);
                        loading = false;
                    });
                }
            }

            return GLib.Source.REMOVE;
        });
    }

    public Objects.Project ? add_subproject_if_not_exists (Objects.Project new_project) {
        Objects.Project ? return_value = null;
        lock (subprojects) {
            return_value = get_subproject (new_project.id);
            if (return_value == null) {
                new_project.set_parent (this);
                Services.Store.instance ().insert_project (new_project);
                return_value = new_project;
            }
            return return_value;
        }
    }

    public Objects.Project ? get_subproject (string id) {
        Objects.Project ? return_value = null;
        lock (_subprojects) {
            foreach (var project in subprojects) {
                if (project.id == id) {
                    return_value = project;
                    break;
                }
            }
        }
        return return_value;
    }

    public void set_parent (Objects.Project project) {
        _parent.set (project);
    }

    public Objects.Section add_section_if_not_exists (Objects.Section new_section) {
        Objects.Section ? return_value = null;
        lock (_sections) {
            return_value = get_section (new_section.id);
            if (return_value == null) {
                new_section.set_project (this);
                new_section.section_order = new_section.project.sections.size;
                add_section (new_section);
                Services.Store.instance ().insert_section (new_section);
                return_value = new_section;
            }
            return return_value;
        }
    }

    public Objects.Section ? get_section (string id) {
        Objects.Section ? return_value = null;
        lock (_sections) {
            foreach (var section in sections) {
                if (section.id == id) {
                    return_value = section;
                    break;
                }
            }
        }
        return return_value;
    }

    public void add_section (Objects.Section section) {
        // A null cache gets built from the Store the next time it's read.
        if (_sections == null || _sections.contains (section)) {
            return;
        }

        this._sections.add (section);
        section.deleted.connect (() => {
            _sections.remove (section);
        });
    }

    public void remove_section (Objects.Section section) {
        if (_sections != null) {
            _sections.remove (section);
        }
    }

    public void add_items_batched (Gee.ArrayList<Objects.Item> items) {
        var related_items = new Gee.ArrayList<Objects.Item> ();

        var batch_map = new Gee.HashMap<string, Objects.Item> ();
        foreach (var item in items) {
            batch_map[item.id] = item;
        }

        foreach (var item in items) {
            if (item.parent_id != "") {
                Objects.Item? parent_item = Services.Store.instance ().get_item (item.parent_id);
                if (parent_item == null) {
                    parent_item = batch_map.has_key (item.parent_id) ? batch_map[item.parent_id] : null;
                }
                if (parent_item != null) {
                    parent_item.add_item_if_not_exists (item);
                    related_items.add (item);
                }
            }
        }

        foreach (var item in related_items) {
            items.remove (item);
        }

        if (!Services.Store.instance ().insert_items_transaction (items)) {
            error ("Failed to insert items in transaction");
        }

        // Individual CalDAV inserts reconcile VALARMs after the task exists.
        // Subtasks were inserted separately above and are no longer in items.
        if (source_type == SourceType.CALDAV) {
            foreach (var item in items) {
                item.import_batched_reminders ();
            }
            foreach (var item in related_items) {
                item.import_batched_reminders ();
            }
        }
    }

    public Objects.Item add_item_if_not_exists (Objects.Item new_item, bool insert = true) {
        Objects.Item ? return_value = null;
        lock (_items) {
            return_value = get_item (new_item.id);
            if (return_value == null) {
                new_item.set_project (this);
                // A child waiting for its parent is not a project root.
                if (!new_item.has_parent) {
                    add_item (new_item);
                }
                Services.Store.instance ().insert_item (new_item, insert);
                return_value = new_item;
            }
            return return_value;
        }
    }

    public void add_item (Objects.Item item) {
        _items.add (item);
        item_added (item);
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

    public override string get_add_json (string temp_id, string uuid) {
        return get_update_json (uuid, temp_id);
    }

    public override string get_update_json (string uuid, string ? temp_id = null) {
        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("commands");
        builder.begin_array ();
        builder.begin_object ();

        // Set type
        builder.set_member_name ("type");
        builder.add_string_value (temp_id == null ? "project_update" : "project_add");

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

        builder.set_member_name ("name");
        builder.add_string_value (name);

        builder.set_member_name ("color");
        builder.add_string_value (color);

        builder.set_member_name ("is_collapsed");
        builder.add_boolean_value (collapsed);

        builder.set_member_name ("is_favorite");
        builder.add_boolean_value (is_favorite);

        if (parent_id != "") {
            builder.set_member_name ("parent_id");
            builder.add_string_value (parent_id);
        } else {
            builder.set_member_name ("parent_id");
            builder.add_null_value ();
        }

        builder.set_member_name ("description");
        builder.add_string_value (description);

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
        var builder = new Json.Builder ();
        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        builder.set_member_name ("name");
        builder.add_string_value (Util.get_default ().get_encode_text (name));

        builder.set_member_name ("color");
        builder.add_string_value (color);

        builder.set_member_name ("collapsed");
        builder.add_boolean_value (collapsed);

        builder.set_member_name ("is_favorite");
        builder.add_boolean_value (is_favorite);

        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public override string get_move_json (string uuid, string new_parent_id) {
        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("commands");
        builder.begin_array ();
        builder.begin_object ();

        // Set type
        builder.set_member_name ("type");
        builder.add_string_value ("project_move");

        builder.set_member_name ("uuid");
        builder.add_string_value (uuid);

        builder.set_member_name ("args");
        builder.begin_object ();

        builder.set_member_name ("id");
        builder.add_string_value (id);

        if (new_parent_id != "") {
            builder.set_member_name ("parent_id");
            builder.add_string_value (new_parent_id);
        } else {
            builder.set_member_name ("parent_id");
            builder.add_null_value ();
        }

        builder.end_object ();
        builder.end_object ();
        builder.end_array ();
        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);

        return generator.to_data (null);
    }

    public string to_string () {
        return """
        _________________________________
            ID: %s
            NAME: %s
            DESCRIPTION: %s
            COLOR: %s
            BACKEND TYPE: %s
            INBOX: %s
            TEAM INBOX: %s
            CHILD ORDER: %i
            DELETED: %s
            ARCHIVED: %s
            FAVORITE: %s
            SHARED: %s
            VIEW: %s
            SHOW COMPLETED: %s
            SORT ORDER: %i
            COLLAPSED: %s
            PARENT ID: %s
            SOURCE ID: %s
            Calendar URL: %s
            VIEW_ID: %s
        ---------------------------------
        """.printf (
            id,
            name,
            description,
            color,
            backend_type.to_string (),
            inbox_project.to_string (),
            team_inbox.to_string (),
            child_order,
            is_deleted.to_string (),
            is_archived.to_string (),
            is_favorite.to_string (),
            shared.to_string (),
            view_style.to_string (),
            show_completed.to_string (),
            sort_order,
            collapsed.to_string (),
            parent_id.to_string (),
            source_id,
            calendar_url,
            view_id
        );
    }

    protected override void recount () {
        if (freeze_update) {
            return;
        }

        var project_items = Services.Store.instance ().get_items_by_project (this);

        int pending_tasks = 0;
        int items_total = 0;
        int items_checked = 0;

        foreach (Objects.Item item in project_items) {
            bool archived = item.was_archived ();
            if (!item.checked && !archived) {
                pending_tasks++;
            }

            if (!is_archived && archived) {
                continue;
            }

            items_total++;
            if (item.checked) {
                items_checked++;
            }
        }

        _item_count = pending_tasks;
        _percentage = items_total == 0 ? 0.0 : (double) items_checked / (double) items_total;
        count_updated ();
    }

    public override int update_count () {
        if (_item_count == null) {
            count_update ();
        }
        return _item_count ?? 0;
    }

    public override double update_percentage () {
        if (_percentage == null) {
            count_update ();
        }
        return _percentage ?? 0.0;
    }

    public void share_markdown () {
        Gdk.Clipboard clipboard = Gdk.Display.get_default ().get_clipboard ();
        clipboard.set_text (to_markdown ());
        Services.EventBus.get_default ().send_toast (
            Util.get_default ().create_toast (_("The project was copied to the Clipboard."), 0)
        );
    }

    public void share_mail () {
        string uri = "";
        uri += "mailto:?subject=%s&body=%s".printf (name, to_markdown ());
        try {
            AppInfo.launch_default_for_uri (uri, null);
        } catch (Error e) {
            warning ("%s\n", e.message);
        }
    }

    private string to_markdown () {
        string text = "";
        text += "## %s\n".printf (name);

        foreach (Objects.Item item in items) {
            text += item.to_markdown ();
        }

        foreach (Objects.Section section in sections) {
            text += "\n";
            text += "### %s\n".printf (section.name);

            foreach (Objects.Item item in section.items) {
                text += item.to_markdown ();
            }
        }

        return text;
    }

    public void delete_project (Gtk.Window window) {
        var dialog = new Adw.AlertDialog (
            _("Delete Project %s?").printf (name),
            _("This can not be undone")
        );

        dialog.add_response ("cancel", _("Cancel"));
        dialog.add_response ("delete", _("Delete"));
        dialog.close_response = "cancel";
        dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present (window);

        dialog.response.connect ((response) => {
            if (response == "delete") {
                handle_project_deletion ();
            }
        });
    }

    private void handle_project_deletion () {
        delete_project_async.begin ((obj, res) => {
            HttpResponse response = delete_project_async.end (res);
            if (!response.status) {
                Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            }
        });
    }

    public async HttpResponse delete_project_async () {
        Objects.Source? project_source = source;
        if (project_source == null || project_source.source_type == SourceType.LOCAL) {
            yield Services.Store.instance ().delete_project (this);
            return new HttpResponse () { status = true };
        }

        loading = true;

        HttpResponse response;
        if (source_type == SourceType.TODOIST) {
            response = yield Services.Todoist.get_default ().delete (this);
        } else if (source_type == SourceType.GOOGLE_TASKS) {
            response = yield Services.GoogleTasks.get_default ().delete_list (this);
        } else if (source_type == SourceType.CALDAV && is_deck) {
            response = yield Services.Deck.Core.get_default ().delete_board (this);
        } else if (source_type == SourceType.CALDAV) {
            var caldav_client = Services.CalDAV.Core.get_default ().get_client (project_source);
            response = yield caldav_client.delete_project (this);
        } else {
            response = new HttpResponse () {
                status = true
            };
        }

        loading = false;

        if (response.status) {
            yield Services.Store.instance ().delete_project (this);
        }

        return response;
    }

    public void archive_project (Gtk.Window window) {
        var dialog = new Adw.AlertDialog (
            _("Archive?"),
            _("This will archive %s and all its tasks.").printf (name)
        );

        dialog.add_response ("cancel", _("Cancel"));
        dialog.add_response ("archive", _("Archive"));
        dialog.close_response = "cancel";
        dialog.set_response_appearance ("archive", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present (window);

        dialog.response.connect ((response) => {
            if (response == "archive") {
                is_archived = true;
                Services.Store.instance ().archive_project (this);
                if (is_deck) {
                    archive_deck_board (true);
                }
            }
        });
    }

    public void unarchive_project () {
        is_archived = false;
        Services.Store.instance ().archive_project (this);
        if (is_deck) {
            archive_deck_board (false);
        }
    }

    private void archive_deck_board (bool archived) {
        Services.Deck.Core.get_default ().save_board.begin (this, (obj, res) => {
            var response = Services.Deck.Core.get_default ().save_board.end (res);
            if (!response.status) {
                warning ("Failed to %s Deck board: %s", archived ? "archive" : "unarchive", response.error);
            }
        });
    }

    public Objects.Project duplicate () {
        var new_project = new Objects.Project ();
        new_project.name = name;
        new_project.due_date = due_date;
        new_project.color = color;
        new_project.emoji = emoji;
        new_project.description = description;
        new_project.icon_style = icon_style;
        new_project.backend_type = backend_type;
        new_project.source_id = source_id;

        return new_project;
    }
}

