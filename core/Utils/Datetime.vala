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

public class Utils.Datetime {
    private static GLib.TimeZone? _zone = null;
    private static int64 _zone_read = 0;
    private static GLib.DateTime? _now = null;
    private static int64 _now_read = 0;

    public static GLib.TimeZone local_zone () {
        int64 monotonic = GLib.get_monotonic_time ();
        if (_zone == null || monotonic - _zone_read > TimeSpan.SECOND) {
            _zone = new GLib.TimeZone.local ();
            _zone_read = monotonic;
        }

        return _zone;
    }

    public static GLib.DateTime recent_now () {
        int64 monotonic = GLib.get_monotonic_time ();
        if (_now == null || monotonic - _now_read > TimeSpan.SECOND) {
            _now = new GLib.DateTime.now_local ();
            _now_read = monotonic;
        }

        return _now;
    }

    public static GLib.DateTime ? get_todoist_datetime (string? date) {
        if (date == null || date == "") {
            return null;
        }

        GLib.DateTime? datetime = null;

        try {
            if (date.length <= 10) {
                // YYYY-MM-DD
                var parts = date.split ("-");
                if (parts.length < 3) return null;

                int year = int.parse (parts[0]);
                if (year < 1970) return null;

                datetime = new GLib.DateTime (local_zone (), year, int.parse (parts[1]), int.parse (parts[2]), 0, 0, 0);
            } else {
                // YYYY-MM-DDTHH:MM:SS[...] — use from_iso8601 for full datetime strings
                datetime = new GLib.DateTime.from_iso8601 (date, local_zone ());
                if (datetime == null || datetime.get_year () < 1970) return null;
            }
        } catch (Error e) {
            return null;
        }

        return datetime;
    }

    public static string get_relative_date_from_date (GLib.DateTime ? datetime) {
        if (datetime == null) {
            return "";
        }

        string returned = "";

        if (is_today (datetime)) {
            returned = _("Today");
        } else if (is_tomorrow (datetime)) {
            returned = _("Tomorrow");
        } else if (is_yesterday (datetime)) {
            returned = _("Yesterday");
        } else {
            returned = get_default_date_format_from_date (datetime);
        }

        if (has_time (datetime)) {
            returned = "%s, %s".printf (returned, datetime.format (get_default_time_format ()));
        }

        return returned;
    }
    
    public static string days_left (GLib.DateTime datetime, bool show_today = false) {
        string return_value = "";
        var days = datetime.difference (new GLib.DateTime.now_local ()) / TimeSpan.DAY;

        if (is_today (datetime)) {
            return_value = show_today ? _("Today") : "";
        } else if (is_overdue (datetime)) {
            return_value = _("%s %s ago").printf ((days * -1).to_string (), days > 1 ? _("days") : _("day"));
        } else {
            return_value = _("%s %s left").printf ((days + 1).to_string (), days > 1 ? _("days") : _("day"));
        }

        return return_value;
    }

    public static string get_default_time_format (bool is_12h = is_clock_format_12h (), bool with_second = false) {
        if (is_12h == true) {
            if (with_second == true) {
                /// TRANSLATORS: a GLib.DateTime format showing the hour (12h format) with seconds
                return _("%-l:%M:%S %p");
            } else {
                /// TRANSLATORS: a GLib.DateTime format showing the hour (12h format)
                return _("%-l:%M %p");
            }
        } else {
            if (with_second == true) {
                /// TRANSLATORS: a GLib.DateTime format showing the hour (24h format) with seconds
                return _("%H:%M:%S");
            } else {
                /// TRANSLATORS: a GLib.DateTime format showing the hour (24h format)
                return _("%H:%M");
            }
        }
    }

    public static bool is_clock_format_12h () {
        return Services.Settings.get_default ().settings.get_string ("clock-format").contains ("12h");
    }

    public static bool is_yesterday (GLib.DateTime date) {
        return is_same_day (date, new GLib.DateTime.now_local ().add_days (-1));
    }

    public static bool is_same_day (GLib.DateTime day1, GLib.DateTime day2) {
        return day1.get_day_of_year () == day2.get_day_of_year () && day1.get_year () == day2.get_year ();
    }

    public static int calendar_day (GLib.DateTime date) {
        int year, month, day;
        date.get_ymd (out year, out month, out day);
        return year * 10000 + month * 100 + day;
    }

    public static bool is_overdue (GLib.DateTime date) {
        if (get_date_only (date).compare (get_date_only (new DateTime.now_local ())) == -1) {
            return true;
        }

        return false;
    }

    public static string get_calendar_icon (GLib.DateTime date) {
        if (is_today (date)) {
            return "planner-today";
        } else {
            return "planner-scheduled";
        }
    }

    public static void parse_todoist_recurrency (Objects.DueDate duedate, Json.Object object) {
        if (object.has_member ("lang") && object.get_string_member ("lang") != "en" && object.get_string_member ("lang") != "es") {
            duedate.recurrence_supported = false;
            return;
        }
        var lang = object.has_member ("lang") ? object.get_string_member ("lang") : "en";
        var chrono = new Chrono.Core (lang);

        var result = chrono.parse (duedate.recurrence_string, true);
        if (result == null || result.recurrence == null) {
            duedate.recurrence_supported = false;
            duedate.recurrency_type = RecurrencyType.NONE;
            duedate.recurrency_interval = 0;
            duedate.recurrency_weeks = "";
            return;
        }
        
        duedate.recurrence_supported = true;
        duedate.is_recurring = true;
        duedate.recurrency_interval = result.recurrence.interval;
        switch (result.recurrence.recurrence_type) {
            case Chrono.RecurrenceType.DAILY: duedate.recurrency_type = RecurrencyType.EVERY_DAY; break;
            case Chrono.RecurrenceType.WEEKLY: duedate.recurrency_type = RecurrencyType.EVERY_WEEK; break;
            case Chrono.RecurrenceType.MONTHLY: duedate.recurrency_type = RecurrencyType.EVERY_MONTH; break;
            case Chrono.RecurrenceType.YEARLY: duedate.recurrency_type = RecurrencyType.EVERY_YEAR; break;
            default: duedate.recurrency_type = RecurrencyType.EVERY_DAY; break;
        }

        duedate.recurrency_weeks = "";
        if (result.recurrence.days_of_week != null) {
            string weeks = "";
            foreach (var day in result.recurrence.days_of_week) {
                if (day == 0) day = 7;
                weeks += day.to_string () + ",";
            }
            if (weeks.length > 0) {
                duedate.recurrency_weeks = weeks.substring (0, weeks.length - 1);
            }
        }
    }

    public static bool has_time (GLib.DateTime datetime) {
        if (datetime == null) {
            return false;
        }

        bool returned = true;

        if (datetime.get_hour () == 0 && datetime.get_minute () == 0 && datetime.get_second () == 0) {
            returned = false;
        }

        return returned;
    }

    public static bool is_today (GLib.DateTime date) {
        if (date == null) {
            return false;
        }

        return is_same_day (date, new GLib.DateTime.now_local ());
    }

    public static bool is_tomorrow (GLib.DateTime date) {
        if (date == null) {
            return false;
        }

        return is_same_day (date, new GLib.DateTime.now_local ().add_days (1));
    }

    public static bool is_next_week (GLib.DateTime date) {
        if (date == null) {
            return false;
        }

        return is_same_day (date, new GLib.DateTime.now_local ().add_days (7));
    }

    public static GLib.DateTime get_date_from_string (string date) {
        return new GLib.DateTime.from_iso8601 (date, new GLib.TimeZone.local ());
    }

    public static GLib.DateTime? parse_deadline (string? date) {
        if (date == null || date == "") {
            return null;
        }
        if (date.length != 10) {
            return get_date_from_string (date);
        }

        string midnight = date + "T00:00:00";
        var local = get_date_from_string (midnight);
        // Keep the intended components for display even if the whole day was skipped locally.
        return local != null && local.format ("%F") == date ? local :
            new GLib.DateTime.from_iso8601 (midnight, new GLib.TimeZone.utc ());
    }

    public static void recurrence_to_due (ICal.Recurrence recurrence, Objects.DueDate due) {
        due.is_recurring = true;

        ICal.RecurrenceFrequency freq = recurrence.get_freq ();
        if (freq == ICal.RecurrenceFrequency.MINUTELY_RECURRENCE) {
            due.recurrency_type = RecurrencyType.MINUTELY;
        } else if (freq == ICal.RecurrenceFrequency.HOURLY_RECURRENCE) {
            due.recurrency_type = RecurrencyType.HOURLY;
        } else if (freq == ICal.RecurrenceFrequency.DAILY_RECURRENCE) {
            due.recurrency_type = RecurrencyType.EVERY_DAY;
        } else if (freq == ICal.RecurrenceFrequency.WEEKLY_RECURRENCE) {
            due.recurrency_type = RecurrencyType.EVERY_WEEK;
        } else if (freq == ICal.RecurrenceFrequency.MONTHLY_RECURRENCE) {
            due.recurrency_type = RecurrencyType.EVERY_MONTH;
            #if IS_LIBICAL4
            GLib.Array<short> monthday_array = recurrence.get_by_array (ICal.RecurrenceByRule.BY_MONTH_DAY);
            #else
            GLib.Array<short> monthday_array = recurrence.get_by_month_day_array ();
            #endif
            foreach (var val in monthday_array) {
                if (val == -1) {
                    due.recurrency_last_day_of_month = true;
                    break;
                }
            }
        } else if (freq == ICal.RecurrenceFrequency.YEARLY_RECURRENCE) {
            due.recurrency_type = RecurrencyType.EVERY_YEAR;
        }

        short interval = recurrence.get_interval ();
        due.recurrency_interval = (int) interval;

        int count = recurrence.get_count ();
        due.recurrency_count = count;

        ICal.Time until = recurrence.get_until ();
        if (!until.is_null_time ()) {
            due.recurrency_end = ical_to_date_time_local (until).to_string ();
        }

        if (due.recurrency_type == RecurrencyType.EVERY_WEEK) {
            string recurrency_weeks = "";
            #if IS_LIBICAL4
            GLib.Array<short> day_array = recurrence.get_by_array (ICal.RecurrenceByRule.BY_DAY);
            #else
            GLib.Array<short> day_array = recurrence.get_by_day_array ();
            #endif

            if (check_by_day ("1", day_array)) {
                recurrency_weeks += "7,";
            }

            if (check_by_day ("2", day_array)) {
                recurrency_weeks += "1,";
            }


            if (check_by_day ("3", day_array)) {
                recurrency_weeks += "2,";
            }


            if (check_by_day ("4", day_array)) {
                recurrency_weeks += "3,";
            }


            if (check_by_day ("5", day_array)) {
                recurrency_weeks += "4,";
            }


            if (check_by_day ("6", day_array)) {
                recurrency_weeks += "5,";
            }


            if (check_by_day ("7", day_array)) {
                recurrency_weeks += "6,";
            }

            if (recurrency_weeks != null && recurrency_weeks.split (",").length > 0) {
                recurrency_weeks.slice (0, -1);
            }

            due.recurrency_weeks = recurrency_weeks;
        }
    }

    private static bool check_by_day (string day, GLib.Array<short> day_array) {
        foreach (var _day in day_array) {
            if (_day.to_string () == day) {
                return true;
            }
        }

        return false;
    }

    public static GLib.DateTime format_date (GLib.DateTime date) {
        return new DateTime.local (
            date.get_year (),
            date.get_month (),
            date.get_day_of_month (),
            0,
            0,
            0
        );
    }

    public static bool is_this_week (GLib.DateTime date) {
        var current_date = new GLib.DateTime.now_local ();

        var start_of_week = current_date.add_days ((current_date.get_day_of_week () - 1) * -1);
        var end_of_week = current_date.add_days (6);

        if (date.compare (format_date (start_of_week)) >= 0 &&
            date.compare (format_date (end_of_week)) <= 0) {
            return true;
        }

        return false;
    }

    public static bool is_next_x_week (GLib.DateTime date, int days) {
        var current_date = new GLib.DateTime.now_local ();
        var end_date = current_date.add_days (days);

        if (date.compare (format_date (current_date)) >= 0 &&
            date.compare (format_date (end_date)) <= 0) {
            return true;
        }

        return false;
    }

    public static bool is_this_month (GLib.DateTime date) {
        var current_date = new GLib.DateTime.now_local ();
        return current_date.get_month () == date.get_month () && current_date.get_year () == date.get_year ();
    }

    public static GLib.DateTime next_recurrency (GLib.DateTime datetime, Objects.DueDate duedate) {
        GLib.DateTime returned = datetime;

        if (duedate.recurrency_type == RecurrencyType.MINUTELY) {
            returned = returned.add_minutes (duedate.recurrency_interval);
        } else if (duedate.recurrency_type == RecurrencyType.HOURLY) {
            returned = returned.add_hours (duedate.recurrency_interval);
        } else if (duedate.recurrency_type == RecurrencyType.EVERY_DAY) {
            returned = returned.add_days (duedate.recurrency_interval);
        } else if (duedate.recurrency_type == RecurrencyType.EVERY_WEEK) {
            if (duedate.recurrency_weeks == "") {
                returned = returned.add_days (duedate.recurrency_interval * 7);
            } else {
                returned = next_recurrency_week (datetime, duedate, true);
            }
        } else if (duedate.recurrency_type == RecurrencyType.EVERY_MONTH) {
            if (duedate.recurrency_last_day_of_month) {
                var next_month = returned.add_months (duedate.recurrency_interval);
                int days = (int) GLib.Date.get_days_in_month (
                    (GLib.DateMonth) next_month.get_month (),
                    (GLib.DateYear) next_month.get_year ()
                );
                returned = new GLib.DateTime.local (
                    next_month.get_year (),
                    next_month.get_month (),
                    days,
                    returned.get_hour (),
                    returned.get_minute (),
                    returned.get_second ()
                );
            } else {
                returned = returned.add_months (duedate.recurrency_interval);
            }
        } else if (duedate.recurrency_type == RecurrencyType.EVERY_YEAR) {
            returned = returned.add_years (duedate.recurrency_interval);
        }

        return returned;
    }

    public static int get_next_day_of_week_from_recurrency_week (GLib.DateTime datetime, Objects.DueDate duedate) {
        if (duedate.recurrency_weeks == null || duedate.recurrency_weeks == "") {
            return datetime.get_day_of_week ();
        }
        
        string[] weeks = duedate.recurrency_weeks.split (",");
        int day_of_week = datetime.get_day_of_week ();
        int index = 0;

        for (int i = 0; i < weeks.length; i++) {
            if (day_of_week <= int.parse (weeks[i])) {
                index = i;
                break;
            }
        }

        if (index > weeks.length - 1) {
            index = 0;
        }

        return int.parse (weeks[index]);
    }

    public static GLib.DateTime next_recurrency_week (GLib.DateTime datetime, Objects.DueDate duedate, bool user = false) {
        if (duedate.recurrency_weeks == null || duedate.recurrency_weeks == "") {
            return datetime.add_days (duedate.recurrency_interval * 7);
        }
        
        string[] weeks = duedate.recurrency_weeks.split (","); // [1, 2, 3]
        int day_of_week = datetime.get_day_of_week (); // 2
        int days = 0;
        int next_day = 0;
        int index = 0;
        int recurrency_interval = 0;

        for (int i = 0; i < weeks.length; i++) {
            if (day_of_week < int.parse (weeks[i])) {
                index = i;
                break;
            }
        }

        next_day = int.parse (weeks[index]);

        if (day_of_week < next_day) {
            days = next_day - day_of_week;
        } else {
            days = 7 - (day_of_week - next_day);
        }

        if (user && index == 0) {
            recurrency_interval = (duedate.recurrency_interval - 1) * 7;
        }

        return datetime.add_days (days).add_days (recurrency_interval);
    }

    public static string get_recurrency_weeks (RecurrencyType recurrency_type, int recurrency_interval,
                                               string recurrency_weeks, string end = "",
                                               bool recurrency_last_day_of_month = false) {
        string returned = recurrency_type.to_friendly_string (recurrency_interval);

        if (recurrency_type == RecurrencyType.EVERY_MONTH && recurrency_last_day_of_month) {
            returned = recurrency_interval == 1
                ? _("Every last day of month")
                : _("Every %d months (last day)").printf (recurrency_interval);
        } else if (recurrency_type == RecurrencyType.EVERY_WEEK &&
            recurrency_weeks != null && recurrency_weeks.split (",").length > 0) {
            string weeks = "";
            if (recurrency_weeks.contains ("1")) {
                weeks += _("Mo,");
            }

            if (recurrency_weeks.contains ("2")) {
                weeks += _("Tu,");
            }

            if (recurrency_weeks.contains ("3")) {
                weeks += _("We,");
            }

            if (recurrency_weeks.contains ("4")) {
                weeks += _("Th,");
            }

            if (recurrency_weeks.contains ("5")) {
                weeks += _("Fr,");
            }

            if (recurrency_weeks.contains ("6")) {
                weeks += _("Sa,");
            }

            if (recurrency_weeks.contains ("7")) {
                weeks += _("Su,");
            }

            weeks = weeks.slice (0, -weeks.reverse ().index_of_nth_char (1));
            returned = "%s (%s)".printf (returned, weeks);
        }

        return returned + " " + end;
    }

    public static GLib.DateTime get_today_format_date () {
        return get_date_only (new DateTime.now_local ());
    }

    public static GLib.DateTime get_date_only (GLib.DateTime date) {
        return new DateTime.local (
            date.get_year (),
            date.get_month (),
            date.get_day_of_month (),
            0,
            0,
            0
        );
    }

    public static string get_default_date_format_from_date (GLib.DateTime ? date) {
        if (date == null) {
            return "";
        }

        var format = date.format (get_default_date_format (
                                      false,
                                      true,
                                      date.get_year () != new GLib.DateTime.now_local ().get_year ()
        ));
        return format;
    }

    public static string get_todoist_datetime_format (GLib.DateTime date) {
        string returned = "";

        if (has_time (date)) {
            returned = date.format ("%F") + "T" + date.format ("%T");
        } else {
            returned = date.format ("%F");
        }

        return returned;
    }

    private static Regex? _iso_due_regex;

    private static bool is_iso_due_date (string date) {
        if (date == null || date == "") return false;
        try {
            if (_iso_due_regex == null) {
                _iso_due_regex = new Regex ("^\\d{4}-\\d{2}-\\d{2}(T\\d{2}:\\d{2}:\\d{2})?$");
            }
            return _iso_due_regex.match (date);
        } catch (RegexError e) {
            return false;
        }
    }

    public static string due_to_todoist_natural_language (Objects.DueDate due) {
        if (due.recurrence_string != "" && due.is_recurring) {
            return due.recurrence_string;
        }
        
        if (due.date != "" && !is_iso_due_date (due.date)) {
            return due.date;
        }

        if (due.is_recurring == false || due.recurrency_type < RecurrencyType.HOURLY || due.recurrency_type > RecurrencyType.EVERY_YEAR) {
            if (due.datetime != null) {
                return get_todoist_datetime_format (due.datetime);
            } else {
                return "";
            }
        }

        var recurrency_type_string = "";
        switch (due.recurrency_type) {
            case RecurrencyType.HOURLY: recurrency_type_string = "hour"; break;
            case RecurrencyType.EVERY_DAY: recurrency_type_string = "day"; break;
            case RecurrencyType.EVERY_WEEK: recurrency_type_string = "week"; break;
            case RecurrencyType.EVERY_MONTH: recurrency_type_string = "month"; break;
            case RecurrencyType.EVERY_YEAR: recurrency_type_string = "year"; break;
            default: recurrency_type_string = "day"; break;
        }

        string[] days = {"mon,", "tue,", "wed,", "thu,", "fri,", "sat,", "sun,"};
        string returned = "every ";
        if (due.recurrency_interval > 1) {
            returned += due.recurrency_interval.to_string () + " ";
            returned += recurrency_type_string;
            returned += "s ";
        } else if (!(due.recurrency_type == RecurrencyType.EVERY_WEEK && due.recurrency_weeks != "")) { 
            returned += recurrency_type_string + " ";
        }
        if (due.recurrency_type == RecurrencyType.EVERY_WEEK && due.recurrency_weeks != "") {
            if (due.recurrency_weeks == "1,2,3,4,5") {
                returned += "weekday";
                if (due.recurrency_interval > 1) {
                    returned += "s";
                }
                returned += " ";
            } else {
                var selected_days = due.recurrency_weeks.split (",");
                foreach (var day in selected_days) {
                    int dayint = int.parse (day);
                    if (dayint > 7 || dayint < 1) continue;
                    returned += days[dayint - 1];
                }
                returned = returned[0:-1] + " ";
            }
        }

        if (due.datetime != null && has_time (due.datetime)) {
            returned += "at ";
            var time = due.datetime.format ("%T");
            returned += time[0:-3];
        }

        if (due.recurrency_end != "") {
            returned += "until ";
            returned += due.end_datetime.format ("%F");
        }        
        return returned;
    }

    public static bool has_time_from_string (string date) {
        return has_time (new GLib.DateTime.from_iso8601 (date, new GLib.TimeZone.local ()));
    }

    public static int get_days_of_month (int index, int year_nav) {
        if ((index == 1) || (index == 3) || (index == 5) || (index == 7) || (index == 8) || (index == 10) || (index == 12)) { // vala-lint=line-length
            return 31;
        } else {
            if (index == 2) {
                if (year_nav % 4 == 0) {
                    return 29;
                } else {
                    return 28;
                }
            } else {
                return 30;
            }
        }
    }

    public static GLib.DateTime get_start_of_month (owned GLib.DateTime ? date = null) {
        if (date == null) {
            date = new GLib.DateTime.now_local ();
        }

        return new GLib.DateTime.local (date.get_year (), date.get_month (), 1, 0, 0, 0);
    }

    public static bool is_current_month (GLib.DateTime date) {
        var now = new GLib.DateTime.now_local ();

        if (date.get_year () == now.get_year ()) {
            if (date.get_month () == now.get_month ()) {
                return true;
            } else {
                return false;
            }
        } else {
            return false;
        }
    }

    /**
     * Converts the given ICal.Time to a GLib.DateTime, represented in the
     * system timezone.
     *
     * All timezone information in the original @date is lost. However, the
     * {@link GLib.TimeZone} contained in the resulting DateTime is correct,
     * since there is a well-defined local timezone between both libical and
     * GLib.
     */

    public static DateTime ical_to_date_time_local (ICal.Time date) {
        assert (!date.is_null_time ());
        var converted = ical_convert_to_local (date);
        int year, month, day, hour, minute, second;
        converted.get_date (out year, out month, out day);
        converted.get_time (out hour, out minute, out second);
        return new DateTime.local (year, month,
                                   day, hour, minute, second);
    }

    /** Converts the given ICal.Time to the local (or system) timezone */
    public static ICal.Time ical_convert_to_local (ICal.Time time) {
        var system_tz = get_system_timezone ();
        return time.convert_to_zone (system_tz);
    }

    /**
     * Converts two DateTimes representing a date and a time to one TimeType.
     *
     * The first contains the date; its time settings are ignored. The second
     * one contains the time itself; its date settings are ignored. If the time
     * is `null`, the resulting TimeType is of `DATE` type; if it is given, the
     * TimeType is of `DATE-TIME` type.
     *
     * This also accepts an optional `timezone` argument. If it is given a
     * timezone, the resulting TimeType will be relative to the given timezone.
     * If it is `null`, the resulting TimeType will be "floating" with no
     * timezone. If the argument is not given, it will default to the system
     * timezone.
     */

    public static ICal.Time datetimes_to_icaltime (GLib.DateTime date, GLib.DateTime ? time_local,
                                                   ICal.Timezone ? timezone = get_system_timezone ().copy ()) {
        var result = new ICal.Time.from_day_of_year (date.get_day_of_year (), date.get_year ());

        // Check if it's a date. If so, set is_date to true and fix the time to be sure.
        // If it's not a date, first thing set is_date to false.
        // Then, set the timezone.
        // Then, set the time.
        if (time_local == null) {
            // Date type: ensure that everything corresponds to a date
            result.set_is_date (true);
            // result.set_time (0, 0, 0);
        } else {
            // Includes time
            // Set is_date first (otherwise timezone won't change)
            result.set_is_date (false);

            // Set timezone for the time to be relative to
            // (doesn't affect DATE-type times)
            result.set_timezone (timezone);

            // Set the time with the updated time zone
            result.set_time (time_local.get_hour (), time_local.get_minute (), time_local.get_second ());
        }

        return result;
    }

    public static ICal.Timezone ? get_system_timezone () {
        #if WITH_EVOLUTION
        return ECal.util_get_system_timezone ();
        #else    
        string tzid = new GLib.TimeZone.local ().get_identifier ();
        return ICal.Timezone.get_builtin_timezone (tzid);
        #endif
    }


    public static string get_markdown_format_date (Objects.Item item) {
        if (!item.has_due) {
            return " ";
        }

        return " (" + get_relative_date_from_date (item.due.datetime) + ") ";
    }

    public static GLib.DateTime get_datetime_no_seconds (GLib.DateTime date, GLib.DateTime ? time = null) {
        return new DateTime.local (
            date.get_year (),
            date.get_month (),
            date.get_day_of_month (),
            time == null ? date.get_hour () : time.get_hour (),
            time == null ? date.get_minute () : time.get_minute (),
            0
        );
    }

    public static string get_relative_time_from_date (GLib.DateTime date) {
        var date_only = get_date_only (date);
        var today = get_date_only (new GLib.DateTime.now_local ());
                
        string relative_time;
        if (is_today (date_only)) {
            relative_time = _("Today");
        } else if (is_tomorrow (date_only)) {
            relative_time = _("Tomorrow");
        } else if (is_yesterday (date_only)) {
            relative_time = _("Yesterday");
        } else {
            int days_diff = (int) ((date_only.difference (today)) / GLib.TimeSpan.DAY);
            if (days_diff > 0) {
                relative_time = GLib.ngettext ("in %d day", "in %d days", days_diff).printf (days_diff);
            } else {
                relative_time = GLib.ngettext ("%d day ago", "%d days ago", -days_diff).printf (-days_diff);
            }
        }
        
        return relative_time;
    }

    public static string get_short_date_format_from_date (GLib.DateTime date) {
        var date_only = get_date_only (date);
        
        var day_name = date_only.format ("%a");
        var day_month = date_only.format (day_month_format ());

        return "%s, %s".printf (day_name, day_month);
    }

    // Whether the system locale writes the day before the month (e.g. en_GB
    // "15 Dec"), as opposed to month before day (e.g. en_US "Dec 15"). Read once
    // from the locale's short date format (LC_TIME) and cached.
    private static int _day_first = -1; // -1 unknown, 0 month-first, 1 day-first
    private static bool locale_day_before_month () {
        if (_day_first == -1) {
            _day_first = 0; // default to month-first if it can't be determined
            unowned string d_fmt = Posix.NLItem.D_FMT.to_string ();
            if (d_fmt != null && d_fmt != "") {
                int day_pos = first_token_pos (d_fmt, "de");   // %d, %e
                int month_pos = first_token_pos (d_fmt, "mbBh"); // %m, %b, %B, %h
                if (day_pos >= 0 && month_pos >= 0 && day_pos < month_pos) {
                    _day_first = 1;
                }
            }
        }

        return _day_first == 1;
    }

    // Position of the first %<token> in `fmt` whose letter is in `tokens`,
    // or -1 if none is present.
    private static int first_token_pos (string fmt, string tokens) {
        int best = -1;
        for (int i = 0; i < fmt.length - 1; i++) {
            if (fmt[i] == '%') {
                char c = fmt[i + 1];
                if (tokens.index_of_char (c) >= 0) {
                    if (best == -1 || i < best) {
                        best = i;
                    }
                }
                i++; // skip the token letter
            }
        }

        return best;
    }

    // Day + abbreviated month in the order the system locale prefers.
    private static string day_month_format () {
        return locale_day_before_month () ? "%-e %b" : "%b %-e";
    }

    public static string get_default_date_format (bool with_weekday = false, bool with_day = true, bool with_year = false) {
        string dm = day_month_format ();

        if (with_weekday == true && with_day == true && with_year == true) {
            return "%%a, %s, %%Y".printf (dm);
        } else if (with_weekday == false && with_day == true && with_year == true) {
            return "%s %%Y".printf (dm);
        } else if (with_weekday == false && with_day == false && with_year == true) {
            /// TRANSLATORS: a GLib.DateTime format showing the year
            return _("%Y");
        } else if (with_weekday == false && with_day == true && with_year == false) {
            return dm;
        } else if (with_weekday == true && with_day == false && with_year == true) {
            /// TRANSLATORS: a GLib.DateTime format showing the weekday and year.
            return _("%a %Y");
        } else if (with_weekday == true && with_day == false && with_year == false) {
            /// TRANSLATORS: a GLib.DateTime format showing the weekday
            return _("%a");
        } else if (with_weekday == true && with_day == true && with_year == false) {
            return "%%a, %s".printf (dm);
        } else if (with_weekday == false && with_day == false && with_year == false) {
            /// TRANSLATORS: a GLib.DateTime format showing the month.
            return _("%b");
        }

        return "";
    }
}
