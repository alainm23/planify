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

public class Views.LabelSourceRow : Gtk.ListBoxRow {
    public Objects.Source source { get; construct; }

    private Layouts.HeaderItem group;
    private Gtk.Revealer main_revealer;

    private Models.StoreList labels;
    private Widgets.ListBoxBinder labels_binder;
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public LabelSourceRow (Objects.Source source) {
        Object (
            source: source
        );
    }

    ~LabelSourceRow () {
        debug ("Destroying - Views.LabelSourceRow\n");
    }

    construct {
        css_classes = { "no-selectable", "no-padding" };

        group = new Layouts.HeaderItem (source.display_name) {
            reveal = true,
            subheader_title = source.subheader_text,
            show_separator = true
        };
        group.margin_bottom = 12;

        var add_button = new Gtk.Button.from_icon_name ("plus-large-symbolic") {
            valign = Gtk.Align.CENTER,
            css_classes = { "flat", "header-item-button", "dimmed" },
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Add Project"), "P")
        };

        group.add_widget_end (add_button);

        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = group
        };

        child = main_revealer;
        update_placeholder ();

        var settings = Services.Settings.get_default ().settings;
        labels = new Models.StoreList (build_labels, { typeof (Objects.Label), typeof (Objects.Project) });
        labels.refresh_on (settings, "changed::labels-show-active-only");
        labels_binder = new Widgets.ListBoxBinder (
            group.listbox, labels,
            (object) => new Layouts.LabelRow ((Objects.Label) object),
            (row) => ((Layouts.LabelRow) row).clean_up ()
        );

        Timeout.add (main_revealer.transition_duration, () => {
            main_revealer.reveal_child = source.is_visible;
            return GLib.Source.REMOVE;
        });

        signal_map[source.updated.connect (() => {
            group.header_title = source.display_name;
            main_revealer.reveal_child = source.is_visible;
        })] = source;

        signal_map[add_button.clicked.connect (() => {
            var dialog = new Dialogs.Label.new (source);
            dialog.present (this);
        })] = add_button;

        signal_map[group.row_activated.connect ((row) => {
            ViewWindow.open_label (this, ((Layouts.LabelRow) row).label.id);
        })] = group;

        signal_map[settings.changed["labels-show-active-only"].connect (update_placeholder)] = settings;
    }

    private void update_placeholder () {
        group.placeholder_message = shows_active_only () ?
            _("All labels are hidden by the filter") :
            _("No labels available. Create one by clicking on the '+' button");
    }

    private static bool shows_active_only () {
        return Services.Settings.get_default ().settings.get_boolean ("labels-show-active-only");
    }

    private Gee.ArrayList<GLib.Object> build_labels () {
        bool active_only = shows_active_only ();
        var labels = new Gee.ArrayList<GLib.Object> ();
        foreach (Objects.Label label in Services.Store.instance ().get_labels_by_source (source.id)) {
            if (!active_only || label.label_count > 0) {
                labels.add (label);
            }
        }

        labels.sort ((a, b) => ((Objects.Label) a).item_order - ((Objects.Label) b).item_order);
        return labels;
    }

    public void clean_up () {
        labels_binder.unbind ();
        labels.close ();
        group.clean_up ();

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}