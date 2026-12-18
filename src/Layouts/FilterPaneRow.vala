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

public class Layouts.FilterPaneRow : Gtk.ListBoxRow {
    public Objects.BaseObject filter_type { get; construct; }
    public Layouts.FilterPaneModel model { get; private set; }

    private Adw.Bin icon_bin;
    private Gtk.Label count_label;
    private Gtk.Label overdue_label;
    private Gtk.Revealer overdue_revealer;
    private Gtk.Revealer count_revealer;
    private Adw.Bin handle_grid;
    private Gee.HashMap<ulong, weak GLib.Object> signals_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public FilterPaneRow (Objects.BaseObject filter_type) {
        Object (
            filter_type: filter_type
        );
    }

    ~FilterPaneRow () {
        debug ("Destroying Layouts.FilterPaneRow\n");
    }

    construct {
        css_classes = { "row", "transition", "no-padding", "filter-pane-row" };

        icon_bin = new Adw.Bin () {
            valign = CENTER,
            css_classes = { "filter-row-icon" },
            child = new Gtk.Image.from_icon_name (filter_type.icon_name) {
                pixel_size = 14,
                halign = CENTER,
                valign = CENTER
            }
        };

        var title_label = new Gtk.Label (filter_type.name) {
            margin_start = 3,
            ellipsize = Pango.EllipsizeMode.END
        };

        overdue_label = new Gtk.Label (null) {
            valign = CENTER,
            css_classes = { "filter-overdue" }
        };

        overdue_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            valign = CENTER,
            child = overdue_label
        };

        count_label = new Gtk.Label (null) {
            valign = CENTER,
            css_classes = { "caption", "dimmed" },
            margin_start = 12,
            margin_end = 6
        };

        count_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            valign = CENTER,
            child = count_label
        };

        var end_box = new Gtk.Box (HORIZONTAL, 0) {
            hexpand = true,
            halign = END,
            valign = CENTER
        };

        end_box.append (overdue_revealer);
        end_box.append (count_revealer);

        var main_box = new Gtk.Box (HORIZONTAL, 6) {
            margin_start = 3,
            margin_end = 3,
            margin_top = 3,
            margin_bottom = 3
        };

        main_box.append (icon_bin);
        main_box.append (title_label);
        main_box.append (end_box);

        handle_grid = new Adw.Bin () {
            css_classes = { "transition", "selectable-item" },
            child = main_box
        };

        child = handle_grid;
        var settings = Services.Settings.get_default ().settings;
        signals_map[settings.changed["show-tasks-count"].connect (update_count)] = settings;

        Util.get_default ().set_widget_color (filter_type.theme_color (), icon_bin);
        signals_map[Services.EventBus.get_default ().theme_changed.connect (() => {
            Util.get_default ().set_widget_color (filter_type.theme_color (), icon_bin);
        })] = Services.EventBus.get_default ();

        model = new Layouts.FilterPaneModel (filter_type);
        signals_map[model.notify["count"].connect (update_count)] = model;
        signals_map[model.notify["overdue-count"].connect (update_count)] = model;
        signals_map[model.notify["selected"].connect (update_selected)] = model;
        update_count ();
        update_selected ();
    }

    private void update_count () {
        count_label.label = model.count.to_string ();
        count_revealer.reveal_child = model.count > 0 &&
            Services.Settings.get_default ().settings.get_boolean ("show-tasks-count");

        overdue_label.label = model.overdue_count.to_string ();
        overdue_revealer.reveal_child = model.overdue_count > 0;
    }

    private void update_selected () {
        if (!model.selected) {
            handle_grid.remove_css_class ("selected");
            return;
        }

        handle_grid.add_css_class ("selected");

        if (!has_css_class ("animation")) {
            add_css_class ("animation");
            Timeout.add (700, () => {
                remove_css_class ("animation");
                return GLib.Source.REMOVE;
            });
        }
    }

    public void clean_up () {
        foreach (var entry in signals_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signals_map.clear ();
        model.clean_up ();
    }
}
