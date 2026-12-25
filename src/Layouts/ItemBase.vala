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

public abstract class Layouts.ItemBase : Gtk.ListBoxRow {
    public Objects.Item item { get; construct set; }

    public string update_id { get; set; default = Util.get_default ().generate_id (); }

    public Gee.HashMap<ulong, GLib.Object> signals_map = new Gee.HashMap<ulong, GLib.Object> ();

    protected Gee.HashMap<ulong, GLib.Object> item_signals = new Gee.HashMap<ulong, GLib.Object> ();

    public Gtk.Grid motion_top_grid;
    public Gtk.Revealer motion_top_revealer;

    protected Gtk.CheckButton checked_button;
    protected Gtk.Label content_label;
    protected Gtk.Revealer main_revealer;
    protected Gtk.CheckButton select_checkbutton;
    protected Gtk.Revealer select_revealer;

    // The widget that carries the state of the whole row or card ("complete", "duplicated").
    protected abstract Gtk.Widget frame { get; }

    public uint complete_timeout { get; set; default = 0; }
    protected bool _recurrency_reset = false;
    private bool _syncing_checked = false;
    private Widgets.TaskMenu? menu = null;

    // What a row does before it completes its task, and when the task goes or moves away.
    protected virtual void before_complete () { }
    protected virtual void release_attention () { }
    protected virtual void set_children_sensitive (bool sensitive) { }
    protected abstract void recurrency_update_complete (GLib.DateTime next_recurrency);

    protected Gtk.Label due_label;
    protected Gtk.Box due_box;
    protected Gtk.Revealer repeat_revealer;
    protected Gtk.Revealer due_box_revealer;
    protected Gtk.Revealer reminder_revealer;
    protected Gtk.Label reminder_count;
    private string due_tooltip = "";

    // Filled in when it is shown: every new tooltip_text makes GTK search for the widget under the pointer.
    protected bool query_content_tooltip (int x, int y, bool keyboard, Gtk.Tooltip tooltip) {
        tooltip.set_text (item.content.strip ());
        return item.content.strip () != "";
    }

    protected bool query_due_tooltip (int x, int y, bool keyboard, Gtk.Tooltip tooltip) {
        tooltip.set_text (due_tooltip);
        return due_tooltip != "";
    }

    // GTK still styles and measures the child of a closed revealer, unless it is invisible.
    protected static void hide_when_closed (Gtk.Revealer revealer) {
        revealer.notify["reveal-child"].connect (update_child_visible);
        revealer.notify["child-revealed"].connect (update_child_visible);
        revealer.notify["child"].connect (update_child_visible);
        update_child_visible (revealer, null);
    }

    private static void update_child_visible (GLib.Object object, GLib.ParamSpec? pspec) {
        var revealer = (Gtk.Revealer) object;
        if (revealer.child != null) {
            revealer.child.visible = revealer.reveal_child || revealer.child_revealed;
        }
    }

    // Whether the row is open for editing (a card never is), and how a completion date is shown.
    protected virtual bool editing {
        get {
            return false;
        }
    }

    protected virtual GLib.DateTime completed_shown (GLib.DateTime completed) {
        return completed;
    }

    public abstract bool is_loading { get; set; }

    public abstract void update_request ();
    public abstract void hide_destroy ();
    public abstract void open_details ();

    public virtual bool can_add_subtasks {
        get {
            return true;
        }
    }

    public virtual bool is_editing {
        get {
            return false;
        }
    }

    construct {
        add_controller (create_shortcuts ());
        add_controller (create_activate_shortcuts ());
    }

    public bool is_completing {
        get {
            return complete_timeout != 0 || _recurrency_reset || is_loading ||
                (!checked_button.sensitive && !select_revealer.reveal_child);
        }
    }

    protected virtual void connect_signals () {
        var event_bus = Services.EventBus.get_default ();

        var checked_gesture = new Gtk.GestureClick ();
        checked_button.add_controller (checked_gesture);
        signals_map[checked_gesture.pressed.connect (() => {
            checked_gesture.set_state (Gtk.EventSequenceState.CLAIMED);
            checked_button.active = !checked_button.active;
            checked_toggled (checked_button.active);
        })] = checked_gesture;

        signals_map[checked_button.toggled.connect (() => {
            if (!checked_gesture.is_active () && !_recurrency_reset && !_syncing_checked) {
                checked_toggled (checked_button.active);
            }
        })] = checked_button;

        var select_gesture = new Gtk.GestureClick ();
        select_checkbutton.add_controller (select_gesture);
        signals_map[select_gesture.pressed.connect (() => {
            select_gesture.set_state (Gtk.EventSequenceState.CLAIMED);

            if ((select_gesture.get_current_event_state () & Gdk.ModifierType.SHIFT_MASK) != 0) {
                Services.EventBus.get_default ().select_range (this);
            } else {
                toggle_selected ();
            }
        })] = select_gesture;

        signals_map[event_bus.show_multi_select.connect ((active) => {
            if (!active || Services.EventBus.get_default ().is_multi_select_target (this)) {
                set_selecting (active);
            }
        })] = event_bus;

        signals_map[event_bus.drag_items_end.connect ((project_id) => {
            if (item.project_id == project_id) {
                motion_top_revealer.reveal_child = false;
            }
        })] = event_bus;

        signals_map[event_bus.day_changed.connect (update_request)] = event_bus;
        signals_map[activate.connect (open_row)] = this;
        signals_map[map.connect (flash_if_duplicated)] = this;
    }

    protected virtual void connect_item_signals () {
        item_signals[item.loading_change.connect (() => {
            is_loading = item.loading;
        })] = item;

        item_signals[item.sensitive_change.connect (() => {
            sensitive = item.sensitive;
        })] = item;

        item_signals[item.show_item_changed.connect (() => {
            main_revealer.reveal_child = item.show_item;
        })] = item;
    }

    protected static void disconnect_all (Gee.HashMap<ulong, GLib.Object> handlers) {
        foreach (var entry in handlers.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        handlers.clear ();
    }

    public virtual void clean_up () {
        disconnect_all (signals_map);
        disconnect_all (item_signals);
    }

    public override void dispose () {
        drop_menu ();
        base.dispose ();
    }

    protected static void set_css_class (Gtk.Widget widget, string name, bool active) {
        if (active) {
            widget.add_css_class (name);
        } else {
            widget.remove_css_class (name);
        }
    }

    protected abstract void open_row ();

    protected bool menu_open {
        get {
            return menu != null && menu.visible;
        }
    }

    protected void open_menu (double x, double y) {
        drop_menu ();
        menu = new Widgets.TaskMenu (this);
        menu.set_parent (this);
        menu.pointing_to = { (int) x, (int) y, 1, 1 };
        menu.popup ();
    }

    protected void drop_menu () {
        if (menu != null) {
            menu.unparent ();
            menu = null;
        }
    }

    public void add_subtask () {
        var dialog = new Dialogs.QuickAdd ();
        dialog.for_base_object (item);
        dialog.present (this);
    }

    protected virtual void set_selecting (bool selecting) {
        select_revealer.reveal_child = selecting;
        checked_button.sensitive = !selecting;

        if (!selecting && select_checkbutton.active) {
            select_checkbutton.active = false;
            select_row (false);
        }
    }

    protected bool select_with_click (Gdk.ModifierType modifier) {
        var event_bus = Services.EventBus.get_default ();
        bool selecting = event_bus.multi_select_active_in (this);

        if (selecting && (modifier & Gdk.ModifierType.SHIFT_MASK) != 0) {
            event_bus.select_range (this);
            return true;
        }

        if ((modifier & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)) != 0 &&
            !event_bus.multi_select_active_elsewhere (this)) {
            Idle.add (() => {
                start_selecting ();
                return GLib.Source.REMOVE;
            });
            return true;
        }

        if (selecting) {
            toggle_selected ();
        }

        return selecting;
    }

    private void start_selecting () {
        if (item.project == null) {
            return;
        }

        if (!Services.EventBus.get_default ().multi_select_enabled) {
            Services.EventBus.get_default ().begin_multi_select_from (this);
            item.project.show_multi_select = true;
        }

        toggle_selected ();
    }

    private void toggle_selected () {
        select_checkbutton.active = !select_checkbutton.active;
        selected_toggled (select_checkbutton.active);
    }

    public void select_in_multi_select () {
        if (!select_checkbutton.active) {
            toggle_selected ();
        }
    }

    public void toggle_checked () {
        if (checked_button.sensitive) {
            checked_button.active = !checked_button.active;
        }
    }

    protected bool is_task () {
        return item.item_type == ItemType.TASK && !item.content.has_prefix ("* ");
    }

    protected void show_checked () {
        if (complete_timeout > 0) {
            return;
        }

        Util.get_default ().set_widget_priority (item.priority, checked_button);
        _syncing_checked = true;
        checked_button.active = item.completed;
        _syncing_checked = false;
    }

    private static Gtk.ShortcutController create_activate_shortcuts () {
        var controller = new Gtk.ShortcutController () {
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };

        string[] open_keys = { "Return", "KP_Enter" };
        foreach (string key in open_keys) {
            controller.add_shortcut (new Gtk.Shortcut (
                Gtk.ShortcutTrigger.parse_string (key),
                new Gtk.CallbackAction ((widget, args) => {
                    return ((Layouts.ItemBase) widget).activate_from_keyboard (true);
                })
            ));
        }

        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("space"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).activate_from_keyboard (false);
            })
        ));

        return controller;
    }

    private bool activate_from_keyboard (bool open) {
        if (!has_keyboard_focus ()) {
            return false;
        }

        if (Services.EventBus.get_default ().multi_select_active_in (this)) {
            toggle_selected ();
        } else if (open) {
            open_details ();
        } else {
            toggle_checked ();
        }

        return true;
    }

    public bool has_keyboard_focus () {
        var window = get_root () as Gtk.Window;
        return !is_editing && window != null && window.get_focus () == this;
    }

    /*
     * Static, and the actions use the widget they get: a lambda that captured `this` would keep
     * the row alive through its own controller (row → controller → action → row) and leak it.
     */
    private static Gtk.ShortcutController create_shortcuts () {
        var controller = new Gtk.ShortcutController ();

        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("Delete"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).delete_from_keyboard ();
            })
        ));

        // Alt+Up and Alt+Down move the focused task within its list, like dragging it.
        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Alt>Up"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).move_by (-1);
            })
        ));
        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Alt>Down"),
            new Gtk.CallbackAction ((widget, args) => {
                return ((Layouts.ItemBase) widget).move_by (1);
            })
        ));

        return controller;
    }

    public virtual bool can_reorder {
        get {
            return true;
        }
    }

    public override bool grab_focus () {
        if (parent is Gtk.ListBox) {
            return base.grab_focus ();
        }

        // Gtk.Window.set_focus () would call this function again.
        Gtk.Root? root = get_root ();
        if (root == null) {
            return false;
        }

        root.set_focus (this);
        return root.get_focus () == this;
    }

    private bool move_by (int step) {
        if (!has_keyboard_focus () || !can_reorder || item.checked || item.project == null ||
            Services.EventBus.get_default ().multi_select_enabled) {
            return false;
        }

        if (item.project.sorted_by != SortedByType.MANUAL) {
            item.project.sorted_by = SortedByType.MANUAL;
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("Order changed to 'Custom sort order'"))
            );
            item.project.update_local ();
        }

        shift (step);
        return true;
    }

    protected virtual void shift (int step) {
        var listbox = parent as Gtk.ListBox;
        if (listbox == null) {
            return;
        }

        int target = get_index () + step;
        Gtk.ListBoxRow? neighbor = null;
        while (target >= 0) {
            neighbor = listbox.get_row_at_index (target);
            if (neighbor == null || (neighbor.visible && neighbor.get_child_visible ())) {
                break;
            }

            target += step;
        }

        if (target < 0 || neighbor == null) {
            return;
        }

        listbox.remove (this);
        listbox.insert (this, target);
        grab_focus ();

        Utils.TaskUtils.update_single_item_order (listbox, this, target);
    }

    private bool delete_from_keyboard () {
        if (is_editing || Services.EventBus.get_default ().multi_select_enabled) {
            return false;
        }

        var window = get_root () as Gtk.Window;
        var focus = window != null ? window.get_focus () : null;
        if (focus is Gtk.Editable || focus is Gtk.TextView) {
            return false;
        }

        delete_request ();
        return true;
    }

    public void _show_task_completed_toast () {
        if (item.project.show_completed) {
            return;
        }

        Services.EventBus.get_default ().send_task_completed_toast (item.project_id);
    }

    private void checked_toggled (bool active, uint ? time = null) {
        bool old_checked = item.checked;

        if (active) {
            before_complete ();
            complete_item (old_checked, time);
        } else {
            if (complete_timeout != 0) {
                GLib.Source.remove (complete_timeout);
                complete_timeout = 0;
                frame.remove_css_class ("complete");
                content_label.remove_css_class ("dimmed");
                content_label.remove_css_class ("line-through");
            } else {
                var old_completed_at = item.completed_at;

                item.checked = false;
                item.completed_at = "";
                _complete_item.begin (old_checked, old_completed_at);
            }
        }
    }

    private void complete_item (bool old_checked, uint ? time = null) {
        if (Services.Settings.get_default ().settings.get_boolean ("task-complete-tone")) {
            Util.get_default ().play_audio ();
        }

        uint timeout = 3000;
        if (Services.Settings.get_default ().settings.get_enum ("complete-task") == 0) {
            timeout = 0;
        }

        if (time != null) {
            timeout = time;
        }

        content_label.add_css_class ("dimmed");
        frame.add_css_class ("complete");
        if (Services.Settings.get_default ().settings.get_boolean ("underline-completed-tasks")) {
            content_label.add_css_class ("line-through");
        }

        complete_timeout = Timeout.add (timeout, () => {
            complete_timeout = 0;

            if (item.due.is_recurring && !item.due.is_recurrency_end) {
                _recurrency_reset = true;
                update_next_recurrency ();
            } else {
                var old_completed_at = item.completed_at;

                item.checked = true;
                item.completed_at = new GLib.DateTime.now_local ().to_string ();
                _complete_item.begin (old_checked, old_completed_at);
            }

            return GLib.Source.REMOVE;
        });
    }

    private async void _complete_item (bool old_checked, string old_completed_at) {
        checked_button.sensitive = false;
        set_children_sensitive (false);

        HttpResponse response = yield item.complete_item (old_checked);

        if (response.status) {
            _show_task_completed_toast ();
        } else {
            _complete_item_error (response, old_checked, old_completed_at);
        }
    }

    private void _complete_item_error (HttpResponse response, bool old_checked, string old_completed_at) {
        item.checked = old_checked;
        item.completed_at = old_completed_at;
        Services.Store.instance ().objects_changed (typeof (Objects.Item));

        is_loading = false;
        checked_button.sensitive = true;
        checked_button.active = false;
        set_children_sensitive (true);

        frame.remove_css_class ("complete");
        content_label.remove_css_class ("dimmed");
        content_label.remove_css_class ("line-through");

        if (response.error_code != 412) {
            Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
        }
    }

    private void update_next_recurrency () {
        item.update_next_recurrency.begin ((obj, res) => {
            var next_recurrency = item.update_next_recurrency.end (res);
            _recurrency_reset = false;
            if (next_recurrency != null) {
                recurrency_update_complete (next_recurrency);
            }
        });
    }

    // The part of recurrency_update_complete that is the same for a row and a card.
    protected void reset_after_recurrence () {
        _recurrency_reset = true;
        checked_button.active = false;
        _recurrency_reset = false;
        complete_timeout = 0;
        frame.remove_css_class ("complete");
        content_label.remove_css_class ("dimmed");
        content_label.remove_css_class ("line-through");
    }

    public virtual void select_row (bool active) {
        set_css_class (frame, "complete", active);
    }

    protected void selected_toggled (bool active) {
        if (select_checkbutton.active) {
            Services.EventBus.get_default ().select_item (this);
        } else {
            Services.EventBus.get_default ().unselect_item (this);
        }
    }

    protected void flash_if_duplicated () {
        if (!item.just_duplicated) {
            return;
        }

        item.just_duplicated = false;
        frame.add_css_class ("duplicated");
        grab_focus ();

        Timeout.add (1500, () => {
            frame.remove_css_class ("duplicated");
            return GLib.Source.REMOVE;
        });
    }

    protected void move (Objects.Project project, string section_id) {
        Utils.TaskUtils.move_to_project (item, project, section_id);
        release_attention ();
    }

    public void delete_request (bool undo = true) {
        main_revealer.reveal_child = false;
        release_attention ();

        if (undo) {
            delete_undo ();
        } else {
            item.delete_item ();
        }
    }

    private void delete_undo () {
        // The row can show another task by the time the toast is closed.
        var deleted = item;
        Services.Store.instance ().set_item_trash (deleted, true);

        var toast = new Adw.Toast (_("%s was deleted").printf (Util.get_default ().get_short_name (deleted.content)));
        toast.button_label = _("Undo");
        toast.priority = HIGH;
        toast.timeout = 3;

        bool undone = false;

        toast.dismissed.connect (() => {
            if (!undone) {
                deleted.delete_item ();
            }
        });

        toast.button_clicked.connect (() => {
            undone = true;
            Services.Store.instance ().set_item_trash (deleted, false);
            if (item == deleted) {
                main_revealer.reveal_child = true;
            }
        });

        Services.EventBus.get_default ().register_undo_toast (toast);
        Services.EventBus.get_default ().send_toast (toast);
    }

    protected virtual void check_reminders () {
        int count = item.reminders.size;
        reminder_count.label = count.to_string ();
        reminder_revealer.reveal_child = !editing && count > 0;
    }

    protected void check_due () {
        due_tooltip = "";
        due_box.remove_css_class ("overdue-grid");
        due_box.remove_css_class ("today-grid");
        due_box.remove_css_class ("upcoming-grid");
        due_box.remove_css_class ("completed-grid");

        if (item.completed) {
            // Tasks from Caldav can be completed without saying when.
            var completed = item.completed_at == "" ? null : Utils.Datetime.get_date_from_string (item.completed_at);
            if (completed == null) {
                due_box_revealer.reveal_child = false;
                return;
            }

            due_label.label = Utils.Datetime.get_relative_date_from_date (completed_shown (completed));
            due_box.add_css_class ("completed-grid");
            due_box_revealer.reveal_child = true;
            return;
        }

        if (item.has_due) {
            due_label.label = Utils.Datetime.get_relative_date_from_date (item.due.datetime);

            if (!editing) {
                due_box_revealer.reveal_child = true;
            }

            repeat_revealer.reveal_child = item.due.is_recurring;
            if (item.due.is_recurring) {
                var end_label = "";
                if (item.due.end_type == RecurrencyEndType.ON_DATE) {
                    var date_label = Utils.Datetime.get_default_date_format_from_date (
                        Utils.Datetime.get_date_only (
                            Utils.Datetime.get_date_from_string (item.due.recurrency_end)
                        )
                    );
                    end_label = _("until") + " " + date_label;
                } else if (item.due.end_type == RecurrencyEndType.AFTER) {
                    int count = item.due.recurrency_count;
                    end_label = _("for") + " " + "%d %s".printf (count, count > 1 ? _("times") : _("time"));
                }

                due_tooltip = Utils.Datetime.get_recurrency_weeks (
                    item.due.recurrency_type,
                    item.due.recurrency_interval,
                    item.due.recurrency_weeks,
                    end_label,
                    item.due.recurrency_last_day_of_month
                ).down ();
            }

            if (Utils.Datetime.is_today (item.due.datetime)) {
                due_box.add_css_class ("today-grid");
            } else if (Utils.Datetime.is_overdue (item.due.datetime)) {
                due_box.add_css_class ("overdue-grid");
            } else {
                due_box.add_css_class ("upcoming-grid");
            }
        } else {
            due_label.label = "";

            due_box_revealer.reveal_child = false;
            repeat_revealer.reveal_child = false;
        }
    }
}
