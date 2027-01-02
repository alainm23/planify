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
 */

namespace Planify.Tests.CalDAVRoundtrip {
    private string calendar (string properties) {
        return "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//test//EN\r\n" +
            "BEGIN:VTODO\r\nUID:caldav-roundtrip\r\nSUMMARY:Task\r\n" + properties +
            "END:VTODO\r\nEND:VCALENDAR\r\n";
    }

    private Objects.Item read_item (string data) {
        ScratchDatabase.open ();
        return new Objects.Item.from_vtodo (data, "https://example.invalid/task.ics", "roundtrip-project");
    }

    private ICal.Component saved_calendar (Objects.Item item) {
        item.description = "Edited in Planify";
        return ICal.Parser.parse_string (item.to_vtodo ());
    }

    private void test_preserves_relative_reminders () {
        string alarms = "BEGIN:VALARM\r\nTRIGGER;RELATED=END:PT0S\r\n" +
            "ACTION:DISPLAY\r\nDESCRIPTION:When due\r\nEND:VALARM\r\n" +
            "BEGIN:VALARM\r\nTRIGGER:-PT15M\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Before starting\r\nREPEAT:2\r\nDURATION:PT5M\r\nEND:VALARM\r\n";
        string data = calendar ("DTSTART:20301030T130501Z\r\nDUE:20301030T140501Z\r\n" +
            "RRULE:FREQ=DAILY;INTERVAL=1\r\n" + alarms);
        var original = ICal.Parser.parse_string (data).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var saved = saved_calendar (read_item (data)).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);

        var expected = original.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        var actual = saved.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        while (expected != null) {
            assert_nonnull (actual);
            assert_cmpstr (actual.as_ical_string (), CompareOperator.EQ, expected.as_ical_string ());
            expected = original.get_next_component (ICal.ComponentKind.VALARM_COMPONENT);
            actual = saved.get_next_component (ICal.ComponentKind.VALARM_COMPONENT);
        }
        assert_null (actual);
        assert_cmpstr (saved.get_dtstart ().as_ical_string (), CompareOperator.EQ, "20301030T130501Z");
        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.RRULE_PROPERTY).as_ical_string (),
            CompareOperator.EQ, original.get_first_property (ICal.PropertyKind.RRULE_PROPERTY).as_ical_string ());
        assert_cmpstr (saved.get_description (), CompareOperator.EQ, "Edited in Planify");
    }

    private void test_preserves_due_timezone () {
        var item = read_item (calendar ("DUE;TZID=America/New_York:20301030T140501\r\n"));
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var due = saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY);
        var tzid = due.get_first_parameter (ICal.ParameterKind.TZID_PARAMETER);

        assert_nonnull (tzid);
        assert_cmpstr (tzid.get_tzid (), CompareOperator.EQ, "America/New_York");
        assert_cmpstr (due.get_due ().as_ical_string (), CompareOperator.EQ, "20301030T140501");
    }

    private void test_preserves_utc_due () {
        var item = read_item (calendar ("DUE:20301030T140501Z\r\n"));
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_cmpstr (saved.get_due ().as_ical_string (), CompareOperator.EQ, "20301030T140501Z");
    }

    private void test_reads_due_as_the_correct_instant () {
        var item = read_item (calendar ("DUE;TZID=America/New_York:20301030T140501\r\n"));
        var expected = new GLib.DateTime.from_iso8601 ("2030-10-30T18:05:01Z", null);
        assert_true (item.due.datetime.to_unix () == expected.to_unix ());
    }

    private void test_edits_due_in_its_original_timezone () {
        var item = read_item (calendar ("DUE;TZID=America/New_York:20301030T140501\r\n"));
        var changed = new GLib.DateTime.from_iso8601 ("2030-12-01T20:05:01Z", null);
        item.due.date = changed.to_local ().to_string ();
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var due = saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY);
        assert_cmpstr (due.get_first_parameter (ICal.ParameterKind.TZID_PARAMETER).get_tzid (),
            CompareOperator.EQ, "America/New_York");
        assert_cmpstr (due.get_due ().as_ical_string (), CompareOperator.EQ, "20301201T150501");
        var reloaded = read_item (saved_calendar (item).as_ical_string ());
        assert_true (reloaded.due.datetime.to_unix () == changed.to_unix ());
    }

    private void test_edits_utc_due () {
        var item = read_item (calendar ("DUE:20301030T140501Z\r\n"));
        var changed = new GLib.DateTime.from_iso8601 ("2030-12-01T20:05:01Z", null);
        item.due.date = changed.to_local ().to_string ();
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var due = saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY);
        assert_null (due.get_first_parameter (ICal.ParameterKind.TZID_PARAMETER));
        assert_cmpstr (due.get_due ().as_ical_string (), CompareOperator.EQ, "20301201T200501Z");
    }

    private void test_converts_timed_due_to_date_only () {
        var item = read_item (calendar ("DUE;TZID=America/New_York:20301030T140501\r\n"));
        item.due.date = new GLib.DateTime.local (2030, 12, 1, 0, 0, 0).to_string ();
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var due = saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY);
        assert_cmpstr (due.as_ical_string ().strip (), CompareOperator.EQ, "DUE;VALUE=DATE:20301201");
    }

    private void test_preserves_custom_timezone_definition () {
        string timezone = "BEGIN:VTIMEZONE\r\nTZID:Custom/Office\r\nBEGIN:STANDARD\r\n" +
            "DTSTART:19700101T000000\r\nTZOFFSETFROM:+0230\r\nTZOFFSETTO:+0230\r\n" +
            "END:STANDARD\r\nEND:VTIMEZONE\r\n";
        string data = calendar ("DUE;TZID=Custom/Office:20301030T140501\r\n").replace (
            "BEGIN:VTODO", timezone + "BEGIN:VTODO");
        var item = read_item (data);
        var expected = new GLib.DateTime.from_iso8601 ("2030-10-30T11:35:01Z", null);
        assert_true (item.due.datetime.to_unix () == expected.to_unix ());
        var saved = saved_calendar (item);
        var zone = saved.get_first_component (ICal.ComponentKind.VTIMEZONE_COMPONENT);
        assert_nonnull (zone);
        var original_zone = ICal.Parser.parse_string (data).get_first_component (ICal.ComponentKind.VTIMEZONE_COMPONENT);
        assert_cmpstr (zone.as_ical_string (), CompareOperator.EQ, original_zone.as_ical_string ());
        var due = saved.get_first_component (ICal.ComponentKind.VTODO_COMPONENT).get_first_property (ICal.PropertyKind.DUE_PROPERTY);
        assert_cmpstr (due.get_first_parameter (ICal.ParameterKind.TZID_PARAMETER).get_tzid (), CompareOperator.EQ, "Custom/Office");

        var changed = new GLib.DateTime.from_iso8601 ("2030-12-01T20:05:01Z", null);
        item.due.date = changed.to_local ().to_string ();
        saved = saved_calendar (item);
        due = saved.get_first_component (ICal.ComponentKind.VTODO_COMPONENT).get_first_property (ICal.PropertyKind.DUE_PROPERTY);
        assert_cmpstr (due.as_ical_string ().strip (), CompareOperator.EQ, "DUE;TZID=Custom/Office:20301201T223501");
        var reloaded = read_item (saved.as_ical_string ());
        assert_true (reloaded.due.datetime.to_unix () == changed.to_unix ());
    }

    private void test_preserves_date_only_and_floating_due () {
        string[] properties = {
            "DUE;VALUE=DATE:20301030", "DUE:20301030T140501", "DUE:20301030T000000Z",
            "DUE;TZID=Unknown/Zone:20301030T140501"
        };
        foreach (var property in properties) {
            var item = read_item (calendar (property + "\r\n"));
            var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
            var due = saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY);
            assert_cmpstr (due.as_ical_string ().strip (), CompareOperator.EQ, property);
        }
    }

    private void test_clearing_due_does_not_restore_it () {
        var item = read_item (calendar ("DUE;TZID=America/New_York:20301030T140501\r\n"));
        item.due.reset ();
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_null (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY));
    }

    private void test_relative_reminders_survive_repeated_saves () {
        string data = calendar ("DUE:20301030T140501Z\r\n" +
            "BEGIN:VALARM\r\nTRIGGER;RELATED=END:-PT10M\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Before due\r\nEND:VALARM\r\n");
        var item = read_item (data);
        var first = saved_calendar (item);
        item.extra_data = Util.generate_extra_data (item.ical_url, "", first.as_ical_string ());
        var second = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_nonnull (second.get_first_component (ICal.ComponentKind.VALARM_COMPONENT));
        assert_null (second.get_next_component (ICal.ComponentKind.VALARM_COMPONENT));
    }

    private void test_absolute_reminder_edits_preserve_relative_reminders () {
        string data = calendar ("DUE:20301030T140501Z\r\n" +
            "BEGIN:VALARM\r\nTRIGGER;RELATED=END:-PT10M\r\n" +
            "ACTION:DISPLAY\r\nDESCRIPTION:Relative\r\nEND:VALARM\r\n" +
            "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20301030T130501Z\r\n" +
            "ACTION:DISPLAY\r\nDESCRIPTION:Absolute\r\nEND:VALARM\r\n");
        var item = stored_item (data);
        var store = Services.Store.instance ();
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        item.sync_reminders_from_vtodo (ICal.Parser.parse_string (data).get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var relative = saved.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        assert_nonnull (relative);
        assert_nonnull (saved.get_next_component (ICal.ComponentKind.VALARM_COMPONENT));
        assert_null (saved.get_next_component (ICal.ComponentKind.VALARM_COMPONENT));

        store.delete_reminder (item.reminders[0]);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        var reminder = new Objects.Reminder ();
        reminder.id = "caldav-roundtrip-new-reminder";
        reminder.item_id = item.id;
        reminder.due.date = new GLib.DateTime.from_iso8601 ("2030-10-30T12:05:01Z", null).to_local ().to_string ();
        store.insert_reminder (reminder);

        saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var alarm = saved.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        assert_cmpstr (alarm.as_ical_string (), CompareOperator.EQ, relative.as_ical_string ());
        alarm = saved.get_next_component (ICal.ComponentKind.VALARM_COMPONENT);
        assert_nonnull (alarm);
        assert_cmpstr (alarm.get_first_property (ICal.PropertyKind.TRIGGER_PROPERTY).get_value_as_string (),
            CompareOperator.EQ, "20301030T120501Z");
        assert_null (saved.get_next_component (ICal.ComponentKind.VALARM_COMPONENT));
        store.delete_reminder (reminder);
    }

    private void test_preserves_raw_relative_alarms_after_reload () {
        string relative = "BEGIN:VALARM\r\nTRIGGER;RELATED=END:-PT10M\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Folded text\r\n END:VALARM\r\n";
        #if IS_LIBICAL4
        // libical 3 drops unknown properties.
        relative += "EXAMPLE-FUTURE-PROPERTY;X-META=abc:opaque\r\n value\r\n";
        #endif
        relative += "END:VALARM\r\n";
        string distinct = relative.replace ("-PT10M", "-PT15M");
        string stamp = "20990102T100000Z";
        string absolute = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:" + stamp +
            "\r\nACTION:DISPLAY\r\nDESCRIPTION:Absolute\r\nEND:VALARM\r\n";
        string data = with_uid (calendar ("DUE:20990102T120000Z\r\n" + relative + absolute + distinct + relative),
            "raw-relative-valarms").replace ("END:VCALENDAR", "BEGIN:VTODO\r\nUID:other-task\r\nSUMMARY:Other\r\n" +
            relative.replace ("Folded text", "Foreign alarm") + "END:VTODO\r\nEND:VCALENDAR");
        var item = stored_item (data);
        var db = Services.Database.get_default ();
        // The CalDAV client stores the decoded wire text, not the model's normalized cache.
        item.extra_data = Util.generate_extra_data (item.ical_url, "\"test\"", data);
        assert_true (db.update_item (item));
        var original = ICal.Parser.parse_string (data).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        item.sync_reminders_from_vtodo (original);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);

        var saved = db.get_item_by_id (item.id);
        assert_cmpstr (saved.calendar_data, CompareOperator.EQ, data);
        saved.content = "Renamed";
        saved.description = "Literal END:VTODO in task text";
        string body = saved.to_vtodo ();
        assert_true (body.contains ("SUMMARY:Renamed") && body.contains (stamp));
        assert_true (body.contains ("DESCRIPTION:Literal END:VTODO in task text\r\n"));
        assert_false (body.contains ("Foreign alarm"));
        assert_true (body.contains ((relative + distinct + relative).replace ("\r\n ", "")));

        Services.Store.instance ().delete_reminder (item.reminders[0]);
        assert_cmpint (db.get_reminders_by_item_id (item.id).size, CompareOperator.EQ, 0);
        for (int pass = 0; pass < 2; pass++) {
            saved = db.get_item_by_id (item.id);
            body = saved.to_vtodo ();
            assert_false (body.contains (stamp) || body.contains ("Foreign alarm"));
            assert_true (body.contains ((relative + distinct + relative).replace ("\r\n ", "")));
            var todo = ICal.Parser.parse_string (body).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
            assert_cmpint ((int) todo.count_components (ICal.ComponentKind.VALARM_COMPONENT), CompareOperator.EQ, 3);
            saved.extra_data = Util.generate_extra_data (item.ical_url, "\"saved\"", body);
            assert_true (db.update_item (saved));
        }
    }

    private string local_date (int year, int month, int day) {
        return new GLib.DateTime.local (year, month, day, 0, 0, 0).to_string ();
    }

    // The database is shared by the whole run, so each stored task gets its own UID.
    private string with_uid (string data, string uid) {
        return data.replace ("UID:caldav-roundtrip\r\n", "UID:%s\r\n".printf (uid));
    }

    private Objects.Item stored_item (string data) {
        var item = read_item (data);
        if (Services.Store.instance ().get_project (item.project_id) == null) {
            var project = new Objects.Project ();
            project.id = item.project_id;
            Services.Store.instance ().insert_project (project);
        }
        Services.Store.instance ().insert_item (item);
        return item;
    }

    private void test_reads_start_and_due_as_date_and_deadline () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\nDUE;VALUE=DATE:20301105\r\n"));
        assert_cmpstr (item.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
        assert_true (item.has_deadline);
        assert_cmpstr (item.deadline_datetime.format ("%F"), CompareOperator.EQ, "2030-11-05");
    }

    private void test_due_from_other_apps_stays_the_date () {
        var item = read_item (calendar ("DUE;VALUE=DATE:20301030\r\n"));
        assert_cmpstr (item.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
        assert_false (item.has_deadline);
    }

    private void test_same_start_and_due_is_only_a_date () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\nDUE;VALUE=DATE:20301030\r\n"));
        assert_cmpstr (item.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
        assert_false (item.has_deadline);

        item = read_item (calendar ("DTSTART:20301030T140501Z\r\nDUE:20301030T140501Z\r\n"));
        assert_true (item.has_due);
        assert_false (item.has_deadline);
    }

    private void test_moving_a_task_with_same_start_and_due_moves_due () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\nDUE;VALUE=DATE:20301030\r\n"));
        item.due.date = local_date (2030, 10, 31);
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);

        assert_null (saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DUE;VALUE=DATE:20301031");
    }

    private void test_same_start_and_due_clears_a_deadline_read_before () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\nDUE;VALUE=DATE:20301105\r\n"));
        assert_true (item.has_deadline);

        item.update_from_vtodo (calendar ("DTSTART;VALUE=DATE:20301030\r\nDUE;VALUE=DATE:20301030\r\n"),
                                "https://example.invalid/task.ics");

        assert_cmpstr (item.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
        assert_false (item.has_deadline);
    }

    private void test_in_process_survives_an_edit () {
        var item = read_item (calendar ("STATUS:IN-PROCESS\r\nPERCENT-COMPLETE:40\r\n"));
        assert_false (item.checked);

        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_true (saved.get_status () == ICal.PropertyStatus.INPROCESS);
        assert_cmpint (saved.get_first_property (ICal.PropertyKind.PERCENTCOMPLETE_PROPERTY).get_percentcomplete (),
                       CompareOperator.EQ, 40);
    }

    private void test_completing_an_in_process_task_writes_completed () {
        var item = read_item (calendar ("STATUS:IN-PROCESS\r\nPERCENT-COMPLETE:40\r\n"));
        item.checked = true;

        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_true (saved.get_status () == ICal.PropertyStatus.COMPLETED);
        assert_cmpint (saved.get_first_property (ICal.PropertyKind.PERCENTCOMPLETE_PROPERTY).get_percentcomplete (),
                       CompareOperator.EQ, 100);
    }

    private void test_cancelled_is_a_closed_task () {
        var item = read_item (calendar ("STATUS:CANCELLED\r\n"));
        assert_true (item.checked);
    }

    private void test_cancelled_survives_an_edit () {
        var item = read_item (calendar ("STATUS:CANCELLED\r\n"));

        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_true (saved.get_status () == ICal.PropertyStatus.CANCELLED);
        assert_null (saved.get_first_property (ICal.PropertyKind.COMPLETED_PROPERTY));
        assert_null (saved.get_first_property (ICal.PropertyKind.PERCENTCOMPLETE_PROPERTY));
    }

    private void test_reopening_a_cancelled_task_needs_action () {
        var item = read_item (calendar ("STATUS:CANCELLED\r\n"));
        item.checked = false;

        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_true (saved.get_status () == ICal.PropertyStatus.NEEDSACTION);
    }

    private void test_only_start_is_the_date () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\n"));
        assert_cmpstr (item.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
        assert_false (item.has_deadline);
    }

    private void test_renaming_preserves_start_only_dates () {
        string[] properties = {
            "DTSTART;VALUE=DATE:20301030",
            "DTSTART:20301030T140501Z",
            "DTSTART:20301030T140501",
            "DTSTART;TZID=America/New_York:20301030T140501"
        };
        foreach (var property in properties) {
            var item = read_item (calendar (property + "\r\n"));
            item.content = "Renamed";
            var saved = ICal.Parser.parse_string (item.to_vtodo ()).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
            var start = saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY);
            assert_nonnull (start);
            assert_cmpstr (start.as_ical_string ().strip (), CompareOperator.EQ, property);
            assert_null (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY));
            assert_cmpstr (saved.get_summary (), CompareOperator.EQ, "Renamed");
        }
    }

    private void test_changing_a_recurring_start_only_date () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\nRRULE:FREQ=DAILY;INTERVAL=2\r\n"));
        item.due.date = local_date (2030, 10, 31);
        var saved = saved_calendar (item);
        var todo = saved.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var start = todo.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY);
        assert_nonnull (start);
        assert_cmpstr (start.as_ical_string ().strip (), CompareOperator.EQ, "DTSTART;VALUE=DATE:20301031");
        assert_null (todo.get_first_property (ICal.PropertyKind.DUE_PROPERTY));
        assert_cmpstr (todo.get_first_property (ICal.PropertyKind.RRULE_PROPERTY).get_value_as_string (),
            CompareOperator.EQ, "FREQ=DAILY;INTERVAL=2");

        var reloaded = read_item (saved.as_ical_string ());
        reloaded.due.reset ();
        todo = saved_calendar (reloaded).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_null (todo.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_null (todo.get_first_property (ICal.PropertyKind.DUE_PROPERTY));
    }

    private void test_keeps_an_end_for_a_duration_task_alarm () {
        var item = read_item (calendar ("DTSTART:20301030T140501Z\r\nDURATION:PT1H\r\n" +
            "BEGIN:VALARM\r\nTRIGGER;RELATED=END:-PT10M\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Before the task ends\r\nEND:VALARM\r\n"));
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_nonnull (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY));
    }

    private void test_writes_date_and_deadline_as_start_and_due () {
        var item = read_item (calendar ("DUE;VALUE=DATE:20301030\r\n"));
        item.deadline_date = local_date (2030, 11, 5);
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);

        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DTSTART;VALUE=DATE:20301030");
        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DUE;VALUE=DATE:20301105");
        assert_false (saved.as_ical_string ().contains ("X-PLANIFY-DUE-IS-DEADLINE"));

        var reloaded = read_item (saved_calendar (item).as_ical_string ());
        assert_cmpstr (reloaded.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
        assert_cmpstr (reloaded.deadline_datetime.format ("%F"), CompareOperator.EQ, "2030-11-05");
    }

    private void test_deadline_without_date_survives_a_roundtrip () {
        var item = read_item (calendar (""));
        item.deadline_date = local_date (2030, 11, 5);
        var saved = saved_calendar (item);
        var vtodo = saved.get_first_component (ICal.ComponentKind.VTODO_COMPONENT);

        assert_null (vtodo.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_cmpstr (vtodo.get_first_property (ICal.PropertyKind.DUE_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DUE;VALUE=DATE:20301105");
        assert_true (vtodo.as_ical_string ().contains ("X-PLANIFY-DUE-IS-DEADLINE:TRUE"));

        var reloaded = read_item (saved.as_ical_string ());
        assert_false (reloaded.has_due);
        assert_cmpstr (reloaded.deadline_datetime.format ("%F"), CompareOperator.EQ, "2030-11-05");
    }

    private void test_removing_the_deadline_drops_the_start () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\nDUE;VALUE=DATE:20301105\r\n"));
        item.deadline_date = "";
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);

        assert_null (saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DUE;VALUE=DATE:20301030");
    }

    private void test_deadline_display_days () {
        var a = new Objects.Item ();
        var b = new Objects.Item ();
        assert_true (a.same_deadline_day (b));
        a.deadline_date = "2099-12-17";
        assert_false (a.same_deadline_day (b));
        assert_false (b.same_deadline_day (a));
        b.deadline_date = new GLib.DateTime.local (2099, 12, 17, 0, 0, 0).to_string ();
        assert_true (a.same_deadline_day (b));
        assert_true (b.same_deadline_day (a));
        b.deadline_date = new GLib.DateTime.local (2099, 12, 17, 15, 30, 0).to_string ();
        assert_true (a.same_deadline_day (b));
        assert_true (b.same_deadline_day (a));
        b.deadline_date = "2099-12-18";
        assert_false (a.same_deadline_day (b));
        a.deadline_date = "invalid";
        assert_false (a.same_deadline_day (b));
        b.deadline_date = "invalid";
        assert_false (a.same_deadline_day (b));
        b.deadline_date = "";
        assert_false (a.same_deadline_day (b));
    }

    private void test_imported_standalone_midnight_picker () {
        ScratchDatabase.open ();
        var project = new Objects.Project () { id = "picker-midnight-project", backend_type = SourceType.CALDAV };
        Services.Store.instance ().insert_project (project);
        var item = new Objects.Item.from_vtodo (with_uid (calendar ("DUE:20991217T000000\r\n" +
            "X-PLANIFY-DUE-IS-DEADLINE:TRUE\r\n"), "picker-midnight"),
            "https://example.invalid/picker-midnight.ics", project.id);
        Services.Store.instance ().insert_item (item);
        assert_false (item.has_due);
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_null (saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DUE:20991217T000000");
        assert_true (saved.as_ical_string ().contains ("X-PLANIFY-DUE-IS-DEADLINE:TRUE"));
        item.set_deadline_from_picker (new GLib.DateTime.local (2099, 12, 17, 0, 0, 0));
        assert_true (Services.Database.get_default ().update_item (item));
        var reloaded = Services.Database.get_default ().get_item_by_id (item.id);
        saved = saved_calendar (reloaded).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_null (saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DUE;VALUE=DATE:20991217");
        assert_true (saved.as_ical_string ().contains ("X-PLANIFY-DUE-IS-DEADLINE:TRUE"));
        reloaded.set_deadline_from_picker (null);
        assert_true (Services.Database.get_default ().update_item (reloaded));
        reloaded = Services.Database.get_default ().get_item_by_id (item.id);
        saved = saved_calendar (reloaded).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_null (saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_null (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY));
        assert_false (saved.as_ical_string ().contains ("X-PLANIFY-DUE-IS-DEADLINE"));
    }

    private void test_standalone_deadline_keeps_a_skipped_civil_date () {
        if (!Test.subprocess ()) {
            Test.trap_subprocess (null, 10 * TimeSpan.SECOND, 0);
            Test.trap_assert_passed ();
            return;
        }

        // A fresh process makes the test independent of the runner's time zone.
        Environment.set_variable ("TZ", "Pacific/Apia", true);
        // ScratchDatabase.open() resets the database; don't reset the parent's.
        var data_home = Environment.get_variable ("XDG_DATA_HOME");
        assert_nonnull (data_home);
        Environment.set_variable ("XDG_DATA_HOME", Path.build_filename (data_home, "apia", "test-core-data"), true);
        var local = new GLib.DateTime.local (2011, 12, 30, 0, 0, 0);
        assert_true (local == null || local.format ("%F") != "2011-12-30");
        var item = read_item (calendar (""));
        item.deadline_date = "2011-12-30";
        assert_cmpstr (item.deadline_datetime.format ("%F"), CompareOperator.EQ, "2011-12-30");
        var other = new Objects.Item () { deadline_date = "2011-12-30" };
        assert_true (item.same_deadline_day (other));
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_null (saved.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_cmpstr (saved.get_first_property (ICal.PropertyKind.DUE_PROPERTY).as_ical_string ().strip (),
            CompareOperator.EQ, "DUE;VALUE=DATE:20111230");
    }

    private void test_reselecting_a_timed_pair_keeps_both_times () {
        ScratchDatabase.open ();
        var project = new Objects.Project () { id = "deadline-picker-roundtrip", backend_type = SourceType.CALDAV };
        Services.Store.instance ().insert_project (project);
        var item = new Objects.Item.from_vtodo (calendar ("DTSTART:20301030T100000\r\nDUE:20301105T180000\r\n"),
            "https://example.invalid/task.ics", project.id);
        var old_deadline = item.deadline_date;
        item.set_deadline_from_picker (new GLib.DateTime.local (2030, 11, 5, 0, 0, 0));
        var saved = saved_calendar (item).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_cmpstr (saved.get_dtstart ().as_ical_string (), CompareOperator.EQ, "20301030T100000");
        assert_cmpstr (saved.get_due ().as_ical_string (), CompareOperator.EQ, "20301105T180000");
        assert_cmpstr (item.deadline_date, CompareOperator.EQ, old_deadline);

        // A different day is still handled as it was before this fix.
        var other_day = new GLib.DateTime.local (2030, 11, 8, 0, 0, 0);
        item.set_deadline_from_picker (other_day);
        assert_cmpstr (item.deadline_date, CompareOperator.EQ, other_day.to_string ());
    }

    // Deadlines set before this change were only stored locally; a server update must not erase them.
    private void test_server_update_keeps_a_local_deadline () {
        string uid = "caldav-roundtrip-local-deadline";
        var item = stored_item (with_uid (calendar ("DUE;VALUE=DATE:20301030\r\n"), uid));
        item.deadline_date = local_date (2030, 11, 5);

        item.update_from_vtodo (with_uid (calendar ("DESCRIPTION:Edited on the server\r\nDUE;VALUE=DATE:20301030\r\n"), uid),
            item.ical_url);

        assert_true (item.has_deadline);
        assert_cmpstr (item.deadline_datetime.format ("%F"), CompareOperator.EQ, "2030-11-05");
    }

    private void test_server_removing_the_deadline_clears_it () {
        string uid = "caldav-roundtrip-server-deadline";
        var item = stored_item (with_uid (calendar ("DTSTART;VALUE=DATE:20301030\r\nDUE;VALUE=DATE:20301105\r\n"), uid));
        assert_true (item.has_deadline);

        item.update_from_vtodo (with_uid (calendar ("DUE;VALUE=DATE:20301030\r\n"), uid), item.ical_url);

        assert_false (item.has_deadline);
        assert_cmpstr (item.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
    }

    private void test_batch_imports_absolute_reminders () {
        ScratchDatabase.open ();
        var store = Services.Store.instance ();
        var db = Services.Database.get_default ();
        var project = new Objects.Project ();
        project.id = "alarm-batch-project";
        project.backend_type = SourceType.CALDAV;
        store.insert_project (project);
        int queued = db.get_all_queue ().size;

        string alarm = "BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:Test\r\n" +
            "TRIGGER;VALUE=DATE-TIME:20990102T100000Z\r\nEND:VALARM\r\n";
        string data = with_uid (calendar ("DUE:20990102T120000Z\r\n" + alarm + alarm +
            alarm.replace ("2099", "2000") +
            "BEGIN:VALARM\r\nTRIGGER;RELATED=END:-PT5M\r\nACTION:DISPLAY\r\nDESCRIPTION:Test\r\nEND:VALARM\r\n"),
            "alarm-batch-task");
        var item = new Objects.Item.from_vtodo (data, "https://example.invalid/alarm.ics", project.id);
        var batch = new Gee.ArrayList<Objects.Item> ();
        batch.add (item);
        project.add_items_batched (batch);

        assert_cmpint (db.get_reminders_by_item_id (item.id).size, CompareOperator.EQ, 1);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        var reminder = item.reminders[0];
        assert_true (reminder.reminder_type == ReminderType.ABSOLUTE);
        assert_cmpstr (reminder.datetime.to_utc ().format ("%Y%m%dT%H%M%SZ"), CompareOperator.EQ, "20990102T100000Z");
        assert_true (item.calendar_data.contains ("TRIGGER;RELATED=END:-PT5M"));
        item.update_from_vtodo (data, item.ical_url);
        assert_cmpint (db.get_reminders_by_item_id (item.id).size, CompareOperator.EQ, 1);
        assert_cmpstr (item.reminders[0].id, CompareOperator.EQ, reminder.id);
        assert_cmpint (db.get_all_queue ().size, CompareOperator.EQ, queued);
    }

    private void test_alarm_sync_matches_the_instant () {
        string data = with_uid (calendar ("BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:Server alarm\r\n" +
            "TRIGGER;VALUE=DATE-TIME:20990102T100000Z\r\nEND:VALARM\r\n"), "alarm-same-instant");
        var item = stored_item (data);
        var reminder = new Objects.Reminder ();
        reminder.id = "alarm-same-instant-timer";
        reminder.item_id = item.id;
        var instant = new GLib.DateTime.utc (2099, 1, 2, 10, 0, 0);
        var local = instant.to_local ();
        // A fixed non-UTC offset can coincide with the host's local offset.
        var stored = local.get_utc_offset () == 0 ?
            instant.to_timezone (new GLib.TimeZone.offset (9 * 3600)) : instant;
        reminder.due.date = stored.to_string ();
        assert_true (reminder.datetime.equal (instant));
        assert_true (reminder.datetime.get_utc_offset () != local.get_utc_offset ());
        Services.Store.instance ().insert_reminder (reminder);

        item.update_from_vtodo (data, item.ical_url);

        var persisted = Services.Database.get_default ().get_reminders_by_item_id (item.id);
        assert_cmpint (persisted.size, CompareOperator.EQ, 1);
        assert_cmpstr (persisted[0].id, CompareOperator.EQ, reminder.id);
    }

    public void register_tests () {
        Test.add_func ("/core/caldav_roundtrip/deadline_display_days", test_deadline_display_days);
        Test.add_func ("/core/caldav_roundtrip/imported_standalone_midnight_picker", test_imported_standalone_midnight_picker);
        Test.add_func ("/core/caldav_roundtrip/alarm_sync_matches_the_instant", test_alarm_sync_matches_the_instant);
        Test.add_func ("/core/caldav_roundtrip/batch_imports_absolute_reminders", test_batch_imports_absolute_reminders);
        Test.add_func ("/core/caldav_roundtrip/reads_start_and_due_as_date_and_deadline",
            test_reads_start_and_due_as_date_and_deadline);
        Test.add_func ("/core/caldav_roundtrip/due_from_other_apps_stays_the_date", test_due_from_other_apps_stays_the_date);
        Test.add_func ("/core/caldav_roundtrip/same_start_and_due_is_only_a_date", test_same_start_and_due_is_only_a_date);
        Test.add_func ("/core/caldav_roundtrip/moving_a_task_with_same_start_and_due_moves_due",
            test_moving_a_task_with_same_start_and_due_moves_due);
        Test.add_func ("/core/caldav_roundtrip/same_start_and_due_clears_a_deadline_read_before",
            test_same_start_and_due_clears_a_deadline_read_before);
        Test.add_func ("/core/caldav_roundtrip/in_process_survives_an_edit", test_in_process_survives_an_edit);
        Test.add_func ("/core/caldav_roundtrip/completing_an_in_process_task_writes_completed",
            test_completing_an_in_process_task_writes_completed);
        Test.add_func ("/core/caldav_roundtrip/cancelled_is_a_closed_task", test_cancelled_is_a_closed_task);
        Test.add_func ("/core/caldav_roundtrip/cancelled_survives_an_edit", test_cancelled_survives_an_edit);
        Test.add_func ("/core/caldav_roundtrip/reopening_a_cancelled_task_needs_action",
            test_reopening_a_cancelled_task_needs_action);
        Test.add_func ("/core/caldav_roundtrip/only_start_is_the_date", test_only_start_is_the_date);
        Test.add_func ("/core/caldav_roundtrip/renaming_preserves_start_only_dates", test_renaming_preserves_start_only_dates);
        Test.add_func ("/core/caldav_roundtrip/changing_a_recurring_start_only_date", test_changing_a_recurring_start_only_date);
        Test.add_func ("/core/caldav_roundtrip/keeps_an_end_for_a_duration_task_alarm", test_keeps_an_end_for_a_duration_task_alarm);
        Test.add_func ("/core/caldav_roundtrip/writes_date_and_deadline_as_start_and_due",
            test_writes_date_and_deadline_as_start_and_due);
        Test.add_func ("/core/caldav_roundtrip/deadline_without_date_survives_a_roundtrip",
            test_deadline_without_date_survives_a_roundtrip);
        Test.add_func ("/core/caldav_roundtrip/removing_the_deadline_drops_the_start",
            test_removing_the_deadline_drops_the_start);
        Test.add_func ("/core/caldav_roundtrip/standalone_deadline_keeps_a_skipped_civil_date",
            test_standalone_deadline_keeps_a_skipped_civil_date);
        Test.add_func ("/core/caldav_roundtrip/reselecting_a_timed_pair_keeps_both_times",
            test_reselecting_a_timed_pair_keeps_both_times);
        Test.add_func ("/core/caldav_roundtrip/server_update_keeps_a_local_deadline",
            test_server_update_keeps_a_local_deadline);
        Test.add_func ("/core/caldav_roundtrip/server_removing_the_deadline_clears_it",
            test_server_removing_the_deadline_clears_it);
        Test.add_func ("/core/caldav_roundtrip/preserves_relative_reminders", test_preserves_relative_reminders);
        Test.add_func ("/core/caldav_roundtrip/preserves_due_timezone", test_preserves_due_timezone);
        Test.add_func ("/core/caldav_roundtrip/preserves_utc_due", test_preserves_utc_due);
        Test.add_func ("/core/caldav_roundtrip/reads_due_as_the_correct_instant", test_reads_due_as_the_correct_instant);
        Test.add_func ("/core/caldav_roundtrip/edits_due_in_its_original_timezone", test_edits_due_in_its_original_timezone);
        Test.add_func ("/core/caldav_roundtrip/edits_utc_due", test_edits_utc_due);
        Test.add_func ("/core/caldav_roundtrip/converts_timed_due_to_date_only", test_converts_timed_due_to_date_only);
        Test.add_func ("/core/caldav_roundtrip/preserves_custom_timezone_definition", test_preserves_custom_timezone_definition);
        Test.add_func ("/core/caldav_roundtrip/preserves_date_only_and_floating_due", test_preserves_date_only_and_floating_due);
        Test.add_func ("/core/caldav_roundtrip/clearing_due_does_not_restore_it", test_clearing_due_does_not_restore_it);
        Test.add_func ("/core/caldav_roundtrip/relative_reminders_survive_repeated_saves", test_relative_reminders_survive_repeated_saves);
        Test.add_func ("/core/caldav_roundtrip/absolute_reminder_edits_preserve_relative_reminders",
            test_absolute_reminder_edits_preserve_relative_reminders);
        Test.add_func ("/core/caldav_roundtrip/preserves_raw_relative_alarms_after_reload",
            test_preserves_raw_relative_alarms_after_reload);
    }
}
