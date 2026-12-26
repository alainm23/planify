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

public class Widgets.TaskEditor : GLib.Object {
    public Objects.Item item { get; construct; }

    public Widgets.TextView title_view { get; private set; }
    public Gtk.Box top_right_box { get; private set; }
    public Gtk.Box details { get; private set; }
    public Gtk.Button add_subtasks_button { get; private set; }
    public Gtk.Button show_subtasks_button { get; private set; }

    public Widgets.ReminderPicker.ReminderButton reminder_button { get; private set; }

    private Widgets.PinButton pin_button;
    private Widgets.LoadingButton close_button;
    private Widgets.MarkdownEditor? markdown_editor = null;
    private Gtk.Revealer markdown_revealer;
    private Widgets.ItemLabels item_labels;
    private Gtk.Box action_box;
    private Gtk.Box action_box_right;
    private Widgets.ScheduleButton schedule_button;
    private Widgets.DeadlineButton deadline_button;
    private Widgets.DeadlineButton deadline_button_detail;
    private Widgets.PriorityButton priority_button;
    private Widgets.LabelPicker.LabelButton label_button;
    private Widgets.Attachments attachments;
    private Gtk.MenuButton attachments_button;
    private Gtk.MenuButton menu_button;
    private Widgets.ContextMenu.MenuSwitch? use_note_item = null;
    private Gtk.Label attachments_count;
    private Gtk.Label show_subtasks_label;

    #if WITH_LIBSPELLING
    private Spelling.TextBufferAdapter? spelling_adapter = null;
    #endif

    public bool is_loading {
        set {
            close_button.is_loading = value;
        }
    }

    public string title {
        owned get {
            return title_view.buffer.text;
        }
    }

    public string? description {
        owned get {
            return markdown_editor != null ? markdown_editor.get_text ().chomp () : null;
        }
    }

    public signal void close_requested ();
    public signal void text_edited ();
    public signal void pin_toggled ();
    public signal void add_subtask_requested ();
    public signal void delete_requested ();
    public signal void move_requested (Objects.Project project, string section_id);

    public TaskEditor (Objects.Item item) {
        Object (item: item);
    }

    ~TaskEditor () {
        debug ("Destroying - Widgets.TaskEditor\n");
    }

    construct {
        title_view = new Widgets.TextView () {
            wrap_mode = WORD,
            accepts_tab = false,
            placeholder_text = _ ("To-do name"),
            hexpand = true,
            valign = CENTER
        };
        title_view.remove_css_class ("view");
        title_view.add_css_class ("font-bold");

        #if WITH_LIBSPELLING
        title_view.buffer = new GtkSource.Buffer (null);
        #endif

        pin_button = new Widgets.PinButton () {
            no_padding = true,
            icon_size = 13
        };

        close_button = new Widgets.LoadingButton.with_icon ("go-up-symbolic", 16) {
            css_classes = { "flat", "no-padding" }
        };

        top_right_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        top_right_box.append (pin_button);
        top_right_box.append (close_button);

        markdown_revealer = new Gtk.Revealer ();

        item_labels = new Widgets.ItemLabels () {
            item = item
        };

        schedule_button = new Widgets.ScheduleButton ();
        deadline_button_detail = new Widgets.DeadlineButton.with_detail ();

        var dates_box = new Gtk.Box (VERTICAL, 0);
        dates_box.append (schedule_button);
        dates_box.append (deadline_button_detail);

        priority_button = new Widgets.PriorityButton ();
        label_button = new Widgets.LabelPicker.LabelButton () {
            source = item.project.source
        };
        reminder_button = new Widgets.ReminderPicker.ReminderButton ();
        deadline_button = new Widgets.DeadlineButton ();

        attachments = new Widgets.Attachments ();
        attachments.present_item (item);

        // Kept sensitive on completed tasks so their attachments can still be opened
        attachments_button = new Gtk.MenuButton () {
            icon_name = "mail-attachment-symbolic",
            tooltip_text = _ ("Add Attachments"),
            popover = new Gtk.Popover () {
                has_arrow = false,
                child = attachments,
                width_request = 350
            },
            css_classes = { "flat" }
        };

        attachments_count = new Gtk.Label (item.attachments.size.to_string ()) {
            css_classes = { "badge", "caption" },
            width_request = 12,
            margin_end = 3,
            halign = END,
            valign = START,
            visible = item.attachments.size > 0
        };

        var attachments_overlay = new Gtk.Overlay () {
            child = attachments_button
        };
        attachments_overlay.add_overlay (attachments_count);

        menu_button = new Gtk.MenuButton () {
            icon_name = "view-more-symbolic",
            tooltip_text = _("Task Actions"),
            css_classes = { "flat" }
        };
        menu_button.set_create_popup_func (build_menu);

        action_box_right = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            valign = END
        };
        action_box_right.append (attachments_overlay);
        action_box_right.append (label_button);
        action_box_right.append (priority_button);
        action_box_right.append (reminder_button);
        action_box_right.append (deadline_button);
        action_box_right.append (menu_button);

        action_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            margin_top = 6,
            hexpand = true
        };
        action_box.append (dates_box);
        action_box.append (action_box_right);

        details = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        details.append (markdown_revealer);
        details.append (item_labels);
        details.append (action_box);

        var add_subtasks_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        add_subtasks_box.append (new Gtk.Image.from_icon_name ("plus-large-symbolic") {
            pixel_size = 12
        });
        add_subtasks_box.append (new Gtk.Label (_ ("Add Subtasks")));

        add_subtasks_button = new Gtk.Button () {
            child = add_subtasks_box,
            css_classes = { "flat", "small-button", "hidden-button" },
            margin_start = 16,
            margin_bottom = 3,
            halign = START
        };

        show_subtasks_label = new Gtk.Label (null);

        var show_subtasks_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        show_subtasks_box.append (new Gtk.Image.from_icon_name ("go-next-symbolic") {
            pixel_size = 12
        });
        show_subtasks_box.append (show_subtasks_label);

        show_subtasks_button = new Gtk.Button () {
            css_classes = { "flat", "small-button", "hidden-button" },
            child = show_subtasks_box,
            margin_start = 16,
            margin_bottom = 3,
            halign = START
        };

        sync ();
        update_mobile_mode ();
        #if WITH_LIBSPELLING
        init_spelling_adapter ();
        #endif
        connect_signals ();
    }

    private void connect_signals () {
        var key_controller = new Gtk.EventControllerKey ();
        title_view.add_controller (key_controller);
        key_controller.key_pressed.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Return) {
                close_requested ();
                return Gdk.EVENT_STOP;
            } else if (keyval == Gdk.Key.Tab && markdown_editor != null) {
                markdown_editor.view_focus ();
                return Gdk.EVENT_STOP;
            }

            return Gdk.EVENT_PROPAGATE;
        });

        key_controller.key_released.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Escape) {
                close_requested ();
            } else {
                text_edited ();
            }
        });

        close_button.clicked.connect (() => {
            Timeout.add (100, () => {
                close_requested ();
                return GLib.Source.REMOVE;
            });
        });

        pin_button.changed.connect (() => pin_toggled ());

        schedule_button.duedate_changed.connect (() => {
            item.update_due (schedule_button.duedate);
        });

        deadline_button.date_selected.connect (update_deadline);
        deadline_button_detail.date_selected.connect (update_deadline);

        priority_button.changed.connect ((priority) => {
            if (item.priority != priority) {
                item.priority = priority;
                item.update_async ();
            }
        });

        label_button.labels_changed.connect ((labels) => {
            item.update_labels (labels);
        });

        reminder_button.reminder_added.connect ((reminder) => {
            item.add_reminder (reminder);
        });

        attachments.update_count.connect ((count) => {
            attachments_count.label = count <= 0 ? "" : count.to_string ();
            attachments_count.visible = count > 0;
        });

        attachments.file_selector_opened.connect ((active) => {
            if (active) {
                attachments_button.popover.popdown ();
            }
        });

        var add_subtask_gesture = new Gtk.GestureClick ();
        add_subtasks_button.add_controller (add_subtask_gesture);
        add_subtask_gesture.pressed.connect (on_add_subtask_pressed);
        add_subtasks_button.clicked.connect (() => add_subtask_requested ());

        show_subtasks_button.clicked.connect (() => {
            item.collapsed = !item.collapsed;
            Services.Store.instance ().save_item_collapsed (item);
        });

        item.collapsed_change.connect (sync_show_subtasks);
        Services.EventBus.get_default ().mobile_mode_change.connect (update_mobile_mode);
    }

    private void on_add_subtask_pressed (Gtk.GestureClick gesture, int n_press, double x, double y) {
        gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        add_subtask_requested ();
    }

    private void update_deadline (GLib.DateTime? date) {
        item.set_deadline_from_picker (date);
        item.update_async ();
    }

    public void open () {
        close_button.remove_css_class ("no-padding");

        if (markdown_editor != null) {
            return;
        }

        markdown_editor = new Widgets.MarkdownEditor () {
            placeholder_text = _("Description"),
            project = item.project
        };

        markdown_editor.text_view.height_request = 64;
        markdown_editor.margin_end = 6;
        markdown_editor.margin_top = 3;
        markdown_editor.margin_bottom = 12;
        markdown_editor.set_text (item.description);
        markdown_editor.text_view.update_property (Gtk.AccessibleProperty.LABEL, _("Task description"), -1);
        markdown_editor.text_view.update_property (Gtk.AccessibleProperty.VALUE_TEXT, item.description, -1);
        markdown_revealer.child = markdown_editor;
        markdown_revealer.reveal_child = true;
        sync_item_type ();

        var click_gesture = new Gtk.GestureClick ();
        markdown_editor.add_controller (click_gesture);
        click_gesture.released.connect (on_description_clicked);
        markdown_editor.escape_pressed.connect (() => close_requested ());
        markdown_editor.text_changed.connect (() => text_edited ());
    }

    private void on_description_clicked (Gtk.GestureClick gesture, int n_press, double x, double y) {
        gesture.set_state (Gtk.EventSequenceState.CLAIMED);
        if (markdown_editor != null) {
            markdown_editor.view_focus ();
        }
    }

    public void close () {
        close_button.add_css_class ("no-padding");

        if (markdown_editor == null) {
            return;
        }

        markdown_editor.cleanup ();
        markdown_editor = null;
        markdown_revealer.reveal_child = false;

        Timeout.add (markdown_revealer.transition_duration, () => {
            if (markdown_editor == null) {
                markdown_revealer.child = null;
            }

            return GLib.Source.REMOVE;
        });
    }

    public void sync () {
        if (title_view.buffer.text != item.content) {
            title_view.set_text (item.content);
        }

        // Setting the same text again would move the cursor.
        if (markdown_editor != null && description != item.description) {
            markdown_editor.set_text (item.description);
        }

        label_button.labels = item.get_labels_list ();
        schedule_button.update_from_item (item);
        priority_button.update_from_item (item);
        pin_button.update_from_item (item);
        reminder_button.set_reminders (item.reminders);
        deadline_button.datetime = item.deadline_datetime;
        deadline_button.reveal_content = !item.has_deadline;
        deadline_button_detail.datetime = item.deadline_datetime;
        deadline_button_detail.reveal_content = item.has_deadline;

        bool editable = !item.completed;
        pin_button.sensitive = editable;
        item_labels.sensitive = editable;
        schedule_button.sensitive = editable;
        deadline_button.sensitive = editable;
        deadline_button_detail.sensitive = editable;
        priority_button.sensitive = editable;
        label_button.sensitive = editable;
        reminder_button.sensitive = editable;
        add_subtasks_button.sensitive = editable;
        attachments.add_button.sensitive = editable;

        if (item.completed) {
            deadline_button_detail.remove_error_style ();
        }

        sync_item_type ();
        sync_show_subtasks ();
    }

    public void sync_item_type () {
        bool is_task = item.item_type == ItemType.TASK && !item.content.has_prefix ("* ");

        action_box.margin_start = is_task ? 16 : 0;
        item_labels.margin_start = is_task ? 24 : 6;
        if (markdown_editor != null) {
            markdown_editor.margin_start = is_task ? 24 : 0;
        }

        if (use_note_item != null) {
            use_note_item.active = !is_task;
        }
    }

    private void build_menu (Gtk.MenuButton button) {
        if (button.popover != null) {
            return;
        }

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_top = 3,
            margin_bottom = 3
        };

        if (!item.completed) {
            use_note_item = new Widgets.ContextMenu.MenuSwitch (_("Use as a Note"), "paper-symbolic") {
                active = item.item_type == ItemType.NOTE
            };
            use_note_item.activate_item.connect (() => {
                item.item_type = use_note_item.active ? ItemType.NOTE : ItemType.TASK;
                item.update_local ();
            });

            var copy_item = new Widgets.ContextMenu.MenuItem (_("Copy to Clipboard"), "clipboard-symbolic");
            copy_item.activate_item.connect (item.copy_clipboard);

            var duplicate_item = new Widgets.ContextMenu.MenuItem (_("Duplicate"), "tabs-stack-symbolic");
            duplicate_item.activate_item.connect (() => {
                Util.get_default ().duplicate_item.begin (item, item.project_id, item.section_id, item.parent_id);
            });

            var export_ics_item = new Widgets.ContextMenu.MenuItem (_("Export as .ics"), "document-save-symbolic") {
                visible = item.project.source_type == SourceType.CALDAV
            };
            export_ics_item.activate_item.connect (() => {
                item.export_ics ((Gtk.Window) menu_button.get_root ());
            });

            var move_item = new Widgets.ContextMenu.MenuItem (_("Move"), "arrow3-right-symbolic");
            move_item.activate_item.connect (pick_project);

            menu_box.append (use_note_item);
            menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
            menu_box.append (copy_item);
            menu_box.append (duplicate_item);
            menu_box.append (export_ics_item);
            menu_box.append (move_item);
        }

        var delete_item = new Widgets.ContextMenu.MenuItem (_("Delete Task"), "user-trash-symbolic");
        delete_item.add_css_class ("menu-item-danger");
        delete_item.activate_item.connect (() => {
            delete_requested ();
        });

        var history_item = new Widgets.ContextMenu.MenuItem (_("Change History"), "rotation-edit-symbolic") {
            subtitle = item.updated_at != "" ?
                _("Updated: %s").printf (Utils.Datetime.get_relative_date_from_date (item.updated_datetime)) :
                _("Created: %s").printf (Utils.Datetime.get_relative_date_from_date (item.added_datetime))
        };
        history_item.activate_item.connect (() => {
            new Dialogs.ItemChangeHistory (item).present (menu_button);
        });

        menu_box.append (delete_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (history_item);

        button.popover = new Gtk.Popover () {
            has_arrow = false,
            position = Gtk.PositionType.BOTTOM,
            width_request = 250,
            child = menu_box
        };
    }

    private void pick_project () {
        var dialog = new Dialogs.ProjectPicker.ProjectPicker.for_projects ();
        dialog.show_sections = true;
        dialog.current_section_id = item.section_id;
        dialog.project = item.project;
        dialog.destination_selected.connect ((project, section_id) => {
            move_requested (project, section_id);
        });
        dialog.present (menu_button);
    }

    private void sync_show_subtasks () {
        if (item.collapsed) {
            show_subtasks_label.label = _ ("Hide Sub-tasks");
            show_subtasks_button.add_css_class ("opened");
        } else {
            show_subtasks_label.label = _ ("Show Sub-tasks");
            show_subtasks_button.remove_css_class ("opened");
        }
    }

    private void update_mobile_mode () {
        bool mobile = Services.EventBus.get_default ().mobile_mode;

        action_box.orientation = mobile ? Gtk.Orientation.VERTICAL : Gtk.Orientation.HORIZONTAL;
        action_box_right.hexpand = !mobile;
        action_box_right.halign = mobile ? Gtk.Align.FILL : Gtk.Align.END;
        menu_button.hexpand = mobile;
        menu_button.halign = mobile ? Gtk.Align.END : Gtk.Align.FILL;
    }

    #if WITH_LIBSPELLING
    private void init_spelling_adapter () {
        spelling_adapter = new Spelling.TextBufferAdapter (
            (GtkSource.Buffer) title_view.buffer, Spelling.Checker.get_default ()
        );
        title_view.extra_menu = spelling_adapter.get_menu_model ();
        title_view.insert_action_group ("spelling", spelling_adapter);
        update_spelling_enabled ();

        Services.Settings.get_default ().settings.changed["spell-checking-enabled"].connect (update_spelling_enabled);
    }

    private void update_spelling_enabled () {
        if (spelling_adapter != null) {
            spelling_adapter.enabled = Services.Settings.get_default ().settings.get_boolean ("spell-checking-enabled");
        }
    }
    #endif

    public void clean_up () {
        close ();
        menu_button.set_create_popup_func (null);
        attachments.clean_up ();
        item_labels.clean_up ();
        schedule_button.clean_up ();
        priority_button.clean_up ();
        label_button.clean_up ();
        reminder_button.clean_up ();

        #if WITH_LIBSPELLING
        // Stopped before the buffer goes, or it would check the text of a buffer that is gone.
        if (spelling_adapter != null) {
            spelling_adapter.enabled = false;
            title_view.insert_action_group ("spelling", null);
            title_view.extra_menu = null;
            spelling_adapter = null;
        }
        #endif
    }
}
