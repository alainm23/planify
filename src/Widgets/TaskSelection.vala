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

// A view outside a project whose tasks can be selected, such as Today or a label.
public interface Widgets.SelectionView : Gtk.Widget {
    public abstract Widgets.TaskSelection selection { get; }
    public abstract bool can_select_item (Objects.Item item);
}

/*
 * Multi-select for a Widgets.SelectionView: the toolbar at the bottom of its Adw.ToolbarView,
 * Ctrl+A, and Shift+click for a range. Project views have their own, which also follows the board.
 */
public class Widgets.TaskSelection : GLib.Object {
    // Not owned: the view keeps this object.
    public unowned Widgets.SelectionView view { get; construct; }
    public Models.TaskList tasks { get; construct; }
    public Widgets.MultiSelectToolbar toolbar { get; construct; }

    private bool active = false;
    private unowned Adw.ToolbarView toolbar_view;
    private GLib.WeakRef anchor = GLib.WeakRef (null);
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public TaskSelection (Widgets.SelectionView view, Models.TaskList tasks, Widgets.MultiSelectToolbar toolbar) {
        Object (view: view, tasks: tasks, toolbar: toolbar);
    }

    construct {
        view.add_controller (create_shortcuts ());

        signal_map[view.unmap.connect (stop)] = view;

        var event_bus = Services.EventBus.get_default ();

        signal_map[toolbar.closed.connect (() => {
            set_active (false);
        })] = toolbar;

        signal_map[event_bus.select_item.connect ((row) => {
            var item_row = row as Layouts.ItemBase;
            if (item_row != null && item_row.task_row != null && row.is_ancestor (view)) {
                anchor.set (item_row.task_row);
            }
        })] = event_bus;

        signal_map[event_bus.select_range.connect ((row) => {
            var item_row = row as Layouts.ItemBase;
            if (item_row != null && item_row.task_row != null && row.is_ancestor (view) && view.get_mapped ()) {
                select_range_to (item_row.task_row);
            }
        })] = event_bus;
    }

    public void attach (Adw.ToolbarView toolbar_view) {
        this.toolbar_view = toolbar_view;
        toolbar_view.add_bottom_bar (toolbar);
        toolbar_view.reveal_bottom_bars = false;
    }

    public void start () {
        var event_bus = Services.EventBus.get_default ();
        if (active || event_bus.multi_select_active_elsewhere (view)) {
            return;
        }

        event_bus.begin_multi_select_from (view);
        set_active (true);
    }

    public void stop () {
        if (active) {
            Services.EventBus.get_default ().unselect_all ();
        }
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        signal_map.clear ();
        toolbar.clean_up ();
    }

    private void set_active (bool value) {
        if (active == value) {
            return;
        }

        active = value;
        if (toolbar_view != null) {
            toolbar_view.reveal_bottom_bars = value;
        }

        var event_bus = Services.EventBus.get_default ();
        event_bus.multi_select_enabled = value;
        event_bus.show_multi_select (value);
        event_bus.magic_button_visible (!value);
        if (value) {
            event_bus.disconnect_typing_accel ();
        } else {
            event_bus.connect_typing_accel ();
        }
    }

    private Gee.ArrayList<GLib.Object> selectable_rows () {
        var rows = new Gee.ArrayList<GLib.Object> ();
        foreach (Models.TaskRow row in tasks.open_rows ()) {
            if (view.can_select_item (row.item)) {
                rows.add (row);
            }
        }

        return rows;
    }

    private void select_range_to (Models.TaskRow target) {
        var rows = selectable_rows ();
        int end = rows.index_of (target);
        if (end < 0) {
            return;
        }

        var last = anchor.get ();
        int start = last != null ? rows.index_of (last) : -1;
        if (start < 0) {
            start = end;
        }

        toolbar.select_tasks (rows.slice (int.min (start, end), int.max (start, end) + 1));
        anchor.set (target);
    }

    private bool select_all () {
        var focus = (view.get_root () as Gtk.Window)?.get_focus ();
        if (!view.get_mapped () || focus is Gtk.Editable || focus is Gtk.TextView ||
            Services.EventBus.get_default ().multi_select_active_elsewhere (view)) {
            return false;
        }

        var rows = selectable_rows ();
        if (rows.is_empty) {
            return false;
        }

        start ();
        toolbar.select_tasks (rows);
        return true;
    }

    // Static, so the controller doesn't keep the view alive through its own action.
    private static Gtk.ShortcutController create_shortcuts () {
        var controller = new Gtk.ShortcutController () {
            scope = Gtk.ShortcutScope.MANAGED,
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };

        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Control>a"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Widgets.SelectionView) widget).selection.select_all ();
            })
        ));

        return controller;
    }
}
