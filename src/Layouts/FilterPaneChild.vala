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

public class Layouts.FilterPaneChild : Gtk.FlowBoxChild {
    public Objects.BaseObject filter_type { get; construct; }
    public Layouts.FilterPaneModel model { get; private set; }

    private Adw.Bin icon_bin;
    private Gtk.Label count_label;
    private Gtk.Label overdue_label;
    private Gtk.Revealer overdue_revealer;
    private Gee.HashMap<ulong, weak GLib.Object> signals_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public FilterPaneChild (Objects.BaseObject filter_type) {
        Object (
            filter_type: filter_type
        );
    }

    ~FilterPaneChild () {
        debug ("Destroying Layouts.FilterPaneChild\n");
    }

    construct {
        icon_bin = new Adw.Bin () {
            halign = START,
            valign = CENTER,
            css_classes = { "filter-pane-icon" },
            child = new Gtk.Image.from_icon_name (filter_type.icon_name) {
                pixel_size = 12,
                halign = CENTER,
                valign = CENTER
            }
        };

        count_label = new Gtk.Label (null) {
            halign = END,
            valign = CENTER,
            css_classes = { "filter-count" }
        };

        var count_revealer = new Gtk.Revealer () {
            transition_type = CROSSFADE,
            hexpand = true,
            halign = END,
            child = count_label
        };

        var title_label = new Gtk.Label (filter_type.name) {
            halign = START,
            hexpand = true,
            ellipsize = Pango.EllipsizeMode.END,
            css_classes = { "filter-name" }
        };

        overdue_label = new Gtk.Label (null) {
            valign = CENTER,
            css_classes = { "filter-overdue" }
        };

        overdue_revealer = new Gtk.Revealer () {
            transition_type = CROSSFADE,
            halign = END,
            valign = CENTER,
            child = overdue_label
        };
        
        var top_box = new Gtk.Box (HORIZONTAL, 6);
        top_box.append (icon_bin);
        top_box.append (count_revealer);

        var bottom_box = new Gtk.Box (HORIZONTAL, 6);
        bottom_box.append (title_label);
        bottom_box.append (overdue_revealer);

        var main_box = new Gtk.Box (VERTICAL, 6);
        main_box.append (top_box);
        main_box.append (bottom_box);

        child = main_box;
        add_css_class ("filter-pane-child");

        Services.Settings.get_default ().settings.bind ("show-tasks-count", count_revealer, "reveal_child", GLib.SettingsBindFlags.DEFAULT);

        update_color ();
        signals_map[Services.EventBus.get_default ().theme_changed.connect (update_color)] = Services.EventBus.get_default ();

        model = new Layouts.FilterPaneModel (filter_type);
        signals_map[model.notify["count"].connect (update_count)] = model;
        signals_map[model.notify["overdue-count"].connect (update_count)] = model;
        signals_map[model.notify["selected"].connect (update_selected)] = model;
        update_count ();
        update_selected ();
    }

    private void update_color () {
        string color = filter_type.theme_color ();
        Util.get_default ().set_widget_color (color, this);
        Util.get_default ().set_widget_color (color, icon_bin);
    }

    private void update_count () {
        count_label.label = model.count <= 0 ? "" : model.count.to_string ();
        overdue_label.label = model.overdue_count.to_string ();
        overdue_revealer.reveal_child = model.overdue_count > 0;
    }

    private void update_selected () {
        if (!model.selected) {
            remove_css_class ("selected");
            return;
        }

        add_css_class ("selected");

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
