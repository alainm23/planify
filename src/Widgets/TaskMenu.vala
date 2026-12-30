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

public class Widgets.TaskMenu : Gtk.Popover {
    // Not owned: the row keeps the menu.
    public unowned Layouts.ItemBase row { get; construct; }

    private Gtk.Box menu_box;
    private Objects.Item item;

    public TaskMenu (Layouts.ItemBase row) {
        Object (
            row: row,
            has_arrow: false,
            halign: Gtk.Align.START,
            width_request: 275
        );
    }

    ~TaskMenu () {
        debug ("Destroying - Widgets.TaskMenu\n");
    }

    construct {
        item = row.item;

        menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_top = 3,
            margin_bottom = 3
        };
        child = menu_box;

        var now = new GLib.DateTime.now_local ();

        add_entry (_("Complete"), "check-round-outline-symbolic").activate_item.connect (row.toggle_checked);
        add_entry (_("Edit"), "edit-symbolic").activate_item.connect (() => {
            Services.EventBus.get_default ().open_item_from (row, item);
        });
        add_separator ();

        var today_item = add_entry (_("Today"), "star-outline-thick-symbolic");
        today_item.secondary_text = now.format ("%a");
        today_item.activate_item.connect (() => {
            item.update_date (Utils.Datetime.get_date_only (new GLib.DateTime.now_local ()));
        });

        var tomorrow_item = add_entry (_("Tomorrow"), "month-symbolic");
        tomorrow_item.secondary_text = now.add_days (1).format ("%a");
        tomorrow_item.activate_item.connect (() => {
            item.update_date (Utils.Datetime.get_date_only (new GLib.DateTime.now_local ().add_days (1)));
        });

        add_entry (_("Pick a Date"), "month-symbolic").activate_item.connect (() => {
            pick_date (item, row);
        });

        if (item.has_due) {
            add_entry (_("No Date"), "cross-large-circle-filled-symbolic").activate_item.connect (() => {
                item.update_due (new Objects.DueDate ());
            });
        }
        add_separator ();

        add_entry (item.pinned ? _("Unpin") : _("Pin"), "pin-symbolic").activate_item.connect (() => {
            item.update_pin (!item.pinned);
        });
        add_entry (_("Move"), "arrow3-right-symbolic").activate_item.connect (() => {
            pick_project (item, row);
        });
        add_entry (_("Labels"), "tag-outline-symbolic").activate_item.connect (() => {
            pick_labels (item, row);
        });
        add_separator ();

        if (row.can_add_subtasks) {
            add_entry (_("Add Subtask"), "plus-large-symbolic").activate_item.connect (row.add_subtask);
        }

        add_entry (_("Duplicate"), "tabs-stack-symbolic").activate_item.connect (() => {
            Util.get_default ().duplicate_item.begin (item, item.project_id, item.section_id, item.parent_id);
        });
        add_separator ();

        var delete_item = add_entry (_("Delete Task"), "user-trash-symbolic");
        delete_item.add_css_class ("menu-item-danger");
        delete_item.activate_item.connect (() => {
            row.delete_request ();
        });
    }

    private Widgets.ContextMenu.MenuItem add_entry (string title, string icon_name) {
        var entry = new Widgets.ContextMenu.MenuItem (title, icon_name);
        menu_box.append (entry);
        return entry;
    }

    private void add_separator () {
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
    }

    // Static, so that the dialogs keep the task: the menu is gone and the row can show another one by then.
    private static void pick_date (Objects.Item item, Gtk.Widget parent) {
        var date_picker = new Dialogs.DatePicker (_("Pick a Date"));
        if (item.has_due) {
            date_picker.datetime = item.due.datetime;
        }

        date_picker.date_changed.connect ((picker) => {
            if (picker.datetime != null) {
                item.update_date (Utils.Datetime.get_date_only (picker.datetime));
            }

            picker.clean_up ();
        });
        date_picker.present (parent);
    }

    private static void pick_project (Objects.Item item, Gtk.Widget parent) {
        var dialog = item.project.is_inbox_project ?
            new Dialogs.ProjectPicker.ProjectPicker.for_projects () :
            new Dialogs.ProjectPicker.ProjectPicker.for_source (item.source);

        dialog.project = item.project;
        dialog.show_sections = true;
        dialog.current_section_id = item.section_id;
        dialog.destination_selected.connect ((project, section_id) => {
            Utils.TaskUtils.move_to_project (item, project, section_id);
        });
        dialog.present (parent);
    }

    private static void pick_labels (Objects.Item item, Gtk.Widget parent) {
        var dialog = new Dialogs.LabelPicker (LabelPickerType.FILTER_AND_CREATE) {
            button_text = _("Apply")
        };

        dialog.add_labels (item.source);
        dialog.labels = item.labels;
        dialog.labels_changed.connect ((labels) => {
            item.update_labels (labels);
        });
        dialog.present (parent);
    }
}
