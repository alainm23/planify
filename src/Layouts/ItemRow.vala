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

public class Layouts.ItemRow : Layouts.ItemBase {
    public bool is_project_view { get; construct; }
    public Models.TaskRow? task_row { get; construct set; default = null; }

    private const int SUBTASK_INDENT = 30;
    private const uint REVEAL_DURATION = 250;

    private uint quiet_id = 0;
    private int quiet_frames = 0;

    public Gtk.Grid motion_top_grid;
    public Gtk.Revealer motion_top_revealer;

    private Gtk.Revealer checked_button_revealer;
    private Widgets.TaskEditor? editor = null;
    private Gtk.Revealer hide_loading_revealer;
    private Gtk.Label project_name_label;
    private Gtk.Revealer project_name_label_revealer;

    private Gtk.Revealer content_label_revealer;
    private Gtk.Revealer content_entry_revealer;
    private Gtk.Box content_box;

    private Gtk.Revealer description_image_revealer;
    private Gtk.Label deadline_label;
    private Gtk.Box? deadline_box = null;
    private Gtk.Revealer deadline_revealer;

    private Gtk.Revealer detail_revealer;
    public Adw.Bin itemrow_box;

    private Widgets.LabelsSummary labels_summary;
    private Gtk.Revealer show_subtasks_revealer;
    private Gtk.Revealer add_subtasks_button_revealer;

    private Widgets.SubItems? subitems = null;
    private Gtk.Button hide_subtask_button;
    private Gtk.Revealer hide_subtask_revealer;

    private Layouts.TaskDrag drag;

    private Gee.HashMap<ulong, GLib.Object> item_signals = new Gee.HashMap<ulong, GLib.Object> ();

    bool _edit = false;
    public bool edit {
        set {
            bool was_edit = _edit;
            _edit = value;

            if (value && !was_edit) {
                add_css_class ("no-selectable");
                add_css_class ("task-editing");
                itemrow_box.add_css_class ("card");
                itemrow_box.add_css_class ("selected");

                ensure_editor ();
                editor.open ();

                detail_revealer.reveal_child = true;
                content_label_revealer.reveal_child = false;
                content_entry_revealer.reveal_child = true;
                project_name_label_revealer.reveal_child = false;
                hide_subtask_revealer.reveal_child = false;
                hide_loading_revealer.reveal_child = true;
                show_subtasks_revealer.reveal_child = has_subtasks && edit && !item.project.is_deck;
                add_subtasks_button_revealer.reveal_child = can_add_subtasks;

                // Due labels
                due_box_revealer.reveal_child = false;
                description_image_revealer.reveal_child = false;
                reminder_revealer.reveal_child = false;
                deadline_revealer.reveal_child = false;

                if (complete_timeout != 0) {
                    itemrow_box.remove_css_class ("complete");
                    content_label.remove_css_class ("dimmed");
                }

                update_drag_and_drop ();

                Idle.add (() => {
                    editor.title_view.grab_focus ();
                    return Source.REMOVE;
                });
            } else if (!value) {
                if (was_edit) {
                    return_focus_to_row ();
                }

                remove_css_class ("no-selectable");
                remove_css_class ("task-editing");
                itemrow_box.remove_css_class ("card");
                itemrow_box.remove_css_class ("selected");
                
                if (editor != null) {
                    editor.close ();
                }

                detail_revealer.reveal_child = false;
                content_label_revealer.reveal_child = true;
                content_entry_revealer.reveal_child = false;
                project_name_label_revealer.reveal_child = !is_project_view;
                hide_subtask_revealer.reveal_child = has_subtasks && !item.project.is_deck;
                hide_loading_revealer.reveal_child = false;
                show_subtasks_revealer.reveal_child = false;
                add_subtasks_button_revealer.reveal_child = false;

                check_due ();
                check_description ();
                check_reminders ();
                check_deadline ();
                update_drag_and_drop ();
            }
        }
        get {
            return _edit;
        }
    }

    public bool reveal {
        set {
            main_revealer.reveal_child = true;
        }

        get {
            return main_revealer.reveal_child;
        }
    }

    private bool _is_loading;
    public override bool is_loading {
        set {
            _is_loading = value;

            if (_is_loading) {
                ensure_editor ();
            }

            if (editor != null) {
                editor.is_loading = _is_loading;
            }

            hide_loading_revealer.reveal_child = _is_loading || edit;
        }

        get {
            return _is_loading;
        }
    }

    public uint destroy_timeout { get; set; default = 0; }
    private bool _syncing_checked = false;
    public bool drag_enabled { get; set; default = true; }
    // Off in views that span projects: they can reparent by dropping onto a row, but a manual
    // order across projects means nothing.
    private bool reorder_enabled = true;

    public signal void item_added ();

    public ItemRow (Objects.Item item, bool is_project_view = false) {
        Object (
            item: item,
            is_project_view: is_project_view
        );
    }

    public ItemRow.flat (Models.TaskRow task_row) {
        Object (
            item: task_row.item,
            task_row: task_row,
            is_project_view: true
        );
    }

    ~ItemRow () {
        debug ("Destroying - Layouts.ItemRow - %s\n".printf (item.content));
    }

    construct {
        add_css_class ("row");
        add_css_class ("no-padding");

        motion_top_grid = new Gtk.Grid () {
            height_request = 32,
            css_classes = { "drop-area", "drop-target" },
            margin_bottom = 3,
            margin_start = 27
        };

        motion_top_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = motion_top_grid
        };

        checked_button = new Gtk.CheckButton () {
            valign = Gtk.Align.CENTER
        };
        checked_button.add_css_class ("priority-color");

        checked_button_revealer = new Gtk.Revealer () {
            child = checked_button,
            transition_type = SLIDE_RIGHT,
            reveal_child = true
        };

        // Due Label
        due_label = new Gtk.Label (null) {
            valign = CENTER,
            css_classes = { "caption" }
        };

        var repeat_image = new Gtk.Image.from_icon_name ("playlist-repeat-symbolic") {
            pixel_size = 12,
            margin_top = 3,
            margin_start = 6,
        };

        repeat_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = repeat_image
        };

        due_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            valign = CENTER,
            margin_end = 6
        };
        due_box.append (due_label);
        due_box.append (repeat_revealer);
        due_box.has_tooltip = true;
        due_box.query_tooltip.connect (query_due_tooltip);

        due_box_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = due_box
        };

        content_label = new Gtk.Label (null) {
            xalign = 0,
            yalign = 0.8f,
            wrap = false,
            ellipsize = END,
            use_markup = true
        };
        content_label.update_property (Gtk.AccessibleProperty.LABEL, "", -1);
        content_label.has_tooltip = true;
        content_label.query_tooltip.connect (query_content_tooltip);

        // Description Icon
        description_image_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT
        };

        reminder_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT
        };

        labels_summary = new Widgets.LabelsSummary (item) {
            reveal_child = true,
            start_margin = 6
        };

        deadline_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT
        };

        project_name_label = new Gtk.Label (null) {
            css_classes = { "caption", "dimmed" },
            ellipsize = Pango.EllipsizeMode.END,
            max_width_chars = 16,
            margin_start = 6
        };

        project_name_label.has_tooltip = true;
        project_name_label.query_tooltip.connect ((x, y, keyboard, tooltip) => {
            tooltip.set_text (project_name_label.label);
            return true;
        });

        project_name_label_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = project_name_label,
            reveal_child = !is_project_view
        };

        var right_box = new Gtk.Box (HORIZONTAL, 0) {
            hexpand = true,
            halign = END
        };
        right_box.append (deadline_revealer);
        right_box.append (project_name_label_revealer);

        var content_label_box = new Gtk.Box (HORIZONTAL, 0);
        content_label_box.append (due_box_revealer);
        content_label_box.append (content_label);
        content_label_box.append (description_image_revealer);
        content_label_box.append (reminder_revealer);
        content_label_box.append (labels_summary);
        content_label_box.append (right_box);

        content_label_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_UP,
            transition_duration = 115,
            reveal_child = true,
            child = content_label_box
        };

        content_entry_revealer = new Gtk.Revealer () {
            valign = Gtk.Align.CENTER,
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            transition_duration = 115,
            reveal_child = false
        };

        hide_loading_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            valign = Gtk.Align.START
        };

        select_checkbutton = new Gtk.CheckButton () {
            valign = Gtk.Align.CENTER,
            margin_start = 6,
            css_classes = { "circular-check" }
        };

        select_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = select_checkbutton
        };

        content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            valign = CENTER,
            margin_start = 6
        };
        content_box.append (content_label_revealer);
        content_box.append (content_entry_revealer);

        var content_main_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            height_request = 24
        };
        content_main_box.append (checked_button_revealer);
        content_main_box.append (content_box);
        content_main_box.append (hide_loading_revealer);

        detail_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN
        };

        var handle_grid = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            valign = Gtk.Align.START,
            css_classes = { "transition", "drop-target" }
        };
        handle_grid.append (content_main_box);
        handle_grid.append (detail_revealer);

        var _itemrow_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            margin_top = 3,
            margin_bottom = 3,
            margin_end = 3,
            margin_start = 6
        };
        _itemrow_box.append (handle_grid);
        _itemrow_box.append (select_revealer);

        itemrow_box = new Adw.Bin () {
            child = _itemrow_box
        };
        itemrow_box.add_css_class ("task-item");
        itemrow_box.add_css_class ("drop-target");

        add_subtasks_button_revealer = new Gtk.Revealer () {
            reveal_child = edit
        };

        show_subtasks_revealer = new Gtk.Revealer ();

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        box.append (itemrow_box);
        box.append (add_subtasks_button_revealer);
        box.append (show_subtasks_revealer);

        if (task_row == null) {
            subitems = new Widgets.SubItems (is_project_view);
            subitems.present_item (item);
            subitems.reveal_child = item.items.size > 0 && item.collapsed;
            box.append (subitems);
        }

        hide_subtask_button = new Gtk.Button () {
            valign = Gtk.Align.START,
            margin_start = 3,
            margin_top = 3,
            css_classes = { "flat", "dimmed", "no-padding", "hidden-button" },
            child = new Gtk.Image.from_icon_name ("go-next-symbolic") {
                pixel_size = 12
            }
        };

        show_collapsed ();

        hide_subtask_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            width_request = 27,
            reveal_child = has_subtasks,
            child = hide_subtask_button
        };

        var h_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
        h_box.append (hide_subtask_revealer);
        h_box.append (box);

        var main_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        main_box.append (motion_top_revealer);
        main_box.append (h_box);

        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = main_box
        };

        child = main_revealer;

        foreach (var revealer in revealers ()) {
            hide_when_closed (revealer);
        }

        update_request ();

        drag = new Layouts.TaskDrag (this);
        update_drag_and_drop ();

        connect_signals ();

        if (task_row != null) {
            follow_task_row ();
            signals_map[realize.connect (join_view)] = this;
            main_revealer.reveal_child = true;
            return;
        }

        Timeout.add (main_revealer.transition_duration, () => {
            main_revealer.reveal_child = true;
            return GLib.Source.REMOVE;
        });
    }

    private bool has_subtasks {
        get {
            return task_row != null ? task_row.has_subtasks : subitems.has_children;
        }
    }

    private void follow_task_row () {
        update_depth ();

        item_signals[task_row.notify["depth"].connect (update_depth)] = task_row;
        item_signals[task_row.notify["has-subtasks"].connect (check_hide_subtask_button)] = task_row;
        item_signals[task_row.notify["selected"].connect (() => {
            select_checkbutton.active = task_row.selected;
            base.select_row (task_row.selected);
        })] = task_row;

        item_signals[item.updated.connect ((update_id) => {
            if (update_id != this.update_id) {
                update_request ();
            }
        })] = item;
    }

    private void join_view () {
        var event_bus = Services.EventBus.get_default ();
        bool selecting = event_bus.multi_select_active_in (this);

        select_revealer.reveal_child = selecting;
        checked_button.sensitive = !selecting;
        select_checkbutton.active = task_row.selected;
        base.select_row (task_row.selected);

        if (event_bus.item_edit_active && event_bus.is_dim_target (this) && !edit) {
            itemrow_box.add_css_class ("dimmed");
        } else {
            itemrow_box.remove_css_class ("dimmed");
        }

        update_drag_and_drop ();
    }

    public bool is_completing {
        get {
            return complete_timeout != 0 || _recurrency_reset || _is_loading ||
                (!checked_button.sensitive && !select_revealer.reveal_child);
        }
    }

    // Has to stay the same row, also when it is scrolled out of view.
    public bool is_busy {
        get {
            return edit || is_completing || itemrow_box.has_css_class ("drop-begin");
        }
    }

    public bool can_rebind () {
        return !is_busy &&
            !menu_open &&
            (get_state_flags () & Gtk.StateFlags.FOCUS_WITHIN) == 0;
    }

    public void unbind () {
        disconnect_all (item_signals);
    }

    public void rebind (Models.TaskRow new_row) {
        unbind ();
        drop_editor ();
        drop_menu ();
        begin_quiet ();

        task_row = new_row;
        item = new_row.item;

        sensitive = item.sensitive;
        main_revealer.reveal_child = true;
        motion_top_revealer.reveal_child = false;
        repeat_revealer.reveal_child = false;
        itemrow_box.remove_css_class ("duplicated");
        content_label.remove_css_class ("dimmed");
        due_label.remove_css_class ("date-updated");

        labels_summary.rebind (item);
        update_request ();
        show_collapsed ();
        check_hide_subtask_button ();

        connect_item_signals ();
        follow_task_row ();
        join_view ();
        end_quiet ();

        // The focus can't move while the list changes.
        if (item.just_duplicated) {
            Idle.add (() => {
                flash_if_duplicated ();
                return GLib.Source.REMOVE;
            });
        }
    }

    private Gtk.Revealer[] revealers () {
        return {
            main_revealer, motion_top_revealer, checked_button_revealer, due_box_revealer, repeat_revealer,
            description_image_revealer, reminder_revealer, deadline_revealer, project_name_label_revealer,
            select_revealer, hide_subtask_revealer
        };
    }

    private void begin_quiet () {
        checked_button.add_css_class ("rebinding");
        hide_subtask_button.add_css_class ("rebinding");
        foreach (var revealer in revealers ()) {
            revealer.transition_duration = 0;
        }
    }

    private void end_quiet () {
        foreach (var revealer in revealers ()) {
            revealer.transition_duration = REVEAL_DURATION;
        }

        // The new style is only looked up in the next frame.
        quiet_frames = 2;
        if (quiet_id == 0) {
            quiet_id = add_tick_callback (() => {
                if (--quiet_frames > 0) {
                    return GLib.Source.CONTINUE;
                }

                checked_button.remove_css_class ("rebinding");
                hide_subtask_button.remove_css_class ("rebinding");
                quiet_id = 0;
                return GLib.Source.REMOVE;
            });
        }
    }

    private void drop_editor () {
        if (editor == null) {
            return;
        }

        editor.clean_up ();
        content_entry_revealer.child = null;
        hide_loading_revealer.child = null;
        detail_revealer.child = null;
        add_subtasks_button_revealer.child = null;
        show_subtasks_revealer.child = null;
        editor = null;
    }

    private void show_collapsed () {
        if (item.collapsed) {
            hide_subtask_button.add_css_class ("opened");
        } else {
            hide_subtask_button.remove_css_class ("opened");
        }
    }

    private static void disconnect_all (Gee.HashMap<ulong, GLib.Object> handlers) {
        foreach (var entry in handlers.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        handlers.clear ();
    }

    private void update_depth () {
        margin_start = (int) task_row.depth * SUBTASK_INDENT;
    }

    private void begin_multi_select () {
        select_revealer.reveal_child = true;
        checked_button.sensitive = false;
        update_drag_and_drop ();

        if (task_row != null && task_row.selected) {
            select_checkbutton.active = true;
            base.select_row (true);
        }
    }

    public override void select_row (bool active) {
        base.select_row (active);

        if (task_row != null) {
            task_row.selected = active;
        }
    }

    protected override Gtk.Widget frame {
        get {
            return itemrow_box;
        }
    }

    protected override bool editing {
        get {
            return edit;
        }
    }

    protected override void before_complete () {
        if (edit) {
            edit = false;
        }
    }

    protected override void release_attention () {
        if (Services.Settings.get_default ().settings.get_boolean ("attention-at-one") && edit) {
            Services.EventBus.get_default ().item_edit_active = false;
            Services.EventBus.get_default ().dim_content (false, "");
        }
    }

    protected override void set_children_sensitive (bool sensitive) {
        if (subitems != null) {
            subitems.sensitive = sensitive;
        }
    }

    private void connect_signals () {
        var handle_gesture_click = new Gtk.GestureClick ();
        itemrow_box.add_controller (handle_gesture_click);
        signals_map[handle_gesture_click.pressed.connect ((n_press, x, y) => {
            if (Services.Settings.get_default ().settings.get_boolean ("attention-at-one") && 
                Services.EventBus.get_default ().item_edit_active && !edit) {
                handle_gesture_click.set_state (Gtk.EventSequenceState.CLAIMED);
            }
        })] = handle_gesture_click;
        
        signals_map[handle_gesture_click.released.connect ((n_press, x, y) => {
            var modifier = handle_gesture_click.get_current_event_state ();

            if ((modifier & Gdk.ModifierType.SHIFT_MASK) != 0 &&
                Services.EventBus.get_default ().multi_select_active_in (this)) {
                Services.EventBus.get_default ().select_range (this);
                return;
            }

            if ((modifier & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)) != 0 &&
                !Services.EventBus.get_default ().multi_select_active_elsewhere (this)) {
                Idle.add (() => {
                    if (item.project == null) {
                        return GLib.Source.REMOVE;
                    }
                    
                    if (!Services.EventBus.get_default ().multi_select_enabled) {
                        Services.EventBus.get_default ().begin_multi_select_from (this);
                        item.project.show_multi_select = true;
                    }
                    
                    select_checkbutton.active = !select_checkbutton.active;
                    selected_toggled (select_checkbutton.active);
                    
                    return GLib.Source.REMOVE;
                });
                
                return;
            }
            
            if (Services.EventBus.get_default ().multi_select_active_in (this)) {
                select_checkbutton.active = !select_checkbutton.active;
                selected_toggled (select_checkbutton.active);
                return;
            }
            
            if (edit) {
                return;
            }
            
            if (Services.Settings.get_default ().settings.get_boolean ("attention-at-one")) {
                if (Services.EventBus.get_default ().item_edit_active) {
                    Services.EventBus.get_default ().close_item_edit ();
                    return;
                }
            }
            
            show_details ();
        })] = handle_gesture_click;

        signals_map[activate.connect (() => {
            show_details ();
        })] = this;

        signals_map[Services.EventBus.get_default ().item_selected.connect ((item_id) => {
            edit = item.id == item_id;
        })] = Services.EventBus.get_default ();

        var checked_button_gesture = new Gtk.GestureClick ();
        checked_button.add_controller (checked_button_gesture);
        signals_map[checked_button_gesture.pressed.connect (() => {
            checked_button_gesture.set_state (Gtk.EventSequenceState.CLAIMED);
            checked_button.active = !checked_button.active;
            checked_toggled (checked_button.active);
        })] = checked_button_gesture;

        signals_map[checked_button.toggled.connect (() => {
            if (!checked_button_gesture.is_active () && !_recurrency_reset && !_syncing_checked) {
                checked_toggled (checked_button.active);
            }
        })] = checked_button;

        signals_map[
            Services.Settings.get_default ().settings.changed["underline-completed-tasks"].connect (update_request)
        ] = Services.Settings.get_default ();

        signals_map[
            Services.Settings.get_default ().settings.changed["clock-format"].connect (update_request)
        ] = Services.Settings.get_default ();

        var menu_handle_gesture = new Gtk.GestureClick ();
        menu_handle_gesture.set_button (3);
        itemrow_box.add_controller (menu_handle_gesture);
        signals_map[menu_handle_gesture.pressed.connect ((n_press, x, y) => {
            menu_handle_gesture.set_state (Gtk.EventSequenceState.CLAIMED);
            open_menu (x, y);
        })] = menu_handle_gesture;

        var multiselect_gesture = new Gtk.GestureClick ();
        select_checkbutton.add_controller (multiselect_gesture);
        signals_map[multiselect_gesture.pressed.connect (() => {
            multiselect_gesture.set_state (Gtk.EventSequenceState.CLAIMED);

            if ((multiselect_gesture.get_current_event_state () & Gdk.ModifierType.SHIFT_MASK) != 0) {
                Services.EventBus.get_default ().select_range (this);
                return;
            }

            select_checkbutton.active = !select_checkbutton.active;
            selected_toggled (select_checkbutton.active);
        })] = multiselect_gesture;

        signals_map[Services.EventBus.get_default ().show_multi_select.connect ((active) => {
            if (active && !Services.EventBus.get_default ().is_multi_select_target (this)) {
                return;
            }

            if (active) {
                begin_multi_select ();
            } else {
                select_revealer.reveal_child = false;
                checked_button.sensitive = true;

                update_drag_and_drop ();

                if (select_checkbutton.active) {
                    select_checkbutton.active = false;
                    select_row (false);
                }
            }
        })] = Services.EventBus.get_default ();

        signals_map[map.connect (flash_if_duplicated)] = this;

        signals_map[hide_subtask_button.clicked.connect (() => {
            item.collapsed = !item.collapsed;
            Services.Store.instance ().save_item_collapsed (item);
        })] = hide_subtask_button;

        if (subitems != null) {
            signals_map[subitems.children_changes.connect (check_hide_subtask_button)] = subitems;
        }

        signals_map[Services.EventBus.get_default ().drag_items_end.connect ((project_id) => {
            if (item.project_id == project_id) {
                motion_top_revealer.reveal_child = false;
            }
        })] = Services.EventBus.get_default ();

        signals_map[Services.EventBus.get_default ().close_item_edit.connect (() => {
            if (edit) {
                edit = false;
            }
        })] = Services.EventBus.get_default ();

        signals_map[Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            if (!edit) {
                if (active) {
                    if (item.id != focused_item_id) {
                        itemrow_box.add_css_class ("dimmed");
                        
                    }
                } else {
                    itemrow_box.remove_css_class ("dimmed");
                    
                }
            } else if (!active && edit) {
                edit = false;
            }
        })] = Services.EventBus.get_default ();


        signals_map[Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            if (active) {
                show_subtasks_revealer.add_css_class ("dimmed");
            } else {
                show_subtasks_revealer.remove_css_class ("dimmed");
            }
        })] = Services.EventBus.get_default ();

        signals_map[Services.EventBus.get_default ().day_changed.connect (() => {
            update_request ();
        })] = Services.EventBus.get_default ();

        signals_map[notify["edit"].connect (() => {
            if (!edit) {
                if (Services.Settings.get_default ().settings.get_boolean ("attention-at-one")) {
                    Services.EventBus.get_default ().item_edit_active = false;
                    Services.EventBus.get_default ().dim_content (false, "");
                }
            }
        })] = this;

        connect_item_signals ();
    }

    private void connect_item_signals () {
        item_signals[item.loading_change.connect (() => {
            is_loading = item.loading;
        })] = item;

        item_signals[item.sensitive_change.connect (() => {
            sensitive = item.sensitive;
        })] = item;

        item_signals[item.collapsed_change.connect (() => {
            if (subitems != null) {
                subitems.reveal_child = item.collapsed;
            }

            show_collapsed ();
        })] = item;

        item_signals[item.show_item_changed.connect (() => {
            main_revealer.reveal_child = item.show_item;
        })] = item;

        item_signals[item.reminder_added.connect ((reminder) => {
            if (editor != null) {
                editor.reminder_button.add_reminder (reminder, item.reminders);
            }
            check_reminders ();
        })] = item;

        item_signals[item.reminder_deleted.connect ((reminder) => {
            if (editor != null) {
                editor.reminder_button.delete_reminder (reminder, item.reminders);
            }
            check_reminders ();
        })] = item;
    }

    private void ensure_editor () {
        if (editor != null) {
            return;
        }

        editor = new Widgets.TaskEditor (item);
        content_entry_revealer.child = editor.title_view;
        hide_loading_revealer.child = editor.top_right_box;
        detail_revealer.child = editor.details;
        add_subtasks_button_revealer.child = editor.add_subtasks_button;
        show_subtasks_revealer.child = editor.show_subtasks_button;

        item_signals[editor.close_requested.connect (() => {
            edit = false;
        })] = editor;

        item_signals[editor.text_edited.connect (update_content_description)] = editor;

        item_signals[editor.add_subtask_requested.connect (() => {
            var dialog = new Dialogs.QuickAdd ();
            dialog.for_base_object (item);
            dialog.present (this);
        })] = editor;

        item_signals[editor.move_requested.connect (move)] = editor;
        item_signals[editor.delete_requested.connect (() => {
            delete_request ();
        })] = editor;

        item_signals[editor.pin_toggled.connect (() => {
            item.update_pin (!item.pinned);
            release_attention ();
        })] = editor;
    }

    private void show_details () {
        if (Services.Settings.get_default ().settings.get_boolean ("open-task-sidebar")) {
            Services.EventBus.get_default ().open_item_from (this, item);
            return;
        }

        edit = true;

        if (Services.Settings.get_default ().settings.get_boolean ("attention-at-one")) {
            Services.EventBus.get_default ().focus_item (this, item.id);
        }
    }

    public void check_hide_subtask_button () {
        if (!edit) {
            hide_subtask_revealer.reveal_child = has_subtasks;
        }
    }

    public override bool is_editing {
        get {
            return _edit;
        }
    }

    public override bool can_reorder {
        get {
            return drag_enabled && reorder_enabled;
        }
    }

    public override void open_details () {
        if (Services.Settings.get_default ().settings.get_boolean ("attention-at-one") &&
            Services.EventBus.get_default ().item_edit_active) {
            Services.EventBus.get_default ().close_item_edit ();
        }

        show_details ();
    }

    protected override void shift (int step) {
        if (task_row == null) {
            base.shift (step);
            return;
        }

        Utils.TaskUtils.move_by (item, step);
        Services.EventBus.get_default ().item_reordered (this, item);
    }

    private void return_focus_to_row () {
        var window = get_root () as Gtk.Window;
        var focus = window != null ? window.get_focus () : null;
        if (get_mapped () && (focus == null || focus.is_ancestor (this))) {
            grab_focus ();
        }
    }

    public override void toggle_selected () {
        select_checkbutton.active = !select_checkbutton.active;
        selected_toggled (select_checkbutton.active);
    }

    public override void toggle_checked () {
        if (checked_button.sensitive) {
            checked_button.active = !checked_button.active;
        }
    }

    public override void select_in_multi_select () {
        if (!select_checkbutton.active) {
            select_checkbutton.active = true;
            selected_toggled (true);
        }
    }

    private void update_content_description () {
        if (item.content != editor.title) {
            item.content = editor.title;
            item.item_type = item.content.has_prefix ("* ") ? ItemType.NOTE : ItemType.TASK;
            content_label.label = MarkdownProcessor.get_default ().markup_string (item.content);
            content_label.update_property (Gtk.AccessibleProperty.LABEL, item.content, -1);
            _verify_item_type ();
            item.update_async_timeout (update_id);
            return;
        }

        string? description = editor.description;
        if (description != null && item.description != description) {
            item.description = description;
            item.update_async_timeout (update_id);
        }
    }

    public override void update_request () {
        if (_recurrency_reset) {
            return;
        }

        if (complete_timeout <= 0) {
            Util.get_default ().set_widget_priority (item.priority, checked_button);
            _syncing_checked = true;
            checked_button.active = item.completed;
            _syncing_checked = false;

            if (item.completed && Services.Settings.get_default ().settings.get_boolean ("underline-completed-tasks")) {
                content_label.add_css_class ("line-through");
            } else {
                content_label.remove_css_class ("line-through");
            }
        }

        content_label.label = MarkdownProcessor.get_default ().markup_string (item.content);
        content_label.update_property (Gtk.AccessibleProperty.LABEL, item.content, -1);

        // ItemType
        _verify_item_type ();

        if (editor != null) {
            editor.sync ();
        }

        project_name_label.label = item.project.name;
        if (item.has_parent) {
            if (item.parent.has_parent) {
                project_name_label.label += " /…/ " + item.parent.content;
            } else {
                project_name_label.label += " / " + item.parent.content;
            }
        }

        labels_summary.update_request ();

        check_due ();
        check_description ();
        check_reminders ();
        check_deadline ();

        if (edit) {
            add_css_class ("task-editing");
        } else {
            remove_css_class ("task-editing");
        }
    }

    private void _verify_item_type () {
        bool is_task = item.item_type == ItemType.TASK && !item.content.has_prefix ("* ");

        if (is_task) {
            checked_button_revealer.reveal_child = true;
            content_box.margin_start = 6;
        } else {
            checked_button_revealer.reveal_child = false;
            content_box.margin_start = 0;
        }

        if (editor != null) {
            editor.sync_item_type ();
        }
    }

    private void check_description () {
        bool has_description = !edit && item.description != null && Util.get_default ().line_break_to_space (item.description).length > 0;
        if (has_description && description_image_revealer.child == null) {
            description_image_revealer.child = new Gtk.Image.from_icon_name ("paper-symbolic") {
                valign = Gtk.Align.CENTER,
                margin_start = 6,
                css_classes = { "dimmed" },
                pixel_size = 12
            };
        }

        description_image_revealer.reveal_child = has_description;
    }

    protected override void check_reminders () {
        if (reminder_count == null) {
            if (item.reminders.size <= 0) {
                return;
            }

            reminder_count = new Gtk.Label (null) {
                css_classes = { "caption" }
            };

            var reminder_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 3) {
                valign = Gtk.Align.CENTER,
                margin_start = 6,
                margin_top = 1,
                css_classes = { "dimmed" }
            };
            reminder_box.append (new Gtk.Image.from_icon_name ("alarm-symbolic") {
                pixel_size = 12
            });
            reminder_box.append (reminder_count);
            reminder_revealer.child = reminder_box;
        }

        base.check_reminders ();
    }

    private void check_deadline () {
        if (deadline_box == null) {
            if (!item.has_deadline) {
                return;
            }

            deadline_label = new Gtk.Label (null) {
                css_classes = { "caption" }
            };

            deadline_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 3) {
                valign = CENTER
            };
            deadline_box.append (new Gtk.Image.from_icon_name ("delay-long-small-symbolic") {
                pixel_size = 12
            });
            deadline_box.append (deadline_label);
            deadline_revealer.child = deadline_box;
        }

        deadline_box.remove_css_class ("error");
        deadline_box.remove_css_class ("dimmed");

        if (item.has_deadline) {
            deadline_label.label = Utils.Datetime.get_relative_time_from_date (item.deadline_datetime);
            
            var date_only = Utils.Datetime.get_date_only (item.deadline_datetime);
            bool is_overdue = Utils.Datetime.is_today (date_only) || 
                              Utils.Datetime.is_yesterday (date_only) || 
                              Utils.Datetime.is_overdue (date_only);
            
            if (is_overdue) {
                deadline_box.add_css_class ("error");
            } else {
                deadline_box.add_css_class ("dimmed");
            }
        } else {
            deadline_label.label = "";
        }

        deadline_revealer.reveal_child = !edit && item.has_deadline;
    }

    public override void hide_destroy () {
        clean_up ();

        main_revealer.reveal_child = false;
        Timeout.add (main_revealer.transition_duration, () => {
            var list_parent = (Gtk.ListBox) parent;
            list_parent.remove (this);
            return GLib.Source.REMOVE;
        });
    }


    protected override void recurrency_update_complete (GLib.DateTime next_recurrency) {
        reset_after_recurrence ();
        check_due ();

        check_deadline ();

        if (editor != null) {
            editor.sync ();
        }

        // Re-trigger the flash even if the class is still present from a rapid previous completion.
        due_label.remove_css_class ("date-updated");
        Timeout.add (10, () => {
            due_label.add_css_class ("date-updated");
            return GLib.Source.REMOVE;
        });
        Timeout.add (1200, () => {
            due_label.remove_css_class ("date-updated");
            return GLib.Source.REMOVE;
        });

        var title = _("Task completed · Next: %s").printf (
            Utils.Datetime.get_relative_date_from_date (next_recurrency)
        );
        var toast = Util.get_default ().create_toast (title, 3);
        Services.EventBus.get_default ().send_toast (toast);
    }

    /**
     * Keeps dragging and dropping onto a row (to make a subtask) but removes the targets for
     * reordering, here and in every subtask row, including ones added later.
     */
    public void disable_reorder () {
        reorder_enabled = false;

        update_drag_and_drop ();

        if (subitems != null) {
            subitems.disable_reorder ();
        }
    }

    public void disable_drag_and_drop () {
        drag_enabled = false;
        update_drag_and_drop ();
        if (subitems != null) {
            subitems.disable_drag_and_drop ();
        }
    }

    private void update_drag_and_drop () {
        bool enabled = drag_enabled && !item.checked;
        drag.update (enabled && !edit && !select_revealer.reveal_child, enabled, enabled && reorder_enabled);
    }

    public void drag_begin () {
        itemrow_box.add_css_class ("drop-begin");
        main_revealer.reveal_child = false;
        Services.EventBus.get_default ().drag_started_from (this, item.project_id);
    }

    public void drag_end () {
        itemrow_box.remove_css_class ("drop-begin");
        main_revealer.reveal_child = item.show_item;
        Services.EventBus.get_default ().drag_n_drop_active (item.project_id, false);
    }

    public override bool can_add_subtasks {
        get {
            return !item.project.is_deck &&
                !(item.project.source_type == SourceType.GOOGLE_TASKS && item.has_parent);
        }
    }

    public override void clean_up () {
        disconnect_all (signals_map);
        disconnect_all (item_signals);

        if (quiet_id != 0) {
            remove_tick_callback (quiet_id);
            quiet_id = 0;
        }

        if (task_row != null) {
            release_attention ();
            if (itemrow_box.has_css_class ("drop-begin")) {
                drag_end ();
            }
        }

        if (subitems != null) {
            subitems.clean_up ();
        }

        if (editor != null) {
            editor.clean_up ();
        }
    }
}

