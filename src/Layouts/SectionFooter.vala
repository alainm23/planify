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

public class Layouts.SectionFooter : Adw.Bin {
    public Objects.Section section { get; construct; }

    private ulong dim_id = 0;

    public SectionFooter (Objects.Section section) {
        Object (section: section);
    }

    construct {
        var button_box = new Gtk.Box (HORIZONTAL, 6) {
            valign = CENTER
        };
        button_box.append (new Gtk.Image.from_icon_name ("plus-large-symbolic") {
            css_classes = { "color-primary" }
        });
        button_box.append (new Gtk.Label (_("Add tasks")));

        var add_button = new Gtk.Button () {
            child = button_box,
            margin_start = 24,
            margin_bottom = 6,
            margin_top = 3,
            halign = START,
            css_classes = { "flat", "add-button", "drop-target" }
        };
        child = add_button;

        add_button.clicked.connect (on_add_clicked);

        var drop_target = new Gtk.DropTarget (typeof (Layouts.ItemRow), Gdk.DragAction.MOVE);
        add_button.add_controller (drop_target);
        ViewWindow.accept_same_window (drop_target);
        drop_target.drop.connect (on_drop);

        dim_id = Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (!active || Services.EventBus.get_default ().is_dim_target (this)) {
                child.sensitive = !active;
            }
        });
    }

    private void on_add_clicked () {
        var dialog = new Dialogs.QuickAdd ();
        dialog.for_base_object (section);
        dialog.set_new_task_position (NewTaskPosition.END);
        dialog.present (this);
    }

    private bool on_drop (GLib.Value value, double x, double y) {
        if (!ViewWindow.same_window (this, value)) {
            return false;
        }

        var row = (Layouts.ItemRow) value;
        row.drag_end ();
        Utils.TaskUtils.move_to_end (row.item, section);
        Services.EventBus.get_default ().item_reordered (this, row.item);
        return true;
    }

    public void clean_up () {
        if (dim_id != 0) {
            Services.EventBus.get_default ().disconnect (dim_id);
            dim_id = 0;
        }
    }
}
