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

    public void register_tests () {
        Test.add_func ("/core/store/counts_follow_a_burst_of_changes", test_counts_follow_a_burst_of_changes);
    }
}
