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

public class Objects.Filters.FilterItem : GLib.Object {
    public FilterItemType filter_type { get; set; }
    public string name { get; set; }
    public string value { get; set; }

    private string _id;
    public string id {
        get {
            _id = filter_type.to_string () + "-" + value;
            if (filter_type == FilterItemType.DUE_DATE || filter_type == FilterItemType.SECTION) {
                _id = filter_type.to_string ();
            }

            return _id;
        }
    }

    public static bool matches (Objects.Item item, Gee.HashMap<string, Objects.Filters.FilterItem> filters) {
        if (filters.size <= 0) {
            return true;
        }

        if (excludes (item, filters)) {
            return false;
        }

        bool has_assignment_filters = false;
        bool matches_assignment = false;
        bool has_include_filters = false;
        bool return_value = false;

        foreach (Objects.Filters.FilterItem filter in filters.values) {
            if (filter.filter_type == FilterItemType.ASSIGNMENT) {
                has_assignment_filters = true;
                matches_assignment = matches_assignment || is_assigned (item, filter.value);
                continue;
            }

            if (filter.filter_type != FilterItemType.LABEL_EXCLUDE) {
                has_include_filters = true;
            }

            if (filter.filter_type == FilterItemType.PRIORITY) {
                return_value = return_value || item.priority == int.parse (filter.value);
            } else if (filter.filter_type == FilterItemType.LABEL) {
                return_value = return_value || item.has_label (filter.value);
            } else if (filter.filter_type == FilterItemType.DUE_DATE) {
                if (filter.value == "1") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_today (item.due.datetime));
                } else if (filter.value == "2") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_this_week (item.due.datetime));
                } else if (filter.value == "3") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_next_x_week (item.due.datetime, 7));
                } else if (filter.value == "4") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_this_month (item.due.datetime));
                } else if (filter.value == "5") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_next_x_week (item.due.datetime, 30));
                } else if (filter.value == "6") {
                    return_value = return_value || !item.has_due;
                } else if (filter.value == "7") {
                    // Started: the date, which is DTSTART on CalDAV, isn't later than today.
                    return_value = return_value || !item.has_due ||
                        Utils.Datetime.calendar_day (item.due.datetime) <= Utils.Datetime.calendar_day (new GLib.DateTime.now_local ());
                }
            }
        }

        return (!has_assignment_filters || matches_assignment) && (!has_include_filters || return_value);
    }

    private static bool is_assigned (Objects.Item item, string value) {
        if (value == "none" || item.responsible_uid == "") {
            return value == "none" && item.responsible_uid == "";
        }

        Objects.Project? project = item.project;
        Objects.Source? source = project != null ? project.source : null;
        return source != null && source.source_type == SourceType.TODOIST &&
               item.responsible_uid == source.todoist_data.user_id;
    }

    // Excluded labels hide a task even when it matches the other filters.
    private static bool excludes (Objects.Item item, Gee.HashMap<string, Objects.Filters.FilterItem> filters) {
        foreach (Objects.Filters.FilterItem filter in filters.values) {
            if (filter.filter_type == FilterItemType.LABEL_EXCLUDE && item.has_label (filter.value)) {
                return true;
            }
        }

        return false;
    }
}
