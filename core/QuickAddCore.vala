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

public class Layouts.QuickAddCore : Adw.Bin {
    public bool is_window_quick_add { get; construct; }
    public Objects.Item item { get; set; }

    private Gtk.Entry content_entry;
    private Widgets.LoadingButton submit_button;
    private Widgets.MarkdownEditor description_textview;
    private Gtk.ScrolledWindow description_scrolled;
    private Widgets.ItemLabels item_labels;
    private Widgets.ProjectPicker.ProjectPickerButton project_picker_button;
    private Widgets.ScheduleButton schedule_button;
    private Widgets.PriorityButton priority_button;
    private Widgets.ReminderPicker.ReminderButton reminder_button;
    private Widgets.DeadlineButton deadline_button;
    private Widgets.DeadlineButton deadline_button_detail;
    private Widgets.LabelPicker.LabelButton label_button;
    private Widgets.PinButton pin_button;
    private Gtk.MenuButton attachments_button;
    private Gtk.Label attachments_count;
    private Gtk.Label attachments_header_count;
    private Gtk.ListBox attachments_listbox;
    private Gee.ArrayList<File> pending_attachments = new Gee.ArrayList<File> ();
    private Gtk.Image added_image;
    private Gtk.Stack main_stack;
    private Widgets.BounceBin bounce_bin;
    private Gtk.ToggleButton create_more_button;
    private Gtk.Revealer info_revealer;
    private Gtk.Overlay animation_overlay;
    private Gtk.Fixed animation_container;
    private Adw.HeaderBar headerbar;
    private Gtk.Label success_label;
    private Widgets.LabelPicker.LabelQuickPicker labels_quick_picker;
    private bool labels_popover_handling_esc = false;
    private bool labels_selection_in_progress = false;

    public signal void hide_destroy ();
    public signal void send_interface_id (string id);
    public signal void add_item_db (Objects.Item item, Gee.ArrayList<Objects.Reminder> reminders);
    public signal void error (HttpResponse response);
    public signal void parent_can_close (bool active);

    public bool ctrl_pressed { get; set; default = false; }
    public bool shift_pressed { get; set; default = false; }
    public bool labels_picker_activate_shortcut { get; set; default = false; }
    public bool project_picker_activate_shortcut { get; set; default = false; }
    public bool reminder_picker_activate_shortcut { get; set; default = false; }
    private bool shift_enter_used { get; set; default = false; }
    
    public enum FocusedWidget {
        CONTENT_ENTRY,
        DESCRIPTION_TEXTVIEW
    }
    
    public FocusedWidget current_focus { get; private set; default = FocusedWidget.CONTENT_ENTRY; }
    
    private Objects.DueDate? preserved_duedate = null;
    private Objects.DueDate? forced_duedate = null;
    private bool preserved_pinned = false;
    private int preserved_priority = Constants.PRIORITY_4;
    private Gee.HashMap<string, Objects.Label>? preserved_labels = null;
    private string preserved_deadline = "";
    private bool restoring_labels = false;

    public const string SHORTCUTS_KEY_PROJECTS = "#";
    public const string SHORTCUTS_KEY_REMINDERS = "!";

    private Gee.HashMap<string, GLib.Regex> shortcuts_regex_map = new Gee.HashMap<string, GLib.Regex> ();
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();
    
    private Gtk.EventControllerKey destroy_controller;
    private Gtk.EventControllerKey content_controller_key;
    private Gtk.EventControllerKey event_controller_key;
    private Gtk.ShortcutController shortcut_controller;
    private uint date_detection_timeout_id = 0;
    private string last_detected_date_text = "";
    private string detected_due_date = "";
    private bool date_auto_detection_enabled = true;
    private Chrono.Core chrono;

    public int position { get; set; default = -1; }
    public NewTaskPosition new_task_position { get; set; default = Services.Settings.get_default ().get_new_task_position (); }

    public bool is_loading {
        set {
            submit_button.is_loading = value;

            submit_button.sensitive = !value;
            content_entry.sensitive = !value;
            description_textview.sensitive = !value;
        }

        get {
            return submit_button.is_loading;
        }
    }

    public QuickAddCore (bool is_window_quick_add = false) {
        Object (
            is_window_quick_add: is_window_quick_add
        );
    }

    ~QuickAddCore () {
        debug ("Destroying - Layouts.QuickAddCore\n");
    }

    construct {
        chrono = new Chrono.Core (Util.get_date_parser_language ());
        date_auto_detection_enabled = Services.Settings.get_default ().settings.get_boolean ("smart-date-recognition");
        
        item = new Objects.Item ();
        item.project_id = Services.Settings.get_default ().settings.get_string ("local-inbox-project-id");
        item.priority = Util.get_default ().get_default_priority ();

        if (Services.Settings.get_default ().settings.get_boolean ("quick-add-save-last-project")) {
            var project = Services.Store.instance ().get_project (Services.Settings.get_default ().settings.get_string ("quick-add-project-selected"));

            if (project != null) {
                item.project_id = project.id;
            }

            var section = Services.Store.instance ().get_section (Services.Settings.get_default ().settings.get_string ("quick-add-section-selected"));

            if (section != null && section.project_id == item.project_id) {
                item.section_id = section.id;
            }
        }

        var info_button = new Gtk.MenuButton () {
            popover = build_tip_popover (),
            child = new Gtk.Image.from_icon_name ("dialog-information-symbolic")
        };
        info_button.add_css_class ("flat");

        success_label = new Gtk.Label (_("Task added successfully!")) {
            visible = false
        };
        success_label.add_css_class ("font-bold");
        success_label.add_css_class ("caption");

        headerbar = new Adw.HeaderBar () {
            title_widget = success_label,
            hexpand = true,
            css_classes = { "flat" }
        };

        headerbar.pack_end (info_button);

        content_entry = new Gtk.Entry () {
            hexpand = true,
            placeholder_text = _("To-do name"),
            has_frame = false
        };

        labels_quick_picker = new Widgets.LabelPicker.LabelQuickPicker ();
        labels_quick_picker.source = item.project.source;
        labels_quick_picker.set_parent (content_entry);
        
        labels_quick_picker.show.connect (() => {
            parent_can_close (false);
        });
        
        labels_quick_picker.closed.connect (() => {
            labels_popover_handling_esc = false;
            parent_can_close (true);
            
            if (labels_selection_in_progress) {
                Timeout.add (50, () => {
                    labels_selection_in_progress = false;
                    return GLib.Source.REMOVE;
                });
            }
        });
        
        labels_quick_picker.label_selected.connect ((label) => {
            handle_label_selection (label);
        });

        var info_icon = new Gtk.Image.from_icon_name ("info-outline-symbolic") {
            css_classes = { "error" },
            tooltip_text = _("This field is required")
        };

        info_revealer = new Gtk.Revealer () {
            child = info_icon,
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT
        };

        var content_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            valign = Gtk.Align.CENTER,
            hexpand = true,
            margin_top = 9,
            margin_bottom = 9,
            margin_start = 12,
            margin_end = 12
        };

        content_box.append (content_entry);
        content_box.append (info_revealer);

        description_textview = new Widgets.MarkdownEditor () {
            margin_start = 14,
            margin_end = 6,
            margin_top = 12,
            placeholder_text = _("Add a description…")
        };

        description_scrolled = new Gtk.ScrolledWindow () {
            hscrollbar_policy = NEVER,
            min_content_height = 100,
            propagate_natural_height = false,
            child = description_textview
        };

        signal_map[description_textview.buffer.notify["cursor-position"].connect (() => {
            Idle.add (() => {
                var cursor = description_textview.buffer.get_insert ();
                Gtk.TextIter iter;
                description_textview.buffer.get_iter_at_mark (out iter, cursor);
                
                Gdk.Rectangle rect;
                description_textview.text_view.get_iter_location (iter, out rect);
                
                var vadj = description_scrolled.vadjustment;
                var cursor_y = rect.y + rect.height;
                var visible_height = vadj.page_size;
                var margin = 20;
                
                if (cursor_y > vadj.value + visible_height - margin) {
                    vadj.value = cursor_y - visible_height + margin;
                } else if (rect.y < vadj.value + margin) {
                    vadj.value = rect.y - margin;
                }
                
                return Source.REMOVE;
            });
        })] = description_textview.buffer;

        item_labels = new Widgets.ItemLabels () {
            margin_start = 12,
            top_margin = 12,
            item = item
        };

        schedule_button = new Widgets.ScheduleButton () {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Set date"), "Ctrl + d"),
        };

        deadline_button_detail = new Widgets.DeadlineButton.with_detail () {
            reveal_content = false
        };

        var dates_box = new Gtk.Box (VERTICAL, 0);
        dates_box.append (schedule_button);
        dates_box.append (deadline_button_detail);

        label_button = new Widgets.LabelPicker.LabelButton () {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Add Labels"), "@"),
            source = item.project.source
        };

        priority_button = new Widgets.PriorityButton () {
            tooltip_markup = Util.get_default ().markup_accels_tooltip (_("Set The Priority"), { "p1", "p2", "p3", "p4" }),
        };
        priority_button.update_from_item (item);

        reminder_button = new Widgets.ReminderPicker.ReminderButton (true) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Add Reminders"), "!"),
        };

        deadline_button = new Widgets.DeadlineButton ();

        pin_button = new Widgets.PinButton ();

        // Files picked here are attached once the task is saved. Hidden in the standalone Quick Add
        // window, which runs as its own process: the main app wouldn't see the attachments until restart.
        attachments_button = new Gtk.MenuButton () {
            icon_name = "mail-attachment-symbolic",
            tooltip_text = _("Add Attachments"),
            popover = build_attachments_popover (),
            css_classes = { "flat" }
        };

        attachments_count = new Gtk.Label (null) {
            css_classes = { "badge", "caption" },
            width_request = 12,
            margin_end = 3,
            halign = END,
            valign = START,
            visible = false,
            can_target = false
        };

        var attachments_overlay = new Gtk.Overlay () {
            child = attachments_button,
            visible = !is_window_quick_add
        };
        attachments_overlay.add_overlay (attachments_count);

        var action_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12) {
            margin_start = 6,
            margin_end = 6,
            margin_bottom = 6,
            margin_top = 6
        };

        var action_box_right = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            hexpand = true,
            halign = Gtk.Align.END
        };

        action_box_right.append (attachments_overlay);
        action_box_right.append (label_button);
        action_box_right.append (priority_button);
        action_box_right.append (reminder_button);
        action_box_right.append (deadline_button);
        action_box_right.append (pin_button);

        action_box.append (dates_box);
        action_box.append (action_box_right);

        var quick_add_content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_bottom = 12,
            margin_start = 12,
            margin_end = 12,
        };
        quick_add_content.add_css_class ("card");
        quick_add_content.add_css_class ("sidebar-card");
        quick_add_content.append (content_box);
        quick_add_content.append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL));
        quick_add_content.append (description_scrolled);
        quick_add_content.append (item_labels);
        quick_add_content.append (action_box);

        submit_button = new Widgets.LoadingButton.with_icon ("paper-plane-symbolic") {
            valign = CENTER,
            width_request = 32,
            tooltip_text = _("Add Task")
        };
        submit_button.add_css_class ("suggested-action");
        submit_button.add_css_class ("padding-4");

        create_more_button = new Gtk.ToggleButton () {
            tooltip_text = _("Keep adding"),
            icon_name = "arrow-turn-down-right-symbolic",
            valign = CENTER,
            active = Services.Settings.get_default ().settings.get_boolean ("quick-add-create-more")
        };
        create_more_button.add_css_class ("flat");
        create_more_button.add_css_class ("keep-adding-button");

        var submit_cancel_grid = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            hexpand = true,
            halign = END
        };

        submit_cancel_grid.append (create_more_button);
        submit_cancel_grid.append (submit_button);

        project_picker_button = new Widgets.ProjectPicker.ProjectPickerButton () {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Select a Project"), "#"),
        };
        project_picker_button.project = item.project;
        
        if (item.section_id != "") {
            project_picker_button.section = item.section;
        }

        var footer_content = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            hexpand = true,
            margin_bottom = 12,
            margin_start = 12,
            margin_end = 12
        };

        footer_content.append (project_picker_button);
        footer_content.append (submit_cancel_grid);

        var main_content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        main_content.append (headerbar);
        main_content.append (quick_add_content);
        main_content.append (footer_content);

        var warning_image = new Gtk.Image ();
        warning_image.gicon = new ThemedIcon ("dialog-warning");
        warning_image.pixel_size = 32;

        var warning_label = new Gtk.Label (_("I'm sorry, Quick Add can't find any project available, try creating a project from Planify."));
        warning_label.wrap = true;
        warning_label.max_width_chars = 42;
        warning_label.xalign = 0;

        var warning_box = new Gtk.Box (HORIZONTAL, 12) {
            margin_start = 12
        };
        warning_box.halign = Gtk.Align.CENTER;
        warning_box.valign = Gtk.Align.CENTER;
        warning_box.append (warning_image);
        warning_box.append (warning_label);

        added_image = new Gtk.Image.from_icon_name ("check-round-outline-symbolic") {
            pixel_size = 64,
            css_classes = { "quick-add-added-check" }
        };

        var added_box = new Gtk.Box (VERTICAL, 6);
        added_box.halign = Gtk.Align.CENTER;
        added_box.valign = Gtk.Align.CENTER;
        added_box.append (added_image);

        main_stack = new Gtk.Stack () {
            transition_type = Gtk.StackTransitionType.CROSSFADE
        };
        main_stack.add_named (main_content, "main");
        main_stack.add_named (warning_box, "warning");
        main_stack.add_named (added_box, "added");

        animation_container = new Gtk.Fixed () {
            can_target = false
        };

        bounce_bin = new Widgets.BounceBin () {
            child = main_stack
        };

        animation_overlay = new Gtk.Overlay ();
        animation_overlay.set_child (bounce_bin);
        animation_overlay.add_overlay (animation_container);

        Gtk.Widget container;
        if (is_window_quick_add) {
            container = new Gtk.WindowHandle () {
                child = animation_overlay
            };
        } else {
            container = new Adw.Bin () {
                child = animation_overlay
            };
        }
                
        var click_gesture = new Gtk.GestureClick ();
        click_gesture.pressed.connect ((n_press, x, y) => {
            if (labels_quick_picker != null && labels_quick_picker.visible) {
                Gtk.Allocation entry_allocation;
                content_entry.get_allocation (out entry_allocation);
                
                double entry_x, entry_y;
                if (container.translate_coordinates (content_entry, x, y, out entry_x, out entry_y)) {
                    if (entry_x < 0 || entry_x > entry_allocation.width || 
                        entry_y < 0 || entry_y > entry_allocation.height) {
                        labels_quick_picker.popdown ();
                    }
                }
            }
        });
        container.add_controller (click_gesture);

        child = container;

        Timeout.add (main_stack.transition_duration, () => {
            if (Services.Store.instance ().is_database_empty ()) {
                main_stack.visible_child_name = "warning";
            } else {
                main_stack.visible_child_name = "main";
                content_entry.grab_focus ();
            }

            return GLib.Source.REMOVE;
        });

        signal_map[submit_button.clicked.connect (add_item)] = submit_button;

        signal_map[project_picker_button.project_change.connect ((project) => {
            bool project_change = item.project_id != project.id;
            item.project_id = project.id;
            label_button.source = project.source;
            labels_quick_picker.source = project.source;

            if (Services.Settings.get_default ().settings.get_boolean ("quick-add-save-last-project")) {
                Services.Settings.get_default ().settings.set_string ("quick-add-project-selected", project.id);
            }
        })] = project_picker_button;

        signal_map[project_picker_button.section_change.connect ((section) => {
            item.section_id = section == null ? "" : section.id;

            if (Services.Settings.get_default ().settings.get_boolean ("quick-add-save-last-project")) {
                Services.Settings.get_default ().settings.set_string ("quick-add-section-selected", item.section_id);
            }
        })] = project_picker_button;

        signal_map[project_picker_button.picker_opened.connect ((active) => {
            parent_can_close (!active);

            if (!active) {
                Timeout.add (250, () => {
                    if (project_picker_activate_shortcut) {
                        entry_focus ();
                    } else {
                        restore_focus ();
                    }

                    project_picker_activate_shortcut = false;
                    return GLib.Source.REMOVE;
                });
            }
        })] = project_picker_button;

        signal_map[schedule_button.duedate_changed.connect (() => {
            set_duedate (schedule_button.duedate);
            
            if (schedule_button.duedate.date == "" && Services.Settings.get_default ().settings.get_boolean ("smart-date-recognition")) {
                date_auto_detection_enabled = true;
                last_detected_date_text = "";
            }
        })] = schedule_button;

        signal_map[schedule_button.picker_opened.connect ((active) => {
            parent_can_close (!active);

            if (!active) {
                Timeout.add (250, () => {
                    restore_focus ();
                    return GLib.Source.REMOVE;
                });
            }
        })] = schedule_button;

        signal_map[priority_button.changed.connect ((priority) => {
            set_priority (priority);
        })] = priority_button;

        signal_map[priority_button.picker_opened.connect ((active) => {
            parent_can_close (!active);

            if (!active) {
                Timeout.add (250, () => {
                    restore_focus ();
                    return GLib.Source.REMOVE;
                });
            }
        })] = priority_button;

        signal_map[label_button.labels_changed.connect ((new_labels) => {
            if (restoring_labels) {
                return;
            }
            
            set_labels (new_labels);
        })] = label_button;

        signal_map[label_button.picker_opened.connect ((active) => {
            parent_can_close (!active);

            if (!active) {
                Timeout.add (250, () => {
                    if (labels_picker_activate_shortcut) {
                        entry_focus ();
                    } else {
                        restore_focus ();
                    }

                    labels_picker_activate_shortcut = false;
                    return GLib.Source.REMOVE;
                });
            }
        })] = label_button;

        signal_map[reminder_button.picker_opened.connect ((active) => {
            parent_can_close (!active);

            if (!active) {
                Timeout.add (250, () => {
                    if (reminder_picker_activate_shortcut) {
                        entry_focus ();
                    } else {
                        restore_focus ();
                    }

                    reminder_picker_activate_shortcut = false;
                    return GLib.Source.REMOVE;
                });
            }
        })] = reminder_button;

        signal_map[attachments_button.popover.notify["visible"].connect (() => {
            parent_can_close (!attachments_button.popover.visible);
        })] = attachments_button.popover;

        signal_map[deadline_button.date_selected.connect ((date) => {
            update_deadline (date);
        })] = deadline_button;

        signal_map[deadline_button.picker_opened.connect ((active) => {
            parent_can_close (!active);

            if (!active) {
                Timeout.add (250, () => {
                    restore_focus ();
                    return GLib.Source.REMOVE;
                });
            }
        })] = deadline_button;

        signal_map[deadline_button_detail.date_selected.connect ((date) => {
            update_deadline (date);
        })] = deadline_button_detail;

        signal_map[deadline_button_detail.picker_opened.connect ((active) => {
            parent_can_close (!active);

            if (!active) {
                Timeout.add (250, () => {
                    restore_focus ();
                    return GLib.Source.REMOVE;
                });
            }
        })] = deadline_button_detail;

        signal_map[content_entry.activate.connect (() => {
            if (labels_quick_picker != null && labels_quick_picker.visible) {
                return;
            }
            add_item ();
        })] = content_entry;

        signal_map[content_entry.changed.connect (() => {
            info_revealer.reveal_child = false;
            content_entry.remove_css_class ("error");
            handle_priority_shortcut (content_entry.get_text ());
            handle_labels_popover (content_entry.get_text ());
            handle_text_trigger (SHORTCUTS_KEY_PROJECTS, content_entry.get_text ());
            handle_text_trigger (SHORTCUTS_KEY_REMINDERS, content_entry.get_text ());
            
            if (Services.Settings.get_default ().settings.get_boolean ("smart-date-recognition")) {
                handle_natural_date_detection (content_entry.get_text ());
            }
        })] = content_entry;

        content_controller_key = new Gtk.EventControllerKey ();
        content_entry.add_controller (content_controller_key);
        signal_map[content_controller_key.key_pressed.connect ((keyval, keycode, state) => {            
            if (keyval == Gdk.Key.Return && ctrl_pressed) {
                add_item ();
                return true;
            }
            
            if (keyval == Gdk.Key.Return && shift_pressed) {
                shift_enter_used = true;
                add_item ();
                return true;
            }
            
            if (labels_quick_picker != null && labels_quick_picker.visible) {
                if (keyval == Gdk.Key.Down || keyval == Gdk.Key.Up) {
                    labels_quick_picker.navigate_listbox (keyval == Gdk.Key.Down);
                    return true;
                }
                if (keyval == Gdk.Key.Return) {
                    labels_quick_picker.activate_selected ();
                    return true;
                }
            }

            return false;
        })] = content_controller_key;
        
        signal_map[content_controller_key.key_released.connect ((keyval, keycode, state) => {
            if (labels_quick_picker != null && labels_quick_picker.visible && keyval == Gdk.Key.Return) {
                labels_quick_picker.activate_selected ();
            }
        })] = content_controller_key;

        signal_map[description_textview.return_pressed.connect (() => {
            if (ctrl_pressed) {
                add_item ();
            } else if (shift_pressed) {
                shift_enter_used = true;
                add_item ();
            }
        })] = description_textview;

        var content_focus_controller = new Gtk.EventControllerFocus ();
        content_entry.add_controller (content_focus_controller);
        signal_map[content_focus_controller.enter.connect (() => {
            current_focus = FocusedWidget.CONTENT_ENTRY;
        })] = content_focus_controller;

        signal_map[description_textview.focus_in.connect (() => {
            current_focus = FocusedWidget.DESCRIPTION_TEXTVIEW;
        })] = description_textview;

        event_controller_key = new Gtk.EventControllerKey ();
        ((Gtk.Widget) this).add_controller (event_controller_key);
        signal_map[event_controller_key.key_pressed.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Control_L || keyval == Gdk.Key.Control_R) {
                ctrl_pressed = true;
            }
            
            if (keyval == Gdk.Key.Shift_L || keyval == Gdk.Key.Shift_R) {
                shift_pressed = true;
            }

            return false;
        })] = event_controller_key;

        signal_map[event_controller_key.key_released.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Control_L || keyval == Gdk.Key.Control_R) {
                ctrl_pressed = false;
            }
            
            if (keyval == Gdk.Key.Shift_L || keyval == Gdk.Key.Shift_R) {
                shift_pressed = false;
            }
        })] = event_controller_key;

        signal_map[create_more_button.toggled.connect (() => {
            Services.Settings.get_default ().settings.set_boolean ("quick-add-create-more", create_more_button.active);

            Timeout.add (250, () => {
                restore_focus ();
                return GLib.Source.REMOVE;
            });
        })] = create_more_button;

        signal_map[pin_button.changed.connect (() => {
            set_pinned (!item.pinned);

            Timeout.add (250, () => {
                restore_focus ();
                return GLib.Source.REMOVE;
            });
        })] = pin_button;

        signal_map[item_labels.label_clicked.connect ((label) => {
            var current_labels = new Gee.HashMap<string, Objects.Label> ();
            foreach (var existing_label in item.get_labels_list ()) {
                if (existing_label.id != label.id) {
                    current_labels[existing_label.id] = existing_label;
                }
            }
            
            restoring_labels = true;
            set_labels (current_labels);
            
            var labels_list = new Gee.ArrayList<Objects.Label> ();
            foreach (var lbl in current_labels.values) {
                labels_list.add (lbl);
            }
            label_button.labels = labels_list;
            
            restoring_labels = false;
        })] = item_labels;

        var open_label_shortcut = new Gtk.Shortcut (Gtk.ShortcutTrigger.parse_string ("<Control>l"), new Gtk.CallbackAction (() => {
            label_button.open_picker ();
            return true;
        }));

        var open_reminder_shortcut = new Gtk.Shortcut (Gtk.ShortcutTrigger.parse_string ("<Control>r"), new Gtk.CallbackAction (() => {
            reminder_button.open_picker ();
            return true;
        }));

        var toggle_keep_adding_shortcut = new Gtk.Shortcut (Gtk.ShortcutTrigger.parse_string ("<Control>k"), new Gtk.CallbackAction (() => {
            create_more_button.active = !create_more_button.active;
            return true;
        }));

        var open_schedule_shortcut = new Gtk.Shortcut (Gtk.ShortcutTrigger.parse_string ("<Control>d"), new Gtk.CallbackAction (() => {
            schedule_button.open_picker ();
            return true;
        }));

        shortcut_controller = new Gtk.ShortcutController ();
        shortcut_controller.add_shortcut (open_label_shortcut);
        shortcut_controller.add_shortcut (open_reminder_shortcut);
        shortcut_controller.add_shortcut (toggle_keep_adding_shortcut);
        shortcut_controller.add_shortcut (open_schedule_shortcut);
        add_controller (shortcut_controller);

        destroy_controller = new Gtk.EventControllerKey ();
        add_controller (destroy_controller);
        signal_map[destroy_controller.key_released.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Escape) {
                if (labels_quick_picker != null && labels_quick_picker.visible) {
                    labels_popover_handling_esc = true;
                    labels_quick_picker.popdown ();
                    return;
                }
                
                if (labels_popover_handling_esc) {
                    return;
                }
                
                // Closing removes this widget's event controllers, which GTK is still
                // running for this key event, so close once the event is handled.
                Idle.add (() => {
                    hide_destroy ();
                    return GLib.Source.REMOVE;
                });
            }
        })] = destroy_controller;
    }

    private void add_item () {
        if (is_loading) {
            return;
        }

        info_revealer.reveal_child = false;
        content_entry.remove_css_class ("error");

        if (content_entry.get_text ().length <= 0 && description_textview.get_text ().length <= 0) {
            hide_destroy ();
            return;
        }

        if (content_entry.get_text ().length <= 0) {
            Timeout.add (info_revealer.transition_duration, () => {
                info_revealer.reveal_child = true;
                content_entry.add_css_class ("error");
                return GLib.Source.REMOVE;
            });

            return;
        }

        item.content = content_without_detected_date (content_entry.get_text ());
        item.description = description_textview.get_text ();
        item.child_order = generate_child_order ();

        if (item.project.source_type == SourceType.LOCAL) {
            item.id = Util.get_default ().generate_id ();
            _add_item (item);
            return;
        }

        if (item.project.source_type == SourceType.TODOIST) {
            is_loading = true;
            Services.Todoist.get_default ().add.begin (item, (obj, res) => {
                HttpResponse response = Services.Todoist.get_default ().add.end (res);
                is_loading = false;

                if (response.status) {
                    item.id = response.data;
                    _add_item (item);
                } else {
                    error (response);
                }
            });

            return;
        }

        if (item.project.source_type == SourceType.GOOGLE_TASKS) {
            is_loading = true;
            Services.GoogleTasks.get_default ().add_task.begin (item, (obj, res) => {
                HttpResponse response = Services.GoogleTasks.get_default ().add_task.end (res);
                is_loading = false;

                if (response.status) {
                    _add_item (item);
                } else {
                    error (response);
                }
            });

            return;
        }

        if (item.project.source_type == SourceType.CALDAV) {
            is_loading = true;
            item.id = Util.get_default ().generate_id ();
            if (item.project.is_deck) {
                int board_id = (int) Utils.JsonUtils.get_int (item.project.extra_data, "deck_board_id");
                int stack_id = 0;
                if (item.section_id != "") {
                    stack_id = (int) Utils.JsonUtils.get_int (item.section.extra_data, "deck_stack_id");
                } else {
                    var sections = Services.Store.instance ().get_sections_by_project (item.project);
                    if (sections.size > 0) {
                        stack_id = (int) Utils.JsonUtils.get_int (sections[0].extra_data, "deck_stack_id");
                        item.section_id = sections[0].id;
                    }
                }

                item.extra_data = Services.Deck.Core.build_card_extra_data (0, stack_id, board_id, "");
                Services.Deck.Core.get_default ().save_card.begin (item, (obj, res) => {
                    is_loading = false;
                    HttpResponse response = Services.Deck.Core.get_default ().save_card.end (res);

                    if (response.status) {
                        _add_item (item);
                    } else {
                        error (response);
                    }
                });
            } else {
                var caldav_client = Services.CalDAV.Core.get_default ().get_client (item.project.source);
                var pending_reminders = reminder_button.reminders ();
                foreach (var r in pending_reminders) {
                    r.item_id = item.id;
                    r.id = Util.get_default ().generate_id (r);
                    Services.Store.instance ().register_reminder (r);
                }
                caldav_client.add_item.begin (item, false, (obj, res) => {
                    HttpResponse response = caldav_client.add_item.end (res);
                    is_loading = false;

                    if (response.status) {
                        _add_item (item);
                    } else {
                        error (response);
                    }
                });
            }

            return;
        }
    }

    private void _add_item (Objects.Item item) {
        // Taken before add_item_db, which may reset the form for the next task
        var files = pending_attachments;
        pending_attachments = new Gee.ArrayList<File> ();
        update_attachments_button ();

        add_item_db (item, reminder_button.reminders ());

        if (files.size > 0) {
            attach_files.begin (item, files);
        }

        if (item.has_parent) {
            item.parent.collapsed = true;
        }
    }

    // Same layout as the attachments popover of an existing task; files are only copied once the task is saved
    private Gtk.Popover build_attachments_popover () {
        var title = new Gtk.Label (_("Attachments")) {
            css_classes = { "heading", "h4" }
        };

        attachments_header_count = new Gtk.Label (null) {
            margin_start = 9,
            css_classes = { "dimmed", "caption" }
        };

        var add_button = new Gtk.Button.from_icon_name ("plus-large-symbolic") {
            css_classes = { "flat" },
            hexpand = true,
            halign = END,
            tooltip_text = _("Add Attachments")
        };

        var headerbox = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            margin_start = 6,
            margin_end = 6
        };
        headerbox.append (title);
        headerbox.append (attachments_header_count);
        headerbox.append (add_button);

        attachments_listbox = new Gtk.ListBox () {
            valign = Gtk.Align.START,
            activate_on_single_click = true,
            selection_mode = Gtk.SelectionMode.NONE,
            hexpand = true,
            css_classes = { "listbox-background" }
        };

        attachments_listbox.set_placeholder (new Gtk.Label (_("No attachments found. Add files here.")) {
            wrap = true,
            justify = Gtk.Justification.CENTER,
            margin_top = 24,
            margin_bottom = 24,
            margin_start = 24,
            margin_end = 24
        });

        var content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        content.append (headerbox);
        content.append (attachments_listbox);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            child = content,
            width_request = 350
        };

        add_button.clicked.connect (() => {
            popover.popdown ();
            pick_attachments ();
        });

        attachments_listbox.row_activated.connect ((row) => {
            open_pending_attachment (pending_attachments[row.get_index ()]);
        });

        return popover;
    }

    private Gtk.ListBoxRow build_attachment_row (File file) {
        string content_type = "";
        int64 size = 0;
        try {
            var info = file.query_info ("standard::size,standard::content-type", 0);
            content_type = info.get_content_type () ?? "";
            size = info.get_size ();
        } catch (Error e) {
            warning (e.message);
        }

        var name_label = new Gtk.Label (file.get_basename ()) {
            valign = Gtk.Align.CENTER,
            ellipsize = Pango.EllipsizeMode.END
        };

        var size_label = new Gtk.Label (size > 0 ? GLib.format_size ((uint64) size) : "") {
            valign = Gtk.Align.CENTER,
            css_classes = { "dimmed", "caption" }
        };

        var remove_button = new Gtk.Button.from_icon_name ("cross-large-circle-filled-symbolic") {
            valign = CENTER,
            halign = END,
            hexpand = true,
            css_classes = { "flat" },
            tooltip_text = _("Delete")
        };

        var content_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_top = 3,
            margin_start = 6,
            margin_bottom = 3,
            margin_end = 6
        };
        content_box.append (new Gtk.Image.from_gicon (ContentType.get_symbolic_icon (content_type)));
        content_box.append (name_label);
        content_box.append (size_label);
        content_box.append (remove_button);

        var row = new Gtk.ListBoxRow () {
            child = content_box,
            css_classes = { "row", "no-padding" }
        };

        remove_button.clicked.connect (() => {
            pending_attachments.remove (file);
            update_attachments_button ();
        });

        return row;
    }

    private void open_pending_attachment (File file) {
        try {
            if (!file.query_exists ()) {
                throw new GLib.IOError.NOT_FOUND ("File no longer exists");
            }

            GLib.AppInfo.launch_default_for_uri (file.get_uri (), null);
        } catch (Error e) {
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast ("Error opening file: " + e.message)
            );
        }
    }

    private void pick_attachments () {
        var chooser = new Gtk.FileDialog () {
            // translators: Open file
            title = _("Open"),
            modal = true
        };

        parent_can_close (false);
        chooser.open_multiple.begin ((Gtk.Window) get_root (), null, (obj, res) => {
            try {
                var files = chooser.open_multiple.end (res);
                for (var i = 0; i < files.get_n_items (); i++) {
                    var file = files.get_item (i) as File;
                    if (file != null) {
                        pending_attachments.add (file);
                    }
                }

                update_attachments_button ();
            } catch (Error e) {
                // Also reached when the user dismisses the dialog
                debug ("FileDialog: %s", e.message);
            }

            parent_can_close (true);
            attachments_button.popup ();
        });
    }

    private void update_attachments_button () {
        var count = pending_attachments.size;
        attachments_count.label = count.to_string ();
        attachments_count.visible = count > 0;
        attachments_header_count.label = count > 0 ? count.to_string () : "";

        // Remove rows only; clearing all children would also drop the placeholder
        Gtk.ListBoxRow? row;
        while ((row = attachments_listbox.get_row_at_index (0)) != null) {
            attachments_listbox.remove (row);
        }

        foreach (File file in pending_attachments) {
            attachments_listbox.append (build_attachment_row (file));
        }
    }

    private async void attach_files (Objects.Item item, Gee.ArrayList<File> files) {
        foreach (File file in files) {
            var attachment = yield Objects.Attachment.from_file (file);
            if (attachment != null) {
                attachment.item_id = item.id;
                item.add_attachment_if_not_exists (attachment);
            }
        }
    }

    public void added_successfully () {
        if (create_more_button.active || shift_enter_used) {
            main_stack.visible_child_name = "main";
            added_image.remove_css_class ("check-pop-animation");

            show_success_notification ();
            bounce_bin.bounce ();

            reset_item ();

            last_detected_date_text = "";
            detected_due_date = "";
            content_entry.text = "";
            description_textview.set_text ("");
            
            bool keep_properties = Services.Settings.get_default ().settings.get_boolean ("quick-add-keep-properties");
            
            if (keep_properties && preserved_duedate != null) {
                item.due = preserved_duedate.duplicate ();
                schedule_button.update_from_item (item);
            } else if (forced_duedate != null) {
                item.due = forced_duedate.duplicate ();
                schedule_button.update_from_item (item);
            } else {
                schedule_button.reset ();
            }
            
            if (keep_properties && preserved_pinned) {
                item.pinned = preserved_pinned;
                pin_button.update_from_item (item);
            } else {
                pin_button.reset ();
            }
            
            if (keep_properties && preserved_priority != -1) {
                item.priority = preserved_priority;
                priority_button.update_from_item (item);
            } else {
                priority_button.reset ();
            }
            
            if (keep_properties && preserved_labels != null && preserved_labels.size > 0) {
                restoring_labels = true;
                set_labels (preserved_labels);
                restoring_labels = false;
                
                var labels_list = new Gee.ArrayList<Objects.Label> ();
                foreach (var lbl in preserved_labels.values) {
                    labels_list.add (lbl);
                }
                label_button.labels = labels_list;
            } else {
                label_button.reset ();
                item_labels.reset ();
            }
            
            if (keep_properties && preserved_deadline != "") {
                item.deadline_date = preserved_deadline;
                deadline_button.datetime = item.deadline_datetime;
                deadline_button.reveal_content = !item.has_deadline;
                deadline_button_detail.datetime = item.deadline_datetime;
                deadline_button_detail.reveal_content = item.has_deadline;
            } else {
                deadline_button.datetime = null;
                deadline_button.reveal_content = false;
                deadline_button_detail.datetime = null;
                deadline_button_detail.reveal_content = false;
            }

            content_entry.grab_focus ();
            
            shift_enter_used = false;

            return;
        }

        if (!Gtk.Settings.get_default ().gtk_enable_animations) {
            hide_destroy ();
            return;
        }

        main_stack.transition_duration = 120;
        main_stack.visible_child_name = "added";
        added_image.add_css_class ("check-pop-animation");

        Timeout.add (380, () => {
            hide_destroy ();
            return GLib.Source.REMOVE;
        });
    }

    private void show_success_notification () {
        success_label.visible = true;
        success_label.opacity = 0.0;

        var fade_in_target = new Adw.CallbackAnimationTarget ((progress) => {
            success_label.opacity = progress;
        });

        var fade_in_animation = new Adw.TimedAnimation (
            success_label,
            0.0,
            1.0,
            300,
            fade_in_target
        );
        fade_in_animation.easing = Adw.Easing.EASE_OUT_CUBIC;

        fade_in_animation.done.connect (() => {
            Timeout.add (1500, () => {
                var fade_out_target = new Adw.CallbackAnimationTarget ((progress) => {
                    success_label.opacity = 1.0 - progress;
                });

                var fade_out_animation = new Adw.TimedAnimation (
                    success_label,
                    0.0,
                    1.0,
                    300,
                    fade_out_target
                );
                fade_out_animation.easing = Adw.Easing.EASE_IN_CUBIC;

                fade_out_animation.done.connect (() => {
                    success_label.visible = false;
                });

                fade_out_animation.play ();
                return GLib.Source.REMOVE;
            });
        });

        fade_in_animation.play ();
    }

    private void reset_item () {
        string old_project_id = item.project_id;
        string old_section_id = item.section_id;
        string old_parent_id = item.parent_id;

        item = new Objects.Item ();
        item.project_id = old_project_id;
        item.section_id = old_section_id;
        item.parent_id = old_parent_id;

        position = -1;

        item_labels.item = item;
        label_button.source = item.project.source;
        labels_quick_picker.source = item.project.source;
    }

    public void update_content (string content = "") {
        content_entry.set_text (content);
    }

    public void set_due (GLib.DateTime ? datetime) {
        item.due.date = datetime == null ? "" : Utils.Datetime.get_todoist_datetime_format (datetime);

        if (item.due.date == "") {
            item.due.reset ();
            preserved_duedate = null;
            forced_duedate = null;
        } else {
            preserved_duedate = item.due.duplicate ();
            forced_duedate = item.due.duplicate ();
        }

        schedule_button.update_from_item (item);
    }

    public void set_duedate (Objects.DueDate duedate) {
        item.due = duedate;

        if (!item.has_due) {
            item.due.reset ();
            date_auto_detection_enabled = true;
            last_detected_date_text = "";
        } else {
            preserved_duedate = item.due.duplicate ();
        }

        schedule_button.update_from_item (item);
    }

    public void set_priority (int priority) {
        if (item.priority == priority) {
            return;
        }

        item.priority = priority;
        preserved_priority = priority;
        priority_button.update_from_item (item);
    }

    public void set_pinned (bool pinned) {
        item.pinned = pinned;
        preserved_pinned = pinned;
        pin_button.update_from_item (item);
    }

    public void set_labels (Gee.HashMap<string, Objects.Label> new_labels) {
        bool labels_change = false;
        foreach (var entry in new_labels.entries) {
            if (item.get_label (entry.key) == null) {
                item.add_label_if_not_exists (entry.value);
                labels_change = true;
            }
        }

        foreach (var label in item.get_labels_list ()) {
            if (!new_labels.has_key (label.id)) {
                item.delete_item_label (label.id);
                labels_change = true;
            }
        }

        if (!restoring_labels) {
            preserved_labels = new Gee.HashMap<string, Objects.Label> ();
            foreach (var entry in new_labels.entries) {
                preserved_labels[entry.key] = entry.value;
            }
        }

        if (labels_change && labels_picker_activate_shortcut) {
            remove_entry_char ("@");
        }
    }

    private void update_deadline (GLib.DateTime ? date) {
        item.deadline_date = date == null ? "" : date.to_string ();
        preserved_deadline = item.deadline_date;

        deadline_button.datetime = item.deadline_datetime;
        deadline_button.reveal_content = !item.has_deadline;

        deadline_button_detail.datetime = item.deadline_datetime;
        deadline_button_detail.reveal_content = item.has_deadline;
    }

    private void remove_entry_char (string value) {
        string current_text = content_entry.get_text ();
        int at_position = content_entry.text.index_of (value);
        if (at_position != -1) {
            string before_at = current_text.substring (0, at_position);
            string after_at = current_text.substring (at_position + 1);

            string updated_text = before_at + after_at;
            content_entry.set_text (updated_text);
            entry_focus ();
        }
    }

    private void entry_focus () {
        content_entry.grab_focus ();
        if (content_entry.cursor_position < content_entry.text.length) {
            content_entry.set_position (content_entry.text.length);
        }
    }

    private void restore_focus () {
        if (current_focus == FocusedWidget.CONTENT_ENTRY) {
            entry_focus ();
        } else {
            description_textview.focus ();
        }
    }

    public void for_project (Objects.Project project) {
        item.project_id = project.id;
        item.section_id = "";

        project_picker_button.project = project;
        label_button.source = project.source;
        labels_quick_picker.source = project.source;
    }

    public void for_section (Objects.Section section) {
        item.section_id = section.id;
        item.project_id = section.project_id;

        project_picker_button.project = section.project;
        project_picker_button.section = section;
        label_button.source = section.project.source;
        labels_quick_picker.source = section.project.source;
    }

    public void for_parent (Objects.Item _item) {
        item.project_id = _item.project_id;
        item.section_id = _item.section_id;
        item.parent_id = _item.id;

        // Google Tasks has one level of subtasks: Google would move a subtask of a subtask up
        // to the top-level parent, so do the same here to keep both sides in sync.
        if (_item.project.source_type == SourceType.GOOGLE_TASKS && _item.has_parent) {
            item.parent_id = _item.parent_id;
        }

        project_picker_button.project = _item.project;
        label_button.source = _item.project.source;
        labels_quick_picker.source = _item.project.source;
        project_picker_button.sensitive = false;
    }

    private void handle_priority_shortcut (string text) {
        GLib.MatchInfo match;

        if (!shortcuts_regex_map.has_key ("priority")) {
            try {
                shortcuts_regex_map["priority"] = new GLib.Regex ("(?:^|\\s)(p[1-4])(?:$|\\s)", RegexCompileFlags.MULTILINE);
            } catch (Error e) {
                critical (e.message);
            }
        }

        if (shortcuts_regex_map["priority"].match (text, 0, out match)) {
            string result = match.fetch (1);

            int start, end;
            match.fetch_pos (1, out start, out end);

            animate_priority_to_button_single (result);

            // Only the matched shortcut: replace () would also cut "p1" out of words like "top1".
            content_entry.text = remove_shortcut_at (text, start, end);
            entry_focus ();
        }
    }

    private string content_without_detected_date (string text) {
        if (last_detected_date_text == "" || detected_due_date == "" || item.due.date != detected_due_date) {
            return text;
        }

        int start = text.last_index_of (last_detected_date_text);
        if (start < 0) {
            return text;
        }

        string content = remove_shortcut_at (text, start, start + last_detected_date_text.length).strip ();
        return content.length > 0 ? content : text;
    }

    // start and end are byte offsets; one of the surrounding spaces goes too, so no double space is left.
    private string remove_shortcut_at (string text, int start, int end) {
        if (start > 0 && text[start - 1] == ' ' && (end >= text.length || text[end] == ' ')) {
            start--;
        } else if (start == 0 && end < text.length && text[end] == ' ') {
            end++;
        }

        return text.splice (start, end);
    }

    private void handle_text_trigger (string key, string text) {
        GLib.MatchInfo match;

        if (!shortcuts_regex_map.has_key (key)) {
            try {
                shortcuts_regex_map[key] = new GLib.Regex ("(?:^|\\s)(%s)(?:$|\\s)".printf (key), RegexCompileFlags.MULTILINE);
            } catch (Error e) {
                critical (e.message);
            }
        }

        if (shortcuts_regex_map[key].match (text, 0, out match)) {
            int start, end;
            match.fetch_pos (1, out start, out end);

            content_entry.text = remove_shortcut_at (text, start, end);

            if (key == SHORTCUTS_KEY_PROJECTS) {
                project_picker_activate_shortcut = true;
                project_picker_button.open_picker ();
            } else if (key == SHORTCUTS_KEY_REMINDERS) {
                reminder_picker_activate_shortcut = true;
                reminder_button.open_picker (true);
            }
        }
    }

    private void animate_priority_to_button_single (string priority_text) {
        double entry_x, entry_y;
        double button_x, button_y;

        Graphene.Point entry_point;
        if (!content_entry.compute_point (animation_overlay, Graphene.Point (), out entry_point)) {
            return;
        }
        entry_x = entry_point.x;
        entry_y = entry_point.y;

        Graphene.Point button_point;
        if (!priority_button.compute_point (animation_overlay, Graphene.Point (), out button_point)) {
            return;
        }
        button_x = button_point.x;
        button_y = button_point.y;

        var cursor_x_offset = get_cursor_position_in_entry ();

        var start_x = entry_x + cursor_x_offset;
        var start_y = entry_y + content_entry.get_height () / 2;
        var end_x = button_x + priority_button.get_width () / 2;
        var end_y = button_y + priority_button.get_height () / 2;

        var flying_label = new Gtk.Label (priority_text) {
            css_classes = { "priority-flying-label" }
        };

        // Gtk.Fixed positions the top-left corner; shift so the label's center travels instead.
        double half_width, half_height;
        get_half_size (flying_label, out half_width, out half_height);
        start_x -= half_width;
        start_y -= half_height;
        end_x -= half_width;
        end_y -= half_height;

        var priority = ItemPriority.parse (priority_text);

        animation_container.put (flying_label, (int) start_x, (int) start_y);
        Util.get_default ().set_widget_color (
            priority.get_color (),
            flying_label
        );

        var target = new Adw.CallbackAnimationTarget ((progress) => {
            var current_x = (int) lerp (start_x, end_x, progress);
            var current_y = (int) lerp (start_y, end_y, progress);

            animation_container.move (flying_label, current_x, current_y);

            flying_label.opacity = 1.0 - (progress * 0.3);
        });

        var animation = new Adw.TimedAnimation (
            flying_label,
            0.0,
            1.0,
            400,
            target
        );

        animation.easing = Adw.Easing.EASE_OUT_CUBIC;

        animation.done.connect (() => {
            priority_button.animation ();
            set_priority (priority);

            // Removed after the CSS transition, or the impact never shows.
            flying_label.add_css_class ("priority-label-impact");
            Timeout.add (150, () => {
                if (flying_label.get_parent () == animation_container) {
                    animation_container.remove (flying_label);
                }

                return GLib.Source.REMOVE;
            });
        });

        animation.play ();
    }

    private void get_half_size (Gtk.Widget widget, out double half_width, out double half_height) {
        int minimum, natural_width, natural_height, minimum_baseline, natural_baseline;
        widget.measure (Gtk.Orientation.HORIZONTAL, -1, out minimum, out natural_width, out minimum_baseline, out natural_baseline);
        widget.measure (Gtk.Orientation.VERTICAL, natural_width, out minimum, out natural_height, out minimum_baseline, out natural_baseline);

        half_width = natural_width / 2.0;
        half_height = natural_height / 2.0;
    }

    private double get_cursor_position_in_entry () {
        var text = content_entry.get_text ();
        var cursor_pos = content_entry.get_position ();

        var pango_layout = content_entry.create_pango_layout ("");
        pango_layout.set_text (text.substring (0, text.index_of_nth_char (cursor_pos)), -1);
        pango_layout.set_font_description (content_entry.get_pango_context ().get_font_description ());

        int text_width, text_height;
        pango_layout.get_pixel_size (out text_width, out text_height);

        var style_context = content_entry.get_style_context ();
        var padding = style_context.get_padding ();

        return padding.left + text_width;
    }

    private double get_precise_cursor_position () {
        var text = content_entry.get_text ();
        var cursor_pos = content_entry.get_position ();

        var pango_context = content_entry.get_pango_context ();
        var font_desc = pango_context.get_font_description ();

        var layout = new Pango.Layout (pango_context);
        layout.set_font_description (font_desc);
        layout.set_text (text.substring (0, text.index_of_nth_char (cursor_pos)), -1);

        int width, height;
        layout.get_pixel_size (out width, out height);

        var style_context = content_entry.get_style_context ();
        var padding = style_context.get_padding ();
        var margin = style_context.get_margin ();

        return margin.left + padding.left + width;
    }

    private double lerp (double start, double end, double progress) {
        return start + (end - start) * progress;
    }

    private void handle_labels_popover (string text) {
        if (labels_quick_picker == null) {
            return;
        }
        
        var cursor_pos = content_entry.get_position ();
        
        int at_position = -1;
        for (int i = cursor_pos - 1; i >= 0; i--) {
            if (i < text.length) {
                var char_at_pos = text.get_char (text.index_of_nth_char (i));
                if (char_at_pos == '@') {
                    at_position = i;
                    break;
                }
                if (char_at_pos == ' ') {
                    break;
                }
            }
        }
        
        if (at_position != -1) {
            string filter_text = "";
            if (cursor_pos > at_position + 1) {
                int start_index = text.index_of_nth_char (at_position + 1);
                int end_index = text.index_of_nth_char (cursor_pos);
                filter_text = text.substring (start_index, end_index - start_index);
            }
            
            if (!labels_quick_picker.visible) {
                show_labels_popover_at_cursor ();
            }
            labels_quick_picker.filter_text = filter_text;
            return;
        }
        
        if (labels_quick_picker.visible) {
            var current_pos = content_entry.get_position ();
            labels_quick_picker.popdown ();

            Timeout.add (10, () => {
                content_entry.set_position (current_pos);
                return GLib.Source.REMOVE;
            });
        }
    }

    private void show_labels_popover_at_cursor () {
        var cursor_x = get_cursor_position_in_entry ();
        
        Gdk.Rectangle rect = Gdk.Rectangle ();
        rect.x = (int) cursor_x + 112;
        rect.y = content_entry.get_height () + 6;
        rect.width = 1;
        rect.height = 1;
        
        labels_quick_picker.set_pointing_to (rect);
        labels_quick_picker.popup ();
        
        Timeout.add (10, () => {
            labels_quick_picker.select_first_item ();
            entry_focus ();
            return GLib.Source.REMOVE;
        });
    }
    
    private void handle_label_selection (Objects.Label label) {
        labels_selection_in_progress = true;
        
        string current_text = content_entry.get_text ();
        var cursor_pos = content_entry.get_position ();
        
        int at_position = -1;
        for (int i = cursor_pos - 1; i >= 0; i--) {
            if (i < current_text.length) {
                var char_at_pos = current_text.get_char (current_text.index_of_nth_char (i));
                if (char_at_pos == '@') {
                    at_position = i;
                    break;
                }
                if (char_at_pos == ' ') {
                    break;
                }
            }
        }
        
        labels_quick_picker.popdown ();
        
        if (at_position != -1) {
            Timeout.add (10, () => {
                string before_at = current_text.substring (0, current_text.index_of_nth_char (at_position));
                string after_cursor = current_text.substring (current_text.index_of_nth_char (cursor_pos));
                string new_text = before_at + after_cursor;
                
                content_entry.set_text (new_text);
                content_entry.set_position (at_position);
                
                return GLib.Source.REMOVE;
            });
        }
        
        item.add_label_if_not_exists (label);
        
        var labels_list = new Gee.ArrayList<Objects.Label> ();
        foreach (var lbl in item.get_labels_list ()) {
            labels_list.add (lbl);
        }
        label_button.labels = labels_list;
    }

    private Gtk.Popover build_tip_popover () {
        var title_label = new Gtk.Label (_("Keyboard Shortcuts")) {
            halign = START,
            valign = END
        };
        title_label.add_css_class ("font-bold");

        var subtitle_label = new Gtk.Label (_("Speed up task creation with these shortcuts")) {
            halign = START,
            valign = START
        };
        subtitle_label.add_css_class ("dimmed");
        subtitle_label.add_css_class ("caption");

        var title_box = new Gtk.Box (VERTICAL, 3);
        title_box.append (title_label);
        title_box.append (subtitle_label);

        var shortcut_box = new Gtk.Box (VERTICAL, 12) {
            margin_top = 12
        };
        shortcut_box.append (build_shortcut_widget ("p1…p4", "#1e63ec", _("Set priority"), _("p1 = highest, p4 = lowest")));
        shortcut_box.append (build_shortcut_widget ("@", "#16af54", _("Add labels"), _("Opens label selector")));
        shortcut_box.append (build_shortcut_widget ("#", "#9141ac", _("Assign project"), _("Opens project selector")));
        shortcut_box.append (build_shortcut_widget ("!", "#fa1955", _("Set reminder"), _("Opens reminder options")));

        var popover_box = new Gtk.Box (VERTICAL, 0) {
            margin_top = 6,
            margin_start = 6,
            margin_end = 6,
            margin_bottom = 6
        };

        popover_box.append (title_box);
        popover_box.append (shortcut_box);
        popover_box.append (new Widgets.ContextMenu.MenuSeparator () {
            margin_top = 3,
            margin_bottom = 3
        });
        popover_box.append (build_shortcut_widget ("Ctrl+K", "#1e63ec", _("Keep adding"), _("Toggle stay open after creating task")));
        popover_box.append (new Widgets.ContextMenu.MenuSeparator () {
            margin_top = 3,
            margin_bottom = 3
        });

        popover_box.append (new Gtk.Label ("<b>%s</b>: %s".printf (_("Tip"), _("Combine shortcuts in the title field for faster creation"))) {
            wrap = true,
            halign = START,
            css_classes = { "dimmed", "caption" },
            use_markup = true
        });

        var popover = new Gtk.Popover () {
            has_arrow = false,
            position = BOTTOM,
            child = popover_box
        };

        popover.closed.connect (() => {
            Timeout.add (250, () => {
                restore_focus ();
                return GLib.Source.REMOVE;
            });
        });

        return popover;
    }

    private Gtk.Widget build_shortcut_widget (string shortcut_key, string color, string title, string subtitle) {
        var shortcut_label = new Gtk.Label (shortcut_key) {
            width_chars = 6,
            valign = CENTER
        };
        shortcut_label.add_css_class ("caption");
        shortcut_label.add_css_class ("shortcut-widget");
        Util.get_default ().set_widget_color (color, shortcut_label);

        var title_label = new Gtk.Label (title) {
            halign = START,
            valign = END
        };
        title_label.add_css_class ("caption");
        title_label.add_css_class ("fw-600");

        var subtitle_label = new Gtk.Label (subtitle) {
            halign = START,
            valign = START
        };
        subtitle_label.add_css_class ("dimmed");
        subtitle_label.add_css_class ("caption");

        var grid = new Gtk.Grid () {
            column_spacing = 12
        };
        grid.attach (shortcut_label, 0, 0, 1, 2);
        grid.attach (title_label, 1, 0, 1, 1);
        grid.attach (subtitle_label, 1, 1, 1, 1);

        return grid;
    }
    
    private int generate_child_order () {
        Objects.BaseObject? base_object = null;

        if (item.parent_id != "") {
            base_object = item;
        } else {
            if (item.section_id != "") {
                base_object = item.section;
            } else {
                base_object = item.project;
            }
        }

        if (base_object == null) {
            return 0;
        }

        Gee.ArrayList<Objects.Item> items = Services.Store.instance ().get_items_by_baseobject (base_object);
        items.sort (set_sort_func);

        if (items.size == 0) {
            return 1000;
        }

        int new_order = 1000;

        if (position == -1) {
            if (new_task_position == NewTaskPosition.START) {
                position = 0;
            } else {
                position = items.size;
            }
        }

        if (position == 0) {
            var first = items[0];
            new_order = first.child_order - 1000;
        } else if (position > 0 && position < items.size) {
            var prev = items[position - 1];
            var next = items[position];
            new_order = (prev.child_order + next.child_order) / 2;

            if (new_order == prev.child_order || new_order == next.child_order) {
                normalize_orders (items);
                return generate_child_order ();
            }
        } else if (position >= items.size) {
            new_order = items[items.size - 1].child_order + 1000;
        }

        return new_order;
    }

    private void normalize_orders (Gee.ArrayList<Objects.Item> items) {
        int spacing = 1000;
        int order = spacing;

        foreach (Objects.Item item in items) {
            item.child_order = order;
            order += spacing;
            item.update_async ();
        }
    }

    private int set_sort_func (Objects.Item item1, Objects.Item item2) {
        return item1.child_order - item2.child_order;
    }

    private void handle_natural_date_detection (string text) {
        if (text.length < 3) {
            return;
        }
        
        if (date_detection_timeout_id > 0) {
            Source.remove (date_detection_timeout_id);
            date_detection_timeout_id = 0;
        }
        
        date_detection_timeout_id = Timeout.add (800, () => {
            date_detection_timeout_id = 0;
            
            var result = chrono.parse (text);
            
            if (last_detected_date_text != "") {
                if (!text.contains (last_detected_date_text)) {
                    date_auto_detection_enabled = true;
                    last_detected_date_text = "";
                } else if (result != null && result.matched_text != last_detected_date_text) {
                    date_auto_detection_enabled = true;
                    last_detected_date_text = "";
                }
            }
            
            if (!date_auto_detection_enabled) {
                return Source.REMOVE;
            }
            
            if (result != null && result.date != null && result.matched_text.length > 0) {
                if (result.matched_text != last_detected_date_text) {
                    last_detected_date_text = result.matched_text;
                    animate_date_to_schedule_button (result.matched_text, result.date);
                }
            }
            
            return Source.REMOVE;
        });
    }

    private void animate_date_to_schedule_button (string date_text, DateTime date) {
        double entry_x, entry_y;
        double button_x, button_y;

        Graphene.Point entry_point;
        if (!content_entry.compute_point (animation_overlay, Graphene.Point (), out entry_point)) {
            return;
        }
        entry_x = entry_point.x;
        entry_y = entry_point.y;

        var date_button = schedule_button.date_button;

        Graphene.Point button_point;
        if (!date_button.compute_point (animation_overlay, Graphene.Point (), out button_point)) {
            return;
        }
        button_x = button_point.x;
        button_y = button_point.y;

        var cursor_x_offset = get_cursor_position_in_entry ();

        var start_x = entry_x + cursor_x_offset;
        var start_y = entry_y + content_entry.get_height () / 2;
        var end_x = button_x + date_button.get_width () / 2.0;
        var end_y = button_y + date_button.get_height () / 2.0;

        var flying_label = new Gtk.Label (date_text) {
            css_classes = { "date-flying-label" }
        };

        double half_width, half_height;
        get_half_size (flying_label, out half_width, out half_height);
        start_x -= half_width;
        start_y -= half_height;
        end_x -= half_width;
        end_y -= half_height;

        animation_container.put (flying_label, (int) start_x, (int) start_y);

        var target = new Adw.CallbackAnimationTarget ((progress) => {
            var current_x = (int) lerp (start_x, end_x, progress);
            var current_y = (int) lerp (start_y, end_y, progress);

            animation_container.move (flying_label, current_x, current_y);

            flying_label.opacity = 1.0 - (progress * 0.3);
        });

        var animation = new Adw.TimedAnimation (
            flying_label,
            0.0,
            1.0,
            400,
            target
        );

        animation.easing = Adw.Easing.EASE_IN_OUT_CUBIC;

        animation.done.connect (() => {
            var duedate = new Objects.DueDate ();
            duedate.date = Utils.Datetime.get_todoist_datetime_format (date);
            set_duedate (duedate);
            detected_due_date = duedate.date;
            schedule_button.animation ();
            
            date_auto_detection_enabled = false;

            flying_label.add_css_class ("priority-label-impact");
            Timeout.add (150, () => {
                if (flying_label.get_parent () == animation_container) {
                    animation_container.remove (flying_label);
                }

                return GLib.Source.REMOVE;
            });
        });

        animation.play ();
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
        
        if (destroy_controller != null) {
            remove_controller (destroy_controller);
        }
        
        if (content_controller_key != null) {
            content_entry.remove_controller (content_controller_key);
        }
        
        if (event_controller_key != null) {
            remove_controller (event_controller_key);
        }

        if (shortcut_controller != null) {
            remove_controller (shortcut_controller);
            shortcut_controller = null;
        }

        if (labels_quick_picker != null) {
            labels_popover_handling_esc = false;
            try {
                if (labels_quick_picker.visible) {
                    labels_quick_picker.popdown ();
                }
                labels_quick_picker.unparent ();
            } catch (Error e) {
                print ("Error cleaning up popover: %s\n", e.message);
            }
            labels_quick_picker = null;
        }

        if (project_picker_button != null) {
            project_picker_button.clean_up ();
        }

        if (schedule_button != null) {
            schedule_button.clean_up ();
        }

        if (priority_button != null) {
            priority_button.clean_up ();
        }

        if (reminder_button != null) {
            reminder_button.clean_up ();
        }

        if (label_button != null) {
            label_button.clean_up ();
        }
    }
}
