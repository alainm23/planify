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

public class Layouts.ProjectRow : Gtk.ListBoxRow {
    public Objects.Project project { get; construct; }
    public bool show_subprojects { get; construct; }
    public bool drag_n_drop { get; construct; }
    public bool mini { get; construct; }

    private Widgets.IconColorProject icon_project;
    private Gtk.Label name_label;
    private Gtk.Label count_label;
    private Gtk.Revealer count_revealer;
    private Gtk.Button arrow_button;
    private Gtk.Revealer arrow_revealer;
    private Gtk.ListBox listbox;
    private Adw.Bin handle_grid;
    private Gtk.Revealer listbox_revealer;
    private Gtk.Label due_label;
    private Gtk.Stack menu_stack;
    private Gtk.Revealer loading_revealer;

    public Gtk.Box main_content;
    public Gtk.Revealer main_revealer;

    private Gtk.Popover menu_popover = null;
    private Widgets.ContextMenu.MenuItem favorite_item;

    private Gtk.Grid motion_top_grid;
    private Gtk.Revealer motion_top_revealer;
    public Gtk.Grid drop_target_end;
    public Gtk.Revealer drop_target_end_revealer;

    public Gee.HashMap<string, Layouts.ProjectRow> subprojects_hashmap = new Gee.HashMap<string, Layouts.ProjectRow> ();
    private Gee.HashMap<ulong, weak GLib.Object> signals_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    private bool has_subprojects {
        get {
            return project.subprojects.size > 0;
        }
    }

    public bool reveal_child {
        set {
            main_revealer.reveal_child = value;
        }

        get {
            return main_revealer.reveal_child;
        }
    }

    public bool is_loading {
        set {
            loading_revealer.reveal_child = value;
        }

        get {
            return loading_revealer.reveal_child;
        }
    }

    public ProjectRow (Objects.Project project, bool show_subprojects = true, bool drag_n_drop = true, bool mini = false) {
        Object (
            project: project,
            show_subprojects: show_subprojects,
            drag_n_drop: drag_n_drop,
            mini: mini
        );
    }

    ~ProjectRow () {
        debug ("Destroying Layouts.ProjectRow\n");
    }

    construct {
        css_classes = { "row", "transition", "no-padding" };

        motion_top_grid = new Gtk.Grid () {
            height_request = 27,
            css_classes = { "drop-target" },
            margin_bottom = 3
        };

        motion_top_revealer = new Gtk.Revealer () {
            transition_type = SLIDE_UP,
            transition_duration = 150,
            child = motion_top_grid
        };

        icon_project = new Widgets.IconColorProject (mini ? 26 : 22);
        icon_project.project = project;

        name_label = new Gtk.Label (project.name) {
            valign = Gtk.Align.CENTER,
            ellipsize = Pango.EllipsizeMode.END,
            hexpand = true,
            halign = Gtk.Align.START,
            visible = !mini
        };

        count_label = new Gtk.Label (null) {
            hexpand = true,
            margin_end = 3,
            halign = Gtk.Align.CENTER,
            css_classes = { "caption", "dimmed" }
        };

        count_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            child = count_label
        };

        arrow_button = new Gtk.Button () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            css_classes = { "flat", "transparent", "hidden-button", "no-padding", "dimmed" },
            margin_start = 6,
            child = new Gtk.Image.from_icon_name ("go-next-symbolic") {
                pixel_size = 12
            }
        };

        arrow_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_RIGHT,
            child = arrow_button,
            reveal_child = has_subprojects,
            visible = !mini
        };

        if (project.collapsed) {
            arrow_button.add_css_class ("opened");
        }

        menu_stack = new Gtk.Stack () {
            transition_type = Gtk.StackTransitionType.CROSSFADE
        };

        due_label = new Gtk.Label (null) {
            use_markup = true,
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            css_classes = { "pane-due-button", "caption" }
        };

        menu_stack.add_named (due_label, "due_label");
        menu_stack.add_named (count_revealer, "count_revealer");

        var end_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            hexpand = true,
            halign = END
        };
        end_box.append (menu_stack);
        end_box.append (arrow_revealer);

        var loading_spinner = new Adw.Spinner () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_end = 6
        };

        loading_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_RIGHT,
            child = loading_spinner
        };

        var projectrow_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_end = 3,
            margin_start = mini ? 7 : 3,
            margin_top = 3,
            margin_bottom = 3
        };

        // Mini: only the icon and a larger count, the name is the tooltip
        if (mini) {
            icon_project.add_css_class ("mini-project-icon");
            count_label.remove_css_class ("caption");
            tooltip_text = project.name;
        }

        projectrow_box.append (icon_project);
        projectrow_box.append (name_label);
        projectrow_box.append (end_box);
        projectrow_box.append (loading_revealer);

        handle_grid = new Adw.Bin () {
            css_classes = { "transition", "selectable-item", "drop-target" },
            child = projectrow_box
        };

        listbox = new Gtk.ListBox () {
            hexpand = true,
            css_classes = { "bg-transparent" }
        };

        var listbox_grid = new Adw.Bin () {
            margin_start = 12,
            child = listbox
        };

        listbox_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            reveal_child = project.collapsed,
            child = listbox_grid
        };

        drop_target_end = new Gtk.Grid () {
            height_request = 27,
            css_classes = { "drop-target" },
            margin_top = 3
        };

        drop_target_end_revealer = new Gtk.Revealer () {
            transition_type = SLIDE_UP,
            transition_duration = 150,
            child = drop_target_end
        };

        main_content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        main_content.append (handle_grid);
        main_content.append (listbox_revealer);
        main_content.append (drop_target_end_revealer);

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        box.append (motion_top_revealer);
        box.append (main_content);

        // Mini rows start revealed, so the mini sidebar crossfades in complete
        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = box,
            reveal_child = mini
        };

        child = main_revealer;
        update_request ();
        update_count_label (project.item_count);
        Services.Settings.get_default ().settings.bind ("show-tasks-count", count_revealer, "reveal_child", GLib.SettingsBindFlags.DEFAULT);

        if (drag_n_drop) {
            build_drag_and_drop ();
        }

        if (show_subprojects) {
            add_subprojects ();
        }

        Timeout.add (main_revealer.transition_duration, () => {            
            main_revealer.reveal_child = !project.is_inbox_project;
            return GLib.Source.REMOVE;
        });

        var select_gesture = new Gtk.GestureClick ();
        handle_grid.add_controller (select_gesture);
        signals_map[select_gesture.released.connect (() => {
            Services.EventBus.get_default ().pane_selected (PaneType.PROJECT, project.id);
        })] = select_gesture;

        signals_map[activate.connect (() => {
            Services.EventBus.get_default ().pane_selected (PaneType.PROJECT, project.id);
        })] = this;

        var menu_gesture = new Gtk.GestureClick () {
            button = 3
        };
        handle_grid.add_controller (menu_gesture);
        signals_map[menu_gesture.pressed.connect ((n_press, x, y) => {
            build_context_menu (x, y);
        })] = menu_gesture;

        var arrow_gesture = new Gtk.GestureClick ();
        arrow_button.add_controller (arrow_gesture);
        signals_map[arrow_gesture.pressed.connect (() => {
            arrow_gesture.set_state (Gtk.EventSequenceState.CLAIMED);
            listbox_revealer.reveal_child = !listbox_revealer.reveal_child;
            update_listbox_revealer ();
            project.update_local ();
        })] = arrow_gesture;

        signals_map[Services.EventBus.get_default ().pane_selected.connect ((pane_type, id) => {
            if (pane_type == PaneType.PROJECT && project.id == id) {
                handle_grid.add_css_class ("selected");
            } else {
                handle_grid.remove_css_class ("selected");
            }
        })] = Services.EventBus.get_default ();

        signals_map[project.updated.connect (update_request)] = project;
        signals_map[project.deleted.connect (hide_destroy)] = project;
        signals_map[project.archived.connect (hide_destroy)] = project;

        signals_map[project.count_updated.connect (() => {
            update_count_label (project.item_count);
            icon_project.update_request ();
        })] = project;

        signals_map[project.subproject_added.connect ((subproject) => {
            add_subproject (subproject);
        })] = project;

        signals_map[Services.EventBus.get_default ().project_parent_changed.connect ((_project, old_parent_id, collapsed) => {
            if (old_parent_id == project.id) {
                if (subprojects_hashmap.has_key (_project.id)) {
                    subprojects_hashmap[_project.id].hide_destroy ();
                    subprojects_hashmap.unset (_project.id);
                }
            }

            if (_project.parent_id == project.id) {
                add_subproject (_project);

                if (collapsed) {
                    project.collapsed = true;
                    arrow_button.add_css_class ("opened");
                }
            }

            arrow_revealer.reveal_child = has_subprojects;
        })] = Services.EventBus.get_default ();

        signals_map[Services.EventBus.get_default ().update_inserted_project_map.connect ((_row, old_parent_id) => {
            var row = (Layouts.ProjectRow) _row;

            if (old_parent_id == project.id) {
                if (subprojects_hashmap.has_key (row.project.id)) {
                    subprojects_hashmap.unset (row.project.id);
                }
            }

            arrow_revealer.reveal_child = has_subprojects;
        })] = Services.EventBus.get_default ();

        signals_map[project.loading_change.connect (() => {
            is_loading = project.loading;
        })] = project;

        signals_map[Services.EventBus.get_default ().projects_drag_end.connect ((source_id) => {
            if (project.source_id == source_id) {
                motion_top_revealer.reveal_child = false;
            }
        })] = Services.EventBus.get_default ();

        signals_map[Services.EventBus.get_default ().projects_drag_begin.connect ((source_id) => {
            if (source_id == project.source.id) {
                var listbox_parent = parent as Gtk.ListBox;
                if (listbox_parent == null) {
                    return;
                }

                var children_count = (int) Util.get_default ().get_children (listbox_parent).length ();
                bool is_last = (get_index () == children_count - 1);

                if (is_last && project.parent_id != "") {
                    drop_target_end_revealer.reveal_child = true;
                }
            }
        })] = Services.EventBus.get_default ();

        signals_map[Services.EventBus.get_default ().projects_drag_end.connect ((source_id) => {
            if (source_id == project.source.id) {
                drop_target_end_revealer.reveal_child = false;
            }
        })] = Services.EventBus.get_default ();

        signals_map[Services.Settings.get_default ().settings.changed["local-inbox-project-id"].connect (() => {
            update_request ();
            main_revealer.reveal_child = !project.is_inbox_project;
        })] = Services.Settings.get_default ().settings;

        destroy.connect (clean_up);
    }

    private void update_count_label (int count) {
        count_label.label = count <= 0 ? "" : count.to_string ();
    }

    private void build_drag_and_drop () {
        // Motion Drop
        build_drop_motion ();

        // Drag Souyrce
        build_drag_source ();

        // Magic Button
        var drop_magic_button_target = new Gtk.DropTarget (typeof (Widgets.MagicButton), Gdk.DragAction.MOVE);
        handle_grid.add_controller (drop_magic_button_target);
        ViewWindow.accept_same_window (drop_magic_button_target);
        signals_map[drop_magic_button_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            var dialog = new Dialogs.Project.new (project.source_id, false, project.id);
            dialog.present (Planify._instance.main_window);
            return true;
        })] = drop_magic_button_target;

        // Drop
        build_drop_project_target ();
        build_drop_item_target ();

        // Drop Order
        var drop_order_target = new Gtk.DropTarget (typeof (Layouts.ProjectRow), Gdk.DragAction.MOVE);
        motion_top_grid.add_controller (drop_order_target);
        signals_map[drop_order_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            return on_order_drop (value, x, y, false);
        })] = drop_order_target;

        var drop_order_end_target = new Gtk.DropTarget (typeof (Layouts.ProjectRow), Gdk.DragAction.MOVE);
        drop_target_end.add_controller (drop_order_end_target);
        signals_map[drop_order_end_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            return on_order_drop (value, x, y, true);
        })] = drop_order_end_target;
    }

    private bool on_order_drop (GLib.Value value, double x, double y, bool bottom = false) {
        var picked_widget = (Layouts.ProjectRow) value;
        var target_widget = this;

        // fix #1131
        Services.EventBus.get_default ().projects_drag_end (target_widget.project.source_id);

        var picked_project = picked_widget.project;
        var target_project = target_widget.project;

        if (picked_widget == target_widget || target_widget == null) {
            return false;
        }

        var projects_sort = Services.Settings.get_default ().settings.get_enum ("projects-sort-by");
        if (projects_sort != 0) {
            Services.Settings.get_default ().settings.set_enum ("projects-sort-by", 0);
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("Projects sort changed to 'Custom sort order'"))
            );
        }

        var source_list = (Gtk.ListBox) picked_widget.parent;
        var target_list = (Gtk.ListBox) target_widget.parent;

        string old_parent_id = picked_project.parent_id;

        if (picked_project.parent_id != target_project.parent_id) {
            picked_project.parent_id = target_project.parent_id;

            if (picked_project.source_type == SourceType.TODOIST) {
                Services.Todoist.get_default ().move_project_section.begin (picked_project, target_project.parent_id, (obj, res) => {
                    if (Services.Todoist.get_default ().move_project_section.end (res).status) {
                        Services.Store.instance ().update_project (picked_project);
                        Services.EventBus.get_default ().update_inserted_project_map (picked_widget, old_parent_id);
                    }
                });
            } else {
                Services.Store.instance ().update_project (picked_project);
                Services.EventBus.get_default ().update_inserted_project_map (picked_widget, old_parent_id);
            }
        }

        source_list.remove (picked_widget);

        target_list.insert (picked_widget, target_widget.get_index () + (bottom ? 1 : 0));
        update_projects_child_order (target_list);

        return true;
    }

    private void build_drop_motion () {
        var drop_motion_ctrl = new Gtk.DropControllerMotion ();
        add_controller (drop_motion_ctrl);
        signals_map[drop_motion_ctrl.motion.connect ((x, y) => {
            var drop = drop_motion_ctrl.get_drop ();

            try {
                GLib.Value value = Value (typeof (Gtk.Widget));
                drop.drag.content.get_value (ref value);

                if (value.dup_object () is Layouts.ProjectRow) {
                    var picked_widget = (Layouts.ProjectRow) value;
                    if (picked_widget.project.source_id == project.source_id) {
                        motion_top_revealer.reveal_child = drop_motion_ctrl.contains_pointer;
                    }
                }
            } catch (Error e) {
                debug (e.message);
            }
        })] = drop_motion_ctrl;

        signals_map[drop_motion_ctrl.leave.connect (() => {
            motion_top_revealer.reveal_child = false;
        })] = drop_motion_ctrl;
    }

    private void build_drag_source () {
        var drag_source = new Gtk.DragSource ();
        drag_source.set_actions (Gdk.DragAction.MOVE);
        handle_grid.add_controller (drag_source);

        signals_map[drag_source.prepare.connect ((source, x, y) => {
            return new Gdk.ContentProvider.for_value (this);
        })] = drag_source;

        signals_map[drag_source.drag_begin.connect ((source, drag) => {
            var paintable = new Gtk.WidgetPaintable (handle_grid);
            source.set_icon (paintable, 0, 0);
            drag_begin ();
        })] = drag_source;

        signals_map[drag_source.drag_cancel.connect ((source, drag, reason) => {
            drag_end ();
            return true;
        })] = drag_source;

        signals_map[drag_source.drag_end.connect ((source, drag, delete_data) => {
            drag_end ();
        })] = drag_source;
    }

    private void build_drop_project_target () {
        var drop_target = new Gtk.DropTarget (typeof (Layouts.ProjectRow), Gdk.DragAction.MOVE);
        handle_grid.add_controller (drop_target);
        signals_map[drop_target.accept.connect ((drop) => {
            GLib.Value value = Value (typeof (Gtk.Widget));

            try {
                drop.drag.content.get_value (ref value);
            } catch (Error e) {
                debug (e.message);
            }

            if (value.dup_object () is Layouts.ProjectRow) {
                var picked_widget = (Layouts.ProjectRow) value;
                if (picked_widget.project.source_id == project.source_id) {
                    return true;
                }
            }

            return false;
        })] = drop_target;

        signals_map[drop_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            var picked_widget = (Layouts.ProjectRow) value;
            var target_widget = this;

            // fix #1131
            Services.EventBus.get_default ().projects_drag_end (target_widget.project.source_id);

            var picked_project = picked_widget.project;
            var target_project = target_widget.project;

            if (picked_widget == target_widget || target_widget == null) {
                return false;
            }

            string old_parent_id = picked_project.parent_id;
            picked_project.parent_id = target_project.id;

            if (picked_project.source_type == SourceType.TODOIST) {
                Services.Todoist.get_default ().move_project_section.begin (picked_project, target_project.id, (obj, res) => {
                    if (Services.Todoist.get_default ().move_project_section.end (res).status) {
                        Services.Store.instance ().update_project (picked_project);
                        Services.EventBus.get_default ().project_parent_changed (picked_project, old_parent_id, true);
                    }
                });
            } else {
                Services.Store.instance ().update_project (picked_project);
                Services.EventBus.get_default ().project_parent_changed (picked_project, old_parent_id, true);
            }

            return true;
        })] = drop_target;
    }

    private void build_drop_item_target () {
        var drop_row_target = new Gtk.DropTarget (typeof (Layouts.ItemRow), Gdk.DragAction.MOVE);
        handle_grid.add_controller (drop_row_target);
        signals_map[drop_row_target.accept.connect ((drop) => {
            var target_widget = this;

            GLib.Value value = Value (typeof (Gtk.Widget));

            try {
                drop.drag.content.get_value (ref value);
            } catch (Error e) {
                debug (e.message);
            }

            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            if (value.dup_object () is Layouts.ItemRow) {
                var picked_widget = (Layouts.ItemRow) value;

                // Already here: a CalDAV MOVE onto its own URL fails with 403.
                if (picked_widget.item.project_id == project.id) {
                    return false;
                }

                if (picked_widget.item.project.is_inbox_project) {
                    return true;
                }

                if (picked_widget.item.project.source_id == project.source_id) {
                    return true;
                }
            }

            return false;
        })] = drop_row_target;

        signals_map[drop_row_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            var picked_widget = (Layouts.ItemBoard) value;
            var target_widget = this;

            if (picked_widget.item.project_id == target_widget.project.id) {
                return false;
            }

            if (picked_widget.item.project.source_id != target_widget.project.source_id) {
                Util.get_default ().move_backend_type_item.begin (picked_widget.item, target_widget.project);
            } else {
                picked_widget.item.move (target_widget.project, "");
            }

            return true;
        })] = drop_row_target;

        var drop_board_target = new Gtk.DropTarget (typeof (Layouts.ItemBoard), Gdk.DragAction.MOVE);
        handle_grid.add_controller (drop_board_target);
        signals_map[drop_board_target.accept.connect ((drop) => {
            GLib.Value value = Value (typeof (Gtk.Widget));

            try {
                drop.drag.content.get_value (ref value);
            } catch (Error e) {
                debug (e.message);
            }

            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            if (value.dup_object () is Layouts.ItemBoard) {
                var picked_widget = (Layouts.ItemBoard) value;

                if (picked_widget.item.project.is_inbox_project) {
                    return true;
                }

                if (picked_widget.item.project.source_id == project.source_id) {
                    return true;
                }
            }

            return false;
        })] = drop_board_target;

        signals_map[drop_board_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            var picked_widget = (Layouts.ItemBoard) value;
            var target_widget = this;

            if (picked_widget.item.project.source_id != target_widget.project.source_id) {
                Util.get_default ().move_backend_type_item.begin (picked_widget.item, target_widget.project);
            } else {
                picked_widget.item.move (target_widget.project, "");
            }

            return true;
        })] = drop_board_target;
    }

    public void drag_begin () {
        handle_grid.add_css_class ("drop-begin");
        main_revealer.reveal_child = false;
        listbox_revealer.reveal_child = false;
        Services.EventBus.get_default ().projects_drag_begin (project.source_id);
    }

    public void drag_end () {
        handle_grid.remove_css_class ("drop-begin");
        main_revealer.reveal_child = true;
        listbox_revealer.reveal_child = project.collapsed;
        Services.EventBus.get_default ().projects_drag_end (project.source_id);
    }

    private void update_projects_child_order (Gtk.ListBox listbox) {
        unowned Layouts.ProjectRow ? project_row = null;
        var row_index = 0;

        do {
            project_row = (Layouts.ProjectRow) listbox.get_row_at_index (row_index);

            if (project_row != null) {
                project_row.project.child_order = row_index;
                Services.Store.instance ().update_project (project_row.project);
            }

            row_index++;
        } while (project_row != null);
    }

    private void build_context_menu (double x, double y) {
        if (menu_popover != null) {
            favorite_item.title = project.is_favorite ? _("Remove From Favorites") : _("Add to Favorites");
            menu_popover.pointing_to = { ((int) x), (int) y, 1, 1 };
            menu_popover.popup ();
            return;
        }

        favorite_item = new Widgets.ContextMenu.MenuItem (project.is_favorite ? _("Remove From Favorites") : _("Add to Favorites"), "star-outline-thick-symbolic");
        var edit_item = new Widgets.ContextMenu.MenuItem (_("Edit Project"), "edit-symbolic");
        var duplicate_item = new Widgets.ContextMenu.MenuItem (_("Duplicate"), "tabs-stack-symbolic");
        var refresh_item = new Widgets.ContextMenu.MenuItem (_("Refresh"), "update-symbolic");

        var archive_item = new Widgets.ContextMenu.MenuItem (_("Archive"), "shoe-box-symbolic");
        var delete_item = new Widgets.ContextMenu.MenuItem (_("Delete Project"), "user-trash-symbolic");
        delete_item.add_css_class ("menu-item-danger");

        var share_markdown_item = new Widgets.ContextMenu.MenuItem (_("Share"), "share-alt-symbolic");
        var share_email_item = new Widgets.ContextMenu.MenuItem (_("Send by E-Mail"), "mail-symbolic");
        var export_pdf_item = new Widgets.ContextMenu.MenuItem (_("Export as PDF"), "paper-symbolic");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (favorite_item);

        if (!project.inbox_project) {
            menu_box.append (edit_item);
        }

        menu_box.append (duplicate_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());

        menu_box.append (refresh_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());

        menu_box.append (share_markdown_item);
        menu_box.append (share_email_item);
        menu_box.append (export_pdf_item);

        if (!project.inbox_project) {
            menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
            menu_box.append (archive_item);
            menu_box.append (delete_item);
        }

        menu_popover = new Gtk.Popover () {
            has_arrow = false,
            halign = Gtk.Align.START,
            child = menu_box,
            width_request = 250
        };

        menu_popover.set_parent (this);
        menu_popover.pointing_to = { ((int) x), (int) y, 1, 1 };
        menu_popover.popup ();

        favorite_item.clicked.connect (() => {
            project.is_favorite = !project.is_favorite;
            Services.Store.instance ().update_project (project);
            Services.EventBus.get_default ().favorite_toggled (project);
            project.update ();
        });

        edit_item.clicked.connect (() => {
            var dialog = new Dialogs.Project (project);
            dialog.present (Planify._instance.main_window);
        });

        refresh_item.clicked.connect (() => {
            sync_project ();
        });

        delete_item.clicked.connect (() => {
            project.delete_project ((Gtk.Window) Planify.instance.main_window);
        });

        share_markdown_item.clicked.connect (() => {
            project.share_markdown ();
        });

        share_email_item.clicked.connect (() => {
            project.share_mail ();
        });

        export_pdf_item.clicked.connect (() => {
            var file_dialog = new Gtk.FileDialog () {
                initial_name = "%s.pdf".printf (project.name)
            };

            file_dialog.save.begin (Planify._instance.main_window, null, (obj, res) => {
                try {
                    var file = file_dialog.save.end (res);
                    Services.ExportService.get_default ().export_project_pdf (project, file.get_path ());

                    var toast = new Adw.Toast (_("Project exported as PDF")) {
                        timeout = 3,
                        button_label = _("Open")
                    };
                    string pdf_uri = file.get_uri ();
                    toast.button_clicked.connect (() => {
                        try {
                            AppInfo.launch_default_for_uri (pdf_uri, null);
                        } catch (Error e) {
                            warning ("Error opening PDF: %s", e.message);
                        }
                    });
                    Services.EventBus.get_default ().send_toast (toast);
                } catch (Error e) {
                    if (!(e is IOError.CANCELLED)) {
                        warning ("Error exporting PDF: %s", e.message);
                    }
                }
            });
        });

        duplicate_item.clicked.connect (() => {
            Util.get_default ().duplicate_project.begin (project, project.parent_id);
        });

        archive_item.clicked.connect (() => {
            project.archive_project ((Gtk.Window) Planify.instance.main_window);
        });
    }

    private void sync_project () {
        if (project.is_deck) {
            Services.Deck.Core.get_default ().sync.begin (project.source);
        } else {
            var caldav_client = Services.CalDAV.Core.get_default ().get_client (project.source);
            caldav_client.sync_tasklist.begin (project, new GLib.Cancellable ());
        }
    }

    private void update_listbox_revealer () {
        if (listbox_revealer.reveal_child) {
            project.collapsed = true;
            arrow_button.add_css_class ("opened");
        } else {
            arrow_button.remove_css_class ("opened");
            project.collapsed = false;
        }
    }

    public void update_request () {
        icon_project.update_request ();
        name_label.label = project.name;
        if (mini) {
            tooltip_text = project.name;
        }
        check_due_date ();
    }

    private void check_due_date () {
        bool has_due_date = project.due_date != "";
        menu_stack.visible_child_name = has_due_date ? "due_label" : "count_revealer";

        if (!has_due_date) {
            return;
        }

        var datetime = Utils.Datetime.get_date_from_string (project.due_date);
        due_label.label = Utils.Datetime.get_relative_time_from_date (datetime);

        if (Utils.Datetime.is_today (datetime) || Utils.Datetime.is_overdue (datetime)) {
            due_label.add_css_class ("error");
        } else {
            due_label.remove_css_class ("error");
        }
    }

    private void add_subprojects () {
        foreach (Objects.Project subproject in project.subprojects) {
            if (!subproject.is_archived) {
                add_subproject (subproject);
            }
        }
    }

    public void hide_destroy () {
        clean_up ();
        main_revealer.reveal_child = false;
        Timeout.add (main_revealer.transition_duration, () => {
            ((Gtk.ListBox) parent).remove (this);
            return GLib.Source.REMOVE;
        });
    }

    public void add_subproject (Objects.Project project) {
        if (!subprojects_hashmap.has_key (project.id) && show_subprojects && !project.is_archived) {
            subprojects_hashmap[project.id] = new Layouts.ProjectRow (project);
            listbox.append (subprojects_hashmap[project.id]);
        }
    }
    public void clean_up () {
        foreach (var row in subprojects_hashmap.values) {
            row.clean_up ();
        }
        subprojects_hashmap.clear ();
        foreach (var entry in signals_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }
        signals_map.clear ();
    }

}
