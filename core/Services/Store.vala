/*
 * Copyright © 2024 Alain M. (https://github.com/alainm23/planify)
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

public class Services.Store : GLib.Object {
    static GLib.Once<Services.Store> _instance;
    public static unowned Services.Store instance () {
        return _instance.once (() => {
            return new Services.Store ();
        });
    }

    public signal void source_added (Objects.Source source);
    public signal void source_deleted (Objects.Source source);
    public signal void source_updated (Objects.Source source);

    public signal void project_added (Objects.Project project);
    public signal void project_updated (Objects.Project project);
    public signal void project_deleted (Objects.Project project);
    public signal void project_archived (Objects.Project project);
    public signal void project_unarchived (Objects.Project project);

    public signal void label_added (Objects.Label label);
    public signal void label_updated (Objects.Label label);
    public signal void label_deleted (Objects.Label label);

    public signal void section_deleted (Objects.Section section);
    public signal void section_moved (Objects.Section section, string old_project_id);
    public signal void section_archived (Objects.Section section);
    public signal void section_unarchived (Objects.Section section);

    public signal void item_deleted (Objects.Item item);
    public signal void item_added (Objects.Item item, bool insert = true);
    public signal void item_updated (Objects.Item item, string update_id);
    public signal void item_archived (Objects.Item item);
    public signal void item_unarchived (Objects.Item item);
    public signal void item_pin_change (Objects.Item item);
    public signal void item_moved (Objects.Item item, string old_project_id, string old_section_id, string old_parent_id);

    public signal void item_label_added (Objects.Label label);
    public signal void item_label_deleted (Objects.Label label);

    public signal void reminder_added (Objects.Reminder reminder);
    public signal void reminder_deleted (Objects.Reminder reminder);
    public signal void reminder_updated (Objects.Reminder reminder);

    public signal void attachment_deleted (Objects.Attachment attachment);

    public signal void objects_changed (GLib.Type type);

    private Gee.HashMap<string, Gee.ArrayList<Objects.Item> > _items_by_project_cache = new Gee.HashMap<string, Gee.ArrayList<Objects.Item> > ();
    private Gee.ArrayList<string> _deleting_source_ids = new Gee.ArrayList<string> ();

    construct {
        // Dropping a task onto another task's row, and CalDAV/Todoist sync, reparent through
        // update_item () + this event rather than move_item (), so invalidate here too.
        Services.EventBus.get_default ().item_moved.connect ((item, old_project_id, old_section_id, old_parent_id) => {
            invalidate_parent_subitems (item, old_parent_id);
        });

        source_added.connect (() => objects_changed (typeof (Objects.Source)));
        source_updated.connect (() => objects_changed (typeof (Objects.Source)));
        source_deleted.connect (() => objects_changed (typeof (Objects.Source)));

        project_added.connect (() => objects_changed (typeof (Objects.Project)));
        project_updated.connect (() => objects_changed (typeof (Objects.Project)));
        project_deleted.connect (() => objects_changed (typeof (Objects.Project)));
        project_archived.connect (() => objects_changed (typeof (Objects.Project)));
        project_unarchived.connect (() => objects_changed (typeof (Objects.Project)));

        label_added.connect (() => objects_changed (typeof (Objects.Label)));
        label_updated.connect (() => objects_changed (typeof (Objects.Label)));
        label_deleted.connect (() => objects_changed (typeof (Objects.Label)));

        section_deleted.connect (() => objects_changed (typeof (Objects.Section)));
        section_moved.connect (() => objects_changed (typeof (Objects.Section)));
        section_archived.connect (() => objects_changed (typeof (Objects.Section)));
        section_unarchived.connect (() => objects_changed (typeof (Objects.Section)));

        item_added.connect (() => objects_changed (typeof (Objects.Item)));
        item_updated.connect (() => objects_changed (typeof (Objects.Item)));
        item_deleted.connect (() => objects_changed (typeof (Objects.Item)));
        item_archived.connect (() => objects_changed (typeof (Objects.Item)));
        item_unarchived.connect (() => objects_changed (typeof (Objects.Item)));

        reminder_added.connect (() => objects_changed (typeof (Objects.Reminder)));
        reminder_updated.connect (() => objects_changed (typeof (Objects.Reminder)));
        reminder_deleted.connect (() => objects_changed (typeof (Objects.Reminder)));

        attachment_deleted.connect (() => objects_changed (typeof (Objects.Attachment)));
    }

    Gee.ArrayList<Objects.Source> _sources = null;
    public Gee.ArrayList<Objects.Source> sources {
        get {
            if (_sources == null) {
                _sources = Services.Database.get_default ().get_sources_collection ();
            }

            return _sources;
        }
    }

    Gee.ArrayList<Objects.Project> _projects = null;
    public Gee.ArrayList<Objects.Project> projects {
        get {
            if (_projects == null) {
                _projects = Services.Database.get_default ().get_projects_collection ();
            }
            return _projects;
        }
    }

    Gee.ArrayList<Objects.Section> _sections = null;
    public Gee.ArrayList<Objects.Section> sections {
        get {
            if (_sections == null) {
                _sections = Services.Database.get_default ().get_sections_collection ();
            }
            return _sections;
        }
    }

    Gee.ArrayList<Objects.Item> _items = null;
    public Gee.ArrayList<Objects.Item> items {
        get {
            if (_items == null) {
                _items = Services.Database.get_default ().get_items_collection (false);
            }
            return _items;
        }
    }

    Gee.ArrayList<Objects.Label> _labels = null;
    public Gee.ArrayList<Objects.Label> labels {
        get {
            if (_labels == null) {
                _labels = Services.Database.get_default ().get_labels_collection ();
            }
            return _labels;
        }
    }

    Gee.ArrayList<Objects.Reminder> _reminders = null;
    public Gee.ArrayList<Objects.Reminder> reminders {
        get {
            if (_reminders == null) {
                _reminders = Services.Database.get_default ().get_reminders_collection ();
            }

            return _reminders;
        }
    }

    Gee.ArrayList<Objects.Attachment> _attachments = null;
    public Gee.ArrayList<Objects.Attachment> attachments {
        get {
            if (_attachments == null) {
                _attachments = Services.Database.get_default ().get_attachments_collection ();
            }

            return _attachments;
        }
    }

#if WITH_EVOLUTION
    public void setup_calendar_events () {
        Services.CalendarEvents.get_default ().components_removed.connect ((source, components) => {
            foreach (var component in components) {
                unowned ICal.Component ical = component.get_icalcomponent ();
                string event_uid = ical.get_uid ();
                
                foreach (var item in items) {
                    if (item.calendar_event_uid == event_uid) {
                        item.calendar_event_uid = "";
                        Services.Database.get_default ().update_item (item);
                        break;
                    }
                }
            }
        });
    }
#endif

    public bool is_database_empty () {
        return projects.size <= 0;
    }

    public void clear () {
        _sources = new Gee.ArrayList<Objects.Source> ();
        _projects = new Gee.ArrayList<Objects.Project> ();
        _sections = new Gee.ArrayList<Objects.Section> ();
        _items = new Gee.ArrayList<Objects.Item> ();
        _labels = new Gee.ArrayList<Objects.Label> ();
        _reminders = new Gee.ArrayList<Objects.Reminder> ();
        _reminders_by_item = null;
        _attachments = new Gee.ArrayList<Objects.Attachment> ();
        invalidate_item_indexes ();
        _items_by_project_cache.clear ();
        _deleting_source_ids.clear ();
    }

    public bool is_sources_empty () {
        return sources.size <= 0;
    }

    public Gee.ArrayList<Objects.BaseObject> get_collection_by_type (Objects.BaseObject base_object) {
        if (base_object is Objects.Project) {
            return projects;
        } else if (base_object is Objects.Section) {
            return sections;
        } else if (base_object is Objects.Item) {
            return items;
        } else if (base_object is Objects.Label) {
            return labels;
        }

        return new Gee.ArrayList<Objects.BaseObject> ();
    }

    /*
     *  Sources
     */

    public void insert_source (Objects.Source source) {
        source.child_order = sources.size + 1;
        if (Services.Database.get_default ().insert_source (source)) {
            sources.add (source);
            source_added (source);
        }
    }

    public async void delete_source (Objects.Source source) {
        if (_deleting_source_ids.contains (source.id)) {
            return;
        }
        _deleting_source_ids.add (source.id);

        var projects = get_projects_by_source (source.id);
        const int BATCH_SIZE = 5;
        
        for (int i = 0; i < projects.size; i += BATCH_SIZE) {
            var batch_end = int.min (i + BATCH_SIZE, projects.size);
            
            for (int j = i; j < batch_end; j++) {
                yield delete_project (projects[j]);
            }
            
            yield Util.nap (10);
        }
        
        if (Services.Database.get_default ().delete_source (source)) {
            foreach (Objects.Label label in get_labels_by_source (source.id)) {
                delete_label (label);
            }
            
            source.deleted ();
            source_deleted (source);
            _sources.remove (source);
        }

        _deleting_source_ids.remove (source.id);
    }
    
    public void update_source (Objects.Source source) {
        if (Services.Database.get_default ().update_source (source)) {
            source.updated ();
            source_updated (source);
        }
    }

    public Objects.Source get_source (string id) {
        Objects.Source ? return_value = null;
        lock (_sources) {
            foreach (var source in sources) {
                if (source.id == id) {
                    return_value = source;
                    break;
                }
            }

            return return_value;
        }
    }

    public Objects.Source? get_default_source () {
        var visible_sources = new Gee.ArrayList<Objects.Source> ();
        
        foreach (var source in sources) {
            if (source.is_visible) {
                visible_sources.add (source);
            }
        }
        
        visible_sources.sort ((a, b) => {
            return a.child_order - b.child_order;
        });
        
        return visible_sources.size > 0 ? visible_sources[0] : null;
    }

    public bool source_todoist_exists (string email) {
        bool return_value = false;

        lock (_sources) {
            foreach (Objects.Source source in sources) {
                if (source.source_type == SourceType.TODOIST && source.todoist_data.user_email == email) {
                    return_value = true;
                    break;
                }
            }

            return return_value;
        }
    }

    public bool source_google_tasks_exists (string email) {
        lock (_sources) {
            foreach (Objects.Source source in sources) {
                if (source.source_type == SourceType.GOOGLE_TASKS && source.google_tasks_data.user_email == email) {
                    return true;
                }
            }

            return false;
        }
    }

    public bool source_caldav_exists (string server_url, string username) {
        bool return_value = false;

        lock (_sources) {
            foreach (Objects.Source source in sources) {
                if (source.source_type == SourceType.CALDAV &&
                    source.caldav_data.server_url == server_url &&
                    source.caldav_data.username == username) {
                    return_value = true;
                    break;
                }
            }

            return return_value;
        }
    }

    /*
     *  Projects
     */

    public void insert_project (Objects.Project project) {
        if (_deleting_source_ids.contains (project.source_id)) {
            return;
        }

        var collection = projects;
        if (Services.Database.get_default ().insert_project (project)) {
            collection.add (project);

            if (project.parent == null) {
                project_added (project);
            } else {
                project.parent.subproject_added (project);
                objects_changed (typeof (Objects.Project));
            }
        }
    }

    public Gee.ArrayList<Objects.Project> get_projects_by_source (string source_id) {
        Gee.ArrayList<Objects.Project> return_value = new Gee.ArrayList<Objects.Project> ();
        lock (_projects) {
            foreach (var project in projects) {
                if (project.source_id == source_id) {
                    return_value.add (project);
                }
            }

            return return_value;
        }
    }

    /**
     * Returns every project in the order the sidebar displays it: visible sources by child_order,
     * and within each source its top-level, non-archived projects, again by child_order.
     *
     * Both orderings have to be computed rather than read off the store's own list: that list is
     * ordered once at load, while reordering a project by dragging it writes the new child_order
     * onto the live Objects.Project and to the database without moving anything in the list. Custom
     * order taken from the list order would therefore stay on the pre-drag order until the next
     * restart, while the sidebar showed the new one.
     *
     * Matches what the sidebar actually shows, so callers that address projects by position agree
     * with what the user sees. That is two conditions, not one: Layouts.SidebarSourceRow's
     * add_row_project () decides which rows are built, and Layouts.ProjectRow then keeps the
     * designated inbox hidden (main_revealer.reveal_child = !project.is_inbox_project), so a row
     * existing in the sidebar's list box does not mean it is visible. The alphabetical mode is the
     * same as projects_sort_func (); custom order ignores the projects-ordered direction exactly as
     * the sidebar does, which installs no sort function at all in that mode. Subprojects are
     * excluded because they are rendered nested inside their parent, not as siblings in this list.
     */
    public Gee.ArrayList<Objects.Project> get_projects_display_order () {
        Gee.ArrayList<Objects.Project> return_value = new Gee.ArrayList<Objects.Project> ();

        var visible_sources = new Gee.ArrayList<Objects.Source> ();
        foreach (var source in sources) {
            if (source.is_visible) {
                visible_sources.add (source);
            }
        }

        visible_sources.sort ((a, b) => {
            return a.child_order - b.child_order;
        });

        bool alphabetically = Services.Settings.get_default ().settings.get_enum ("projects-sort-by") == 1;
        int ordered = Services.Settings.get_default ().settings.get_enum ("projects-ordered");

        foreach (var source in visible_sources) {
            var source_projects = new Gee.ArrayList<Objects.Project> ();

            foreach (var project in get_projects_by_source (source.id)) {
                if (project.parent_id == "" && !project.is_archived && !project.is_inbox_project) {
                    source_projects.add (project);
                }
            }

            if (alphabetically) {
                source_projects.sort ((a, b) => {
                    return ordered == 0 ? b.name.collate (a.name) : a.name.collate (b.name);
                });
            } else {
                source_projects.sort ((a, b) => {
                    return a.child_order - b.child_order;
                });
            }

            return_value.add_all (source_projects);
        }

        return return_value;
    }

    private void forget_items (Gee.Collection<Objects.Item> removed) {
        var gone = new Gee.HashSet<Objects.Item> ();
        gone.add_all (removed);

        lock (_items) {
            var kept = new Gee.ArrayList<Objects.Item> ();
            foreach (var item in items) {
                if (!gone.contains (item)) {
                    kept.add (item);
                }
            }

            items.clear ();
            items.add_all (kept);
            invalidate_item_indexes ();
        }
    }

    public async void delete_project (Objects.Project project) {
        var sections = get_sections_by_project (project);
        var items = get_items_by_project (project);
        var subprojects = get_subprojects (project);

        project.freeze_update = true;
        
        #if WITH_EVOLUTION
        if (project.calendar_source_uid != "") {
            foreach (var item in items) {
                if (item.calendar_event_uid != "") {
                    Services.CalendarEvents.get_default ().delete_event (project.calendar_source_uid, item.calendar_event_uid);
                }
            }
        }
        #endif
        
        Services.Database.get_default ().delete_all_items_by_project (project);
        forget_items (items);
        foreach (Objects.Item item in items) {
            clear_project_cache (item.project_id);
            item.deleted ();
            item_deleted (item);
        }
        
        foreach (Objects.Section section in sections) {
            Services.Database.get_default ().delete_section (section);
            section.deleted ();
            section_deleted (section);
            _sections.remove (section);
        }
        
        foreach (Objects.Project subproject in subprojects) {
            yield delete_project (subproject);
        }

        project.freeze_update = false;
        project.count_update ();
        update_project (project);
        
        if (Services.Database.get_default ().delete_project (project)) {
            project.deleted ();
            project_deleted (project);
            _projects.remove (project);
        }
    }

    public void archive_project (Objects.Project project) {
        if (Services.Database.get_default ().archive_project (project)) {
            foreach (Objects.Item item in project.items) {
                archive_item (item, project.is_archived);
            }

            foreach (Objects.Section section in project.sections) {
                section.is_archived = project.is_archived;
                archive_section (section);
            }

            if (project.is_archived) {
                project.archived ();
                project_archived (project);
            } else {
                project.unarchived ();
                project_unarchived (project);
            }
        }
    }

    public void update_project (Objects.Project project) {
        if (Services.Database.get_default ().update_project (project)) {
            project.updated ();
            project_updated (project);
        }
    }

    public void update_project_id (string current_id, string new_id) {
        if (Services.Database.get_default ().update_project_id (current_id, new_id)) {
            Objects.Project ? project = get_project (current_id);
            if (project != null) {
                project.id = new_id;
            }

            if (Services.Database.get_default ().update_project_section_id (current_id, new_id)) {
                foreach (var section in sections) {
                    if (section.project_id == current_id) {
                        section.project_id = new_id;
                    }
                }

                if (Services.Database.get_default ().update_project_item_id (current_id, new_id)) {
                    foreach (var item in items) {
                        if (item.project_id == current_id) {
                            item.project_id = new_id;
                        }
                    }
                }
            }
        }
    }

    public Objects.Project get_inbox_project () {
        Objects.Project ? return_value = null;

        lock (_projects) {
            foreach (var project in projects) {
                if (project.is_inbox_project) {
                    return_value = project;
                    break;
                }
            }

            return return_value;
        }
    }

    public Objects.Project get_project (string id) {
        Objects.Project ? return_value = null;
        lock (_projects) {
            foreach (var project in projects) {
                if (project.id == id) {
                    return_value = project;
                    break;
                }
            }

            return return_value;
        }
    }

    public Objects.Project get_project_via_url (string calendar_url) {
        Objects.Project ? return_value = null;
        lock (_projects) {
            foreach (var project in projects) {
                if (project.calendar_url == calendar_url) {
                    return_value = project;
                    break;
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Project> get_subprojects (Objects.Project _project) {
        Gee.ArrayList<Objects.Project> return_value = new Gee.ArrayList<Objects.Project> ();
        lock (_projects) {
            foreach (var project in projects) {
                if (project.parent_id == _project.id) {
                    return_value.add (project);
                }
            }
        }

        return return_value;
    }

    public int next_project_child_order (Objects.Source source) {
        int child_order = 0;

        lock (_projects) {
            foreach (var project in projects) {
                if (project.source_id == source.id && !project.is_deleted) {
                    child_order++;
                }
            }

            return child_order;
        }
    }

    /*
     *  Sections
     */

    public void insert_section (Objects.Section section) {
        var collection = sections;
        if (Services.Database.get_default ().insert_section (section)) {
            collection.add (section);
            section.project.add_section (section);
            section.project.section_added (section);
            objects_changed (typeof (Objects.Section));
        }
    }

    public void update_section (Objects.Section section) {
        if (Services.Database.get_default ().update_section (section)) {
            section.updated ();
            objects_changed (typeof (Objects.Section));
        }
    }

    public void delete_section (Objects.Section section) {
        if (Services.Database.get_default ().delete_section (section)) {
            foreach (Objects.Item item in section.items) {
                delete_item (item);
            }

            var project = get_project (section.project_id);
            if (project != null) {
                project.remove_section (section);
            }

            section.deleted ();
            section_deleted (section);
            _sections.remove (section);
        }
    }

    public void move_section (Objects.Section section, string old_project_id) {
        if (Services.Database.get_default ().move_section (section, old_project_id)) {
            _items_by_project_cache.unset (old_project_id);
            _items_by_project_cache.unset (section.project_id);

            if (Services.Database.get_default ().move_section_items (section)) {
                foreach (Objects.Item item in section.items) {
                    item.project_id = section.project_id;
                }

                section_moved (section, old_project_id);
            }
        }
    }

    public void update_section_id (string current_id, string new_id) {
        if (Services.Database.get_default ().update_section_id (current_id, new_id)) {
            foreach (var section in sections) {
                if (section.id == current_id) {
                    section.id = new_id;
                    break;
                }
            }

            if (Services.Database.get_default ().update_section_item_id (current_id, new_id)) {
                foreach (var item in items) {
                    if (item.section_id == current_id) {
                        item.section_id = new_id;
                    }
                }
            }
        }
    }

    public void archive_section (Objects.Section section) {
        if (Services.Database.get_default ().archive_section (section)) {
            foreach (Objects.Item item in section.items) {
                archive_item (item, section.is_archived);
            }

            if (section.is_archived) {
                section.archived ();
                section_archived (section);
            } else {
                section.unarchived ();
                section_unarchived (section);
            }
        }
    }

    public Gee.ArrayList<Objects.Section> get_sections_by_project (Objects.Project project) {
        Gee.ArrayList<Objects.Section> return_value = new Gee.ArrayList<Objects.Section> ();
        lock (_sections) {
            foreach (var section in sections) {
                if (section.project_id == project.id) {
                    return_value.add (section);
                }
            }
        }

        return return_value;
    }

    public Gee.ArrayList<Objects.Section> get_sections_archived_by_project (Objects.Project project) {
        Gee.ArrayList<Objects.Section> return_value = new Gee.ArrayList<Objects.Section> ();
        lock (_sections) {
            foreach (var section in sections) {
                if (section.project_id == project.id && section.was_archived ()) {
                    return_value.add (section);
                }
            }
        }

        return return_value;
    }

    public Objects.Section get_section (string id) {
        Objects.Section ? return_value = null;
        lock (_sections) {
            foreach (var section in sections) {
                if (section.id == id) {
                    return_value = section;
                    break;
                }
            }

            return return_value;
        }
    }

    /*
     *  Items
     */

    public void insert_item (Objects.Item item, bool insert = true, bool persist = true) {
        var collection = items;
        if (!persist || Services.Database.get_default ().insert_item (item)) {
            clear_project_cache (item.project_id);
            collection.add (item);

            invalidate_parent_subitems (item);

            item_added (item, insert);

            if (insert) {
                if (item.parent_id != "") {
                    // A CalDAV child can arrive before its parent. Keep the
                    // relation; the parent will discover it via get_subitems.
                    item.parent?.item_added (item);
                } else {
                    if (item.section_id == "") {
                        item.project.item_added (item);
                    } else {
                        item.section.item_added (item);
                    }
                }
            }

            #if WITH_EVOLUTION
            if (persist && item.project != null && item.project.calendar_source_uid != "" && needs_calendar_event (item)) {
                create_calendar_event.begin (item);
            }
            #endif
        }
    }

    public bool insert_items_transaction (Gee.ArrayList<Objects.Item> items, bool insert = true) {
        // Loaded after the insert, the list would already have the new tasks.
        _items = this.items;

        if (Services.Database.get_default ().insert_items_transaction (items)) {
            foreach (var item in items) {
                insert_item (item, insert, false);

                #if WITH_EVOLUTION
                if (item.project != null && item.project.calendar_source_uid != "" && needs_calendar_event (item)) {
                    create_calendar_event.begin (item);
                }
                #endif
            }
            return true;
        }
        return false;
    }

    #if WITH_EVOLUTION
    // A task is shown in the linked calendar while it has a date and is not completed.
    public static bool needs_calendar_event (Objects.Item item) {
        return item.has_due && !item.checked;
    }

    // Remove the event of a completed task, or recreate it when the task is reopened.
    private void sync_calendar_event_on_complete (Objects.Item item) {
        if (item.project == null || item.project.calendar_source_uid == "") {
            return;
        }

        if (!needs_calendar_event (item) && item.calendar_event_uid != "") {
            Services.CalendarEvents.get_default ().delete_event.begin (item.project.calendar_source_uid, item.calendar_event_uid);
            item.calendar_event_uid = "";
            Services.Database.get_default ().update_item (item);
        } else if (needs_calendar_event (item) && item.calendar_event_uid == "") {
            create_calendar_event.begin (item);
        }
    }

    private async void create_calendar_event (Objects.Item item) {
        string? event_uid = yield Services.CalendarEvents.get_default ().create_event (
            item.project.calendar_source_uid,
            item
        );
        
        if (event_uid != null) {
            item.calendar_event_uid = event_uid;
            Services.Database.get_default ().update_item (item);
        }
    }
    #endif

    public void update_item (Objects.Item item, string update_id = "") {
        if (Services.Database.get_default ().update_item (item, update_id)) {
            #if WITH_EVOLUTION
            if (item.project != null && item.project.calendar_source_uid != "") {
                if (!needs_calendar_event (item) && item.calendar_event_uid != "") {
                    Services.CalendarEvents.get_default ().delete_event.begin (item.project.calendar_source_uid, item.calendar_event_uid);
                    item.calendar_event_uid = "";
                    Services.Database.get_default ().update_item (item);
                } else if (needs_calendar_event (item) && item.calendar_event_uid != "") {
                    Services.CalendarEvents.get_default ().update_event.begin (item.project.calendar_source_uid, item.calendar_event_uid, item);
                } else if (needs_calendar_event (item) && item.calendar_event_uid == "") {
                    create_calendar_event.begin (item);
                }
            }
            #endif
            
            item.updated (update_id);
            item_updated (item, update_id);
        }
    }

    public void save_item_collapsed (Objects.Item item) {
        Services.Database.get_default ().update_item_collapsed (item);
        objects_changed (typeof (Objects.Item));
    }

    public void save_items_collapsed (Gee.Collection<Objects.Item> items) {
        Services.Database.get_default ().update_items_collapsed (items);
        objects_changed (typeof (Objects.Item));
    }

    public void save_items_order (Gee.Collection<Objects.Item> items) {
        if (items.is_empty) {
            return;
        }

        Services.Database.get_default ().update_items_order (items);
        objects_changed (typeof (Objects.Item));
    }

    public void update_item_pin (Objects.Item item) {
        if (Services.Database.get_default ().update_item (item)) {
            item_pin_change (item);
            item.pin_updated ();

            item.updated ();
            item_updated (item, "");
        }
    }

    public void delete_item (Objects.Item item) {
        if (Services.Database.get_default ().delete_item (item)) {
            _items_by_project_cache.unset (item.project_id);

            #if WITH_EVOLUTION
            if (item.calendar_event_uid != "" && item.project != null && item.project.calendar_source_uid != "") {
                Services.CalendarEvents.get_default ().delete_event.begin (item.project.calendar_source_uid, item.calendar_event_uid);
            }
            #endif

            // The database cascade removes the rows; drop them from memory too and clean up their stored copies
            foreach (Objects.Attachment attachment in get_attachments_by_item (item)) {
                attachments.remove (attachment);
                attachment.delete_stored_copy ();
            }

            foreach (Objects.Item subitem in get_subitems (item)) {
                delete_item (subitem);
            }

            item.deleted ();
            _items.remove (item);
            invalidate_item_indexes ();
            clear_project_cache (item.project_id);
            item_deleted (item);

            if (item.project != null) {
                item.project.item_deleted (item);
            }
            
            if (item.has_section && item.section != null) {
                item.section.item_deleted (item);
            }

            if (item.has_parent && item.parent != null) {
                item.parent.invalidate_subitems ();
            }
        }
    }

    public void move_item (Objects.Item item, string old_project_id = "", string old_section_id = "", string old_parent_id = "") {
        if (Services.Database.get_default ().move_item (item)) {
            _items_by_project_cache.unset (old_project_id);
            _items_by_project_cache.unset (item.project_id);

            invalidate_parent_subitems (item, old_parent_id);

            #if WITH_EVOLUTION            
            if (needs_calendar_event (item)) {
                var old_project = get_project (old_project_id);
                var new_project = item.project;
                
                string old_calendar = old_project != null ? old_project.calendar_source_uid : "";
                string new_calendar = new_project != null ? new_project.calendar_source_uid : "";
                                
                if (old_calendar != "" && new_calendar == "" && item.calendar_event_uid != "") {
                    Services.CalendarEvents.get_default ().delete_event.begin (old_calendar, item.calendar_event_uid);
                    item.calendar_event_uid = "";
                    Services.Database.get_default ().update_item (item);
                } else if (old_calendar == "" && new_calendar != "") {
                    create_calendar_event.begin (item);
                } else if (old_calendar != new_calendar && new_calendar != "" && item.calendar_event_uid != "") {
                    Services.CalendarEvents.get_default ().delete_event.begin (old_calendar, item.calendar_event_uid);
                    create_calendar_event.begin (item);
                }
            }

            #endif

            foreach (Objects.Item subitem in get_subitems (item)) {
                subitem.project_id = item.project_id;
                move_item (subitem);
            }

            var current_section = get_section (item.section_id);
            if (current_section != null) {
                current_section.update_count ();
            }
            
            var old_section = get_section (old_section_id);
            if (old_section != null) {
                old_section.update_count ();
            }

            item.updated ();
            item_updated (item, "");
            item_moved (item, old_project_id, old_section_id, old_parent_id);
        }
    }

    public void complete_item (Objects.Item item, bool old_checked, bool complete_subitems = true) {
        if (Services.Database.get_default ().complete_item (item, old_checked)) {
            _items_by_project_cache.unset (item.project_id);

            #if WITH_EVOLUTION
            sync_calendar_event_on_complete (item);
            #endif

            // The parent's cached items_uncomplete depends on this item's checked state.
            invalidate_parent_subitems (item);

            if (complete_subitems) {
                foreach (Objects.Item subitem in get_subitems (item)) {
                    subitem.checked = item.checked;
                    subitem.completed_at = item.completed_at;
                    complete_item (subitem, old_checked);
                }
            }

            item.updated ();
            item_updated (item, "");

            Services.EventBus.get_default ().checked_toggled (item, old_checked);

            if (item.has_parent && !item.checked && item.parent != null) {
                item.parent.checked = item.checked;
                item.parent.completed_at = item.completed_at;

                complete_item (item.parent, old_checked, false);
            }
        }
    }

    public void archive_item (Objects.Item item, bool is_archived) {
        if (is_archived) {
            item.archived ();
            item_archived (item);
        } else {
            item.unarchived ();
            item_unarchived (item);
        }

        foreach (Objects.Item subitem in get_subitems (item)) {
            archive_item (subitem, is_archived);
        }
    }

    public void update_item_id (string current_id, string new_id) {
        if (Services.Database.get_default ().update_item_id (current_id, new_id)) {
            foreach (var item in items) {
                if (item.id == current_id) {
                    item.id = new_id;
                    break;
                }
            }
            invalidate_item_indexes ();

            if (Services.Database.get_default ().update_item_child_id (current_id, new_id)) {
                foreach (var item in items) {
                    if (item.parent_id == current_id) {
                        item.parent_id = new_id;
                    }
                }
                invalidate_item_indexes ();
            }
        }
    }

    public int next_item_child_order (string project_id, string section_id) {
        int child_order = 0;

        lock (_items) {
            foreach (var item in items) {
                if (item.project_id == project_id && item.section_id == section_id) {
                    child_order++;
                }
            }

            return child_order;
        }
    }

    private Gee.HashMap<string, Objects.Item>? _items_by_id = null;
    private Gee.HashMap<string, Gee.ArrayList<Objects.Item> >? _children_by_parent = null;
    private int _children_index_size = -1;
    private uint _children_index_revision = 0;
    private Gee.ArrayList<Objects.Item> _no_children = new Gee.ArrayList<Objects.Item> ();

    private void invalidate_item_indexes () {
        _items_by_id = null;
        _children_by_parent = null;
    }

    private Gee.ArrayList<Objects.Item> get_children_of (string parent_id) {
        if (_children_by_parent == null ||
            _children_index_size != items.size ||
            _children_index_revision != Objects.Item.parent_revision) {
            var index = new Gee.HashMap<string, Gee.ArrayList<Objects.Item> > ();
            foreach (var item in items) {
                if (item.parent_id == "") {
                    continue;
                }

                var children = index[item.parent_id];
                if (children == null) {
                    children = new Gee.ArrayList<Objects.Item> ();
                    index[item.parent_id] = children;
                }

                children.add (item);
            }

            _children_by_parent = index;
            _children_index_size = items.size;
            _children_index_revision = Objects.Item.parent_revision;
        }

        return _children_by_parent[parent_id] ?? _no_children;
    }

    public Objects.Item get_item (string id) {
        lock (_items) {
            if (_items_by_id == null) {
                _items_by_id = new Gee.HashMap<string, Objects.Item> ();
                foreach (var item in items) {
                    if (!_items_by_id.has_key (item.id)) {
                        _items_by_id[item.id] = item;
                    }
                }
            }

            Objects.Item? found = _items_by_id[id];
            if (found != null && found.id == id) {
                return found;
            }

            foreach (var item in items) {
                if (item.id == id) {
                    _items_by_id[id] = item;
                    return item;
                }
            }

            return null;
        }
    }

    public Objects.Item get_item_by_ical_url (string ical_url) {
        Objects.Item ? return_value = null;
        lock (_items) {
            foreach (var item in items) {
                if (item.source != null && item.source.source_type == SourceType.CALDAV) {
                    if (item.ical_url == ical_url) {
                        return_value = item;
                        break;
                    }
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_by_baseobject (Objects.BaseObject object) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (var item in items) {
                if (object is Objects.Project) {
                    if (item.project_id == object.id && item.section_id == "" && !item.has_parent) {
                        return_value.add (item);
                    }
                }

                if (object is Objects.Section) {
                    if (item.section_id == object.id && !item.has_parent) {
                        return_value.add (item);
                    }
                }

                if (object is Objects.Item) {
                    if (item.parent_id == object.id) {
                        return_value.add (item);
                    }
                }
            }
        }

        return return_value;
    }

    public Gee.ArrayList<Objects.Item> get_items_checked () {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item.checked) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_checked_by_project (Objects.Project project) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item.project_id == project.id && item.checked) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public void delete_completed_items_by_project (Objects.Project project) {
        var completed_items = get_items_checked_by_project (project);
        foreach (Objects.Item item in completed_items) {
            item.delete_item ();
        }
    }

    public Gee.ArrayList<Objects.Item> get_subitems (Objects.Item i) {
        var return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            return_value.add_all (get_children_of (i.id));
        }

        return return_value;
    }

    public Gee.ArrayList<Objects.Item> get_subitems_uncomplete (Objects.Item i) {
        var return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (var item in get_children_of (i.id)) {
                if (!item.checked) {
                    return_value.add (item);
                }
            }
        }

        return return_value;
    }

    public Gee.ArrayList<Objects.Item> get_items_by_project (Objects.Project project) {
        if (!_items_by_project_cache.has_key (project.id)) {
            var filtered_items = new Gee.ArrayList<Objects.Item> ();
            foreach (var item in items) {
                if (item.project_id == project.id) {
                    filtered_items.add (item);
                }
            }
            _items_by_project_cache[project.id] = filtered_items;
        }

        return _items_by_project_cache[project.id];
    }

    public Gee.ArrayList<Objects.Item> get_items_by_project_pinned (Objects.Project project) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item.exists_project (project) && item.pinned) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_by_date (GLib.DateTime date, bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (valid_item_by_date (item, date, checked)) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_no_date (bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (!item.has_due && item.checked == checked) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_repeating (bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.has_due && item.due.is_recurring && item.checked == checked && !item.was_archived ()) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_by_date_range (GLib.DateTime start_date, GLib.DateTime end_date, bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (valid_item_by_date_range (item, start_date, end_date, checked)) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_by_month (GLib.DateTime date, bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (valid_item_by_month (item, date, checked)) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_pinned (bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.pinned && item.checked == checked && !item.was_archived ()) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_by_priority (int priority, bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.priority == priority && item.checked == checked && !item.was_archived ()) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_completed () {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.checked && !item.was_archived ()) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_by_label (Objects.Label label, bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.has_label (label.id) && item.checked == checked && !item.was_archived ()) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Label> get_unused_labels (string source_id) {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();

        foreach (Objects.Label label in get_labels_by_source (source_id)) {
            if (!is_label_used (label)) {
                return_value.add (label);
            }
        }

        return return_value;
    }

    private bool is_label_used (Objects.Label label) {
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.has_label (label.id)) {
                    return true;
                }
            }

            return false;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_unlabeled (bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.labels.size <= 0 && item.checked == checked && !item.was_archived ()) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_by_scheduled (bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        var now = new GLib.DateTime.now_local ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null &&
                    item.has_due &&
                    !item.was_archived () &&
                    item.checked == checked &&
                    item.due.datetime.compare (now) > 0) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_items_no_parent (bool checked = true) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null &&
                    !item.was_archived () &&
                    item.checked == checked &&
                    !item.has_parent) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public bool valid_item_by_date (Objects.Item item, GLib.DateTime date, bool checked = true) {
        if (item == null || item.checked != checked || !item.has_due) {
            return false;
        }

        return Utils.Datetime.is_same_day (item.due.datetime, date) && !item.was_archived ();
    }

    public bool valid_item_by_date_range (Objects.Item item, GLib.DateTime start_date, GLib.DateTime end_date, bool checked = true) {
        if (item == null || item.checked != checked || !item.has_due) {
            return false;
        }

        int day = calendar_day (item.due.datetime);

        return day >= calendar_day (start_date) && day <= calendar_day (end_date) && !item.was_archived ();
    }

    private static int calendar_day (GLib.DateTime date) {
        return date.get_year () * 10000 + date.get_month () * 100 + date.get_day_of_month ();
    }

    public bool valid_item_by_month (Objects.Item item, GLib.DateTime date, bool checked = true) {
        if (item == null || item.checked != checked || !item.has_due) {
            return false;
        }

        return item.due.datetime.get_month () == date.get_month () &&
               item.due.datetime.get_year () == date.get_year () && !item.was_archived ();
    }

    public Gee.ArrayList<Objects.Item> get_items_by_overdue_view (bool checked = true) {
        GLib.DateTime date_now = new GLib.DateTime.now_local ();
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null &&
                    item.has_due &&
                    !item.was_archived () &&
                    item.checked == checked &&
                    item.due.datetime.compare (date_now) < 0 &&
                    !Utils.Datetime.is_same_day (item.due.datetime, date_now)) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public bool valid_item_by_overdue (Objects.Item item, GLib.DateTime date, bool checked = true) {
        if (item == null || item.checked != checked || !item.has_due) {
            return false;
        }

        var now = Utils.Datetime.recent_now ();
        return item.due.datetime.compare (now) < 0 &&
               !Utils.Datetime.is_same_day (item.due.datetime, now) && !item.was_archived ();
    }

    /*
     *   Labels
     */

    public void insert_label (Objects.Label label) {
        var collection = labels;
        if (Services.Database.get_default ().insert_label (label)) {
            collection.add (label);
            label_added (label);
        }
    }

    // Labels created by another process (the CLI) are only in the database.
    public void load_new_labels_from_database () {
        foreach (Objects.Label label in Services.Database.get_default ().get_labels_collection ()) {
            if (get_label (label.id) == null) {
                labels.add (label);
                label_added (label);
            }
        }
    }

    public void delete_label (Objects.Label label) {
        if (Services.Database.get_default ().delete_label (label)) {
            label.deleted ();
            label_deleted (label);
            _labels.remove (label);
        }
    }

    public void update_label (Objects.Label label) {
        if (Services.Database.get_default ().update_label (label)) {
            label.updated ();
            label_updated (label);
        }
    }

    public Gee.ArrayList<Objects.Label> get_labels_by_item_labels (string labels) {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();

        foreach (string id in labels.split (";")) {
            Objects.Label ? label = get_label (id);
            if (label != null) {
                return_value.add (label);
            }
        }

        return return_value;
    }

    public Gee.ArrayList<Objects.Item> get_items_has_labels () {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (Objects.Item item in items) {
                if (item != null && item.has_labels () && !item.completed && !item.was_archived ()) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public bool label_exists (string id) {
        bool return_value = false;
        lock (_labels) {
            foreach (var label in _labels) {
                if (label.id == id) {
                    return_value = true;
                    break;
                }
            }

            return return_value;
        }
    }

    public Objects.Label get_label (string id) {
        Objects.Label ? return_value = null;
        lock (_labels) {
            foreach (var label in labels) {
                if (label.id == id) {
                    return_value = label;
                    break;
                }
            }

            return return_value;
        }
    }

    public Objects.Label ? get_label_by_name (string name, bool lowercase = false, string source_id = "") {
        lock (_labels) {
            string compare_name = lowercase ? name.down () : name;

            foreach (var label in labels) {
                string label_name = lowercase ? label.name.down () : label.name;
                if (label.source_id == source_id && label_name == compare_name) {
                    return label;
                }
            }

            return null;
        }
    }

    public Gee.ArrayList<Objects.Label> get_labels_by_source (string source_id) {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();
        lock (_labels) {
            foreach (var label in labels) {
                if (label.source_id == source_id) {
                    return_value.add (label);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Label> get_all_labels_by_search (string search_text) {
        Gee.ArrayList<Objects.Label> return_value = new Gee.ArrayList<Objects.Label> ();
        lock (_labels) {
            foreach (var label in labels) {
                if (search_text.down () in label.name.down ()) {
                    return_value.add (label);
                }
            }

            return return_value;
        }
    }

    /*
     *   Quick Find
     */

    public Gee.ArrayList<Objects.Project> get_all_projects_by_search (string search_text) {
        Gee.ArrayList<Objects.Project> return_value = new Gee.ArrayList<Objects.Project> ();
        lock (_projects) {
            foreach (var project in projects) {
                if (search_text.down () in project.name.down () && !project.is_archived) {
                    return_value.add (project);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Section> get_all_sections_by_search (string search_text) {
        Gee.ArrayList<Objects.Section> return_value = new Gee.ArrayList<Objects.Section> ();
        lock (_sections) {
            foreach (var section in sections) {
                if (search_text.down () in section.name.down () && !section.was_archived ()) {
                    return_value.add (section);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Project> get_all_projects_archived () {
        Gee.ArrayList<Objects.Project> return_value = new Gee.ArrayList<Objects.Project> ();
        lock (_projects) {
            foreach (var project in projects) {
                if (project.is_archived) {
                    return_value.add (project);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<Objects.Item> get_all_items_by_search (string search_text) {
        Gee.ArrayList<Objects.Item> return_value = new Gee.ArrayList<Objects.Item> ();
        lock (_items) {
            foreach (var item in items) {
                if (!item.checked && !item.was_archived () && (search_text.down () in item.content.down () ||
                                                               search_text.down () in item.description.down ())) {
                    return_value.add (item);
                }
            }

            return return_value;
        }
    }

    public void cleanup_trash_on_startup () {
        var trash_items = Services.Database.get_default ().get_items_in_trash ();
        foreach (var item in trash_items) {
            item.delete_item ();
        }
    }

    public void set_item_trash (Objects.Item item, bool trash) {
        item.is_trash = trash;
        Services.Database.get_default ().update_item_trash (item);
        objects_changed (typeof (Objects.Item));
    }

    // Reminders
    public void insert_reminder (Objects.Reminder reminder) {
        if (Services.Database.get_default ().insert_reminder (reminder)) {
            register_reminder (reminder);
        }
    }

    public void register_reminder (Objects.Reminder reminder) {
        // A cold load can already include the row just saved; keep the caller's object.
        if (_reminders == null) {
            var loaded = get_reminder (reminder.id);
            if (loaded != null) {
                reminders.remove (loaded);
            }
        }
        reminders.add (reminder);
        _reminders_by_item = null;
        announce_reminder (reminder);
    }

    public void register_persisted_reminders (Gee.List<Objects.Reminder> batch) {
        if (batch.is_empty) {
            return;
        }

        var missing = new Gee.HashMap<string, Objects.Reminder> ();
        foreach (var reminder in batch) {
            missing[reminder.id] = reminder;
        }
        var cached = reminders;
        for (int i = 0; i < cached.size && !missing.is_empty; i++) {
            var incoming = missing[cached[i].id];
            if (incoming != null) {
                cached[i] = incoming;
                missing.unset (incoming.id);
            }
        }
        foreach (var reminder in batch) {
            if (missing.unset (reminder.id)) {
                cached.add (reminder);
            }
        }

        // The entire batch must be visible to observers of the first signal.
        _reminders_by_item = null;
        foreach (var reminder in batch) {
            announce_reminder (reminder);
        }
    }

    private void announce_reminder (Objects.Reminder reminder) {
        reminder_added (reminder);
        reminder.item?.reminder_added (reminder);
    }

    public void update_reminder (Objects.Reminder reminder) {
        if (Services.Database.get_default ().update_reminder (reminder)) {
            reminder_updated (reminder);

            // Refresh the task in open views (rows and detail view).
            var item = reminder.item;
            if (item != null) {
                item.updated ();
                item_updated (item, "");
            }
        }
    }

    public void delete_reminder (Objects.Reminder reminder) {
        if (Services.Database.get_default ().delete_reminder (reminder)) {
            reminder.deleted ();
            reminder_deleted (reminder);
            _reminders.remove (reminder);
            _reminders_by_item = null;

            reminder.item.reminder_deleted (reminder);
        }
    }

    // Every task row asks for its reminders, so they are indexed rather than searched each time.
    // Dropped whenever a reminder is added or removed; a reminder's task is never changed.
    private Gee.HashMap<string, Gee.ArrayList<Objects.Reminder> >? _reminders_by_item = null;

    public Gee.ArrayList<Objects.Reminder> get_reminders_by_item (Objects.Item item) {
        Gee.ArrayList<Objects.Reminder> return_value = new Gee.ArrayList<Objects.Reminder> ();
        lock (_reminders) {
            if (_reminders_by_item == null) {
                _reminders_by_item = new Gee.HashMap<string, Gee.ArrayList<Objects.Reminder> > ();
                foreach (var reminder in reminders) {
                    var list = _reminders_by_item[reminder.item_id];
                    if (list == null) {
                        list = new Gee.ArrayList<Objects.Reminder> ();
                        _reminders_by_item[reminder.item_id] = list;
                    }

                    list.add (reminder);
                }
            }

            // A copy: callers may change the list they get.
            var found = _reminders_by_item[item.id];
            if (found != null) {
                return_value.add_all (found);
            }

            return return_value;
        }
    }

    public Objects.Reminder get_reminder (string id) {
        Objects.Reminder ? return_value = null;
        lock (_reminders) {
            foreach (var reminder in reminders) {
                if (reminder.id == id) {
                    return_value = reminder;
                    break;
                }
            }

            return return_value;
        }
    }

    // Attachments
    public void insert_attachment (Objects.Attachment attachment) {
        // Load the collection before inserting, otherwise the lazy load already includes the new row and it's added twice
        var collection = attachments;

        if (Services.Database.get_default ().insert_attachment (attachment)) {
            collection.add (attachment);
            attachment.item.attachment_added (attachment);
            objects_changed (typeof (Objects.Attachment));
        }
    }

    public void delete_attachment (Objects.Attachment attachment) {
        if (Services.Database.get_default ().delete_attachment (attachment)) {
            attachment.deleted ();
            attachment_deleted (attachment);
            _attachments.remove (attachment);

            attachment.item.attachment_deleted (attachment);
        }
    }

    public Gee.ArrayList<Objects.Attachment> get_attachments_by_item (Objects.Item item) {
        Gee.ArrayList<Objects.Attachment> return_value = new Gee.ArrayList<Objects.Attachment> ();
        lock (_attachments) {
            foreach (var attachment in attachments) {
                if (attachment.item_id == item.id) {
                    return_value.add (attachment);
                }
            }

            return return_value;
        }
    }

    public Gee.ArrayList<string> get_used_calendar_sources () {
        Gee.ArrayList<string> return_value = new Gee.ArrayList<string> ();
        
        lock (_projects) {
            foreach (var project in projects) {
                if (project.calendar_source_uid != "" && !return_value.contains (project.calendar_source_uid)) {
                    return_value.add (project.calendar_source_uid);
                }
            }

            return return_value;
        }
    }

    public void clear_project_cache (string project_id) {
        _items_by_project_cache.unset (project_id);
    }

    /**
     * Drops the cached subitem lists of an item's current parent and, when given, of the
     * parent it just left, so views built afterwards read the new children.
     */
    private void invalidate_parent_subitems (Objects.Item item, string old_parent_id = "") {
        if (old_parent_id != "" && old_parent_id != item.parent_id) {
            var old_parent = get_item (old_parent_id);
            if (old_parent != null) {
                old_parent.invalidate_subitems ();
            }
        }

        if (item.has_parent && item.parent != null) {
            item.parent.invalidate_subitems ();
        }
    }
}
