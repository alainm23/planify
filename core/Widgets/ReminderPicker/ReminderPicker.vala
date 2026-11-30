/*
 * Copyright © 2025 Alain M. (https://github.com/alainm23/planify)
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
 * Authored by: Alain M. <alainmh23@gmail.com>
 */

public class Widgets.ReminderPicker.ReminderPicker : Gtk.Popover {
    public bool is_creating { get; construct; }

    private Layouts.HeaderItem reminders_view;
    private Widgets.Calendar.Calendar calendar;
    private Widgets.DateTimePicker.TimePicker time_picker;
    private Adw.NavigationView navigation_view;
    private Widgets.LoadingButton submit_button;
    private Gtk.Revealer error_revealer;
    private Gtk.Label error_label;

    private Gee.HashMap<string, Widgets.ReminderPicker.ReminderRow> reminders_map = new Gee.HashMap<string, Widgets.ReminderPicker.ReminderRow> ();
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();
    // Id del "deleted" de cada fila (clave: id del recordatorio).
    private Gee.HashMap<string, ulong> reminder_deleted_ids = new Gee.HashMap<string, ulong> ();

    public signal void reminder_added (Objects.Reminder reminder);
    public signal void reminder_deleted (Objects.Reminder reminder);

    public bool suggestions_view {
        set {
            if (value) {
                if (navigation_view.visible_page_tag != "suggestions") {
                    navigation_view.push_by_tag ("suggestions");
                }
            } else {
                navigation_view.pop_to_tag ("main");
            }
        }
    }

    public bool has_reminders {
        get {
            return reminders_map.size > 0;
        }
    }

    public ReminderPicker (bool is_creating = false) {
        Object (
            has_arrow: false,
            is_creating: is_creating,
            position: Gtk.PositionType.BOTTOM,
            width_request: 275
        );
    }

    ~ReminderPicker () {
        debug ("Destroying - Widgets.ReminderPicker.ReminderPicker\n");
    }

    construct {
        calendar = new Widgets.Calendar.Calendar () {
            vexpand = true,
            hexpand = true
        };

        time_picker = new Widgets.DateTimePicker.TimePicker () {
            hexpand = true,
            halign = Gtk.Align.END
        };

        navigation_view = new Adw.NavigationView ();
        navigation_view.add (build_main_page ());
        navigation_view.add (build_picker_page ());
        navigation_view.add (build_suggestions_page ());

        child = navigation_view;

        signal_map[closed.connect (() => {
            navigation_view.pop_to_tag ("main");
            if (submit_button != null) {
                submit_button.is_loading = false;
            }
        })] = this;
    }

    private Adw.NavigationPage build_main_page () {
        reminders_view = new Layouts.HeaderItem (_("Reminders"));
        reminders_view.reveal_child = true;
        reminders_view.placeholder_message = _("Your list of reminders will show up here. Add one by clicking the '+' button.");

        var add_button = new Gtk.Button.from_icon_name ("plus-large-symbolic") {
            valign = Gtk.Align.CENTER,
            css_classes = { "flat", "header-item-button" }
        };

        reminders_view.add_widget_end (add_button);

        var scrolled_window = new Gtk.ScrolledWindow () {
            hexpand = true,
            vexpand = true,
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            vscrollbar_policy = Gtk.PolicyType.NEVER,
            child = reminders_view
        };

        signal_map[add_button.clicked.connect (() => {
            calendar.date = new GLib.DateTime.now_local ();
            time_picker.time = new GLib.DateTime.now_local ().add_hours (1);

            hide_error ();

            navigation_view.push_by_tag ("picker");
        })] = add_button;

        return new Adw.NavigationPage.with_tag (scrolled_window, _("Reminders"), "main");
    }

    private Adw.NavigationPage build_picker_page () {
        var time_icon = new Gtk.Image.from_icon_name ("clock-symbolic");

        var time_label = new Gtk.Label (_("Time")) {
            css_classes = { "font-weight-500" }
        };

        var time_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            hexpand = true,
            margin_top = 6,
            margin_start = 12
        };

        time_box.append (time_icon);
        time_box.append (time_label);
        time_box.append (time_picker);

        submit_button = new Widgets.LoadingButton (LoadingButtonType.LABEL, _("Add Reminder")) {
            margin_top = 12,
            margin_start = 3,
            margin_end = 3,
            margin_bottom = 6,
            css_classes = { "suggested-action" }
        };

        error_label = new Gtk.Label ("") {
            halign = Gtk.Align.CENTER,
            wrap = true,
            css_classes = { "error", "caption" }
        };

        error_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = error_label,
            margin_top = 6,
            margin_start = 12,
            margin_end = 12
        };

        var main_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        main_box.append (calendar);
        main_box.append (new Gtk.Separator (Gtk.Orientation.VERTICAL) {
            margin_start = 9,
            margin_end = 6,
            margin_top = 6,
            margin_bottom = 6
        });
        main_box.append (time_box);
        main_box.append (error_revealer);
        main_box.append (submit_button);

        var toolbar_view = new Adw.ToolbarView () {
            content = main_box
        };

        toolbar_view.add_top_bar (new Adw.HeaderBar () {
            show_title = false,
            show_end_title_buttons = false,
        });

        signal_map[submit_button.clicked.connect (insert_reminder)] = submit_button;
        signal_map[time_picker.activated.connect (insert_reminder)] = time_picker;

        return new Adw.NavigationPage.with_tag (toolbar_view, _("Add Reminder"), "picker");
    }

    private Adw.NavigationPage build_suggestions_page () {
        var item_5m = new Widgets.ContextMenu.MenuItem (_("In 5 minutes"), "delay-symbolic");
        var item_15m = new Widgets.ContextMenu.MenuItem (_("In 15 minutes"), "delay-symbolic");
        var item_30m = new Widgets.ContextMenu.MenuItem (_("In 30 minutes"), "delay-symbolic");
        var item_1h = new Widgets.ContextMenu.MenuItem (_("In 1 hour"), "delay-symbolic");
        var item_3h = new Widgets.ContextMenu.MenuItem (_("In 3 hours"), "delay-symbolic");
        var item_6h = new Widgets.ContextMenu.MenuItem (_("In 6 hours"), "delay-symbolic");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (item_5m);
        menu_box.append (item_15m);
        menu_box.append (item_30m);
        menu_box.append (item_1h);
        menu_box.append (item_3h);
        menu_box.append (item_6h);

        signal_map[item_5m.clicked.connect (() => {
            var datetime = new GLib.DateTime.now_local ().add_minutes (5);
            _insert_reminder (datetime, datetime, true);
        })] = item_5m;

        signal_map[item_15m.clicked.connect (() => {
            var datetime = new GLib.DateTime.now_local ().add_minutes (15);
            _insert_reminder (datetime, datetime, true);
        })] = item_15m;

        signal_map[item_30m.clicked.connect (() => {
            var datetime = new GLib.DateTime.now_local ().add_minutes (30);
            _insert_reminder (datetime, datetime, true);
        })] = item_30m;

        signal_map[item_1h.clicked.connect (() => {
            var datetime = new GLib.DateTime.now_local ().add_hours (1);
            _insert_reminder (datetime, datetime, true);
        })] = item_1h;

        signal_map[item_3h.clicked.connect (() => {
            var datetime = new GLib.DateTime.now_local ().add_hours (3);
            _insert_reminder (datetime, datetime, true);
        })] = item_3h;

        signal_map[item_6h.clicked.connect (() => {
            var datetime = new GLib.DateTime.now_local ().add_hours (6);
            _insert_reminder (datetime, datetime, true);
        })] = item_6h;

        return new Adw.NavigationPage.with_tag (menu_box, _("Suggestions"), "suggestions");
    }

    private void insert_reminder () {
        if (calendar.date == null || time_picker.time == null) {
            return;
        }

        _insert_reminder (calendar.date, time_picker.time);
    }

    private void _insert_reminder (GLib.DateTime date, GLib.DateTime time, bool is_suggestion = false) {
        var datetime = Utils.Datetime.get_datetime_no_seconds (date, time);

        if (datetime.compare (new GLib.DateTime.now_local ()) <= 0) {
            if (!is_suggestion) {
                show_error (_("Choose a time in the future"));
            }

            if (submit_button != null) {
                submit_button.is_loading = false;
            }
            return;
        }

        if (has_reminder_at (datetime)) {
            if (!is_suggestion) {
                show_error (_("You already have a reminder at that time"));
            }

            if (submit_button != null) {
                submit_button.is_loading = false;
            }
            return;
        }

        hide_error ();

        var reminder = new Objects.Reminder ();
        reminder.due.date = Utils.Datetime.get_todoist_datetime_format (datetime);

        reminder_added (reminder);

        if (is_suggestion) {
            popdown ();
            return;
        }

        navigation_view.pop_to_tag ("main");
        if (submit_button != null) {
            submit_button.is_loading = false;
        }
    }

    private bool has_reminder_at (GLib.DateTime datetime) {
        foreach (Widgets.ReminderPicker.ReminderRow row in reminders_map.values) {
            if (row.reminder.datetime.compare (datetime) == 0) {
                return true;
            }
        }

        return false;
    }

    private void show_error (string message) {
        if (error_label != null) {
            error_label.label = message;
        }

        if (error_revealer != null) {
            error_revealer.reveal_child = true;
        }
    }

    private void hide_error () {
        if (error_revealer != null) {
            error_revealer.reveal_child = false;
        }
    }

    public void set_reminders (Gee.ArrayList<Objects.Reminder> reminders) {
        clear ();

        foreach (Objects.Reminder reminder in reminders) {
            add_reminder (reminder);
        }
    }

    public void clear () {
        foreach (string id in reminders_map.keys.to_array ()) {
            disconnect_reminder_row (id);
        }

        reminders_view.clear ();
        reminders_map.clear ();
    }

    public void add_reminder (Objects.Reminder reminder) {
        if (reminders_map.has_key (reminder.id) || has_reminder_at (reminder.datetime)) {
            return;
        }

        reminders_map[reminder.id] = new Widgets.ReminderPicker.ReminderRow (reminder);

        reminder_deleted_ids[reminder.id] = reminders_map[reminder.id].deleted.connect (() => {
            if (!is_creating) {
                reminder.delete ();
            } else {
                delete_reminder (reminder);
            }

            reminder_deleted (reminder);
        });

        reminders_view.add_child (reminders_map[reminder.id]);
    }

    public void delete_reminder (Objects.Reminder reminder) {
        if (reminders_map.has_key (reminder.id)) {
            disconnect_reminder_row (reminder.id);
            reminders_map[reminder.id].hide_destroy ();
            reminders_map.unset (reminder.id);
        }
    }

    // Desconecta la fila antes de soltarla: después se libera, y desconectarla
    // en clean_up () (como antes, vía signal_map) leía memoria liberada.
    private void disconnect_reminder_row (string id) {
        if (reminder_deleted_ids.has_key (id)) {
            reminders_map[id].disconnect (reminder_deleted_ids[id]);
            reminder_deleted_ids.unset (id);
        }
    }

    public Gee.ArrayList<Objects.Reminder> reminders () {
        Gee.ArrayList<Objects.Reminder> return_value = new Gee.ArrayList<Objects.Reminder> ();

        foreach (Widgets.ReminderPicker.ReminderRow row in reminders_map.values) {
            return_value.add (row.reminder);
        }

        return return_value;
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        foreach (string id in reminders_map.keys.to_array ()) {
            disconnect_reminder_row (id);
        }

        if (calendar != null) {
            calendar.clean_up ();
        }

        if (time_picker != null) {
            time_picker.clean_up ();
        }

        foreach (Gtk.ListBoxRow row in reminders_view.get_children ()) {
            (row as Widgets.ReminderPicker.ReminderRow).clean_up ();
        }
    }
}
