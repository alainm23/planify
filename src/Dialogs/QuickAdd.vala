/*
 * Copyright © 2023 Alain M. (https://github.com/alainm23/planify)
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

public class Dialogs.QuickAdd : Adw.Dialog {
    public Objects.Item item { get; construct; }

    private Layouts.QuickAddCore quick_add_widget;

    public int position {
        set {
            quick_add_widget.position = value;
        }

        get {
            return quick_add_widget.position;
        }
    }

    private Gee.HashMap<ulong, GLib.Object> signal_map = new Gee.HashMap<ulong, GLib.Object> ();

    public QuickAdd () {
        Object (
            content_width: 550
        );
    }

    ~QuickAdd () {
        debug ("Destroying - Dialogs.QuickAdd\n");
    }

    construct {
        // In AUTO mode a window narrower than content_width turns the dialog into a bottom
        // sheet that covers the window. Floating, it shrinks to fit; mobile keeps the sheet.
        if (!Services.EventBus.get_default ().mobile_mode) {
            presentation_mode = Adw.DialogPresentationMode.FLOATING;
        }

        Services.EventBus.get_default ().disconnect_all_accels ();

        quick_add_widget = new Layouts.QuickAddCore ();
        child = quick_add_widget;

        signal_map[quick_add_widget.hide_destroy.connect (() => {
            close ();
        })] = quick_add_widget;

        signal_map[quick_add_widget.add_item_db.connect ((add_item_db))] = quick_add_widget;

        signal_map[quick_add_widget.parent_can_close.connect ((active) => {
            Timeout.add (250, () => {
                can_close = active;
                return GLib.Source.REMOVE;
            });
        })] = quick_add_widget;

        signal_map[quick_add_widget.error.connect ((response) => {
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            close ();
        })] = quick_add_widget;

        closed.connect (() => {
            clean_up ();
            Services.EventBus.get_default ().connect_all_accels ();
        });
    }

    private void add_item_db (Objects.Item item, Gee.ArrayList<Objects.Reminder> reminders) {
        Services.Store.instance ().insert_item (item);

        foreach (Objects.Reminder reminder in reminders) {
            if (item.project.source_type == SourceType.CALDAV && !item.project.is_deck) {
                // Already attached to the item and uploaded with it by QuickAddCore
                Services.Database.get_default ().insert_reminder (reminder);
            } else {
                item.add_reminder (reminder);
            }
        }

        if (Services.Settings.get_default ().get_boolean ("automatic-reminders-enabled") && item.has_time) {
            var auto_reminder = new Objects.Reminder ();
            auto_reminder.item_id = item.id;
            auto_reminder.id = Util.get_default ().generate_id (auto_reminder);
            auto_reminder.mm_offset = Util.get_reminders_mm_offset ();
            auto_reminder.reminder_type = ReminderType.RELATIVE;
            item.add_reminder (auto_reminder);
        }

        Services.EventBus.get_default ().update_section_sort_func (item.project_id, item.section_id, false);
        quick_add_widget.added_successfully ();
    }

    public void update_content (string content = "") {
        quick_add_widget.update_content (content);
    }

    public void set_project (Objects.Project project) {
        quick_add_widget.for_project (project);
    }

    public void set_due (GLib.DateTime date) {
        quick_add_widget.set_due (date);
    }

    public void set_priority (int priority) {
        quick_add_widget.set_priority (priority);
    }

    public void set_pinned (bool pinned) {
        quick_add_widget.set_pinned (pinned);
    }

    public void for_base_object (Objects.BaseObject base_object) {
        if (base_object is Objects.Project) {
            quick_add_widget.for_project (base_object as Objects.Project);
        } else if (base_object is Objects.Section) {
            quick_add_widget.for_section (base_object as Objects.Section);
        } else if (base_object is Objects.Item) {
            quick_add_widget.for_parent (base_object as Objects.Item);
        }
    }

    public void set_labels (Gee.HashMap<string, Objects.Label> new_labels) {
        quick_add_widget.set_labels (new_labels);
    }

    public void set_new_task_position (NewTaskPosition value) {
        quick_add_widget.new_task_position = value;
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        if (quick_add_widget != null) {
            quick_add_widget.clean_up ();
        }
    }
}
