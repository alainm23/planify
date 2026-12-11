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

/*
 * Lays out a task's labels in a row, showing as many as fit in the width it gets. The rest
 * are counted in a "+N" chip whose tooltip lists them.
 */
public class Widgets.LabelsFlow : Gtk.Widget {
    public int spacing { get; set; default = 6; }

    private OverflowChip overflow_chip;

    construct {
        overflow_chip = new OverflowChip ();
        overflow_chip.set_parent (this);
        overflow_chip.set_child_visible (false);
    }

    public void append (Gtk.Widget child) {
        child.insert_before (this, overflow_chip);
    }

    public override void dispose () {
        unowned Gtk.Widget? child = get_first_child ();
        while (child != null) {
            unowned Gtk.Widget? next = child.get_next_sibling ();
            child.unparent ();
            child = next;
        }

        base.dispose ();
    }

    public override Gtk.SizeRequestMode get_request_mode () {
        return Gtk.SizeRequestMode.CONSTANT_SIZE;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        minimum = 0;
        natural = 0;
        minimum_baseline = -1;
        natural_baseline = -1;

        var labels = get_labels ();
        if (labels.size == 0) {
            return;
        }

        if (orientation == Gtk.Orientation.VERTICAL) {
            foreach (Gtk.Widget child in labels) {
                int child_min, child_nat;
                child.measure (orientation, -1, out child_min, out child_nat, null, null);
                minimum = int.max (minimum, child_min);
                natural = int.max (natural, child_nat);
            }

            int chip_min, chip_nat;
            overflow_chip.measure (orientation, -1, out chip_min, out chip_nat, null, null);
            minimum = int.max (minimum, chip_min);
            natural = int.max (natural, chip_nat);
            return;
        }

        int total = row_width (get_natural_widths (labels), labels.size);
        natural = total;
        // When nothing else fits, only the "+N" chip with every label.
        minimum = int.min (total, overflow_chip.width_for (labels.size));
    }

    public override void size_allocate (int width, int height, int baseline) {
        var labels = get_labels ();
        int[] widths = get_natural_widths (labels);

        int shown = labels.size;
        if (row_width (widths, shown) > width) {
            shown = labels.size - 1;
            while (shown > 0 &&
                   row_width (widths, shown) + spacing + overflow_chip.width_for (labels.size - shown) > width) {
                shown--;
            }
        }

        int x = 0;
        for (int i = 0; i < labels.size; i++) {
            bool fits = i < shown;
            labels[i].set_child_visible (fits);

            if (fits) {
                allocate_child (labels[i], x, widths[i], height);
                x += widths[i] + spacing;
            }
        }

        int hidden = labels.size - shown;
        overflow_chip.set_child_visible (hidden > 0);

        if (hidden > 0) {
            var names = new Gee.ArrayList<string> ();
            for (int i = shown; i < labels.size; i++) {
                if (labels[i] is Widgets.ItemLabelChild) {
                    names.add (((Widgets.ItemLabelChild) labels[i]).label.name);
                }
            }

            overflow_chip.set_hidden (hidden, names);
            allocate_child (overflow_chip, x, overflow_chip.width_for (hidden), height);
        }
    }

    private Gee.ArrayList<Gtk.Widget> get_labels () {
        var labels = new Gee.ArrayList<Gtk.Widget> ();
        for (unowned Gtk.Widget? child = get_first_child (); child != null; child = child.get_next_sibling ()) {
            if (child != overflow_chip && child.visible) {
                labels.add (child);
            }
        }

        return labels;
    }

    private int[] get_natural_widths (Gee.ArrayList<Gtk.Widget> labels) {
        int[] widths = new int[labels.size];
        for (int i = 0; i < labels.size; i++) {
            int child_min, child_nat;
            labels[i].measure (Gtk.Orientation.HORIZONTAL, -1, out child_min, out child_nat, null, null);
            widths[i] = child_nat;
        }

        return widths;
    }

    // Width of the first @count labels with the spacing between them.
    private int row_width (int[] widths, int count) {
        int total = 0;
        for (int i = 0; i < count; i++) {
            total += widths[i];
        }

        if (count > 1) {
            total += spacing * (count - 1);
        }

        return total;
    }

    private void allocate_child (Gtk.Widget child, int x, int width, int height) {
        Graphene.Point point = { (float) x, 0f };
        child.allocate (width, height, -1, new Gsk.Transform ().translate (point));
    }

    /*
     * The "+N" chip. It draws its text itself: the count changes while the row is being
     * allocated, and changing a Gtk.Label's text there would queue another resize.
     */
    private class OverflowChip : Gtk.Widget {
        private int count = 0;
        private Gee.ArrayList<string> names = new Gee.ArrayList<string> ();

        construct {
            css_classes = { "labels-overflow", "caption" };
            has_tooltip = true;
        }

        public void set_hidden (int hidden, Gee.ArrayList<string> hidden_names) {
            names = hidden_names;

            if (count != hidden) {
                count = hidden;
                queue_draw ();
            }
        }

        // Full width of the chip, padding included, when it shows @n.
        public int width_for (int n) {
            int css_width, css_nat;
            measure (Gtk.Orientation.HORIZONTAL, -1, out css_width, out css_nat, null, null);

            int text_width, text_height;
            create_layout (n).get_pixel_size (out text_width, out text_height);
            return css_width + text_width;
        }

        private Pango.Layout create_layout (int n) {
            var layout = create_pango_layout ("+%d".printf (n));
            var attrs = new Pango.AttrList ();
            attrs.insert (Pango.attr_weight_new (Pango.Weight.SEMIBOLD));
            layout.set_attributes (attrs);
            return layout;
        }

        // The width comes from width_for (), so only the height is measured here.
        public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                      out int minimum_baseline, out int natural_baseline) {
            minimum = 0;
            natural = 0;
            minimum_baseline = -1;
            natural_baseline = -1;

            if (orientation == Gtk.Orientation.VERTICAL) {
                int text_width, text_height;
                create_layout (9).get_pixel_size (out text_width, out text_height);
                minimum = text_height;
                natural = text_height;
            }
        }

        public override void snapshot (Gtk.Snapshot snap) {
            var layout = create_layout (count);

            int text_width, text_height;
            layout.get_pixel_size (out text_width, out text_height);

            Graphene.Point point = {
                (get_width () - text_width) / 2.0f,
                (get_height () - text_height) / 2.0f
            };

            snap.save ();
            snap.translate (point);
            snap.append_layout (layout, get_color ());
            snap.restore ();
        }

        public override bool query_tooltip (int x, int y, bool keyboard_tooltip, Gtk.Tooltip tooltip) {
            if (names.size == 0) {
                return false;
            }

            var parts = new Gee.ArrayList<string> ();
            foreach (string name in names) {
                parts.add ("- %s".printf (name));
            }

            tooltip.set_text (string.joinv ("\n", parts.to_array ()));
            return true;
        }
    }
}
