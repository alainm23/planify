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

/**
 * CalDAV Sync Failure Tests: a failed sync must not leave a project stuck in its syncing state.
 */

namespace Planify.Tests.CalDAVSyncFailure {
    private async bool sync_unreachable_project (Objects.Project project) {
        // Nothing listens on port 1, so the first request fails right away.
        var client = new Services.CalDAV.CalDAVClient (new Soup.Session (), "http://127.0.0.1:1/", "user", "password");

        try {
            yield client.sync_tasklist (project, new GLib.Cancellable ());
        } catch (Error e) {
            return true;
        }

        return false;
    }

    private void test_failed_sync_clears_project_state () {
        var project = new Objects.Project ();
        project.name = "Unreachable";
        project.calendar_url = "http://127.0.0.1:1/calendar/";
        project.sync_id = "http://example.org/sync/1";

        bool failed = false;
        var loop = new MainLoop ();
        sync_unreachable_project.begin (project, (obj, res) => {
            failed = sync_unreachable_project.end (res);
            loop.quit ();
        });
        loop.run ();

        assert_true (failed);
        assert_false (project.loading);
        assert_false (project.freeze_update);
    }

    private void test_due_update_saves_once () {
        ScratchDatabase.open ();
        var store = Services.Store.instance ();
        var source = new Objects.Source ();
        source.id = "due-update-source";
        source.source_type = SourceType.CALDAV;
        source.data = new Objects.SourceCalDAVData () { server_url = "http://127.0.0.1:1/" };
        store.insert_source (source);
        var project = new Objects.Project ();
        project.id = "due-update-project";
        project.source_id = source.id;
        project.calendar_url = "http://127.0.0.1:1/calendar/";
        store.insert_project (project);
        var item = new Objects.Item ();
        item.id = "due-update-task";
        item.project_id = project.id;
        item.content = "Reschedule";
        item.due.date = "2099-01-21T09:00:00";
        store.insert_item (item);

        // Count saves before the offline queue can collapse two PUTs into one row.
        int saves = 0;
        ulong handler = item.loading_change.connect (() => {
            if (item.loading) {
                saves++;
            }
        });
        var settings = Services.Settings.get_default ().settings;
        bool previous = settings.get_boolean ("automatic-reminders-enabled");
        settings.set_boolean ("automatic-reminders-enabled", true);
        item.update_date (new GLib.DateTime.local (2099, 1, 22, 9, 0, 0));
        uint timeout = Timeout.add_seconds (10, () => {
            error ("Timed out waiting for the offline due update");
        });
        while (item.loading) {
            MainContext.default ().iteration (true);
        }
        GLib.Source.remove (timeout);
        item.disconnect (handler);
        settings.set_boolean ("automatic-reminders-enabled", previous);

        assert_cmpint (saves, CompareOperator.EQ, 1);
        assert_cmpint (item.reminders.size, CompareOperator.EQ, 1);
        assert_true (item.reminders[0].reminder_type == ReminderType.RELATIVE);
        var pending = Services.Database.get_default ().get_all_queue (source.id);
        assert_cmpint (pending.size, CompareOperator.EQ, 1);
        assert_cmpstr (pending[0].object_id, CompareOperator.EQ, item.id);
        Services.Database.get_default ().remove_queue (pending[0].uuid);
    }

    public void register_tests () {
        Test.add_func ("/core/caldav_sync_failure/due_update_saves_once", test_due_update_saves_once);
        Test.add_func ("/core/caldav_sync_failure/failed_sync_clears_project_state", test_failed_sync_clears_project_state);
    }
}
