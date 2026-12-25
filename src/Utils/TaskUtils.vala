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
    public static void move_to_project (Objects.Item item, Objects.Project project, string section_id) {
        if (item.project.is_deck != project.is_deck) {
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (
                    _("Moving tasks to or from a Nextcloud Deck board isn't supported yet"), 3
                )
            );
        } else if (item.project.source_id != project.source_id) {
            Util.get_default ().move_backend_type_item.begin (item, project);
        } else if (item.project_id != project.id || item.section_id != section_id) {
            item.move (project, section_id);
        }
    }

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
        var items = new Gee.ArrayList<Objects.Item> ();
        foreach (Layouts.ItemBase row in rows) {
            items.add (row.item);
        }

        renumber (items);
    }

    private static void renumber (Gee.ArrayList<Objects.Item> items, Objects.Item? unsaved = null) {
        int spacing = 1000;
        int order = spacing;
        var saved_together = new Gee.ArrayList<Objects.Item> ();

        foreach (Objects.Item item in items) {
            item.child_order = order;
            order += spacing;

            if (item == unsaved) {
                continue;
            }

            // Todoist and CalDAV send each task to their server, so it's per task instead of a batch
            var source_type = item.project.source_type;
            if (source_type == SourceType.LOCAL || source_type == SourceType.GOOGLE_TASKS) {
                saved_together.add (item);
            } else {
                item.update_async ();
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

    public static void move_before (Objects.Item item, Objects.Item target) {
        move_to (item, target.project_id, target.section_id, target.parent_id, target);
    }

    public static void move_to_end (Objects.Item item, Objects.Section section) {
        move_to (item, section.project_id, section.id, "", null);
    }

    public static void move_by (Objects.Item item, int step) {
        var shown = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item sibling in open_siblings (item)) {
            if (!sibling.pinned && (item.has_parent ||
                Objects.Filters.FilterItem.matches (sibling, item.project.filters))) {
                shown.add (sibling);
            }
        }

        int index = shown.index_of (item);
        int target = step < 0 ? index + step : index + step + 1;
        if (index < 0 || target < 0 || target > shown.size) {
            return;
        }

        move_to (item, item.project_id, item.section_id, item.parent_id, target < shown.size ? shown[target] : null);
    }

    public static async bool make_subtask (Objects.Item picked, Objects.Item target) {
        string old_project_id = picked.project_id;
        string old_section_id = picked.section_id;
        string old_parent_id = picked.parent_id;
        HttpResponse? response = null;

        picked.section_id = "";
        picked.parent_id = target.id;

        switch (picked.project.source_type) {
            case SourceType.TODOIST:
                response = yield Services.Todoist.get_default ().move_item (picked, "parent_id", picked.parent_id);
                break;
            case SourceType.GOOGLE_TASKS:
                bool moved = yield google_make_subtask (picked, target, old_parent_id, old_section_id);
                if (!moved) {
                    return false;
                }

                break;
            case SourceType.CALDAV:
                var caldav_client = Services.CalDAV.Core.get_default ().get_client (picked.project.source);
                response = yield caldav_client.add_item (picked, true);
                break;
            default:
                break;
        }

        if (response != null && !response.status) {
            picked.section_id = old_section_id;
            picked.parent_id = old_parent_id;
            Services.Store.instance ().objects_changed (typeof (Objects.Item));
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            return false;
        }

        Services.Store.instance ().update_item (picked);
        Services.EventBus.get_default ().item_moved (picked, old_project_id, old_section_id, old_parent_id);
        return true;
    }

    /*
     * Makes a task a subtask of another in Google Tasks, which has a single level: a task
     * with subtasks can't become one, and a subtask target means its top-level parent.
     * Returns false, with the task back as it was, when nothing changed.
     */
    private static async bool google_make_subtask (Objects.Item picked, Objects.Item target,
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

    public static Gee.ArrayList<Objects.Item> open_siblings (Objects.Item item) {
        var siblings = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item other in Services.Store.instance ().items) {
            if (!other.checked && !other.is_trash && other.project_id == item.project_id &&
                other.parent_id == item.parent_id && (item.has_parent || other.section_id == item.section_id)) {
                siblings.add (other);
            }
        }

        siblings.sort ((a, b) => a.child_order - b.child_order);
        return siblings;
    }

    private static void move_to (Objects.Item item, string project_id, string section_id, string parent_id,
                                 Objects.Item? before) {
        string old_project_id = item.project_id;
        string old_section_id = item.section_id;
        string old_parent_id = item.parent_id;
        int old_order = item.child_order;

        item.project_id = project_id;
        item.section_id = section_id;
        item.parent_id = parent_id;

        Objects.Item? previous = place (item, before);
        Services.Store.instance ().objects_changed (typeof (Objects.Item));
        save_move.begin (item, previous, old_project_id, old_section_id, old_parent_id, old_order);
    }

    private static Objects.Item? place (Objects.Item moved, Objects.Item? before) {
        var siblings = open_siblings (moved);
        siblings.remove (moved);

        int index = before != null ? siblings.index_of (before) : -1;
        if (index < 0) {
            index = siblings.size;
        }

        Objects.Item? previous = index > 0 ? siblings[index - 1] : null;
        Objects.Item? next = index < siblings.size ? siblings[index] : null;

        if (previous == null || next == null) {
            moved.child_order = previous != null ? previous.child_order + 1000 :
                                (next != null ? next.child_order - 1000 : 1000);
            return previous;
        }

        if (next.child_order - previous.child_order >= 2) {
            moved.child_order = previous.child_order + (next.child_order - previous.child_order) / 2;
            return previous;
        }

        siblings.insert (index, moved);
        renumber (siblings, moved);
        return previous;
    }

    private static async void save_move (Objects.Item item, Objects.Item? previous, string old_project_id,
                                         string old_section_id, string old_parent_id, int old_order) {
        var source_type = item.project.source_type;

        // Google keeps the order on its server: one move request carries the new parent and position.
        if (source_type == SourceType.GOOGLE_TASKS) {
            yield send_google_move (item, previous != null ? previous.id : "",
                                    old_project_id, old_section_id, old_parent_id);
            return;
        }

        if (item.project_id == old_project_id && item.section_id == old_section_id && item.parent_id == old_parent_id) {
            item.update_async ();
            return;
        }

        HttpResponse? response = null;
        if (source_type == SourceType.TODOIST) {
            if (item.has_parent) {
                response = yield Services.Todoist.get_default ().move_item (item, "parent_id", item.parent_id);
            } else if (item.section_id != "") {
                response = yield Services.Todoist.get_default ().move_item (item, "section_id", item.section_id);
            } else {
                response = yield Services.Todoist.get_default ().move_item (item, "project_id", item.project_id);
            }
        } else if (source_type == SourceType.CALDAV && item.project.is_deck) {
            response = yield Services.Deck.Core.get_default ().move_card (item);
        } else if (source_type == SourceType.CALDAV) {
            var caldav_client = Services.CalDAV.Core.get_default ().get_client (item.project.source);
            response = yield caldav_client.add_item (item, true);
        }

        if (response != null && !response.status) {
            item.project_id = old_project_id;
            item.section_id = old_section_id;
            item.parent_id = old_parent_id;
            item.child_order = old_order;
            Services.Store.instance ().update_item (item);
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            return;
        }

        Services.Store.instance ().move_item (item, old_project_id, old_section_id, old_parent_id);
        Services.EventBus.get_default ().item_moved (item, old_project_id, old_section_id, old_parent_id);

        // move_item doesn't save the order, and only a CalDAV task was sent as a whole.
        if (source_type == SourceType.TODOIST || item.project.is_deck) {
            item.update_async ();
        } else {
            Services.Store.instance ().update_item (item);
        }
    }
}
