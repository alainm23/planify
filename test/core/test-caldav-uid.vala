// SPDX-License-Identifier: GPL-3.0-or-later

namespace Planify.Tests.CalDAVUid {
    private class Client : Services.CalDAV.CalDAVClient {
        public Client () {
            base (new Soup.Session (), "https://example.invalid/", "", "");
        }

        public void receive (Objects.Project project, string uid, string title, bool duplicate = false, string properties = "") {
            var xml = new StringBuilder ("<d:multistatus xmlns:d='DAV:' xmlns:c='urn:ietf:params:xml:ns:caldav'>");
            for (int i = 0; i < (duplicate ? 2 : 1); i++) {
                xml.append_printf ("<d:response><d:href>%s%d.ics</d:href><d:propstat><d:prop>" +
                    "<d:getetag>%s</d:getetag><c:calendar-data>BEGIN:VCALENDAR\nVERSION:2.0\nPRODID:-//test//EN\n" +
                    "BEGIN:VTODO\nUID:%s\nDTSTAMP:20300101T000000Z\nSUMMARY:%s\n%sEND:VTODO\nEND:VCALENDAR\n" +
                    "</c:calendar-data></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>",
                    project.calendar_url, i, uid, uid, title, properties);
            }
            xml.append ("</d:multistatus>");
            try {
                var report = new Services.CalDAV.WebDAVMultiStatus.from_string (xml.str);
                var loop = new MainLoop ();
                apply_item_report.begin (project, report, null, (obj, res) => {
                    apply_item_report.end (res);
                    loop.quit ();
                });
                loop.run ();
            } catch (Error e) {
                error ("Invalid test report: %s", e.message);
            }
        }
    }

    private Objects.Project calendar (string id, string source_id) {
        var project = new Objects.Project ();
        project.id = id;
        project.source_id = source_id;
        project.backend_type = SourceType.CALDAV;
        project.calendar_url = "https://example.invalid/" + id + "/";
        Services.Store.instance ().insert_project (project);
        return project;
    }

    private void test_collision () {
        ScratchDatabase.open ();
        var client = new Client ();
        var first = calendar ("uid-first", "uid-account");
        var second = calendar ("uid-second", "uid-account");
        var store = Services.Store.instance ();
        var db = Services.Database.get_default ();
        const string UID = "uid-collision";
        client.receive (first, UID, "Original");
        var original = store.get_item (UID);
        string cached = original.extra_data;
        int queued = db.get_all_queue ().size;
        second.sync_id = "discovery";
        client.receive (second, UID, "Copy");
        assert_cmpstr (second.sync_id, CompareOperator.EQ, "");
        assert_false (second.freeze_update);
        assert_cmpstr (original.project_id, CompareOperator.EQ, first.id);
        assert_cmpstr (original.content, CompareOperator.EQ, "Original");
        assert_cmpstr (original.extra_data, CompareOperator.EQ, cached);
        assert_cmpstr (db.get_item_by_id (UID).extra_data, CompareOperator.EQ, cached);
        assert_cmpint (db.get_all_queue ().size, CompareOperator.EQ, queued);
    }

    private void test_source_boundary () {
        ScratchDatabase.open ();
        var client = new Client ();
        var first = calendar ("uid-source-list", "uid-account-a");
        var other = calendar ("uid-other-list", "uid-account-b");
        const string UID = "uid-across-sources";
        client.receive (first, UID, "First");
        other.calendar_url = first.calendar_url;
        client.receive (other, UID, "Other account");
        var stored = Services.Store.instance ().get_item (UID);
        assert_cmpstr (stored.content, CompareOperator.EQ, "First");
    }

    private void test_same_batch () {
        ScratchDatabase.open ();
        var client = new Client ();
        var project = calendar ("uid-batch", "uid-account");
        project.sync_id = "discovery";
        client.receive (project, "uid-batch-task", "Task", true);
        assert_cmpint (Services.Store.instance ().get_items_by_project (project).size, CompareOperator.EQ, 1);
        assert_cmpstr (project.sync_id, CompareOperator.EQ, "");
    }

    private void test_update_and_retry () {
        ScratchDatabase.open ();
        var client = new Client ();
        var first = calendar ("uid-old", "uid-account");
        var second = calendar ("uid-new", "uid-account");
        var store = Services.Store.instance ();
        const string UID = "uid-retry";
        client.receive (first, UID, "Original");
        client.receive (second, UID, "Destination");
        client.receive (second, "uid-other", "Unrelated");
        assert_cmpstr (store.get_item ("uid-other").project_id, CompareOperator.EQ, second.id);
        first.sync_id = "keep";
        client.receive (first, UID, "Updated");
        assert_cmpstr (first.sync_id, CompareOperator.EQ, "keep");
        assert_cmpstr (store.get_item (UID).content, CompareOperator.EQ, "Updated");

        // Once the old list has reported removal, retrying the destination works.
        store.delete_item (store.get_item (UID));
        client.receive (second, UID, "Destination");
        assert_cmpstr (store.get_item (UID).project_id, CompareOperator.EQ, second.id);
        assert_cmpstr (store.get_item (UID).content, CompareOperator.EQ, "Destination");
    }

    private void test_foreign_parent () {
        ScratchDatabase.open ();
        var client = new Client ();
        var first = calendar ("uid-parent-list", "uid-account");
        var second = calendar ("uid-child-list", "uid-account");
        client.receive (first, "uid-parent", "Parent");
        client.receive (second, "uid-child", "Child");
        second.sync_id = "discovery";
        client.receive (second, "uid-child", "Changed", false, "RELATED-TO:uid-parent\n");
        var child = Services.Store.instance ().get_item ("uid-child");
        assert_cmpstr (child.parent_id, CompareOperator.EQ, "");
        assert_cmpstr (child.content, CompareOperator.EQ, "Child");
        assert_cmpstr (second.sync_id, CompareOperator.EQ, "");
    }

    public void register_tests () {
        Test.add_func ("/core/caldav_uid/foreign_parent", test_foreign_parent);
        Test.add_func ("/core/caldav_uid/same_batch", test_same_batch);
        Test.add_func ("/core/caldav_uid/source_boundary", test_source_boundary);
        Test.add_func ("/core/caldav_uid/update_and_retry", test_update_and_retry);
        Test.add_func ("/core/caldav_uid/collision", test_collision);
    }
}
