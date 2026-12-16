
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

public class Views.Project : Adw.Bin {
    public Objects.Project project { get; construct; }

    private Layouts.HeaderBar headerbar;
    private Gtk.Revealer project_view_revealer;
    private Adw.Spinner loading_spinner;
    private Adw.ViewStack project_stack;
    private Adw.ToolbarView toolbar_view;
    private Widgets.ContextMenu.MenuItem expand_all_item;
    private Widgets.ContextMenu.MenuCheckPicker priority_filter;
    private Widgets.ContextMenu.MenuPicker due_date_item;
#if WITH_EVOLUTION
    private Widgets.ContextMenu.MenuItem calendar_sync_item;
#endif
    private Widgets.MultiSelectToolbar multiselect_toolbar;
    private GLib.WeakRef selection_anchor = GLib.WeakRef (null);
    private Gtk.Revealer indicator_revealer;
    private Gtk.Popover context_menu;

    private delegate void SelectionAction ();

    public ProjectViewStyle view_style {
        get {
            return project.view_style;
        }
    }

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public Project (Objects.Project project) {
        Object (
            project: project
        );
    }

    ~Project () {
        debug ("Destroying - Views.Project\n");
    }

    construct {
#if WITH_EVOLUTION
        var calendar_sync_button = new Gtk.Button.from_icon_name ("month-symbolic") {
            tooltip_text = _("Calendar Sync Active")
        };

        var calendar_sync_indicator = new Adw.Bin () {
            width_request = 9,
            height_request = 9,
            margin_top = 6,
            margin_end = 6,
            halign = END,
            valign = START,
            css_classes = { "indicator" }
        };

        var calendar_sync_overlay = new Gtk.Overlay () {
            child = calendar_sync_button
        };
        calendar_sync_overlay.add_overlay (calendar_sync_indicator);

        var calendar_sync_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_LEFT,
            child = calendar_sync_overlay,
            reveal_child = project.calendar_source_uid != ""
        };
#endif

        var menu_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_end = 12,
            popover = build_context_menu_popover (),
            icon_name = "view-more-symbolic",
            css_classes = { "flat" },
            tooltip_text = _ ("Project Actions")
        };

        var indicator_grid = new Gtk.Grid () {
            width_request = 9,
            height_request = 9,
            margin_top = 6,
            margin_end = 6,
            css_classes = { "indicator" }
        };

        indicator_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.CROSSFADE,
            child = indicator_grid,
            halign = END,
            valign = START,
            sensitive = false,
        };

        var view_setting_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            popover = build_view_setting_popover (),
            icon_name = "view-sort-descending-rtl-symbolic",
            css_classes = { "flat" },
            tooltip_text = _ ("View Option Menu")
        };

        var view_setting_overlay = new Gtk.Overlay ();
        view_setting_overlay.child = view_setting_button;
        view_setting_overlay.add_overlay (indicator_revealer);

        headerbar = new Layouts.HeaderBar () {
            title = project.is_inbox_project ? _("Inbox") : project.name
        };

        headerbar.pack_end (menu_button);
        headerbar.pack_end (view_setting_overlay);
        headerbar.open_window_view_id = project.view_id;
#if WITH_EVOLUTION
        headerbar.pack_end (calendar_sync_revealer);
#endif
        project_view_revealer = new Gtk.Revealer () {
            hexpand = true,
            vexpand = true,
            transition_type = Gtk.RevealerTransitionType.CROSSFADE
        };

        loading_spinner = new Adw.Spinner () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            height_request = 64,
            width_request = 64,
        };

        project_stack = new Adw.ViewStack () {
            vexpand = true,
            hexpand = true
        };

        project_stack.add (project_view_revealer);
        project_stack.add (loading_spinner);
        project_stack.visible_child = project_view_revealer;

        var magic_button = new Widgets.MagicButton ();

        var content_overlay = new Gtk.Overlay () {
            hexpand = true,
            vexpand = true
        };

        content_overlay.child = project_stack;

        content_overlay.add_overlay (magic_button);

        signal_map[magic_button.clicked.connect (() => {
            prepare_new_item ();
        })] = magic_button;

        multiselect_toolbar = new Widgets.MultiSelectToolbar (project);

        toolbar_view = new Adw.ToolbarView () {
            bottom_bar_style = Adw.ToolbarStyle.RAISED_BORDER,
            reveal_bottom_bars = false
        };
        toolbar_view.add_top_bar (headerbar);
        toolbar_view.add_bottom_bar (multiselect_toolbar);
        toolbar_view.content = content_overlay;

        child = toolbar_view;
        update_project_view ();
        check_default_filters ();
        create_context_menu ();

        var right_click = new Gtk.GestureClick () {
            button = Gdk.BUTTON_SECONDARY
        };
        right_click.pressed.connect (on_right_click);
        add_controller (right_click);

        var select_all_controller = new Gtk.ShortcutController () {
            scope = Gtk.ShortcutScope.MANAGED,
            propagation_phase = Gtk.PropagationPhase.CAPTURE
        };
        select_all_controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Control>a"),
            new Gtk.CallbackAction ((widget, args) => {
                return select_all_tasks ();
            })
        ));

        select_all_controller.add_shortcut (new Gtk.Shortcut (
            new Gtk.KeyvalTrigger (Gdk.Key.Escape, 0),
            new Gtk.CallbackAction ((widget, args) => {
                return end_multi_select ();
            })
        ));

        add_selection_shortcut (select_all_controller, "Delete", () => {
            multiselect_toolbar.delete_selected ();
        });
        add_selection_shortcut (select_all_controller, "<Control>Return", () => {
            multiselect_toolbar.complete_selected ();
        });
        add_selection_shortcut (select_all_controller, "<Control>KP_Enter", () => {
            multiselect_toolbar.complete_selected ();
        });
        add_selection_shortcut (select_all_controller, "t", () => {
            multiselect_toolbar.schedule_selected_today ();
        });
        add_selection_shortcut (select_all_controller, "1", () => {
            multiselect_toolbar.set_selected_priority (Constants.PRIORITY_1);
        });
        add_selection_shortcut (select_all_controller, "2", () => {
            multiselect_toolbar.set_selected_priority (Constants.PRIORITY_2);
        });
        add_selection_shortcut (select_all_controller, "3", () => {
            multiselect_toolbar.set_selected_priority (Constants.PRIORITY_3);
        });
        add_selection_shortcut (select_all_controller, "4", () => {
            multiselect_toolbar.set_selected_priority (Constants.PRIORITY_4);
        });

        select_all_controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("Up"),
            new Gtk.CallbackAction ((widget, args) => {
                return move_task_focus (-1);
            })
        ));
        select_all_controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("Down"),
            new Gtk.CallbackAction ((widget, args) => {
                return move_task_focus (1);
            })
        ));

        add_controller (select_all_controller);

        signal_map[Services.EventBus.get_default ().select_item.connect ((row) => {
            if (row is Layouts.ItemBase && row.is_ancestor (this)) {
                selection_anchor.set (row);
            }
        })] = Services.EventBus.get_default ();

        signal_map[Services.EventBus.get_default ().select_range.connect ((row) => {
            if (row is Layouts.ItemBase && row.is_ancestor (this) && get_mapped ()) {
                select_range_to ((Layouts.ItemBase) row);
            }
        })] = Services.EventBus.get_default ();

        signal_map[project.updated.connect (() => {
            headerbar.title = project.is_inbox_project ? _("Inbox") : project.name;
#if WITH_EVOLUTION
            calendar_sync_revealer.reveal_child = project.calendar_source_uid != "";
            calendar_sync_item.visible = project.calendar_source_uid == "";
#endif
        })] = project;

        signal_map[multiselect_toolbar.closed.connect (() => {
            project.show_multi_select = false;
        })] = multiselect_toolbar;

        signal_map[project.show_multi_select_change.connect (() => {
            if (project.show_multi_select && !Services.EventBus.get_default ().is_multi_select_target (this)) {
                return;
            }

            toolbar_view.reveal_bottom_bars = project.show_multi_select;
            
            if (project.show_multi_select) {
                Services.EventBus.get_default ().multi_select_enabled = true;
                Services.EventBus.get_default ().show_multi_select (true);
                Services.EventBus.get_default ().magic_button_visible (false);
                Services.EventBus.get_default ().disconnect_typing_accel ();
            } else {
                Services.EventBus.get_default ().multi_select_enabled = false;
                Services.EventBus.get_default ().show_multi_select (false);
                Services.EventBus.get_default ().magic_button_visible (true);
                Services.EventBus.get_default ().connect_typing_accel ();
            }
        })] = project;

        signal_map[project.filter_added.connect (() => {
            check_default_filters ();
        })] = project;

        signal_map[project.filter_updated.connect (() => {
            check_default_filters ();
        })] = project;

        signal_map[project.filter_removed.connect ((filter) => {
            priority_filter.unchecked (filter);

            if (filter.filter_type == FilterItemType.DUE_DATE) {
                due_date_item.selected = "0";
            }

            check_default_filters ();
        })] = project;

        signal_map[project.view_style_changed.connect (() => {
            update_project_view ();
            expand_all_item.visible = view_style == ProjectViewStyle.LIST;
        })] = project;

        signal_map[project.handle_scroll_visibility_change.connect ((visible) => {
            headerbar.update_title_box_visibility (visible);
        })] = project;

#if WITH_EVOLUTION
        calendar_sync_button.clicked.connect (() => {
            var dialog = new Dialogs.CalendarSync (project);
            dialog.present (this);
        });
#endif
    }

    private void create_context_menu () {
        var add_task_item = new Widgets.ContextMenu.MenuItem (_("New Task"), "plus-large-symbolic");
        var add_section_item = new Widgets.ContextMenu.MenuItem (_("New Section"), "tab-new-symbolic");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (add_task_item);
        if (project.source_type != SourceType.GOOGLE_TASKS) {
            menu_box.append (add_section_item);
        }

        context_menu = new Gtk.Popover () {
            has_arrow = false,
            child = menu_box,
            position = Gtk.PositionType.BOTTOM,
            width_request = 250
        };

        add_task_item.clicked.connect (() => {
            prepare_new_item ();
            context_menu.popdown ();
        });

        add_section_item.clicked.connect (() => {
            prepare_new_section ();
            context_menu.popdown ();
        });
    }

    private void on_right_click (int n_press, double x, double y) {
        Gdk.Rectangle rect = { (int) x, (int) y, 250, 1 };

        context_menu.set_parent (this);
        context_menu.set_pointing_to (rect);
        context_menu.popup ();
    }

    private void check_default_filters () {
        bool defaults = true;

        if (project.sorted_by != SortedByType.MANUAL) {
            defaults = false;
        }

        if (project.sort_order != SortOrderType.ASC) {
            defaults = false;
        }

        if (project.filters.size > 0) {
            defaults = false;
        }

        indicator_revealer.reveal_child = !defaults;
    }

    private uint update_view_timeout_id = 0;

    private void update_project_view () {
        if (update_view_timeout_id != 0) {
            GLib.Source.remove (update_view_timeout_id);
        }
        project_stack.visible_child = loading_spinner;
        project_view_revealer.reveal_child = false;

        if (Services.EventBus.get_default ().multi_select_active_in (this)) {
            clear_multi_select ();
        }

        update_view_timeout_id = Timeout.add (project_view_revealer.transition_duration, () => {
            update_view_timeout_id = 0;
            destroy_current_view ();

            if (view_style == ProjectViewStyle.LIST) {
                project_view_revealer.child = new Views.List (project);
            } else if (view_style == ProjectViewStyle.BOARD) {
                headerbar.update_title_box_visibility (false);
                project_view_revealer.child = new Views.Board (project);
            }

            project_stack.visible_child = project_view_revealer;
            project_view_revealer.reveal_child = true;
            return GLib.Source.REMOVE;
        });
    }

    private void destroy_current_view () {
        if (project_view_revealer.child is Views.List) {
            Views.List ? list_view = (Views.List) project_view_revealer.child;
            if (list_view != null) {
                list_view.clean_up ();
            }
        } else if (project_view_revealer.child is Views.Board) {
            Views.Board ? board_view = (Views.Board) project_view_revealer.child;
            if (board_view != null) {
                board_view.clean_up ();
            }
        }

        project_view_revealer.child = null;
    }

    public void prepare_new_item (string content = "") {
        if (project_view_revealer.child == null) {
            return;
        }

        if (project.is_deck) {
            var sections = Services.Store.instance ().get_sections_by_project (project);
            if (sections.size == 0) {
                var toast = new Adw.Toast (_("Add a section first to create tasks in this board")) {
                    timeout = 5,
                    button_label = _("New Section")
                };
                toast.button_clicked.connect (() => prepare_new_section ());
                Services.EventBus.get_default ().send_toast (toast);
                return;
            }

            var dialog = new Dialogs.QuickAdd ();
            dialog.for_base_object (sections[0]);
            dialog.update_content (content);
            dialog.present (this);
            return;
        }

        if (project_view_revealer.child is Views.List) {
            Views.List ? list_view = (Views.List) project_view_revealer.child;
            if (list_view != null) {
                list_view.prepare_new_item (content);
            }
        } else if (project_view_revealer.child is Views.Board) {
            Views.Board ? board_view = (Views.Board) project_view_revealer.child;
            if (board_view != null) {
                board_view.prepare_new_item (content);
            }
        }
    }

    private Gtk.Popover build_context_menu_popover () {
        var edit_item = new Widgets.ContextMenu.MenuItem (_ ("Edit Project"), "edit-symbolic");
        var duplicate_item = new Widgets.ContextMenu.MenuItem (_ ("Duplicate"), "tabs-stack-symbolic");
        var schedule_item = new Widgets.ContextMenu.MenuItem (_ ("Project Deadline"), "delay-long-small-symbolic");
        var add_section_item = new Widgets.ContextMenu.MenuItem (_ ("New Section"), "tab-new-symbolic");
        add_section_item.secondary_text = "S";
        var manage_sections = new Widgets.ContextMenu.MenuItem (_ ("Manage Sections"), "permissions-generic-symbolic");

        var select_item = new Widgets.ContextMenu.MenuItem (_ ("Select"), "list-large-symbolic");
        var paste_item = new Widgets.ContextMenu.MenuItem (_ ("Paste"), "tabs-stack-symbolic");
        expand_all_item = new Widgets.ContextMenu.MenuItem (_ ("Expand All"), "expand-vertically-symbolic") {
            visible = view_style == ProjectViewStyle.LIST
        };
        var archive_item = new Widgets.ContextMenu.MenuItem (_ ("Archive"), "shoe-box-symbolic");
        var delete_item = new Widgets.ContextMenu.MenuItem (_ ("Delete Project"), "user-trash-symbolic");
        delete_item.add_css_class ("menu-item-danger");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;

        if (!project.inbox_project) {
            menu_box.append (edit_item);

            signal_map[edit_item.activate_item.connect (() => {
                var dialog = new Dialogs.Project (project);
                dialog.present (this);
            })] = edit_item;
        }

        if (!project.is_inbox_project) {
            menu_box.append (schedule_item);
            menu_box.append (duplicate_item);
            menu_box.append (new Widgets.ContextMenu.MenuSeparator ());

            signal_map[schedule_item.activate_item.connect (() => {
                var dialog = new Dialogs.DatePicker (_ ("Project Deadline"));
                dialog.clear = project.due_date != "";

                signal_map[dialog.date_changed.connect (() => {
                    if (dialog.datetime == null) {
                        project.due_date = "";
                    } else {
                        project.due_date = dialog.datetime.to_string ();
                    }

                    project.update_local ();
                })] = dialog;

                dialog.present (this);
            })] = schedule_item;

            signal_map[duplicate_item.clicked.connect (() => {
                Util.get_default ().duplicate_project.begin (project, project.parent_id);
            })] = duplicate_item;
        }

        if (project.source_type == SourceType.LOCAL || project.source_type == SourceType.TODOIST || project.source_type == SourceType.CALDAV) {
            menu_box.append (add_section_item);

            signal_map[add_section_item.activate_item.connect (() => {
                prepare_new_section ();
            })] = add_section_item;
        }

        if (project.source_type == SourceType.LOCAL || project.source_type == SourceType.TODOIST || project.source_type == SourceType.CALDAV) {
            menu_box.append (manage_sections);

            signal_map[manage_sections.clicked.connect (() => {
                var dialog = new Dialogs.ManageSectionOrder (project);
                dialog.present (this);
            })] = manage_sections;
        }

#if WITH_EVOLUTION
        calendar_sync_item = new Widgets.ContextMenu.MenuItem (_ ("Calendar Sync"), "month-symbolic") {
            visible = project.calendar_source_uid == ""
        };

        if (!project.is_inbox_project) {
            menu_box.append (calendar_sync_item);
            menu_box.append (new Widgets.ContextMenu.MenuSeparator ());

            calendar_sync_item.clicked.connect (() => {
                var dialog = new Dialogs.CalendarSync (project);
                dialog.present (this);
            });
        }
#endif

        menu_box.append (select_item);
        menu_box.append (paste_item);
        menu_box.append (expand_all_item);

        if (!project.inbox_project) {
            menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
            menu_box.append (archive_item);
            menu_box.append (delete_item);

            signal_map[archive_item.clicked.connect (() => {
                project.archive_project ((Gtk.Window) get_root ());
            })] = archive_item;

            signal_map[delete_item.clicked.connect (() => {
                project.delete_project ((Gtk.Window) get_root ());
            })] = delete_item;
        }

        var popover = new Gtk.Popover () {
            has_arrow = false,
            position = Gtk.PositionType.BOTTOM,
            child = menu_box,
            width_request = 250
        };

        signal_map[paste_item.clicked.connect (() => {
            Gdk.Clipboard clipboard = Gdk.Display.get_default ().get_clipboard ();

            clipboard.read_text_async.begin (null, (obj, res) => {
                try {
                    string content = clipboard.read_text_async.end (res);
                    prepare_new_item (content);
                } catch (GLib.Error error) {
                    debug (error.message);
                }
            });
        })] = paste_item;

        signal_map[expand_all_item.clicked.connect (() => {
            if (expand_all_item.icon == "collapse-vertically-symbolic") {
                expand_all_item.title = _ ("Expand All");
                expand_all_item.icon = "expand-vertically-symbolic";
                Services.EventBus.get_default ().expand_all (project.id, false);
            } else {
                expand_all_item.title = _ ("Collapse All");
                expand_all_item.icon = "collapse-vertically-symbolic";
                Services.EventBus.get_default ().expand_all (project.id, true);
            }
        })] = expand_all_item;

        signal_map[select_item.clicked.connect (() => {
            Services.EventBus.get_default ().begin_multi_select_from (this);
            project.show_multi_select = true;
        })] = select_item;

        signal_map[popover.show.connect (() => {
            select_item.visible = !Services.EventBus.get_default ().multi_select_active_elsewhere (this);
        })] = popover;

        return popover;
    }

    private void delete_completed_tasks_action () {
        var items = Services.Store.instance ().get_items_checked_by_project (project);
        if (items.size == 0) {
            return;
        }

        // TRANSLATORS: Dialog title confirming deletion of completed tasks
        var dialog = new Adw.AlertDialog (
            _ ("Delete All Completed Tasks"),
            // TRANSLATORS: %d is the number of completed tasks, %s is the project name
            GLib.ngettext (
                "This will delete %d completed task and its subtasks from project %s",
                "This will delete %d completed tasks and their subtasks from project %s",
                items.size
            ).printf (items.size, project.name)
        );

        dialog.body_use_markup = true;
        dialog.add_response ("cancel", _ ("Cancel"));
        dialog.add_response ("delete", _ ("Delete"));
        dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present (this);

        dialog.response.connect ((response) => {
            if (response == "delete") {
                Services.Store.instance ().delete_completed_items_by_project (project);
            }
        });
    }

    private Gtk.Popover build_view_setting_popover () {
        var list_toggle = new Adw.Toggle () {
            name = ProjectViewStyle.LIST.to_string (),
            label = _ ("List"),
            icon_name = "list-symbolic"
        };

        var board_toggle = new Adw.Toggle () {
            name = ProjectViewStyle.BOARD.to_string (),
            label = _ ("Board"),
            icon_name = "view-columns-symbolic"
        };

        var view_group = new Adw.ToggleGroup () {
            margin_bottom = 12
        };

        view_group.add (list_toggle);
        view_group.add (board_toggle);
        view_group.active_name = project.view_style.to_string ();

        var sorted_by_item = new Widgets.ContextMenu.MenuPicker (_ ("Sorting"), "vertical-arrows-long-symbolic") {
            selected = project.sorted_by.to_string ()
        };
        sorted_by_item.add_item (_("Custom sort order"), SortedByType.MANUAL.to_string ());
        sorted_by_item.add_item (_("Alphabetically"), SortedByType.NAME.to_string ());
        sorted_by_item.add_item (_("Date"), SortedByType.DUE_DATE.to_string ());
        sorted_by_item.add_item (_("Deadline"), SortedByType.DEADLINE.to_string ());
        sorted_by_item.add_item (_("Date Added"), SortedByType.ADDED_DATE.to_string ());
        sorted_by_item.add_item (_("Date Modified"), SortedByType.UPDATED_DATE.to_string ());
        sorted_by_item.add_item (_("Priority"), SortedByType.PRIORITY.to_string ());

        var sort_order_item = new Widgets.ContextMenu.MenuSwitch (_ ("Ascending Order"), "view-sort-ascending-rtl-symbolic") {
            active = project.sort_order == SortOrderType.ASC,
            visible = project.sorted_by != SortedByType.MANUAL
        };

        // Filters
        due_date_item = new Widgets.ContextMenu.MenuPicker (_ ("Duedate"), "month-symbolic") {
            selected = "0"
        };
        due_date_item.add_item (_ ("All (default)"), "0");
        due_date_item.add_item (_ ("Today"), "1");
        due_date_item.add_item (_ ("This Week"), "2");
        due_date_item.add_item (_ ("Next 7 Days"), "3");
        due_date_item.add_item (_ ("This Month"), "4");
        due_date_item.add_item (_ ("Next 30 Days"), "5");
        due_date_item.add_item (_ ("No Date"), "6");

        var priority_items = new Gee.ArrayList<Objects.Filters.FilterItem> ();

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _ ("P1"),
            value = Constants.PRIORITY_1.to_string ()
        });

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _ ("P2"),
            value = Constants.PRIORITY_2.to_string ()
        });

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _ ("P3"),
            value = Constants.PRIORITY_3.to_string ()
        });

        priority_items.add (new Objects.Filters.FilterItem () {
            filter_type = FilterItemType.PRIORITY,
            name = _ ("P4"),
            value = Constants.PRIORITY_4.to_string ()
        });

        priority_filter = new Widgets.ContextMenu.MenuCheckPicker (_ ("Priority"), "flag-outline-thick-symbolic");
        priority_filter.set_items (priority_items);

        var labels_filter = new Widgets.ContextMenu.MenuItem (_ ("Filter by Labels"), "tag-outline-symbolic") {
            arrow = true
        };

        var show_completed_item = new Widgets.ContextMenu.MenuSwitch (_ ("Show Completed"), "check-round-outline-symbolic") {
            tooltip_text = _("Display completed tasks in the list")
        };
        show_completed_item.active = project.show_completed;

        var show_completed_item_button = new Gtk.Button.from_icon_name ("edit-find-symbolic") {
            valign = CENTER,
            tooltip_text = _("Search completed tasks")
        };
        show_completed_item_button.add_css_class ("flat");

        var show_completed_box = new Gtk.Box (HORIZONTAL, 6) {
            valign = CENTER
        };
        show_completed_box.append (show_completed_item);
        show_completed_box.append (show_completed_item_button);

        // TRANSLATORS: View option menu item to delete all completed tasks of the project
        var delete_completed_tasks_item = new Widgets.ContextMenu.MenuItem (_ ("Delete All Completed Tasks"), "user-trash-symbolic") {
            visible = project.show_completed
        };
        delete_completed_tasks_item.add_css_class ("menu-item-danger");

        // Separa la acción destructiva del toggle para evitar clics accidentales.
        var delete_completed_separator = new Widgets.ContextMenu.MenuSeparator () {
            visible = project.show_completed
        };

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;

        if (project.source_type == SourceType.LOCAL || project.source_type == SourceType.TODOIST || project.source_type == SourceType.CALDAV) {
            menu_box.append (view_group);

            signal_map[view_group.notify["active-name"].connect (() => {
                if (view_group.active_name == ProjectViewStyle.LIST.to_string ()) {
                    project.view_style = ProjectViewStyle.LIST;
                } else {
                    project.view_style = ProjectViewStyle.BOARD;
                }

                project.update_local ();
            })] = view_group;
        }

        menu_box.append (new Gtk.Label (_ ("Sort By")) {
            css_classes = { "caption", "font-bold" },
            margin_start = 6,
            margin_bottom = 6,
            halign = Gtk.Align.START
        });
        menu_box.append (sorted_by_item);
        menu_box.append (sort_order_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (new Gtk.Label (_ ("Filter By")) {
            css_classes = { "caption", "font-bold" },
            margin_start = 6,
            margin_top = 6,
            margin_bottom = 6,
            halign = Gtk.Align.START
        });
        menu_box.append (due_date_item);
        menu_box.append (priority_filter);
        menu_box.append (labels_filter);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (show_completed_box);
        menu_box.append (delete_completed_separator);
        menu_box.append (delete_completed_tasks_item);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            position = Gtk.PositionType.BOTTOM,
            child = menu_box,
            width_request = 250
        };

        signal_map[sorted_by_item.notify["selected"].connect (() => {
            project.sorted_by = SortedByType.parse (sorted_by_item.selected);
            if (project.sorted_by == SortedByType.MANUAL) {
                project.sort_order = SortOrderType.ASC;
            }

            project.update_local ();
            check_default_filters ();
        })] = sorted_by_item;

        signal_map[sort_order_item.activate_item.connect (() => {
            project.sort_order = sort_order_item.active ? SortOrderType.ASC : SortOrderType.DESC;
            project.update_local ();
            check_default_filters ();
        })] = sort_order_item;

        signal_map[show_completed_item.activate_item.connect (() => {
            project.show_completed = !project.show_completed;
            project.update_local ();
            check_default_filters ();
        })] = show_completed_item;

        signal_map[project.show_completed_changed.connect (() => {
            show_completed_item.active = project.show_completed;
            // Solo se ofrece borrar completadas mientras se están mostrando.
            delete_completed_tasks_item.visible = project.show_completed;
            delete_completed_separator.visible = project.show_completed;
        })] = project;

        signal_map[popover.notify["visible"].connect (() => {
            if (popover.visible) {
                delete_completed_tasks_item.sensitive = project.items_checked.size > 0;
            }
        })] = popover;

        signal_map[delete_completed_tasks_item.clicked.connect (() => {
            popover.popdown ();
            delete_completed_tasks_action ();
        })] = delete_completed_tasks_item;

        signal_map[show_completed_item_button.clicked.connect (() => {
            popover.popdown ();

            var dialog = new Dialogs.CompletedTasks (project);
            dialog.present (this);
        })] = show_completed_item_button;

        signal_map[project.sorted_by_changed.connect (() => {
            sorted_by_item.update_selected (project.sorted_by.to_string ());
            sort_order_item.visible = project.sorted_by != SortedByType.MANUAL;

            check_default_filters ();
        })] = project;

        signal_map[project.sort_order_changed.connect (() => {
            sort_order_item.active = project.sort_order == SortOrderType.ASC;
        })] = project;

        signal_map[due_date_item.notify["selected"].connect (() => {
            int selected = int.parse (due_date_item.selected);

            if (selected <= 0) {
                Objects.Filters.FilterItem filter = project.get_filter (FilterItemType.DUE_DATE.to_string ());
                if (filter != null) {
                    project.remove_filter (filter);
                }
            } else {
                Objects.Filters.FilterItem filter = project.get_filter (FilterItemType.DUE_DATE.to_string ());
                bool insert = false;

                if (filter == null) {
                    filter = new Objects.Filters.FilterItem ();
                    filter.filter_type = FilterItemType.DUE_DATE;
                    insert = true;
                }

                if (selected == 1) {
                    filter.name = _ ("Today");
                } else if (selected == 2) {
                    filter.name = _ ("This Week");
                } else if (selected == 3) {
                    filter.name = _ ("Next 7 Days");
                } else if (selected == 4) {
                    filter.name = _ ("This Month");
                } else if (selected == 5) {
                    filter.name = _ ("Next 30 Days");
                } else if (selected == 6) {
                    filter.name = _ ("No Date");
                }

                filter.value = selected.to_string ();

                if (insert) {
                    project.add_filter (filter);
                } else {
                    project.update_filter (filter);
                }
            }
        })] = due_date_item;

        signal_map[priority_filter.filter_change.connect ((filter, active) => {
            if (active) {
                project.add_filter (filter);
            } else {
                project.remove_filter (filter);
            }
        })] = priority_filter;

        signal_map[labels_filter.activate_item.connect (() => {
            Dialogs.LabelPicker.present_filter (project, project.source);
        })] = labels_filter;

        return popover;
    }

    public void prepare_new_section () {
        if (project.source_type == SourceType.GOOGLE_TASKS) {
            return;
        }

        var dialog = new Dialogs.Section.new (project);
        dialog.present (this);
    }

    private bool select_all_tasks () {
        if (!get_mapped ()) {
            return false;
        }

        var window = get_root () as Gtk.Window;
        var focus = window != null ? window.get_focus () : null;
        if (focus is Gtk.Editable || focus is Gtk.TextView) {
            return false;
        }

        var event_bus = Services.EventBus.get_default ();
        if (event_bus.multi_select_active_elsewhere (this)) {
            return false;
        }

        if (!event_bus.multi_select_enabled) {
            event_bus.begin_multi_select_from (this);
            project.show_multi_select = true;
        }

        select_tasks_in (project_view_revealer);
        return true;
    }

    private void add_selection_shortcut (Gtk.ShortcutController controller, string accelerator,
                                         owned SelectionAction action) {
        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string (accelerator),
            new Gtk.CallbackAction ((widget, args) => {
                if (!can_act_on_selection ()) {
                    return false;
                }

                action ();
                return true;
            })
        ));
    }

    private bool can_act_on_selection () {
        if (!get_mapped () || !Services.EventBus.get_default ().multi_select_active_in (this) ||
            !multiselect_toolbar.has_selection) {
            return false;
        }

        var window = get_root () as Gtk.Window;
        var focus = window != null ? window.get_focus () : null;
        return !(focus is Gtk.Editable || focus is Gtk.TextView);
    }

    private bool end_multi_select () {
        if (!get_mapped () || !Services.EventBus.get_default ().multi_select_active_in (this)) {
            return false;
        }

        var window = get_root () as Gtk.Window;
        var focus = window != null ? window.get_focus () : null;
        if (focus is Gtk.Editable || focus is Gtk.TextView) {
            return false;
        }

        clear_multi_select ();
        return true;
    }

    private void select_tasks_in (Gtk.Widget widget) {
        foreach (var row in get_visible_tasks (widget)) {
            row.select_in_multi_select ();
        }
    }

    private Gee.ArrayList<Layouts.ItemBase> get_visible_tasks (Gtk.Widget widget) {
        var rows = new Gee.ArrayList<Layouts.ItemBase> ();
        collect_visible_tasks (widget, rows);
        return rows;
    }

    private void collect_visible_tasks (Gtk.Widget widget, Gee.ArrayList<Layouts.ItemBase> rows) {
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            if (child is Layouts.ItemBase) {
                var row = (Layouts.ItemBase) child;
                if (row.get_mapped () && !row.item.checked) {
                    rows.add (row);
                }
            }

            collect_visible_tasks (child, rows);
        }
    }
    
    private bool move_task_focus (int step) {
        if (!get_mapped ()) {
            return false;
        }

        var window = get_root () as Gtk.Window;
        var current = window != null ? window.get_focus () as Layouts.ItemBase : null;
        if (current == null || current.is_editing || !current.is_ancestor (this)) {
            return false;
        }

        var rows = get_visible_tasks (project_view_revealer);
        int index = rows.index_of (current);
        if (index < 0) {
            return false;
        }

        int next = index + step;
        if (next >= 0 && next < rows.size) {
            rows[next].grab_focus ();
        }

        return true;
    }

    private void select_range_to (Layouts.ItemBase target) {
        var rows = get_visible_tasks (project_view_revealer);

        int end = rows.index_of (target);
        if (end < 0) {
            return;
        }

        var anchor = selection_anchor.get () as Layouts.ItemBase;
        int start = anchor != null ? rows.index_of (anchor) : -1;
        if (start < 0) {
            start = end;
        }

        for (int i = int.min (start, end); i <= int.max (start, end); i++) {
            rows[i].select_in_multi_select ();
        }

        selection_anchor.set (target);
    }

    private void clear_multi_select () {
        Services.EventBus.get_default ().multi_select_enabled = false;
        Services.EventBus.get_default ().show_multi_select (false);
        Services.EventBus.get_default ().unselect_all ();
    }

    public void clean_up () {
        if (update_view_timeout_id != 0) {
            GLib.Source.remove (update_view_timeout_id);
            update_view_timeout_id = 0;
        }

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        multiselect_toolbar.clean_up ();
        destroy_current_view ();
    }

    public override void dispose () {
        clean_up ();
        base.dispose ();
    }
}
