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

public class Widgets.LabelsSummary : Adw.Bin {
    public Objects.Item item { get; construct set; }
    public bool is_board { get; construct; }

    private Widgets.LabelsFlow labels_flow;
    private Gtk.Revealer revealer;
    public Gtk.Box content_box;

    Gee.HashMap<string, Widgets.ItemLabelChild> labels = new Gee.HashMap<string, Widgets.ItemLabelChild> ();

    public bool reveal_child {
        set {
            revealer.reveal_child = value;
        }

        get {
            return revealer.reveal_child;
        }
    }
    
    public int start_margin {
        set {
            content_box.margin_start = value;
        }
    }

    public int end_margin {
        set {
            content_box.margin_end = value;
        }
    }

    public LabelsSummary (Objects.Item item, bool is_board = false) {
        Object (
            item: item,
            is_board: is_board
        );
    }

    ~LabelsSummary () {
        debug ("Destroying - Widgets.LabelsSummary\n");
    }

    construct {
        labels_flow = new Widgets.LabelsFlow () {
            halign = START
        };

        content_box = new Gtk.Box (HORIZONTAL, 0) {
            valign = Gtk.Align.CENTER
        };

        content_box.append (labels_flow);

        revealer = new Gtk.Revealer () {
            transition_type = is_board ? Gtk.RevealerTransitionType.SLIDE_LEFT : Gtk.RevealerTransitionType.SLIDE_UP,
            child = content_box
        };

        child = revealer;
        add_labels (false);

        item.item_label_deleted.connect (remove_item_label);
    }

    public void rebind (Objects.Item new_item) {
        item.item_label_deleted.disconnect (remove_item_label);
        foreach (var chip in labels.values) {
            chip.unparent ();
        }

        labels.clear ();
        item = new_item;
        item.item_label_deleted.connect (remove_item_label);
        add_labels (false);
    }

    // Labels that don't fit are counted in a "+N" chip by LabelsFlow.
    public void update_request () {
        add_labels (true);
    }

    private void add_labels (bool animate) {
        foreach (Objects.Label label in item.get_labels_list ()) {
            if (!labels.has_key (label.id)) {
                labels[label.id] = new Widgets.ItemLabelChild (label, animate) {
                    clickable = false
                };
                labels_flow.append (labels[label.id]);
            }
        }
    }

    public void remove_item_label (Objects.Label label) {
        if (labels.has_key (label.id)) {
            labels[label.id].hide_destroy ();
            labels.unset (label.id);
        }
    }

    public void check_revealer () {
        revealer.reveal_child = labels.size > 0;
    }
}
