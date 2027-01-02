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

/**
 * CalDAV Duplicate Tests: a copied project uploads its sections, and its tasks keep their place.
 */

namespace Planify.Tests.CalDAVDuplicate {
    private Objects.Item add_item (Objects.Project project, string name, string section_id = "", string parent_id = "") {
        var item = new Objects.Item ();
        item.id = "duplicate-" + name;
        item.content = name;
        item.project_id = project.id;
        item.section_id = section_id;
        item.parent_id = parent_id;
        Services.Store.instance ().insert_item (item);
        return item;
    }

    private Objects.Section add_section (Objects.Project project, string name) {
        var section = new Objects.Section ();
        section.id = "duplicate-" + name;
        section.name = name;
        section.project_id = project.id;
        Services.Store.instance ().insert_section (section);
        return section;
    }

    private string get_value (string vtodo, string property) {
        foreach (string line in vtodo.split ("\n")) {
            if (line.has_prefix (property + ":")) {
                return line.substring (property.length + 1).strip ();
            }
        }

        return "";
    }

    /*
     * Duplicates a project against a server that refuses the section "Refused", and returns
     * one sorted line per upload, "task < what it belongs to".
     */
    private string duplicate_project (Objects.Project project) throws Error {
        var uploads = new Gee.ArrayList<string> ();
        var server = new Soup.Server ("server-header", null);
        server.add_handler (null, (server, msg, path, query) => {
            string body = (string) msg.get_request_body ().flatten ().get_data ();
            if (msg.get_method () == "PUT" && get_value (body, "SUMMARY") == "List : Refused") {
                msg.set_status (Soup.Status.FORBIDDEN, null);
                return;
            }

            if (msg.get_method () == "PUT") {
                uploads.add (body);
            }
            msg.set_status (Soup.Status.CREATED, null);
        });
        server.listen_local (0, Soup.ServerListenOptions.IPV4_ONLY);

        string url = server.get_uris ().data.to_string ();
        var source = new Objects.Source ();
        source.id = "source-" + project.id;
        source.source_type = SourceType.CALDAV;
        source.data = new Objects.SourceCalDAVData () { server_url = url, calendar_home_url = url };
        Services.Store.instance ().insert_source (source);

        var loop = new MainLoop ();
        Util.get_default ().duplicate_project.begin (project, "", (obj, res) => {
            Util.get_default ().duplicate_project.end (res);
            loop.quit ();
        });
        loop.run ();
        server.disconnect ();

        var names = new Gee.HashMap<string, string> ();
        foreach (string vtodo in uploads) {
            names[get_value (vtodo, "UID")] = get_value (vtodo, "SUMMARY");
        }

        var result = new Gee.ArrayList<string> ();
        foreach (string vtodo in uploads) {
            string related_to = get_value (vtodo, "RELATED-TO");
            result.add ("%s < %s".printf (get_value (vtodo, "SUMMARY"), related_to == "" ? "project" : names[related_to] ?? related_to));
        }
        result.sort ();

        string lines = "";
        foreach (string line in result) {
            lines += line + "\n";
        }
        return lines;
    }

    private Objects.Project add_project (string id) {
        ScratchDatabase.open ();
        var project = new Objects.Project ();
        project.id = id;
        project.name = id;
        project.source_id = "source-" + id;
        project.calendar_url = "http://127.0.0.1:1/original/";
        Services.Store.instance ().insert_project (project);
        return project;
    }

    private void test_sections_and_their_tasks () {
        var project = add_project ("duplicate-sections");
        add_item (project, "Loose");
        var groceries = add_section (project, "Groceries");
        var fruit = add_item (project, "Fruit", groceries.id);
        add_item (project, "Apples", "", fruit.id);
        add_section (project, "Empty");

        try {
            assert_cmpstr (duplicate_project (project), CompareOperator.EQ,
                "Apples < Fruit\n" +
                "Fruit < List : Groceries\n" +
                "List : Empty < project\n" +
                "List : Groceries < project\n" +
                "Loose < project\n"
            );
        } catch (Error e) {
            assert_not_reached ();
        }

        assert_false (project.loading);
        assert_false (groceries.loading);
    }

    private void test_refused_section () {
        var project = add_project ("duplicate-refused");
        var refused = add_section (project, "Refused");
        add_item (project, "Lost", refused.id);
        var accepted = add_section (project, "Accepted");
        add_item (project, "Kept", accepted.id);

        try {
            assert_cmpstr (duplicate_project (project), CompareOperator.EQ,
                "Kept < List : Accepted\n" +
                "List : Accepted < project\n"
            );
        } catch (Error e) {
            assert_not_reached ();
        }

        assert_false (project.loading);
        assert_false (refused.loading);
        assert_true (refused.sensitive);
    }

    private void test_deck_board_sections_stay_out () {
        var project = add_project ("duplicate-deck");
        project.calendar_url = "http://127.0.0.1:1/app-generated--deck--board-1/";
        add_item (project, "Loose card");
        add_item (project, "Card", add_section (project, "Stack").id);

        try {
            assert_cmpstr (duplicate_project (project), CompareOperator.EQ, "Loose card < project\n");
        } catch (Error e) {
            assert_not_reached ();
        }
    }

    public void register_tests () {
        Test.add_func ("/core/caldav_duplicate/sections_and_their_tasks", test_sections_and_their_tasks);
        Test.add_func ("/core/caldav_duplicate/refused_section", test_refused_section);
        Test.add_func ("/core/caldav_duplicate/deck_board_sections_stay_out", test_deck_board_sections_stay_out);
    }
}
