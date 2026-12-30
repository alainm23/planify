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
 *
 * Authored by: Alain M. <alainmh23@gmail.com>
 */

public class Widgets.FilterChips : Adw.Bin {
    private string _selected = "";
    public string selected {
        get {
            return _selected;
        }

        set {
            if (!buttons.has_key (value)) {
                return;
            }

            updating = true;
            buttons[value].active = true;
            _selected = value;
            updating = false;
        }
    }

    public signal void changed (string id);

    private Gtk.Box box;
    private Gtk.ToggleButton? first_button = null;
    private bool updating = false;

    private Gee.ArrayList<string> ids = new Gee.ArrayList<string> ();
    private Gee.HashMap<string, Gtk.ToggleButton> buttons = new Gee.HashMap<string, Gtk.ToggleButton> ();
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    ~FilterChips () {
        debug ("Destroying - Widgets.FilterChips\n");
    }

    construct {
        box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        child = box;

        var key_controller = new Gtk.EventControllerKey ();
        box.add_controller (key_controller);
        signal_map[key_controller.key_pressed.connect (on_key_pressed)] = key_controller;
    }

    public void add_option (string id, string label) {
        var button = new Gtk.ToggleButton.with_label (label) {
            css_classes = { "filter-chip", "caption" },
            group = first_button
        };

        if (first_button == null) {
            first_button = button;
            button.active = true;
            _selected = id;
        }

        signal_map[button.toggled.connect (() => {
            if (!button.active || updating) {
                return;
            }

            _selected = id;
            changed (id);
        })] = button;

        ids.add (id);
        buttons[id] = button;
        box.append (button);
    }

    private bool on_key_pressed (uint keyval, uint keycode, Gdk.ModifierType state) {
        int current = -1;
        for (int index = 0; index < ids.size; index++) {
            if (buttons[ids[index]].has_focus) {
                current = index;
                break;
            }
        }

        if (current < 0) {
            return false;
        }

        int last = ids.size - 1;
        int target;

        switch (keyval) {
            case Gdk.Key.Left:
            case Gdk.Key.KP_Left:
                target = current > 0 ? current - 1 : last;
                break;
            case Gdk.Key.Right:
            case Gdk.Key.KP_Right:
                target = current < last ? current + 1 : 0;
                break;
            case Gdk.Key.Home:
            case Gdk.Key.KP_Home:
                target = 0;
                break;
            case Gdk.Key.End:
            case Gdk.Key.KP_End:
                target = last;
                break;
            default:
                return false;
        }

        var button = buttons[ids[target]];
        button.active = true;
        button.grab_focus ();
        return true;
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        signal_map.clear ();
    }
}
