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

public class Views.Filter : Adw.Bin {
    public Objects.BaseObject filter { get; construct; }

    private Layouts.ItemSortFilter ? sort_filter = null;
    private Gtk.Revealer indicator_revealer;

    private Layouts.HeaderBar headerbar;
    private Gtk.Image title_icon;
    private Gtk.Label title_label;
    private Widgets.TaskPage page;
    private Models.TaskList tasks;
    private Widgets.MagicButton magic_button;
    private Gtk.Revealer view_setting_revealer;
    private Gtk.MenuButton? project_filter_button = null;
    private Widgets.ProjectPickerCore? project_picker = null;
    private Widgets.FilterFlowBox ? filters_flowbox;
    private Gee.ArrayList<string> selected_project_ids = new Gee.ArrayList<string> ();

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    // Only All Tasks; the Label view has its own ItemSortFilter.
    private bool sorting_supported {
        get {
            return filter is Objects.Filters.AllItems;
        }
    }

    public Filter (Objects.BaseObject filter) {
        Object (
            filter: filter
        );
    }

    ~Filter () {
        debug ("Destroying - Views.Filter\n");
    }

    construct {
        if (sorting_supported) {
            sort_filter = new Layouts.ItemSortFilter (filter, "all-items");
        }

        title_icon = Widgets.ViewTitle.create_icon ();
        var title_box = new Widgets.ViewTitle (title_icon);
        title_label = title_box.label;

        var view_setting_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_end = 12,
            popover = build_view_setting_popover (),
            icon_name = "view-sort-descending-rtl-symbolic",
            css_classes = { "flat" },
            tooltip_text = _("View Option Menu")
        };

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

        var view_setting_overlay = new Gtk.Overlay () {
            child = view_setting_button
        };
        view_setting_overlay.add_overlay (indicator_revealer);

        view_setting_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            child = view_setting_overlay
        };

        headerbar = new Layouts.HeaderBar ();
        headerbar.pack_end (view_setting_revealer);
        headerbar.open_window_view_id = filter.view_id;

        tasks = new Models.TaskList (fill_tasks);
        page = new Widgets.TaskPage (tasks, false) {
            drag_enabled = filter is Objects.Filters.AllItems
        };
        page.header.append (title_box);

        if (filter is Objects.Filters.Completed) {
            page.header.append (build_project_filter ());
        }

        // Removable chips for the active filters, the same affordance the project views offer.
        // The widget renders the current bag on assignment and then keeps itself in sync from
        // BaseObject's filter signals, so it needs no wiring beyond the base_object.
        if (sorting_supported) {
            filters_flowbox = new Widgets.FilterFlowBox () {
                valign = Gtk.Align.START,
                vexpand = false,
                vexpand_set = true,
                base_object = filter
            };

            filters_flowbox.flowbox.margin_start = 30;
            filters_flowbox.flowbox.margin_top = 12;
            filters_flowbox.flowbox.margin_end = 12;
            filters_flowbox.flowbox.margin_bottom = 3;

            page.header.append (filters_flowbox);
        }

        magic_button = new Widgets.MagicButton ();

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
        update_request ();
        update_placeholder ();

        tasks.refresh_on (Services.EventBus.get_default (), "day-changed");
        signal_map[tasks.notify["size"].connect (update_placeholder)] = tasks;

        signal_map[magic_button.clicked.connect (() => {
            prepare_new_item ();
        })] = magic_button;

        signal_map[Services.EventBus.get_default ().theme_changed.connect (() => {
            update_request ();
        })] = Services.EventBus.get_default ();

        signal_map[page.vadjustment.value_changed.connect (() => {
            headerbar.revealer_title_box (page.vadjustment.value >= Constants.HEADERBAR_TITLE_SCROLL_THRESHOLD);
        })] = page.vadjustment;

        signal_map[Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            title_box.sensitive = !active;

            if (filters_flowbox != null) {
                filters_flowbox.sensitive = !active;
            }
        })] = Services.EventBus.get_default ();

        if (sorting_supported) {
            signal_map[sort_filter.changed.connect (() => {
                page.refresh_from_top ();
                update_placeholder ();
                check_default_filters ();
            })] = sort_filter;

            check_default_filters ();
        }
    }

    public void prepare_new_item (string content = "") {
        var inbox_project = Services.Store.instance ().get_project (
            Services.Settings.get_default ().settings.get_string ("local-inbox-project-id")
        );

        var dialog = new Dialogs.QuickAdd ();
        dialog.set_project (inbox_project);
        dialog.update_content (content);

        if (filter is Objects.Filters.Priority) {
            Objects.Filters.Priority priority = ((Objects.Filters.Priority) filter);
            dialog.set_priority (priority.priority);
        } else if (filter is Objects.Filters.Tomorrow) {
            dialog.set_due (Utils.Datetime.get_date_only (
                                new GLib.DateTime.now_local ().add_days (1)
            ));
        } else if (filter is Objects.Filters.Pinboard) {
            dialog.set_pinned (true);
        }

        dialog.present (this);
    }

    private void update_request () {
        if (filter is Objects.Filters.Priority) {
            Objects.Filters.Priority priority = (Objects.Filters.Priority) filter;

            title_icon.icon_name = priority.icon;
            Util.get_default ().set_widget_color (priority.color, title_icon);
            
            title_label.label = priority.title;
        } else {
            title_icon.icon_name = filter.icon_name;
            Util.get_default ().set_widget_color (filter.theme_color (), title_icon);
            title_label.label = filter.name;
        }

        magic_button.visible = !(filter is Objects.Filters.Completed);
        headerbar.title = title_label.label;
        view_setting_revealer.reveal_child = filter is Objects.Filters.Completed || sorting_supported;
    }

    private Gee.ArrayList<Objects.Item> filtered_items () {
        unowned Services.Store store = Services.Store.instance ();

        if (filter is Objects.Filters.Priority) {
            return store.get_items_by_priority (((Objects.Filters.Priority) filter).priority, false);
        } else if (filter is Objects.Filters.Completed) {
            return store.get_items_completed ();
        } else if (filter is Objects.Filters.Tomorrow) {
            return store.get_items_by_date (new GLib.DateTime.now_local ().add_days (1), false);
        } else if (filter is Objects.Filters.Pinboard) {
            return store.get_items_pinned (false);
        } else if (filter is Objects.Filters.Anytime) {
            return store.get_items_no_date (false);
        } else if (filter is Objects.Filters.InProgress) {
            return store.get_items_in_progress (false);
        } else if (filter is Objects.Filters.Repeating) {
            return store.get_items_repeating (false);
        } else if (filter is Objects.Filters.Unlabeled) {
            return store.get_items_unlabeled (false);
        } else if (filter is Objects.Filters.AllItems) {
            return store.get_items_no_parent (false);
        }

        return new Gee.ArrayList<Objects.Item> ();
    }

    private void fill_tasks (Models.TaskList list) {
        var items = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item item in filtered_items ()) {
            if (!item.is_trash && (!sorting_supported || sort_filter.matches (item)) &&
                (selected_project_ids.size == 0 || selected_project_ids.contains (item.project_id))) {
                items.add (item);
            }
        }

        if (filter is Objects.Filters.Completed) {
            list.add_by_completed_day (items);
            return;
        }

        if (sorting_supported) {
            sort_filter.sort (items);
        } else {
            items.sort ((a, b) => a.project_id.collate (b.project_id));
        }

        if (!sorting_supported || sort_filter.sorted_by_project ()) {
            list.add_by_project (items);
        } else {
            list.add_tasks (items);
        }
    }

    private void update_placeholder () {
        page.empty = tasks.size == 0;

        if (filter is Objects.Filters.Completed && selected_project_ids.size > 0) {
            page.placeholder.title = _("No completed tasks");
            page.placeholder.description = _("No tasks found for the selected projects");
        } else if (filter is Objects.Filters.Completed) {
            page.placeholder.title = _("All tasks completed!");
            page.placeholder.description = _("Great job, nothing left to do 🎉");
        } else if (sorting_supported && filter.filters.size > 0) {
            page.placeholder.title = _("No tasks found");
            page.placeholder.description = _("No tasks match the selected filters");
        } else {
            page.placeholder.title = _("Add Some Tasks");
            page.placeholder.description = _("Press 'a' to create a new task");
        }
    }

    private Gtk.Widget build_project_filter () {
        project_picker = new Widgets.ProjectPickerCore.with_multiselect () {
            margin_top = 12
        };

        project_filter_button = new Gtk.MenuButton () {
            label = _("All Projects"),
            popover = new Gtk.Popover () {
                has_arrow = false,
                position = BOTTOM,
                width_request = 260,
                height_request = 300,
                child = project_picker,
                css_classes = { "popover-contents" }
            },
            css_classes = { "flat", "suggestion-chip" },
            margin_start = 30,
            margin_top = 12,
            halign = START
        };

        project_picker.multiselect_changed.connect ((ids) => {
            selected_project_ids = ids;
            update_project_filter_label ();
            page.refresh_from_top ();
            update_placeholder ();
        });

        return project_filter_button;
    }

    private void update_project_filter_label () {
        if (selected_project_ids.size == 0) {
            project_filter_button.label = _("All Projects");
        } else {
            project_filter_button.label = ngettext ("%d Project", "%d Projects", selected_project_ids.size)
                .printf (selected_project_ids.size);
        }
    }

    private Gtk.Popover build_view_setting_popover () {
        if (sorting_supported) {
            return sort_filter.build_popover ();
        }

        var delete_all_completed = new Widgets.ContextMenu.MenuItem (_("Delete All Completed Tasks"), "user-trash-symbolic");
        delete_all_completed.add_css_class ("menu-item-danger");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (delete_all_completed);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            position = Gtk.PositionType.BOTTOM,
            child = menu_box,
            width_request = 250
        };

        delete_all_completed.activate_item.connect (() => {
            var items_checked = Services.Store.instance ().get_items_checked ();

            var dialog = new Adw.AlertDialog (
                GLib.ngettext (
                    "Delete Completed Task",
                    "Delete Completed Tasks",
                    items_checked.size
                ),
                GLib.ngettext (
                    "This will delete %d completed task and its subtasks",
                    "This will delete %d completed tasks and their subtasks",
                    items_checked.size
                ).printf (items_checked.size)
            );

            dialog.body_use_markup = true;
            dialog.add_response ("cancel", _("Cancel"));
            dialog.add_response ("delete", _("Delete"));
            dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
            dialog.present (this);

            dialog.response.connect ((response) => {
                if (response == "delete") {
                    foreach (Objects.Item item in items_checked) {
                        item.delete_item ();
                    }
                }
            });
        });

        return popover;
    }

    /**
     * Reveals the dot on the view-settings button whenever the view is not showing
     * its default sort and no filters, mirroring the project view's affordance.
     */
    private void check_default_filters () {
        indicator_revealer.reveal_child = !sort_filter.is_default ();
    }

    public void clean_up () {
        if (sort_filter != null) {
            sort_filter.clean_up ();
        }

        if (project_picker != null) {
            project_picker.clean_up ();
        }

        page.clean_up ();

        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        signal_map.clear ();
    }
}