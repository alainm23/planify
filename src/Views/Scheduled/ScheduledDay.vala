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

public class Views.Scheduled.ScheduledDay : Views.Scheduled.ScheduledSection {
    public ScheduledDay (GLib.DateTime date) {
        Object (
            start_date: date,
            end_date: date
        );
    }

    ~ScheduledDay () {
        debug ("Destroying - Views.Scheduled.ScheduledDay\n");
    }

    protected override Gtk.Widget build_title () {
        var title_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            hexpand = true
        };

        title_box.append (new Gtk.Label (start_date.get_day_of_month ().to_string ()) {
            halign = Gtk.Align.START,
            css_classes = { "font-bold" }
        });

        title_box.append (new Gtk.Label (start_date.format ("%a")) {
            halign = Gtk.Align.START,
            css_classes = { "dimmed" }
        });

        return title_box;
    }

    public override bool contains (Objects.Item item) {
        return base.contains (item) ||
               (item.has_deadline && Utils.Datetime.is_today (start_date) && is_in_range (item.deadline_datetime));
    }

#if WITH_EVOLUTION
    protected override Widgets.EventsList? create_events_list () {
        return new Widgets.EventsList.for_day (start_date);
    }
#endif
}
