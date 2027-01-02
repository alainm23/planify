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

public class Widgets.MultiSelectToolbar : Adw.Bin {
    public Objects.Project? project { get; construct; default = null; }

    private Gtk.Label size_label;
    private Widgets.ScheduleButton schedule_button;
    private Widgets.DeadlineButton deadline_button;
    private Gtk.Button move_button;
    private Widgets.LabelPicker.LabelButton label_button;
    private Widgets.PriorityButton priority_button;
    private Gtk.MenuButton menu_button;
    private Widgets.LoadingButton done_button;
    private Widgets.ContextMenu.MenuItem complete_item;
    private Widgets.ContextMenu.MenuItem note_item;
    private Widgets.ContextMenu.MenuItem copy_item;
    private Widgets.ContextMenu.MenuItem delete_item;

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();
    public Gee.HashMap<string, Objects.Item> items_selected = new Gee.HashMap<string, Objects.Item> ();
    public Gee.HashMap<string, Objects.Label> labels = new Gee.HashMap<string, Objects.Label> ();
    private Gee.HashMap<string, Objects.Label> _initial_labels = new Gee.HashMap<string, Objects.Label> ();
    public signal void closed ();
    
    private const int MAX_PARENT_DEPTH = 1000;

    Objects.Source? _labels_source = null;
    public Objects.Source? labels_source {
        get {
            return _labels_source;
        }

        set {
            _labels_source = value;
            label_button.visible = value != null;
            if (value != null) {
                label_button.source = value;
            }
        }
    }

    public bool has_selection {
        get {
            return items_selected.size > 0;
        }
    }

    public MultiSelectToolbar (Objects.Project project) {
        Object (
            project: project,
            hexpand: true,
            valign: Gtk.Align.END
        );
    }

    public MultiSelectToolbar.across_projects () {
        Object (
            hexpand: true,
            valign: Gtk.Align.END
        );
    }

    construct {
        css_classes = { "sidebar" };

        size_label = new Gtk.Label ("0") {
            css_classes = { "font-bold", "card" },
            width_request = 32,
            height_request = 24,
            valign = Gtk.Align.CENTER,
            margin_end = 6
        };

        schedule_button = new Widgets.ScheduleButton () {
            sensitive = false,
            visible_clear_button = false,
            visible_no_date = true,
            show_label = false
        };

        deadline_button = new Widgets.DeadlineButton () {
            sensitive = false
        };

        move_button = new Gtk.Button.from_icon_name ("arrow3-right-symbolic") {
            sensitive = false,
            tooltip_text = _ ("Move to Project"),
        };
        move_button.add_css_class ("flat");

        label_button = new Widgets.LabelPicker.LabelButton () {
            sensitive = false
        };
        labels_source = project != null ? project.source : null;

        priority_button = new Widgets.PriorityButton () {
            sensitive = false
        };

        priority_button.set_priority (Constants.PRIORITY_4);

        menu_button = new Gtk.MenuButton () {
            css_classes = { "flat" },
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            icon_name = "view-more-symbolic",
            tooltip_text = _("More Actions"),
            popover = build_menu_popover ()
        };

        done_button = new Widgets.LoadingButton.with_icon ("window-close-symbolic") {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            tooltip_text = _ ("Done"),
            css_classes = { "circular" }
        };

        // Icons only: the bar is measured even while hidden, so it has to fit the narrowest window.
        var content_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_top = 9,
            margin_bottom = 9,
            margin_start = 6,
            margin_end = 6
        };

        content_box.append (size_label);
        content_box.append (schedule_button);
        content_box.append (move_button);
        content_box.append (label_button);
        content_box.append (priority_button);
        content_box.append (deadline_button);
        content_box.append (menu_button);
        content_box.append (done_button);
        
        child = content_box;

        var event_bus = Services.EventBus.get_default ();

        signal_map[event_bus.select_item.connect ((_row) => {
            var row = (Layouts.ItemBase) _row;
            if (row.get_root () != get_root ()) {
                return;
            }

            if (items_selected.has_key (row.item.id)) {
                items_selected.unset (row.item.id);
                row.select_row (false);
            } else {
                items_selected[row.item.id] = row.item;
                row.select_row (true);
            }

            check_labels ();
            check_select_bar ();
        })] = event_bus;

        signal_map[event_bus.unselect_item.connect ((_row) => {
            var row = (Layouts.ItemBase) _row;
            if (row.get_root () != get_root ()) {
                return;
            }

            if (items_selected.has_key (row.item.id)) {
                items_selected.unset (row.item.id);
                row.select_row (false);
            }

            check_labels ();
            check_select_bar ();
        })] = event_bus;

        signal_map[event_bus.unselect_all.connect (() => {
            unselect_all ();
        })] = event_bus;

        done_button.clicked.connect (() => {
            unselect_all ();
        });

        schedule_button.duedate_changed.connect (() => {
            set_datetime (schedule_button.duedate);
        });

        deadline_button.date_selected.connect ((date) => {
            set_deadline (date);
        });

        move_button.clicked.connect (() => {
            var dialog = new Dialogs.ProjectPicker.ProjectPicker.for_projects ();

            if (project != null) {
                dialog.project = project;
            }
            dialog.show_sections = true;

            dialog.destination_selected.connect ((destination, section_id) => {
                move (destination, section_id);
            });

            dialog.present (this);
        });

        label_button.picker_opened.connect ((active) => {
            if (active) {
                _initial_labels = new Gee.HashMap<string, Objects.Label> ();
                foreach (var entry in labels.entries) {
                    _initial_labels[entry.key] = entry.value;
                }
            }
        });

        label_button.labels_changed.connect ((new_labels) => {
            apply_label_changes (new_labels);
        });

        priority_button.changed.connect ((priority) => {
            set_priority (priority);
        });
    }

    public void select_tasks (Gee.List<GLib.Object> tasks) {
        foreach (GLib.Object task in tasks) {
            if (task is Models.TaskRow) {
                var row = (Models.TaskRow) task;
                row.selected = true;
                items_selected[row.item.id] = row.item;
            } else {
                ((Layouts.ItemBase) task).select_in_multi_select ();
            }
        }

        check_labels ();
        check_select_bar ();
    }

    public void mark_selected (Gee.List<GLib.Object> tasks) {
        foreach (GLib.Object task in tasks) {
            var row = task as Models.TaskRow;
            if (row != null) {
                row.selected = items_selected.has_key (row.item.id);
            }
        }
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }
        signal_map.clear ();

        schedule_button.clean_up ();
        label_button.clean_up ();
        priority_button.clean_up ();
        items_selected.clear ();
        labels.clear ();
        _initial_labels.clear ();
    }

    private void update_items (Gee.ArrayList<Objects.Item> objects) {
        var todoist_batches = new Gee.HashMap<string, Gee.ArrayList<Objects.Item>> ();

        foreach (Objects.Item item in objects) {
            var source_type = item.project.source_type;
            if (source_type == SourceType.LOCAL || source_type == SourceType.CALDAV ||
                source_type == SourceType.GOOGLE_TASKS) {
                item.update_async ("");
            } else if (source_type == SourceType.TODOIST) {
                if (!todoist_batches.has_key (item.project.source_id)) {
                    todoist_batches[item.project.source_id] = new Gee.ArrayList<Objects.Item> ();
                }

                todoist_batches[item.project.source_id].add (item);
            }
        }

        int pending = todoist_batches.size;
        done_button.is_loading = pending > 0;
        foreach (var batch in todoist_batches.values) {
            Services.Todoist.get_default ().update_items.begin (batch, (obj, res) => {
                Services.Todoist.get_default ().update_items.end (res);

                foreach (Objects.Item item in batch) {
                    item.update_local ();
                }

                if (--pending == 0) {
                    done_button.is_loading = false;
                }
            });
        }

        unselect_all ();
    }

    private void set_datetime (Objects.DueDate duedate) {
        Gee.ArrayList<Objects.Item> objects = new Gee.ArrayList<Objects.Item> ();
        foreach (string key in items_selected.keys) {
            var item = items_selected[key];
            item.update_due (duedate);
            objects.add (item);
        }

        update_items (objects);
    }

    private void set_deadline (GLib.DateTime? date) {
        Gee.ArrayList<Objects.Item> objects = new Gee.ArrayList<Objects.Item> ();

        foreach (string key in items_selected.keys) {
            var item = items_selected[key];
            item.set_deadline_from_picker (date);
            objects.add (item);
        }

        update_items (objects);
    }

    private void update_deadline_button () {
        Objects.Item? first = null;
        bool same = true;
        bool any = false;

        foreach (Objects.Item item in items_selected.values) {
            any = any || item.has_deadline;

            if (first == null) {
                first = item;
            } else if (!first.same_deadline_day (item)) {
                same = false;
            }
        }

        deadline_button.datetime = same && first != null ? first.deadline_datetime : null;
        deadline_button.visible_delete = any;
    }

    private void set_priority (int priority) {
        Gee.ArrayList<Objects.Item> objects = new Gee.ArrayList<Objects.Item> ();

        foreach (string key in items_selected.keys) {
            var item = items_selected[key];

            if (item.priority != priority) {
                item.priority = priority;

                objects.add (item);
            }
        }

        update_items (objects);
    }

    private void apply_label_changes (Gee.HashMap<string, Objects.Label> new_labels) {
        // Labels added by the user
        var added = new Gee.HashMap<string, Objects.Label> ();
        foreach (var entry in new_labels.entries) {
            if (!_initial_labels.has_key (entry.key)) {
                added[entry.key] = entry.value;
            }
        }

        // Labels removed by the user
        var removed = new Gee.ArrayList<string> ();
        foreach (var entry in _initial_labels.entries) {
            if (!new_labels.has_key (entry.key)) {
                removed.add (entry.key);
            }
        }

        if (added.size == 0 && removed.size == 0) {
            return;
        }

        Gee.ArrayList<Objects.Item> objects = new Gee.ArrayList<Objects.Item> ();
        foreach (string key in items_selected.keys) {
            var item = items_selected[key];

            foreach (var entry in added.entries) {
                item.add_label_if_not_exists (entry.value);
            }

            foreach (var label_id in removed) {
                item.delete_item_label (label_id);
            }

            objects.add (item);
        }

        update_items (objects);
    }

    private Gtk.Popover build_menu_popover () {
        complete_item = new Widgets.ContextMenu.MenuItem (_ ("Mark as Completed"), "check-round-outline-symbolic");

        note_item = new Widgets.ContextMenu.MenuItem (_ ("Use as a Note"), "paper-symbolic") {
            secondary_text = "N"
        };

        copy_item = new Widgets.ContextMenu.MenuItem (_ ("Copy to Clipboard"), "edit-copy-symbolic") {
            sensitive = false
        };

        delete_item = new Widgets.ContextMenu.MenuItem (_ ("Delete"), "user-trash-symbolic") {
            sensitive = false
        };
        delete_item.add_css_class ("menu-item-danger");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (complete_item);
        menu_box.append (note_item);
        menu_box.append (copy_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (delete_item);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            child = menu_box,
            position = TOP
        };

        complete_item.clicked.connect (complete_selected);

        note_item.clicked.connect (() => {
            menu_button.popover.popdown ();
            toggle_selected_note ();
        });

        copy_item.clicked.connect (() => {
            var text = new StringBuilder ();
            foreach (string key in items_selected.keys) {
                var item = items_selected[key];
                text.append (item.to_clipboard_text ());
                text.append ("\n\n");
            }

            Gdk.Clipboard clipboard = Gdk.Display.get_default ().get_clipboard ();
            clipboard.set_text (text.str);

            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (
                    GLib.ngettext (
                        "%d task copied to clipboard",
                        "%d tasks copied to clipboard",
                        items_selected.size
                    ).printf (items_selected.size)
                )
            );

            menu_button.popover.popdown ();
        });

        delete_item.clicked.connect (delete_selected);

        return popover;
    }

    public void complete_selected () {
        if (Services.Settings.get_default ().settings.get_boolean ("task-complete-tone")) {
            Util.get_default ().play_audio ();
        }

        foreach (Objects.Item item in items_selected.values.to_array ()) {
            complete.begin (item);
        }

        unselect_all ();
    }

    private static async void complete (Objects.Item item) {
        if (item.checked) {
            return;
        }

        if (item.due.is_recurring && !item.due.is_recurrency_end) {
            yield item.update_next_recurrency ();
            return;
        }

        string old_completed_at = item.completed_at;
        item.checked = true;
        item.completed_at = new GLib.DateTime.now_local ().to_string ();

        HttpResponse response = yield item.complete_item (false);
        if (response.status) {
            if (!item.project.show_completed) {
                Services.EventBus.get_default ().send_task_completed_toast (item.project_id);
            }

            return;
        }

        item.checked = false;
        item.completed_at = old_completed_at;
        Services.Store.instance ().objects_changed (typeof (Objects.Item));
        if (response.error_code != 412) {
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
        }
    }

    private bool all_selected_are_notes () {
        foreach (Objects.Item item in items_selected.values) {
            if (item.item_type != ItemType.NOTE) {
                return false;
            }
        }

        return items_selected.size > 0;
    }

    public void toggle_selected_note () {
        var item_type = all_selected_are_notes () ? ItemType.TASK : ItemType.NOTE;

        foreach (Objects.Item item in items_selected.values.to_array ()) {
            if (item.checked || item.item_type == item_type) {
                continue;
            }

            item.item_type = item_type;
            item.update_local ();
        }

        check_select_bar ();
    }

    public void set_selected_priority (int priority) {
        priority_button.set_priority (priority);
        set_priority (priority);
    }

    public void schedule_selected_today () {
        var today = new GLib.DateTime.now_local ();
        Gee.ArrayList<Objects.Item> objects = new Gee.ArrayList<Objects.Item> ();

        foreach (string key in items_selected.keys) {
            var item = items_selected[key];
            var duedate = item.due.duplicate ();
            var current = item.due.datetime;

            GLib.DateTime date;
            if (current != null && Utils.Datetime.has_time (current)) {
                date = new GLib.DateTime.local (
                    today.get_year (), today.get_month (), today.get_day_of_month (),
                    current.get_hour (), current.get_minute (), 0
                );
            } else {
                date = Utils.Datetime.get_date_only (today);
            }

            duedate.date = Utils.Datetime.get_todoist_datetime_format (date);
            item.update_due (duedate);
            objects.add (item);
        }

        update_items (objects);
    }

    public void delete_selected () {
        if (items_selected.size == 0) {
            return;
        }

        string title = _ ("Delete To-Do");
        string message = _ ("Are you sure you want to delete this to-do?");
        if (items_selected.size > 0) {
            title = GLib.ngettext (
                "Delete %d To-Do",
                "Delete %d To-Dos",
                items_selected.size
            ).printf (items_selected.size);

            message = GLib.ngettext (
                "Are you sure you want to delete this %d to-do?",
                "Are you sure you want to delete these %d to-dos?",
                items_selected.size
            ).printf (items_selected.size);
        }

        var dialog = new Adw.AlertDialog (title, message);

        dialog.body_use_markup = true;
        dialog.add_response ("cancel", _ ("Cancel"));
        dialog.add_response ("delete", _ ("Delete"));
        dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present (this);

        dialog.response.connect ((response) => {
            if (response == "delete") {
                foreach (string key in items_selected.keys) {
                    items_selected[key].delete_item ();
                }

                unselect_all ();
            }
        });
    }

    private void unselect_all () {
        items_selected.clear ();
        labels.clear ();
        check_select_bar ();
        closed ();
    }

    private void check_select_bar () {
        bool active = items_selected.size > 0;
        foreach (Objects.Item item in items_selected.values) {
            if (item.checked) {
                active = false;
                break;
            }
        }

        size_label.label = items_selected.size.to_string ();
        schedule_button.sensitive = active;
        deadline_button.sensitive = active;
        update_deadline_button ();
        move_button.sensitive = active;
        priority_button.sensitive = active;
        label_button.sensitive = active;
        complete_item.sensitive = active;
        note_item.sensitive = active;
        note_item.title = all_selected_are_notes () ? _("Use as a Task") : _("Use as a Note");

        // Completed tasks can still be copied and deleted.
        copy_item.sensitive = items_selected.size > 0;
        delete_item.sensitive = items_selected.size > 0;
    }

    private void check_labels () {
        labels.clear ();
        foreach (var entry in items_selected.entries) {
            foreach (Objects.Label label in entry.value.get_labels_list ()) {
                if (!labels.has_key (label.id)) {
                    labels[label.id] = label;
                }
            }
        }

        Gee.ArrayList<Objects.Label> _labels = new Gee.ArrayList<Objects.Label> ();
        foreach (Objects.Label label in labels.values) {
            _labels.add (label);
        }

        label_button.labels = _labels;
    }

    private bool has_selected_ancestor (Objects.Item item) {
        var parent = item.parent;
        for (int depth = 0; parent != null && depth < MAX_PARENT_DEPTH; depth++) {
            if (items_selected.has_key (parent.id)) {
                return true;
            }

            parent = parent.parent;
        }

        return false;
    }

    // section_id only applies to tasks of the same account; others move without a section.
    public void move (Objects.Project project, string section_id = "") {
        int count = items_selected.size;
        bool skipped_deck = false;

        foreach (string key in items_selected.keys) {
            var item = items_selected[key];

            if (has_selected_ancestor (item)) {
                continue;
            }

            string project_id = project.id;

            // Moving a task between a Nextcloud Deck board and a non-Deck
            // project isn't supported yet (Deck boards are CalDAV sources with
            // no real calendar collection). Skip those items instead of firing
            // a malformed request at the server.
            if (item.project.is_deck != project.is_deck) {
                skipped_deck = true;
                continue;
            }

            if (item.project.source_id != project.source_id) {
                Util.get_default ().move_backend_type_item.begin (item, project, "", false);
            } else {
                if (item.project_id != project_id || item.section_id != section_id) {
                    item.move (project, section_id, false);
                }
            }
        }

        if (skipped_deck) {
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (
                    _("Moving tasks to or from a Nextcloud Deck board isn't supported yet"), 3
                )
            );
            unselect_all ();
            return;
        }

        string message = GLib.ngettext (
                "%d task moved to %s",
                "%d tasks moved to %s",
                count
            ).printf (count, GLib.Markup.escape_text (project.name));

        Services.EventBus.get_default ().send_toast (
            Util.get_default ().create_toast (message)
        );

        unselect_all ();
    }
}
