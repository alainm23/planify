/* Regression coverage for view transitions and task-widget lifetimes. */
namespace PlanifyUITests {
    private Objects.Project project;

    private void drain_pending () {
        while (MainContext.default ().pending ()) {
            MainContext.default ().iteration (false);
        }
    }

    private void test_headerbar_disconnects_settings () {
        var settings = Services.Settings.get_default ().settings;
        bool slim_mode = settings.get_boolean ("slim-mode");
        Layouts.HeaderBar? headerbar = new Layouts.HeaderBar ();
        var released = GLib.WeakRef (headerbar);
        headerbar.clean_up ();
        // Cleanup is also safe when the owner is cleaned up a second time.
        headerbar.clean_up ();
        headerbar = null;
        assert_null (released.get ());
        settings.set_boolean ("slim-mode", !slim_mode);
        settings.set_boolean ("slim-mode", slim_mode);
    }

    private void run_for (uint milliseconds) {
        var loop = new MainLoop ();
        Timeout.add (milliseconds, () => {
            loop.quit ();
            return Source.REMOVE;
        });
        loop.run ();
    }

    private void settle_frames () {
        run_for (400);
    }

    private Gtk.Widget? find_type (Gtk.Widget widget, Type kind) {
        if (widget.get_type ().is_a (kind)) return widget;
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var match = find_type (child, kind);
            if (match != null) return match;
        }
        return null;
    }

    private Gtk.MenuButton? find_menu_button (Gtk.Widget widget, string icon_name) {
        var button = widget as Gtk.MenuButton;
        if (button != null && button.icon_name == icon_name) return button;
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var match = find_menu_button (child, icon_name);
            if (match != null) return match;
        }
        return null;
    }

    private void wait_for_type (Gtk.Widget widget, Type kind) {
        var deadline = get_monotonic_time () + 3 * TimeSpan.SECOND;
        while (find_type (widget, kind) == null && get_monotonic_time () < deadline) run_for (25);
        assert_true (find_type (widget, kind) != null);
        run_for (100);
    }

    private Models.TaskRow task_row_of (Objects.Item item) {
        return new Models.TaskRow (Models.TaskRow.Part.TASK, null, item);
    }

    private void test_task_action_menu_is_lazy_and_reused () {
        var item = Services.Store.instance ().get_item ("ui-memory-task-0");
        var row = new Layouts.ItemRow (task_row_of (item), false);
        assert_null (find_type (row, typeof (Gtk.MenuButton)));
        assert_null (find_type (row, typeof (Widgets.TextView)));

        var listbox = new Gtk.ListBox ();
        listbox.append (row);
        var window = new Gtk.Window () { child = listbox, default_width = 700, default_height = 600 };
        window.present ();
        row.edit = true;
        settle_frames ();
        var menu = find_menu_button (row, "view-more-symbolic");
        assert_nonnull (menu);
        assert_null (menu.popover);
        assert_null (find_type (row, typeof (Widgets.ContextMenu.MenuSwitch)));
        menu.popup ();
        run_for (100);
        Gtk.Popover? popup = menu.popover;
        assert_nonnull (popup);
        var note = (Widgets.ContextMenu.MenuSwitch) find_type (popup, typeof (Widgets.ContextMenu.MenuSwitch));
        assert_nonnull (note);
        note.clicked ();
        assert_true (item.item_type == ItemType.NOTE);
        menu.popdown ();
        settle_frames ();
        menu.popup ();
        assert_true (menu.popover == popup);
        note.clicked ();
        assert_true (item.item_type == ItemType.TASK);
        menu.popdown ();
        settle_frames ();

        var tracked = new Gee.ArrayList<TrackedWidget> ();
        // GTK's shared tooltip window can be attached after hovering over editor controls.
        collect_all_widgets (row, tracked, false);
        row.clean_up ();
        popup = null;
        note = null;
        menu = null;
        window.child = null;
        listbox = null;
        row = null;
        window.destroy ();
        window = null;
        assert_widgets_released (tracked);
    }

    private void assert_widgets_released (Gee.ArrayList<TrackedWidget> tracked) {
        var deadline = get_monotonic_time () + 3 * TimeSpan.SECOND;
        while (tracked.any_match ((widget) => widget.reference.get () != null) &&
               get_monotonic_time () < deadline) run_for (25);
        foreach (var widget in tracked) {
            if (widget.reference.get () != null) {
                Test.message ("Retained widget: %s", widget.type_name);
                Test.fail ();
            }
        }
    }

    private void select_view_style (Views.Project page, ProjectViewStyle style) {
        var toggles = (Adw.ToggleGroup) find_type (page, typeof (Adw.ToggleGroup));
        assert_nonnull (toggles);
        toggles.active_name = style.to_string ();
        assert_true (project.view_style == style);
    }

    private void test_rapid_list_board_switching () {
        project.view_style = ProjectViewStyle.LIST;
        var page = new Views.Project (project);
        var window = new Gtk.Window () { child = page, default_width = 1100, default_height = 800 };
        window.present ();
        wait_for_type (page, typeof (Views.List));
        for (int cycle = 0; cycle < 8; cycle++) {
            var tracked = new Gee.ArrayList<TrackedWidget> ();
            var old_kind = project.view_style == ProjectViewStyle.LIST ? typeof (Views.List) : typeof (Views.Board);
            var next = project.view_style == ProjectViewStyle.LIST ? ProjectViewStyle.BOARD : ProjectViewStyle.LIST;
            collect_all_widgets (find_type (page, old_kind), tracked);
            select_view_style (page, next);
            if (cycle % 2 == 0) {
                // Reverse twice before the 250ms layout replacement timer fires.
                run_for (40);
                select_view_style (page, next == ProjectViewStyle.LIST ? ProjectViewStyle.BOARD : ProjectViewStyle.LIST);
                run_for (40);
                select_view_style (page, next);
            }
            wait_for_type (page, next == ProjectViewStyle.LIST ? typeof (Views.List) : typeof (Views.Board));
            assert_null (find_type (page, old_kind));
            assert_widgets_released (tracked);
        }

        var tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (page, tracked);
        select_view_style (page, ProjectViewStyle.BOARD);
        run_for (40);
        page.clean_up ();
        window.child = null;
        page = null;
        window.destroy ();
        window = null;
        // A pending timer must not rebuild a layout after cleanup.
        settle_frames ();
        assert_widgets_released (tracked);
    }

    private void test_sidebar_list_grid_switching () {
        var settings = Services.Settings.get_default ().settings;
        settings.set_boolean ("filters-list-view", true);
        var sidebar = new Layouts.Sidebar ();
        var window = new Gtk.Window () { child = sidebar, default_width = 350, default_height = 800 };
        window.present ();
        wait_for_type (sidebar, typeof (Layouts.FilterPaneRow));
        for (int cycle = 0; cycle < 6; cycle++) {
            var tracked = new Gee.ArrayList<TrackedWidget> ();
            var old_kind = cycle % 2 == 0 ? typeof (Layouts.FilterPaneRow) : typeof (Layouts.FilterPaneChild);
            // Track filter controls, excluding persistent source/project rows in the sidebar.
            collect_filter_widgets (sidebar, old_kind, tracked);
            settings.set_boolean ("filters-list-view", cycle % 2 != 0);
            wait_for_type (sidebar, cycle % 2 == 0 ? typeof (Layouts.FilterPaneChild) : typeof (Layouts.FilterPaneRow));
            assert_null (find_type (sidebar, old_kind));
            assert_widgets_released (tracked);
        }
        settings.set_boolean ("filters-list-view", false);
        run_for (40);
        var released = GLib.WeakRef (sidebar);
        sidebar.clean_up ();
        window.child = null;
        sidebar = null;
        window.destroy ();
        window = null;
        settle_frames ();
        assert_null (released.get ());
        settings.set_boolean ("filters-list-view", true);
    }

    private void collect_filter_widgets (Gtk.Widget widget, Type kind, Gee.ArrayList<TrackedWidget> tracked) {
        if (widget.get_type ().is_a (kind)) {
            collect_all_widgets (widget, tracked);
            return;
        }
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            collect_filter_widgets (child, kind, tracked);
        }
    }

    private class TrackedWidget : Object {
        public GLib.WeakRef reference;
        public string type_name;

        public TrackedWidget (Gtk.Widget widget) {
            reference = GLib.WeakRef (widget);
            type_name = widget.get_type ().name ();
        }
    }

    private Objects.Item make_scheduled_item (string id, int days) {
        var item = new Objects.Item ();
        item.id = "ui-memory-" + id;
        item.content = id;
        item.project_id = project.id;
        item.due.datetime = new DateTime.now_local ().add_days (days);
        Services.Store.instance ().insert_item (item);
        return item;
    }

    private void test_today_and_scheduled_views_release () {
        var on_day = make_scheduled_item ("on-day", 0);
        var yesterday = make_scheduled_item ("yesterday", -1);
        check_view_released (new Views.Today (), typeof (Widgets.ScheduleButton));
        check_view_released (new Views.Scheduled.Scheduled (), typeof (Views.Scheduled.ScheduledOverdue));

        var view = new Views.Scheduled.Scheduled ();
        var window = new Gtk.Window () { child = view, default_width = 700, default_height = 500 };
        window.present ();
        wait_for_type (view, typeof (Layouts.ItemRow));
        var tracked = new Gee.ArrayList<TrackedWidget> ();
        tracked.add (new TrackedWidget (find_type (view, typeof (Views.Scheduled.ScheduledOverdue))));
        tracked.add (new TrackedWidget (find_type (view, typeof (Views.Scheduled.ScheduledDay))));
        Services.EventBus.get_default ().day_changed ();
        assert_widgets_released (tracked);
        assert_true (find_type (view, typeof (Views.Scheduled.ScheduledDay)) != null);
        view.clean_up ();
        window.destroy ();

        Services.Store.instance ().delete_item (on_day);
        Services.Store.instance ().delete_item (yesterday);
    }

    private void test_editor_and_progress_widgets_release () {
        var textview = new Widgets.TextView ();
        var textview_ref = GLib.WeakRef (textview);
        textview = null;
        assert_null (textview_ref.get ());

        var editor = new Widgets.EditableTextView ();
        var editor_ref = GLib.WeakRef (editor);
        editor = null;
        assert_null (editor_ref.get ());

        var menu = new Widgets.ContextMenu.MenuPicker ("Sort");
        menu.add_item ("Name", "name");
        var menu_ref = GLib.WeakRef (menu);
        menu = null;
        assert_null (menu_ref.get ());

        var progress = new Widgets.CircularProgressBar ();
        var progress_ref = GLib.WeakRef (progress);
        progress = null;
        assert_null (progress_ref.get ());
    }

    private void collect_all_widgets (Gtk.Widget widget, Gee.ArrayList<TrackedWidget> tracked, bool include_tooltips = true) {
        if (!include_tooltips && widget.get_type ().name () == "GtkTooltipWindow") {
            return;
        }
        tracked.add (new TrackedWidget (widget));
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            collect_all_widgets (child, tracked, include_tooltips);
        }
    }

    private void test_date_picker_releases_descendants () {
        var picker = new Widgets.DateTimePicker.DateTimePicker ();
        var tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (picker, tracked);
        picker.clean_up ();
        // Cleanup can be reached more than once during parent disposal.
        picker.clean_up ();
        picker = null;
        settle_frames ();
        foreach (var widget in tracked) {
            if (widget.reference.get () != null) {
                Test.message ("Retained widget: %s", widget.type_name);
                Test.fail ();
            }
        }
    }

    private void check_project_children_release (ProjectViewStyle style) {
        project.view_style = style;
        var view = new Views.Project (project);
        var tracked = new Gee.ArrayList<TrackedWidget> ();
        settle_frames ();
        collect_all_widgets (view, tracked);
        view.clean_up ();
        view = null;
        settle_frames ();
        foreach (var widget in tracked) {
            if (widget.reference.get () != null) {
                Test.message ("Retained widget: %s", widget.type_name);
                Test.fail ();
            }
        }
    }

    private void test_project_releases_populated_children () {
        check_project_children_release (ProjectViewStyle.LIST);
        check_project_children_release (ProjectViewStyle.BOARD);
    }

    private int count_type (Gtk.Widget widget, Type kind) {
        int count = widget.get_type ().is_a (kind) ? 1 : 0;
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            count += count_type (child, kind);
        }
        return count;
    }

    private Objects.Project make_long_project () {
        var long_project = new Objects.Project ();
        long_project.id = "ui-memory-long";
        long_project.name = long_project.id;
        long_project.source_id = project.source_id;
        long_project.view_style = ProjectViewStyle.LIST;
        Services.Store.instance ().insert_project (long_project);
        for (int i = 0; i < 400; i++) {
            var item = new Objects.Item ();
            item.id = "ui-memory-long-%d".printf (i);
            item.content = item.id;
            item.project_id = long_project.id;
            item.child_order = i;
            Services.Store.instance ().insert_item (item);
        }
        return long_project;
    }

    private void test_project_list_only_builds_visible_rows () {
        var long_project = make_long_project ();
        var page = new Views.Project (long_project);
        var window = new Gtk.Window () { child = page, default_width = 700, default_height = 500 };
        window.present ();
        wait_for_type (page, typeof (Layouts.ItemRow));
        var list = (Views.List) find_type (page, typeof (Views.List));
        var rows = list.open_rows ();
        assert_cmpint (rows.size, CompareOperator.EQ, 400);
        assert_cmpint (count_type (list, typeof (Layouts.ItemRow)), CompareOperator.LT, 400);

        var open_row = (Layouts.ItemRow) find_type (list, typeof (Layouts.ItemRow));
        var open_item = open_row.item;
        open_row.edit = true;
        var added = new Objects.Item ();
        added.id = "ui-memory-long-added";
        added.project_id = long_project.id;
        added.child_order = -1;
        Services.Store.instance ().insert_item (added);
        settle_frames ();
        assert_true (open_row.edit && open_row.get_mapped () && open_row.item == open_item);
        open_row.edit = false;
        open_row = null;
        settle_frames ();

        assert_true (list.focus_row (rows[0]));
        settle_frames ();
        var focused = window.focus_widget as Layouts.ItemRow;
        assert_true (focused != null && focused.task_row == rows[0]);
        Utils.TaskUtils.move_by (rows[0].item, 1);
        settle_frames ();
        assert_true (list.open_rows ()[2] == rows[0]);
        assert_true (window.focus_widget == focused);
        focused = null;

        Services.Store.instance ().set_item_trash (rows[0].item, true);
        settle_frames ();
        assert_null (window.focus_widget);
        Services.Store.instance ().set_item_trash (rows[0].item, false);
        settle_frames ();

        Services.EventBus.get_default ().begin_multi_select_from (page);
        long_project.show_multi_select = true;
        page.multiselect_toolbar.select_tasks (Views.ProjectShortcuts.get_tasks (page.tasks_container));
        assert_cmpint (page.multiselect_toolbar.items_selected.size, CompareOperator.EQ, 401);
        assert_true (list.focus_row (rows[350]));
        settle_frames ();
        focused = window.focus_widget as Layouts.ItemRow;
        assert_true (focused != null && focused.task_row == rows[350]);
        assert_true (rows[350].selected);
        assert_true (focused.itemrow_box.has_css_class ("complete"));
        page.clear_multi_select ();
        assert_false (page.multiselect_toolbar.has_selection);
        assert_false (rows[350].selected || rows[0].selected);
        assert_false (focused.itemrow_box.has_css_class ("complete"));
        focused = null;

        var tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (list, tracked);
        var released_row = GLib.WeakRef (rows[0]);
        rows = null;
        list = null;
        page.clean_up ();
        window.child = null;
        page = null;
        window.destroy ();
        window = null;
        assert_widgets_released (tracked);
        assert_null (released_row.get ());
        Services.Store.instance ().delete_project (long_project);
    }

    private string describe (Gtk.Widget widget) {
        var classes = new Gee.ArrayList<string>.wrap (widget.css_classes);
        // Only disables transitions until the next frames after a rebind; under a slow display
        // it can still be there when the rows are compared.
        classes.remove ("rebinding");
        // Gtk.Overlay only adds the position classes to its overlays once it allocates them.
        if (widget.parent is Gtk.Overlay && widget != ((Gtk.Overlay) widget.parent).child) {
            foreach (string side in new string[] { "left", "right", "top", "bottom" }) {
                classes.remove (side);
            }
        }
        classes.sort ();
        var text = new StringBuilder (widget.get_type ().name ());
        foreach (string name in classes) {
            text.append ("." + name);
        }

        text.append (" %d %s %s".printf (widget.margin_start, widget.sensitive.to_string (), widget.tooltip_text ?? ""));
        if (widget is Gtk.Label) {
            text.append (" " + ((Gtk.Label) widget).label);
        } else if (widget is Gtk.CheckButton) {
            text.append (((Gtk.CheckButton) widget).active ? " active" : "");
        } else if (widget is Gtk.Revealer && !((Gtk.Revealer) widget).reveal_child) {
            return text.str + " closed\n";
        }

        text.append_c ('\n');
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            text.append (describe (child));
        }

        return text.str;
    }

    private void check_dragged_type (Layouts.ItemBase row) {
        var controllers = row.frame.observe_controllers ();
        for (uint i = 0; i < controllers.get_n_items (); i++) {
            var source = controllers.get_item (i) as Gtk.DragSource;
            if (source != null) {
                var content = source.prepare (0, 0);
                assert_true (content.ref_formats ().contain_gtype (row.get_type ()));
                return;
            }
        }

        assert_not_reached ();
    }

    private void check_reuse (Gtk.Box box, Layouts.ItemBase reused, Layouts.ItemBase fresh) {
        box.append (fresh);
        assert_true (reused.can_rebind ());
        reused.unbind ();
        reused.rebind (fresh.task_row);
        run_for (150);
        assert_cmpstr (describe (reused), CompareOperator.EQ, describe (fresh));
        box.remove (fresh);
        fresh.clean_up ();
    }

    private void test_reused_row_looks_like_a_new_one () {
        var busy_project = new Objects.Project ();
        busy_project.id = "ui-memory-reuse";
        busy_project.name = busy_project.id;
        busy_project.source_id = project.source_id;
        Services.Store.instance ().insert_project (busy_project);

        var label = new Objects.Label () { id = "ui-memory-reuse-label", name = "Label", color = "blue" };
        label.source_id = project.source_id;
        Services.Store.instance ().insert_label (label);

        Models.TaskRow[] rows = {};
        for (int i = 0; i < 4; i++) {
            var item = new Objects.Item ();
            item.id = "ui-memory-reuse-%d".printf (i);
            item.content = i == 3 ? "* A note" : "Task **%d**".printf (i);
            item.project_id = busy_project.id;
            if (i == 1) {
                item.priority = Constants.PRIORITY_1;
                item.description = "Description";
                item.deadline_date = new DateTime.now_local ().add_days (-3).to_string ();
                item.due.date = new DateTime.now_local ().to_string ();
                item.due.is_recurring = true;
                item.due.recurrency_type = RecurrencyType.EVERY_DAY;
                item.due.recurrency_interval = 1;
                item.labels.add (label);
                item.collapsed = true;
            } else if (i == 2) {
                item.checked = true;
                item.completed_at = new DateTime.now_local ().to_string ();
            }

            Services.Store.instance ().insert_item (item);
            rows += new Models.TaskRow (Models.TaskRow.Part.TASK, null, item) { depth = i, has_subtasks = i == 1 };
        }

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        var window = new Gtk.Window () { child = box };
        window.present ();
        var reused = new Layouts.ItemRow (rows[0]);
        box.append (reused);

        check_dragged_type (reused);

        reused.edit = true;
        run_for (300);
        reused.edit = false;
        window.set_focus (null);
        run_for (300);

        var card = new Layouts.ItemBoard (rows[0]);
        box.append (card);
        check_dragged_type (card);
        foreach (int i in new int[] { 1, 0, 2, 3, 1, 2, 0 }) {
            check_reuse (box, reused, new Layouts.ItemRow (rows[i]));
            check_reuse (box, card, new Layouts.ItemBoard (rows[i]));
        }

        rows[0].item.content = "Renamed";
        rows[0].item.updated ();
        rows[1].item.sensitive = false;
        assert_true (reused.sensitive);
        assert_true (describe (reused).contains ("Renamed"));

        var tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (reused, tracked);
        collect_all_widgets (card, tracked);
        box.remove (reused);
        box.remove (card);
        reused.clean_up ();
        card.clean_up ();
        reused = null;
        card = null;
        window.destroy ();
        assert_widgets_released (tracked);
        Services.Store.instance ().delete_project (busy_project);
    }

    private void test_open_row_survives_sorting_and_scrolling () {
        var sorted_project = make_long_project ();
        sorted_project.sorted_by = SortedByType.NAME;
        var tasks = new Models.TaskList.for_project (sorted_project);
        var page = new Widgets.TaskPage (tasks) { empty = false };
        var window = new Gtk.Window () { child = page, default_width = 700, default_height = 500 };
        window.present ();
        wait_for_type (page, typeof (Layouts.ItemRow));

        var row = (Layouts.ItemRow) find_type (page, typeof (Layouts.ItemRow));
        var item = row.item;
        row.edit = true;
        run_for (300);
        var focus = window.focus_widget;
        assert_true (focus != null && focus.is_ancestor (row));

        item.content = ((Models.TaskRow) tasks.get_item (4)).item.content + "x";
        Services.Store.instance ().update_item (item);
        run_for (300);
        assert_true (((Models.TaskRow) tasks.get_item (4)).item == item);
        assert_true (row.edit && row.get_mapped () && row.item == item);
        assert_true (window.focus_widget == focus);

        page.vadjustment.value = page.vadjustment.upper;
        run_for (300);
        assert_false (row.get_mapped ());
        page.vadjustment.value = 0;
        run_for (300);
        assert_true (row.edit && row.get_mapped ());

        page.vadjustment.value = page.vadjustment.upper;
        run_for (300);
        var tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (row, tracked, false);
        row = null;
        focus = null;
        Services.Store.instance ().delete_item (item);
        run_for (300);
        assert_widgets_released (tracked);

        page.clean_up ();
        window.destroy ();
        Services.Store.instance ().delete_project (sorted_project);
    }

    private void check_view_released (owned Gtk.Widget view, Type header_type) {
        var window = new Gtk.Window () { child = view, default_width = 700, default_height = 500 };
        window.present ();
        wait_for_type (view, typeof (Layouts.ItemRow));
        assert_true (find_type (view, header_type) != null);

        var tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (view, tracked, false);

        if (view is Views.Today) {
            ((Views.Today) view).clean_up ();
        } else {
            ((Views.Scheduled.Scheduled) view).clean_up ();
        }

        window.child = null;
        window.destroy ();
        window = null;
        view = null;
        assert_widgets_released (tracked);
    }

    private Layouts.ProjectRow? find_project_row (Gtk.Widget widget, Objects.Project wanted) {
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var row = child as Layouts.ProjectRow;
            if (row != null && row.project == wanted) {
                return row;
            }

            row = find_project_row (child, wanted);
            if (row != null) {
                return row;
            }
        }

        return null;
    }

    private void test_sidebar_follows_projects () {
        var store = Services.Store.instance ();
        Objects.Project[] projects = {};
        for (int i = 0; i < 3; i++) {
            projects += new Objects.Project () {
                id = "ui-memory-sidebar-%d".printf (i), name = "Project %d".printf (i), source_id = project.source_id,
                child_order = 100 + i, collapsed = true
            };
            store.insert_project (projects[i]);
        }

        var source_row = new Layouts.SidebarSourceRow (project.source);
        var listbox = new Gtk.ListBox ();
        listbox.append (source_row);
        var window = new Gtk.Window () { child = listbox, default_width = 350, default_height = 800 };
        window.present ();
        run_for (400);

        var first = find_project_row (source_row, projects[0]);
        var last = find_project_row (source_row, projects[2]);
        assert_true (first != null && last != null && first.get_index () + 2 == last.get_index ());

        store.place_project (projects[2], projects[0]);
        run_for (50);
        assert_true (find_project_row (source_row, projects[2]) == last);
        assert_true (last.get_index () + 1 == first.get_index ());
        last = null;

        Services.EventBus.get_default ().pane_selected (PaneType.PROJECT, projects[2].id);
        projects[2].parent_id = projects[0].id;
        store.update_project (projects[2]);
        run_for (50);
        last = find_project_row (first, projects[2]);
        assert_true (last != null && last.get_parent () != first.get_parent ());

        var tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (last, tracked, false);
        last = null;
        projects[2].is_archived = true;
        store.archive_project (projects[2]);
        run_for (400);
        assert_null (find_project_row (source_row, projects[2]));
        assert_widgets_released (tracked);

        first = null;
        tracked = new Gee.ArrayList<TrackedWidget> ();
        collect_all_widgets (source_row, tracked, false);
        source_row.clean_up ();
        listbox.remove (source_row);
        source_row = null;
        window.destroy ();
        window = null;
        assert_widgets_released (tracked);
        foreach (var added in projects) {
            store.delete_project.begin (added);
        }
    }

    private void test_cancel_project_loading () {
        var view = new Views.Project (project);
        var released = GLib.WeakRef (view);
        view.clean_up ();
        view = null;
        drain_pending ();
        assert_null (released.get ());
    }

    private void test_pinned_card_keyboard_focus () {
        var pins = new Widgets.PinnedItemsBox (project);
        var window = new Gtk.Window () { child = pins, default_width = 500, default_height = 500 };
        window.present ();
        settle_frames ();
        window.set_focus (null);
        var card = pins.items_map["ui-memory-task-0"];
        assert_true (card.pin_mode);
        assert_true (card.parent is Adw.WrapBox);
        assert_true (card.child_focus (Gtk.DirectionType.TAB_FORWARD));
        assert_true (window.focus_widget != null && window.focus_widget.is_ancestor (card));
        window.set_focus (null);
        assert_true (card.grab_focus ());
        assert_true (window.focus_widget != null && window.focus_widget.is_ancestor (card));
        pins.clean_up ();
        window.child = null;
        window.destroy ();

        // Ordinary board cards still focus their row inside a Gtk.ListBox.
        var row = new Layouts.ItemBoard (task_row_of (Services.Store.instance ().get_item ("ui-memory-task-1")));
        var listbox = new Gtk.ListBox ();
        listbox.append (row);
        // A fixed size, like a board column: the natural size of a bare window can exceed a small
        // X11 screen, which then allocates the list less than it measured.
        window = new Gtk.Window () { child = listbox, default_width = 500, default_height = 500 };
        window.present ();
        settle_frames ();
        assert_true (row.grab_focus ());
        assert_true (window.focus_widget == row);
        row.clean_up ();
        window.destroy ();
    }

    private void test_navigation_keeps_previous_and_releases_older_page () {
        var app = Planify.instance;
        try {
            assert_true (app.register ());
        } catch (Error e) {
            error ("Cannot register test application: %s", e.message);
        }
        Services.Settings.get_default ().settings.set_string ("local-inbox-project-id", project.id);
        Services.Settings.get_default ().settings.set_boolean ("backup-automatic", false);
        var window = new MainWindow (app);
        app.main_window = window;
        window.present ();
        settle_frames ();

        project.view_style = ProjectViewStyle.LIST;
        for (int cycle = 0; cycle < 3; cycle++) {
            var page = window.add_project_view (project);
            var released = GLib.WeakRef (page);
            settle_frames ();
            window.add_today_view ();
            settle_frames ();
            // Returning to the previous page must reuse it, not rebuild it.
            assert_true (window.add_project_view (project) == page);
            settle_frames ();
            window.add_today_view ();
            page = null;
            settle_frames ();
            assert_true (released.get () != null);
            window.add_labels_view ();
            // Eviction is queued after the page transition; allow frame scheduling to settle
            // even when other tests or profiling consume CPU.
            var deadline = get_monotonic_time () + 3 * TimeSpan.SECOND;
            while (released.get () != null && get_monotonic_time () < deadline) {
                settle_frames ();
            }
            assert_null (released.get ());
        }

        // Exercise another navigation before the pending page change finishes.
        var page = window.add_project_view (project);
        var released = GLib.WeakRef (page);
        window.add_today_view ();
        assert_true (window.add_project_view (project) == page);
        window.add_labels_view ();
        page = null;
        settle_frames ();
        assert_true (released.get () != null);
        window.add_today_view ();
        var deadline = get_monotonic_time () + 3 * TimeSpan.SECOND;
        while (released.get () != null && get_monotonic_time () < deadline) {
            settle_frames ();
        }
        assert_null (released.get ());
        window.destroy ();
    }

    /*
     * GDK may warn about its frame timing bookkeeping while a popover opens, under Wayland
     * ("Duplicate call to gdk_frame_timings_presented()") and under Xvfb in CI
     * ("gdk_frame_timings_submitted() called on submitted frame"). g_test_init () makes warnings
     * fatal, so that display timing would abort the run. Only those messages are dropped;
     * everything else goes to the default writer.
     */
    private GLib.LogWriterOutput test_log_writer (GLib.LogLevelFlags log_level, GLib.LogField[] fields) {
        if ((log_level & GLib.LogLevelFlags.LEVEL_WARNING) != 0) {
            string? domain = null;
            string? message = null;

            foreach (var field in fields) {
                if (field.key == "GLIB_DOMAIN") {
                    domain = (string) field.value;
                } else if (field.key == "MESSAGE") {
                    message = (string) field.value;
                }
            }

            if (domain == "Gdk" && message != null && "gdk_frame_timings_" in message) {
                return GLib.LogWriterOutput.HANDLED;
            }
        }

        return GLib.Log.writer_default (log_level, fields);
    }

    public int main (string[] args) {
        GLib.Log.set_writer_func (test_log_writer);

        if (Environment.get_variable ("PLANIFY_UI_SCENARIO") == "extended") {
            if (!Gtk.init_check ()) return 77;
            Adw.init ();
            return PlanifyUIScenarios.run ();
        }
        Test.init (ref args);
        if (!Gtk.init_check ()) {
            return 77;
        }
        Adw.init ();
        string data_home = Environment.get_variable ("XDG_DATA_HOME");
        assert_true (data_home != null && data_home.has_suffix ("/ui-memory/test-core-data"));
        string app_dir = data_home + "/io.github.alainm23.planify";
        DirUtils.create_with_parents (app_dir, 0700);
        FileUtils.remove (app_dir + "/database.db");
        Services.Database.get_default ().init_database ();
        assert_cmpint (Services.Store.instance ().items.size, CompareOperator.EQ, 0);
        var app = Planify.instance;
        assert_cmpint (Services.Store.instance ().sources.size, CompareOperator.EQ, 0);
        var source = new Objects.Source ();
        source.id = "ui-memory-source";
        source.source_type = SourceType.LOCAL;
        source.data = new Objects.SourceData ();
        Services.Store.instance ().insert_source (source);
        project = new Objects.Project ();
        project.id = "ui-memory-project";
        project.name = project.id;
        project.source_id = Services.Store.instance ().sources[0].id;
        Services.Store.instance ().insert_project (project);
        Services.Settings.get_default ().settings.set_string ("local-inbox-project-id", project.id);
        Services.Settings.get_default ().settings.set_boolean ("backup-automatic", false);
        var section = new Objects.Section ();
        section.id = "ui-memory-section";
        section.name = "Test section";
        section.project_id = project.id;
        Services.Store.instance ().insert_section (section);
        var label = new Objects.Label ();
        label.id = "ui-memory-label";
        label.name = "Test label";
        label.source_id = project.source_id;
        Services.Store.instance ().insert_label (label);
        for (int i = 0; i < 60; i++) {
            var item = new Objects.Item ();
            item.id = "ui-memory-task-%d".printf (i);
            item.project_id = project.id;
            item.section_id = i % 2 == 0 ? section.id : "";
            if (i == 3 || i == 4) {
                item.section_id = section.id;
                item.parent_id = "ui-memory-task-%d".printf (i - 1);
            }
            item.pinned = i == 0;
            Services.Store.instance ().insert_item (item);
            item.add_label_if_not_exists (label);
        }
        Test.add_func ("/ui/memory/headerbar_disconnects_settings", test_headerbar_disconnects_settings);
        Test.add_func ("/ui/memory/rapid_list_board_switching", test_rapid_list_board_switching);
        Test.add_func ("/ui/memory/sidebar_list_grid_switching", test_sidebar_list_grid_switching);
        Test.add_func ("/ui/memory/sidebar_follows_projects", test_sidebar_follows_projects);
        Test.add_func ("/ui/memory/project_releases_populated_children", test_project_releases_populated_children);
        Test.add_func ("/ui/memory/date_picker_releases_descendants", test_date_picker_releases_descendants);
        Test.add_func ("/ui/memory/editor_and_progress_widgets_release", test_editor_and_progress_widgets_release);
        Test.add_func ("/ui/memory/today_and_scheduled_views_release", test_today_and_scheduled_views_release);
        Test.add_func ("/ui/memory/task_action_menu_is_lazy_and_reused", test_task_action_menu_is_lazy_and_reused);
        Test.add_func ("/ui/memory/pinned_card_keyboard_focus", test_pinned_card_keyboard_focus);
        Test.add_func ("/ui/memory/project_list_only_builds_visible_rows", test_project_list_only_builds_visible_rows);
        Test.add_func ("/ui/memory/reused_row_looks_like_a_new_one", test_reused_row_looks_like_a_new_one);
        Test.add_func ("/ui/memory/open_row_survives_sorting_and_scrolling", test_open_row_survives_sorting_and_scrolling);
        Test.add_func ("/ui/memory/cancel_project_loading", test_cancel_project_loading);
        Test.add_func ("/ui/memory/navigation_keeps_previous_and_releases_older_page", test_navigation_keeps_previous_and_releases_older_page);
        PlanifyTaskUtilsTests.register ();
        return Test.run ();
    }
}
