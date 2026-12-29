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

public class Views.Scheduled.Scheduled : Adw.Bin {
    private Gtk.Revealer indicator_revealer;
    Widgets.ContextMenu.MenuCheckPicker priority_filter;
    private Widgets.TaskPage page;
    private Models.TaskList tasks;
    private Gee.ArrayList<Views.Scheduled.ScheduledSection> sections = new Gee.ArrayList<Views.Scheduled.ScheduledSection> ();

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    ~Scheduled () {
        debug ("Destroying - Views.Scheduled.Scheduled\n");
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

        var headerbar = new Layouts.HeaderBar () {
            title = Objects.Filters.Scheduled.get_default ().name
        };
        headerbar.pack_end (view_setting_overlay);
        headerbar.open_window_view_id = Objects.Filters.Scheduled.get_default ().view_id;

        var title_icon = Widgets.ViewTitle.create_icon (Objects.Filters.Scheduled.get_default ().icon_name);

        Util.get_default ().set_widget_color (Objects.Filters.Scheduled.get_default ().theme_color (), title_icon);

        var title_box = new Widgets.ViewTitle (title_icon, Objects.Filters.Scheduled.get_default ().name) {
            margin_bottom = 6
        };

        var filters = new Widgets.FilterFlowBox () {
            valign = Gtk.Align.START,
            vexpand = false,
            vexpand_set = true,
            base_object = Objects.Filters.Scheduled.get_default ()
        };

        filters.flowbox.margin_start = 30;
        filters.flowbox.margin_top = 12;
        filters.flowbox.margin_end = 12;
        filters.flowbox.margin_bottom = 3;

        add_days ();
        tasks = new Models.TaskList (fill_tasks);
        page = new Widgets.TaskPage (tasks, false) {
            drag_enabled = false,
            empty = false
        };
        page.header.append (title_box);
        page.header.append (filters);

        var magic_button = new Widgets.MagicButton ();

        var content_overlay = new Gtk.Overlay () {
            hexpand = true,
            vexpand = true,
            child = page
        };

        content_overlay.add_overlay (magic_button);

        var toolbar_view = new Adw.ToolbarView () {
            content = content_overlay
        };
        toolbar_view.add_top_bar (headerbar);

        child = toolbar_view;

        signal_map[magic_button.clicked.connect (() => {
            prepare_new_item ();
        })] = magic_button;

        signal_map[Services.EventBus.get_default ().day_changed.connect (() => {
            var old_sections = sections;
            add_days ();
            tasks.refresh ();

            foreach (var section in old_sections) {
                section.clean_up ();
            }
        })] = Services.EventBus.get_default ();

        signal_map[page.vadjustment.value_changed.connect (() => {
            headerbar.revealer_title_box (page.vadjustment.value >= Constants.HEADERBAR_TITLE_SCROLL_THRESHOLD);
        })] = page.vadjustment;

        signal_map[Services.Settings.get_default ().settings.changed["scheduled-sort-order"].connect (() => {
            page.refresh_from_top ();
        })] = Services.Settings.get_default ().settings;

        signal_map[Objects.Filters.Scheduled.get_default ().filter_added.connect (() => {
            page.refresh_from_top ();
        })] = Objects.Filters.Scheduled.get_default ();

        signal_map[Objects.Filters.Scheduled.get_default ().filter_removed.connect (() => {
            page.refresh_from_top ();
        })] = Objects.Filters.Scheduled.get_default ();

        signal_map[Objects.Filters.Scheduled.get_default ().filter_updated.connect (() => {
            page.refresh_from_top ();
        })] = Objects.Filters.Scheduled.get_default ();

        signal_map[Services.EventBus.get_default ().theme_changed.connect (() => {
            Util.get_default ().set_widget_color (Objects.Filters.Scheduled.get_default ().theme_color (), title_icon);
        })] = Services.EventBus.get_default ();

        signal_map[Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            title_box.sensitive = !active;
            filters.sensitive = !active;
        })] = Services.EventBus.get_default ();
    }

    private void add_days () {
        var date = new GLib.DateTime.now_local ();
        sections = new Gee.ArrayList<Views.Scheduled.ScheduledSection> ();
        sections.add (new Views.Scheduled.ScheduledOverdue (date));

        var month_days = Utils.Datetime.get_days_of_month (date.get_month (), date.get_year ());
        var remaining_days = month_days - date.add_days (7).get_day_of_month ();
        var days_to_iterate = 7;

        if (remaining_days >= 1 && remaining_days <= 3) {
            days_to_iterate += remaining_days;
        }

        sections.add (new Views.Scheduled.ScheduledDay (date));

        for (int i = 0; i < days_to_iterate; i++) {
            date = date.add_days (1);
            sections.add (new Views.Scheduled.ScheduledDay (date));
        }

        month_days = Utils.Datetime.get_days_of_month (date.get_month (), date.get_year ());
        remaining_days = month_days - date.get_day_of_month ();

        if (remaining_days > 3) {
            sections.add (new Views.Scheduled.ScheduledRange (date.add_days (1), date.add_days (remaining_days)));
        }

        for (int i = 0; i < 4; i++) {
            date = date.add_months (1);
            sections.add (new Views.Scheduled.ScheduledMonth (date));
        }
    }

    private void fill_tasks (Models.TaskList list) {
        var items = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item item in Services.Store.instance ().items) {
            if (!item.checked && (item.has_due || item.has_deadline) && !item.is_trash && !item.was_archived ()) {
                items.add (item);
            }
        }

        var sorted_by = SortedByType.parse (Services.Settings.get_default ().settings.get_string ("scheduled-sort-order"));
        items.sort ((a, b) => Util.get_default ().set_item_sort_func (a, b, sorted_by, SortOrderType.ASC));

        bool is_first = true;
        foreach (var section in sections) {
            var contents = new Gee.ArrayList<Objects.Item> ();
            var shown = new Gee.ArrayList<Objects.Item> ();
            foreach (Objects.Item item in items) {
                if (section.contains (item)) {
                    contents.add (item);

                    if (Objects.Filters.FilterItem.matches (item, Objects.Filters.Scheduled.get_default ().filters)) {
                        shown.add (item);
                    }
                }
            }

            section.items = contents;
            if (contents.size == 0 && section.hidden_when_empty) {
                continue;
            }

            section.margin_top = is_first ? 0 : 24;
            section.margin_bottom = shown.size > 0 ? 6 : 0;
            is_first = false;

            list.add_header (section);
            list.add_tasks (shown);
        }
    }

    public void prepare_new_item (string content = "") {
        var dialog = new Dialogs.QuickAdd ();
        dialog.update_content (content);
        dialog.set_due (Utils.Datetime.get_date_only (new GLib.DateTime.now_local ().add_days (1)));
        dialog.present (this);
    }

    private Gtk.Popover build_view_setting_popover () {
        var sorted_by_item = new Widgets.ContextMenu.MenuPicker (_ ("Sorting"), "vertical-arrows-long-symbolic") {
            selected = Services.Settings.get_default ().settings.get_string ("scheduled-sort-order")
        };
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

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (sorted_by_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (new Gtk.Label (_("Filter By")) {
            css_classes = { "caption", "font-bold" },
            margin_start = 6,
            margin_top = 6,
            margin_bottom = 6,
            halign = Gtk.Align.START
        });
        menu_box.append (priority_filter);
        menu_box.append (labels_filter);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            position = Gtk.PositionType.BOTTOM,
            child = menu_box,
            width_request = 250
        };

        signal_map[sorted_by_item.notify["selected"].connect (() => {
            Services.Settings.get_default ().settings.set_string ("scheduled-sort-order", sorted_by_item.selected);
        })] = sorted_by_item;

        signal_map[priority_filter.filter_change.connect ((filter, active) => {
            if (active) {
                Objects.Filters.Scheduled.get_default ().add_filter (filter);
            } else {
                Objects.Filters.Scheduled.get_default ().remove_filter (filter);
            }
        })] = priority_filter;

        signal_map[labels_filter.activate_item.connect (() => {
            Dialogs.LabelPicker.present_filter (Objects.Filters.Scheduled.get_default (), null, this);
        })] = labels_filter;

        return popover;
    }

    public void clean_up () {
        page.clean_up ();

        foreach (var section in sections) {
            section.clean_up ();
        }

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}
