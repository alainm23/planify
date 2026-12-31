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

public class Layouts.LabelRow : Gtk.ListBoxRow {
    public Objects.Label label { get; construct; }

    private Gtk.Label name_label;
    private Gtk.Label count_label;
    private Gtk.Revealer count_revealer;
    private Gtk.Revealer main_revealer;
    private Gtk.Image widget_color;
    private Gtk.Box handle_grid;
    private Gtk.Stack count_stack;
    private Adw.Spinner loading_spinner;
    private Gtk.Popover? menu_popover = null;
    private Widgets.ContextMenu.MenuItem favorite_item;
    private Widgets.ReorderChild reorder;

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public LabelRow (Objects.Label label) {
        Object (
            label: label
        );
    }

    ~LabelRow () {
        debug ("Destroying - Layouts.LabelRow\n");
    }

    construct {
        css_classes = { "row", "transition", "no-padding" };

        widget_color = new Gtk.Image.from_icon_name ("tag-outline-symbolic") {
            css_classes = { "icon-color" },
            valign = Gtk.Align.CENTER,
        };

        name_label = new Gtk.Label (label.name) {
            valign = Gtk.Align.CENTER,
            ellipsize = Pango.EllipsizeMode.END
        };

        count_label = new Gtk.Label (label.label_count.to_string ()) {
            css_classes = { "caption", "dimmed" }
        };

        count_revealer = new Gtk.Revealer () {
            reveal_child = int.parse (count_label.label) > 0,
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            child = count_label
        };

        loading_spinner = new Adw.Spinner () {
            valign = Gtk.Align.CENTER
        };

        count_stack = new Gtk.Stack () {
            hexpand = true,
            halign = Gtk.Align.END,
            valign = Gtk.Align.CENTER,
            transition_type = Gtk.StackTransitionType.CROSSFADE
        };
        count_stack.add_named (count_revealer, "count");
        count_stack.add_named (loading_spinner, "loading");

        handle_grid = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_start = 6,
            margin_end = 6,
            margin_top = 6,
            margin_bottom = 6
        };
        handle_grid.append (widget_color);
        handle_grid.append (name_label);
        handle_grid.append (count_stack);

        var hover_bin = new Adw.Bin () {
            css_classes = { "transition", "selectable-item" },
            child = handle_grid
        };

        var menu_gesture = new Gtk.GestureClick () {
            button = 3
        };
        hover_bin.add_controller (menu_gesture);
        signal_map[menu_gesture.pressed.connect (on_menu_pressed)] = menu_gesture;

        reorder = new Widgets.ReorderChild (hover_bin, this);

        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = reorder
        };

        child = main_revealer;
        reorder.build_drag_and_drop ();
        update_request ();

        Timeout.add (main_revealer.transition_duration, () => {
            main_revealer.reveal_child = true;
            return GLib.Source.REMOVE;
        });

        signal_map[label.updated.connect (() => {
            update_request ();
        })] = label;

        signal_map[label.label_count_updated.connect (() => {
            count_label.label = label.label_count.to_string ();
            count_revealer.reveal_child = int.parse (count_label.label) > 0;
        })] = label;

        signal_map[reorder.on_drop_end.connect ((listbox) => {
            update_labels_item_order (listbox);
        })] = reorder;

        signal_map[label.loading_change.connect (() => {
            count_stack.visible_child_name = label.loading ? "loading" : "count";
        })] = label;

        signal_map[main_revealer.notify["child-revealed"].connect (() => {
            reorder.draw_motion_widgets ();
        })] = main_revealer;
    }

    public void update_request () {
        name_label.label = label.name;
        Util.get_default ().set_widget_color (Util.get_default ().get_color (label.color), widget_color);
    }

    private void update_labels_item_order (Gtk.ListBox listbox) {
        unowned Layouts.LabelRow ? label_row = null;
        var row_index = 0;

        do {
            label_row = (Layouts.LabelRow) listbox.get_row_at_index (row_index);

            if (label_row != null) {
                label_row.label.item_order = row_index;
                Services.Store.instance ().update_label (label_row.label);
            }

            row_index++;
        } while (label_row != null);
    }

    private void on_menu_pressed (int n_press, double x, double y) {
        if (menu_popover == null) {
            menu_popover = build_context_menu ();
            menu_popover.set_parent (this);
        } else {
            favorite_item.title = favorite_title ();
        }

        Graphene.Point point;
        if (!handle_grid.parent.compute_point (this, Graphene.Point () { x = (float) x, y = (float) y }, out point)) {
            point = Graphene.Point () { x = (float) x, y = (float) y };
        }

        menu_popover.pointing_to = { (int) point.x, (int) point.y, 1, 1 };
        menu_popover.popup ();
    }

    private Gtk.Popover build_context_menu () {
        favorite_item = new Widgets.ContextMenu.MenuItem (favorite_title (), "star-outline-thick-symbolic");
        var edit_item = new Widgets.ContextMenu.MenuItem (_("Edit Label"), "edit-symbolic");
        var delete_item = new Widgets.ContextMenu.MenuItem (_("Delete Label"), "user-trash-symbolic");
        delete_item.add_css_class ("menu-item-danger");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (favorite_item);
        menu_box.append (edit_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (delete_item);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            child = menu_box,
            position = Gtk.PositionType.BOTTOM,
            width_request = 250
        };

        signal_map[favorite_item.clicked.connect (() => {
            popover.popdown ();
            label.update_favorite.begin (!label.is_favorite);
        })] = favorite_item;

        signal_map[edit_item.clicked.connect (() => {
            var dialog = new Dialogs.Label (label);
            dialog.present (this);
        })] = edit_item;

        signal_map[delete_item.clicked.connect (() => {
            label.delete_label.begin ((Gtk.Window) get_root ());
        })] = delete_item;

        return popover;
    }

    private string favorite_title () {
        return label.is_favorite ? _("Remove From Favorites") : _("Add to Favorites");
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        if (menu_popover != null) {
            menu_popover.unparent ();
            menu_popover = null;
        }

        if (reorder != null) {
            reorder.clean_up ();
            reorder = null;
        }
    }
}
