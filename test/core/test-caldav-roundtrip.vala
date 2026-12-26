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
            project.backend_type = SourceType.CALDAV;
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

    private void test_only_start_is_the_date () {
        var item = read_item (calendar ("DTSTART;VALUE=DATE:20301030\r\n"));
        assert_cmpstr (item.due.datetime.format ("%F"), CompareOperator.EQ, "2030-10-30");
        assert_false (item.has_deadline);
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

    private const string REPORT_URL = "https://example.invalid/alarm-report/";
    private const string REPORT_ETAG = "\"report\"";

    // Replace only the transport: fetch parses the multistatus and performs the
    // production upsert; add_item generates the real outgoing PUT body.
    private class AlarmReportClient : Services.CalDAV.CalDAVClient {
        private string response_xml = "";
        private string put_body = "";
        private int reports;
        private int puts;
        public int move_count;
        public string moved_url = "";
        private string expected_match = REPORT_ETAG;
        public delegate void DuringPut ();
        public DuringPut? during_put;
        public string last_put { get { return put_body; } }
        public int put_count { get { return puts; } }
        public bool model_preconditions;
        public bool offline;
        public string server_body = "";
        private string server_etag = "";
        public string? last_if_match;
        public string last_put_url = "";
        private bool creating;

        public string uid;

        public AlarmReportClient (string uid) {
            base (new Soup.Session (), "https://example.invalid/", "", "");
            this.uid = uid;
        }

        protected override async HttpResponse send_request (string method, string url, string content_type,
                string? body, string? depth, GLib.Cancellable? cancellable, Soup.Status[] expected_statuses,
                HashTable<string,string>? extra_headers = null) throws Error {
            if (method == "REPORT") {
                assert_cmpstr (url, CompareOperator.EQ, REPORT_URL);
                assert_cmpstr (depth, CompareOperator.EQ, "1");
                assert_true (body.contains ("calendar-query"));
                assert_cmpint (expected_statuses[0], CompareOperator.EQ, Soup.Status.MULTI_STATUS);
                reports++;
                return new HttpResponse () { status = true, http_code = 207, data = response_xml };
            }
            if (method == "MOVE") {
                assert_cmpstr (url, CompareOperator.EQ, REPORT_URL + "task.ics");
                string destination = extra_headers.lookup ("Destination");
                assert_cmpstr (destination, CompareOperator.EQ, "https://example.invalid/alarm-destination/" + uid + ".ics");
                moved_url = destination;
                move_count++;
                return new HttpResponse () { status = true, http_code = 204 };
            }
            assert_cmpstr (method, CompareOperator.EQ, "PUT");
            assert_true (url == REPORT_URL + uid + ".ics" || (!creating && (url == REPORT_URL + "task.ics" ||
                url == REPORT_URL + "other.ics")) ||
                (moved_url != "" && url == moved_url));
            assert_cmpstr (content_type, CompareOperator.EQ, "text/calendar");
            last_if_match = extra_headers != null ? extra_headers.lookup ("If-Match") : null;
            puts++;
            put_body = body;
            last_put_url = url;
            if (offline) throw new IOError.NOT_CONNECTED ("Unavailable");
            if (model_preconditions) {
                if (last_if_match != server_etag) throw new IOError.FAILED ("HTTP 412 precondition failed");
                server_body = body;
                server_etag = "\"saved\"";
            } else if (creating || (url == moved_url && expected_match == "")) assert_null (extra_headers);
            else {
                assert_nonnull (extra_headers);
                assert_cmpstr (last_if_match, CompareOperator.EQ, expected_match);
            }
            assert_true (body.contains ("SUMMARY:Edited task"));
            if (during_put != null) during_put ();
            return new HttpResponse () { status = true, http_code = 204, etag = "\"saved\"" };
        }

        public void receive (Objects.Project project, string payload, string etag = REPORT_ETAG, string href = "task.ics") {
            if (model_preconditions) {
                server_body = payload;
                server_etag = etag;
            }
            // XML character references preserve calendar-data CRLF through XML decoding.
            string escaped = Markup.escape_text (payload).replace ("\r", "&#13;");
            response_xml = "<d:multistatus xmlns:d='DAV:' xmlns:c='urn:ietf:params:xml:ns:caldav'><d:response>" +
                "<d:href>/alarm-report/" + href + "</d:href><d:propstat><d:prop><d:getetag>" + etag +
                "</d:getetag><c:calendar-data>" + escaped + "</c:calendar-data></d:prop>" +
                "<d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>";
            int before = reports;
            bool done = false;
            fetch_items_for_project.begin (project, new Cancellable (), null, (obj, res) => {
                try {
                    fetch_items_for_project.end (res);
                } catch (Error e) {
                    error ("Fake REPORT failed: %s", e.message);
                }
                done = true;
            });
            while (!done) MainContext.default ().iteration (true);
            assert_cmpint (reports, CompareOperator.EQ, before + 1);
        }

        public string save (Objects.Item persisted, bool create = false) {
            assert_false (put (persisted, create).offline);
            return put_body;
        }

        public HttpResponse put (Objects.Item persisted, bool create = false) {
            creating = create;
            int before = puts;
            HttpResponse? response = null;
            expected_match = persisted.etag;
            persisted.content = "Edited task";
            add_item.begin (persisted, !create, (obj, res) => { response = add_item.end (res); });
            while (response == null) MainContext.default ().iteration (true);
            assert_true (response.status);
            assert_cmpint (puts, CompareOperator.EQ, before + 1);
            expected_match = persisted.etag;
            creating = false;
            return response;
        }

        public void replay (Objects.Project project) {
            bool done = false;
            flush_pending.begin (project.source, (obj, res) => {
                flush_pending.end (res);
                done = true;
            });
            while (!done) MainContext.default ().iteration (true);
        }
    }

    private Objects.Project report_project () {
        ScratchDatabase.open ();
        var store = Services.Store.instance ();
        var project = store.get_project ("alarm-report-project");
        if (project == null) {
            var source = new Objects.Source () { id = "alarm-report-source", source_type = SourceType.CALDAV };
            source.data = new Objects.SourceCalDAVData () { server_url = "https://example.invalid/" };
            store.insert_source (source);
            project = new Objects.Project () { id = "alarm-report-project", source_id = source.id,
                backend_type = SourceType.CALDAV, calendar_url = REPORT_URL };
            store.insert_project (project);
        }
        return project;
    }

    private Objects.Item reload_report_item (AlarmReportClient client, string payload, int timers) {
        var db = Services.Database.get_default ();
        var item = db.get_item_by_id (client.uid);
        assert_cmpstr (item.id, CompareOperator.EQ, client.uid);
        assert_true (item != Services.Store.instance ().get_item (client.uid));
        assert_cmpstr (item.calendar_data, CompareOperator.EQ, payload);
        assert_cmpstr (item.etag, CompareOperator.EQ, REPORT_ETAG);
        assert_cmpint (db.get_reminders_by_item_id (client.uid).size, CompareOperator.EQ, timers);
        return item;
    }

    private string report_calendar (AlarmReportClient client, string alarms) {
        return with_uid (calendar (alarms), client.uid);
    }

    private string report_alarm (string stamp, string description, string metadata = "") {
        return "BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:" + description + "\r\n" + metadata +
            "TRIGGER;VALUE=DATE-TIME:" + stamp + "\r\nEND:VALARM\r\n";
    }

    private int outgoing_alarm_count (string body) {
        var todo = ICal.Parser.parse_string (body).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        return (int) todo.count_components (ICal.ComponentKind.VALARM_COMPONENT);
    }

    private void test_report_fold_survives_outgoing_save () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-fold-survives-outgoing-save");
        // A relative alarm is already serialized: changing its fold here is a
        // byte-fidelity failure independent of dropping an absolute component.
        string alarm = "BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:Pa\r\n st\r\n" +
            "TRIGGER:-PT15M\r\nEND:VALARM\r\n";
        string payload = report_calendar (client, "DTSTART:20990102T120000Z\r\n" + alarm);
        client.receive (project, payload);
        string first = client.save (reload_report_item (client, payload, 0));
        string update = payload.replace ("SUMMARY:Task", "SUMMARY:Server update");
        client.receive (project, update);
        string second = client.save (reload_report_item (client, update, 0));
        assert_cmpint (outgoing_alarm_count (first), CompareOperator.EQ, 1);
        assert_cmpint (outgoing_alarm_count (second), CompareOperator.EQ, 1);
        Test.message ("REPORT insert and update retain exact decoded payload in SQLite; PUT fold: insert=%s; update=%s; unfolded insert=%s; unfolded update=%s",
            first.contains ("DESCRIPTION:Pa\r\n st\r\n").to_string (),
            second.contains ("DESCRIPTION:Pa\r\n st\r\n").to_string (),
            first.contains ("DESCRIPTION:Past\r\n").to_string (),
            second.contains ("DESCRIPTION:Past\r\n").to_string ());
        assert_true (first.contains ("DESCRIPTION:Pa\r\n st\r\n"));
        assert_true (second.contains ("DESCRIPTION:Pa\r\n st\r\n"));
    }

    private void test_report_duplicate_metadata_survives_outgoing_save () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-duplicate-metadata-survives-outgoing-save");
        string first = report_alarm ("20990102T100000Z", "First alarm", "X-SPLIT-META:first\r\n");
        string second = report_alarm ("20990102T100000Z", "Second alarm", "X-SPLIT-META:second\r\n");
        string payload = report_calendar (client, first + second);
        client.receive (project, payload);
        string body = client.save (reload_report_item (client, payload, 1));
        Test.message ("2 definitions in SQLite cache, 1 delivery row; outgoing components=%d; first metadata=%s; second metadata=%s",
            outgoing_alarm_count (body), body.contains ("X-SPLIT-META:first").to_string (),
            body.contains ("X-SPLIT-META:second").to_string ());
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 2);
        assert_true (body.contains (first));
        assert_true (body.contains (second));
        client.receive (project, body);
        string repeated = client.save (reload_alarm_rows (client, body, 1));
        assert_true (repeated.contains (first + second));
        assert_cmpint (outgoing_alarm_count (repeated), CompareOperator.EQ, 2);
    }

    private void test_report_past_alarm_survives_outgoing_save () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-past-alarm-survives-outgoing-save");
        string alarm = report_alarm ("20000102T100000Z", "Past alarm");
        string payload = report_calendar (client, alarm);
        client.receive (project, payload);
        string body = client.save (reload_report_item (client, payload, 0));
        Test.message ("Past alarm bytes in SQLite cache with 0 timers; outgoing components=%d", outgoing_alarm_count (body));
        assert_true (body.contains (alarm));
    }

    private void test_report_past_alarm_distinguishes_explicit_deletion () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-past-alarm-distinguishes-explicit-deletion");
        var store = Services.Store.instance ();
        var trigger = new GLib.DateTime.now_utc ().add_seconds (4);
        string payload = report_calendar (client, report_alarm (trigger.format ("%Y%m%dT%H%M%SZ"), "Alarm"));
        client.receive (project, payload);
        reload_report_item (client, payload, 1);
        store.get_item (client.uid).reminders[0].delete ();
        while (new GLib.DateTime.now_utc ().compare (trigger) <= 0) GLib.Thread.usleep (20 * 1000);
        var deleted = reload_report_item (client, payload, 0);
        string deleted_cache = deleted.extra_data;
        string deleted_body = client.save (deleted);

        // Start the alternate history with an empty task slot and the same wire
        // resource, now past. No prior deletion history is present in this import.
        store.delete_item (store.get_item (client.uid));
        assert_null (store.get_item (client.uid));
        client.receive (project, payload);
        var untouched = reload_report_item (client, payload, 0);
        string untouched_body = client.save (untouched);
        Test.message ("Same raw calendar_data and 0 timers; outgoing alarms: deleted=%d; imported past=%d; delete journal=%s",
            outgoing_alarm_count (deleted_body), outgoing_alarm_count (untouched_body),
            deleted_cache.contains ("alarm-changes").to_string ());
        assert_cmpint (outgoing_alarm_count (deleted_body), CompareOperator.EQ, 0);
        assert_cmpint (outgoing_alarm_count (untouched_body), CompareOperator.EQ, 1);
        assert_true (deleted_cache.contains ("alarm-changes"));
        assert_false (untouched.extra_data.contains ("alarm-changes"));
    }

    private Objects.Item reload_alarm_rows (AlarmReportClient client, string payload, int count) {
        var store = Services.Store.instance ();
        var db = Services.Database.get_default ();
        var saved = db.get_reminders_by_item_id (client.uid);
        var current = store.get_item (client.uid).reminders;
        assert_cmpint (current.size, CompareOperator.EQ, saved.size);
        // Evict the in-memory instances in this fixture only. Register the
        // SQLite instances through Store so its reminder index is invalidated.
        store.reminders.remove_all (current);
        foreach (var timer in saved) store.register_reminder (timer);
        return reload_report_item (client, payload, count);
    }

    private void test_report_folded_reschedule_survives_reload_and_two_saves () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-folded-reschedule");
        string alarm = "BEGIN:VALARM\r\nUID:folded-alarm\r\n" +
            "TRIG\r\n\tGER;X-KEEP=example;VALUE=DATE-\r\n TIME:20990102T\r\n 100000Z\r\n" +
            "ACTION:DISPLAY\r\nDESCRIPTION:Server message\r\nX-KEEP:20990102T100000Z\r\nEND:VALARM\r\n";
        string other = report_alarm ("20000102T070000Z", "Past", "X-KEEP:past\r\n");
        string payload = report_calendar (client, alarm + other);
        client.receive (project, payload);
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        var timer = item.reminders[0];
        item.content = "Unsaved draft";
        timer.due.date = "2099-01-02T13:00:00Z";
        store.update_reminder (timer);
        timer.due.date = "2099-01-02T14:00:00Z";
        store.update_reminder (timer);
        var reloaded = reload_alarm_rows (client, payload, 1);
        assert_cmpstr (reloaded.content, CompareOperator.EQ, "Task");
        assert_true (timer != reloaded.reminders[0]);
        assert_cmpstr (reloaded.reminders[0].datetime.to_utc ().format ("%T"), CompareOperator.EQ, "14:00:00");
        client.receive (project, payload);
        reloaded = reload_alarm_rows (client, payload, 1);
        string expected = alarm.replace (" 100000Z\r\n", " 140000Z\r\n") + other;
        for (int save = 0; save < 2; save++) {
            string body = client.save (reloaded);
            assert_true (body.contains (expected));
            assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 2);
            client.receive (project, body);
            assert_cmpint (store.get_item (client.uid).reminders.size, CompareOperator.EQ, 1);
            assert_cmpstr (store.get_item (client.uid).reminders[0].id, CompareOperator.EQ, timer.id);
            reloaded = reload_alarm_rows (client, body, 1);
        }
        assert_false (reloaded.extra_data.contains ("alarm-changes"));
    }

    private void test_report_pending_delete_survives_old_report () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-delete-replay");
        string alarm = report_alarm ("20990102T100000Z", "Delete me", "UID:tracked\r\n");
        string survivor = report_alarm ("20990102T150000Z", "Keep me", "UID:survivor\r\n");
        string payload = report_calendar (client, alarm + survivor);
        client.receive (project, payload);
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 2);
        foreach (var timer in item.reminders) {
            if (timer.datetime.to_utc ().get_hour () == 10) timer.delete ();
        }
        reload_alarm_rows (client, payload, 1);
        // Old server data may be read before a PUT has published the removal.
        // The server may reorder properties without changing the definition.
        string reordered = alarm.replace ("DESCRIPTION:Delete me\r\nUID:tracked\r\n",
            "UID:tracked\r\nDESCRIPTION:Delete me\r\n");
        assert_cmpstr (reordered, CompareOperator.NE, alarm);
        string replay = report_calendar (client, reordered + survivor);
        client.receive (project, replay);
        var reloaded = reload_alarm_rows (client, replay, 1);
        for (int save = 0; save < 2; save++) {
            string body = client.save (reloaded);
            assert_true (body.contains (survivor));
            assert_false (body.contains (alarm));
            assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 1);
            client.receive (project, body);
            reloaded = reload_alarm_rows (client, body, 1);
        }
        // The acknowledged prior delete must not affect a later fresh definition.
        string fresh = report_calendar (client, alarm.replace ("Delete me", "New definition") + survivor);
        client.receive (project, fresh);
        assert_true (client.save (reload_alarm_rows (client, fresh, 2)).contains ("DESCRIPTION:New definition"));
    }

    private void test_report_timer_cleanup_is_not_an_alarm_edit () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-cleanup");
        string alarm = report_alarm ("20990102T100000Z", "Keep its definition", "X-KEEP:yes\r\n");
        string payload = report_calendar (client, alarm);
        client.receive (project, payload);
        var item = Services.Store.instance ().get_item (client.uid);
        var timer = item.reminders[0];
        timer.fired_at = timer.datetime.to_string ();
        Services.Store.instance ().update_reminder (timer);
        assert_true (reload_alarm_rows (client, payload, 1).reminders[0].has_fired);
        var empty = ICal.Parser.parse_string (report_calendar (client, ""));
        item.sync_reminders_from_vtodo (empty.get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
        var reloaded = reload_alarm_rows (client, payload, 0);
        assert_false (reloaded.extra_data.contains ("alarm-changes"));
        assert_true (client.save (reloaded).contains (alarm));
        // A genuine removal by the server, unlike timer cleanup, removes the definition.
        string without_alarm = report_calendar (client, "");
        client.receive (project, without_alarm);
        assert_cmpint (outgoing_alarm_count (client.save (reload_alarm_rows (client, without_alarm, 0))), CompareOperator.EQ, 0);
    }

    private void test_report_ambiguous_timer_does_not_remove_duplicates () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-ambiguous-delete");
        string first = report_alarm ("20990102T100000Z", "One", "UID:one\r\n");
        string second = report_alarm ("20990102T100000Z", "Two", "UID:two\r\n");
        string payload = report_calendar (client, first + second);
        client.receive (project, payload);
        reload_report_item (client, payload, 1);
        Services.Store.instance ().get_item (client.uid).reminders[0].delete ();
        string body = client.save (reload_alarm_rows (client, payload, 0));
        assert_true (body.contains (first + second));
    }

    private void test_report_alarm_edit_rolls_back_if_task_write_fails () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-alarm-rollback");
        string payload = report_calendar (client, report_alarm ("20990102T100000Z", "Rollback"));
        client.receive (project, payload);
        var item = Services.Store.instance ().get_item (client.uid);
        string original = item.extra_data;
        Sqlite.Database db;
        assert_cmpint (Sqlite.Database.open (ScratchDatabase.path (), out db), CompareOperator.EQ, Sqlite.OK);
        assert_cmpint (db.exec ("CREATE TRIGGER reject_alarm_edit BEFORE UPDATE OF extra_data ON Items " +
            "WHEN OLD.id = 'report-alarm-rollback' BEGIN SELECT RAISE(IGNORE); END;"), CompareOperator.EQ, Sqlite.OK);
        var timer = item.reminders[0];
        timer.due.date = "2099-01-02T14:00:00Z";
        Services.Store.instance ().update_reminder (timer);
        assert_cmpstr (timer.datetime.to_utc ().format ("%T"), CompareOperator.EQ, "10:00:00");
        timer.delete ();
        assert_cmpint (db.exec ("DROP TRIGGER reject_alarm_edit"), CompareOperator.EQ, Sqlite.OK);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        assert_cmpstr (reload_alarm_rows (client, payload, 1).extra_data, CompareOperator.EQ, original);
    }

    private void test_report_delete_during_put_survives_acknowledgment () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-delete-during-put");
        string original = report_alarm ("20990102T100000Z", "Move then delete", "UID:tracked\r\n");
        string payload = report_calendar (client, original);
        client.receive (project, payload);
        var store = Services.Store.instance ();
        var db = Services.Database.get_default ();
        var item = store.get_item (client.uid);
        var timer = item.reminders[0];
        timer.due.date = "2099-01-02T14:00:00Z";
        store.update_reminder (timer);
        client.during_put = () => { timer.delete (); };
        string first = client.save (item);
        client.during_put = null;
        assert_true (first.contains (original.replace ("100000Z", "140000Z")));

        // Read back before the ordinary task-save callback could run.
        var reloaded = db.get_item_by_id (client.uid);
        assert_cmpint (db.get_reminders_by_item_id (client.uid).size, CompareOperator.EQ, 0);
        assert_cmpint (outgoing_alarm_count (client.save (item)), CompareOperator.EQ, 0);
        assert_cmpstr (reloaded.calendar_data, CompareOperator.EQ, first);
        assert_cmpint (outgoing_alarm_count (client.save (reloaded)), CompareOperator.EQ, 0);
    }

    private void test_report_owned_offset_moves_without_editing_legacy_alarm () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-owned-offset");
        string legacy = report_alarm ("20990102T100000Z", "UID-less server alarm");
        string payload = report_calendar (client, "DUE:20990102T120000Z\r\n" + legacy);
        client.receive (project, payload);
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        var offset = new Objects.Reminder () { id = "report-owned-offset-row", item_id = item.id,
            reminder_type = ReminderType.RELATIVE, mm_offset = 10 };
        store.insert_reminder (offset);
        string first = client.save (reload_alarm_rows (client, payload, 2));
        assert_true (first.contains ("UID:report-owned-offset-row\r\n"));
        assert_true (first.contains ("TRIGGER;VALUE=DATE-TIME:20990102T115000Z\r\n"));
        client.receive (project, first);
        var reloaded = reload_alarm_rows (client, first, 2);
        reloaded.due.date = "2099-01-03T12:00:00Z";
        string moved = client.save (reloaded);
        assert_true (moved.contains (legacy));
        assert_true (moved.contains ("TRIGGER;VALUE=DATE-TIME:20990103T115000Z\r\n"));
        assert_false (moved.contains ("20990102T115000Z"));
        client.receive (project, moved);
        store.get_reminder (offset.id).delete ();
        string final_body = client.save (reload_alarm_rows (client, moved, 1));
        assert_true (final_body.contains (legacy));
        assert_cmpint (outgoing_alarm_count (final_body), CompareOperator.EQ, 1);
    }

    private void test_clearing_due_removes_exported_offset () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-cleared-offset");
        string sibling = report_alarm ("20990102T090000Z", "Independent alarm", "X-KEEP:original\r\n");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n" + sibling));
        var item = Services.Store.instance ().get_item (client.uid);
        var offset = insert_report_offset (item);
        string first = client.save (item);
        var db = Services.Database.get_default ();
        assert_true (db.update_item (item));
        assert_cmpstr (db.get_item_by_id (item.id).calendar_data, CompareOperator.EQ, first);
        assert_true (first.contains ("UID:" + offset.id + "\r\n"));
        assert_true (first.contains ("TRIGGER;VALUE=DATE-TIME:20990102T115000Z\r\n"));
        assert_true (first.contains (sibling));
        assert_cmpint (outgoing_alarm_count (first), CompareOperator.EQ, 2);

        item.due.date = "";
        assert_null (offset.datetime);
        assert_true (db.update_item (item));
        string second = client.save (item);
        var todo = ICal.Parser.parse_string (second).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        assert_null (todo.get_first_property (ICal.PropertyKind.DUE_PROPERTY));
        assert_true (second.contains (sibling));
        Test.message ("Clear PUT alarm count: %d", outgoing_alarm_count (second));
        assert_false (second.contains ("20990102T115000Z"));
        assert_cmpint (outgoing_alarm_count (second), CompareOperator.EQ, 1);
    }

    private void test_offset_clear_preserves_same_instant_alarm () {
        var project = report_project ();
        var client = new AlarmReportClient ("offset-clear-same-instant");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n"));
        var item = Services.Store.instance ().get_item (client.uid);
        var offset = insert_report_offset (item);
        string first = client.save (item);
        string other = report_alarm ("20990102T115000Z", "Independent", "UID:foreign\r\nX-KEEP:original\r\n");
        client.receive (project, first.replace ("END:VTODO", other + "END:VTODO"));
        item.due.reset ();
        string body = client.save (item);
        assert_true (body.contains (other));
        assert_false (body.contains ("UID:" + offset.id + "\r\n"));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 1);
        client.receive (project, body);
        foreach (var row in item.reminders) {
            if (row.reminder_type == ReminderType.ABSOLUTE) {
                assert_cmpstr (row.datetime.to_utc ().format ("%T"), CompareOperator.EQ, "11:50:00");
                return;
            }
        }
        assert_not_reached ();
    }

    private void check_unknown_offset_clear_preserves_definition (string scenario) {
        var project = report_project ();
        var client = new AlarmReportClient ("offset-clear-" + scenario);
        const string DUE = "DUE:20990102T120000Z\r\n";
        client.receive (project, report_calendar (client, DUE));
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        var offset = insert_report_offset (item);
        string first = client.save (item);
        string uid = "UID:" + offset.id + "\r\n";
        assert_true (first.contains (uid));
        if (scenario == "missing-uid") client.receive (project, first.replace (uid, ""));
        if (scenario == "no-anchor") client.receive (project, first.replace (DUE, ""));
        if (scenario == "lost-row") store.remove_delivery_timer (offset);
        if (scenario.has_prefix ("foreign-task")) {
            // A detached cache's VTODO identity is not inferred from its alarm UID.
            var extra = Utils.JsonUtils.get_object (item.extra_data);
            extra.set_string_member ("calendar-data", first.replace ("UID:" + item.id + "\r\n", "UID:foreign-task\r\n"));
            var root = new Json.Node (Json.NodeType.OBJECT);
            root.set_object (extra);
            item.extra_data = Json.to_string (root, false);
        }
        item.due.date = scenario == "malformed-date" ? "not-a-date" : "";
        if (scenario == "foreign-task-delete") offset.delete ();
        assert_false (item.has_due);
        string body = client.save (item);
        assert_true (body.contains ("20990102T115000Z"));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 1);
    }

    private Objects.Reminder insert_report_offset (Objects.Item item) {
        var offset = new Objects.Reminder () { id = item.id + "-offset", item_id = item.id,
            reminder_type = ReminderType.RELATIVE, mm_offset = 10 };
        Services.Store.instance ().insert_reminder (offset);
        return offset;
    }

    private void test_clearing_due_preserves_server_edited_offset () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-modified-offset");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n"));
        var item = Services.Store.instance ().get_item (client.uid);
        var offset = insert_report_offset (item);
        string first = client.save (item);
        assert_true (first.contains ("UID:" + offset.id + "\r\n"));
        string changed = first.replace ("DESCRIPTION:Edited task\r\nEND:VALARM",
            "DESCRIPTION:Server message\r\nX-KEEP:server\r\nEND:VALARM");
        assert_cmpstr (changed, CompareOperator.NE, first);
        client.receive (project, changed);

        // The date picker removes the relative row as part of the clear, not
        // any independent alarm the server may now have at the same instant.
        item.due.reset ();
        offset.delete ();
        var db = Services.Database.get_default ();
        assert_true (db.update_item (item));
        string body = client.save (db.get_item_by_id (item.id));
        assert_false (body.contains ("DUE:"));
        assert_true (body.contains ("DESCRIPTION:Server message\r\nX-KEEP:server\r\n"));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 1);
    }

    private void check_pending_offset_clear_preserves_duplicate_uid (bool secondary_uid) {
        var project = report_project ();
        var client = new AlarmReportClient (secondary_uid ? "offset-secondary-uid-collision" : "offset-uid-collision");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n"));
        var item = Services.Store.instance ().get_item (client.uid);
        var offset = insert_report_offset (item);
        string first = client.save (item);
        item.due.reset ();
        offset.delete ();
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);

        string metadata = (secondary_uid ? "UID:other-id\r\n" : "") + "UID:" + offset.id + "\r\nX-KEEP:other\r\n";
        string collision = report_alarm ("20990102T115000Z", "Other definition", metadata);
        client.receive (project, first.replace ("END:VTODO", collision + "END:VTODO"));
        var db = Services.Database.get_default ();
        var reloaded = db.get_item_by_id (item.id);
        reloaded.due.reset ();
        string body = client.save (reloaded);
        assert_true (body.contains (collision));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 2);
    }

    private void check_offset_clear_during_first_put (bool echo_before_clear) {
        var project = report_project ();
        var client = new AlarmReportClient (echo_before_clear ? "report-offset-after-first-echo" : "report-offset-first-echo");
        string sibling = report_alarm ("20990102T090000Z", "Keep this");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n" + sibling));
        var item = Services.Store.instance ().get_item (client.uid);
        var offset = insert_report_offset (item);
        client.during_put = () => {
            if (echo_before_clear) client.receive (project, client.last_put, "\"first-echo\"");
            item.due.reset ();
            offset.delete ();
            if (echo_before_clear) assert_true (Services.Database.get_default ().update_item (item));
            else client.receive (project, client.last_put, "\"first-echo\"");
            assert_false (item.has_due);
            assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        };
        string first = client.save (item);
        client.during_put = null;
        assert_true (first.contains ("20990102T115000Z"));
        var reloaded = Services.Database.get_default ().get_item_by_id (item.id);
        assert_false (reloaded.has_due);
        assert_cmpstr (reloaded.etag, CompareOperator.EQ, "\"first-echo\"");
        string body = client.save (reloaded);
        assert_false (body.contains ("DUE:"));
        assert_false (body.contains ("20990102T115000Z"));
        assert_true (body.contains (sibling));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 1);
    }

    private enum OffsetReport {
        FIRST_EMISSION,
        FIRST_ANCHOR,
        FIRST_ANCHOR_DELETED,
        CREATED,
        CREATED_DELETED,
        CREATED_WRONG_HREF,
        CREATED_EDITED_ALARM,
        CREATED_DUPLICATE_UID,
        OLD,
        CHANGED_ANCHOR,
        CHANGED_ALARM
    }

    private void check_offset_clear_during_put (OffsetReport mode) {
        bool foreign_href = mode == OffsetReport.CREATED_WRONG_HREF;
        bool collision = mode == OffsetReport.CREATED_DUPLICATE_UID;
        bool changed_alarm = mode == OffsetReport.CHANGED_ALARM || mode == OffsetReport.CREATED_EDITED_ALARM;
        bool create = mode == OffsetReport.CREATED || mode == OffsetReport.CREATED_DELETED ||
            foreign_href || collision || mode == OffsetReport.CREATED_EDITED_ALARM;
        bool remove = mode == OffsetReport.FIRST_ANCHOR_DELETED || mode == OffsetReport.CREATED_DELETED ||
            foreign_href || collision || mode == OffsetReport.CREATED_EDITED_ALARM;
        bool first_anchor = mode == OffsetReport.FIRST_ANCHOR || remove || create;
        bool first_emission = first_anchor || mode == OffsetReport.FIRST_EMISSION;
        bool server_changed = mode == OffsetReport.CHANGED_ANCHOR || changed_alarm || foreign_href || collision;
        var project = report_project ();
        var client = new AlarmReportClient ("offset-echo-" + ((int) mode).to_string ());
        string due_line = "DUE:20990102T120000Z\r\n";
        string sibling = report_alarm ("20990102T090000Z", "Independent", "UID:sibling\r\nX-KEEP:yes\r\n");
        var store = Services.Store.instance ();
        if (create) {
            store.insert_item (new Objects.Item () { id = client.uid, project_id = project.id, content = "Local" });
            var independent = new Objects.Reminder () { id = client.uid + "-sibling", item_id = client.uid };
            independent.due.date = "2099-01-02T09:00:00Z";
            store.insert_reminder (independent);
        } else {
            client.receive (project, report_calendar (client, (first_anchor ? "" : due_line) + sibling));
        }
        var item = store.get_item (client.uid);
        var offset = insert_report_offset (item);
        var db = Services.Database.get_default ();
        if (first_anchor) {
            item.due.date = "2099-01-02T12:00:00Z";
            assert_true (db.update_item (item));
        }
        string previous = first_emission ? "" : client.save (item);
        if (!first_emission) {
            item.due.reset ();
            assert_true (db.update_item (item));
        }

        bool displayed = false;
        bool stored_during_put = false;
        string put_href = create ? client.uid + ".ics" : "task.ics";
        string report_href = foreign_href ? "other.ics" : put_href;
        client.during_put = () => {
            assert_cmpstr (client.last_put_url, CompareOperator.EQ, REPORT_URL + put_href);
            assert_true (client.last_put.contains ("20990102T115000Z") == first_emission);
            if (first_emission) {
                item.due.reset ();
                if (remove) offset.delete ();
                assert_true (db.update_item (item));
            }
            assert_null (offset.datetime);
            string echo = first_emission ? client.last_put : previous;
            if (mode == OffsetReport.CHANGED_ANCHOR) echo = echo.replace (due_line, "DUE:20990103T120000Z\r\n");
            if (changed_alarm) {
                echo = echo.replace ("UID:" + offset.id + "\r\n", "UID:" + offset.id + "\r\nX-KEEP:edited\r\n");
            }
            if (collision) {
                string other = report_alarm ("20990102T115000Z", "Collision", "UID:" + offset.id + "\r\n");
                echo = echo.replace ("END:VTODO", other + "END:VTODO");
            }
            client.receive (project, echo, "\"during-put\"", report_href);
            displayed = item.has_due;
            stored_during_put = db.get_item_by_id (item.id).has_due;
        };
        client.save (item, create);
        client.during_put = null;

        assert_true ((Services.Store.instance ().get_reminder (offset.id) == null) == remove);
        var saved = db.get_item_by_id (item.id);
        assert_cmpstr (saved.ical_url, CompareOperator.EQ, REPORT_URL + report_href);
        assert_cmpstr (saved.etag, CompareOperator.EQ, "\"during-put\"");
        string body = client.save (saved);
        Test.message ("REPORT due: Store=%s, SQLite=%s, after ACK=%s; next PUT due=%s, old alarm=%s",
            displayed.to_string (), stored_during_put.to_string (), saved.has_due.to_string (),
            body.contains ("DUE:").to_string (), body.contains ("20990102T115000Z").to_string ());
        assert_true (body.contains (create ? "20990102T090000Z" : sibling));
        assert_true (body.contains ("20990102T115000Z") == (changed_alarm || foreign_href || collision));
        if (changed_alarm) assert_true (body.contains ("X-KEEP:edited\r\n"));
        assert_true (body.contains ("DUE:") == server_changed);
        assert_true (displayed == server_changed);
        assert_true (stored_during_put == server_changed);
        assert_true (saved.has_due == server_changed);
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, collision ? 3 : server_changed ? 2 : 1);
    }

    private void test_offset_removal_does_not_follow_report_href () {
        var project = report_project ();
        var client = new AlarmReportClient ("offset-href-journal");
        string sibling = report_alarm ("20990102T090000Z", "Independent", "UID:sibling\r\nX-KEEP:yes\r\n");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n" + sibling));
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        var independent = item.reminders[0];
        var offset = insert_report_offset (item);
        string original = client.save (item);
        item.due.reset ();
        offset.delete ();
        independent.due.date = "2099-01-02T10:00:00Z";
        store.update_reminder (independent);

        // Same UID and definition at another href is not confirmation of MOVE.
        client.receive (project, original, "\"other\"", "other.ics");
        var saved = Services.Database.get_default ().get_item_by_id (item.id);
        assert_cmpstr (saved.ical_url, CompareOperator.EQ, REPORT_URL + "other.ics");
        string body = client.save (saved);
        assert_cmpstr (client.last_put_url, CompareOperator.EQ, REPORT_URL + "other.ics");
        assert_true (body.contains ("UID:" + offset.id + "\r\n"));
        assert_true (body.contains ("20990102T115000Z"));
        assert_true (body.contains (sibling.replace ("090000Z", "100000Z")));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 2);
    }

    private void test_first_offset_put_cannot_confirm_other_href () {
        var project = report_project ();
        var client = new AlarmReportClient ("offset-href-first-put");
        string original = report_calendar (client, "DUE:20990102T120000Z\r\n");
        client.receive (project, original);
        var item = Services.Store.instance ().get_item (client.uid);
        var offset = insert_report_offset (item);
        client.during_put = () => {
            assert_cmpstr (client.last_put_url, CompareOperator.EQ, REPORT_URL + "task.ics");
            client.receive (project, original, "\"other-1\"", "other.ics");
            client.receive (project, client.last_put, "\"other-2\"", "other.ics");
        };
        client.save (item);
        client.during_put = null;

        var saved = Services.Database.get_default ().get_item_by_id (item.id);
        assert_cmpstr (saved.ical_url, CompareOperator.EQ, REPORT_URL + "other.ics");
        saved.due.reset ();
        string body = client.save (saved);
        assert_cmpstr (client.last_put_url, CompareOperator.EQ, REPORT_URL + "other.ics");
        assert_true (body.contains ("UID:" + offset.id + "\r\n"));
        assert_true (body.contains ("20990102T115000Z"));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 1);
    }

    private void test_confirmed_caldav_move_preserves_owned_offset () {
        var project = report_project ();
        var client = new AlarmReportClient ("offset-through-move");
        string sibling = report_alarm ("20990102T090000Z", "Independent", "UID:sibling\r\nX-KEEP:yes\r\n");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n" + sibling));
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        var offset = insert_report_offset (item);
        string first = client.save (item);
        assert_true (first.contains ("UID:" + offset.id + "\r\n"));
        assert_true (first.contains ("20990102T115000Z"));

        var destination = new Objects.Project () { id = "alarm-move-target", source_id = project.source_id,
            backend_type = SourceType.CALDAV, calendar_url = "https://example.invalid/alarm-destination/" };
        store.insert_project (destination);
        HttpResponse? moved = null;
        client.move_item.begin (item, destination, (obj, res) => { moved = client.move_item.end (res); });
        while (moved == null) MainContext.default ().iteration (true);
        assert_true (moved.status && !moved.offline);
        assert_cmpint (client.move_count, CompareOperator.EQ, 1);
        assert_cmpstr (item.ical_url, CompareOperator.EQ, client.moved_url);
        item.project_id = destination.id;
        var db = Services.Database.get_default ();
        assert_true (db.update_item (item));

        var saved = db.get_item_by_id (item.id);
        saved.due.date = "2099-01-03T12:00:00Z";
        string retimed = client.save (saved);
        assert_false (retimed.contains ("20990102T115000Z"));
        assert_true (retimed.contains ("20990103T115000Z"));
        assert_true (retimed.contains (sibling));
        assert_true (db.update_item (saved));
        saved = db.get_item_by_id (item.id);
        saved.due.reset ();
        string cleared = client.save (saved);
        assert_false (cleared.contains ("DUE:"));
        assert_false (cleared.contains ("20990103T115000Z"));
        assert_true (cleared.contains (sibling));
        assert_cmpint (outgoing_alarm_count (cleared), CompareOperator.EQ, 1);
    }

    private void test_offset_clear_survives_offline_replay () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-offset-offline") { model_preconditions = true };
        string sibling = report_alarm ("20990102T090000Z", "Independent", "UID:sibling\r\nX-KEEP:yes\r\n");
        client.receive (project, report_calendar (client, "DUE:20990102T120000Z\r\n" + sibling));
        var item = Services.Store.instance ().get_item (client.uid);
        var db = Services.Database.get_default ();
        var offset = insert_report_offset (item);
        string first = client.save (item);
        assert_true (first.contains ("UID:" + offset.id + "\r\n"));

        // A caller may persist just the task date, leaving its relative row.
        item.due.reset ();
        assert_true (db.update_item (item));
        client.offline = true;
        assert_true (client.put (item).offline);
        assert_cmpstr (client.server_body, CompareOperator.EQ, first);
        assert_true (client.last_put.contains (sibling));
        assert_false (client.last_put.contains ("20990102T115000Z"));
        assert_cmpint (db.get_all_queue (project.source_id).size, CompareOperator.EQ, 1);

        var saved = db.get_item_by_id (item.id);
        assert_false (saved.has_due);
        assert_cmpstr (saved.calendar_data, CompareOperator.EQ, first);
        item.update_from_item (saved);
        item.defer_extra_data ();
        client.replay (project);
        assert_false (client.last_put.contains ("20990102T115000Z"));
        assert_cmpint (db.get_all_queue (project.source_id).size, CompareOperator.EQ, 1);
        client.offline = false;
        client.replay (project);
        assert_cmpint (db.get_all_queue (project.source_id).size, CompareOperator.EQ, 0);
        string replayed = client.server_body;
        assert_cmpstr (db.get_item_by_id (item.id).calendar_data, CompareOperator.EQ, replayed);
        assert_false (replayed.contains ("DUE:"));
        assert_false (replayed.contains ("20990102T115000Z"));
        assert_true (replayed.contains (sibling));

        client.receive (project, replayed, "\"resynced\"");
        assert_null (offset.datetime);
        var rows = db.get_reminders_by_item_id (item.id);
        assert_cmpint (rows.size, CompareOperator.EQ, 2);
        assert_cmpint (outgoing_alarm_count (client.save (db.get_item_by_id (item.id))), CompareOperator.EQ, 1);
        assert_true (client.last_put.contains (sibling));
    }

    private Objects.Reminder new_report_timer (AlarmReportClient client, string label = "new-timer") {
        var timer = new Objects.Reminder () { id = client.uid + "-" + label, item_id = client.uid };
        timer.due.date = "2099-01-02T10:00:00Z";
        return timer;
    }

    private void test_delete_survives_report_echo_before_put_ack () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-echo-before-ack");
        client.receive (project, report_calendar (client, report_alarm ("20990102T100000Z", "Move then delete")));
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        var timer = item.reminders[0];
        timer.due.date = "2099-01-02T14:00:00Z";
        store.update_reminder (timer);
        int echo_timers = -1;
        string? echo = null;
        client.during_put = () => {
            timer.delete ();
            echo = client.last_put.replace ("SUMMARY:Edited task", "SUMMARY:Newer report");
            client.receive (project, echo, "\"echo\"");
            echo_timers = item.reminders.size;
        };
        string sent = client.save (item);
        client.during_put = null;
        assert_true (sent.contains ("20990102T140000Z"));
        assert_cmpint (echo_timers, CompareOperator.EQ, 0);
        var db = Services.Database.get_default ();
        var reloaded = db.get_item_by_id (client.uid);
        assert_cmpstr (reloaded.calendar_data, CompareOperator.EQ, echo);
        assert_cmpstr (reloaded.etag, CompareOperator.EQ, "\"echo\"");
        assert_cmpstr (item.etag, CompareOperator.EQ, "\"echo\"");
        assert_cmpint (outgoing_alarm_count (client.save (reloaded)), CompareOperator.EQ, 0);
    }

    private void test_put_ack_does_not_replace_newer_report () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-newer-than-ack");
        client.receive (project, report_calendar (client, ""));
        var item = Services.Store.instance ().get_item (client.uid);
        string newer = report_calendar (client, report_alarm ("20990102T150000Z", "Server added"));
        client.during_put = () => { client.receive (project, newer, "\"newer\""); };
        client.save (item);
        client.during_put = null;
        assert_cmpstr (item.calendar_data, CompareOperator.EQ, newer);
        assert_cmpstr (item.etag, CompareOperator.EQ, "\"newer\"");
        var db = Services.Database.get_default ();
        assert_cmpstr (db.get_item_by_id (client.uid).etag, CompareOperator.EQ, "\"newer\"");
        assert_true (client.save (item).contains ("DESCRIPTION:Server added"));
    }

    private void test_put_waits_for_previous_upload () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-serialized-put");
        client.receive (project, report_calendar (client, ""));
        var item = Services.Store.instance ().get_item (client.uid);
        int during_first = -1;
        bool second_done = false;
        client.during_put = () => {
            client.during_put = null;
            client.add_item.begin (item, true, (obj, res) => {
                assert_true (client.add_item.end (res).status);
                second_done = true;
            });
            during_first = client.put_count;
        };
        client.save (item);
        assert_cmpint (during_first, CompareOperator.EQ, 1);
        while (!second_done) MainContext.default ().iteration (true);
        assert_cmpint (client.put_count, CompareOperator.EQ, 2);
    }

    private void check_waiting_detached_put_does_not_adopt_report_validator (bool complete) {
        var project = report_project ();
        var client = new AlarmReportClient (complete ? "stale-waiting-completion" : "stale-waiting-put");
        client.model_preconditions = true;
        string original = report_calendar (client, "").replace ("SUMMARY:Task",
            "SUMMARY:Edited task\r\nDESCRIPTION:Original description");
        string ETAG_A = "\"A\"", ETAG_B = "\"B\"";
        client.receive (project, original, ETAG_A);
        var db = Services.Database.get_default ();
        var owner = Services.Store.instance ().get_item (client.uid);
        var detached = db.get_item_by_id (client.uid);
        assert_true (detached != owner);
        assert_cmpstr (detached.etag, CompareOperator.EQ, ETAG_A);
        assert_cmpstr (detached.description, CompareOperator.EQ, "Original description");
        detached.checked = complete;
        if (!complete) detached.priority = 1;

        HttpResponse? first = null;
        HttpResponse? second = null;
        string newer = original.replace ("Original description", "New server description");
        client.during_put = () => {
            client.during_put = null;
            if (complete) {
                client.complete_item.begin (detached, false, (obj, res) => {
                    second = client.complete_item.end (res);
                });
            } else {
                client.add_item.begin (detached, true, (obj, res) => {
                    second = client.add_item.end (res);
                });
            }
            assert_cmpint (client.put_count, CompareOperator.EQ, 1);
            client.receive (project, newer, ETAG_B);
            assert_cmpstr (owner.etag, CompareOperator.EQ, ETAG_B);
            assert_cmpstr (db.get_item_by_id (client.uid).description, CompareOperator.EQ, "New server description");
        };
        client.add_item.begin (owner, true, (obj, res) => { first = client.add_item.end (res); });
        while (first == null || second == null) MainContext.default ().iteration (true);
        assert_true (first.status);
        Test.message ("writes=%d last If-Match=%s description from REPORT survived=%s",
            client.put_count, client.last_if_match, client.server_body.contains ("New server description").to_string ());
        assert_true (client.server_body.contains ("DESCRIPTION:New server description\r\n"));
        assert_cmpstr (client.server_body, CompareOperator.EQ, newer);
        assert_false (second.status);
        assert_cmpint (second.error_code, CompareOperator.EQ, 412);
        assert_cmpstr (detached.etag, CompareOperator.EQ, ETAG_A);
        assert_cmpstr (owner.etag, CompareOperator.EQ, ETAG_B);
        if (client.put_count > 1) assert_cmpstr (client.last_if_match, CompareOperator.EQ, ETAG_A);
    }

    private void test_waiting_detached_edit_does_not_adopt_report_validator () {
        check_waiting_detached_put_does_not_adopt_report_validator (false);
    }

    private void test_waiting_detached_completion_does_not_adopt_report_validator () {
        check_waiting_detached_put_does_not_adopt_report_validator (true);
    }

    private void test_detached_ack_does_not_adopt_report_validator () {
        var project = report_project ();
        var client = new AlarmReportClient ("stale-detached-ack");
        client.model_preconditions = true;
        string original = report_calendar (client, "").replace ("SUMMARY:Task",
            "SUMMARY:Edited task\r\nDESCRIPTION:Original description");
        string newer = original.replace ("Original description", "New server description");
        string etag_a = "\"A\"", etag_b = "\"B\"";
        client.receive (project, original, etag_a);
        var owner = Services.Store.instance ().get_item (client.uid);
        var detached = Services.Database.get_default ().get_item_by_id (client.uid);
        assert_true (owner != detached);
        client.during_put = () => { client.receive (project, newer, etag_b); };
        client.save (detached);
        client.during_put = null;
        assert_cmpstr (owner.etag, CompareOperator.EQ, etag_b);
        assert_cmpstr (detached.description, CompareOperator.EQ, "Original description");
        assert_cmpstr (detached.etag, CompareOperator.EQ, etag_a);
        assert_cmpstr (client.server_body, CompareOperator.EQ, newer);
    }

    private void test_failed_ack_cache_write_keeps_edit () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-ack-cache-failure");
        client.receive (project, report_calendar (client, report_alarm ("20990102T100000Z", "Pending removal")));
        var item = Services.Store.instance ().get_item (client.uid);
        item.reminders[0].delete ();
        string pending = item.extra_data;
        var storage = Services.Database.get_default ();
        var queued = new Objects.Queue () { uuid = "caldav_put-" + item.id, query = "caldav_put",
            object_id = item.id, source_id = project.source_id, args = "" };
        storage.insert_queue (queued);
        Sqlite.Database db;
        assert_cmpint (Sqlite.Database.open (ScratchDatabase.path (), out db), CompareOperator.EQ, Sqlite.OK);
        assert_cmpint (db.exec ("CREATE TRIGGER reject_alarm_ack BEFORE UPDATE OF extra_data ON Items " +
            "WHEN OLD.id = 'report-ack-cache-failure' BEGIN SELECT RAISE(IGNORE); END;"), CompareOperator.EQ, Sqlite.OK);
        Test.expect_message (null, LogLevelFlags.LEVEL_WARNING, "*acknowledged CalDAV alarm cache*");
        item.content = "Edited task";
        bool done = false;
        client.flush_pending.begin (project.source, (obj, res) => {
            client.flush_pending.end (res);
            done = true;
        });
        while (!done) MainContext.default ().iteration (true);
        Test.assert_expected_messages ();
        assert_cmpint (db.exec ("DROP TRIGGER reject_alarm_ack"), CompareOperator.EQ, Sqlite.OK);
        assert_cmpint (client.put_count, CompareOperator.EQ, 1);
        assert_cmpint (outgoing_alarm_count (client.last_put), CompareOperator.EQ, 0);
        assert_cmpstr (item.extra_data, CompareOperator.EQ, pending);
        assert_cmpstr (storage.get_item_by_id (item.id).extra_data, CompareOperator.EQ, pending);
        assert_true (storage.get_all_queue (project.source_id).any_match ((row) => row.uuid == queued.uuid));
        storage.remove_queue (queued.uuid);
    }

    private void check_first_emission_edit (bool remove) {
        var project = report_project ();
        var client = new AlarmReportClient (remove ? "first-emission-delete" : "first-emission-move");
        client.receive (project, report_calendar (client, ""));
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        var timer = new_report_timer (client);
        store.insert_reminder (timer);
        client.during_put = () => {
            if (remove) {
                timer.delete ();
                client.receive (project, client.last_put, "\"first-echo\"");
            } else {
                timer.due.date = "2099-01-02T14:00:00Z";
                store.update_reminder (timer);
            }
        };
        string first = client.save (item);
        client.during_put = null;
        assert_true (first.contains ("20990102T100000Z"));
        var reloaded = Services.Database.get_default ().get_item_by_id (item.id);
        string second = client.save (reloaded);
        assert_false (second.contains ("20990102T100000Z"));
        assert_cmpint (outgoing_alarm_count (second), CompareOperator.EQ, remove ? 0 : 1);
        if (!remove) assert_true (second.contains ("20990102T140000Z"));
        assert_true (first.contains ("UID:" + timer.id + "\r\n"));
    }

    private void test_first_emission_deleted_before_ack () { check_first_emission_edit (true); }
    private void test_first_emission_moved_before_ack () { check_first_emission_edit (false); }

    private class QuickAddReportItem : Objects.Item {
        private AlarmReportClient client;

        public QuickAddReportItem (AlarmReportClient client) {
            this.client = client;
        }

        protected override Services.CalDAV.CalDAVClient recurring_caldav_client () {
            return client;
        }
    }

    private void check_direct_insert_edit (bool remove) {
        var project = report_project ();
        var client = new AlarmReportClient (remove ? "quick-add-direct-delete" : "quick-add-direct-shift");
        var item = new QuickAddReportItem (client) { id = client.uid, project_id = project.id, content = "Task" };
        // The real picker hands Quick Add local times, not UTC wall times.
        item.due.date = new GLib.DateTime.utc (2099, 1, 2, 12, 0, 0).to_local ().to_string ();
        item.due.is_recurring = true;
        item.due.recurrency_type = RecurrencyType.EVERY_DAY;
        item.due.recurrency_interval = 1;
        var store = Services.Store.instance ();
        var db = Services.Database.get_default ();
        var timer = new_report_timer (client);
        timer.due.date = timer.datetime.to_local ().to_string ();
        // Quick Add attaches the row to delivery before the first upload and
        // only afterward inserts the item and persists the same row directly.
        store.register_reminder (timer);
        string sent = client.save (item, true);
        assert_true (sent.contains ("20990102T100000Z"));
        store.insert_item (item);
        assert_true (db.insert_reminder (timer));
        string body;
        if (remove) {
            timer.delete ();
            body = client.save (item);
        } else {
            bool done = false;
            item.update_next_recurrency.begin ((obj, res) => {
                assert_nonnull (item.update_next_recurrency.end (res));
                done = true;
            });
            while (!done) MainContext.default ().iteration (true);
            body = client.last_put;
        }
        assert_false (body.contains ("20990102T100000Z"));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, remove ? 0 : 1);
        if (!remove) assert_true (body.contains ("20990103T100000Z"));
    }

    private void test_quick_add_direct_delete_before_reload () { check_direct_insert_edit (true); }
    private void test_quick_add_direct_shift_before_reload () { check_direct_insert_edit (false); }

    private void test_report_reordered_parameters_keep_pending_delete () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-reordered-param-delete");
        string alarm = report_alarm ("20990102T100000Z", "Metadata").replace ("DESCRIPTION:",
            "DESCRIPTION;LANGUAGE=en;X-MODE=test:");
        string data = report_calendar (client, alarm);
        client.receive (project, data);
        Services.Store.instance ().get_item (client.uid).reminders[0].delete ();
        string newer = data.replace ("LANGUAGE=en;X-MODE=test", "X-MODE=test;LANGUAGE=en");
        client.receive (project, newer);
        var reloaded = reload_report_item (client, newer, 0);
        assert_cmpint (outgoing_alarm_count (client.save (reloaded)), CompareOperator.EQ, 0);
    }

    private void test_report_import_same_instant_does_not_restore_pending_delete () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-same-instant-while-delete-pending");
        string removed = report_alarm ("20990102T100000Z", "Remove A", "UID:server-A\r\n");
        string added = report_alarm ("20990102T100000Z", "Keep B", "UID:server-B\r\n");
        var db = Services.Database.get_default ();
        client.receive (project, report_calendar (client, removed));
        var item = Services.Store.instance ().get_item (client.uid);
        var original_timer = item.reminders[0];
        original_timer.delete ();
        assert_true (db.get_item_by_id (client.uid).extra_data.contains ("alarm-changes"));
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        string newer = report_calendar (client, removed + added);
        client.receive (project, newer);
        var reloaded = reload_report_item (client, newer, 1);
        var timers = db.get_reminders_by_item_id (client.uid);
        assert_cmpstr (timers[0].datetime.to_utc ().format ("%T"), CompareOperator.EQ, "10:00:00");
        assert_cmpstr (timers[0].id, CompareOperator.NE, original_timer.id);
        bool still_pending = reloaded.extra_data.contains ("alarm-changes");
        string body = client.save (reloaded);
        Test.message ("new timer persisted; A pending after REPORT=%s; outgoing alarms=%d",
            still_pending.to_string (), outgoing_alarm_count (body));
        assert_true (body.contains (added));
        assert_false (body.contains (removed));
        assert_true (still_pending);
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 1);
    }

    private void check_same_instant_alarm_delete (bool ambiguous) {
        var project = report_project ();
        var client = new AlarmReportClient (ambiguous ? "report-identical-duplicates" : "report-sequential-delete");
        client.model_preconditions = true;
        const string STAMP = "20990102T100000Z";
        string a = ambiguous ? report_alarm (STAMP, "Indistinguishable duplicate") :
            report_alarm (STAMP, "Remove A", "UID:server-A\r\n");
        string b = ambiguous ? a : report_alarm (STAMP, "Remove B", "UID:server-B\r\n");
        string payload = report_calendar (client, a + b);
        var db = Services.Database.get_default ();
        var store = Services.Store.instance ();
        string? deleted_a = null;
        if (!ambiguous) {
            client.receive (project, report_calendar (client, a), "\"initial\"");
            var first = store.get_item (client.uid);
            assert_cmpint (first.reminders.size, CompareOperator.EQ, 1);
            var timer = first.reminders[0];
            deleted_a = timer.id;
            timer.delete ();
            assert_cmpint (db.get_reminders_by_item_id (client.uid).size, CompareOperator.EQ, 0);
            assert_true (db.get_item_by_id (client.uid).extra_data.contains ("alarm-changes"));
        }

        client.receive (project, payload);
        reload_report_item (client, payload, 1);
        var owner = store.get_item (client.uid);
        assert_cmpint (owner.reminders.size, CompareOperator.EQ, 1);
        var visible = owner.reminders[0];
        assert_cmpstr (visible.datetime.to_utc ().format ("%Y%m%dT%H%M%SZ"), CompareOperator.EQ, STAMP);
        assert_cmpint (client.put_count, CompareOperator.EQ, 0);

        if (!ambiguous) assert_cmpstr (visible.id, CompareOperator.NE, deleted_a);
        string deleted = visible.id;
        visible.delete ();
        assert_cmpint (owner.reminders.size, CompareOperator.EQ, 0);
        var snapshot = reload_report_item (client, payload, 0);
        var extra = Utils.JsonUtils.get_object (snapshot.extra_data);
        var journal = extra.has_member ("alarm-changes") ? extra.get_object_member ("alarm-changes") : null;
        int pending = journal == null ? 0 : (int) journal.get_size ();
        bool a_pending = !ambiguous && journal != null && journal.has_member (deleted_a);
        bool visible_pending = journal != null && journal.has_member (deleted);
        string body = client.save (snapshot);
        assert_cmpint (client.put_count, CompareOperator.EQ, 1);
        assert_cmpstr (client.last_if_match, CompareOperator.EQ, REPORT_ETAG);
        assert_cmpstr (client.server_body, CompareOperator.EQ, body);
        client.receive (project, body, "\"saved\"");
        var reimport = db.get_item_by_id (client.uid);
        assert_cmpstr (reimport.etag, CompareOperator.EQ, "\"saved\"");
        assert_cmpstr (reimport.calendar_data, CompareOperator.EQ, body);
        assert_false (reimport.extra_data.contains ("alarm-changes"));
        var timers = db.get_reminders_by_item_id (client.uid);
        assert_cmpint (owner.reminders.size, CompareOperator.EQ, timers.size);
        Test.message ("pending=%d (A=%s last-deleted=%s); PUT alarms=%d; timers after reimport=%d",
            pending, a_pending.to_string (), visible_pending.to_string (), outgoing_alarm_count (body), timers.size);
        if (ambiguous) {
            assert_cmpint (pending, CompareOperator.EQ, 0);
            assert_true (body.contains (a + b));
            assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 2);
            assert_cmpint (timers.size, CompareOperator.EQ, 1);
            assert_cmpstr (timers[0].id, CompareOperator.NE, deleted);
            assert_cmpstr (timers[0].datetime.to_utc ().format ("%Y%m%dT%H%M%SZ"), CompareOperator.EQ, STAMP);
        } else {
            assert_true (a_pending);
            assert_false (body.contains (a));
            assert_cmpstr (body.contains (b) ? "B survived conditional PUT" : "B removed",
                CompareOperator.EQ, "B removed");
            assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 0);
            assert_cmpint (timers.size, CompareOperator.EQ, 0);
            assert_true (visible_pending);
            assert_cmpint (pending, CompareOperator.EQ, 2);
        }
    }

    private void test_report_sequential_same_instant_delete () {
        check_same_instant_alarm_delete (false);
    }

    private void test_report_identical_duplicates_survive_ambiguous_delete () {
        check_same_instant_alarm_delete (true);
    }

    private void test_report_delete_does_not_claim_coalesced_pending_move () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-delete-coalesced-move");
        string a = report_alarm ("20990102T100000Z", "Remove A");
        string b = report_alarm ("20990102T100000Z", "Unedited B");
        string moving = report_alarm ("20990102T110000Z", "Moving C", "UID:moving\r\n");
        client.receive (project, report_calendar (client, a + moving));
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        var timers = item.reminders;
        assert_cmpint (timers.size, CompareOperator.EQ, 2);
        foreach (var timer in timers) {
            if (timer.datetime.to_utc ().get_hour () == 10) timer.delete ();
        }
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        var moved_timer = item.reminders[0];
        moved_timer.due.date = "2099-01-02T10:00:00Z";
        store.update_reminder (moved_timer);
        store.remove_delivery_timer (moved_timer);

        string payload = report_calendar (client, a + b + moving);
        client.receive (project, payload);
        reload_report_item (client, payload, 1);
        // The freshly imported row represents B and the pending C move together.
        assert_cmpstr (item.reminders[0].id, CompareOperator.NE, moved_timer.id);
        item.reminders[0].delete ();
        string body = client.save (reload_report_item (client, payload, 0));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 2);
        assert_false (body.contains (a));
        assert_true (body.contains (b));
        assert_true (body.contains (moving.replace ("110000Z", "100000Z")));
    }

    private void test_report_delete_readd_restores_original_definition () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-delete-readd");
        string original = report_alarm ("20990102T100000Z", "Keep original", "UID:server-alarm\r\nX-KEEP:original\r\n");
        string payload = report_calendar (client, original);
        client.receive (project, payload);
        var store = Services.Store.instance ();
        var item = store.get_item (client.uid);
        item.reminders[0].delete ();
        assert_cmpint (outgoing_alarm_count (item.to_vtodo ()), CompareOperator.EQ, 0);
        var restored = new_report_timer (client);
        item.add_reminder_if_not_exists (restored, true);
        assert_false (reload_alarm_rows (client, payload, 1).extra_data.contains ("alarm-changes"));
        assert_true (item.to_vtodo ().contains (original));
        restored.due.date = "2099-01-02T14:00:00Z";
        store.update_reminder (restored);
        assert_true (client.save (item).contains (original.replace ("100000Z", "140000Z")));
    }

    private void test_adjacent_report_moves_preserve_definition_identity () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-adjacent-moves");
        string first = report_alarm ("20990102T100000Z", "One", "UID:one\r\nX-KEEP:first\r\n");
        string second = report_alarm ("20990102T110000Z", "Two", "UID:two\r\nX-KEEP:second\r\n");
        string payload = report_calendar (client, first + second);
        client.receive (project, payload);
        var store = Services.Store.instance ();
        foreach (var timer in store.get_item (client.uid).reminders) {
            timer.due.date = timer.datetime.add_hours (1).to_string ();
            store.update_reminder (timer);
        }
        string body = client.save (reload_alarm_rows (client, payload, 2));
        assert_true (body.contains (first.replace ("100000Z", "110000Z") + second.replace ("110000Z", "120000Z")));
        assert_cmpint (outgoing_alarm_count (body), CompareOperator.EQ, 2);
    }

    private void test_batch_report_reimport_reschedule_preserves_other_alarms () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-batch-reimport-move");
        string same_time = report_alarm ("20990102T100000Z", "Duplicate A", "UID:a\r\n") +
            report_alarm ("20990102T100000Z", "Duplicate B", "UID:b\r\n");
        string past = report_alarm ("20000102T100000Z", "Past", "UID:past\r\n");
        string relative = "BEGIN:VALARM\r\nTRIGGER:-PT15M\r\nACTION:DISPLAY\r\nDESCRIPTION:Relative\r\nEND:VALARM\r\n";
        string moving = report_alarm ("20990102T110000Z", "Moving", "UID:move\r\n").replace ("110000Z", "11\r\n\t0000Z");
        string payload = report_calendar (client, same_time + past + relative + moving);
        client.receive (project, payload);
        var store = Services.Store.instance ();
        var timer = store.get_item (client.uid).reminders[1];
        assert_cmpint (timer.datetime.to_utc ().get_hour (), CompareOperator.EQ, 11);
        timer.due.date = "2099-01-02T12:00:00Z";
        store.update_reminder (timer);
        string body = client.save (reload_alarm_rows (client, payload, 2));
        assert_true (body.contains (same_time + past + relative + moving.replace ("11\r\n", "12\r\n")));
        client.receive (project, body);
        assert_nonnull (store.get_reminder (timer.id));
        string twice = client.save (reload_alarm_rows (client, body, 2));
        assert_cmpint (outgoing_alarm_count (twice), CompareOperator.EQ, 5);
    }

    private void test_no_alarm_edit_journal_outside_caldav () {
        var project = report_project ();
        var client = new AlarmReportClient ("report-no-local-journal");
        string data = report_calendar (client, report_alarm ("20990102T100000Z", "not DAV"));
        client.receive (project, data);
        var item = Services.Store.instance ().get_item (client.uid);
        string url = project.calendar_url;
        project.calendar_url = url + "deck--board-1/";
        item.reminders[0].delete ();
        project.calendar_url = url;
        assert_false (item.extra_data.contains ("alarm-changes"));
        client.receive (project, data);
        project.source.source_type = SourceType.LOCAL;
        item.reminders[0].delete ();
        project.source.source_type = SourceType.CALDAV;
        assert_false (item.extra_data.contains ("alarm-changes"));
    }

    public void register_tests () {
        Test.add_func ("/core/caldav_roundtrip/delete_survives_report_echo_before_put_ack", test_delete_survives_report_echo_before_put_ack);
        Test.add_func ("/core/caldav_roundtrip/put_ack_does_not_replace_newer_report", test_put_ack_does_not_replace_newer_report);
        Test.add_func ("/core/caldav_roundtrip/put_waits_for_previous_upload", test_put_waits_for_previous_upload);
        Test.add_func ("/core/caldav_roundtrip/waiting_detached_edit_does_not_adopt_report_validator", test_waiting_detached_edit_does_not_adopt_report_validator);
        Test.add_func ("/core/caldav_roundtrip/waiting_detached_completion_does_not_adopt_report_validator", test_waiting_detached_completion_does_not_adopt_report_validator);
        Test.add_func ("/core/caldav_roundtrip/detached_ack_does_not_adopt_report_validator", test_detached_ack_does_not_adopt_report_validator);
        Test.add_func ("/core/caldav_roundtrip/failed_ack_cache_write_keeps_edit", test_failed_ack_cache_write_keeps_edit);
        Test.add_func ("/core/caldav_roundtrip/first_emission_deleted_before_ack", test_first_emission_deleted_before_ack);
        Test.add_func ("/core/caldav_roundtrip/first_emission_moved_before_ack", test_first_emission_moved_before_ack);
        Test.add_func ("/core/caldav_roundtrip/quick_add_direct_delete_before_reload", test_quick_add_direct_delete_before_reload);
        Test.add_func ("/core/caldav_roundtrip/quick_add_direct_shift_before_reload", test_quick_add_direct_shift_before_reload);
        Test.add_func ("/core/caldav_roundtrip/report_reordered_parameters_keep_pending_delete", test_report_reordered_parameters_keep_pending_delete);
        Test.add_func ("/core/caldav_roundtrip/report_import_same_instant_does_not_restore_pending_delete", test_report_import_same_instant_does_not_restore_pending_delete);
        Test.add_func ("/core/caldav_roundtrip/report_sequential_same_instant_delete", test_report_sequential_same_instant_delete);
        Test.add_func ("/core/caldav_roundtrip/report_identical_duplicates_survive_ambiguous_delete",
            test_report_identical_duplicates_survive_ambiguous_delete);
        Test.add_func ("/core/caldav_roundtrip/report_delete_does_not_claim_coalesced_pending_move",
            test_report_delete_does_not_claim_coalesced_pending_move);
        Test.add_func ("/core/caldav_roundtrip/report_delete_readd_restores_original_definition", test_report_delete_readd_restores_original_definition);
        Test.add_func ("/core/caldav_roundtrip/adjacent_report_moves_preserve_definition_identity", test_adjacent_report_moves_preserve_definition_identity);
        Test.add_func ("/core/caldav_roundtrip/batch_report_reimport_reschedule_preserves_other_alarms", test_batch_report_reimport_reschedule_preserves_other_alarms);
        Test.add_func ("/core/caldav_roundtrip/no_alarm_edit_journal_outside_caldav", test_no_alarm_edit_journal_outside_caldav);
        Test.add_func ("/core/caldav_roundtrip/report_owned_offset_moves_without_editing_legacy_alarm",
            test_report_owned_offset_moves_without_editing_legacy_alarm);
        Test.add_func ("/core/caldav_roundtrip/clearing_due_removes_exported_offset", test_clearing_due_removes_exported_offset);
        Test.add_func ("/core/caldav_roundtrip/clearing_due_preserves_server_edited_offset",
            test_clearing_due_preserves_server_edited_offset);
        Test.add_func ("/core/caldav_roundtrip/pending_offset_clear_preserves_duplicate_uid",
            () => { check_pending_offset_clear_preserves_duplicate_uid (false); });
        Test.add_func ("/core/caldav_roundtrip/pending_offset_clear_preserves_secondary_uid_collision",
            () => { check_pending_offset_clear_preserves_duplicate_uid (true); });
        Test.add_func ("/core/caldav_roundtrip/offset_clear_survives_first_put_echo", () => { check_offset_clear_during_first_put (false); });
        Test.add_func ("/core/caldav_roundtrip/offset_clear_after_first_put_echo", () => { check_offset_clear_during_first_put (true); });
        Test.add_func ("/core/caldav_roundtrip/retained_offset_clear_survives_first_put_echo",
            () => { check_offset_clear_during_put (OffsetReport.FIRST_EMISSION); });
        Test.add_func ("/core/caldav_roundtrip/retained_offset_clear_survives_first_anchor_echo",
            () => { check_offset_clear_during_put (OffsetReport.FIRST_ANCHOR); });
        Test.add_func ("/core/caldav_roundtrip/deleted_offset_clear_survives_first_anchor_echo",
            () => { check_offset_clear_during_put (OffsetReport.FIRST_ANCHOR_DELETED); });
        Test.add_func ("/core/caldav_roundtrip/retained_offset_clear_survives_creation_echo",
            () => { check_offset_clear_during_put (OffsetReport.CREATED); });
        Test.add_func ("/core/caldav_roundtrip/deleted_offset_clear_survives_creation_echo",
            () => { check_offset_clear_during_put (OffsetReport.CREATED_DELETED); });
        Test.add_func ("/core/caldav_roundtrip/creation_does_not_confirm_other_href_offset_removal",
            () => { check_offset_clear_during_put (OffsetReport.CREATED_WRONG_HREF); });
        Test.add_func ("/core/caldav_roundtrip/creation_echo_preserves_edited_offset_definition",
            () => { check_offset_clear_during_put (OffsetReport.CREATED_EDITED_ALARM); });
        Test.add_func ("/core/caldav_roundtrip/creation_echo_preserves_duplicate_offset_uid",
            () => { check_offset_clear_during_put (OffsetReport.CREATED_DUPLICATE_UID); });
        Test.add_func ("/core/caldav_roundtrip/retained_offset_clear_survives_old_report",
            () => { check_offset_clear_during_put (OffsetReport.OLD); });
        Test.add_func ("/core/caldav_roundtrip/retained_offset_clear_accepts_changed_anchor",
            () => { check_offset_clear_during_put (OffsetReport.CHANGED_ANCHOR); });
        Test.add_func ("/core/caldav_roundtrip/retained_offset_clear_accepts_changed_alarm",
            () => { check_offset_clear_during_put (OffsetReport.CHANGED_ALARM); });
        Test.add_func ("/core/caldav_roundtrip/confirmed_caldav_move_preserves_owned_offset",
            test_confirmed_caldav_move_preserves_owned_offset);
        Test.add_func ("/core/caldav_roundtrip/offset_removal_does_not_follow_report_href",
            test_offset_removal_does_not_follow_report_href);
        Test.add_func ("/core/caldav_roundtrip/first_offset_put_cannot_confirm_other_href",
            test_first_offset_put_cannot_confirm_other_href);
        Test.add_func ("/core/caldav_roundtrip/offset_clear_survives_offline_replay", test_offset_clear_survives_offline_replay);
        Test.add_func ("/core/caldav_roundtrip/offset_clear_preserves_same_instant_alarm", test_offset_clear_preserves_same_instant_alarm);
        Test.add_func ("/core/caldav_roundtrip/offset_clear_preserves_missing_uid",
            () => { check_unknown_offset_clear_preserves_definition ("missing-uid"); });
        Test.add_func ("/core/caldav_roundtrip/offset_clear_preserves_no_anchor",
            () => { check_unknown_offset_clear_preserves_definition ("no-anchor"); });
        Test.add_func ("/core/caldav_roundtrip/offset_clear_preserves_lost_row",
            () => { check_unknown_offset_clear_preserves_definition ("lost-row"); });
        Test.add_func ("/core/caldav_roundtrip/offset_clear_preserves_foreign_task",
            () => { check_unknown_offset_clear_preserves_definition ("foreign-task"); });
        Test.add_func ("/core/caldav_roundtrip/offset_delete_preserves_foreign_task",
            () => { check_unknown_offset_clear_preserves_definition ("foreign-task-delete"); });
        Test.add_func ("/core/caldav_roundtrip/offset_clear_preserves_malformed_date",
            () => { check_unknown_offset_clear_preserves_definition ("malformed-date"); });
        Test.add_func ("/core/caldav_roundtrip/report_delete_during_put_survives_acknowledgment",
            test_report_delete_during_put_survives_acknowledgment);
        Test.add_func ("/core/caldav_roundtrip/report_folded_reschedule_survives_reload_and_two_saves",
            test_report_folded_reschedule_survives_reload_and_two_saves);
        Test.add_func ("/core/caldav_roundtrip/report_pending_delete_survives_old_report",
            test_report_pending_delete_survives_old_report);
        Test.add_func ("/core/caldav_roundtrip/report_timer_cleanup_is_not_an_alarm_edit",
            test_report_timer_cleanup_is_not_an_alarm_edit);
        Test.add_func ("/core/caldav_roundtrip/report_ambiguous_timer_does_not_remove_duplicates",
            test_report_ambiguous_timer_does_not_remove_duplicates);
        Test.add_func ("/core/caldav_roundtrip/report_alarm_edit_rolls_back_if_task_write_fails",
            test_report_alarm_edit_rolls_back_if_task_write_fails);
        Test.add_func ("/core/caldav_roundtrip/report_fold_survives_outgoing_save", test_report_fold_survives_outgoing_save);
        Test.add_func ("/core/caldav_roundtrip/report_duplicate_metadata_survives_outgoing_save", test_report_duplicate_metadata_survives_outgoing_save);
        Test.add_func ("/core/caldav_roundtrip/report_past_alarm_survives_outgoing_save", test_report_past_alarm_survives_outgoing_save);
        Test.add_func ("/core/caldav_roundtrip/report_past_alarm_distinguishes_explicit_deletion", test_report_past_alarm_distinguishes_explicit_deletion);
        Test.add_func ("/core/caldav_roundtrip/deadline_display_days", test_deadline_display_days);
        Test.add_func ("/core/caldav_roundtrip/imported_standalone_midnight_picker", test_imported_standalone_midnight_picker);
        Test.add_func ("/core/caldav_roundtrip/alarm_sync_matches_the_instant", test_alarm_sync_matches_the_instant);
        Test.add_func ("/core/caldav_roundtrip/batch_imports_absolute_reminders", test_batch_imports_absolute_reminders);
        Test.add_func ("/core/caldav_roundtrip/reads_start_and_due_as_date_and_deadline",
            test_reads_start_and_due_as_date_and_deadline);
        Test.add_func ("/core/caldav_roundtrip/due_from_other_apps_stays_the_date", test_due_from_other_apps_stays_the_date);
        Test.add_func ("/core/caldav_roundtrip/only_start_is_the_date", test_only_start_is_the_date);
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
    }
}