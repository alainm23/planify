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

public class Dialogs.LabelPicker : Adw.Dialog {
    public LabelPickerType picker_type { get; construct; }

    private Widgets.LabelsPickerCore labels_picker_core;
    private Widgets.LoadingButton button;

    public Gee.ArrayList<Objects.Label> labels {
        set {
            labels_picker_core.labels = value;
        }
    }

    public Gee.ArrayList<Objects.Label> excluded_labels {
        set {
            labels_picker_core.excluded_labels = value;
        }
    }

    public string button_text {
        set {
            button.label = value;
        }
    }

    public signal void labels_changed (Gee.HashMap<string, Objects.Label> labels);
    public signal void filters_changed (Gee.HashMap<string, Objects.Label> included, Gee.HashMap<string, Objects.Label> excluded);
    private Gee.HashMap<ulong, GLib.Object> signal_map = new Gee.HashMap<ulong, GLib.Object> ();

    public LabelPicker (LabelPickerType picker_type = LabelPickerType.FILTER_ONLY) {
        Object (
            picker_type: picker_type,
            title: _("Labels"),
            content_width: 320,
            content_height: 450
        );
    }

    ~LabelPicker () {
        debug ("Destroying - Dialogs.LabelPicker\n");
    }

    construct {
        var headerbar = new Adw.HeaderBar ();
        headerbar.add_css_class ("flat");

        labels_picker_core = new Widgets.LabelsPickerCore (picker_type);

        button = new Widgets.LoadingButton (LoadingButtonType.LABEL, _("Filter")) {
            margin_top = 12,
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 12,
            css_classes = { "suggested-action" }
        };

        var bottom_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        if (picker_type == LabelPickerType.FILTER_ONLY) {
            bottom_box.append (new Gtk.Label (_("Right-click a label to exclude it")) {
                wrap = true,
                justify = Gtk.Justification.CENTER,
                margin_top = 6,
                margin_start = 12,
                margin_end = 12,
                css_classes = { "dimmed", "caption" }
            });
        }
        bottom_box.append (button);

        var toolbar_view = new Adw.ToolbarView ();
        toolbar_view.add_top_bar (headerbar);
        toolbar_view.add_bottom_bar (bottom_box);
        toolbar_view.content = labels_picker_core;

        child = toolbar_view;
        Services.EventBus.get_default ().disconnect_typing_accel ();

        signal_map[button.clicked.connect (() => {
            emit_changes ();
            close ();
        })] = button;

        signal_map[labels_picker_core.close.connect (() => {
            emit_changes ();
            close ();
        })] = labels_picker_core;

        closed.connect (() => {
            clean_up ();
            Services.EventBus.get_default ().connect_typing_accel ();
        });
    }

    private void emit_changes () {
        labels_changed (labels_picker_core.picked);
        filters_changed (labels_picker_core.picked, labels_picker_core.excluded);
    }

    // Shared "Filter by Labels" dialog: included labels match any, excluded labels hide the task.
    // parent: a widget in the window to show it over; defaults to the main window.
    public static void present_filter (Objects.BaseObject target, Objects.Source ? source = null,
                                       Gtk.Widget ? parent = null) {
        var included = new Gee.ArrayList<Objects.Label> ();
        var excluded = new Gee.ArrayList<Objects.Label> ();

        foreach (Objects.Filters.FilterItem filter in target.filters.values) {
            if (filter.filter_type != FilterItemType.LABEL && filter.filter_type != FilterItemType.LABEL_EXCLUDE) {
                continue;
            }

            Objects.Label ? label = Services.Store.instance ().get_label (filter.value);
            if (label == null) {
                continue;
            }

            if (filter.filter_type == FilterItemType.LABEL) {
                included.add (label);
            } else {
                excluded.add (label);
            }
        }

        var dialog = new Dialogs.LabelPicker ();
        if (source != null) {
            dialog.add_labels (source);
        } else {
            dialog.add_labels_list (Services.Store.instance ().labels);
        }
        dialog.labels = included;
        dialog.excluded_labels = excluded;

        dialog.filters_changed.connect ((included_map, excluded_map) => {
            sync_label_filters (target, FilterItemType.LABEL, included_map);
            sync_label_filters (target, FilterItemType.LABEL_EXCLUDE, excluded_map);
        });

        dialog.present (parent ?? Planify._instance.main_window);
    }

    private static void sync_label_filters (Objects.BaseObject target, FilterItemType filter_type,
                                            Gee.HashMap<string, Objects.Label> labels) {
        var to_remove = new Gee.ArrayList<Objects.Filters.FilterItem> ();
        foreach (Objects.Filters.FilterItem filter in target.filters.values) {
            if (filter.filter_type == filter_type && !labels.has_key (filter.value)) {
                to_remove.add (filter);
            }
        }

        foreach (Objects.Filters.FilterItem filter in to_remove) {
            target.remove_filter (filter);
        }

        foreach (Objects.Label label in labels.values) {
            var filter = new Objects.Filters.FilterItem ();
            filter.filter_type = filter_type;
            filter.name = label.name;
            filter.value = label.id;

            target.add_filter (filter);
        }
    }

    public void add_labels (Objects.Source source) {
        labels_picker_core.source = source;
    }

    public void add_labels_list (Gee.ArrayList<Objects.Label> labels_list) {
        labels_picker_core.add_labels_list (labels_list);
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        if (labels_picker_core != null) {
            labels_picker_core.clean_up ();
        }
    }
}
