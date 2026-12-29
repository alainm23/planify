/*
 * Copyright © 2025 Alain M. (https://github.com/alainm23/planify)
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

public class Views.Scheduled.ScheduledOverdue : Views.Scheduled.ScheduledSection {
    private Widgets.ScheduleButton reschedule_button;

    public override bool hidden_when_empty {
        get {
            return true;
        }
    }

    public ScheduledOverdue (GLib.DateTime today) {
        Object (
            start_date: new GLib.DateTime.local (1, 1, 1, 0, 0, 0),
            end_date: today.add_days (-1)
        );
    }

    ~ScheduledOverdue () {
        debug ("Destroying - Views.Scheduled.ScheduledOverdue\n");
    }

    protected override Gtk.Widget build_title () {
        return new Gtk.Label (_("Overdue")) {
            halign = Gtk.Align.START,
            hexpand = true,
            css_classes = { "font-bold" }
        };
    }

    protected override Gtk.Widget build_button () {
        reschedule_button = new Widgets.ScheduleButton (_("Reschedule")) {
            visible_clear_button = false,
            visible_no_date = true
        };
        reschedule_button.duedate_changed.connect (reschedule);

        return reschedule_button;
    }

    public override bool contains (Objects.Item item) {
        return item.has_due && base.contains (item);
    }

    private void reschedule () {
        foreach (Objects.Item item in items.to_array ()) {
            var new_due = item.due.duplicate ();
            new_due.datetime = reschedule_button.duedate.datetime;
            item.update_due (new_due);
        }
    }

    public override void clean_up () {
        reschedule_button.clean_up ();
        base.clean_up ();
    }
}
