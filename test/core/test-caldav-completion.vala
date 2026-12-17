// SPDX-License-Identifier: GPL-3.0-or-later

namespace Planify.Tests.CalDAVCompletion {
    private const string URL = "https://example.invalid/tasks/task.ics";
    private const string ORIGINAL = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Test//EN\r\n" +
        "BEGIN:VTODO\r\nUID:task\r\nSUMMARY:Task\r\nDESCRIPTION:Original\r\nSTATUS:NEEDS-ACTION\r\n" +
        "BEGIN:VALARM\r\nACTION:DISPLAY\r\nDESCRIPTION:Reminder\r\nTRIGGER:-PT15M\r\nEND:VALARM\r\n" +
        "END:VTODO\r\nEND:VCALENDAR\r\n";

    // Only the transport is replaced. A second PUT with the new ETag would
    // succeed here and overwrite both changes made by the other client.
    private class Client : Services.CalDAV.CalDAVClient {
        public string remote = ORIGINAL.replace ("Original", "Changed").replace ("-PT15M", "-PT5M");
        public string etag = "\"new\"";
        public int puts;
        public int gets;
        public bool offline;
        public bool fail_get;
        public Objects.Item? reopened;
        public string detail = "";

        public Client () {
            base (new Soup.Session (), "https://example.invalid/", "", "");
        }

        protected override async HttpResponse send_request (string method, string url, string content_type,
                string? body, string? depth, GLib.Cancellable? cancellable, Soup.Status[] expected_statuses,
                HashTable<string,string>? extra_headers = null) throws Error {
            assert_cmpstr (url, CompareOperator.EQ, URL);
            if (method == "GET") {
                gets++;
                if (fail_get) throw new IOError.NOT_CONNECTED ("Unavailable");
                if (reopened != null) reopened.checked = false;
                return new HttpResponse () { status = true, data = remote, etag = etag };
            }

            assert_cmpstr (method, CompareOperator.EQ, "PUT");
            puts++;
            string tag = extra_headers.lookup ("If-Match");
            if (puts == 1) assert_cmpstr (tag, CompareOperator.EQ, "\"old\"");
            if (offline) throw new IOError.NOT_CONNECTED ("Unavailable");
            if (tag != etag) throw new IOError.FAILED ("PUT failed: HTTP 412 Precondition Failed\n" + detail);
            remote = body;
            return new HttpResponse () { status = true, etag = "\"saved\"" };
        }
    }

    private Objects.Item task () {
        ScratchDatabase.open ();
        var store = Services.Store.instance ();
        if (store.get_project ("completion-project") == null) {
            var source = new Objects.Source () { id = "completion-source", source_type = SourceType.CALDAV };
            source.data = new Objects.SourceCalDAVData () { server_url = "https://example.invalid/" };
            store.insert_source (source);
            store.insert_project (new Objects.Project () { id = "completion-project", source_id = source.id });
        }
        var item = new Objects.Item.from_vtodo (ORIGINAL, URL, "completion-project");
        item.extra_data = Util.generate_extra_data (URL, "\"old\"", ORIGINAL);
        item.checked = true;
        return item;
    }

    private HttpResponse complete (Client client, Objects.Item item, bool completion_only = true) {
        var loop = new MainLoop ();
        HttpResponse? response = null;
        client.complete_item.begin (item, completion_only, (obj, res) => {
            response = client.complete_item.end (res);
            loop.quit ();
        });
        loop.run ();
        return response;
    }

    private void check_conflict (Client client, bool already_done = false) {
        var item = task ();
        string cached = item.extra_data;
        string remote = client.remote;
        var result = complete (client, item);
        assert_cmpint (client.puts, CompareOperator.EQ, 1);
        assert_cmpint (client.gets, CompareOperator.EQ, 1);
        assert_cmpstr (client.remote, CompareOperator.EQ, remote);
        assert_cmpstr (item.extra_data, CompareOperator.EQ, cached);
        assert_false (result.offline);
        assert_true (result.status == already_done);
        if (!already_done) {
            assert_cmpint (result.error_code, CompareOperator.EQ, 412);
            assert_true (result.error != "");
        }
        assert_cmpint (Services.Database.get_default ().get_all_queue (item.project.source_id).size, CompareOperator.EQ, 0);
    }

    private void concurrent_edit () {
        check_conflict (new Client ());
    }

    private void already_completed () {
        var client = new Client ();
        client.remote = client.remote.replace ("NEEDS-ACTION", "COMPLETED");
        check_conflict (client, true);
        var item = task ();
        var changed = new Client () { remote = client.remote, reopened = item };
        assert_cmpint (complete (changed, item).error_code, CompareOperator.EQ, 412);
        check_conflict (new Client () { remote = client.remote.replace ("UID:task", "UID:other") });
        check_conflict (new Client () { remote = client.remote.replace ("STATUS:", "PERCENT-COMPLETE:20\r\nSTATUS:") });
    }

    private void mixed_update () {
        var item = task ();
        item.description = "Another edit";
        var client = new Client ();
        client.remote = client.remote.replace ("NEEDS-ACTION", "COMPLETED");
        var result = complete (client, item, false);
        assert_false (result.status);
        assert_cmpint (result.error_code, CompareOperator.EQ, 412);
        assert_cmpint (client.puts, CompareOperator.EQ, 1);
        assert_cmpint (client.gets, CompareOperator.EQ, 0);
        assert_true (client.remote.contains ("DESCRIPTION:Changed"));
    }

    private void reopen_conflict () {
        var item = task ();
        item.checked = false;
        var client = new Client ();
        client.remote = client.remote.replace ("NEEDS-ACTION", "COMPLETED");
        var result = complete (client, item);
        assert_false (result.status);
        assert_cmpint (result.error_code, CompareOperator.EQ, 412);
        assert_cmpint (client.puts, CompareOperator.EQ, 1);
        assert_cmpint (client.gets, CompareOperator.EQ, 0);
    }

    private void failed_refresh () {
        check_conflict (new Client () { fail_get = true });
        check_conflict (new Client () { remote = "" });
        check_conflict (new Client () { detail = "Earlier HTTP 503" });
    }

    private void success () {
        var client = new Client () { remote = ORIGINAL, etag = "\"old\"" };
        var item = task ();
        assert_true (complete (client, item).status);
        assert_cmpint (client.puts, CompareOperator.EQ, 1);
        assert_cmpint (client.gets, CompareOperator.EQ, 0);
        assert_true (client.remote.contains ("STATUS:COMPLETED"));
        assert_cmpstr (item.etag, CompareOperator.EQ, "\"saved\"");
        assert_cmpstr (item.calendar_data, CompareOperator.EQ, client.remote);
    }

    private void offline () {
        var item = task ();
        var client = new Client () { offline = true };
        var result = complete (client, item);
        assert_true (result.status && result.offline);
        assert_cmpint (client.puts, CompareOperator.EQ, 1);
        assert_cmpint (client.gets, CompareOperator.EQ, 0);
        assert_cmpstr (item.etag, CompareOperator.EQ, "\"old\"");
        var db = Services.Database.get_default ();
        var pending = db.get_all_queue (item.project.source_id);
        assert_cmpint (pending.size, CompareOperator.EQ, 1);
        db.remove_queue (pending[0].uuid);
    }

    public void register_tests () {
        Test.add_func ("/core/caldav_completion/concurrent_edit", concurrent_edit);
        Test.add_func ("/core/caldav_completion/already_completed", already_completed);
        Test.add_func ("/core/caldav_completion/mixed_update", mixed_update);
        Test.add_func ("/core/caldav_completion/reopen_conflict", reopen_conflict);
        Test.add_func ("/core/caldav_completion/failed_refresh", failed_refresh);
        Test.add_func ("/core/caldav_completion/success", success);
        Test.add_func ("/core/caldav_completion/offline", offline);
    }
}
