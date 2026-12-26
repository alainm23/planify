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

public class Layouts.SectionRow : Adw.Bin {
    public Objects.Section section { get; construct; }

    private Gtk.Label name_label;
    private Gtk.Label count_label;
    private Gtk.Button hide_subtask_button;

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public SectionRow (Objects.Section section) {
        Object (section: section);
    }

    ~SectionRow () {
        debug ("Destroying - Layouts.SectionRow\n");
    }

    construct {
        if (section.id == "") {
            return;
        }

        hide_subtask_button = new Gtk.Button () {
            valign = Gtk.Align.CENTER,
            css_classes = { "flat", "dimmed", "no-padding", "hidden-button" },
            child = new Gtk.Image.from_icon_name ("go-next-symbolic") {
                pixel_size = 12
            }
        };

        var hide_subtask_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            reveal_child = false,
            child = hide_subtask_button
        };

        name_label = new Gtk.Label (section.name) {
            halign = START,
            css_classes = { "font-bold" },
            margin_start = 9
        };

        count_label = new Gtk.Label (null) {
            margin_start = 9,
            halign = Gtk.Align.CENTER,
            css_classes = { "dimmed", "caption" }
        };

        var menu_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.END,
            hexpand = true,
            margin_end = 6,
            popover = build_context_menu (),
            icon_name = "view-more-symbolic",
            tooltip_text = _("Section Actions"),
            css_classes = { "flat" }
        };

        var sectionrow_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            margin_start = 3
        };
        sectionrow_box.append (hide_subtask_revealer);
        sectionrow_box.append (name_label);
        sectionrow_box.append (count_label);
        sectionrow_box.append (menu_button);

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        content_box.append (sectionrow_box);
        content_box.append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_start = 36,
            margin_end = 12,
            margin_top = 3
        });

        child = content_box;
        update_count_label ();
        update_collapsed_button ();

        var motion_controller = new Gtk.EventControllerMotion ();
        sectionrow_box.add_controller (motion_controller);
        signal_map[motion_controller.enter.connect ((x, y) => {
            hide_subtask_revealer.reveal_child = true;
        })] = motion_controller;
        signal_map[motion_controller.leave.connect (() => {
            hide_subtask_revealer.reveal_child = false;
        })] = motion_controller;

        var edit_gesture = new Gtk.GestureClick ();
        name_label.add_controller (edit_gesture);
        signal_map[edit_gesture.released.connect ((n_press, x, y) => {
            if (n_press == 2) {
                var dialog = new Dialogs.Section (section);
                dialog.present (this);
            }
        })] = edit_gesture;

        signal_map[hide_subtask_button.clicked.connect (() => {
            section.collapsed = !section.collapsed;
            section.update_local ();
        })] = hide_subtask_button;

        signal_map[section.updated.connect (() => {
            name_label.label = section.name;
            update_collapsed_button ();
        })] = section;

        signal_map[section.section_count_updated.connect (update_count_label)] = section;
        signal_map[section.sensitive_change.connect (update_sensitive)] = section;
        signal_map[section.loading_change.connect (update_sensitive)] = section;

        signal_map[Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            sectionrow_box.sensitive = !active;
        })] = Services.EventBus.get_default ();
    }

    private void update_count_label () {
        int count = section.section_count;
        count_label.label = count <= 0 ? "" : count.to_string ();
    }

    private void update_sensitive () {
        sensitive = section.sensitive && !section.loading;
    }

    private void update_collapsed_button () {
        if (section.collapsed) {
            hide_subtask_button.add_css_class ("opened");
        } else {
            hide_subtask_button.remove_css_class ("opened");
        }
    }

    private Gtk.Popover build_context_menu () {
        var add_item = new Widgets.ContextMenu.MenuItem (_ ("Add Task"), "plus-large-symbolic");
        var edit_item = new Widgets.ContextMenu.MenuItem (_ ("Edit Section"), "edit-symbolic");
        var move_item = new Widgets.ContextMenu.MenuItem (_ ("Move Section"), "arrow3-right-symbolic");
        var manage_item = new Widgets.ContextMenu.MenuItem (_ ("Manage Sections"), "view-list-ordered-symbolic");
        var duplicate_item = new Widgets.ContextMenu.MenuItem (_ ("Duplicate"), "tabs-stack-symbolic");
        var show_completed_item = new Widgets.ContextMenu.MenuItem (_ ("Show Completed Tasks"), "check-round-outline-symbolic");

        var archive_item = new Widgets.ContextMenu.MenuItem (_ ("Archive"), "shoe-box-symbolic");
        var delete_item = new Widgets.ContextMenu.MenuItem (_ ("Delete Section"), "user-trash-symbolic");
        delete_item.add_css_class ("menu-item-danger");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (add_item);

        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (edit_item);
        menu_box.append (move_item);
        menu_box.append (manage_item);
        menu_box.append (duplicate_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (show_completed_item);

        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        if (section.project.source_type != SourceType.CALDAV) {
            menu_box.append (archive_item);
        }
        menu_box.append (delete_item);

        move_item.visible = section.can_move;
        duplicate_item.visible = section.project.source_type != SourceType.CALDAV;

        var menu_popover = new Gtk.Popover () {
            has_arrow = false,
            child = menu_box,
            position = Gtk.PositionType.BOTTOM,
            width_request = 250
        };

        add_item.clicked.connect (() => {
            var dialog = new Dialogs.QuickAdd ();
            dialog.for_base_object (section);
            dialog.present (this);
        });

        edit_item.clicked.connect (() => {
            var dialog = new Dialogs.Section (section);
            dialog.present (this);
        });

        move_item.clicked.connect (() => {
            var dialog = new Dialogs.ProjectPicker.ProjectPicker.for_source (section.source);
            dialog.project = section.project;
            dialog.present (this);

            dialog.changed.connect ((type, id) => {
                if (type == "project") {
                    section.move_to_project.begin (id);
                }
            });
        });

        manage_item.clicked.connect (() => {
            var dialog = new Dialogs.ManageSectionOrder (section.project);
            dialog.present (this);
        });

        delete_item.clicked.connect (() => {
            section.delete_section ((Gtk.Window) get_root ());
        });

        show_completed_item.clicked.connect (() => {
            var dialog = new Dialogs.CompletedTasks (section.project);
            dialog.add_update_filter (section);
            dialog.present (this);
        });

        archive_item.clicked.connect (() => {
            section.archive_section ((Gtk.Window) get_root ());
        });

        duplicate_item.clicked.connect (() => {
            Util.get_default ().duplicate_section.begin (section, section.project_id);
        });

        return menu_popover;
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        signal_map.clear ();
    }
}
