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
 */

/* Regression coverage for the suggestions of the date picker. */
namespace Planify.Tests.DateTimePicker {
    private Gtk.Widget? find (Gtk.Widget widget, Type type) {
        if (widget.get_type ().is_a (type)) {
            return widget;
        }
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var found = find (child, type);
            if (found != null) {
                return found;
            }
        }
        return null;
    }

    private void type_text (Widgets.DateTimePicker.DateTimePicker picker, string text) {
        ((Gtk.SearchEntry) find (picker, typeof (Gtk.SearchEntry))).text = text;
        // The entry waits before it announces the search, and the picker before it parses the text.
        var loop = new MainLoop ();
        Timeout.add (800, () => { loop.quit (); return Source.REMOVE; });
        loop.run ();
    }

    private void click_suggestion (Widgets.DateTimePicker.DateTimePicker picker, string text) {
        type_text (picker, text);
        var suggestion = find (picker, typeof (Widgets.DateTimePicker.DateTimePicker.SuggestedDate));
        assert_nonnull (suggestion);
        ((Gtk.Button) find (suggestion, typeof (Gtk.Button))).clicked ();
    }

    public void test_enter_keeps_typed_time () {
        var picker = new Widgets.DateTimePicker.DateTimePicker ();
        type_text (picker, "tomorrow 5pm");
        ((Gtk.SearchEntry) find (picker, typeof (Gtk.SearchEntry))).activate ();
        assert_true (picker.has_time);
        assert_cmpint (picker.duedate.datetime.get_hour (), CompareOperator.EQ, 17);
    }

    public void test_click_keeps_typed_time () {
        var picker = new Widgets.DateTimePicker.DateTimePicker ();
        click_suggestion (picker, "tomorrow 5pm");
        assert_true (picker.has_time);
        assert_true (Utils.Datetime.is_tomorrow (picker.duedate.datetime));
        assert_cmpint (picker.duedate.datetime.get_hour (), CompareOperator.EQ, 17);
    }

    public void test_click_on_plain_date_keeps_time_and_repeat () {
        var now = new GLib.DateTime.now_local ();
        var duedate = new Objects.DueDate ();
        duedate.datetime = new GLib.DateTime.local (now.get_year (), now.get_month (), now.get_day_of_month (), 9, 30, 0);
        duedate.is_recurring = true;
        duedate.recurrency_type = RecurrencyType.EVERY_MONTH;
        duedate.recurrency_interval = 3;
        var picker = new Widgets.DateTimePicker.DateTimePicker ();
        picker.duedate = duedate;
        click_suggestion (picker, "tomorrow");
        assert_true (Utils.Datetime.is_tomorrow (picker.duedate.datetime));
        assert_cmpint (picker.duedate.datetime.get_hour (), CompareOperator.EQ, 9);
        assert_cmpint (picker.duedate.datetime.get_minute (), CompareOperator.EQ, 30);
        assert_true (picker.duedate.is_recurring);
        assert_cmpint (picker.duedate.recurrency_interval, CompareOperator.EQ, 3);
    }
}

int main (string[] args) {
    Test.init (ref args);
    if (!Gtk.init_check ()) {
        return 77;
    }
    Adw.init ();
    Test.add_func ("/widgets/date_time_picker/enter_keeps_typed_time",
                   Planify.Tests.DateTimePicker.test_enter_keeps_typed_time);
    Test.add_func ("/widgets/date_time_picker/click_keeps_typed_time",
                   Planify.Tests.DateTimePicker.test_click_keeps_typed_time);
    Test.add_func ("/widgets/date_time_picker/click_on_plain_date_keeps_time_and_repeat",
                   Planify.Tests.DateTimePicker.test_click_on_plain_date_keeps_time_and_repeat);
    return Test.run ();
}
