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

public class Views.Label : Adw.Bin {
    private Layouts.HeaderBar headerbar;
    private Gtk.Image title_icon;
    private Gtk.Label title_label;
    private Gtk.ListBox listbox;
    private Gtk.Stack listbox_stack;
    private Adw.StatusPage listbox_placeholder;
    private Gtk.Revealer indicator_revealer;
    private Widgets.FilterFlowBox filters_flowbox;

    // Shared by every label, as one view instance is reused for each.
    private Layouts.ItemSortFilter sort_filter;

    public Gee.HashMap<string, Layouts.ItemRow> items;
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    private bool has_visible_items {
        get {
            foreach (Layouts.ItemRow row in items.values) {
                if (sort_filter.matches (row.item)) {
                    return true;
                }
            }

            return false;
        }
    }

    Objects.Label _label;
    public Objects.Label label {
        get {
            return _label;
        }

        set {
            _label = value;
            update_request ();
            add_items ();
        }
    }

    ~Label () {
        debug ("Destroying - Views.Label\n");
    }

    construct {
        items = new Gee.HashMap<string, Layouts.ItemRow> ();
        sort_filter = new Layouts.ItemSortFilter (Objects.Filters.Labels.get_default (), "label");

        var view_setting_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_end = 12,
            popover = sort_filter.build_popover (),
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
    
        title_icon = new Gtk.Image.from_icon_name (Objects.Filters.Labels.get_default ().icon_name) {
            pixel_size = 16,
            valign = CENTER,
            halign = CENTER,
            css_classes = { "view-icon" }
        };

        title_label = new Gtk.Label (null) {
            css_classes = { "font-bold", "title-2" },
            ellipsize = END,
            halign = START
        };

        var title_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_start = 30
        };

        title_box.append (title_icon);
        title_box.append (title_label);

        listbox = new Gtk.ListBox () {
            valign = Gtk.Align.START,
            activate_on_single_click = true,
            selection_mode = Gtk.SelectionMode.SINGLE,
            hexpand = true,
            css_classes = { "listbox-background" }
        };

        listbox.set_sort_func ((row1, row2) => {
            return sort_filter.compare (((Layouts.ItemRow) row1).item, ((Layouts.ItemRow) row2).item);
        });

        listbox.set_filter_func ((row) => {
            return sort_filter.matches (((Layouts.ItemRow) row).item);
        });

        update_header_func ();

        var listbox_content = new Adw.Bin () {
            margin_top = 20,
            margin_end = 24,
            child = listbox
        };

        listbox_placeholder = new Adw.StatusPage ();
        listbox_placeholder.icon_name = "check-round-outline-symbolic";
        listbox_placeholder.title = _("Add Some Tasks");
        listbox_placeholder.description = _("Press 'a' to create a new task");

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

        listbox_stack = new Gtk.Stack () {
            vexpand = true,
            hexpand = true,
            transition_type = Gtk.StackTransitionType.CROSSFADE
        };

        listbox_stack.add_named (listbox_content, "listbox");
        listbox_stack.add_named (listbox_placeholder, "placeholder");

        var content_box = new Gtk.Box (VERTICAL, 0) {
            hexpand = true,
            vexpand = true
        };

        content_box.append (title_box);
        content_box.append (filters_flowbox);
        content_box.append (listbox_stack);

        var content_clamp = new Adw.Clamp () {
            maximum_size = 864,
            tightening_threshold = 600,
            margin_bottom = 64,
            child = content_box
        };

        var scrolled_window = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            hexpand = true,
            vexpand = true,
            child = content_clamp
        };

        var magic_button = new Widgets.MagicButton ();

        var content_overlay = new Gtk.Overlay () {
            hexpand = true,
            vexpand = true,
            child = scrolled_window
        };

        content_overlay.add_overlay (magic_button);

        var toolbar_view = new Adw.ToolbarView ();
        toolbar_view.add_top_bar (headerbar);
        toolbar_view.content = content_overlay;

        child = toolbar_view;

        Timeout.add (listbox_stack.transition_duration, () => {
            validate_placeholder ();
            return GLib.Source.REMOVE;
        });

        signal_map[Services.Store.instance ().item_added.connect (valid_add_item)] = Services.Store.instance ();
        signal_map[Services.Store.instance ().item_deleted.connect (valid_delete_item)] = Services.Store.instance ();
        signal_map[Services.Store.instance ().item_updated.connect (valid_update_item)] = Services.Store.instance ();
        signal_map[Services.Store.instance ().item_archived.connect (valid_delete_item)] = Services.Store.instance ();
        signal_map[Services.Store.instance ().item_unarchived.connect ((item) => {
            valid_add_item (item);
        })] = Services.Store.instance ();

        signal_map[Services.EventBus.get_default ().checked_toggled.connect ((item, old_checked) => {
            if (!old_checked) {
                valid_delete_item (item);
            } else {
                valid_add_item (item);
            }
        })] = Services.EventBus.get_default ();

        signal_map[headerbar.back_activated.connect (() => {
            // In the Labels window, going back stays in that window.
            var window = get_root () as ViewWindow;
            if (window != null) {
                window.show_labels ();
            } else {
                Services.EventBus.get_default ().pane_selected (PaneType.FILTER, Objects.Filters.Labels.get_default ().view_id);
            }
        })] = headerbar;
        
        signal_map[scrolled_window.vadjustment.value_changed.connect (() => {
            headerbar.revealer_title_box (scrolled_window.vadjustment.value >= Constants.HEADERBAR_TITLE_SCROLL_THRESHOLD);            
        })] = scrolled_window.vadjustment;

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

        // All rows are loaded, so re-sort and re-filter rather than rebuild.
        signal_map[sort_filter.changed.connect (() => {
            update_header_func ();
            listbox.invalidate_sort ();
            listbox.invalidate_filter ();
            listbox.invalidate_headers ();
            validate_placeholder ();
        })] = sort_filter;

        check_default_filters ();
    }

    private void validate_placeholder () {
        if (items.size > 0 && !has_visible_items) {
            listbox_placeholder.title = _("No tasks found");
            listbox_placeholder.description = _("No tasks match the selected filters");
        } else {
            listbox_placeholder.title = _("Add Some Tasks");
            listbox_placeholder.description = _("Press 'a' to create a new task");
        }

        listbox_stack.visible_child_name = has_visible_items ? "listbox" : "placeholder";
        check_default_filters ();
    }

    private void check_default_filters () {
        indicator_revealer.reveal_child = !sort_filter.is_default ();
    }

    private void update_header_func () {
        if (sort_filter.sorted_by_project ()) {
            listbox.set_header_func (Layouts.ItemSortFilter.project_header_func);
        } else {
            listbox.set_header_func (null);
        }
    }

    private void valid_add_item (Objects.Item item, bool insert = true) {
        if (!items.has_key (item.id) && item.has_label (label.id)
            && insert) {
            add_item (item);
        }

        validate_placeholder ();
    }

    private void valid_delete_item (Objects.Item item) {
        if (items.has_key (item.id)) {
            items[item.id].hide_destroy ();
            items.unset (item.id);
        }

        validate_placeholder ();
    }

    private void valid_update_item (Objects.Item item) {
        if (items.has_key (item.id) && (!item.has_label (label.id) || item.checked)) {
            items[item.id].hide_destroy ();
            items.unset (item.id);
            Services.EventBus.get_default ().unfocus_item ();
            return;
        }

        if (items.has_key (item.id)) {
            items[item.id].update_request ();
            // The edit may move the task under the current sort, or out of the filters.
            items[item.id].changed ();
        }

        valid_add_item (item);
    }

    private void add_items () {
        foreach (Layouts.ItemRow row in items.values) {
            listbox.remove (row);
        }

        items.clear ();

        foreach (Objects.Item item in Services.Store.instance ().get_items_by_label (label, false)) {
            add_item (item);
        }

        validate_placeholder ();
    }

    private void add_item (Objects.Item item) {
        items[item.id] = new Layouts.ItemRow (item);
        items[item.id].disable_drag_and_drop ();
        listbox.append (items[item.id]);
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

    public void clean_up () {
        sort_filter.clean_up ();
        listbox.set_sort_func (null);
        listbox.set_filter_func (null);
        listbox.set_header_func (null);

        foreach (var row in Util.get_default ().get_children (listbox)) {
            ((Layouts.ItemRow) row).clean_up ();
        }

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}