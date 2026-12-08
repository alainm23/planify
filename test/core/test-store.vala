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

namespace Planify.Tests.Store {
    private Objects.Project make_project (string id) {
        ScratchDatabase.open ();

        var project = new Objects.Project ();
        project.id = id;
        project.name = id;
        Services.Store.instance ().insert_project (project);
        return project;
    }

    private Objects.Item make_item (Objects.Project project, string id, int child_order, string parent_id = "") {
        var item = new Objects.Item ();
        item.id = id;
        item.content = id;
        item.project_id = project.id;
        item.parent_id = parent_id;
        item.child_order = child_order;
        Services.Store.instance ().insert_item (item);
        return item;
    }

    private void test_counts_follow_a_burst_of_changes () {
        var project = make_project ("live-counts");
        assert_cmpint (project.item_count, CompareOperator.EQ, 0);
        for (int i = 0; i < 20; i++) {
            make_item (project, "count-%d".printf (i), i);
        }

        var loop = new GLib.MainLoop ();
        GLib.Timeout.add (400, () => {
            loop.quit ();
            return GLib.Source.REMOVE;
        });
        loop.run ();
        assert_cmpint (project.item_count, CompareOperator.EQ, 20);
    }

    private void test_subitems_follow_the_store () {
        var project = make_project ("live-subitems");
        var parent = make_item (project, "sub-parent", 10);
        var first = make_item (project, "sub-1", 1, parent.id);
        make_item (project, "sub-2", 2, parent.id);
        make_item (project, "sub-other", 20);
        unowned Services.Store store = Services.Store.instance ();
        assert_cmpuint (store.get_subitems (parent).size, CompareOperator.EQ, 2);

        make_item (project, "sub-3", 3, parent.id);
        assert_cmpuint (store.get_subitems (parent).size, CompareOperator.EQ, 3);
        assert_cmpuint (store.get_subitems_uncomplete (parent).size, CompareOperator.EQ, 3);

        first.checked = true;
        first.completed_at = new GLib.DateTime.now_local ().to_string ();
        store.complete_item (first, false);
        assert_cmpuint (store.get_subitems (parent).size, CompareOperator.EQ, 3);
        assert_cmpuint (store.get_subitems_uncomplete (parent).size, CompareOperator.EQ, 2);

        store.get_subitems (parent).clear ();
        assert_cmpuint (store.get_subitems (parent).size, CompareOperator.EQ, 3);
        assert_cmpuint (store.get_subitems (store.get_item ("sub-other")).size, CompareOperator.EQ, 0);
    }

    private void test_subitems_follow_a_change_of_parent () {
        var project = make_project ("live-reparent");
        unowned Services.Store store = Services.Store.instance ();
        var first = make_item (project, "re-first", 1);
        var second = make_item (project, "re-second", 2);
        var child = make_item (project, "re-child", 3, first.id);
        assert_cmpuint (store.get_subitems (first).size, CompareOperator.EQ, 1);
        assert_cmpuint (store.get_subitems (second).size, CompareOperator.EQ, 0);

        child.parent_id = second.id;
        assert_cmpuint (store.get_subitems (first).size, CompareOperator.EQ, 0);
        assert_cmpuint (store.get_subitems (second).size, CompareOperator.EQ, 1);

        store.delete_item (child);
        assert_cmpuint (store.get_subitems (second).size, CompareOperator.EQ, 0);
    }

    private void test_store_finds_items_by_id () {
        var project = make_project ("live-by-id");
        unowned Services.Store store = Services.Store.instance ();
        var first = make_item (project, "id-first", 1);
        assert_true (store.get_item ("id-first") == first);
        assert_null (store.get_item ("id-nobody"));

        var later = make_item (project, "id-later", 2);
        assert_true (store.get_item ("id-later") == later);

        store.update_item_id ("id-later", "id-renamed");
        assert_true (store.get_item ("id-renamed") == later);
        assert_null (store.get_item ("id-later"));

        store.delete_item (first);
        assert_null (store.get_item ("id-first"));
        assert_true (store.get_item ("id-renamed") == later);
    }

    public void register_tests () {
        Test.add_func ("/core/store/counts_follow_a_burst_of_changes", test_counts_follow_a_burst_of_changes);
        Test.add_func ("/core/store/subitems_follow_the_store", test_subitems_follow_the_store);
        Test.add_func ("/core/store/subitems_follow_a_change_of_parent", test_subitems_follow_a_change_of_parent);
        Test.add_func ("/core/store/store_finds_items_by_id", test_store_finds_items_by_id);
    }
}
