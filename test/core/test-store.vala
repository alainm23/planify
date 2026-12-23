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

    private Objects.Reminder make_timer (Objects.Item item, string suffix) {
        return new Objects.Reminder () { id = item.id + "-" + suffix, item_id = item.id };
    }

    private void test_cold_store_registers_persisted_timer_once () {
        var item = make_item (make_project ("reminder-single-project"), "reminder-single", 0);
        var db = Services.Database.get_default ();
        var timer = make_timer (item, "main");
        var other = make_timer (item, "other");
        assert_true (db.insert_reminder (timer));
        assert_true (db.insert_reminder (other));

        var cold_store = new Services.Store ();
        cold_store.register_reminder (timer);
        assert_cmpint (cold_store.get_reminders_by_item (item).size, CompareOperator.EQ, 2);
        assert_true (cold_store.get_reminder (timer.id) == timer);
        assert_nonnull (cold_store.get_reminder (other.id));
        assert_true (db.delete_reminder (timer));
        assert_true (db.delete_reminder (other));
    }

    private void check_store_registers_persisted_batch (string state) {
        string prefix = "reminder-batch-" + state;
        var project = make_project (prefix + "-project");
        var item = make_item (project, prefix + "-item", 0);
        var other_item = make_item (project, prefix + "-other", 1);
        var db = Services.Database.get_default ();
        var other = make_timer (other_item, "unrelated");
        assert_true (db.insert_reminder (other));
        var store = new Services.Store ();
        if (state == "new") {
            assert_cmpint (store.get_reminders_by_item (item).size, CompareOperator.EQ, 0);
        }
        assert_true (db.insert_reminder (make_timer (item, "a")));
        assert_true (db.insert_reminder (make_timer (item, "b")));
        // Get the same independent instances supplied by the D-Bus item_added path.
        var incoming = db.get_reminders_by_item_id (item.id);
        assert_cmpint (incoming.size, CompareOperator.EQ, 2);

        if (state == "loaded") {
            var cached = store.get_reminders_by_item (item);
            assert_cmpint (cached.size, CompareOperator.EQ, 2);
            foreach (var timer in incoming) {
                assert_false (cached.contains (timer));
            }
        }
        var store_signals = new Gee.ArrayList<Objects.Reminder> ();
        var item_signals = new Gee.ArrayList<Objects.Reminder> ();
        bool index_complete = true;
        ulong store_signal = store.reminder_added.connect ((timer) => {
            store_signals.add (timer);
            var visible = store.get_reminders_by_item (item);
            index_complete = index_complete && visible.size == 2 && visible.contains_all (incoming);
        });
        ulong item_signal = item.reminder_added.connect ((timer) => item_signals.add (timer));
        store.register_persisted_reminders (incoming);
        assert_cmpint (store.get_reminders_by_item (item).size, CompareOperator.EQ, 2);
        assert_true (index_complete);
        assert_cmpint (store_signals.size, CompareOperator.EQ, 2);
        assert_cmpint (item_signals.size, CompareOperator.EQ, 2);
        for (int i = 0; i < incoming.size; i++) {
            assert_true (store.get_reminder (incoming[i].id) == incoming[i]);
            assert_true (store_signals[i] == incoming[i]);
            assert_true (item_signals[i] == incoming[i]);
        }
        assert_cmpint (store.get_reminders_by_item (other_item).size, CompareOperator.EQ, 1);
        store.disconnect (store_signal);
        item.disconnect (item_signal);
        foreach (var timer in incoming) {
            assert_true (db.delete_reminder (timer));
        }
        assert_true (db.delete_reminder (other));
    }

    private void test_store_registers_persisted_batch_cold () {
        check_store_registers_persisted_batch ("cold");
    }

    private void test_store_registers_persisted_batch_loaded () {
        check_store_registers_persisted_batch ("loaded");
    }

    private void test_store_registers_persisted_batch_new () {
        check_store_registers_persisted_batch ("new");
    }

    private void test_store_registers_reminder_before_persistence () {
        var project = make_project ("reminder-before-save-project");
        var item = new Objects.Item () { id = "reminder-before-save", project_id = project.id };
        var timer = make_timer (item, "unsaved");
        var store = new Services.Store ();
        var db = Services.Database.get_default ();
        int emitted = 0;
        store.reminder_added.connect (() => emitted++);
        store.register_reminder (timer);
        assert_true (store.get_reminders_by_item (item)[0] == timer);
        assert_cmpint (db.get_reminders_by_item_id (item.id).size, CompareOperator.EQ, 0);

        Services.Store.instance ().insert_item (item);
        assert_true (db.insert_reminder (timer));
        var ordinary = make_timer (item, "ordinary");
        store.insert_reminder (ordinary);
        assert_cmpint (store.get_reminders_by_item (item).size, CompareOperator.EQ, 2);
        assert_true (store.get_reminder (timer.id) == timer);
        assert_true (store.get_reminder (ordinary.id) == ordinary);
        assert_cmpint (emitted, CompareOperator.EQ, 2);
        assert_true (db.delete_reminder (timer));
        assert_true (db.delete_reminder (ordinary));
    }

    public void register_tests () {
        Test.add_func ("/core/store/counts_follow_a_burst_of_changes", test_counts_follow_a_burst_of_changes);
        Test.add_func ("/core/store/subitems_follow_the_store", test_subitems_follow_the_store);
        Test.add_func ("/core/store/subitems_follow_a_change_of_parent", test_subitems_follow_a_change_of_parent);
        Test.add_func ("/core/store/store_finds_items_by_id", test_store_finds_items_by_id);
        Test.add_func ("/core/store/cold_store_registers_persisted_timer_once", test_cold_store_registers_persisted_timer_once);
        Test.add_func ("/core/store/registers_persisted_batch_cold", test_store_registers_persisted_batch_cold);
        Test.add_func ("/core/store/registers_persisted_batch_loaded", test_store_registers_persisted_batch_loaded);
        Test.add_func ("/core/store/registers_persisted_batch_new", test_store_registers_persisted_batch_new);
        Test.add_func ("/core/store/registers_reminder_before_persistence", test_store_registers_reminder_before_persistence);
    }
}
