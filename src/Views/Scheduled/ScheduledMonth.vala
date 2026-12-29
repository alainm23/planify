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

public class Views.Scheduled.ScheduledMonth : Views.Scheduled.ScheduledSection {
    public ScheduledMonth (GLib.DateTime date) {
        var first_day = new GLib.DateTime.local (date.get_year (), date.get_month (), 1, 0, 0, 0);
        Object (
            start_date: first_day,
            end_date: first_day.add_months (1).add_days (-1)
        );
    }

    ~ScheduledMonth () {
        debug ("Destroying - Views.Scheduled.ScheduledMonth\n");
    }

    protected override Gtk.Widget build_title () {
        var title_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            hexpand = true
        };

        title_box.append (new Gtk.Label (start_date.format ("%OB")) {
            halign = Gtk.Align.START,
            css_classes = { "font-bold" }
        });

        return title_box;
    }

#if WITH_EVOLUTION
    protected override Widgets.EventsList? create_events_list () {
        return new Widgets.EventsList.for_month (start_date);
    }
#endif
}
