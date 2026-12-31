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

public class Views.Today : Adw.Bin {
    private Layouts.HeaderBar headerbar;
    private Widgets.ScheduleButton reschedule_button;
    private Gtk.Label title_label;
    private Gtk.Label date_label;
    #if WITH_EVOLUTION
    private Widgets.EventsList event_list;
    private Gtk.Revealer event_list_revealer;
    #endif
    private Widgets.TaskPage page;
    private Models.TaskList tasks;
    private Gtk.Box overdue_header;
    private Gtk.Box today_header;
    private Gtk.Box completed_header;
    private Gee.ArrayList<Objects.Item> overdue_items = new Gee.ArrayList<Objects.Item> ();
    private bool has_tasks = false;
    private Gtk.Revealer indicator_revealer;
    private Widgets.ContextMenu.MenuCheckPicker priority_filter;
    private Widgets.ContextMenu.MenuCheckPicker assignment_filter;
    private Widgets.ContextMenu.MenuSwitch show_completed_item;
    private Widgets.MultiSelectToolbar multiselect_toolbar;
    private Adw.ToolbarView toolbar_view;
    private bool selecting = false;
    private GLib.WeakRef selection_anchor = GLib.WeakRef (null);

    public GLib.DateTime date { get; set; default = new GLib.DateTime.now_local (); }

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    ~Today () {
        debug ("Destroying - Today View\n");
    }

    construct {
        var indicator_grid = new Gtk.Grid () {
            width_request = 9,
            height_request = 9,
            margin_top = 6,
            margin_end = 6,
            css_classes = { "indicator" }
        };

        indicator_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            child = indicator_grid,
            halign = END,
            valign = START,
            sensitive = false,
        };

        var view_setting_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_end = 12,
            popover = build_view_setting_popover (),
            icon_name = "view-sort-descending-rtl-symbolic",
            css_classes = { "flat" },
            tooltip_text = _("View Option Menu")
        };

        var view_setting_overlay = new Gtk.Overlay ();
        view_setting_overlay.child = view_setting_button;
        view_setting_overlay.add_overlay (indicator_revealer);

        headerbar = new Layouts.HeaderBar () {
            title = Objects.Filters.Today.get_default ().name
        };
        headerbar.pack_end (view_setting_overlay);
        headerbar.open_window_view_id = Objects.Filters.Today.get_default ().view_id;

        var today_icon = Widgets.ViewTitle.create_icon (Objects.Filters.Today.get_default ().icon_name);

        Util.get_default ().set_widget_color (Objects.Filters.Today.get_default ().theme_color (), today_icon);

        date_label = new Gtk.Label (null) {
            css_classes = { "caption" },
            ellipsize = END,
            margin_top = 3
        };

        var title_box = new Widgets.ViewTitle (today_icon, Objects.Filters.Today.get_default ().name);
        title_label = title_box.label;
        title_box.append (date_label);

        #if WITH_EVOLUTION
        event_list = new Widgets.EventsList.for_day (date) {
            margin_top = 12,
            margin_start = 30,
            margin_end = 24
        };

        event_list_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            reveal_child = event_list.has_items,
            child = event_list
        };
        #endif

        var filters = new Widgets.FilterFlowBox () {
            valign = Gtk.Align.START,
            vexpand = false,
            vexpand_set = true,
            base_object = Objects.Filters.Today.get_default ()
        };

        filters.flowbox.margin_start = 30;
        filters.flowbox.margin_top = 12;
        filters.flowbox.margin_end = 12;
        filters.flowbox.margin_bottom = 3;

        reschedule_button = new Widgets.ScheduleButton (_("Reschedule")) {
            visible_clear_button = false,
            visible_no_date = true
        };

        overdue_header = build_header (_("Overdue"), 0, reschedule_button);
        today_header = build_header (_("Today"), 24);
        completed_header = build_header (_("Completed"), 24);

        tasks = new Models.TaskList (fill_tasks);
        page = new Widgets.TaskPage (tasks, false) {
            today_order = true
        };
        page.header.append (title_box);
        #if WITH_EVOLUTION
        page.header.append (event_list_revealer);
        #endif
        page.header.append (filters);

        var magic_button = new Widgets.MagicButton ();

        var content_overlay = new Gtk.Overlay () {
            hexpand = true,
            vexpand = true,
            child = page
        };
        content_overlay.add_overlay (magic_button);

        multiselect_toolbar = new Widgets.MultiSelectToolbar.across_projects ();

        toolbar_view = new Adw.ToolbarView () {
            content = content_overlay,
            reveal_bottom_bars = false
        };
        toolbar_view.add_top_bar (headerbar);
        toolbar_view.add_bottom_bar (multiselect_toolbar);

        child = toolbar_view;
        add_controller (create_shortcuts ());
        update_today_label ();
        update_placeholder ();

        signal_map[Services.EventBus.get_default ().day_changed.connect (() => {
            date = new GLib.DateTime.now_local ();
            update_today_label ();
            tasks.queue_refresh ();
            #if WITH_EVOLUTION
            event_list.refresh (date);
            #endif
        })] = Services.EventBus.get_default ();

        signal_map[tasks.refreshed.connect (update_placeholder)] = tasks;

        signal_map[multiselect_toolbar.closed.connect (() => {
            set_multi_select (false);
        })] = multiselect_toolbar;

        signal_map[Services.EventBus.get_default ().select_item.connect ((row) => {
            var item_row = row as Layouts.ItemBase;
            if (item_row != null && item_row.task_row != null && row.is_ancestor (this)) {
                selection_anchor.set (item_row.task_row);
            }
        })] = Services.EventBus.get_default ();

        signal_map[Services.EventBus.get_default ().select_range.connect ((row) => {
            var item_row = row as Layouts.ItemBase;
            if (item_row != null && item_row.task_row != null && row.is_ancestor (this) && get_mapped ()) {
                select_range_to (item_row.task_row);
            }
        })] = Services.EventBus.get_default ();

        signal_map[magic_button.clicked.connect (() => {
            prepare_new_item ();
        })] = magic_button;

        #if WITH_EVOLUTION
        event_list.change.connect (() => {
            event_list_revealer.reveal_child = event_list.has_items;
        });
        #endif

        signal_map[Services.Settings.get_default ().settings.changed["today-sort-order"].connect (() => {
            page.refresh_from_top ();
        })] = Services.Settings.get_default ().settings;

        signal_map[Objects.Filters.Today.get_default ().filter_added.connect (() => {
            page.refresh_from_top ();
        })] = Objects.Filters.Today.get_default ();

        signal_map[Objects.Filters.Today.get_default ().filter_removed.connect ((filter) => {
            if (filter.filter_type == FilterItemType.ASSIGNMENT) {
                assignment_filter.unchecked (filter);
            }

            page.refresh_from_top ();
        })] = Objects.Filters.Today.get_default ();

        signal_map[Objects.Filters.Today.get_default ().filter_updated.connect (() => {
            page.refresh_from_top ();
        })] = Objects.Filters.Today.get_default ();

        signal_map[reschedule_button.duedate_changed.connect (() => {
            foreach (Objects.Item item in overdue_items.to_array ()) {
                var new_due = item.due.duplicate ();
                new_due.datetime = reschedule_button.duedate.datetime;
                item.update_due (new_due);
            }
        })] = reschedule_button;

        signal_map[page.vadjustment.value_changed.connect (() => {
            headerbar.revealer_title_box (page.vadjustment.value >= Constants.HEADERBAR_TITLE_SCROLL_THRESHOLD);
        })] = page.vadjustment;

        signal_map[Services.EventBus.get_default ().dim_content.connect ((active) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            title_box.sensitive = !active;
            overdue_header.sensitive = !active;
            today_header.sensitive = !active;
            completed_header.sensitive = !active;

            #if WITH_EVOLUTION
            event_list.sensitive = !active;
            #endif
        })] = Services.EventBus.get_default ();
    }

    private static Gtk.Box build_header (string title, int margin_top, Gtk.Widget? button = null) {
        var title_row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
        title_row.append (new Gtk.Label (title) {
            halign = Gtk.Align.START,
            valign = Gtk.Align.CENTER,
            hexpand = true,
            css_classes = { "font-bold" }
        });

        if (button != null) {
            title_row.append (button);
        }

        return new Widgets.ViewTitle.section (title_row, button != null ? 0 : 6) {
            margin_top = margin_top,
            margin_bottom = 6
        };
    }

    private void fill_tasks (Models.TaskList list) {
        var today_items = new Gee.ArrayList<Objects.Item> ();
        var completed_items = new Gee.ArrayList<Objects.Item> ();
        overdue_items = new Gee.ArrayList<Objects.Item> ();

        int today = Utils.Datetime.calendar_day (date);
        foreach (Objects.Item item in Services.Store.instance ().items) {
            int due = item.has_due ? Utils.Datetime.calendar_day (item.due.datetime) : 0;
            int deadline = item.has_deadline ? Utils.Datetime.calendar_day (item.deadline_datetime) : 0;
            bool is_overdue = (due != 0 && due < today) || (deadline != 0 && deadline < today);

            if ((!is_overdue && due != today && deadline != today) || (item.checked && due != today) ||
                item.is_trash || item.was_archived ()) {
                continue;
            }

            if (item.checked) {
                completed_items.add (item);
                continue;
            }

            if (is_overdue) {
                overdue_items.add (item);
            }

            if (due == today || deadline == today) {
                today_items.add (item);
            }
        }

        if (!show_completed_item.active) {
            completed_items.clear ();
        }

        has_tasks = overdue_items.size + today_items.size + completed_items.size > 0;

        if (overdue_items.size > 0) {
            list.add_header (overdue_header);
            add_filtered (list, overdue_items, false);

            if (today_items.size > 0) {
                list.add_header (today_header);
            }
        }

        add_filtered (list, today_items, true);

        if (completed_items.size > 0) {
            list.add_header (completed_header);
            list.add_tasks (completed_items);
        }
    }

    private void add_filtered (Models.TaskList list, Gee.ArrayList<Objects.Item> items, bool can_be_arranged) {
        var sorted_by = SortedByType.parse (Services.Settings.get_default ().settings.get_string ("today-sort-order"));
        if (sorted_by == SortedByType.MANUAL && !can_be_arranged) {
            sorted_by = SortedByType.DUE_DATE;
        }

        var shown = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item item in items) {
            if (Objects.Filters.FilterItem.matches (item, Objects.Filters.Today.get_default ().filters)) {
                shown.add (item);
            }
        }

        if (sorted_by == SortedByType.MANUAL) {
            shown.sort (Utils.TaskUtils.compare_day_order);
        } else {
            shown.sort ((a, b) => Util.get_default ().set_item_sort_func (a, b, sorted_by, SortOrderType.ASC));
        }

        list.add_tasks (shown);
    }

    private static Gtk.ShortcutController create_shortcuts () {
        var controller = new Gtk.ShortcutController () {
            scope = Gtk.ShortcutScope.MANAGED,
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };

        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Control>a"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Views.Today) widget).select_all ();
            })
        ));

        return controller;
    }

    private bool select_all () {
        var focus = (get_root () as Gtk.Window)?.get_focus ();
        if (!get_mapped () || focus is Gtk.Editable || focus is Gtk.TextView ||
            Services.EventBus.get_default ().multi_select_active_elsewhere (this)) {
            return false;
        }

        var rows = new Gee.ArrayList<GLib.Object> ();
        foreach (Models.TaskRow row in tasks.open_rows ()) {
            if (Utils.TaskUtils.is_in_today_order (row.item)) {
                rows.add (row);
            }
        }

        if (rows.is_empty) {
            return false;
        }

        start_multi_select ();
        multiselect_toolbar.select_tasks (rows);
        return true;
    }

    public void start_multi_select () {
        var event_bus = Services.EventBus.get_default ();
        if (selecting || event_bus.multi_select_active_elsewhere (this)) {
            return;
        }

        event_bus.begin_multi_select_from (this);
        set_multi_select (true);
    }

    private void set_multi_select (bool active) {
        if (selecting == active) {
            return;
        }

        selecting = active;
        toolbar_view.reveal_bottom_bars = active;

        var event_bus = Services.EventBus.get_default ();
        event_bus.multi_select_enabled = active;
        event_bus.show_multi_select (active);
        event_bus.magic_button_visible (!active);
        if (active) {
            event_bus.disconnect_typing_accel ();
        } else {
            event_bus.connect_typing_accel ();
        }
    }

    private void select_range_to (Models.TaskRow target) {
        var rows = new Gee.ArrayList<GLib.Object> ();
        foreach (Models.TaskRow row in tasks.open_rows ()) {
            if (Utils.TaskUtils.is_in_today_order (row.item)) {
                rows.add (row);
            }
        }

        int end = rows.index_of (target);
        if (end < 0) {
            return;
        }

        var anchor = selection_anchor.get ();
        int start = anchor != null ? rows.index_of (anchor) : -1;
        if (start < 0) {
            start = end;
        }

        multiselect_toolbar.select_tasks (rows.slice (int.min (start, end), int.max (start, end) + 1));
        selection_anchor.set (target);
    }

    private void update_placeholder () {
        page.empty = !has_tasks;
    }

    public void prepare_new_item (string content = "") {
        var dialog = new Dialogs.QuickAdd ();
        dialog.update_content (content);
        dialog.set_due (Utils.Datetime.get_date_only (date));
        dialog.present (this);
    }

    public void update_today_label () {
        var date_format = "%s %s".printf (
            new GLib.DateTime.now_local ().format ("%a"),
            date.format (Utils.Datetime.get_default_date_format (false, true, false))
        );

        date_label.label = date_format;
        headerbar.subtitle = date_format;
    }

    private Gtk.Popover build_view_setting_popover () {
        var sorted_by_item = new Widgets.ContextMenu.MenuPicker (_ ("Sorting"), "vertical-arrows-long-symbolic") {
            selected = Services.Settings.get_default ().settings.get_string ("today-sort-order")
        };
        sorted_by_item.add_item (_("Custom sort order"), SortedByType.MANUAL.to_string ());
        sorted_by_item.add_item (_("Alphabetically"), SortedByType.NAME.to_string ());
        sorted_by_item.add_item (_("Date"), SortedByType.DUE_DATE.to_string ());
        sorted_by_item.add_item (_("Deadline"), SortedByType.DEADLINE.to_string ());
        sorted_by_item.add_item (_("Date Added"), SortedByType.ADDED_DATE.to_string ());
        sorted_by_item.add_item (_("Date Modified"), SortedByType.UPDATED_DATE.to_string ());
        sorted_by_item.add_item (_("Priority"), SortedByType.PRIORITY.to_string ());

        // Filters
        var priority_items = new Gee.ArrayList<Objects.Filters.FilterItem> ();

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _("P1"),
            value = Constants.PRIORITY_1.to_string ()
        });

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _("P2"),
            value = Constants.PRIORITY_2.to_string ()
        });

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _("P3"),
            value = Constants.PRIORITY_3.to_string ()
        });

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _("P4"),
            value = Constants.PRIORITY_4.to_string ()
        });

        priority_filter = new Widgets.ContextMenu.MenuCheckPicker (_("Priority"), "flag-outline-thick-symbolic");
        priority_filter.set_items (priority_items);

        var labels_filter = new Widgets.ContextMenu.MenuItem (_("Filter by Labels"), "tag-outline-symbolic") {
            arrow = true
        };

        // Assignment filter
        var assignment_items = new Gee.ArrayList<Objects.Filters.FilterItem> ();

        var assigned_to_me_item = new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.ASSIGNMENT,
            name = _("Me"),
            value = "me"
        };
        assignment_items.add (assigned_to_me_item);

        var not_assigned_item = new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.ASSIGNMENT,
            name = _("None"),
            value = "none"
        };
        assignment_items.add (not_assigned_item);

        assignment_filter = new Widgets.ContextMenu.MenuCheckPicker (_("Assignment"), "avatar-default-symbolic");
        assignment_filter.set_items (assignment_items);

        show_completed_item = new Widgets.ContextMenu.MenuSwitch (_ ("Show Completed"), "check-round-outline-symbolic") {
            tooltip_text = _("Display completed tasks in the list")
        };

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (sorted_by_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (new Gtk.Label (_("Filter By")) {
            css_classes = { "heading", "h4" },
            margin_start = 6,
            margin_top = 6,
            margin_bottom = 6,
            halign = Gtk.Align.START
        });
        menu_box.append (priority_filter);
        menu_box.append (labels_filter);
        menu_box.append (assignment_filter);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (show_completed_item);

        var select_item = new Widgets.ContextMenu.MenuItem (_("Select"), "list-large-symbolic");
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (select_item);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            position = Gtk.PositionType.BOTTOM,
            child = menu_box,
            width_request = 250
        };

        signal_map[sorted_by_item.notify["selected"].connect (() => {
            Services.Settings.get_default ().settings.set_string ("today-sort-order", sorted_by_item.selected);
        })] = sorted_by_item;

        signal_map[select_item.clicked.connect (() => {
            popover.popdown ();
            start_multi_select ();
        })] = select_item;

        signal_map[popover.show.connect (() => {
            select_item.visible = !Services.EventBus.get_default ().multi_select_active_elsewhere (this);
        })] = popover;

        signal_map[show_completed_item.activate_item.connect (() => {
            tasks.refresh ();
            update_placeholder ();
        })] = show_completed_item;

        signal_map[priority_filter.filter_change.connect ((filter, active) => {
            if (active) {
                Objects.Filters.Today.get_default ().add_filter (filter);
            } else {
                Objects.Filters.Today.get_default ().remove_filter (filter);
            }
        })] = priority_filter;

        signal_map[labels_filter.activate_item.connect (() => {
            Dialogs.LabelPicker.present_filter (Objects.Filters.Today.get_default (), null, this);
        })] = labels_filter;

        signal_map[assignment_filter.filter_change.connect ((filter, active) => {
            if (active) {
                Objects.Filters.Today.get_default ().add_filter (filter);
            } else {
                Objects.Filters.Today.get_default ().remove_filter (filter);
            }
        })] = assignment_filter;

        return popover;
    }

    public void clean_up () {
        reschedule_button.clean_up ();
        multiselect_toolbar.clean_up ();
        page.clean_up ();

        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        signal_map.clear ();

        #if WITH_EVOLUTION
        event_list.clean_up ();
        #endif
    }
}
