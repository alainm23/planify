/*
 * Copyright © 2026 Alain M. (https://github.com/alainm23/planify)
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
 */

public class Layouts.SidebarLabelRow : Gtk.ListBoxRow {
    public Objects.Label label { get; construct; }

    private Gtk.Image icon;
    private Gtk.Label name_label;
    private Gtk.Label count_label;
    private Gtk.Revealer count_revealer;
    private Adw.Bin handle_grid;
    private Gtk.Popover? menu_popover = null;

    private static string selected_id = "";

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public SidebarLabelRow (Objects.Label label) {
        Object (
            label: label
        );
    }

    ~SidebarLabelRow () {
        debug ("Destroying - Layouts.SidebarLabelRow\n");
    }

    construct {
        css_classes = { "row", "transition", "no-padding" };

        icon = new Gtk.Image.from_icon_name ("tag-outline-symbolic") {
            css_classes = { "icon-color" },
            valign = Gtk.Align.CENTER,
            width_request = 22
        };

        name_label = new Gtk.Label (null) {
            valign = Gtk.Align.CENTER,
            ellipsize = Pango.EllipsizeMode.END,
            hexpand = true,
            halign = Gtk.Align.START
        };

        count_label = new Gtk.Label (null) {
            margin_end = 3,
            css_classes = { "caption", "dimmed" }
        };

        count_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            child = count_label
        };

        var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_end = 12,
            margin_start = 3,
            margin_top = 6,
            margin_bottom = 6
        };
        box.append (icon);
        box.append (name_label);
        box.append (count_revealer);

        handle_grid = new Adw.Bin () {
            css_classes = { "transition", "selectable-item" },
            child = box
        };

        child = handle_grid;
        update_request ();
        update_count ();
        Services.Settings.get_default ().settings.bind ("show-tasks-count", count_revealer, "reveal_child", GLib.SettingsBindFlags.DEFAULT);

        var select_gesture = new Gtk.GestureClick ();
        handle_grid.add_controller (select_gesture);
        signal_map[select_gesture.released.connect (() => {
            Services.EventBus.get_default ().pane_selected (PaneType.LABEL, label.id);
        })] = select_gesture;

        signal_map[activate.connect (() => {
            Services.EventBus.get_default ().pane_selected (PaneType.LABEL, label.id);
        })] = this;

        var menu_gesture = new Gtk.GestureClick () {
            button = Gdk.BUTTON_SECONDARY
        };
        handle_grid.add_controller (menu_gesture);
        signal_map[menu_gesture.pressed.connect (on_menu_pressed)] = menu_gesture;

        show_selected ();
        signal_map[Services.EventBus.get_default ().pane_selected.connect ((pane_type, id) => {
            selected_id = pane_type == PaneType.LABEL ? id : "";
            show_selected ();
        })] = Services.EventBus.get_default ();

        signal_map[label.updated.connect (update_request)] = label;
        signal_map[label.label_count_updated.connect (update_count)] = label;
    }

    private void update_request () {
        name_label.label = label.name;
        Util.get_default ().set_widget_color (Util.get_default ().get_color (label.color), icon);
    }

    private void update_count () {
        int count = label.label_count;
        count_label.label = count > 0 ? count.to_string () : "";
    }

    private void show_selected () {
        if (selected_id == label.id) {
            handle_grid.add_css_class ("selected");
        } else {
            handle_grid.remove_css_class ("selected");
        }
    }

    private void on_menu_pressed (int n_press, double x, double y) {
        if (menu_popover == null) {
            menu_popover = build_context_menu ();
            menu_popover.set_parent (this);
        }

        menu_popover.pointing_to = { (int) x, (int) y, 1, 1 };
        menu_popover.popup ();
    }

    private Gtk.Popover build_context_menu () {
        var favorite_item = new Widgets.ContextMenu.MenuItem (_("Remove From Favorites"), "star-outline-thick-symbolic");
        var edit_item = new Widgets.ContextMenu.MenuItem (_("Edit Label"), "edit-symbolic");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (favorite_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (edit_item);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            child = menu_box,
            position = Gtk.PositionType.BOTTOM,
            width_request = 250
        };

        signal_map[favorite_item.clicked.connect (() => {
            popover.popdown ();
            label.update_favorite.begin (false);
        })] = favorite_item;

        signal_map[edit_item.clicked.connect (() => {
            popover.popdown ();
            var dialog = new Dialogs.Label (label);
            dialog.present (Planify._instance.main_window);
        })] = edit_item;

        return popover;
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        signal_map.clear ();

        if (menu_popover != null) {
            menu_popover.unparent ();
            menu_popover = null;
        }
    }
}
