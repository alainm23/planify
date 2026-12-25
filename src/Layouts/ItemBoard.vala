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

public class Layouts.ItemBoard : Layouts.ItemBase {
    private Gtk.Revealer checked_button_revealer;
    private Gtk.Box content_box;

    private Widgets.LoadingButton hide_loading_button;
    private Gtk.Revealer hide_loading_revealer;

    private Gtk.Label description_label;
    private Gtk.Revealer description_revealer;

    private Gtk.Label deadline_label;
    private Gtk.Revealer deadline_revealer;
    private Gtk.Box deadline_box;

    private Gtk.Label subtaks_label;
    private Gtk.Revealer subtaks_revealer;
    private Gtk.Revealer footer_revealer;

    public Gtk.Box handle_grid;
    public Adw.Bin card_widget;
    public Gtk.Box footer_box;

    private bool _is_loading;
    public override bool is_loading {
        set {
            _is_loading = value;

            hide_loading_button.is_loading = _is_loading;
            set_loading_state (_is_loading);
        }

        get {
            return _is_loading;
        }
    }

    public bool pin_mode { get; construct; default = false; }

    public ItemBoard (Models.TaskRow task_row) {
        Object (
            item: task_row.item,
            task_row: task_row
        );
    }

    public ItemBoard.pinned (Objects.Item item) {
        Object (
            item: item,
            pin_mode: true
        );
    }

    public override bool focus (Gtk.DirectionType direction) {
        // Pinned cards live in a WrapBox, where ListBoxRow's focus handling
        // cannot select a row. Keep keyboard navigation within the card's controls.
        if (pin_mode) {
            return child != null && child.child_focus (direction);
        }

        return base.focus (direction);
    }

    public override bool grab_focus () {
        if (pin_mode) {
            return child != null && child.child_focus (Gtk.DirectionType.TAB_FORWARD);
        }

        return base.grab_focus ();
    }

    ~ItemBoard () {
        debug ("Destroying - Layouts.ItemBoard - %s\n".printf (item.content));
    }

    construct {
        add_css_class ("row");
        add_css_class ("no-padding");
        add_css_class ("board-item");

        motion_top_grid = new Gtk.Grid () {
            css_classes = { "drop-area", "drop-target" },
            margin_bottom = 3
        };

        motion_top_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = motion_top_grid
        };

        checked_button = new Gtk.CheckButton () {
            valign = Gtk.Align.START,
            css_classes = { "priority-color" }
        };

        checked_button_revealer = new Gtk.Revealer () {
            child = checked_button,
            transition_type = SLIDE_RIGHT,
            reveal_child = true
        };

        content_label = new Gtk.Label (item.content) {
            wrap = true,
            hexpand = true,
            wrap_mode = Pango.WrapMode.WORD_CHAR,
            xalign = 0,
            yalign = 0,
            use_markup = true
        };
        content_label.has_tooltip = true;
        content_label.query_tooltip.connect (query_content_tooltip);

        hide_loading_button = new Widgets.LoadingButton.with_icon ("pin-symbolic", 16) {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            tooltip_text = _ ("Unpin"),
            css_classes = { "min-height-0", "view-button", "card" },
            margin_end = 6,
            margin_top = 6
        };

        hide_loading_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            valign = Gtk.Align.START,
            halign = Gtk.Align.END,
            vexpand = true,
            can_target = false,
            child = hide_loading_button
        };
        
        signals_map[hide_loading_revealer.notify["reveal-child"].connect (() => {
            hide_loading_revealer.can_target = hide_loading_revealer.reveal_child;
        })] = hide_loading_revealer;

        select_checkbutton = new Gtk.CheckButton () {
            valign = Gtk.Align.CENTER,
            margin_start = 6,
            css_classes = { "circular-check" }
        };

        select_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = select_checkbutton
        };

        content_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_top = 6,
            margin_start = 6,
            margin_end = 6
        };

        content_box.add_css_class ("transition");
        content_box.append (checked_button_revealer);
        content_box.append (content_label);
        content_box.append (select_revealer);

        description_label = new Gtk.Label (null) {
            xalign = 0,
            lines = 1,
            ellipsize = Pango.EllipsizeMode.END,
            margin_start = 30,
            margin_end = 6,
            css_classes = { "dimmed", "caption", "transition" }
        };
        description_label.has_tooltip = true;
        description_label.query_tooltip.connect ((x, y, keyboard, tooltip) => {
            tooltip.set_text (item.description.strip ());
            return true;
        });

        description_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = description_label
        };

        // Due Label
        due_label = new Gtk.Label (null) {
            valign = Gtk.Align.CENTER,
            css_classes = { "caption" }
        };

        var repeat_image = new Gtk.Image.from_icon_name ("playlist-repeat-symbolic") {
            pixel_size = 12,
            margin_top = 3,
            margin_start = 6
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

        labels_summary = new Widgets.LabelsSummary (item, true) {
            end_margin = 6
        };

        var reminder_icon = new Gtk.Image.from_icon_name ("alarm-symbolic") {
            pixel_size = 12
        };

        reminder_count = new Gtk.Label (item.reminders.size.to_string ());
        reminder_count.add_css_class ("caption");

        var reminder_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 3) {
            valign = Gtk.Align.CENTER,
            margin_end = 6
        };
        reminder_box.add_css_class ("upcoming-grid");

        reminder_box.append (reminder_icon);
        reminder_box.append (reminder_count);

        reminder_revealer = new Gtk.Revealer () {
            transition_type = SLIDE_RIGHT,
            child = reminder_box
        };

        subtaks_label = new Gtk.Label (null);
        subtaks_label.add_css_class ("caption");

        var subtaks_container = new Adw.Bin () {
            child = subtaks_label,
            margin_end = 6
        };
        subtaks_container.add_css_class ("upcoming-grid");

        subtaks_revealer = new Gtk.Revealer () {
            transition_type = SLIDE_RIGHT,
            child = subtaks_container
        };

        var deadline_icon = new Gtk.Image.from_icon_name ("delay-long-small-symbolic") {
            pixel_size = 12
        };

        deadline_label = new Gtk.Label (null);
        deadline_label.add_css_class ("caption");

        deadline_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 3) {
            valign = Gtk.Align.CENTER,
            hexpand = true,
            halign = END,
            css_classes = { "dimmed" }
        };

        deadline_box.append (deadline_icon);
        deadline_box.append (deadline_label);

        deadline_revealer = new Gtk.Revealer () {
            transition_type = SLIDE_RIGHT,
            child = deadline_box
        };

        footer_box = new Gtk.Box (HORIZONTAL, 0) {
            hexpand = true,
            margin_start = 30,
            margin_top = 3,
            margin_end = 12
        };

        footer_box.append (due_box_revealer);
        footer_box.append (labels_summary);
        footer_box.append (reminder_revealer);
        footer_box.append (subtaks_revealer);
        footer_box.append (deadline_revealer);

        footer_revealer = new Gtk.Revealer () {
            transition_type = SLIDE_DOWN,
            child = footer_box
        };

        handle_grid = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        handle_grid.append (content_box);
        handle_grid.append (description_revealer);
        handle_grid.append (footer_revealer);

        card_widget = new Adw.Bin () {
            margin_top = 3,
            margin_end = 3,
            margin_bottom = 3,
            child = handle_grid
        };

        card_widget.add_css_class ("card");
        card_widget.add_css_class ("border-radius-9");
        card_widget.add_css_class ("pb-6");
        card_widget.add_css_class ("activatable");
        card_widget.add_css_class ("task-item");

        var overlay = new Gtk.Overlay ();
        overlay.child = card_widget;
        overlay.add_overlay (hide_loading_revealer);

        var hover_ctrl = new Gtk.EventControllerMotion ();
        overlay.add_controller (hover_ctrl);

        var v_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_start = 3
        };
        v_box.append (motion_top_revealer);
        v_box.append (overlay);

        var scrolled_window = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            vscrollbar_policy = Gtk.PolicyType.NEVER,
            child = v_box
        };

        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = scrolled_window
        };

        child = main_revealer;

        apply_pin_mode ();
        connect_signals ();
        show_task ();

        if (task_row != null) {
            main_revealer.reveal_child = true;
        } else {
            Timeout.add (main_revealer.transition_duration, () => {
                main_revealer.reveal_child = true;
                return GLib.Source.REMOVE;
            });
        }

        var detail_gesture_click = new Gtk.GestureClick ();
        card_widget.add_controller (detail_gesture_click);
        signals_map[detail_gesture_click.released.connect ((n_press, x, y) => {
            if (!select_with_click (detail_gesture_click.get_current_event_state ()) && !is_dragged) {
                open_details ();
            }
        })] = detail_gesture_click;

        var menu_handle_gesture = new Gtk.GestureClick ();
        menu_handle_gesture.set_button (3);
        card_widget.add_controller (menu_handle_gesture);
        signals_map[menu_handle_gesture.pressed.connect ((n_press, x, y) => {
            if (!item.completed) {
                open_menu (x, y);
            }
        })] = menu_handle_gesture;

        signals_map[Services.Store.instance ().item_deleted.connect ((_item) => {
            if (item.id == _item.parent_id) {
                update_request ();
            }
        })] = Services.Store.instance ();

        signals_map[Services.EventBus.get_default ().item_moved.connect ((_item, old_project_id, old_section_id, old_parent_id) => {
            if (item.id == old_parent_id || item.id == _item.parent_id) {
                update_request ();
            }
        })] = Services.EventBus.get_default ();

        signals_map[Services.EventBus.get_default ().checked_toggled.connect ((_item) => {
            if (item.id == _item.parent_id) {
                update_request ();
            }
        })] = Services.EventBus.get_default ();

        signals_map[hide_loading_button.clicked.connect (() => {
            item.update_pin (false);
        })] = hide_loading_button;

        signals_map[hover_ctrl.enter.connect ((x, y) => {
            if (pin_mode) {
                hide_loading_revealer.reveal_child = true;
            }
        })] = hover_ctrl;
        signals_map[hover_ctrl.leave.connect (() => {
            if (pin_mode) {
                hide_loading_revealer.reveal_child = false;
            }
        })] = hover_ctrl;
    }

    protected override void connect_item_signals () {
        base.connect_item_signals ();
        item_signals[item.reminder_added.connect (update_request)] = item;
        item_signals[item.reminder_deleted.connect (update_request)] = item;
        item_signals[item.item_added.connect (update_request)] = item;
    }

    protected override Gtk.Revealer[] revealers () {
        return {
            main_revealer, motion_top_revealer, checked_button_revealer, description_revealer, due_box_revealer,
            repeat_revealer, reminder_revealer, subtaks_revealer, deadline_revealer, footer_revealer, select_revealer
        };
    }

    public override void open_details () {
        Services.EventBus.get_default ().open_item_from (this, item);
    }

    protected override void open_row () {
        open_details ();
    }

    protected override void recurrency_update_complete (GLib.DateTime next_recurrency) {
        reset_after_recurrence ();
        check_due ();
        update_deadline ();

        due_label.add_css_class ("date-updated");
        Timeout.add (1200, () => {
            due_label.remove_css_class ("date-updated");
            return GLib.Source.REMOVE;
        });

        var title = _ ("Completed. Next occurrence: %s").printf (Utils.Datetime.get_default_date_format_from_date (next_recurrency));
        var toast = Util.get_default ().create_toast (title, 3);

        Services.EventBus.get_default ().send_toast (toast);
    }

    public override void update_request () {
        if (_recurrency_reset) {
            return;
        }

        show_checked ();

        content_label.label = MarkdownProcessor.get_default ().markup_string (item.content);

        // ItemType
        verify_item_type ();

        description_label.label = Util.get_default ().line_break_to_space (item.description);
        description_revealer.reveal_child = description_label.label.length > 0;

        update_deadline ();
        check_due ();
        labels_summary.update_request ();
        labels_summary.check_revealer ();
        check_reminders ();
        update_subtasks ();
        footer_revealer.reveal_child = due_box_revealer.reveal_child || labels_summary.reveal_child ||
                                       reminder_revealer.reveal_child || subtaks_revealer.reveal_child || deadline_revealer.reveal_child;
    }

    private void verify_item_type () {
        if (is_task ()) {
            checked_button_revealer.reveal_child = true;
            description_label.margin_start = 30;
            footer_box.margin_start = 30;
            content_box.margin_start = 6;
        } else {
            checked_button_revealer.reveal_child = false;
            description_label.margin_start = 9;
            footer_box.margin_start = 9;
            content_box.margin_start = 3;
        }
    }

    private void update_deadline () {
        deadline_box.remove_css_class ("error");
        deadline_box.remove_css_class ("dimmed");

        if (item.has_deadline) {
            deadline_label.label = Utils.Datetime.get_relative_time_from_date (item.deadline_datetime);
            
            if (!item.completed) {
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
                deadline_box.add_css_class ("dimmed");
            }
        } else {
            deadline_label.label = "";
        }

        deadline_revealer.reveal_child = item.has_deadline;
    }

    private void update_subtasks () {
        var subtasks = Services.Store.instance ().get_subitems (item);
        subtaks_revealer.reveal_child = subtasks.size > 0;
        int checked = 0;
        foreach (Objects.Item subtask in subtasks) {
            if (subtask.checked) {
                checked++;
            }
        }
        subtaks_label.label = "%d/%d".printf (checked, subtasks.size);
    }

    private void apply_pin_mode () {
        if (!pin_mode) {
            return;
        }

        card_widget.margin_end = 6;
        card_widget.margin_top = 6;
        handle_grid.width_request = 200;
        hide_loading_button.margin_end = 1;
        hide_loading_button.margin_top = 1;
        disable_drag_and_drop ();
    }

    protected override GLib.DateTime completed_shown (GLib.DateTime completed) {
        return Utils.Datetime.get_date_only (completed);
    }

    public override Gtk.Widget frame {
        get {
            return card_widget;
        }
    }

    public void hide_widget () {
        main_revealer.reveal_child = false;
    }

    private void set_loading_state (bool loading) {
        if (pin_mode) {
            hide_loading_revealer.reveal_child = true;
        } else {
            hide_loading_revealer.reveal_child = loading;
        }
    }
}
