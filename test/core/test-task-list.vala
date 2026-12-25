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
 *
 * Authored by: byquanton
 */

namespace Planify.Tests.TaskList {
    private class Changes {
        public int count = 0;
        public uint position;
        public uint removed;
        public uint added;

        public Changes (GLib.ListModel model) {
            model.items_changed.connect ((position, removed, added) => {
                count++;
                this.position = position;
                this.removed = removed;
                this.added = added;
            });
        }
    }

    private Objects.Project make_project (string id) {
        ScratchDatabase.open ();

        var project = new Objects.Project ();
        project.id = "tl-" + id;
        project.name = project.id;
        Services.Store.instance ().insert_project (project);
        return project;
    }

    private Objects.Section make_section (Objects.Project project, string id, int order) {
        var section = new Objects.Section ();
        section.id = project.id + "-" + id;
        section.name = id;
        section.project_id = project.id;
        section.section_order = order;
        Services.Store.instance ().insert_section (section);
        return section;
    }

    private Objects.Item make_item (Objects.Project project, string name, int child_order,
                                    string parent_id = "", string section_id = "") {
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

    private void complete (Objects.Item item, string completed_at) {
        item.checked = true;
        item.completed_at = completed_at;
        Services.Store.instance ().complete_item (item, false);
    }

    private void settle () {
        while (GLib.MainContext.default ().iteration (false)) {
        }
    }

    // Like "[ task -subtask ]", with "[" for a header and "]" for a footer.
    private string rows (Models.TaskList list) {
        var words = new Gee.ArrayList<string> ();
        foreach (var row in list) {
            if (row.part == Models.TaskRow.Part.TASK) {
                words.add (string.nfill (row.depth, '-') + row.item.content);
            } else {
                words.add (row.part == Models.TaskRow.Part.HEADER ? "[" : "]");
            }
        }

        return string.joinv (" ", words.to_array ());
    }

    private void assert_rows (Models.TaskList list, string expected) {
        settle ();
        assert_cmpstr (rows (list), CompareOperator.EQ, expected);
    }

    private void test_follows_store () {
        var project = make_project ("follow");
        var list = new Models.TaskList.for_project (project);
        assert_rows (list, "[ ]");

        var b = make_item (project, "b", 20);
        var a = make_item (project, "a", 10);
        var c = make_item (project, "c", 30);
        assert_rows (list, "[ a b c ]");
        assert_cmpuint (list.size, CompareOperator.EQ, 5);

        var changes = new Changes (list);
        complete (b, "2026-01-01T10:00:00Z");
        assert_rows (list, "[ a c ]");
        assert_cmpint (changes.count, CompareOperator.EQ, 1);
        assert_cmpuint (changes.position, CompareOperator.EQ, 2);
        assert_cmpuint (changes.removed, CompareOperator.EQ, 1);
        assert_cmpuint (changes.added, CompareOperator.EQ, 0);

        int refreshed = 0;
        list.refreshed.connect (() => refreshed++);
        c.content = "renamed";
        Services.Store.instance ().update_item (c);
        assert_rows (list, "[ a renamed ]");
        assert_cmpint (changes.count, CompareOperator.EQ, 1);
        assert_cmpint (refreshed, CompareOperator.EQ, 1);

        Services.Store.instance ().set_item_trash (a, true);
        assert_rows (list, "[ renamed ]");
        Services.Store.instance ().set_item_trash (a, false);
        assert_rows (list, "[ a renamed ]");

        Services.Store.instance ().delete_item (a);
        assert_rows (list, "[ renamed ]");
    }

    private void test_subtasks_follow_fold_state () {
        var project = make_project ("fold");
        unowned Services.Store store = Services.Store.instance ();
        var parent = make_item (project, "parent", 10);
        make_item (project, "other", 20);
        make_item (project, "child1", 1, parent.id);
        var child = make_item (project, "child2", 2, parent.id);
        make_item (project, "grandchild", 1, child.id);

        var list = new Models.TaskList.for_project (project);
        assert_rows (list, "[ parent other ]");

        parent.collapsed = true;
        store.save_item_collapsed (parent);
        assert_rows (list, "[ parent -child1 -child2 other ]");

        child.collapsed = true;
        store.save_item_collapsed (child);
        assert_rows (list, "[ parent -child1 -child2 --grandchild other ]");

        parent.collapsed = false;
        store.save_item_collapsed (parent);
        assert_rows (list, "[ parent other ]");
    }

    private void test_parent_loop () {
        var project = make_project ("loop");
        var a = make_item (project, "a", 1, "tl-loop-b");
        var b = make_item (project, "b", 2, a.id);
        a.collapsed = true;
        b.collapsed = true;

        var roots = new Gee.ArrayList<Objects.Item> ();
        roots.add (a);
        roots.add (b);
        var list = new Models.TaskList ((filled) => filled.add_tasks (roots));
        assert_rows (list, "a -b b -a");

        // Other tests share the Store, and walk up the parents.
        a.parent_id = "";
        Services.Store.instance ().update_item (a);
    }

    private void test_sections () {
        var project = make_project ("sections");
        unowned Services.Store store = Services.Store.instance ();
        var second = make_section (project, "second", 2);
        var first = make_section (project, "first", 1);
        make_item (project, "loose", 1);
        var a = make_item (project, "a", 1, "", first.id);
        make_item (project, "b", 1, "", second.id);

        var list = new Models.TaskList.for_project (project);
        assert_rows (list, "[ loose ] [ a ] [ b ]");

        first.collapsed = false;
        store.update_section (first);
        assert_rows (list, "[ loose ] [ [ b ]");

        a.section_id = second.id;
        a.child_order = 2;
        store.move_item (a, project.id, first.id);
        assert_rows (list, "[ loose ] [ [ b a ]");

        store.delete_section (first);
        assert_rows (list, "[ loose ] [ b a ]");
    }

    private void test_completed () {
        var project = make_project ("completed");
        var parent = make_item (project, "parent", 1);
        parent.collapsed = true;
        var old_done = make_item (project, "old", 2);
        var new_done = make_item (project, "new", 3);
        var child_done = make_item (project, "child", 1, parent.id);
        complete (old_done, "2026-01-01T10:00:00Z");
        complete (new_done, "2026-02-01T10:00:00Z");
        complete (child_done, "2026-01-15T10:00:00Z");

        var list = new Models.TaskList.for_project (project);
        assert_rows (list, "[ parent ]");

        project.show_completed = true;
        assert_rows (list, "[ parent -child ] new old");

        project.show_completed = false;
        assert_rows (list, "[ parent ]");

        Services.Settings.get_default ().settings.set_boolean ("always-show-completed-subtasks", true);
        assert_rows (list, "[ parent -child ]");
        Services.Settings.get_default ().settings.set_boolean ("always-show-completed-subtasks", false);
        assert_rows (list, "[ parent ]");
    }

    private Objects.Section inbox_of (Models.TaskList list) {
        return (Objects.Section) list[0].group;
    }

    private void test_released () {
        var project = make_project ("release");
        var item = make_item (project, "only", 10);

        var list = new Models.TaskList.for_project (project);
        var weak_list = new Utils.Weak<Models.TaskList> (list);
        var weak_inbox = inbox_of (list).get_weak ();
        Services.Store.instance ().update_item (item);
        settle ();
        list = null;
        assert_null (weak_list.get ());
        assert_null (weak_inbox.get ());

        list = new Models.TaskList.for_project (project);
        weak_inbox = inbox_of (list).get_weak ();
        list.close ();
        assert_null (weak_inbox.get ());

        list = new Models.TaskList.for_project (project);
        var weak_item = item.get_weak ();
        Services.Store.instance ().delete_item (item);
        item = null;
        settle ();
        assert_null (weak_item.get ());
    }

    public void register_tests () {
        Test.add_func ("/core/task_list/follows_store", test_follows_store);
        Test.add_func ("/core/task_list/subtasks_follow_fold_state", test_subtasks_follow_fold_state);
        Test.add_func ("/core/task_list/parent_loop", test_parent_loop);
        Test.add_func ("/core/task_list/sections", test_sections);
        Test.add_func ("/core/task_list/completed", test_completed);
        Test.add_func ("/core/task_list/released", test_released);
    }
}
