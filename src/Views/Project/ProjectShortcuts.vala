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
 *
 * Authored by: Alain M. <alainmh23@gmail.com>
 */

/*
 * Keyboard shortcuts of a project view: Ctrl+A and Escape for multi-select, actions on the
 * selected tasks, and moving between tasks with the arrows.
 *
 * Everything is static and works on the view each action gets: a lambda that captured the view
 * would keep it alive through its own controller (view → controller → action → view) and leak it.
 */

public class Views.ProjectShortcuts : GLib.Object {
    private delegate void SelectionAction (Views.Project view);

    public static Gtk.ShortcutController create_controller () {
        var controller = new Gtk.ShortcutController () {
            scope = Gtk.ShortcutScope.MANAGED,
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };

        add_shortcut (controller, "<Control>a", (view) => select_all_tasks (view));
        add_shortcut (controller, "Escape", (view) => end_multi_select (view));

        add_selection_shortcut (controller, "Delete", (view) => {
            view.multiselect_toolbar.delete_selected ();
        });
        add_selection_shortcut (controller, "<Control>Return", (view) => {
            view.multiselect_toolbar.complete_selected ();
        });
        add_selection_shortcut (controller, "<Control>KP_Enter", (view) => {
            view.multiselect_toolbar.complete_selected ();
        });
        add_selection_shortcut (controller, "t", (view) => {
            view.multiselect_toolbar.schedule_selected_today ();
        });
        add_selection_shortcut (controller, "1", (view) => {
            view.multiselect_toolbar.set_selected_priority (Constants.PRIORITY_1);
        });
        add_selection_shortcut (controller, "2", (view) => {
            view.multiselect_toolbar.set_selected_priority (Constants.PRIORITY_2);
        });
        add_selection_shortcut (controller, "3", (view) => {
            view.multiselect_toolbar.set_selected_priority (Constants.PRIORITY_3);
        });
        add_selection_shortcut (controller, "4", (view) => {
            view.multiselect_toolbar.set_selected_priority (Constants.PRIORITY_4);
        });

        add_shortcut (controller, "Up", (view) => move_task_focus (view, -1));
        add_shortcut (controller, "Down", (view) => move_task_focus (view, 1));

        add_shortcut (controller, "Left", (view) => move_task_column (view, -1));
        add_shortcut (controller, "Right", (view) => move_task_column (view, 1));

        return controller;
    }

    private delegate bool ViewAction (Views.Project view);

    private static void add_shortcut (Gtk.ShortcutController controller, string accelerator,
                                      owned ViewAction action) {
        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string (accelerator),
            new Gtk.CallbackAction ((widget, args) => {
                return action ((Views.Project) widget);
            })
        ));
    }

    private static void add_selection_shortcut (Gtk.ShortcutController controller, string accelerator,
                                                owned SelectionAction action) {
        add_shortcut (controller, accelerator, (view) => {
            if (!can_act_on_selection (view)) {
                return false;
            }

            action (view);
            return true;
        });
    }

    private static bool is_typing (Gtk.Widget? focus) {
        return focus is Gtk.Editable || focus is Gtk.TextView;
    }

    private static Gtk.Widget? get_focus (Views.Project view) {
        var window = view.get_root () as Gtk.Window;
        return window != null ? window.get_focus () : null;
    }

    private static bool select_all_tasks (Views.Project view) {
        if (!view.get_mapped () || is_typing (get_focus (view))) {
            return false;
        }

        var event_bus = Services.EventBus.get_default ();
        if (event_bus.multi_select_active_elsewhere (view)) {
            return false;
        }

        if (!event_bus.multi_select_enabled) {
            event_bus.begin_multi_select_from (view);
            view.project.show_multi_select = true;
        }

        view.multiselect_toolbar.select_tasks (get_tasks (view.tasks_container));
        return true;
    }

    private static bool end_multi_select (Views.Project view) {
        if (!view.get_mapped () || !Services.EventBus.get_default ().multi_select_active_in (view) ||
            is_typing (get_focus (view))) {
            return false;
        }

        view.clear_multi_select ();
        return true;
    }

    private static bool can_act_on_selection (Views.Project view) {
        return view.get_mapped () && Services.EventBus.get_default ().multi_select_active_in (view) &&
               view.multiselect_toolbar.has_selection && !is_typing (get_focus (view));
    }

    public static Gee.ArrayList<GLib.Object> get_tasks (Gtk.Revealer container) {
        var tasks = new Gee.ArrayList<GLib.Object> ();
        foreach (var row in get_visible_tasks (container)) {
            if (task_of (row) == row) {
                tasks.add (row);
            }
        }

        var list = container.child as Views.List;
        if (list != null) {
            tasks.add_all (list.open_rows ());
        }

        return tasks;
    }

    public static GLib.Object task_of (Layouts.ItemBase row) {
        var item_row = row as Layouts.ItemRow;
        return item_row != null && item_row.task_row != null ? (GLib.Object) item_row.task_row : row;
    }

    private static bool focus_task (Views.Project view, GLib.Object task) {
        if (task is Models.TaskRow) {
            return ((Views.List) view.tasks_container.child).focus_row ((Models.TaskRow) task);
        }

        return ((Gtk.Widget) task).grab_focus ();
    }

    private static Gee.ArrayList<Layouts.ItemBase> get_visible_tasks (Gtk.Widget container) {
        var rows = new Gee.ArrayList<Layouts.ItemBase> ();
        collect_visible_tasks (container, rows);
        return rows;
    }

    private static void collect_visible_tasks (Gtk.Widget widget, Gee.ArrayList<Layouts.ItemBase> rows) {
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            if (child is Layouts.ItemBase) {
                var row = (Layouts.ItemBase) child;
                if (row.get_mapped () && !row.item.checked) {
                    rows.add (row);
                }
            }

            collect_visible_tasks (child, rows);
        }
    }

    private static bool move_task_focus (Views.Project view, int step) {
        if (!view.get_mapped ()) {
            return false;
        }

        var window = view.get_root () as Gtk.Window;
        if (window == null) {
            return false;
        }

        var focus = window.get_focus ();
        if (is_typing (focus)) {
            return false;
        }

        if (focus != null && (focus.get_ancestor (typeof (Gtk.Popover)) != null ||
                              focus.get_ancestor (typeof (Adw.Dialog)) != null)) {
            return false;
        }

        bool outside = focus != null && focus != window && !focus.is_ancestor (view);
        if (outside && window.get_focus_visible ()) {
            return false;
        }

        var tasks = get_tasks (view.tasks_container);
        if (tasks.size == 0) {
            return false;
        }

        var current = focus != null && !outside ?
            focus.get_ancestor (typeof (Layouts.ItemBase)) as Layouts.ItemBase : null;
        if (current == null) {
            for (int i = 0; i < tasks.size; i++) {
                if (focus_task (view, tasks[step > 0 ? i : tasks.size - 1 - i])) {
                    window.set_focus_visible (true);
                    return true;
                }
            }

            return false;
        }

        int index = tasks.index_of (task_of (current));
        if (current.is_editing || index < 0) {
            return false;
        }

        int next = index + step;
        if (next >= 0 && next < tasks.size) {
            focus_task (view, tasks[next]);
        }

        return true;
    }

    private static bool move_task_column (Views.Project view, int step) {
        if (!view.get_mapped () || !(view.tasks_container.child is Views.Board)) {
            return false;
        }

        var focus = get_focus (view);
        if (focus == null || is_typing (focus) || !focus.is_ancestor (view)) {
            return false;
        }

        var current = focus as Layouts.ItemBase ??
            focus.get_ancestor (typeof (Layouts.ItemBase)) as Layouts.ItemBase;
        if (current == null || current.is_editing) {
            return false;
        }

        var columns = new Gee.ArrayList<Gee.ArrayList<Layouts.ItemBase>> ();
        Gtk.Widget? last_column = null;
        int column_index = -1;
        int row_index = -1;

        foreach (var row in get_visible_tasks (view.tasks_container)) {
            var column = row.get_ancestor (typeof (Layouts.SectionBoard));
            if (column == null) {
                continue;
            }

            if (column != last_column) {
                columns.add (new Gee.ArrayList<Layouts.ItemBase> ());
                last_column = column;
            }

            var tasks = columns[columns.size - 1];
            if (row == current) {
                column_index = columns.size - 1;
                row_index = tasks.size;
            }

            tasks.add (row);
        }

        if (column_index < 0) {
            return false;
        }

        int next = column_index + step;
        if (next >= 0 && next < columns.size) {
            var tasks = columns[next];
            tasks[int.min (row_index, tasks.size - 1)].grab_focus ();
        }

        return true;
    }
}
