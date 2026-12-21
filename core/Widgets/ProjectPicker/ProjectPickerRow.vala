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

public class Widgets.ProjectPicker.ProjectPickerRow : Gtk.ListBoxRow {
    public Objects.Project project { get; construct; }
    public bool show_checkbox { get; construct; default = false; }
    public bool is_selected { get; set; default = false; }
    public int depth { get; set; default = 0; }
    public int position { get; set; default = 0; }
    public bool has_next_step { get; set; default = false; }

    private Gtk.Label name_label;
    private Gtk.Box content_box;
    private Gtk.Revealer count_revealer;
    private Gtk.Revealer current_revealer;
    private Gtk.Revealer next_revealer;
    private Gtk.Revealer main_revealer;
    private Widgets.IconColorProject icon_project;
    private Gtk.CheckButton checkbox;

    private const int DEPTH_INDENT = 12;

    public signal void selected ();

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public ProjectPickerRow (Objects.Project project, bool show_checkbox = false) {
        Object (
            project: project,
            show_checkbox: show_checkbox
        );
    }

    ~ProjectPickerRow () {
        debug ("Destroying - Widgets.ProjectPicker.ProjectPickerRow\n");
    }

    construct {
        add_css_class ("border-radius-6");
        add_css_class ("no-padding");

        icon_project = new Widgets.IconColorProject (20);
        icon_project.project = project;

        name_label = new Gtk.Label (null);
        name_label.valign = Gtk.Align.CENTER;
        name_label.ellipsize = Pango.EllipsizeMode.END;

        checkbox = new Gtk.CheckButton () {
            valign = CENTER,
            active = is_selected,
            can_target = false
        };

        var count_label = new Gtk.Label (project.item_count.to_string ()) {
            css_classes = { "caption", "dimmed" },
            valign = Gtk.Align.CENTER
        };

        count_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = count_label,
            reveal_child = project.item_count > 0
        };

        current_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            valign = Gtk.Align.CENTER,
            child = new Gtk.Label (_("Current")) {
                css_classes = { "caption", "badge-success" }
            }
        };

        next_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = new Gtk.Image.from_icon_name ("go-next-symbolic") {
                pixel_size = 16,
                css_classes = { "dimmed" },
                valign = Gtk.Align.CENTER
            }
        };

        var end_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            hexpand = true,
            halign = Gtk.Align.END,
            valign = Gtk.Align.CENTER
        };
        end_box.append (count_revealer);
        end_box.append (next_revealer);

        content_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_start = 3,
            margin_end = 3,
            margin_top = 6,
            margin_bottom = 6
        };

        if (show_checkbox) {
            content_box.append (checkbox);
        }
        content_box.append (icon_project);
        content_box.append (name_label);
        content_box.append (current_revealer);
        content_box.append (end_box);

        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = content_box
        };

        child = main_revealer;
        update_request ();

        Timeout.add (main_revealer.transition_duration, () => {
            main_revealer.reveal_child = true;
            return GLib.Source.REMOVE;
        });

        var select_gesture = new Gtk.GestureClick ();
        add_controller (select_gesture);
        signal_map[select_gesture.pressed.connect (() => {
            selected ();
        })] =select_gesture ;

        signal_map[activate.connect (() => {
            selected ();
        })] = this;

        notify["is-selected"].connect (update_selected_state);

        notify["depth"].connect (() => {
            content_box.margin_start = 3 + depth * DEPTH_INDENT;
        });

        notify["has-next-step"].connect (() => {
            next_revealer.reveal_child = has_next_step;
        });
    }

    private void update_selected_state () {
        if (show_checkbox) {
            checkbox.active = is_selected;
            return;
        }

        current_revealer.reveal_child = is_selected;

        if (is_selected) {
            name_label.add_css_class ("font-bold");
        } else {
            name_label.remove_css_class ("font-bold");
        }
    }

    public void update_request () {
        name_label.label = project.inbox_project ? _("Inbox") : project.name;
        icon_project.update_request ();
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        if (icon_project != null) {
            icon_project.clean_up ();
        }
    }
}
