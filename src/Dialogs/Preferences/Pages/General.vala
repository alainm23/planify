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

public class Dialogs.Preferences.Pages.General : Dialogs.Preferences.Pages.BasePage {
    public General (Adw.PreferencesDialog preferences_dialog) {
        Object (
            preferences_dialog: preferences_dialog,
            title: _("General")
        );
    }

    ~General () {
        debug ("Destroying - Dialogs.Preferences.Pages.General\n");
    }

    construct {
        var settings = Services.Settings.get_default ().settings;

        // Tasks
        var tasks_position_row = build_combo_row (
            _("New Task Position"), null, { _("Start"), _("End") }, "new-tasks-position"
        );

        var default_priority_row = build_combo_row (
            _("Default Priority"), null,
            { _("Priority 1"), _("Priority 2"), _("Priority 3"), _("None") }, "default-priority"
        );

        var complete_tasks_model = new Gtk.StringList (null);
        complete_tasks_model.append (_("Complete Instantly"));
        complete_tasks_model.append (_("Complete with Undo"));

        var complete_tasks_row = new Widgets.ComboWrapRow () {
            title = _("Task Completion"),
            subtitle = _("Choose how tasks behave when marked as complete"),
            model = complete_tasks_model,
            selected = settings.get_enum ("complete-task")
        };

        signal_map[complete_tasks_row.notify["selected"].connect (() => {
            settings.set_enum ("complete-task", (int) complete_tasks_row.selected);
        })] = complete_tasks_row;

        var tasks_group = new Adw.PreferencesGroup () {
            title = _("Tasks")
        };
        tasks_group.add (tasks_position_row);
        tasks_group.add (default_priority_row);
        tasks_group.add (complete_tasks_row);
        tasks_group.add (build_switch_row (_("Cross Out Completed Tasks"), null, "underline-completed-tasks"));
        tasks_group.add (build_switch_row (
            _("Always Show Completed Sub-Tasks"),
            _("Keep all completed subtasks visible without collapsing them"),
            "always-show-completed-subtasks"
        ));
        tasks_group.add (build_switch_row (
            _("Task Complete Tone"), _("Play a sound when tasks are completed"), "task-complete-tone"
        ));

        // Task details
        var attention_at_one = build_switch_row (
            _("Single Task Focus Mode"),
            _("Allow only one task to be expanded at a time in list view"),
            "attention-at-one"
        );
        // Tasks don't expand in the list when they open in the sidebar.
        settings.bind ("open-task-sidebar", attention_at_one, "sensitive", GLib.SettingsBindFlags.INVERT_BOOLEAN);

        var details_group = new Adw.PreferencesGroup () {
            title = _("Task Details")
        };
        details_group.add (build_switch_row (
            _("Open Tasks in Sidebar View"),
            _("Always display task details in the sidebar instead of expanding in list view."),
            "open-task-sidebar"
        ));
        details_group.add (build_switch_row (
            _("Always Show Details Sidebar"),
            _("Keep the details sidebar always visible for faster task navigation, without repeatedly opening and closing it"),
            "always-show-details-sidebar"
        ));
        details_group.add (attention_at_one);
        details_group.add (build_switch_row (
            _("Enable Markdown Formatting"), _("Toggle Markdown support for tasks on or off"),
            "enable-markdown-formatting"
        ));
        details_group.add (build_switch_row (
            _("Enable Spell Checking"), _("Check spelling in task descriptions and notes"),
            "spell-checking-enabled"
        ));

        // Reminders
        var reminders_model = new Gtk.StringList (null);
        reminders_model.append (_("At due time"));
        reminders_model.append (_("10 minutes before"));
        reminders_model.append (_("30 minutes before"));
        reminders_model.append (_("45 minutes before"));
        reminders_model.append (_("1 hour before"));
        reminders_model.append (_("2 hours before"));
        reminders_model.append (_("3 hours before"));

        var reminders_comborow = new Adw.ComboRow () {
            title = _("Remind Me"),
            model = reminders_model,
            selected = settings.get_enum ("automatic-reminders")
        };

        signal_map[reminders_comborow.notify["selected"].connect (() => {
            settings.set_enum ("automatic-reminders", (int) reminders_comborow.selected);
        })] = reminders_comborow;

        // Its own switch turns automatic reminders on, and shows when they're added.
        var reminders_row = new Adw.ExpanderRow () {
            title = _("Automatic Reminders"),
            subtitle = _("Add a reminder before the task’s due time by default"),
            show_enable_switch = true,
            expanded = settings.get_boolean ("automatic-reminders-enabled")
        };
        reminders_row.add_row (reminders_comborow);
        settings.bind ("automatic-reminders-enabled", reminders_row, "enable-expansion", GLib.SettingsBindFlags.DEFAULT);

        var reminders_group = new Adw.PreferencesGroup () {
            title = _("Reminders")
        };
        reminders_group.add (reminders_row);

        // Date and time
        var datetime_group = new Adw.PreferencesGroup () {
            title = _("Date and Time")
        };
        datetime_group.add (build_combo_row (_("Clock Format"), null, { _("24h"), _("12h") }, "clock-format"));
        datetime_group.add (build_combo_row (
            _("Start of the Week"), null,
            { _("Sunday"), _("Monday"), _("Tuesday"), _("Wednesday"), _("Thursday"), _("Friday"), _("Saturday") },
            "start-week"
        ));
        datetime_group.add (build_switch_row (
            _("Smart Date Recognition"),
            _("Automatically detect dates like \"tomorrow\" or \"next week\""),
            "smart-date-recognition"
        ));

        // System
        var system_group = new Adw.PreferencesGroup () {
            title = _("System")
        };

#if WITH_LIBPORTAL
        system_group.add (build_switch_row (
            _("Run on Startup"), _("Launch Planify automatically when you start your computer"), "run-on-startup"
        ));
        system_group.add (build_switch_row (
            _("Run in Background"), _("Keep Planify running in the system tray when closing the window"),
            "run-in-background"
        ));
#endif

        system_group.add (new Adw.ActionRow () {
            title = _("GNOME Shell Search"),
            subtitle = _("Search tasks and projects directly from GNOME Shell. Enable it in Settings → Search")
        });

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12) {
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 12,
            margin_top = 6
        };
        content_box.append (tasks_group);
        content_box.append (details_group);
        content_box.append (reminders_group);
        content_box.append (datetime_group);
        content_box.append (system_group);

        var scrolled_window = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            hexpand = true,
            vexpand = true,
            child = content_box
        };

        var toolbar_view = new Adw.ToolbarView () {
            content = scrolled_window
        };
        toolbar_view.add_top_bar (new Adw.HeaderBar ());

        child = toolbar_view;

        destroy.connect (() => {
            clean_up ();
        });
    }

    // A switch bound to the boolean setting @key.
    private Adw.SwitchRow build_switch_row (string title, string? subtitle, string key) {
        var row = new Adw.SwitchRow () {
            title = title
        };

        if (subtitle != null) {
            row.subtitle = subtitle;
        }

        Services.Settings.get_default ().settings.bind (key, row, "active", GLib.SettingsBindFlags.DEFAULT);
        return row;
    }

    // A combo row for the enum setting @key; @options are in the enum's order.
    private Adw.ComboRow build_combo_row (string title, string? subtitle, string[] options, string key) {
        var settings = Services.Settings.get_default ().settings;

        var row = new Adw.ComboRow () {
            title = title,
            model = new Gtk.StringList (options),
            selected = settings.get_enum (key)
        };

        if (subtitle != null) {
            row.subtitle = subtitle;
        }

        signal_map[row.notify["selected"].connect (() => {
            settings.set_enum (key, (int) row.selected);
        })] = row;

        return row;
    }

    public override void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}
