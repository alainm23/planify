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
 * Draws its child moved up or down by a few pixels, without changing its size or the layout.
 * bounce () gives a quick hop up and back, used by Quick Add when a task is added.
 */
public class Widgets.BounceBin : Gtk.Widget {
    // How far the hop goes up, and the dip below before it settles.
    private const double HOP = 6.0;
    private const double DIP = 2.0;
    private const uint DURATION = 380;

    private Gtk.Widget? _child = null;
    public Gtk.Widget? child {
        get {
            return _child;
        }

        set {
            if (_child != null) {
                _child.unparent ();
            }

            _child = value;

            if (_child != null) {
                _child.set_parent (this);
            }
        }
    }

    private double offset = 0.0;
    private bool bouncing = false;

    ~BounceBin () {
        debug ("Destroying - Widgets.BounceBin\n");
    }

    public override void dispose () {
        child = null;
        base.dispose ();
    }

    public override Gtk.SizeRequestMode get_request_mode () {
        return _child != null ? _child.get_request_mode () : Gtk.SizeRequestMode.CONSTANT_SIZE;
    }

    public override void measure (Gtk.Orientation orientation, int for_size, out int minimum, out int natural,
                                  out int minimum_baseline, out int natural_baseline) {
        if (_child == null) {
            minimum = 0;
            natural = 0;
            minimum_baseline = -1;
            natural_baseline = -1;
            return;
        }

        _child.measure (orientation, for_size, out minimum, out natural, out minimum_baseline, out natural_baseline);
    }

    public override void size_allocate (int width, int height, int baseline) {
        if (_child == null) {
            return;
        }

        Graphene.Point point = { 0f, (float) offset };
        _child.allocate (width, height, baseline, new Gsk.Transform ().translate (point));
    }

    /*
     * Up by HOP, down to DIP below, then back in place. With animations turned off in the
     * system, Adw.TimedAnimation jumps to the end and nothing moves.
     */
    public void bounce () {
        if (bouncing) {
            return;
        }

        bouncing = true;

        var target = new Adw.CallbackAnimationTarget ((progress) => {
            set_offset (offset_at (progress));
        });

        var animation = new Adw.TimedAnimation (this, 0.0, 1.0, DURATION, target) {
            easing = Adw.Easing.LINEAR
        };

        animation.done.connect (() => {
            set_offset (0.0);
            bouncing = false;
        });

        animation.play ();
    }

    // The hop as keyframes: 0 → up (35%) → dip (70%) → 0.
    private static double offset_at (double progress) {
        if (progress < 0.35) {
            return -HOP * Adw.Easing.EASE_OUT_CUBIC.ease (progress / 0.35);
        }

        if (progress < 0.7) {
            double t = Adw.Easing.EASE_IN_OUT_CUBIC.ease ((progress - 0.35) / 0.35);
            return -HOP + (HOP + DIP) * t;
        }

        double settle = Adw.Easing.EASE_OUT_CUBIC.ease ((progress - 0.7) / 0.3);
        return DIP * (1.0 - settle);
    }

    private void set_offset (double value) {
        offset = value;
        queue_allocate ();
    }
}
