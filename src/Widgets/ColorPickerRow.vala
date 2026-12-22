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

public class Widgets.ColorPickerRow : Adw.Bin {
    public string color { get; set; }
    public bool allow_custom { get; set; default = true; }

    public signal void color_changed ();

    private Gee.HashMap<string, Gtk.CheckButton> colors_hashmap;
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    // Group leader, never shown: activating it leaves every preset unchecked.
    private Gtk.CheckButton none_radio;
    private Gtk.Button custom_button;
    private Gtk.Image custom_icon;
    private Gtk.CssProvider custom_provider;
    private Gtk.FlowBoxChild custom_child;
    private bool updating = false;

    public ColorPickerRow () {
        Object (

        );
    }

    ~ColorPickerRow () {
        debug ("Destroying - Widgets.ColorPickerRow\n");
    }

    construct {
        colors_hashmap = new Gee.HashMap<string, Gtk.CheckButton> ();

        var colors_flowbox = new Gtk.FlowBox () {
            column_spacing = 6,
            row_spacing = 6,
            max_children_per_line = 10,
            homogeneous = true,
            margin_top = 9,
            margin_bottom = 9,
            margin_start = 9,
            margin_end = 9,
            vexpand = true,
            hexpand = true,
            selection_mode = Gtk.SelectionMode.NONE
        };

        var colors_list = new Gee.ArrayList<Objects.Color> ();
        foreach (var entry in Util.get_default ().get_colors ().entries) {
            if (!entry.key.has_prefix ("#")) {
                colors_list.add (entry.value);
            }
        }
        
        colors_list.sort ((a, b) => {
            return a.id - b.id;
        });

        none_radio = new Gtk.CheckButton ();
        foreach (Objects.Color color_obj in colors_list) {
            Gtk.CheckButton color_radio = new Gtk.CheckButton () {
                valign = Gtk.Align.CENTER,
                halign = Gtk.Align.CENTER,
                tooltip_text = color_obj.name,
                name = color_obj.name_code,
                css_classes = { "color-radio" },
                group = none_radio
            };

            Util.get_default ().set_widget_color (color_obj.hexadecimal, color_radio);
            colors_hashmap[color_obj.name_code] = color_radio;
            colors_flowbox.append (colors_hashmap[color_obj.name_code]);

            signal_map[color_radio.toggled.connect (() => {
                if (!color_radio.active || updating) {
                    return;
                }

                color = color_obj.name_code;
                color_changed ();
            })] = color_radio;
        }

        custom_icon = new Gtk.Image.from_icon_name ("color-symbolic") {
            pixel_size = 12
        };

        custom_button = new Gtk.Button () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            tooltip_text = _("Custom Color…"),
            css_classes = { "color-radio", "color-radio-custom" },
            child = custom_icon
        };

        custom_provider = new Gtk.CssProvider ();
        custom_button.get_style_context ().add_provider (custom_provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);

        colors_flowbox.append (custom_button);
        custom_child = (Gtk.FlowBoxChild) custom_button.get_parent ();

        signal_map[custom_button.clicked.connect (open_color_dialog)] = custom_button;

        child = colors_flowbox;

        signal_map[notify["color"].connect (update_selection)] = this;

        signal_map[notify["allow-custom"].connect (() => {
            custom_child.visible = allow_custom;

            if (!allow_custom && is_custom (color)) {
                color = closest_preset (color);
                color_changed ();
            }
        })] = this;

        signal_map[colors_flowbox.child_activated.connect ((child) => {
            if (child == custom_child) {
                open_color_dialog ();
                return;
            }

            color = child.child.name;
            color_changed ();
        })] = colors_flowbox;
    }

    private static bool is_custom (string? value) {
        return value != null && value.has_prefix ("#");
    }

    private void update_selection () {
        updating = true;

        if (colors_hashmap.has_key (color)) {
            colors_hashmap[color].active = true;
            set_custom_swatch (null);
        } else if (is_custom (color)) {
            none_radio.active = true;
            set_custom_swatch (color);
        }

        updating = false;
    }

    private void set_custom_swatch (string? hex) {
        if (hex == null) {
            custom_provider.load_from_string ("");
            custom_icon.icon_name = "color-symbolic";
            custom_button.remove_css_class ("selected");
            return;
        }

        custom_provider.load_from_string ("@define-color colorAccent %s;".printf (hex));
        custom_icon.icon_name = "checkmark-small-symbolic";
        custom_button.add_css_class ("selected");
    }

    private void open_color_dialog () {
        var dialog = new Gtk.ColorDialog () {
            title = _("Custom Color"),
            with_alpha = false
        };

        var initial = Gdk.RGBA ();
        initial.parse (Util.get_default ().get_color (color));

        dialog.choose_rgba.begin ((Gtk.Window) get_root (), initial, null, (obj, res) => {
            try {
                var rgba = dialog.choose_rgba.end (res);
                color = "#%02x%02x%02x".printf (
                    (uint) (rgba.red * 255 + 0.5),
                    (uint) (rgba.green * 255 + 0.5),
                    (uint) (rgba.blue * 255 + 0.5)
                );
                color_changed ();
            } catch (Error e) {
                debug (e.message);
            }
        });
    }

    private static string closest_preset (string hex) {
        var target = Gdk.RGBA ();
        target.parse (hex);

        string best = "blue";
        double best_distance = double.MAX;

        foreach (var entry in Util.get_default ().get_colors ().entries) {
            if (entry.key.has_prefix ("#")) {
                continue;
            }

            var preset = Gdk.RGBA ();
            preset.parse (entry.value.hexadecimal);

            double red = preset.red - target.red;
            double green = preset.green - target.green;
            double blue = preset.blue - target.blue;
            double distance = red * red + green * green + blue * blue;
            if (distance < best_distance) {
                best_distance = distance;
                best = entry.key;
            }
        }

        return best;
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}
