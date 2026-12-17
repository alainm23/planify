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
            "BEGIN:VTODO\r\nUID:caldav-roundtrip\r\nDTSTAMP:20300101T000000Z\r\nSUMMARY:Task\r\n" + properties +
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

    private void assert_same_alarm_components (ICal.Component expected, ICal.Component actual) {
        var expected_alarm = expected.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        var actual_alarm = actual.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
        while (expected_alarm != null) {
            assert_nonnull (actual_alarm);
            assert_cmpstr (actual_alarm.as_ical_string (), CompareOperator.EQ, expected_alarm.as_ical_string ());
            expected_alarm = expected.get_next_component (ICal.ComponentKind.VALARM_COMPONENT);
            actual_alarm = actual.get_next_component (ICal.ComponentKind.VALARM_COMPONENT);
        }
        assert_null (actual_alarm);
    }

    private void assert_same_instant_alarms_survive_two_saves (bool relative_first, string uid) {
        string relative = "BEGIN:VALARM\r\nTRIGGER;RELATED=END:-PT15M\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Relative description\r\nX-RELATIVE-KEEP:one\r\nEND:VALARM\r\n";
        string absolute_one = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20301030T135001Z\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Absolute description one\r\nX-ABSOLUTE-KEEP:one\r\nEND:VALARM\r\n";
        string absolute_two = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20301030T135001Z\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Absolute description two\r\nX-ABSOLUTE-KEEP:two\r\nEND:VALARM\r\n";
        string alarms = relative_first ? relative + absolute_one + absolute_two : absolute_one + absolute_two + relative;
        string data = with_uid (calendar ("DUE:20301030T140501Z\r\n" + alarms), uid);
        var item = stored_item (data);
        var original = ICal.Parser.parse_string (data).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        item.sync_reminders_from_vtodo (original);

        var first = saved_calendar (item);
        assert_same_alarm_components (original, first.get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
        item.extra_data = Util.generate_extra_data (item.ical_url, "", first.as_ical_string ());
        item.sync_reminders_from_vtodo (first.get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
        var second = saved_calendar (item);
        assert_same_alarm_components (original, second.get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
    }

    private void test_same_instant_relative_then_absolute_alarms_survive_two_saves () {
        assert_same_instant_alarms_survive_two_saves (true, "pristine-relative-first");
    }

    private void test_same_instant_absolute_then_relative_alarms_survive_two_saves () {
        assert_same_instant_alarms_survive_two_saves (false, "pristine-absolute-first");
    }

    private void test_deleting_imported_absolute_preserves_other_server_alarms () {
        string relative = "BEGIN:VALARM\r\nTRIGGER;RELATED=END:-PT10M\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Keep relative\r\nX-RELATIVE-KEEP:yes\r\nEND:VALARM\r\n";
        string keep_absolute = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20301030T130501Z\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Keep absolute\r\nX-KEEP-ABSOLUTE:yes\r\nEND:VALARM\r\n";
        string delete_absolute = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20301030T120501Z\r\nACTION:DISPLAY\r\n" +
            "DESCRIPTION:Delete absolute\r\nX-DELETE-ABSOLUTE:yes\r\nEND:VALARM\r\n";
        string data = with_uid (calendar ("DUE:20301030T140501Z\r\n" + relative + keep_absolute + delete_absolute),
            "pristine-explicit-delete");
        var item = stored_item (data);
        var original = ICal.Parser.parse_string (data).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        item.sync_reminders_from_vtodo (original);

        Objects.Reminder ? target = null;
        foreach (var reminder in item.reminders) {
            var datetime = reminder.datetime;
            if (datetime != null && datetime.to_utc ().format ("%Y%m%dT%H%M%SZ") == "20301030T120501Z") {
                target = reminder;
                break;
            }
        }
        assert_nonnull (target);
        Services.Store.instance ().delete_reminder (target);

        var expected_data = calendar ("DUE:20301030T140501Z\r\n" + relative + keep_absolute);
        var expected = ICal.Parser.parse_string (expected_data).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var first = saved_calendar (item);
        assert_same_alarm_components (expected, first.get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
        item.extra_data = Util.generate_extra_data (item.ical_url, "", first.as_ical_string ());
        item.sync_reminders_from_vtodo (first.get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
        var second = saved_calendar (item);
        assert_same_alarm_components (expected, second.get_first_component (ICal.ComponentKind.VTODO_COMPONENT));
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

    private const string DISPLAY = "BEGIN:VALARM\r\nUID:display-id\r\nTRIGGER;VALUE=DATE-TIME:20991030T130501Z\r\n" +
        "ACTION:DISPLAY\r\nDESCRIPTION:Server message\r\nX-KEEP:original\r\nEND:VALARM\r\n";

    private void test_alarms_without_timers () {
        string past = DISPLAY.replace ("2099", "2000").replace ("display-id", "past-id");
        string audio = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20991030T120501Z\r\n" +
            "ACTION:AUDIO\r\nATTACH:https://example.invalid/sound\r\nEND:VALARM\r\n";
        string blank = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20991030T110501Z\r\n" +
            "ACTION:DISPLAY\r\nDESCRIPTION:\r\nEND:VALARM\r\n";
        string floating = audio.replace ("120501Z", "090501");
        string alarms = past + audio + blank + floating + DISPLAY;
        var item = stored_item (with_uid (calendar (alarms), "without-timers"));
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        item.content = "Renamed";
        var first = item.to_vtodo ();
        assert_true (first.contains (alarms));
        item.update_from_vtodo (first, item.ical_url);
        item.description = "Another edit";
        var second = item.to_vtodo ();
        assert_true (second.contains (alarms));
        assert_cmpint (second.split ("BEGIN:VALARM").length, CompareOperator.EQ, 6);
    }

    private void test_move_absolute () {
        var data = with_uid (calendar (DISPLAY), "move-absolute");
        var item = stored_item (data);
        item.update_from_vtodo (data, "https://example.invalid/task.ics");
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        var timer = item.reminders[0];
        var store = Services.Store.instance ();
        timer.due.date = "2099-10-30T12:05:01Z";
        store.update_reminder (timer);
        timer.due.date = "2099-10-30T11:05:01Z";
        store.update_reminder (timer);
        var moved = item.to_vtodo ();
        assert_true (moved.contains (DISPLAY.replace ("130501Z", "110501Z")));
        assert_cmpint (moved.split ("BEGIN:VALARM").length, CompareOperator.EQ, 2);
        store.delete_reminder (timer);
        assert_false (item.to_vtodo ().contains ("BEGIN:VALARM"));
    }

    private void test_native_offset () {
        var store = Services.Store.instance ();
        var item = stored_item (with_uid (calendar ("DUE:20991030T140501Z\r\n" + DISPLAY), "native-offset"));
        var row = new Objects.Reminder () {
            id = "offset-id", item_id = item.id, reminder_type = ReminderType.RELATIVE, mm_offset = 10
        };
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        store.insert_reminder (row);
        var first = item.to_vtodo ();
        assert_true (first.contains ("TRIGGER;VALUE=DATE-TIME:20991030T135501Z"));
        item.update_from_vtodo (first, "https://example.invalid/task.ics");
        item.due.date = item.due.datetime.add_days (1).to_string ();
        var moved = item.to_vtodo ();
        assert_false (moved.contains ("20991030T135501Z"));
        assert_true (moved.contains ("TRIGGER;VALUE=DATE-TIME:20991031T135501Z"));
        assert_true (moved.contains (DISPLAY));
        item.update_from_vtodo (moved, "https://example.invalid/task.ics");
        store.delete_reminder (row);
        var saved = item.to_vtodo ();
        assert_true (saved.contains (DISPLAY));
        assert_cmpint (saved.split ("BEGIN:VALARM").length, CompareOperator.EQ, 2);
    }

    private void test_stored_offset () {
        // Older versions upload a native offset as a plain absolute DISPLAY.
        string alarm = "BEGIN:VALARM\r\nTRIGGER;VALUE=DATE-TIME:20991030T140501Z\r\n" +
            "ACTION:DISPLAY\r\nDESCRIPTION:Task\r\nEND:VALARM\r\n";
        string data = calendar ("DUE:20991030T140501Z\r\n" + alarm + DISPLAY);
        var item = stored_item (with_uid (data, "stored-offset"));
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        Services.Store.instance ().insert_reminder (new Objects.Reminder () {
            id = "stored-offset-id", item_id = item.id, reminder_type = ReminderType.RELATIVE, mm_offset = 0
        });
        item.due.date = item.due.datetime.add_days (1).to_string ();
        var saved = item.to_vtodo ();
        assert_false (saved.contains (alarm));
        assert_true (saved.contains ("TRIGGER;VALUE=DATE-TIME:20991031T140501Z"));
        assert_true (saved.contains (DISPLAY));

        item.update_from_vtodo (saved, "https://example.invalid/task.ics");
        item.due.date = item.due.datetime.add_days (1).to_string ();
        var again = item.to_vtodo ();
        assert_false (again.contains ("20991031T140501Z"));
        assert_true (again.contains ("TRIGGER;VALUE=DATE-TIME:20991101T140501Z"));

        // A server can reorder properties without changing the definition.
        string reordered = "BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:Task\r\n" +
            "TRIGGER;VALUE=DATE-TIME:20991030T140501Z\r\nEND:VALARM\r\n";
        var normalized = stored_item (with_uid (data.replace (alarm, reordered), "normalized-offset"));
        Services.Store.instance ().insert_reminder (new Objects.Reminder () {
            id = "normalized-offset-id", item_id = normalized.id, reminder_type = ReminderType.RELATIVE, mm_offset = 0
        });
        normalized.due.date = normalized.due.datetime.add_days (1).to_string ();
        assert_false (normalized.to_vtodo ().contains (reordered));

        var imported = stored_item (with_uid (data, "imported-absolute"));
        imported.due.date = imported.due.datetime.add_days (1).to_string ();
        assert_true (imported.to_vtodo ().contains (alarm + DISPLAY));
    }

    private void test_adjacent_moves () {
        string next = DISPLAY.replace ("display-id", "second-id").replace ("130501Z", "140501Z");
        string data = with_uid (calendar (DISPLAY + next), "adjacent-moves");
        var item = stored_item (data);
        item.update_from_vtodo (data, "https://example.invalid/task.ics");
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 2);
        var rows = item.reminders;
        foreach (var row in rows) {
            row.due.date = row.datetime.add_hours (1).to_string ();
            Services.Store.instance ().update_reminder (row);
        }
        var saved = item.to_vtodo ();
        assert_true (saved.contains (DISPLAY.replace ("130501Z", "140501Z")));
        assert_true (saved.contains (next.replace ("140501Z", "150501Z")));
        assert_cmpint (saved.split ("BEGIN:VALARM").length, CompareOperator.EQ, 3);
    }

    private void test_consumed_or_ambiguous () {
        var store = Services.Store.instance ();
        string data = with_uid (calendar (DISPLAY), "consumed-alarm");
        var item = stored_item (data);
        item.update_from_vtodo (data, "https://example.invalid/task.ics");
        var timer = item.reminders[0];
        timer.fired_at = timer.datetime.to_string ();
        store.update_reminder (timer);
        store.delete_reminder (timer, false);
        assert_true (item.to_vtodo ().contains (DISPLAY));

        string both = DISPLAY + DISPLAY.replace ("display-id", "second-id");
        data = with_uid (calendar (both), "ambiguous-alarm");
        item = stored_item (data);
        item.update_from_vtodo (data, "https://example.invalid/task.ics");
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        store.delete_reminder (item.reminders[0]);
        assert_true (item.to_vtodo ().contains (both));
    }

    private void test_restore_before_save () {
        var store = Services.Store.instance ();
        var data = with_uid (calendar (DISPLAY), "restore-before-save");
        var item = stored_item (data);
        item.update_from_vtodo (data, "https://example.invalid/task.ics");
        store.delete_reminder (item.reminders[0]);
        assert_false (item.to_vtodo ().contains ("BEGIN:VALARM"));
        var restored = new Objects.Reminder () { id = "restored", item_id = item.id };
        restored.due.date = "2099-10-30T13:05:01Z";
        store.insert_reminder (restored);
        assert_true (item.to_vtodo ().contains (DISPLAY));
        restored.due.date = "2099-10-30T11:05:01Z";
        store.update_reminder (restored);
        assert_true (item.to_vtodo ().contains (DISPLAY.replace ("130501Z", "110501Z")));
    }

    // Item.reminders reads from Store. Replace those rows with SQLite's
    // copies as well as reading a fresh item, without first saving the task.
    private Objects.Item reload_task (Objects.Item item) {
        var db = Services.Database.get_default ();
        var store = Services.Store.instance ();
        store.reminders.remove_all (item.reminders);
        store.reminders.add_all (db.get_reminders_by_item_id (item.id));
        return db.get_item_by_id (item.id);
    }

    private void check_pending_alarm (string uid, bool remove) {
        var store = Services.Store.instance ();
        string data = with_uid (calendar (DISPLAY), uid);
        var item = stored_item (data);
        item.update_from_vtodo (data, item.ical_url);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        var timer = item.reminders[0];
        item.content = "Unsaved draft";
        if (remove) {
            store.delete_reminder (timer);
        } else {
            timer.due.date = "2099-10-30T12:05:01Z";
            store.update_reminder (timer);
        }

        var reloaded = reload_task (item);
        assert_cmpstr (reloaded.content, CompareOperator.EQ, "Task");
        assert_cmpstr (reloaded.calendar_data, CompareOperator.EQ, data);
        assert_cmpint (reloaded.reminders.size, CompareOperator.EQ, remove ? 0 : 1);
        if (!remove) {
            assert_true (timer != reloaded.reminders[0]);
            assert_cmpstr (reloaded.reminders[0].datetime.to_utc ().format ("%T"), CompareOperator.EQ, "12:05:01");
        }
        string body = reloaded.to_vtodo ();
        assert_false (body.contains ("20991030T130501Z"));
        assert_cmpint (body.split ("BEGIN:VALARM").length, CompareOperator.EQ, remove ? 1 : 2);
        if (!remove) assert_true (body.contains (DISPLAY.replace ("130501Z", "120501Z")));

        // A fresh representation may reuse the original instant. Once saved,
        // the old request must no longer affect that new alarm.
        string fresh = data.replace ("Server message", "New message");
        item.update_from_vtodo (fresh, item.ical_url);
        item.extra_data = Util.generate_extra_data (item.ical_url, "\"fresh\"", fresh);
        store.update_item (item);
        reloaded = reload_task (item);
        assert_cmpstr (reloaded.etag, CompareOperator.EQ, "\"fresh\"");
        assert_false (reloaded.extra_data.contains ("alarm-changes"));
        assert_true (reloaded.to_vtodo ().contains (DISPLAY.replace ("Server message", "New message")));
    }

    private void test_reload_deleted_alarm () {
        check_pending_alarm ("reload-deleted-alarm", true);
    }

    private void test_reload_rescheduled_alarm () {
        check_pending_alarm ("reload-rescheduled-alarm", false);
    }

    private void test_alarm_edit_rollback () {
        string data = with_uid (calendar (DISPLAY), "alarm-rollback");
        var item = stored_item (data);
        item.update_from_vtodo (data, item.ical_url);
        string original = item.extra_data;
        Sqlite.Database db;
        assert_cmpint (Sqlite.Database.open (ScratchDatabase.path (), out db), CompareOperator.EQ, Sqlite.OK);
        assert_cmpint (db.exec ("CREATE TRIGGER reject_alarm BEFORE UPDATE OF extra_data ON Items " +
            "WHEN OLD.id = 'alarm-rollback' BEGIN SELECT RAISE(IGNORE); END;"), CompareOperator.EQ, Sqlite.OK);
        Services.Store.instance ().delete_reminder (item.reminders[0]);
        assert_cmpint (db.exec ("DROP TRIGGER reject_alarm;"), CompareOperator.EQ, Sqlite.OK);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        assert_cmpstr (item.extra_data, CompareOperator.EQ, original);
        assert_true (item.to_vtodo ().contains (DISPLAY));
        assert_cmpint (reload_task (item).reminders.size, CompareOperator.EQ, 1);
    }

    private void test_timer_cleanup_is_not_an_edit () {
        string data = with_uid (calendar (DISPLAY), "timer-cleanup");
        var item = stored_item (data);
        item.update_from_vtodo (data, item.ical_url);
        var store = Services.Store.instance ();
        string original = item.extra_data;
        var timer = item.reminders[0];
        timer.fired_at = timer.datetime.to_string ();
        store.update_reminder (timer);
        store.delete_reminder (timer, false);
        var reloaded = reload_task (item);
        assert_cmpint (reloaded.reminders.size, CompareOperator.EQ, 0);
        assert_cmpstr (reloaded.extra_data, CompareOperator.EQ, original);
        assert_true (reloaded.to_vtodo ().contains (DISPLAY));

        item.update_from_vtodo (data, item.ical_url);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        item.update_from_vtodo (data.replace (DISPLAY, ""), item.ical_url);
        reloaded = reload_task (item);
        assert_cmpint (reloaded.reminders.size, CompareOperator.EQ, 0);
        assert_cmpstr (reloaded.extra_data, CompareOperator.EQ, original);
        assert_false (item.extra_data.contains ("alarm-changes"));
    }

    private void test_folded_alarm_delimiters () {
        string first = DISPLAY.replace ("BEGIN:VALARM", "BEGI\r\n N:VAL\r\n\tARM");
        string second = DISPLAY.replace ("display-id", "second-id").replace ("END:VALARM", "END:VAL\r\n ARM");
        string alarms = first + second;
        string data = with_uid (calendar (alarms), "folded-alarms");
        var item = stored_item (data);
        item.update_from_vtodo (data, item.ical_url);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        item.content = "Renamed";
        var saved = item.to_vtodo ();
        assert_true (saved.contains (first));
        assert_true (saved.contains (second));
        item.update_from_vtodo (saved, item.ical_url);
        var again = item.to_vtodo ();
        assert_true (again.contains (alarms));
        assert_cmpint (again.split ("TRIGGER;").length, CompareOperator.EQ, 3);
    }

    private const string OTHER_ALARM = "BEGIN:VALARM\r\nTRIGGER:-PT15M\r\nACTION:DISPLAY\r\n" +
        "DESCRIPTION:Keep 20991030T\r\n 130501Z\r\nEND:VALARM\r\n";

    private void assert_folded_move (Objects.Item item, string expected, string stamp) {
        for (int save = 0; save < 2; save++) {
            string body = item.to_vtodo ();
            var todo = ICal.Parser.parse_string (body).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
            assert_cmpint (todo.count_components (ICal.ComponentKind.VALARM_COMPONENT), CompareOperator.EQ, 2);
            var alarm = todo.get_first_component (ICal.ComponentKind.VALARM_COMPONENT);
            var trigger = alarm.get_first_property (ICal.PropertyKind.TRIGGER_PROPERTY);
            assert_cmpstr (trigger.get_value_as_string (), CompareOperator.EQ, stamp);
            assert_true (body.contains (expected + OTHER_ALARM));
            item.update_from_vtodo (body, item.ical_url);
        }
    }

    private void test_folded_absolute_move () {
        string prefix = "BEGIN:VALARM\r\nUID:folded-id\r\nTRIGGER;VALUE=DATE-TIME:20991030T\r\n ";
        string suffix = "\r\nACTION:DISPLAY\r\nDESCRIPTION:Server message\r\nX-KEEP:20991030T\r\n 130501Z\r\nEND:VALARM\r\n";
        string data = with_uid (calendar (prefix + "130501Z" + suffix + OTHER_ALARM), "folded-move");
        var item = stored_item (data);
        item.update_from_vtodo (data, item.ical_url);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        var row = item.reminders[0];
        row.due.date = "2099-10-30T12:05:01Z";
        Services.Store.instance ().update_reminder (row);
        assert_folded_move (item, prefix + "120501Z" + suffix, "20991030T120501Z");
    }

    private void test_folded_offset_move () {
        string prefix = "BEGIN:VAL\r\n ARM\r\nUID:folded-offset-id\r\nTRIG\r\n\tGER;X-KEEP=orig\r\n inal;VALUE=DATE-\r\n TIME:209910\r\n\t";
        string suffix = "T13\r\n 0501Z\r\nACTION:DISPLAY\r\nDESCRIPTION:Server message\r\nX-KEEP:20991030T130501Z\r\nEND:VALARM\r\n";
        string data = with_uid (calendar ("DUE:20991030T131501Z\r\n" + prefix + "30" + suffix + OTHER_ALARM), "folded-offset");
        var item = stored_item (data);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        Services.Store.instance ().insert_reminder (new Objects.Reminder () {
            id = "folded-offset-id", item_id = item.id, reminder_type = ReminderType.RELATIVE, mm_offset = 10
        });
        item.update_from_vtodo (data, item.ical_url);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        item.due.date = item.due.datetime.add_days (1).to_string ();
        assert_folded_move (item, prefix + "31" + suffix, "20991031T130501Z");
    }

    private void test_folded_legacy_offset_move () {
        string begin = "BEGIN:VAL\r\n\tARM\r\n";
        string trigger = "TRIG\r\n GER;VALUE=DATE-TIME:209910";
        string suffix = "T\r\n\t130501Z\r\nACTION:DISPLAY\r\nDESCRIPTION:Task\r\nEND:VALARM\r\n";
        var item = stored_item (with_uid (calendar ("DUE:20991030T130501Z\r\n" + begin + trigger + "30" + suffix + OTHER_ALARM),
            "folded-legacy"));
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 0);
        Services.Store.instance ().insert_reminder (new Objects.Reminder () {
            id = "legacy-id", item_id = item.id, reminder_type = ReminderType.RELATIVE, mm_offset = 0
        });
        item.due.date = item.due.datetime.add_days (1).to_string ();
        assert_folded_move (item, begin + "UID:legacy-id\r\n" + trigger + "31" + suffix, "20991031T130501Z");
    }

    private void test_batch_save_and_reschedule () {
        ScratchDatabase.open ();
        var store = Services.Store.instance ();
        var project = new Objects.Project ();
        project.id = "batch-save-project";
        project.backend_type = SourceType.CALDAV;
        store.insert_project (project);

        // The two definitions at the same instant share a delivery timer.
        string same_time = DISPLAY + DISPLAY.replace ("display-id", "second-id").replace ("original", "second");
        string past = DISPLAY.replace ("display-id", "past-id").replace ("2099", "2000");
        string keep = same_time + past + OTHER_ALARM;
        string move = DISPLAY.replace ("display-id", "move-id").replace ("130501Z", "14\r\n\t0501Z");
        string due = "DUE:20991030T150501Z\r\n";
        string data = with_uid (calendar (due + keep + move), "batch-save-task");
        var item = new Objects.Item.from_vtodo (data, "https://example.invalid/batch.ics", project.id);
        var batch = new Gee.ArrayList<Objects.Item> ();
        batch.add (item);
        project.add_items_batched (batch);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 2);
        item.content = "Renamed";
        assert_true (item.to_vtodo ().contains (keep + move));

        string? moved_id = null;
        foreach (var timer in item.reminders) {
            if (timer.datetime.to_utc ().format ("%T") == "14:05:01") {
                moved_id = timer.id;
                // Store the new instant with a different offset than the imported time.
                timer.due.date = timer.datetime.get_utc_offset () == 0 ?
                    "2099-10-30T13:05:01+01:00" : "2099-10-30T12:05:01Z";
                store.update_reminder (timer);
                break;
            }
        }
        assert_nonnull (moved_id);
        var reloaded = reload_task (item);
        string expected = keep + move.replace ("14\r\n", "12\r\n");
        for (int save = 0; save < 2; save++) {
            string body = reloaded.to_vtodo ();
            assert_true (body.contains (due));
            assert_true (body.contains (expected));
            assert_cmpint (body.split ("BEGIN:VALARM").length, CompareOperator.EQ, 6);
            reloaded.update_from_vtodo (body, reloaded.ical_url);
            assert_cmpint (reloaded.reminders.size, CompareOperator.EQ, 2);
            assert_nonnull (store.get_reminder (moved_id));
        }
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

    public void register_tests () {
        Test.add_func ("/core/caldav_roundtrip/batch_imports_absolute_reminders", test_batch_imports_absolute_reminders);
        Test.add_func ("/core/caldav_roundtrip/batch_save_and_reschedule", test_batch_save_and_reschedule);
        Test.add_func ("/core/caldav_roundtrip/folded_absolute_move", test_folded_absolute_move);
        Test.add_func ("/core/caldav_roundtrip/folded_offset_move", test_folded_offset_move);
        Test.add_func ("/core/caldav_roundtrip/folded_legacy_offset_move", test_folded_legacy_offset_move);
        Test.add_func ("/core/caldav_roundtrip/folded_alarm_delimiters", test_folded_alarm_delimiters);
        Test.add_func ("/core/caldav_roundtrip/alarm_edit_rollback", test_alarm_edit_rollback);
        Test.add_func ("/core/caldav_roundtrip/timer_cleanup_is_not_an_edit", test_timer_cleanup_is_not_an_edit);
        Test.add_func ("/core/caldav_roundtrip/reload_deleted_alarm", test_reload_deleted_alarm);
        Test.add_func ("/core/caldav_roundtrip/reload_rescheduled_alarm", test_reload_rescheduled_alarm);
        Test.add_func ("/core/caldav_roundtrip/restore_before_save", test_restore_before_save);
        Test.add_func ("/core/caldav_roundtrip/consumed_or_ambiguous", test_consumed_or_ambiguous);
        Test.add_func ("/core/caldav_roundtrip/adjacent_moves", test_adjacent_moves);
        Test.add_func ("/core/caldav_roundtrip/stored_offset", test_stored_offset);
        Test.add_func ("/core/caldav_roundtrip/native_offset", test_native_offset);
        Test.add_func ("/core/caldav_roundtrip/move_absolute", test_move_absolute);
        Test.add_func ("/core/caldav_roundtrip/alarms_without_timers", test_alarms_without_timers);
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
        Test.add_func ("/core/caldav_roundtrip/same_instant_relative_then_absolute_alarms_survive_two_saves",
            test_same_instant_relative_then_absolute_alarms_survive_two_saves);
        Test.add_func ("/core/caldav_roundtrip/same_instant_absolute_then_relative_alarms_survive_two_saves",
            test_same_instant_absolute_then_relative_alarms_survive_two_saves);
        Test.add_func ("/core/caldav_roundtrip/deleting_imported_absolute_preserves_other_server_alarms",
            test_deleting_imported_absolute_preserves_other_server_alarms);
        Test.add_func ("/core/caldav_roundtrip/absolute_reminder_edits_preserve_relative_reminders",
            test_absolute_reminder_edits_preserve_relative_reminders);
    }
}
