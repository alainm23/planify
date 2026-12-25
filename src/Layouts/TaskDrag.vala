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

public class Layouts.TaskDrag : GLib.Object {
    // Not owned: the row keeps this object.
    public unowned Layouts.ItemRow row { get; construct; }

    private Gtk.DropControllerMotion? drop_motion_ctrl = null;
    private Gtk.DragSource? drag_source = null;
    private Gtk.DropTarget? drop_target = null;
    private Gtk.DropTarget? drop_magic_button_target = null;
    private Gtk.DropTarget? drop_order_target = null;
    private Gtk.DropTarget? drop_order_magic_button_target = null;

    private Objects.Item item {
        get {
            return row.item;
        }
    }

    public TaskDrag (Layouts.ItemRow row) {
        Object (row: row);
    }

    public void update (bool can_drag, bool can_drop, bool can_reorder) {
        if (can_drag != (drag_source != null)) {
            if (can_drag) {
                build_drag_source ();
            } else {
                remove (row.itemrow_box, ref drag_source);
            }
        }

        if (can_drop != (drop_target != null)) {
            if (can_drop) {
                build_drop_target ();
                build_drop_magic_button_target ();
            } else {
                remove (row.itemrow_box, ref drop_target);
                remove (row.itemrow_box, ref drop_magic_button_target);
            }
        }

        if (can_reorder != (drop_order_target != null)) {
            if (can_reorder) {
                build_drop_motion ();
                build_drop_order_target ();
                build_drop_order_magic_button_target ();
            } else {
                remove (row, ref drop_motion_ctrl);
                remove (row.motion_top_grid, ref drop_order_target);
                remove (row.motion_top_grid, ref drop_order_magic_button_target);
            }
        }
    }

    private static void remove<T> (Gtk.Widget widget, ref T? controller) {
        widget.remove_controller ((Gtk.EventController) controller);
        controller = null;
    }

    private void build_drop_motion () {
        drop_motion_ctrl = new Gtk.DropControllerMotion ();
        row.add_controller (drop_motion_ctrl);
        drop_motion_ctrl.enter.connect ((x, y) => {
            var drop = drop_motion_ctrl.get_drop ();
            GLib.Value value = Value (typeof (Gtk.Widget));

            try {
                drop.drag.content.get_value (ref value);

                if (!ViewWindow.same_window (row, value)) {
                    return;
                }

                if (value.dup_object () is Layouts.ItemRow) {
                    var picked_widget = (Layouts.ItemRow) value;

                    if (picked_widget.item.id == item.parent_id) {
                        return;
                    }

                    row.motion_top_grid.height_request = picked_widget.itemrow_box.get_height ();
                    row.motion_top_revealer.reveal_child = drop_motion_ctrl.contains_pointer && item.project.sorted_by == SortedByType.MANUAL;
                } else if (value.dup_object () is Widgets.MagicButton) {
                    row.motion_top_grid.height_request = 30;
                    row.motion_top_revealer.reveal_child = drop_motion_ctrl.contains_pointer && item.project.sorted_by == SortedByType.MANUAL;
                }
            } catch (Error e) {
                debug (e.message);
            }
        });

        drop_motion_ctrl.leave.connect (() => {
            row.motion_top_revealer.reveal_child = false;
        });
    }

    private void build_drag_source () {
        drag_source = new Gtk.DragSource ();
        drag_source.set_actions (Gdk.DragAction.MOVE);
        row.itemrow_box.add_controller (drag_source);

        drag_source.prepare.connect ((source, x, y) => {
            return new Gdk.ContentProvider.for_value (row);
        });

        drag_source.drag_begin.connect ((source, drag) => {
            var paintable = new Gtk.WidgetPaintable (row.itemrow_box);
            source.set_icon (paintable, 0, 0);
            row.drag_begin ();
        });

        drag_source.drag_end.connect ((source, drag, delete_data) => {
            row.drag_end ();
        });

        drag_source.drag_cancel.connect ((source, drag, reason) => {
            row.drag_end ();
            return false;
        });
    }

    private void build_drop_target () {
        drop_target = new Gtk.DropTarget (typeof (Layouts.ItemRow), Gdk.DragAction.MOVE);
        row.itemrow_box.add_controller (drop_target);

        drop_target.accept.connect ((drop) => {
            return !item.project.is_deck && ViewWindow.accepts_drop (drop_target, drop);
        });

        drop_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (row, value)) {
                return false;
            }

            var picked_widget = (Layouts.ItemRow) value;
            var picked_item = picked_widget.item;
            var target_item = item;

            Services.EventBus.get_default ().drag_items_end (item.project_id);
            Services.EventBus.get_default ().drag_n_drop_active (item.project_id, false);

            if (picked_widget == row) {
                return false;
            }

            if (!picked_item.can_become_subtask_of (target_item)) {
                return false;
            }

            if (picked_item.project_id == target_item.project_id) {
                make_subtask_of.begin (picked_item, target_item);
                return true;
            }

            // Another list: move the task there first. Across accounts that means recreating it
            // under a new id, and into or out of a Deck board it isn't supported at all.
            if (picked_item.project.source_id != target_item.project.source_id) {
                Services.EventBus.get_default ().send_toast (
                    Util.get_default ().create_toast (_("A task can only become a subtask of a task in the same account"))
                );
                return false;
            }

            if (picked_item.project.is_deck != target_item.project.is_deck) {
                Services.EventBus.get_default ().send_toast (
                    Util.get_default ().create_toast (
                        _("Moving tasks to or from a Nextcloud Deck board isn't supported yet"), 3
                    )
                );
                return false;
            }

            picked_item.move_to.begin (target_item.project, "", false, (obj, res) => {
                if (picked_item.move_to.end (res)) {
                    make_subtask_of.begin (picked_item, target_item);
                }
            });

            return true;
        });
    }

    private async void make_subtask_of (Objects.Item picked_item, Objects.Item target_item) {
        if (yield Utils.TaskUtils.make_subtask (picked_item, target_item)) {
            target_item.collapsed = true;
            Services.Store.instance ().save_item_collapsed (target_item);
        }
    }

    private void build_drop_magic_button_target () {
        drop_magic_button_target = new Gtk.DropTarget (typeof (Widgets.MagicButton), Gdk.DragAction.MOVE);
        row.itemrow_box.add_controller (drop_magic_button_target);
        ViewWindow.accept_same_window (drop_magic_button_target);

        drop_magic_button_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (row, value)) {
                return false;
            }

            var dialog = new Dialogs.QuickAdd ();
            dialog.for_base_object (item);
            dialog.present (row);

            return true;
        });
    }

    private void build_drop_order_magic_button_target () {
        drop_order_magic_button_target = new Gtk.DropTarget (typeof (Widgets.MagicButton), Gdk.DragAction.MOVE);
        row.motion_top_grid.add_controller (drop_order_magic_button_target);
        ViewWindow.accept_same_window (drop_order_magic_button_target);
        drop_order_magic_button_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (row, value)) {
                return false;
            }

            var dialog = new Dialogs.QuickAdd () {
                position = row.task_row != null ? int.max (0, Utils.TaskUtils.open_siblings (item).index_of (item)) : row.get_index ()
            };

            if (item.has_parent) {
                dialog.for_base_object (item.parent);
            } else {
                if (item.section_id != "") {
                    dialog.for_base_object (item.section);
                } else {
                    dialog.for_base_object (item.project);
                }
            }

            dialog.closed.connect (() => {
                row.motion_top_revealer.reveal_child = false;
            });
            dialog.present (row);
            return true;
        });
    }

    private void build_drop_order_target () {
        drop_order_target = new Gtk.DropTarget (typeof (Layouts.ItemRow), Gdk.DragAction.MOVE);
        row.motion_top_grid.add_controller (drop_order_target);
        ViewWindow.accept_same_window (drop_order_target);
        drop_order_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (row, value)) {
                return false;
            }

            var picked_widget = (Layouts.ItemRow) value;

            picked_widget.drag_end ();
            row.drag_end ();

            Services.EventBus.get_default ().drag_items_end (item.project_id);

            if (picked_widget == row) {
                return false;
            }

            if (item.project.sorted_by != SortedByType.MANUAL) {
                item.project.sorted_by = SortedByType.MANUAL;
                Services.EventBus.get_default ().send_toast (
                    Util.get_default ().create_toast (_ ("Order changed to 'Custom sort order'"))
                );
                item.project.update_local ();
            }

            if (row.task_row != null) {
                if (!picked_widget.item.can_become_subtask_of (item)) {
                    return false;
                }

                Utils.TaskUtils.move_before (picked_widget.item, item);
                Services.EventBus.get_default ().item_reordered (row, picked_widget.item);
                return true;
            }

            string old_project_id = picked_widget.item.project_id;
            string old_section_id = picked_widget.item.section_id;
            string old_parent_id = picked_widget.item.parent_id;

            var source_list = (Gtk.ListBox) picked_widget.parent;
            source_list.remove (picked_widget);

            var target_list = (Gtk.ListBox) row.parent;
            int new_index = row.get_index ();

            target_list.insert (picked_widget, new_index);

            if (picked_widget.item.project_id != item.project_id ||
                picked_widget.item.section_id != item.section_id ||
                picked_widget.item.parent_id != item.parent_id) {

                if (picked_widget.item.project_id != item.project_id) {
                    picked_widget.item.project_id = item.project_id;
                }

                if (picked_widget.item.section_id != item.section_id) {
                    picked_widget.item.section_id = item.section_id;
                }

                if (picked_widget.item.parent_id != item.parent_id) {
                    picked_widget.item.parent_id = item.parent_id;
                }

                if (picked_widget.item.project.source_type == SourceType.LOCAL) {
                    Services.Store.instance ().move_item (picked_widget.item, old_project_id, old_section_id, old_parent_id);
                } else if (picked_widget.item.project.source_type == SourceType.TODOIST) {
                    string move_id = picked_widget.item.project_id;
                    string move_type = "project_id";

                    if (picked_widget.item.section_id != "") {
                        move_id = picked_widget.item.section_id;
                        move_type = "section_id";
                    }

                    if (picked_widget.item.has_parent) {
                        move_id = picked_widget.item.parent_id;
                        move_type = "parent_id";
                    }

                    Services.Todoist.get_default ().move_item.begin (picked_widget.item, move_type, move_id, (obj, res) => {
                        if (Services.Todoist.get_default ().move_item.end (res).status) {
                            Services.Store.instance ().move_item (picked_widget.item, old_project_id, old_section_id, old_parent_id);
                        }
                    });
                } else if (picked_widget.item.project.source_type == SourceType.CALDAV) {
                    if (picked_widget.item.project.is_deck) {
                        picked_widget.item.move_deck.begin (old_section_id, (obj, res) => {
                            picked_widget.item.move_deck.end (res);
                        });
                    } else {
                        var caldav_client = Services.CalDAV.Core.get_default ().get_client (picked_widget.item.project.source);
                        caldav_client.add_item.begin (picked_widget.item, true, (obj, res) => {
                            if (caldav_client.add_item.end (res).status) {
                                Services.Store.instance ().move_item (picked_widget.item, old_project_id, old_section_id, old_parent_id);
                                Utils.TaskUtils.update_single_item_order (target_list, picked_widget, new_index);
                            }
                        });
                        Services.EventBus.get_default ().update_inserted_item_map (picked_widget, old_section_id, old_parent_id);
                        return true;
                    }
                }
            }

            Utils.TaskUtils.update_single_item_order (
                target_list, picked_widget, new_index, old_project_id, old_section_id, old_parent_id
            );

            Services.EventBus.get_default ().update_inserted_item_map (picked_widget, old_section_id, old_parent_id);

            return true;
        });
    }
}
