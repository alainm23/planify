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

public abstract class Layouts.ItemBase : Gtk.ListBoxRow {
    public Objects.Item item { get; construct; }

    public string update_id { get; set; default = Util.get_default ().generate_id (); }

    public Gee.HashMap<ulong, GLib.Object> signals_map = new Gee.HashMap<ulong, GLib.Object> ();

    public abstract void update_request ();
    public abstract void hide_destroy ();
    public abstract void delete_request (bool undo = true);
    public abstract void select_row (bool active);
    public abstract void select_in_multi_select ();
    public abstract void checked_toggled (bool active, uint ? time = null);
    public abstract void clean_up ();

    public abstract void open_details ();
    public abstract void toggle_selected ();
    public abstract void toggle_checked ();

    public virtual bool is_editing {
        get {
            return false;
        }
    }

    construct {
        add_controller (create_shortcuts ());
        add_controller (create_activate_shortcuts ());
    }

    private static Gtk.ShortcutController create_activate_shortcuts () {
        var controller = new Gtk.ShortcutController () {
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };

        string[] open_keys = { "Return", "KP_Enter" };
        foreach (string key in open_keys) {
            controller.add_shortcut (new Gtk.Shortcut (
                Gtk.ShortcutTrigger.parse_string (key),
                new Gtk.CallbackAction ((widget, args) => {
                    return ((Layouts.ItemBase) widget).activate_from_keyboard (true);
                })
            ));
        }

        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("space"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).activate_from_keyboard (false);
            })
        ));

        return controller;
    }

    private bool activate_from_keyboard (bool open) {
        if (!has_keyboard_focus ()) {
            return false;
        }

        if (Services.EventBus.get_default ().multi_select_active_in (this)) {
            toggle_selected ();
        } else if (open) {
            open_details ();
        } else {
            toggle_checked ();
        }

        return true;
    }

    public bool has_keyboard_focus () {
        var window = get_root () as Gtk.Window;
        return !is_editing && window != null && window.get_focus () == this;
    }

    /*
     * Static, and the actions use the widget they get: a lambda that captured `this` would keep
     * the row alive through its own controller (row → controller → action → row) and leak it.
     */
    private static Gtk.ShortcutController create_shortcuts () {
        var controller = new Gtk.ShortcutController ();

        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("Delete"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).delete_from_keyboard ();
            })
        ));

        // Alt+Up and Alt+Down move the focused task within its list, like dragging it.
        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Alt>Up"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).move_by (-1);
            })
        ));
        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Alt>Down"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).move_by (1);
            })
        ));

        return controller;
    }

    public virtual bool can_reorder {
        get {
            return true;
        }
    }

    private bool move_by (int step) {
        if (!has_keyboard_focus () || !can_reorder || item.checked || item.project == null ||
            Services.EventBus.get_default ().multi_select_enabled) {
            return false;
        }

        var listbox = parent as Gtk.ListBox;
        if (listbox == null) {
            return false;
        }

        if (item.project.sorted_by != SortedByType.MANUAL) {
            item.project.sorted_by = SortedByType.MANUAL;
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("Order changed to 'Custom sort order'"))
            );
            item.project.update_local ();
        }

        int target = get_index () + step;
        Gtk.ListBoxRow? neighbor = null;
        while (target >= 0) {
            neighbor = listbox.get_row_at_index (target);
            if (neighbor == null || (neighbor.visible && neighbor.get_child_visible ())) {
                break;
            }

            target += step;
        }

        if (target < 0 || neighbor == null) {
            return true;
        }

        listbox.remove (this);
        listbox.insert (this, target);
        grab_focus ();

        Utils.TaskUtils.update_single_item_order (listbox, this, target);
        return true;
    }

    private bool delete_from_keyboard () {
        if (is_editing || Services.EventBus.get_default ().multi_select_enabled) {
            return false;
        }

        var window = get_root () as Gtk.Window;
        var focus = window != null ? window.get_focus () : null;
        if (focus is Gtk.Editable || focus is Gtk.TextView) {
            return false;
        }

        delete_request ();
        return true;
    }

    public void _show_task_completed_toast () {
        if (item.project.show_completed) {
            return;
        }

        Services.EventBus.get_default ().send_task_completed_toast (item.project_id);
    }
}
