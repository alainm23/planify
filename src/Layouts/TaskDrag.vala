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
    public unowned Layouts.ItemBase row { get; construct; }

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

    public TaskDrag (Layouts.ItemBase row) {
        Object (row: row);
    }

    public void update (bool can_drag, bool can_drop, bool can_reorder) {
        if (can_drag != (drag_source != null)) {
            if (can_drag) {
                build_drag_source ();
            } else {
                remove (row.frame, ref drag_source);
            }
        }

        if (can_drop != (drop_target != null)) {
            if (can_drop) {
                build_drop_target ();
                build_drop_magic_button_target ();
            } else {
                remove (row.frame, ref drop_target);
                remove (row.frame, ref drop_magic_button_target);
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

                if (value.dup_object () is Layouts.ItemBase) {
                    var picked_widget = (Layouts.ItemBase) value;

                    if (picked_widget.item.id == item.parent_id) {
                        return;
                    }

                    row.motion_top_grid.height_request = picked_widget.frame.get_height ();
                    row.motion_top_revealer.reveal_child = drop_motion_ctrl.contains_pointer &&
                        (row.today_order || item.project.sorted_by == SortedByType.MANUAL);
                } else if (row.today_order) {
                    return;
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
        row.frame.add_controller (drag_source);

        drag_source.prepare.connect ((source, x, y) => {
            // Drop targets ask for the class of the row, not for ItemBase.
            var value = Value (row.get_type ());
            value.set_object (row);
            return new Gdk.ContentProvider.for_value (value);
        });

        drag_source.drag_begin.connect ((source, drag) => {
            var paintable = new Gtk.WidgetPaintable (row.frame);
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
        drop_target = new Gtk.DropTarget (row.get_type (), Gdk.DragAction.MOVE);
        row.frame.add_controller (drop_target);

        drop_target.accept.connect ((drop) => {
            return !item.project.is_deck && ViewWindow.accepts_drop (drop_target, drop);
        });

        drop_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (row, value)) {
                return false;
            }

            var picked_widget = (Layouts.ItemBase) value;
            var picked_item = picked_widget.item;
            var target_item = item;

            Services.EventBus.get_default ().drag_items_end (item.project_id);

            if (picked_widget == row) {
                return false;
            }

            if (picked_item.parent_id == target_item.id) {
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
        row.frame.add_controller (drop_magic_button_target);
        ViewWindow.accept_same_window (drop_magic_button_target);

        drop_magic_button_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (row, value)) {
                return false;
            }

            row.add_subtask ();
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
                position = int.max (0, Utils.TaskUtils.open_siblings (item).index_of (item))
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
        drop_order_target = new Gtk.DropTarget (row.get_type (), Gdk.DragAction.MOVE);
        row.motion_top_grid.add_controller (drop_order_target);
        ViewWindow.accept_same_window (drop_order_target);
        drop_order_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (row, value)) {
                return false;
            }

            var picked_widget = (Layouts.ItemBase) value;

            picked_widget.drag_end ();
            row.drag_end ();

            Services.EventBus.get_default ().drag_items_end (item.project_id);

            if (picked_widget == row) {
                return false;
            }

            if (row.today_order) {
                if (!picked_widget.today_order) {
                    return false;
                }

                Utils.TaskUtils.move_before_in_today (picked_widget.item, item);
                return true;
            }

            if (item.project.sorted_by != SortedByType.MANUAL) {
                item.project.sorted_by = SortedByType.MANUAL;
                Services.EventBus.get_default ().send_toast (
                    Util.get_default ().create_toast (_ ("Order changed to 'Custom sort order'"))
                );
                item.project.update_local ();
            }

            if (!picked_widget.item.can_become_subtask_of (item)) {
                return false;
            }

            Utils.TaskUtils.move_before (picked_widget.item, item);
            return true;
        });
    }
}
