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

public class Utils.TaskUtils {
    /*
     * The old_* values are only needed for Google Tasks, to tell if the task changed list,
     * section or parent. A null value means it didn't change.
     */
    public static void update_single_item_order (Gtk.ListBox listbox, Layouts.ItemBase moved_row, int new_index,
                                                 string? old_project_id = null, string? old_section_id = null,
                                                 string? old_parent_id = null) {
        var rows = new Gee.ArrayList<Layouts.ItemBase> ();
        for (int i = 0; i < Util.get_default ().get_children (listbox).length (); i++) {
            var row = (Layouts.ItemBase) listbox.get_row_at_index (i);
            if (row != null) {
                rows.add (row);
            }
        }

        Layouts.ItemBase? prev = null;
        Layouts.ItemBase? next = null;

        if (new_index > 0) {
            prev = rows.get (new_index - 1);
        }
        if (new_index < rows.size - 1) {
            next = rows.get (new_index + 1);
        }

        if (prev == null && next != null) {
            moved_row.item.child_order = (int) (next.item.child_order - 1000);
        } else if (prev != null && next == null) {
            moved_row.item.child_order = prev.item.child_order + 1000;
        } else if (prev != null && next != null) {
            moved_row.item.child_order = (int) ((prev.item.child_order + next.item.child_order) / 2);
        } else {
            moved_row.item.child_order = 1000;
        }

        // Google keeps the order on its server: one move request carries the new parent and position.
        if (moved_row.item.project.source_type == SourceType.GOOGLE_TASKS) {
            if (prev != null && next != null && moved_row.item.child_order == prev.item.child_order) {
                normalize_orders (rows);
            }

            send_google_move.begin (moved_row.item, prev != null ? prev.item.id : "",
                                    old_project_id, old_section_id, old_parent_id);
            Services.EventBus.get_default ().item_reordered (moved_row, moved_row.item);
            return;
        }

        moved_row.item.update_async ();

        if (prev != null && next != null && moved_row.item.child_order == prev.item.child_order) {
            normalize_orders (rows);
        }

        Services.EventBus.get_default ().item_reordered (moved_row, moved_row.item);
    }

    public static void normalize_orders (Gee.ArrayList<Layouts.ItemBase> rows) {
        int spacing = 1000;
        int order = spacing;
        var saved_together = new Gee.ArrayList<Objects.Item> ();

        foreach (Layouts.ItemBase row in rows) {
            row.item.child_order = order;
            order += spacing;

            // Todoist and CalDAV send each task to their server, so it's per task instead of a batch
            var source_type = row.item.project.source_type;
            if (source_type == SourceType.LOCAL || source_type == SourceType.GOOGLE_TASKS) {
                saved_together.add (row.item);
            } else {
                row.item.update_async ();
            }
        }

        Services.Store.instance ().save_items_order (saved_together);
    }

    private static async void send_google_move (Objects.Item item, string previous_id, string? old_project_id,
                                                string? old_section_id, string? old_parent_id) {
        string from_list_id = old_project_id ?? item.project_id;
        string to_list_id = from_list_id != item.project_id ? item.project_id : "";

        item.loading = true;
        var response = yield Services.GoogleTasks.get_default ().move_task (
            item, from_list_id, item.parent_id, previous_id, to_list_id
        );
        item.loading = false;

        if (!response.status) {
            // Put back what the drop changed in memory; the row is back in place on the next sync.
            item.project_id = from_list_id;
            item.section_id = old_section_id ?? item.section_id;
            item.parent_id = old_parent_id ?? item.parent_id;
            Services.Store.instance ().update_item (item);
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            return;
        }

        bool changed = from_list_id != item.project_id ||
                       (old_section_id != null && old_section_id != item.section_id) ||
                       (old_parent_id != null && old_parent_id != item.parent_id);

        if (changed) {
            Services.Store.instance ().move_item (
                item, from_list_id, old_section_id ?? item.section_id, old_parent_id ?? item.parent_id
            );
        }

        // Also saves the new child_order, which move_item doesn't.
        Services.Store.instance ().update_item (item);

        if (to_list_id != "") {
            // Reconcile with Google, for example the subtasks that moved along with the task.
            Services.GoogleTasks.get_default ().sync.begin (item.project.source);
        }
    }

    /*
     * Makes a task a subtask of another in Google Tasks, which has a single level: a task
     * with subtasks can't become one, and a subtask target means its top-level parent.
     * Returns false, with the task back as it was, when nothing changed.
     */
    public static async bool google_make_subtask (Objects.Item picked, Objects.Item target,
                                                  string old_parent_id, string old_section_id) {
        var store = Services.Store.instance ();

        if (store.get_subitems (picked).size > 0) {
            picked.parent_id = old_parent_id;
            picked.section_id = old_section_id;
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("A task with subtasks can't become a subtask in Google Tasks"))
            );
            return false;
        }

        picked.parent_id = target.has_parent ? target.parent_id : target.id;

        if (picked.parent_id == old_parent_id) {
            return false;
        }

        // Last among the new siblings.
        string previous_id = "";
        int last_order = 0;
        var new_parent = store.get_item (picked.parent_id);
        if (new_parent != null) {
            foreach (Objects.Item sibling in store.get_subitems (new_parent)) {
                if (sibling.id != picked.id && !sibling.checked && sibling.child_order >= last_order) {
                    last_order = sibling.child_order;
                    previous_id = sibling.id;
                }
            }
        }

        picked.loading = true;
        var response = yield Services.GoogleTasks.get_default ().move_task (
            picked, picked.project_id, picked.parent_id, previous_id
        );
        picked.loading = false;

        if (!response.status) {
            picked.parent_id = old_parent_id;
            picked.section_id = old_section_id;
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            return false;
        }

        picked.child_order = last_order + 1000;
        return true;
    }

    public static bool items_filter_func (Objects.Item item, Gee.HashMap<string, Objects.Filters.FilterItem> filters) {
        if (filters.size <= 0) {
            return true;
        }

        if (has_excluded_label (item, filters)) {
            return false;
        }

        bool has_include_filters = false;
        bool return_value = false;

        foreach (Objects.Filters.FilterItem filter in filters.values) {
            if (filter.filter_type != FilterItemType.LABEL_EXCLUDE) {
                has_include_filters = true;
            }

            if (filter.filter_type == FilterItemType.PRIORITY) {
                return_value = return_value || item.priority == int.parse (filter.value);
            } else if (filter.filter_type == FilterItemType.LABEL) {
                return_value = return_value || item.has_label (filter.value);
            } else if (filter.filter_type == FilterItemType.DUE_DATE) {
                if (filter.value == "1") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_today (item.due.datetime));
                } else if (filter.value == "2") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_this_week (item.due.datetime));
                } else if (filter.value == "3") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_next_x_week (item.due.datetime, 7));
                } else if (filter.value == "4") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_this_month (item.due.datetime));
                } else if (filter.value == "5") {
                    return_value = return_value || (item.has_due && Utils.Datetime.is_next_x_week (item.due.datetime, 30));
                } else if (filter.value == "6") {
                    return_value = return_value || !item.has_due;
                }
            }
        }

        return !has_include_filters || return_value;
    }

    // Excluded labels hide a task even when it matches the other filters.
    public static bool has_excluded_label (Objects.Item item, Gee.HashMap<string, Objects.Filters.FilterItem> filters) {
        foreach (Objects.Filters.FilterItem filter in filters.values) {
            if (filter.filter_type == FilterItemType.LABEL_EXCLUDE && item.has_label (filter.value)) {
                return true;
            }
        }

        return false;
    }
}
