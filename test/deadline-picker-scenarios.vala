// SPDX-License-Identifier: GPL-3.0-only

namespace PlanifyDeadlinePickerTests {
    private const string MARKER = "X-PLANIFY-DUE-IS-DEADLINE:TRUE";
    private delegate bool WidgetMatches (Gtk.Widget widget);

    private Gtk.Widget? find_widget (Gtk.Widget root, WidgetMatches matches) {
        if (matches (root)) {
            return root;
        }
        for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var match = find_widget (child, matches);
            if (match != null) {
                return match;
            }
        }
        return null;
    }

    private void wait_until (GLib.SourceFunc ready) {
        int64 limit = get_monotonic_time () + 5 * TimeSpan.SECOND;
        while (!ready () && get_monotonic_time () < limit) {
            MainContext.default ().iteration (false);
            Thread.usleep (1000);
        }
        assert_true (ready ());
    }

    private Objects.Item read_saved (Objects.Item item, string? deadline) {
        wait_until (() => !item.loading);
        var saved = Services.Database.get_default ().get_item_by_id (item.id);
        assert_nonnull (saved);
        assert_cmpstr (saved.deadline_date, CompareOperator.EQ, item.deadline_date);
        var data = saved.to_vtodo ();
        var todo = ICal.Parser.parse_string (data).get_first_component (ICal.ComponentKind.VTODO_COMPONENT);
        var due = todo.get_first_property (ICal.PropertyKind.DUE_PROPERTY);
        assert_null (todo.get_first_property (ICal.PropertyKind.DTSTART_PROPERTY));
        assert_cmpstr (due?.as_ical_string ()?.strip (), CompareOperator.EQ, deadline);
        assert_true (data.contains (MARKER) == (deadline != null));
        return saved;
    }

    private void test_row () {
        string url = "http://127.0.0.1:1/deadlines/";
        var store = Services.Store.instance ();
        var source = new Objects.Source () {
            id = "deadline-source", source_type = SourceType.CALDAV,
            data = new Objects.SourceCalDAVData () { server_url = url }
        };
        var project = new Objects.Project () {
            id = "deadline-project", name = "Deadlines", source_id = source.id, calendar_url = url
        };
        store.insert_source (source);
        store.insert_project (project);
        string calendar = ("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//test//EN\r\nBEGIN:VTODO\r\n" +
            "UID:deadline-row\r\nSUMMARY:Imported task\r\nDUE:20991217T000000\r\n%s\r\n" +
            "END:VTODO\r\nEND:VCALENDAR\r\n").printf (MARKER);
        var item = new Objects.Item.from_vtodo (calendar, url + "deadline-row.ics", project.id);
        store.insert_item (item);
        assert_false (item.has_due);
        item.description = "Unrelated edit";
        item.update_async ();
        assert_cmpstr (read_saved (item, "DUE:20991217T000000").description, CompareOperator.EQ, "Unrelated edit");

        var row = new Layouts.ItemRow (item);
        // The owning list normally refreshes its row on each save.
        ulong refresh = item.updated.connect (() => row.update_request ());
        var list = new Gtk.ListBox ();
        list.append (row);
        var window = new Gtk.Window () { child = list, default_width = 900, default_height = 800 };
        window.present ();
        row.edit = true;
        var picker = find_widget (row, (widget) => widget is Widgets.DeadlineButton &&
            ((Widgets.DeadlineButton) widget).button_type == BUTTON_DETAIL);
        assert_nonnull (picker);
        var menu = (Gtk.MenuButton) find_widget (picker, (widget) => widget is Gtk.MenuButton);
        assert_nonnull (menu);
        wait_until (() => menu.get_mapped () && menu.get_width () > 0);
        menu.popup ();
        wait_until (() => menu.popover.get_mapped () && menu.popover.get_width () > 0);
        var day = (Widgets.Calendar.CalendarDay) find_widget (menu.popover, (widget) => {
            var cell = widget as Widgets.Calendar.CalendarDay;
            return cell != null && cell.get_mapped () && cell.date.format ("%F") == "2099-12-17";
        });
        assert_nonnull (day);
        assert_true (day.child.is_sensitive ());
        ((Gtk.Button) day.child).clicked ();
        read_saved (item, "DUE;VALUE=DATE:20991217");

        menu.popup ();
        var remove = (Gtk.Button) find_widget (menu.popover, (widget) => widget is Gtk.Button &&
            ((Gtk.Button) widget).label == _("Delete"));
        assert_nonnull (remove);
        wait_until (() => remove.get_mapped () && remove.get_width () > 0);
        assert_true (remove.is_sensitive ());
        remove.clicked ();
        read_saved (item, null);
        item.disconnect (refresh);
        row.clean_up ();
        window.destroy ();
    }

    public int run (ref unowned string[] args) {
        Test.init (ref args);
        if (!Gtk.init_check ()) {
            return 77;
        }
        Adw.init ();
        string? data_home = Environment.get_variable ("XDG_DATA_HOME");
        assert_true (data_home != null && data_home.has_suffix ("/ui-deadline-picker/test-core-data"));
        string app_dir = data_home + "/io.github.alainm23.planify";
        DirUtils.create_with_parents (app_dir, 0700);
        FileUtils.remove (app_dir + "/database.db");
        Services.Database.get_default ().init_database ();
        var app = Planify.instance;
        Services.Settings.get_default ().settings.set_boolean ("spell-checking-enabled", false);
        Test.add_func ("/ui/deadline_picker/row", test_row);
        return Test.run ();
    }
}
