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
 * All Items Filter Tests
 *
 * Covers Services.Store.get_items_no_parent (), which the All Tasks view is filled from. The
 * view lists open top-level tasks only; a subtask is shown below its parent's row.
 */

namespace Planify.Tests.AllItemsFilter {
    private Objects.Project make_project (string id) {
        ScratchDatabase.open ();

        var project = new Objects.Project ();
        project.id = "all-items-" + id;
        project.name = project.id;
        Services.Store.instance ().insert_project (project);
        return project;
    }

    private Objects.Item make_item (Objects.Project project, string name, bool checked, string parent_id = "") {
        var item = new Objects.Item ();
        item.id = project.id + "-" + name;
        item.content = name;
        item.project_id = project.id;
        item.checked = checked;
        item.parent_id = parent_id;
        Services.Store.instance ().insert_item (item);
        return item;
    }

    private bool is_listed (Objects.Item item) {
        return Services.Store.instance ().get_items_no_parent (false).contains (item);
    }

    private void test_includes_an_open_top_level_task () {
        assert_true (is_listed (make_item (make_project ("open"), "task", false)));
    }

    private void test_excludes_a_completed_task () {
        assert_false (is_listed (make_item (make_project ("completed"), "task", true)));
    }

    private void test_excludes_a_subtask () {
        var project = make_project ("subtask");
        var parent = make_item (project, "parent", false);
        assert_false (is_listed (make_item (project, "child", false, parent.id)));
    }

    public void register_tests () {
        Test.add_func ("/core/all_items_filter/includes_an_open_top_level_task", test_includes_an_open_top_level_task);
        Test.add_func ("/core/all_items_filter/excludes_a_completed_task", test_excludes_a_completed_task);
        Test.add_func ("/core/all_items_filter/excludes_a_subtask", test_excludes_a_subtask);
    }
}
