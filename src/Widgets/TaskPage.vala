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
 * Authored by: byquanton
 */

public class Widgets.TaskPage : Adw.Bin {
    public Models.TaskList tasks { get; construct; }

    public bool one_project { get; construct; default = true; }
    public bool drag_enabled { get; set; default = true; }
    public bool today_order { get; set; default = false; }
    public unowned Widgets.SelectionView? selection_view { get; set; default = null; }

    public bool cards { get; construct; default = false; }

    public Gtk.Box header { get; private set; }
    public Gtk.Box footer { get; private set; }
    public Adw.StatusPage placeholder { get; private set; }

    private Gtk.ListView list_view;
    private Widgets.ScrolledWindow list_scrolled;
    private Gtk.CenterBox placeholder_box;
    private Gtk.Stack stack;
    private Gtk.ListItem? header_item = null;

    private GLib.HashTable<Gtk.ListItem, Layouts.ItemBase> spares =
        new GLib.HashTable<Gtk.ListItem, Layouts.ItemBase> (GLib.direct_hash, GLib.direct_equal);

    private Gee.HashMap<Models.TaskRow, Layouts.ItemBase> kept = new Gee.HashMap<Models.TaskRow, Layouts.ItemBase> ();
    private Gtk.Widget? kept_focus = null;

    private int row_height {
        get {
            return cards ? 48 : 30;
        }
    }

    private const int64 BUILD_BUDGET = 8 * GLib.TimeSpan.MILLISECOND;

    private Gee.ArrayList<Gtk.ListItem> pending = new Gee.ArrayList<Gtk.ListItem> ();
    private uint build_id = 0;
    private int build_now = 0;
    private int frames_left = 0;

    public Gtk.Adjustment vadjustment {
        get {
            return list_scrolled.vadjustment;
        }
    }

    private bool _empty = true;
    public bool empty {
        get {
            return _empty;
        }

        set {
            if (_empty != value) {
                _empty = value;
                place_header ();
            }
        }
    }

    public TaskPage (Models.TaskList tasks, bool one_project = true) {
        Object (tasks: tasks, one_project: one_project);
    }

    public TaskPage.for_cards (Models.TaskList tasks) {
        Object (tasks: tasks, cards: true);
    }

    construct {
        header = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            hexpand = true
        };

        footer = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            height_request = 88
        };

        placeholder = new Adw.StatusPage () {
            icon_name = "check-round-outline-symbolic",
            title = _("Add Some Tasks"),
            description = _("Press 'a' to create a new task"),
            can_focus = false
        };

        var factory = new Gtk.SignalListItemFactory ();
        factory.setup.connect (setup_row);
        factory.bind.connect (bind_row);
        factory.unbind.connect (unbind_row);
        factory.teardown.connect (teardown_row);

        // Before the list view connects to it, so this runs first.
        tasks.items_changed.connect (on_tasks_changed);

        list_view = new Gtk.ListView (new Gtk.NoSelection (list_of_parts ()), factory) {
            css_classes = { "row-list" }
        };

        list_scrolled = new Widgets.ScrolledWindow (new Adw.ClampScrollable () {
            maximum_size = 864,
            tightening_threshold = 600,
            child = list_view
        });

        placeholder_box = new Gtk.CenterBox () {
            orientation = Gtk.Orientation.VERTICAL,
            center_widget = placeholder
        };

        var placeholder_scrolled = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            child = new Adw.Clamp () {
                maximum_size = 864,
                tightening_threshold = 600,
                margin_bottom = 64,
                child = placeholder_box
            }
        };

        stack = new Gtk.Stack () {
            hexpand = true,
            vexpand = true,
            transition_type = Gtk.StackTransitionType.CROSSFADE
        };
        stack.add_named (list_scrolled, "list");
        stack.add_named (placeholder_scrolled, "placeholder");

        child = stack;
        place_header ();

        list_view.map.connect (queue_build);
        vadjustment.value_changed.connect (queue_build);
        vadjustment.notify["page-size"].connect (queue_build);
        Services.EventBus.get_default ().show_multi_select.connect (on_show_multi_select);
    }

    private GLib.ListModel list_of_parts () {
        var edges = new GLib.ListStore (typeof (Gtk.Widget));
        edges.append (header);
        edges.append (footer);

        var parts = new GLib.ListStore (typeof (GLib.ListModel));
        parts.append (new Gtk.SliceListModel (edges, 0, 1));
        parts.append (tasks);
        parts.append (new Gtk.SliceListModel (edges, 1, 1));
        return new Gtk.FlattenListModel (parts);
    }

    private void place_header () {
        placeholder_box.start_widget = null;
        if (header_item != null) {
            header_item.child = empty ? null : header;
        }

        if (empty) {
            placeholder_box.start_widget = header;
        }

        header.margin_bottom = empty || cards ? 0 : 12;
        stack.visible_child_name = empty ? "placeholder" : "list";
    }

    private void on_show_multi_select (bool active) {
        if (!active) {
            tasks.unselect_all ();
        }
    }

    private void on_tasks_changed () {
        foreach (var kept_row in kept.keys.to_array ()) {
            if (tasks.index_of (kept_row) < 0) {
                drop_kept (kept_row);
            }
        }

        Gtk.Root? root = get_root ();
        Gtk.Widget? focus = root != null ? root.get_focus () : null;
        if (focus == null || !focus.is_ancestor (list_view)) {
            return;
        }

        var row = (focus as Layouts.ItemBase) ?? (Layouts.ItemBase?) focus.get_ancestor (typeof (Layouts.ItemBase));
        if (row == null || row.task_row == null) {
            return;
        }

        // GTK would move the focus of a removed row to the project note in the header.
        if (tasks.index_of (row.task_row) < 0) {
            root.set_focus (null);
        }
    }

    private void keep_row (Gtk.ListItem list_item, Layouts.ItemBase row) {
        Gtk.Root? root = get_root ();
        Gtk.Widget? focus = root != null ? root.get_focus () : null;
        if (focus != null && (focus == row || focus.is_ancestor (row))) {
            kept_focus = focus;
        }

        kept[row.task_row] = row;
        list_item.child = null;
    }

    private void drop_kept (Models.TaskRow kept_row) {
        Layouts.ItemBase row;
        kept.unset (kept_row, out row);
        if (kept_focus != null && (kept_focus == row || kept_focus.is_ancestor (row))) {
            kept_focus = null;
        }

        row.clean_up ();
    }

    private bool restore_focus () {
        if (kept_focus != null && kept_focus.get_mapped ()) {
            kept_focus.grab_focus ();
        }

        kept_focus = null;
        return GLib.Source.REMOVE;
    }

    private void setup_row (GLib.Object object) {
        var list_item = (Gtk.ListItem) object;
        list_item.selectable = false;
        list_item.activatable = false;
        list_item.focusable = false;
    }

    private void bind_row (GLib.Object object) {
        var list_item = (Gtk.ListItem) object;
        var row = list_item.item as Models.TaskRow;
        var spare = spares.take (list_item);
        if (row != null && kept.has_key (row)) {
            Layouts.ItemBase kept_row;
            kept.unset (row, out kept_row);
            list_item.child = kept_row;
            Idle.add (restore_focus);

            if (spare != null) {
                spare.clean_up ();
            }

            return;
        }

        if (spare != null) {
            if (row != null && row.part == Models.TaskRow.Part.TASK) {
                spare.rebind (row);
                return;
            }

            list_item.child = null;
            spare.clean_up ();
        }

        if (list_item.item == header) {
            header_item = list_item;
            list_item.child = empty ? null : header;
            return;
        }

        if (list_item.item == footer) {
            list_item.child = footer;
            return;
        }

        if (build_id == 0) {
            build_now = cards && !get_mapped () ? 0 : rows_on_screen ();
        }

        if (row.part != Models.TaskRow.Part.TASK || build_now > 0) {
            build_now--;
            list_item.child = create_row (row);
        } else {
            list_item.child = new Adw.Bin () {
                height_request = row_height
            };
            pending.add (list_item);
        }

        queue_build ();
    }

    private int rows_on_screen () {
        Gtk.Root? root = get_root ();
        return (root != null ? ((Gtk.Widget) root).get_height () : 0) / row_height + 4;
    }

    public void queue_build () {
        frames_left = 3;

        if (build_id == 0) {
            build_id = list_view.add_tick_callback (build_pending);
        }
    }

    private bool build_pending () {
        int64 end = GLib.get_monotonic_time () + BUILD_BUDGET;
        int height = list_view.get_height ();
        float sideways = distance_sideways ();
        bool again = --frames_left > 0;
        build_now = 0;

        foreach (var list_item in pending.to_array ()) {
            Graphene.Rect bounds;
            if (!list_item.child.compute_bounds (list_view, out bounds) || bounds.size.height == 0) {
                continue;
            }

            float distance = float.max (bounds.origin.y - height, 0 - (bounds.origin.y + bounds.size.height));
            distance = float.max (distance, sideways);
            if (distance <= 0 || (distance < height && GLib.get_monotonic_time () < end)) {
                build (list_item);
            } else if (distance < height) {
                again = true;
            }
        }

        if (again) {
            return GLib.Source.CONTINUE;
        }

        build_id = 0;
        return GLib.Source.REMOVE;
    }

    private float distance_sideways () {
        var root = get_root () as Gtk.Widget;
        var bounds = Graphene.Rect.zero ();
        if (root == null || !compute_bounds (root, out bounds)) {
            return 0;
        }

        return float.max (bounds.origin.x - root.get_width (), 0 - (bounds.origin.x + bounds.size.width));
    }

    private void build (Gtk.ListItem list_item) {
        pending.remove (list_item);
        list_item.child = create_row ((Models.TaskRow) list_item.item);
    }

    private void unbind_row (GLib.Object object) {
        var list_item = (Gtk.ListItem) object;
        var row = list_item.child as Layouts.ItemBase;
        if (row != null && row.can_rebind ()) {
            spares[list_item] = row;
            row.unbind ();
            return;
        }

        if (row != null && row.is_busy && tasks.index_of (row.task_row) >= 0) {
            keep_row (list_item, row);
            return;
        }

        release_row (list_item);
    }

    // GTK has already taken the row off the list item.
    private void teardown_row (GLib.Object object) {
        var spare = spares.take ((Gtk.ListItem) object);
        if (spare != null) {
            spare.clean_up ();
        }
    }

    private void release_row (Gtk.ListItem list_item) {
        var row = list_item.child;
        pending.remove (list_item);
        if (list_item == header_item) {
            header_item = null;
        }

        list_item.child = null;

        if (row is Layouts.ItemBase) {
            ((Layouts.ItemBase) row).clean_up ();
        } else if (row is Layouts.SectionRow) {
            ((Layouts.SectionRow) row).clean_up ();
        } else if (row is Layouts.SectionFooter) {
            ((Layouts.SectionFooter) row).clean_up ();
        }
    }

    private Gtk.Widget create_row (Models.TaskRow row) {
        if (row.part == Models.TaskRow.Part.HEADER) {
            if (row.group is Objects.Section) {
                return new Layouts.SectionRow ((Objects.Section) row.group);
            }

            if (row.group is Gtk.Widget) {
                return (Gtk.Widget) row.group;
            }

            return new Widgets.TaskHeader (row.title) {
                margin_end = 24
            };
        }

        if (row.part == Models.TaskRow.Part.FOOTER) {
            return new Layouts.SectionFooter ((Objects.Section) row.group);
        }

        if (cards) {
            return new Layouts.ItemBoard (row) {
                margin_end = 6
            };
        }

        var item_row = new Layouts.ItemRow (row, one_project) {
            margin_end = 24,
            selection_view = selection_view
        };

        if (today_order) {
            item_row.enable_today_order ();
        } else if (!drag_enabled) {
            item_row.disable_drag_and_drop ();
        } else if (!one_project) {
            item_row.disable_reorder ();
        }

        return item_row;
    }

    // After sorting, the list view would scroll to the row that last had the focus.
    public void refresh_from_top () {
        tasks.refresh ();
        list_view.scroll_to (0, Gtk.ListScrollFlags.NONE, null);
    }

    public bool focus_row (Models.TaskRow row) {
        int position = tasks.index_of (row);
        if (position < 0) {
            return false;
        }

        foreach (var list_item in pending) {
            if (list_item.item == row) {
                build (list_item);
                break;
            }
        }

        build_now = int.max (build_now, 1);

        list_view.scroll_to (position + 1, Gtk.ListScrollFlags.FOCUS, null);

        // scroll_to () only moves a focus that is already in the list.
        return list_view.grab_focus ();
    }

    public void clean_up () {
        // The list view would keep the row that has the focus.
        Gtk.Root? root = get_root ();
        Gtk.Widget? focus = root != null ? root.get_focus () : null;
        if (focus != null && focus.is_ancestor (this)) {
            root.set_focus (null);
        }

        list_view.model = null;
        foreach (var kept_row in kept.keys.to_array ()) {
            drop_kept (kept_row);
        }

        if (build_id != 0) {
            list_view.remove_tick_callback (build_id);
            build_id = 0;
        }

        tasks.close ();
    }
}
