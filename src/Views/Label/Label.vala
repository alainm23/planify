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

public class Views.Label : Adw.Bin, Widgets.SelectionView {
    private Layouts.HeaderBar headerbar;
    private Gtk.Image title_icon;
    private Gtk.Label title_label;
    private Widgets.TaskPage page;
    private Models.TaskList tasks;
    private Gtk.Revealer indicator_revealer;
    private Widgets.FilterFlowBox filters_flowbox;

    // Shared by every label, as one view instance is reused for each.
    private Layouts.ItemSortFilter sort_filter;

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    private bool filtered_out = false;

    private Widgets.TaskSelection _selection;
    public Widgets.TaskSelection selection {
        get {
            return _selection;
        }
    }

    Objects.Label _label;
    public Objects.Label label {
        get {
            return _label;
        }

        set {
            selection.stop ();
            _label = value;
            selection.toolbar.labels_source = value.source;
            update_request ();
            page.refresh_from_top ();
        }
    }

    ~Label () {
        debug ("Destroying - Views.Label\n");
    }

    construct {
        sort_filter = new Layouts.ItemSortFilter (Objects.Filters.Labels.get_default (), "label", false);

        var popover = sort_filter.build_popover ();
        var select_item = new Widgets.ContextMenu.MenuItem (_("Select"), "list-large-symbolic");
        var menu_box = (Gtk.Box) popover.child;
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (select_item);

        var view_setting_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_end = 12,
            popover = popover,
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

        headerbar = new Layouts.HeaderBar ();
        headerbar.back_revealer = true;
        headerbar.pack_end (view_setting_overlay);
    
        title_icon = Widgets.ViewTitle.create_icon (Objects.Filters.Labels.get_default ().icon_name);
        var title_box = new Widgets.ViewTitle (title_icon);
        title_label = title_box.label;

        filters_flowbox = new Widgets.FilterFlowBox () {
            valign = Gtk.Align.START,
            vexpand = false,
            vexpand_set = true,
            base_object = Objects.Filters.Labels.get_default ()
        };

        filters_flowbox.flowbox.margin_start = 30;
        filters_flowbox.flowbox.margin_top = 12;
        filters_flowbox.flowbox.margin_end = 12;
        filters_flowbox.flowbox.margin_bottom = 3;

        tasks = new Models.TaskList (fill_tasks);
        page = new Widgets.TaskPage (tasks, false) {
            drag_enabled = false,
            selection_view = this
        };
        page.header.append (title_box);
        page.header.append (filters_flowbox);

        var magic_button = new Widgets.MagicButton ();

        var content_overlay = new Gtk.Overlay () {
            hexpand = true,
            vexpand = true,
            child = page
        };

        content_overlay.add_overlay (magic_button);

        var toolbar_view = new Adw.ToolbarView ();
        toolbar_view.add_top_bar (headerbar);
        toolbar_view.content = content_overlay;

        _selection = new Widgets.TaskSelection (this, tasks, new Widgets.MultiSelectToolbar.across_projects ());
        selection.attach (toolbar_view);

        child = toolbar_view;

        signal_map[select_item.clicked.connect (() => {
            popover.popdown ();
            selection.start ();
        })] = select_item;

        signal_map[popover.show.connect (() => {
            select_item.visible = !Services.EventBus.get_default ().multi_select_active_elsewhere (this);
        })] = popover;

        signal_map[tasks.refreshed.connect (update_placeholder)] = tasks;

        signal_map[headerbar.back_activated.connect (() => {
            // In the Labels window, going back stays in that window.
            var window = get_root () as ViewWindow;
            if (window != null) {
                window.show_labels ();
            } else {
                Services.EventBus.get_default ().pane_selected (PaneType.FILTER, Objects.Filters.Labels.get_default ().view_id);
            }
        })] = headerbar;
        
        signal_map[page.vadjustment.value_changed.connect (() => {
            headerbar.revealer_title_box (page.vadjustment.value >= Constants.HEADERBAR_TITLE_SCROLL_THRESHOLD);
        })] = page.vadjustment;

        signal_map[magic_button.clicked.connect (() => {
            prepare_new_item ();
        })] = magic_button;

        signal_map[Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            title_box.sensitive = !active;
            filters_flowbox.sensitive = !active;
        })] = Services.EventBus.get_default ();

        signal_map[sort_filter.changed.connect (() => {
            page.refresh_from_top ();
        })] = sort_filter;

        update_placeholder ();
    }

    private void fill_tasks (Models.TaskList list) {
        filtered_out = false;
        if (label == null) {
            return;
        }

        var items = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item item in Services.Store.instance ().get_items_by_label (label, false)) {
            if (item.is_trash) {
                continue;
            }

            if (sort_filter.matches (item)) {
                items.add (item);
            } else {
                filtered_out = true;
            }
        }

        sort_filter.sort (items);
        if (sort_filter.sorted_by_project ()) {
            list.add_by_project (items);
        } else {
            list.add_tasks (items);
        }
    }

    private void update_placeholder () {
        if (filtered_out) {
            page.placeholder.title = _("No tasks found");
            page.placeholder.description = _("No tasks match the selected filters");
        } else {
            page.placeholder.title = _("Add Some Tasks");
            page.placeholder.description = _("Press 'a' to create a new task");
        }

        page.empty = tasks.size == 0;
        indicator_revealer.reveal_child = !sort_filter.is_default ();
    }

    public void update_request () {
        title_label.label = label.name;
        headerbar.title = label.name;
        headerbar.open_window_view_id = ViewWindow.label_view_id (label);
        Util.get_default ().set_widget_color (Util.get_default ().get_color (label.color), title_icon);
    }

    // False in a label's own window, where there is no list to go back to.
    public bool show_back {
        set {
            headerbar.back_revealer = value;
        }
    }

    public void prepare_new_item (string content = "") {
        var dialog = new Dialogs.QuickAdd ();
        dialog.update_content (content);
        
        var labels_map = new Gee.HashMap<string, Objects.Label> ();
        labels_map.set (label.id, label);
        dialog.set_labels (labels_map);

        dialog.present (this);
    }

    public bool can_select_item (Objects.Item item) {
        return true;
    }

    public void clean_up () {
        sort_filter.clean_up ();
        selection.clean_up ();
        page.clean_up ();

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}