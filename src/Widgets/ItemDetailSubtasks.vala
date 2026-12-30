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

public class Widgets.ItemDetailSubtasks : Adw.Bin {
    private Objects.Item item_parent;
    private Models.TaskList? tasks = null;
    private Widgets.ListBoxBinder? binder = null;

    private Gtk.ListBox listbox;
    private Gtk.Revealer main_revealer;
    public Widgets.LoadingButton add_button;

    public bool reveal_child {
        get {
            return main_revealer.reveal_child;
        }

        set {
            main_revealer.reveal_child = value;
        }
    }

    ~ItemDetailSubtasks () {
        debug ("Destroying - Widgets.ItemDetailSubtasks\n");
    }

    construct {
        var sub_tasks_title = new Gtk.Label (_ ("Sub-tasks")) {
            css_classes = { "heading", "h4" }
        };

        add_button = new Widgets.LoadingButton.with_icon ("plus-large-symbolic", 16) {
            css_classes = { "flat" },
            hexpand = true,
            halign = END,
            tooltip_text = _("Add Subtask")
        };
        add_button.clicked.connect (prepare_new_item);

        var sub_tasks_header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            margin_start = 9,
            margin_end = 9
        };
        sub_tasks_header.append (sub_tasks_title);
        sub_tasks_header.append (add_button);

        listbox = new Gtk.ListBox () {
            valign = Gtk.Align.START,
            activate_on_single_click = true,
            selection_mode = Gtk.SelectionMode.SINGLE,
            hexpand = true,
            css_classes = { "listbox-background" },
            margin_start = 6,
            margin_end = 9
        };
        listbox.set_placeholder (get_placeholder ());

        var main_grid = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            hexpand = true,
            margin_start = 3
        };
        main_grid.append (sub_tasks_header);
        main_grid.append (listbox);

        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = main_grid
        };

        child = main_revealer;
    }

    public void present_item (Objects.Item item) {
        clean_up ();
        item_parent = item;

        tasks = new Models.TaskList (fill_tasks);
        tasks.follow_project (item.project);
        binder = new Widgets.ListBoxBinder (listbox, tasks, create_card, release_card);
    }

    private void fill_tasks (Models.TaskList list) {
        list.add_cards (Models.TaskList.subtasks_of (item_parent));
    }

    private Gtk.Widget create_card (GLib.Object row) {
        return new Layouts.ItemBoard ((Models.TaskRow) row);
    }

    private void release_card (Gtk.Widget card) {
        ((Layouts.ItemBoard) card).clean_up ();
    }

    private void prepare_new_item () {
        var dialog = new Dialogs.QuickAdd ();
        dialog.for_base_object (item_parent);
        dialog.present (this);
    }

    public void clean_up () {
        if (tasks == null) {
            return;
        }

        binder.unbind ();
        binder = null;
        tasks.close ();
        tasks = null;
    }

    private Gtk.Widget get_placeholder () {
        var message_label = new Gtk.Label (_ ("No subtasks added yet. Get started!")) {
            wrap = true,
            justify = Gtk.Justification.CENTER,
            hexpand = true,
            vexpand = true,
            margin_top = 24,
            margin_start = 24,
            margin_end = 24,
            margin_bottom = 24
        };

        var placeholder_grid = new Adw.Bin () {
            hexpand = true,
            vexpand = true,
            margin_top = 6,
            margin_start = 3,
            margin_end = 3,
            margin_bottom = 6,
            child = message_label
        };
        placeholder_grid.add_css_class ("card");

        return placeholder_grid;
    }
}
