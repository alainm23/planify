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

/* Ordering and moving of tasks in a local project: Utils.TaskUtils.move_before, move_to_end and move_by. */
namespace PlanifyTaskUtilsTests {
    private int counter = 0;

    private void settle () {
        while (MainContext.default ().pending ()) {
            MainContext.default ().iteration (false);
        }
    }

    private Objects.Project make_project () {
        counter++;
        var project = new Objects.Project ();
        project.id = "task-utils-project-%d".printf (counter);
        project.name = project.id;
        project.source_id = Services.Store.instance ().sources[0].id;
        Services.Store.instance ().insert_project (project);
        return project;
    }

    private Objects.Section make_section (Objects.Project project, string name) {
        var section = new Objects.Section ();
        section.id = project.id + "-" + name;
        section.name = name;
        section.project_id = project.id;
        Services.Store.instance ().insert_section (section);
        return section;
    }

    private Objects.Item make_item (Objects.Project project, string name, int child_order,
                                    string section_id = "", string parent_id = "") {
        var item = new Objects.Item ();
        item.id = project.id + "-" + name;
        item.content = name;
        item.project_id = project.id;
        item.section_id = section_id;
        item.parent_id = parent_id;
        item.child_order = child_order;
        Services.Store.instance ().insert_item (item);
        return item;
    }

    private string order_of (Objects.Item reference) {
        var names = new Gee.ArrayList<string> ();
        foreach (Objects.Item item in Utils.TaskUtils.open_siblings (reference)) {
            names.add (item.content);
        }

        return string.joinv (" ", names.to_array ());
    }

    private void test_move_before_first () {
        var project = make_project ();
        var section = make_section (project, "s");
        var a = make_item (project, "a", 1000, section.id);
        var b = make_item (project, "b", 2000, section.id);
        var c = make_item (project, "c", 3000, section.id);

        Utils.TaskUtils.move_before (c, a);
        settle ();

        assert_cmpstr (order_of (a), CompareOperator.EQ, "c a b");
        assert_cmpint (a.child_order, CompareOperator.EQ, 1000);
        assert_cmpint (b.child_order, CompareOperator.EQ, 2000);
    }

    private void test_move_before_between_neighbours () {
        var project = make_project ();
        var section = make_section (project, "s");
        var a = make_item (project, "a", 1000, section.id);
        var b = make_item (project, "b", 2000, section.id);
        var c = make_item (project, "c", 3000, section.id);

        Utils.TaskUtils.move_before (c, b);
        settle ();

        assert_cmpstr (order_of (a), CompareOperator.EQ, "a c b");
        assert_true (a.child_order < c.child_order && c.child_order < b.child_order);
        assert_cmpint (a.child_order, CompareOperator.EQ, 1000);
        assert_cmpint (b.child_order, CompareOperator.EQ, 2000);
    }

    private void test_move_before_renumbers_without_a_gap () {
        var project = make_project ();
        var section = make_section (project, "s");
        var a = make_item (project, "a", 1000, section.id);
        var b = make_item (project, "b", 1001, section.id);
        var c = make_item (project, "c", 5000, section.id);

        Utils.TaskUtils.move_before (c, b);
        settle ();

        assert_cmpstr (order_of (a), CompareOperator.EQ, "a c b");
        assert_true (c.child_order - a.child_order >= 2);
        assert_true (b.child_order - c.child_order >= 2);
    }

    private void test_move_before_ignores_completed_siblings () {
        var project = make_project ();
        var section = make_section (project, "s");
        var a = make_item (project, "a", 1000, section.id);
        var done = make_item (project, "done", 1500, section.id);
        var b = make_item (project, "b", 2000, section.id);
        var c = make_item (project, "c", 3000, section.id);
        done.checked = true;

        Utils.TaskUtils.move_before (c, b);
        settle ();

        assert_cmpstr (order_of (a), CompareOperator.EQ, "a c b");
        assert_true (a.child_order < c.child_order && c.child_order < b.child_order);
    }

    private void test_move_to_end_of_another_section () {
        var project = make_project ();
        var first = make_section (project, "first");
        var second = make_section (project, "second");
        var a = make_item (project, "a", 1000, first.id);
        var b = make_item (project, "b", 2000, first.id);
        var x = make_item (project, "x", 1000, second.id);
        var y = make_item (project, "y", 2000, second.id);

        Utils.TaskUtils.move_to_end (x, first);
        settle ();

        assert_cmpstr (x.section_id, CompareOperator.EQ, first.id);
        assert_cmpstr (order_of (a), CompareOperator.EQ, "a b x");
        assert_true (x.child_order > b.child_order);
        assert_cmpstr (order_of (y), CompareOperator.EQ, "y");
    }

    private void test_move_to_end_of_an_empty_section () {
        var project = make_project ();
        var first = make_section (project, "first");
        var second = make_section (project, "second");
        var x = make_item (project, "x", 4000, first.id);

        Utils.TaskUtils.move_to_end (x, second);
        settle ();

        assert_cmpstr (x.section_id, CompareOperator.EQ, second.id);
        assert_cmpint (x.child_order, CompareOperator.EQ, 1000);
        assert_cmpstr (order_of (x), CompareOperator.EQ, "x");
    }

    private void test_subtask_becomes_a_top_level_task () {
        var project = make_project ();
        var section = make_section (project, "s");
        var other = make_item (project, "other", 1000, section.id);
        var parent = make_item (project, "parent", 2000, section.id);
        var kid = make_item (project, "kid", 1000, section.id, parent.id);

        Utils.TaskUtils.move_before (kid, other);
        settle ();

        assert_cmpstr (kid.parent_id, CompareOperator.EQ, "");
        assert_cmpstr (kid.section_id, CompareOperator.EQ, section.id);
        assert_cmpstr (order_of (other), CompareOperator.EQ, "kid other parent");
        assert_cmpstr (order_of (parent), CompareOperator.EQ, "kid other parent");
    }

    private void test_move_by_reorders_subtasks () {
        var project = make_project ();
        var section = make_section (project, "s");
        var parent = make_item (project, "parent", 1000, section.id);
        var k1 = make_item (project, "k1", 1000, section.id, parent.id);
        make_item (project, "k2", 2000, section.id, parent.id);
        var k3 = make_item (project, "k3", 3000, section.id, parent.id);

        Utils.TaskUtils.move_by (k3, -1);
        settle ();
        assert_cmpstr (order_of (k1), CompareOperator.EQ, "k1 k3 k2");

        Utils.TaskUtils.move_by (k1, 1);
        settle ();
        assert_cmpstr (order_of (k1), CompareOperator.EQ, "k3 k1 k2");

        Utils.TaskUtils.move_by (k1, 1);
        settle ();
        assert_cmpstr (order_of (k1), CompareOperator.EQ, "k3 k2 k1");
    }

    private void test_move_by_stops_at_the_edges () {
        var project = make_project ();
        var section = make_section (project, "s");
        var parent = make_item (project, "parent", 1000, section.id);
        var k1 = make_item (project, "k1", 1000, section.id, parent.id);
        var k2 = make_item (project, "k2", 2000, section.id, parent.id);

        Utils.TaskUtils.move_by (k1, -1);
        Utils.TaskUtils.move_by (k2, 1);
        settle ();

        assert_cmpstr (order_of (k1), CompareOperator.EQ, "k1 k2");
        assert_cmpint (k1.child_order, CompareOperator.EQ, 1000);
        assert_cmpint (k2.child_order, CompareOperator.EQ, 2000);
    }

    private Objects.Item make_today_item (Objects.Project project, string name) {
        var item = make_item (project, name, 1000);
        item.due.date = Utils.Datetime.get_todoist_datetime_format (
            Utils.Datetime.get_date_only (new GLib.DateTime.now_local ())
        );
        return item;
    }

    private void test_today_order_puts_unarranged_tasks_last () {
        var project = make_project ();
        var arranged = make_today_item (project, "arranged");
        var unarranged = make_today_item (project, "unarranged");
        arranged.day_order = 2000;

        assert_true (Utils.TaskUtils.compare_day_order (arranged, unarranged) < 0);
        assert_true (Utils.TaskUtils.compare_day_order (unarranged, arranged) > 0);
    }

    private void test_move_before_in_today_keeps_project_order () {
        var project = make_project ();
        var a = make_today_item (project, "a");
        var b = make_today_item (project, "b");
        var c = make_today_item (project, "c");
        a.day_order = 1;
        b.day_order = 2;
        c.day_order = 3;
        Services.Settings.get_default ().settings.set_string ("today-sort-order", SortedByType.MANUAL.to_string ());

        Utils.TaskUtils.move_before_in_today (c, a);
        settle ();

        assert_true (c.day_order < a.day_order && a.day_order < b.day_order);
        assert_cmpint (a.child_order, CompareOperator.EQ, 1000);
        assert_cmpint (c.child_order, CompareOperator.EQ, 1000);
        assert_cmpstr (c.project_id, CompareOperator.EQ, project.id);
    }

    public void register () {
        Test.add_func ("/ui/task-utils/today_order_puts_unarranged_tasks_last", test_today_order_puts_unarranged_tasks_last);
        Test.add_func ("/ui/task-utils/move_before_in_today_keeps_project_order", test_move_before_in_today_keeps_project_order);
        Test.add_func ("/ui/task-utils/move_before_first", test_move_before_first);
        Test.add_func ("/ui/task-utils/move_before_between_neighbours", test_move_before_between_neighbours);
        Test.add_func ("/ui/task-utils/move_before_renumbers_without_a_gap", test_move_before_renumbers_without_a_gap);
        Test.add_func ("/ui/task-utils/move_before_ignores_completed_siblings", test_move_before_ignores_completed_siblings);
        Test.add_func ("/ui/task-utils/move_to_end_of_another_section", test_move_to_end_of_another_section);
        Test.add_func ("/ui/task-utils/move_to_end_of_an_empty_section", test_move_to_end_of_an_empty_section);
        Test.add_func ("/ui/task-utils/subtask_becomes_a_top_level_task", test_subtask_becomes_a_top_level_task);
        Test.add_func ("/ui/task-utils/move_by_reorders_subtasks", test_move_by_reorders_subtasks);
        Test.add_func ("/ui/task-utils/move_by_stops_at_the_edges", test_move_by_stops_at_the_edges);
    }
}
