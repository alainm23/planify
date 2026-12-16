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
        var delete_controller = new Gtk.ShortcutController ();
        delete_controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("Delete"),
            new Gtk.CallbackAction ((widget, args) => {
                return delete_from_keyboard ();
            })
        ));
        
        add_controller (delete_controller);

        var activate_controller = new Gtk.ShortcutController () {
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };
        string[] open_keys = { "Return", "KP_Enter" };
        foreach (string key in open_keys) {
            activate_controller.add_shortcut (new Gtk.Shortcut (
                Gtk.ShortcutTrigger.parse_string (key),
                new Gtk.CallbackAction ((widget, args) => {
                    if (!has_keyboard_focus ()) {
                        return false;
                    }

                    if (Services.EventBus.get_default ().multi_select_active_in (this)) {
                        toggle_selected ();
                    } else {
                        open_details ();
                    }

                    return true;
                })
            ));
        }

        activate_controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("space"),
            new Gtk.CallbackAction ((widget, args) => {
                if (!has_keyboard_focus ()) {
                    return false;
                }

                if (Services.EventBus.get_default ().multi_select_active_in (this)) {
                    toggle_selected ();
                } else {
                    toggle_checked ();
                }

                return true;
            })
        ));

        add_controller (activate_controller);
    }

    private bool has_keyboard_focus () {
        var window = get_root () as Gtk.Window;
        return !is_editing && window != null && window.get_focus () == this;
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
