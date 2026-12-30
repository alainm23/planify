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

public class Objects.Backup : Object {
    public string version { get; set; default = ""; }
    public string date { get; set; default = new GLib.DateTime.now_local ().to_string (); }

    public string local_inbox_project_id { get; set; default = ""; }
    // Empty for backups made before preferences were included.
    public Gee.HashMap<string, string> preferences { get; set; default = new Gee.HashMap<string, string> (); }

    public Gee.ArrayList<Objects.Project> projects { get; set; default = new Gee.ArrayList<Objects.Project> (); }
    public Gee.ArrayList<Objects.Section> sections { get; set; default = new Gee.ArrayList<Objects.Section> (); }
    public Gee.ArrayList<Objects.Item> items { get; set; default = new Gee.ArrayList<Objects.Item> (); }
    public Gee.ArrayList<Objects.Label> labels { get; set; default = new Gee.ArrayList<Objects.Label> (); }
    public Gee.ArrayList<Objects.Source> sources { get; set; default = new Gee.ArrayList<Objects.Source> (); }

    public string path { get; set; }
    public string error { get; set; default = ""; }

    GLib.DateTime _datetime;
    public GLib.DateTime datetime {
        get {
            _datetime = new GLib.DateTime.from_iso8601 (date, new GLib.TimeZone.local ());
            return _datetime;
        }
    }

    private string _title;
    public string title {
        get {
            _title = datetime.format ("%c");
            return _title;
        }
    }

    public signal void deleted ();

    private bool loaded = true;

    public Backup.from_file (File file) {
        read_file (file);
    }

    public Backup.from_header (File file) {
        // The exporter writes "version" and "date" first; a file that differs is read in full instead.
        if (!read_header (file)) {
            read_file (file);
        }
    }

    private static Regex? header_regex = null;

    private bool read_header (File file) {
        try {
            if (header_regex == null) {
                header_regex = new Regex ("^\\s*\\{\\s*\"version\"\\s*:\\s*\"([^\"\\\\]*)\"\\s*,\\s*\"date\"\\s*:\\s*\"([^\"\\\\]*)\"");
            }

            var stream = file.read ();
            var bytes = stream.read_bytes (1024);
            stream.close ();

            MatchInfo match;
            string head = bytes.get_size () > 0 ? ((string) bytes.get_data ()).make_valid ((ssize_t) bytes.get_size ()) : "";
            if (header_regex.match (head, 0, out match)) {
                path = file.get_path ();
                version = match.fetch (1);
                date = match.fetch (2);
                loaded = false;
                return true;
            }
        } catch (Error e) {
            debug (e.message);
        }

        return false;
    }

    public void load () {
        if (!loaded) {
            read_file (File.new_for_path (path));
        }
    }

    private void read_file (File file) {
        loaded = true;
        var parser = new Json.Parser ();

        try {
            parser.load_from_file (file.get_path ());
            path = file.get_path ();

            var node = parser.get_root ().get_object ();

            version = node.get_string_member ("version");
            date = node.get_string_member ("date");

            // Set Settings
            var settings = node.get_object_member ("settings");
            local_inbox_project_id = settings.get_string_member ("local-inbox-project-id");

            preferences.clear ();
            if (settings.has_member ("preferences")) {
                var _preferences = settings.get_object_member ("preferences");
                foreach (unowned string key in _preferences.get_members ()) {
                    var value = _preferences.get_member (key);
                    if (value.get_value_type () == typeof (string)) {
                        preferences[key] = value.get_string ();
                    }
                }
            }

            // Sources
            sources.clear ();
            unowned Json.Array _sources = node.get_array_member ("sources");
            foreach (unowned Json.Node item in _sources.get_elements ()) {
                sources.add (new Objects.Source.from_import_json (item));
            }

            // Labels
            labels.clear ();
            unowned Json.Array _labels = node.get_array_member ("labels");
            foreach (unowned Json.Node item in _labels.get_elements ()) {
                labels.add (new Objects.Label.from_import_json (item));
            }

            // Projects
            projects.clear ();
            unowned Json.Array _projects = node.get_array_member ("projects");
            foreach (unowned Json.Node item in _projects.get_elements ()) {
                var _project = new Objects.Project.from_import_json (item);

                if (version == "1.0") {
                    if (_project.source_id != SourceType.CALDAV.to_string ()) {
                        projects.add (_project);
                    }
                } else {
                    projects.add (_project);
                }
            }

            // Sections
            sections.clear ();
            unowned Json.Array _sections = node.get_array_member ("sections");
            foreach (unowned Json.Node item in _sections.get_elements ()) {
                sections.add (new Objects.Section.from_import_json (item));
            }

            // Items
            items.clear ();
            unowned Json.Array _items = node.get_array_member ("items");
            foreach (unowned Json.Node item in _items.get_elements ()) {
                items.add (new Objects.Item.from_import_json (item, labels));
            }
        } catch (Error e) {
            error = e.message;
        }
    }

    public bool valid () {
        if (error != "") {
            return false;
        }

        if (version == null || version == "") {
            return false;
        }

        if (date == null || date == "") {
            return false;
        }

        if (projects.is_empty) {
            return false;
        }

        return true;
    }
}
