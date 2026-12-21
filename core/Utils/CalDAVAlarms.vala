// SPDX-License-Identifier: GPL-3.0-or-later

namespace Utils.CalDAVAlarms {
    private const string CHANGES = "alarm-changes";

    internal bool owns_alarms (Objects.Item item) {
        var project = item.project;
        return project != null && project.source_type == SourceType.CALDAV && !project.is_deck;
    }

    private class Definition : GLib.Object {
        public string raw;
        public string source = "";
        public string uid = "";
        public string stamp = "";
        public bool editable;
    }

    private string utc_stamp (GLib.DateTime time) {
        return time.to_utc ().format ("%Y%m%dT%H%M%SZ");
    }

    private string physical_content (string line) {
        return line.has_suffix ("\r") ? line.substring (0, line.length - 1) : line;
    }

    // Compare unfolded content lines, but keep the original physical bytes for copying.
    private string logical_line (string[] lines, ref int end) {
        var line = new StringBuilder (physical_content (lines[end]));
        while (end + 1 < lines.length && (lines[end + 1].has_prefix (" ") || lines[end + 1].has_prefix ("\t"))) {
            line.append (physical_content (lines[++end]).substring (1));
        }
        return line.str;
    }

    private Gee.ArrayList<Definition> read (string calendar) {
        var result = new Gee.ArrayList<Definition> ();
        var lines = calendar.split ("\n");
        int depth = 0;
        int todo_depth = 0;
        int alarm_start = -1;
        for (int i = 0; i < lines.length; i++) {
            int start = i;
            string line = logical_line (lines, ref i).ascii_up ();
            if (line.has_prefix ("BEGIN:")) {
                depth++;
                if (todo_depth == 0 && line == "BEGIN:VTODO") {
                    todo_depth = depth;
                } else if (todo_depth > 0 && depth == todo_depth + 1 && line == "BEGIN:VALARM") {
                    alarm_start = start;
                }
            } else if (line.has_prefix ("END:")) {
                if (todo_depth > 0 && depth == todo_depth && line == "END:VTODO") break;
                if (alarm_start >= 0 && depth == todo_depth + 1) {
                    if (line == "END:VALARM") {
                        var raw = new StringBuilder ();
                        for (int j = alarm_start; j <= i; j++) raw.append (lines[j]).append_c ('\n');
                        result.add (describe (raw.str));
                    }
                    alarm_start = -1;
                }
                depth--;
            }
        }
        return result;
    }

    private Definition describe (string raw) {
        var definition = new Definition () { raw = raw };
        var alarm = ICal.Parser.parse_string (raw);
        if (alarm == null) return definition;
        definition.source = alarm.as_ical_string ();
        definition.uid = alarm.get_uid () ?? "";
        var trigger = alarm.get_first_property (ICal.PropertyKind.TRIGGER_PROPERTY);
        var value = trigger?.get_first_parameter (ICal.ParameterKind.VALUE_PARAMETER);
        if (value == null || value.get_value () != ICal.ParameterValue.DATETIME) return definition;
        var time = trigger.get_trigger ()?.get_time ();
        if (time == null || time.is_null_time ()) return definition;
        definition.stamp = utc_stamp (Datetime.ical_to_date_time_local (time));
        var action = alarm.get_first_property (ICal.PropertyKind.ACTION_PROPERTY);
        // Complex or non-UTC definitions are preserved, not reinterpreted as editable reminders.
        definition.editable = trigger.get_value_as_string () == definition.stamp &&
            alarm.count_errors () == 0 && action != null && action.get_action () == ICal.PropertyAction.DISPLAY &&
            alarm.count_components (ICal.ComponentKind.ANY_COMPONENT) == 0 &&
            alarm.count_properties (ICal.PropertyKind.TRIGGER_PROPERTY) == 1 &&
            alarm.count_properties (ICal.PropertyKind.ACTION_PROPERTY) == 1 &&
            alarm.count_properties (ICal.PropertyKind.REPEAT_PROPERTY) == 0 &&
            alarm.count_properties (ICal.PropertyKind.DURATION_PROPERTY) == 0;
        if (definition.editable) {
            // Reordering/refolding the same properties in a subsequent REPORT
            // does not change the edit's target. Output still uses the wire bytes.
            var properties = new Gee.ArrayList<string> ();
            for (var prop = alarm.get_first_property (ICal.PropertyKind.ANY_PROPERTY); prop != null;
                prop = alarm.get_next_property (ICal.PropertyKind.ANY_PROPERTY)) {
                properties.add (canonical_property (prop));
            }
            properties.sort ((a, b) => strcmp (a, b));
            var source = new StringBuilder ("BEGIN:VALARM\r\n");
            foreach (var prop in properties) source.append (prop);
            definition.source = source.append ("END:VALARM\r\n").str;
        }
        return definition;
    }

    // libical normalizes property spellings and values but retains parameter
    // order. Sort only parameter tokens, ignoring delimiters inside quotes.
    private string canonical_property (ICal.Property property) {
        var physical = property.as_ical_string ().split ("\n");
        int end = 0;
        string line = logical_line (physical, ref end);
        var parameters = new Gee.ArrayList<string> ();
        int start = 0;
        string? name = null;
        bool quoted = false;
        for (int i = 0; i < line.length; i++) {
            char current = line[i];
            if (current == '"') quoted = !quoted;
            if (quoted || (current != ';' && current != ':')) continue;
            string token = line.substring (start, i - start);
            if (name == null) name = token;
            else parameters.add (token);
            start = i + 1;
            if (current != ':') continue;
            parameters.sort ((a, b) => strcmp (a, b));
            var result = new StringBuilder (name);
            foreach (var parameter in parameters) result.append_c (';').append (parameter);
            return result.append_c (':').append (line.substring (start)).append ("\r\n").str;
        }
        return property.as_ical_string ();
    }

    private string? move_trigger (Definition definition, string to) {
        string from = definition.stamp;
        if (from == to) return definition.raw;
        if (to.length != from.length) return null;
        var lines = definition.raw.split ("\n");
        int depth = 0;
        for (int end = 0; end < lines.length; end++) {
            int start = end;
            string line = logical_line (lines, ref end);
            string upper = line.ascii_up ();
            if (upper.has_prefix ("BEGIN:")) depth++;
            else if (upper.has_prefix ("END:")) depth--;
            if (depth != 1 || !upper.has_prefix ("TRIGGER;") || !line.has_suffix (":" + from)) continue;

            // The supported UTC values have the same width. Only replace their
            // suffix across folds; retain parameters, line endings and whitespace.
            int remaining = to.length;
            for (int j = end; j >= start && remaining > 0; j--) {
                string content = physical_content (lines[j]);
                int count = int.min (remaining, content.length - (j == start ? 0 : 1));
                remaining -= count;
                lines[j] = content.substring (0, content.length - count) +
                    to.substring (remaining, count) + lines[j].substring (content.length);
            }
            return string.joinv ("\n", lines);
        }
        return null;
    }

    private Json.Object? object_member (Json.Object? object, string name) {
        var node = object?.get_member (name);
        return node != null && node.get_node_type () == Json.NodeType.OBJECT ? node.get_object () : null;
    }

    internal Json.Object? changes (string extra_data) {
        return object_member (JsonUtils.get_object (extra_data), CHANGES);
    }

    private string string_member (Json.Object object, string name) {
        var member = object.get_member (name);
        return member != null && member.get_value_type () == typeof (string) ? member.get_string () : "";
    }

    private string with_changes (Json.Object data, Json.Object? pending) {
        if (pending == null || pending.get_size () == 0) data.remove_member (CHANGES);
        else data.set_object_member (CHANGES, pending);
        var root = new Json.Node (Json.NodeType.OBJECT);
        root.set_object (data);
        return Json.to_string (root, false);
    }

    internal string? record (Objects.Item item, Objects.Reminder reminder, GLib.DateTime? to) {
        if (!owns_alarms (item)) return null;
        string? offered = item.alarm_put_sources == null ? null : item.alarm_put_sources[reminder.id];
        string extra = item.extra_data;
        if (extra == "" && offered != null) extra = Util.generate_extra_data (item.ical_url, item.etag, "");
        var data = extra == "" ? null : JsonUtils.get_object (extra);
        if (data == null) return null;
        var pending = object_member (data, CHANGES) ?? new Json.Object ();
        var change = object_member (pending, reminder.id);
        if (change == null) {
            var previous = reminder.saved_time;
            string from = previous == null ? "" : utc_stamp (previous);
            var definitions = read (item.calendar_data);
            Definition? selected = null;
            foreach (var alarm in definitions) {
                if (alarm.uid != reminder.id) continue;
                if (selected != null) return null;
                selected = alarm;
            }
            // A just-created UID is stronger evidence than a coincident time
            // in a cache that may still predate the upload.
            var emitted = offered == null ? null : describe (offered);
            bool provisional = selected == null && emitted != null && emitted.uid == reminder.id;
            if (provisional) selected = emitted;
            if (selected == null && reminder.reminder_type == ReminderType.ABSOLUTE) {
                var edits = to == null && pending.get_size () > 0 ? targets (pending, counts (definitions)) : null;
                // REPORT has already hidden uniquely matched removals. A move
                // into this instant can still share the visible delivery row.
                bool skip_removals = edits != null && !edits.values.contains (from);
                foreach (var alarm in definitions) {
                    if (from == "" || from != alarm.stamp) continue;
                    if (skip_removals && edits[alarm.source] == "") continue;
                    // A coalesced delivery row does not identify a definition.
                    if (selected != null) return null;
                    selected = alarm;
                }
            }
            if (selected == null || !selected.editable || (to != null && move_trigger (selected, utc_stamp (to)) == null)) return null;
            foreach (var key in pending.get_members ()) {
                var other = object_member (pending, key);
                if (other != null && string_member (other, "source") == selected.source) return null;
            }
            change = new Json.Object ();
            change.set_string_member ("source", selected.source);
            if (provisional) change.set_string_member ("provisional", "yes");
            pending.set_object_member (reminder.id, change);
        }
        if (offered != null && offered != string_member (change, "source")) change.set_string_member ("offered", offered);
        change.set_string_member ("to", to == null ? "" : utc_stamp (to));
        return with_changes (data, pending);
    }

    internal string? restore (Objects.Item item, Objects.Reminder reminder) {
        if (!owns_alarms (item) || item.alarm_put_sources != null || reminder.reminder_type != ReminderType.ABSOLUTE) return null;
        var time = reminder.due.datetime;
        string extra = item.extra_data;
        var data = extra == "" ? null : JsonUtils.get_object (extra);
        var pending = object_member (data, CHANGES);
        if (time == null || pending == null) return null;
        var stamp = utc_stamp (time);
        var definitions = read (item.calendar_data);
        var present = counts (definitions);
        string? match = null;
        foreach (var id in pending.get_members ()) {
            var edit = object_member (pending, id);
            if (edit == null || string_member (edit, "to") != "") continue;
            string source = string_member (edit, "source");
            if (present[source] != 1 || describe (source).stamp != stamp) continue;
            if (match != null) return null;
            match = id;
        }
        if (match == null) return null;
        pending.remove_member (match);
        return with_changes (data, pending);
    }

    private Gee.HashMap<string, int> counts (Gee.ArrayList<Definition> definitions) {
        var counts = new Gee.HashMap<string, int> ();
        foreach (var alarm in definitions) counts[alarm.source] = counts[alarm.source] + 1;
        return counts;
    }

    internal Gee.HashMap<string, string> written_sources (Objects.Item item, string body, Json.Object? sent) {
        var result = new Gee.HashMap<string, string> ();
        var definitions = read (body);
        var present = counts (definitions);
        foreach (var row in item.reminders) {
            var edit = object_member (sent, row.id);
            if (edit != null) {
                string to = string_member (edit, "to");
                if (to == "") continue;
                var moved = move_trigger (describe (string_member (edit, "source")), to);
                if (moved != null) {
                    string source = describe (moved).source;
                    if (present[source] == 1) result[row.id] = source;
                }
            } else {
                Definition? matched = null;
                foreach (var alarm in definitions) {
                    if (alarm.uid != row.id || !alarm.editable) continue;
                    if (matched != null) { matched = null; break; }
                    matched = alarm;
                }
                if (matched != null) result[row.id] = matched.source;
            }
        }
        return result;
    }

    // A REPORT can see the exact definition written by an in-flight PUT before
    // its acknowledgement arrives. Its echo must not lose a later local edit.
    internal string recache (string url, string etag, string data, Json.Object? pending, bool keep_provisional = true) {
        string extra = Util.generate_extra_data (url, etag, data);
        if (pending == null) return extra;
        var present = counts (read (data));
        var kept = new Json.Object ();
        foreach (var id in pending.get_members ()) {
            var edit = object_member (pending, id);
            if (edit == null) continue;
            string source = string_member (edit, "source");
            string offered = string_member (edit, "offered");
            if (present[source] == 1) {
                edit.remove_member ("provisional");
                kept.set_object_member (id, edit);
            } else if (offered != "" && present[offered] == 1) {
                edit.set_string_member ("source", offered);
                edit.set_string_member ("offered", source);
                edit.remove_member ("provisional");
                kept.set_object_member (id, edit);
            } else if (keep_provisional && string_member (edit, "provisional") == "yes") {
                kept.set_object_member (id, edit);
            }
        }
        return with_changes (JsonUtils.get_object (extra), kept);
    }

    // A successful PUT acknowledges only the edits in that request. If the
    // same timer changed again during the request, its edit starts at the
    // definition just written, not at the earlier server copy.
    internal string acknowledge (string url, string etag, string body, Json.Object? sent, Json.Object? current) {
        if (current == null) return Util.generate_extra_data (url, etag, body);
        var outstanding = new Json.Object ();
        foreach (var id in current.get_members ()) {
            var edit = object_member (current, id);
            if (edit == null) continue;
            string source = string_member (edit, "source");
            string to = string_member (edit, "to");
            var previous = object_member (sent, id);
            if (previous != null && string_member (previous, "source") == source) {
                string sent_to = string_member (previous, "to");
                if (sent_to == to || sent_to == "") continue;
                var moved = move_trigger (describe (source), sent_to);
                if (moved == null) continue;
                source = describe (moved).source;
            }
            edit.set_string_member ("source", source);
            outstanding.set_object_member (id, edit);
        }
        return recache (url, etag, body, outstanding, false);
    }

    private Gee.HashMap<string, string> targets (Json.Object? pending, Gee.HashMap<string, int> present) {
        var result = new Gee.HashMap<string, string> ();
        if (pending == null) return result;
        foreach (var id in pending.get_members ()) {
            var edit = object_member (pending, id);
            if (edit == null) continue;
            var source = string_member (edit, "source");
            if (present[source] == 1) result[source] = string_member (edit, "to");
        }
        return result;
    }

    // An old REPORT must not recreate a removed/moved delivery row before its
    // pending alarm edit has been sent. This filters a copy, not the cached text.
    internal ICal.Component for_delivery (ICal.Component vtodo, Json.Object? pending) {
        if (pending == null) return vtodo;
        var definitions = read (vtodo.as_ical_string ());
        var edits = targets (pending, counts (definitions));
        var body = new StringBuilder ("BEGIN:VTODO\r\n");
        foreach (var alarm in definitions) {
            var to = edits[alarm.source];
            if (to == "") continue;
            body.append (to != null ? (move_trigger (alarm, to) ?? alarm.raw) : alarm.raw);
        }
        body.append ("END:VTODO\r\n");
        return ICal.Parser.parse_string (body.str) ?? vtodo;
    }

    private GLib.DateTime? delivery_time (Objects.Item item, Objects.Reminder reminder) {
        // A reloaded item may be distinct from the Store's back-reference.
        return reminder.reminder_type == ReminderType.RELATIVE ?
            item.due.datetime?.add_minutes (-reminder.mm_offset) : reminder.due.datetime;
    }

    internal string render (Objects.Item item, Gee.ArrayList<Objects.Reminder> reminders) {
        var definitions = read (item.calendar_data);
        bool scoped = owns_alarms (item);
        var edits = targets (!scoped || definitions.size == 0 ? null : changes (item.extra_data), counts (definitions));
        var body = new StringBuilder ();
        var represented = new Gee.HashSet<string> ();
        var offsets = new Gee.HashMap<string, string> ();
        var uid_counts = new Gee.HashMap<string, int> ();
        foreach (var alarm in definitions) {
            if (alarm.uid != "") uid_counts[alarm.uid] = uid_counts[alarm.uid] + 1;
        }
        foreach (var row in reminders) {
            var time = delivery_time (item, row);
            if (scoped && row.reminder_type == ReminderType.RELATIVE && time != null) offsets[row.id] = utc_stamp (time);
        }
        foreach (var alarm in definitions) {
            var to = edits[alarm.source];
            if (to == "") continue;
            // Only our UID can identify a native offset timer. A legacy UID-less
            // DISPLAY at the same time might be somebody else's absolute alarm.
            if (to == null && alarm.editable && uid_counts[alarm.uid] == 1) to = offsets[alarm.uid];
            var moved = to == null ? null : move_trigger (alarm, to);
            body.append (moved ?? alarm.raw);
            represented.add (moved == null ? alarm.stamp : to);
        }
        foreach (var reminder in reminders) {
            var time = delivery_time (item, reminder);
            if (time == null) continue;
            var stamp = utc_stamp (time);
            if (!represented.add (stamp)) continue;
            body.append ("BEGIN:VALARM\r\n");
            if (scoped && reminder.id != "") body.append (new ICal.Property.uid (reminder.id).as_ical_string ());
            body.append_printf ("TRIGGER;VALUE=DATE-TIME:%s\r\nACTION:DISPLAY\r\n", stamp);
            body.append (new ICal.Property.description (item.content).as_ical_string ());
            body.append ("END:VALARM\r\n");
        }
        return body.str;
    }
}
