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

public class MainWindow : Adw.ApplicationWindow {
    public weak Planify app { get; construct; }

    private bool _did_startup_sync = false;

    private Layouts.Sidebar sidebar;
    private Adw.ViewStack views_stack;
    private Adw.OverlaySplitView overlay_split_view;
    private Gtk.MenuButton settings_button;
    private Layouts.ItemSidebarView item_sidebar_view;
    private Gtk.Button fake_button;
    private GLib.Menu productivity_section;
    private GLib.Menu archive_section;
    private Adw.ToastOverlay toast_overlay;
    private Adw.ViewStack view_stack;
    private Gtk.Widget error_db_page;
    private string previous_inbox_project_id = "";

    public Services.ActionManager action_manager;

    private uint view_cleanup_idle_id = 0;
    private bool cleaning_up_window = false;
    // Handlers on app-wide objects; disconnected on destroy so a recreated window doesn't leave them behind.
    private Gee.HashMap<ulong, weak GLib.Object> global_signals = new Gee.HashMap<ulong, weak GLib.Object> ();
    private Gee.ArrayList<ViewCacheItem> view_cache = new Gee.ArrayList<ViewCacheItem> ();

    public MainWindow (Planify application) {
        Object (
            application: application,
            app: application,
            icon_name: Build.APPLICATION_ID,
            title: "Planify",
            width_request: 360,
            height_request: 294
        );
    }

    ~MainWindow () {
        debug ("Destroying - MainWindow\n");
    }

    static construct {
        weak Gtk.IconTheme default_theme = Gtk.IconTheme.get_for_display (Gdk.Display.get_default ());
        default_theme.add_resource_path ("/io/github/alainm23/planify/");
    }

    construct {
        if (Build.PROFILE == "development") {
            add_css_class ("devel");
        }

        action_manager = new Services.ActionManager (app, this);

        var settings_popover = build_menu_app ();

        fake_button = new Gtk.Button () {
            visible = false
        };

        settings_button = new Gtk.MenuButton () {
            css_classes = { "flat" },
            popover = settings_popover,
            tooltip_text = _("Main Menu"),
            icon_name = "open-menu-symbolic"
        };

        var search_button = new Gtk.Button.from_icon_name ("edit-find-symbolic") {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Open Quick Find"), "Ctrl+F"),
            css_classes = { "flat" }
        };

        var title_label = new Gtk.Label ("Planify");
        title_label.add_css_class ("title");

        var sidebar_header = new Adw.HeaderBar () {
            title_widget = title_label,
            hexpand = true
        };

        sidebar_header.add_css_class ("flat");
        sidebar_header.pack_start (search_button);
        sidebar_header.pack_end (settings_button);
        sidebar_header.pack_end (fake_button);

        sidebar = new Layouts.Sidebar ();

        var sidebar_view = new Adw.ToolbarView ();
        sidebar_view.add_top_bar (sidebar_header);
        sidebar_view.content = sidebar;

        views_stack = new Adw.ViewStack () {
            hexpand = true,
            vexpand = true,
            vhomogeneous = false,
            hhomogeneous = false,
            css_classes = { "main-content" }
        };

        views_stack.notify["transition-running"].connect (() => {
            if (!views_stack.transition_running) {
                cleanup_unused_views ();
            }
        });

        // Shown until the first view is there: without a header bar the window has no buttons.
        // It stays in the stack: removing it while the stack switches away from it crashes.
        var loading_view = new Adw.ToolbarView ();
        loading_view.add_top_bar (new Adw.HeaderBar () {
            show_title = false,
            css_classes = { "flat" }
        });
        views_stack.add_named (loading_view, "loading");

        item_sidebar_view = new Layouts.ItemSidebarView ();
        if (Services.Settings.get_default ().settings.get_boolean ("always-show-details-sidebar")) {
            item_sidebar_view.add_css_class ("sidebar");
        }

        var views_split_view = new Adw.OverlaySplitView () {
            sidebar_position = Gtk.PackType.END,
            collapsed = !Services.Settings.get_default ().settings.get_boolean ("always-show-details-sidebar"),
            max_sidebar_width = 360,
            min_sidebar_width = 360,
            sidebar_width_unit = Adw.LengthUnit.PX,
            content = views_stack,
            sidebar = item_sidebar_view,
            show_sidebar = Services.Settings.get_default ().settings.get_boolean ("always-show-details-sidebar")
        };

        toast_overlay = new Adw.ToastOverlay () {
            child = views_split_view
        };

        overlay_split_view = new Adw.OverlaySplitView () {
            content = toast_overlay,
            sidebar = sidebar_view
        };

        var breakpoint = new Adw.Breakpoint (Adw.BreakpointCondition.parse ("max-width: 675sp"));
        breakpoint.add_setter (overlay_split_view, "collapsed", true);
        add_breakpoint (breakpoint);

        error_db_page = build_error_db_page ();

        view_stack = new Adw.ViewStack () {
            hhomogeneous = false,
            vhomogeneous = false
        };
        view_stack.add (overlay_split_view);
        view_stack.add (error_db_page);

        content = view_stack;

        Services.Settings.get_default ().settings.bind ("pane-position", overlay_split_view, "min_sidebar_width", GLib.SettingsBindFlags.DEFAULT);
        Services.Settings.get_default ().settings.bind ("slim-mode", overlay_split_view, "show_sidebar", GLib.SettingsBindFlags.DEFAULT);
        Services.Settings.get_default ().settings.bind ("mobile-mode", overlay_split_view, "collapsed", GLib.SettingsBindFlags.DEFAULT);

        Timeout.add (250, () => {
            init_backend ();
            fake_button.grab_focus ();
            return GLib.Source.REMOVE;
        });

        global_signals[Services.Database.get_default ().opened.connect (() => {
            if (!Services.Database.get_default ().verify_integrity ()) {
                view_stack.visible_child = error_db_page;
                return;
            }

            view_stack.visible_child = overlay_split_view;

            if (Services.Store.instance ().is_sources_empty ()) {
                Util.get_default ().create_local_source ();
            }

            bool fresh_database = Services.Store.instance ().is_database_empty ();
            if (fresh_database) {
                Util.get_default ().create_inbox_project ();
                Util.get_default ().create_tutorial_project ();
                Util.get_default ().create_default_labels ();
            }

            sidebar.init ();

            Services.Notification.get_default ();
            Services.TimeMonitor.get_default ().init_timeout ();
            Services.BackupManager.get_default ().init_auto_backup (fresh_database);

            go_homepage ();

            global_signals[Services.Store.instance ().project_deleted.connect (valid_view_removed)] = Services.Store.instance ();
            global_signals[Services.Store.instance ().project_archived.connect (valid_view_removed)] = Services.Store.instance ();

            check_archived ();

            global_signals[Services.DBusServer.get_default ().item_updated.connect ((id) => {
                reload_item_from_database (id);
            })] = Services.DBusServer.get_default ();

            global_signals[Services.DBusServer.get_default ().item_added.connect ((id) => {
                Services.Store.instance ().load_new_labels_from_database ();
                Objects.Item item = Services.Database.get_default ().get_item_by_id (id);
                Gee.ArrayList<Objects.Reminder> reminders = Services.Database.get_default ().get_reminders_by_item_id (id);

                Services.Store.instance ().insert_item (item, true, false);

                Services.Store.instance ().register_persisted_reminders (reminders);
            })] = Services.DBusServer.get_default ();

            global_signals[Services.DBusServer.get_default ().item_deleted.connect ((id) => {
                Objects.Item? item = Services.Store.instance ().get_item (id);
                if (item != null) {
                    Services.Store.instance ().delete_item (item);
                }
            })] = Services.DBusServer.get_default ();

            global_signals[Services.DBusServer.get_default ().section_deleted.connect ((id) => {
                Objects.Section? section = Services.Store.instance ().get_section (id);
                if (section != null) {
                    Services.Store.instance ().delete_section (section);
                }
            })] = Services.DBusServer.get_default ();

            global_signals[Services.DBusServer.get_default ().project_deleted.connect ((id) => {
                Objects.Project? project = Services.Store.instance ().get_project (id);
                if (project != null) {
                    Services.Store.instance ().delete_project.begin (project);
                }
            })] = Services.DBusServer.get_default ();

            var did_startup_sync = false; // Remove hack when upstream issue is resolved

            Timeout.add (Constants.STARTUP_SYNC_TIMEOUT, () => {
                debug ("Starting startup sync\n");
                foreach (Objects.Source source in Services.Store.instance ().sources) {
                    source.run_server ();
                }
                _did_startup_sync = true;

                return GLib.Source.REMOVE;
            });

            global_signals[Services.Store.instance ().source_added.connect ((source) => {
                if (source.sync_server) {
                    source.run_server (true);
                }
            })] = Services.Store.instance ();

            setup_network_monitor ();
            
#if WITH_EVOLUTION
            Services.Store.instance ().setup_calendar_events ();
#endif

            Services.Store.instance ().cleanup_trash_on_startup ();
        })] = Services.Database.get_default ();

        var color_scheme_settings = ColorSchemeSettings.Settings.get_default ();
        color_scheme_settings.notify["prefers-color-scheme"].connect (() => {
            if (Services.Settings.get_default ().settings.get_boolean ("system-appearance")) {
                Services.Settings.get_default ().settings.set_boolean (
                    "dark-mode",
                    color_scheme_settings.prefers_color_scheme == ColorSchemeSettings.Settings.ColorScheme.DARK
                );
                Util.get_default ().update_theme ();
            }
        });

        Adw.StyleManager.get_default ().notify["accent-color"].connect (() => {
            Util.get_default ().update_theme ();
        });

        Services.Settings.get_default ().settings.changed["system-appearance"].connect (() => {
            Services.Settings.get_default ().settings.set_boolean (
                "dark-mode",
                color_scheme_settings.prefers_color_scheme == ColorSchemeSettings.Settings.ColorScheme.DARK
            );
            Util.get_default ().update_theme ();
        });

        Services.Settings.get_default ().settings.changed["appearance"].connect (Util.get_default ().update_theme);
        Services.Settings.get_default ().settings.changed["dark-mode"].connect (Util.get_default ().update_theme);
        Services.Settings.get_default ().settings.changed["use-adwaita-colors"].connect (Util.get_default ().update_theme);

        #if WITH_LIBPORTAL
        ulong run_on_startup_id = Services.Settings.get_default ().settings.changed["run-on-startup"].connect (() => {
            queue_autostart_update ();
        });
        global_signals[run_on_startup_id] = Services.Settings.get_default ().settings;

        ulong run_in_background_id = Services.Settings.get_default ().settings.changed["run-in-background"].connect (() => {
            bool run_on_startup = Services.Settings.get_default ().settings.get_boolean ("run-on-startup");
            if (run_on_startup) {
                queue_autostart_update ();
            }
        });
        global_signals[run_in_background_id] = Services.Settings.get_default ().settings;
        #endif

        Services.Settings.get_default ().settings.changed["mobile-mode"].connect (() => {
            Services.EventBus.get_default ().mobile_mode = Services.Settings.get_default ().settings.get_boolean ("mobile-mode");
        });

        Services.Settings.get_default ().settings.changed["font-scale"].connect (Util.get_default ().update_font_scale);

        global_signals[Services.EventBus.get_default ().pane_selected.connect ((pane_type, id) => {  
            if (Services.EventBus.get_default ().multi_select_active_in (this)) {
                clear_multi_select ();
            }

            if (pane_type == PaneType.PROJECT) {
                var project = Services.Store.instance ().get_project (id);
                if (project != null) {
                    add_project_view (project);
                } else {
                    add_inbox_view ();
                }
            } else if (pane_type == PaneType.FILTER) {
                if (id == Objects.Filters.Inbox.get_default ().view_id) {
                   add_inbox_view ();
                } else if (id == Objects.Filters.Today.get_default ().view_id) {
                    add_today_view ();
                } else if (id == Objects.Filters.Scheduled.get_default ().view_id) {
                    add_scheduled_view ();
                } else if (id == Objects.Filters.Pinboard.get_default ().view_id) {
                    add_filter_view (Objects.Filters.Pinboard.get_default ());
                } else if (id == Objects.Filters.Labels.get_default ().view_id) {
                    add_labels_view ();
                } else if (id.has_prefix ("priority")) {
                    add_priority_view (id);
                } else if (id == Objects.Filters.Completed.get_default ().view_id) {
                    add_filter_view (Objects.Filters.Completed.get_default ());
                } else if (id == Objects.Filters.Tomorrow.get_default ().view_id) {
                    add_filter_view (Objects.Filters.Tomorrow.get_default ());
                } else if (id == Objects.Filters.Anytime.get_default ().view_id) {
                    add_filter_view (Objects.Filters.Anytime.get_default ());
                } else if (id == Objects.Filters.InProgress.get_default ().view_id) {
                    add_filter_view (Objects.Filters.InProgress.get_default ());
                } else if (id == Objects.Filters.Repeating.get_default ().view_id) {
                    add_filter_view (Objects.Filters.Repeating.get_default ());
                } else if (id == Objects.Filters.Unlabeled.get_default ().view_id) {
                    add_filter_view (Objects.Filters.Unlabeled.get_default ());
                } else if (id == Objects.Filters.AllItems.get_default ().view_id) {
                    add_filter_view (Objects.Filters.AllItems.get_default ());
                }
            } else if (pane_type == PaneType.LABEL) {
                add_label_view (id);
            } else {
                add_inbox_view ();
            }

            if (overlay_split_view.collapsed) {
                overlay_split_view.show_sidebar = false;
            }

            Services.EventBus.get_default ().item_edit_active = false;
            Services.EventBus.get_default ().dim_content (false, "");
        })] = Services.EventBus.get_default ();

        global_signals[Services.EventBus.get_default ().send_toast.connect ((toast) => {
            add_toast (toast);
        })] = Services.EventBus.get_default ();

        global_signals[Services.EventBus.get_default ().send_error_toast.connect (send_toast_error)] = Services.EventBus.get_default ();

        global_signals[Services.EventBus.get_default ().send_conflict_toast.connect ((source) => {
            var toast = new Adw.Toast (_("Task was modified on another device")) {
                timeout = 5,
                button_label = _("Sync Now")
            };
            toast.button_clicked.connect (() => {
                if (source.source_type == SourceType.TODOIST) {
                    Services.Todoist.get_default ().sync.begin (source);
                } else if (source.source_type == SourceType.CALDAV) {
                    Services.CalDAV.Core.get_default ().sync.begin (source);
                }
            });
            add_toast (toast);
        })] = Services.EventBus.get_default ();

        global_signals[Services.EventBus.get_default ().send_task_completed_toast.connect (show_task_completed_toast)] = Services.EventBus.get_default ();

        search_button.clicked.connect (() => {
            (new Dialogs.QuickFind.QuickFind ()).present (Planify._instance.main_window);
        });

        global_signals[Services.EventBus.get_default ().open_item.connect ((item) => {
            if (!Services.EventBus.get_default ().is_item_window (this, true)) {
                return;
            }

            if (Services.Settings.get_default ().settings.get_boolean ("always-show-details-sidebar")) {
                views_split_view.show_sidebar = true;
                item_sidebar_view.present_item (item);
            } else {
                if (views_split_view.show_sidebar) {
                    views_split_view.show_sidebar = false;
                    Timeout.add (275, () => {
                        views_split_view.show_sidebar = true;
                        item_sidebar_view.present_item (item);
                        return GLib.Source.REMOVE;
                    });
                } else {
                    views_split_view.show_sidebar = true;
                    item_sidebar_view.present_item (item);
                }
            }
        })] = Services.EventBus.get_default ();

        global_signals[Services.EventBus.get_default ().close_item.connect (() => {
            if (!Services.EventBus.get_default ().is_item_window (this, true)) {
                return;
            }

            views_split_view.show_sidebar = false;
        })] = Services.EventBus.get_default ();

        views_split_view.notify["show-sidebar"].connect (() => {
            if (!views_split_view.show_sidebar) {
                item_sidebar_view.clean_up ();

                var opener = Services.EventBus.get_default ().get_item_opener (this);
                if (opener == null || !opener.grab_focus ()) {
                    fake_button.grab_focus ();
                }
            }
        });

        global_signals[Services.Store.instance ().project_archived.connect (check_archived)] = Services.Store.instance ();
        global_signals[Services.Store.instance ().project_unarchived.connect (check_archived)] = Services.Store.instance ();

        ulong details_sidebar_id = Services.Settings.get_default ().settings.changed["always-show-details-sidebar"].connect (() => {
            if (Services.Settings.get_default ().settings.get_boolean ("always-show-details-sidebar")) {
                views_split_view.collapsed = false;
                item_sidebar_view.add_css_class ("sidebar");
            } else {
                views_split_view.collapsed = true;
                item_sidebar_view.add_css_class ("sidebar");
            }
        });
        global_signals[details_sidebar_id] = Services.Settings.get_default ().settings;

        global_signals[Services.EventBus.get_default ().theme_changed.connect (() => {
            apply_theme_classes (this);
        })] = Services.EventBus.get_default ();

        ((Gtk.Widget) this).add_controller (create_undo_shortcut ());

        var key_controller = new Gtk.EventControllerKey ();
        ((Gtk.Widget) this).add_controller (key_controller);
        key_controller.key_pressed.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Escape) {
                Services.EventBus.get_default ().escape_pressed ();
                
                if (Services.EventBus.get_default ().item_edit_active) {
                    Services.EventBus.get_default ().item_edit_active = false;
                    Services.EventBus.get_default ().dim_content (false, "");
                    return true;
                }
                
                if (Services.EventBus.get_default ().multi_select_active_in (this)) {
                    clear_multi_select ();
                    return true;
                }
                
                if (views_split_view.show_sidebar) {
                    views_split_view.show_sidebar = false;
                    return true;
                }
            }
            
            return false;
        });

        var window_gesture = new Gtk.GestureClick ();
        view_stack.add_controller (window_gesture);
        window_gesture.pressed.connect ((n_press, x, y) => {
            if (Services.EventBus.get_default ().item_edit_active) {
                var target = view_stack.pick (x, y, Gtk.PickFlags.DEFAULT);
                
                bool clicked_on_editing_task = false;
                var widget = target;
                while (widget != null) {
                    if (widget.has_css_class ("task-editing")) {
                        clicked_on_editing_task = true;
                        break;
                    }
                    widget = widget.get_parent ();
                }
                
                if (!clicked_on_editing_task) {
                    Services.EventBus.get_default ().item_edit_active = false;
                    Services.EventBus.get_default ().dim_content (false, "");
                }
            }
        });

        ulong inbox_project_id = Services.Settings.get_default ().settings.changed["local-inbox-project-id"].connect (() => {
            handle_inbox_project_change ();
        });
        global_signals[inbox_project_id] = Services.Settings.get_default ().settings;

        ((Gtk.Widget) this).destroy.connect (() => {
            cleaning_up_window = true;

            foreach (var entry in global_signals.entries) {
                if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                    entry.value.disconnect (entry.key);
                }
            }
            global_signals.clear ();

            if (view_cleanup_idle_id != 0) {
                GLib.Source.remove (view_cleanup_idle_id);
                view_cleanup_idle_id = 0;
            }
            sidebar.clean_up ();
            foreach (var item in view_cache) {
                cleanup_view (item.view);
            }
            view_cache.clear ();
        });
        notify["is-active"].connect (() => {
            if (is_active) {
                Services.TimeMonitor.get_default ().check_on_window_activated ();
            }
        });

        close_request.connect (() => {
            if (Services.Settings.get_default ().settings.get_boolean ("run-in-background")) {
                hide ();
                return true;
            }
            // Quitting: views opened in their own window go too, or the app would keep running.
            Planify.instance.close_view_windows ();
            Planify.instance.release_background_hold ();
            return false;
        });
    }

    public void show_hide_sidebar () {
        overlay_split_view.show_sidebar = !overlay_split_view.show_sidebar;
    }

    #if WITH_LIBPORTAL
    // Deferred: settings are reset right before the window is recreated, and the portal
    // request must be parented to the window that stays, not the one being destroyed.
    private void queue_autostart_update () {
        Idle.add (() => {
            if (Planify.instance.main_window != null) {
                Planify.instance.main_window.update_autostart ();
            }

            return GLib.Source.REMOVE;
        });
    }

    public void update_autostart () {
        bool run_on_startup = Services.Settings.get_default ().settings.get_boolean ("run-on-startup");

        if (run_on_startup) {
            Planify.instance.ask_for_background.begin (Xdp.BackgroundFlags.AUTOSTART, (obj, res) => {
                Planify.instance.ask_for_background.end (res);
            });
        } else {
            Planify.instance.ask_for_background.begin (Xdp.BackgroundFlags.NONE, (obj, res) => {
                Planify.instance.ask_for_background.end (res);
            });
        }
    }
    #endif

    private void clear_multi_select () {
        Services.EventBus.get_default ().multi_select_enabled = false;
        Services.EventBus.get_default ().show_multi_select (false);
        Services.EventBus.get_default ().unselect_all ();
    }

    private void init_backend () {
        Services.Database.get_default ().init_database ();
    }

    private void check_archived () {
        archive_section.remove_all ();
        if (Services.Store.instance ().get_all_projects_archived ().size > 0) {
            archive_section.append (
                _("Archived Projects"),
                Services.ActionManager.ACTION_PREFIX + Services.ActionManager.ACTION_ARCHIVED_PROJECTS
            );
        }
    }

    private void add_inbox_view () {
        var inbox_project = Services.Store.instance ().get_project (Services.Settings.get_default ().settings.get_string ("local-inbox-project-id"));
        
        if (inbox_project != null) {
            add_project_view (inbox_project);
            previous_inbox_project_id = inbox_project.id;
        }
    }

    private void handle_inbox_project_change () {
        if (previous_inbox_project_id == "") {
            return;
        }

        var old_project = Services.Store.instance ().get_project (previous_inbox_project_id);
        if (old_project == null) {
            return;
        }

        string old_view_id = old_project.view_id;
        string current_visible = views_stack.visible_child_name;

        if (current_visible == old_view_id) {
            add_inbox_view ();
        }
    }

    public Views.Project add_project_view (Objects.Project project) {
        Views.Project ? project_view = (Views.Project) views_stack.get_child_by_name (project.view_id);
        if (project_view == null) {
            project_view = new Views.Project (project);
            views_stack.add_named (project_view, project.view_id);
            add_view_to_cache (project.view_id, project_view);
        }

        views_stack.set_visible_child_name (project.view_id);
        cleanup_unused_views ();
        return project_view;
    }

    public void add_today_view () {
        Views.Today ? today_view = (Views.Today) views_stack.get_child_by_name ("today-view");
        if (today_view == null) {
            today_view = new Views.Today ();
            views_stack.add_named (today_view, "today-view");
            add_view_to_cache ("today-view", today_view);
        }

        views_stack.set_visible_child_name ("today-view");
        cleanup_unused_views ();
    }

    public void add_scheduled_view () {
        Views.Scheduled.Scheduled ? scheduled_view = (Views.Scheduled.Scheduled) views_stack.get_child_by_name ("scheduled-view");
        if (scheduled_view == null) {
            scheduled_view = new Views.Scheduled.Scheduled ();
            views_stack.add_named (scheduled_view, "scheduled-view");
            add_view_to_cache ("scheduled-view", scheduled_view);
        }

        views_stack.set_visible_child_name ("scheduled-view");
        cleanup_unused_views ();
    }

    public void add_labels_view () {
        Views.Labels ? labels_view = (Views.Labels) views_stack.get_child_by_name ("labels-view");
        if (labels_view == null) {
            labels_view = new Views.Labels ();
            views_stack.add_named (labels_view, "labels-view");
            add_view_to_cache ("labels-view", labels_view);
        }

        views_stack.set_visible_child_name ("labels-view");
        cleanup_unused_views ();
    }

    private void add_label_view (string id) {
        Views.Label ? label_view = (Views.Label) views_stack.get_child_by_name ("label-view");
        if (label_view == null) {
            label_view = new Views.Label ();
            views_stack.add_named (label_view, "label-view");
            add_view_to_cache ("label-view", label_view);
        }

        label_view.label = Services.Store.instance ().get_label (id);
        views_stack.set_visible_child_name ("label-view");
        cleanup_unused_views ();
    }

    public void add_priority_view (string view_id) {
        Views.Filter ? filter_view = (Views.Filter) views_stack.get_child_by_name (view_id);
        if (filter_view == null) {
            filter_view = new Views.Filter (Objects.Filters.Priority.get_default (int.parse (view_id.split ("-")[1])));
            views_stack.add_named (filter_view, view_id);
            add_view_to_cache (view_id, filter_view);
        }

        views_stack.set_visible_child_name (view_id);
        cleanup_unused_views ();
    }

    private void add_filter_view (Objects.BaseObject base_object) {
        Views.Filter ? filter_view = (Views.Filter) views_stack.get_child_by_name (base_object.view_id);
        if (filter_view == null) {
            filter_view = new Views.Filter (base_object);
            views_stack.add_named (filter_view, base_object.view_id);
            add_view_to_cache (base_object.view_id, filter_view);
        }

        views_stack.set_visible_child_name (base_object.view_id);
        cleanup_unused_views ();
    }

    public void go_homepage () {
        string home_page_id = Services.Settings.get_default ().get_string ("home-view");

        if (home_page_id.has_prefix ("project-")) {
            var project_id = home_page_id.substring (8);
            if (project_id != null && project_id.length > 0) {
                Services.EventBus.get_default ().pane_selected (PaneType.PROJECT, project_id);
            }
        } else {
            Services.EventBus.get_default ().pane_selected (PaneType.FILTER, home_page_id);
        }
    }

    // The CLI saved changes to this task in the database; show them without a restart.
    private void reload_item_from_database (string id) {
        Objects.Item? item = Services.Store.instance ().get_item (id);
        if (item == null) {
            return;
        }

        // Before reading the task, so labels the CLI created are found.
        Services.Store.instance ().load_new_labels_from_database ();

        Objects.Item saved = Services.Database.get_default ().get_item_by_id (id);
        if (saved.id != id) {
            return;
        }

        string old_project_id = item.project_id;
        string old_section_id = item.section_id;
        string old_parent_id = item.parent_id;
        bool old_checked = item.checked;
        bool old_pinned = item.pinned;

        item.update_from_item (saved);
        Services.Store.instance ().update_item (item);

        if (old_project_id != item.project_id || old_section_id != item.section_id ||
            old_parent_id != item.parent_id) {
            Services.EventBus.get_default ().item_moved (item, old_project_id, old_section_id, old_parent_id);
        }

        if (old_checked != item.checked) {
            Services.Store.instance ().complete_item (item, old_checked);
        }

        if (old_pinned != item.pinned) {
            Services.Store.instance ().update_item_pin (item);
        }
    }

    public void view_item (string id) {
        Objects.Item? item = Services.Store.instance ().get_item (id);
        if (item != null) {
            Services.EventBus.get_default ().pane_selected (PaneType.PROJECT, item.project_id);
        }
    }

    public void valid_view_removed (Objects.Project project) {
        var project_view = views_stack.get_child_by_name (project.view_id);
        if (project_view == null) {
            return;
        }

        foreach (var item in view_cache) {
            if (item.view == project_view) {
                item.invalidated = true;
                break;
            }
        }
        if (views_stack.visible_child == project_view) {
            go_homepage ();
        }

        cleanup_unused_views ();
    }

    public void add_task_action (string content = "") {
        if (views_stack.visible_child_name.has_prefix ("project")) {
            Views.Project ? project_view = (Views.Project) views_stack.visible_child;
            if (project_view != null) {
                project_view.prepare_new_item (content);
            }
        } else if (views_stack.visible_child_name.has_prefix ("today-view")) {
            Views.Today ? today_view = (Views.Today) views_stack.visible_child;
            if (today_view != null) {
                today_view.prepare_new_item (content);
            }
        } else if (views_stack.visible_child_name.has_prefix ("scheduled-view")) {
            Views.Scheduled.Scheduled ? scheduled_view = (Views.Scheduled.Scheduled) views_stack.visible_child;
            if (scheduled_view != null) {
                scheduled_view.prepare_new_item (content);
            }
        } else if (views_stack.visible_child_name.has_prefix ("labels-view")) {
            Views.Labels ? labels_view = (Views.Labels) views_stack.visible_child;
            if (labels_view != null) {
                labels_view.prepare_new_item (content);
            }
        } else if (views_stack.visible_child_name.has_prefix ("label-view")) {
            Views.Label ? label_view = (Views.Label) views_stack.visible_child;
            if (label_view != null) {
                label_view.prepare_new_item (content);
            }
        } else {
            Views.Filter ? filter_view = (Views.Filter) views_stack.visible_child;
            if (filter_view != null) {
                filter_view.prepare_new_item (content);
            } else {
                var dialog = new Dialogs.QuickAdd ();
                dialog.update_content (content);
                dialog.present (Planify._instance.main_window);
            }
        }
    }

    public void new_section_action () {
        if (views_stack.visible_child == null) {
            return;
        }

        if (views_stack.visible_child is Views.Project) {
            Views.Project ? project_view = (Views.Project) views_stack.visible_child;
            if (project_view != null) {
                project_view.prepare_new_section ();
            }
        }
    }

    /**
     * The project currently on screen, or null when the visible view is not a project.
     */
    public Objects.Project ? get_current_project () {
        if (views_stack.visible_child is Views.Project) {
            Views.Project ? project_view = (Views.Project) views_stack.visible_child;
            if (project_view != null) {
                return project_view.project;
            }
        }

        return null;
    }

    private void update_productivity_section (Widgets.ProductivityMiniWidget productivity_mini) {
        bool has_goals = Services.ProductivityService.instance ().has_goals ();
        productivity_mini.visible = has_goals;

        if (productivity_section.get_n_items () > 1) {
            productivity_section.remove (1);
        }

        if (!has_goals) {
            productivity_section.append (
                _("Summary & Productivity"),
                Services.ActionManager.ACTION_PREFIX + Services.ActionManager.ACTION_PRODUCTIVITY
            );
        }
    }

    private Gtk.PopoverMenu build_menu_app () {
        productivity_section = new GLib.Menu ();
        archive_section = new GLib.Menu ();

        var app_section = new GLib.Menu ();
        app_section.append (_("Preferences"), Services.ActionManager.ACTION_PREFIX + Services.ActionManager.ACTION_PREFERENCES);
        app_section.append (_("Keyboard Shortcuts"), Services.ActionManager.ACTION_PREFIX + Services.ActionManager.ACTION_SHORTCUTS);
        app_section.append (_("About Planify"), Services.ActionManager.ACTION_PREFIX + Services.ActionManager.ACTION_ABOUT);

        var menu = new GLib.Menu ();
        menu.append_section (null, productivity_section);
        menu.append_section (null, archive_section);
        menu.append_section (null, app_section);

        var productivity_placeholder = new GLib.MenuItem (null, null);
        productivity_placeholder.set_attribute_value ("custom", new Variant.string ("productivity"));
        productivity_section.append_item (productivity_placeholder);

        var popover = new Gtk.PopoverMenu.from_model (menu);

        var productivity_mini = new Widgets.ProductivityMiniWidget ();
        popover.add_child (productivity_mini, "productivity");
        update_productivity_section (productivity_mini);
        productivity_mini.clicked.connect (() => {
            popover.popdown ();
            open_productivity_report ();
        });

        var settings = Services.Settings.get_default ().settings;
        settings.changed["daily-task-goal"].connect (() => {
            update_productivity_section (productivity_mini);
            productivity_mini.refresh ();
        });
        settings.changed["use-dynamic-goal"].connect (() => {
            update_productivity_section (productivity_mini);
            productivity_mini.refresh ();
        });

        return popover;
    }

    public void open_productivity_report () {
        var dialog = new Dialogs.ProductivityReport.ProductivityReportDialog ();
        dialog.present (this);
    }

    public void open_archived_projects () {
        var dialog = new Dialogs.ManageProjects ();
        dialog.present (this);
    }

    public void open_shortcuts_window () {
        try {
            var shortcuts_builder = new Gtk.Builder ();
            shortcuts_builder.add_from_resource ("/io/github/alainm23/planify/shortcuts.ui");
            
            var shortcuts_window = (Gtk.ShortcutsWindow) shortcuts_builder.get_object ("shortcuts-planify"); // vala-lint=deprecated
            shortcuts_window.set_transient_for (this);
            shortcuts_window.show ();
        } catch (Error e) {
            warning ("Failed to open shortcuts window: %s\n", e.message);
        }
    }

    public void open_preferences_window () {
        var preferences_dialog = new Dialogs.Preferences.PreferencesWindow ();
        preferences_dialog.present (Planify._instance.main_window);
    }

    public void send_toast_error (int error_code, string error_message) {
        var toast = new Adw.Toast (_("Oops! Something happened"));
        toast.timeout = 3;
        toast.priority = Adw.ToastPriority.HIGH;
        toast.button_label = _("See More");

        toast.button_clicked.connect (() => {
            (new Dialogs.ErrorDialog (error_code, error_message)).present (toast_window ());
        });

        add_toast (toast);
    }

    public static Gtk.ShortcutController create_undo_shortcut () {
        var controller = new Gtk.ShortcutController ();
        controller.add_shortcut (new Gtk.Shortcut (
            Gtk.ShortcutTrigger.parse_string ("<Control>z"),
            new Gtk.CallbackAction ((widget, args) => {
                var window = widget.get_root () as Gtk.Window;
                var focus = window != null ? window.get_focus () : null;
                if (focus is Gtk.Editable || focus is Gtk.TextView) {
                    return false;
                }

                return Services.EventBus.get_default ().undo_last ();
            })
        ));

        return controller;
    }

    // Shared with ViewWindow, so views opened in their own window use the same palette.
    public static void apply_theme_classes (Gtk.Widget window) {
        Appearance appearance_mode = Appearance.get_default ();
        window.remove_css_class ("theme-dark");
        window.remove_css_class ("theme-dark-blue");
        window.remove_css_class ("adwaita-colors");

        // Adwaita colors replace the Dark and Dark Blue palettes.
        if (Services.Settings.get_default ().settings.get_boolean ("use-adwaita-colors")) {
            window.add_css_class ("adwaita-colors");

            if (Util.get_default ().is_dark_mode_active ()) {
                window.add_css_class ("theme-dark");
            }
        } else if (Util.get_default ().is_dark_mode_active ()) {
            window.add_css_class (appearance_mode == Appearance.DARK_BLUE ? "theme-dark-blue" : "theme-dark");
        }
    }

    // The window the user is in: a view opened in its own window shows its own toasts.
    private Gtk.Window toast_window () {
        Gtk.Window? view_window = Planify.instance.get_active_view_window ();
        return view_window ?? this;
    }

    private void add_toast (Adw.Toast toast) {
        var view_window = Planify.instance.get_active_view_window ();
        if (view_window != null) {
            view_window.add_toast (toast);
        } else {
            toast_overlay.add_toast (toast);
        }
    }

    public void show_task_completed_toast (string project_id) {
        var project = Services.Store.instance ().get_project (project_id);

        if (project == null) {
            return;
        }

        var toast = new Adw.Toast (_("Task completed"));
        toast.button_label = _("View");
        toast.timeout = 3;

        toast.button_clicked.connect (() => {
            project.show_completed = true;
            project.update_local ();
        });

        add_toast (toast);
    }

    public void about_dialog () {
        Adw.AboutDialog dialog;

        if (Build.PROFILE == "development") {
            dialog = new Adw.AboutDialog () {
                version = Build.DISPLAY_VERSION
            };
        } else {
            dialog = new Adw.AboutDialog.from_appdata (
                "/io/github/alainm23/planify/" + Build.APPLICATION_ID + ".metainfo.xml.in.in", Build.VERSION
            );
        }

        dialog.application_icon = Build.APPLICATION_ID;
        dialog.application_name = "Planify";
        dialog.developer_name = "Alain";
        dialog.designers = { "Alain" };
        dialog.developers = { "Alain" };
        dialog.comments = _("Forget about forgetting things");
        dialog.copyright = "© Alain and the Planify contributors";
        dialog.license_type = Gtk.License.GPL_3_0;
        // TRANSLATORS: Credits for the translators of your language, shown in About Planify. Put one person per line, as "Name" or "Name <email or website>". Keep everyone who translated before you, and use real names or usernames, as each person prefers.
        dialog.translator_credits = _("translator-credits");
        dialog.website = "https://useplanify.com/";
        dialog.issue_url = "https://github.com/alainm23/planify/issues";
        dialog.add_link (_("Source Code"), "https://github.com/alainm23/planify");
        dialog.add_link (_("Help Translate"), Constants.WEBLATE_URL);
        dialog.add_link (_("Contributors"), "https://github.com/alainm23/planify/graphs/contributors");
        dialog.add_link (_("Support Planify"), Constants.DONATE_URL);
        dialog.debug_info = get_debug_info ();
        dialog.debug_info_filename = "planify-debug-info.txt";

        dialog.present (Planify._instance.main_window);
    }

    private string get_debug_info () {
        return "Planify %s (%s)\n".printf (Build.DISPLAY_VERSION, Build.PROFILE) +
               "GTK %u.%u.%u\n".printf (Gtk.get_major_version (), Gtk.get_minor_version (), Gtk.get_micro_version ()) +
               "libadwaita %u.%u.%u\n".printf (Adw.get_major_version (), Adw.get_minor_version (), Adw.get_micro_version ()) +
               "GLib %u.%u.%u\n".printf (GLib.Version.major, GLib.Version.minor, GLib.Version.micro) +
               "Desktop: %s\n".printf (GLib.Environment.get_variable ("XDG_CURRENT_DESKTOP") ?? "unknown") +
               "Session: %s\n".printf (GLib.Environment.get_variable ("XDG_SESSION_TYPE") ?? "unknown") +
               "Language: %s\n".printf (GLib.Environment.get_variable ("LANG") ?? "unknown");
    }

    private Gtk.Widget build_error_db_page () {
        var headerbar = new Adw.HeaderBar ();

        var status_page = new Adw.StatusPage ();
        status_page.icon_name = "process-error-symbolic";
        status_page.title = _("Database Integrity Check Failed");
        status_page.description = _("We've detected issues with the database structure that may prevent the application from functioning properly. This may be due to missing tables or columns, likely caused by data corruption or an incomplete update.\n\nThe database will now be reset to restore normal functionality, and any existing data will be removed.\n\nAfter the reset, you’ll be able to restore any backup you’ve created previously. Thank you for your patience");

        var reset_button = new Gtk.Button.with_label (_("Reset Database")) {
            halign = CENTER
        };
        reset_button.add_css_class ("destructive-action");
        reset_button.add_css_class ("pill");

        var box = new Gtk.Box (VERTICAL, 12) {
            valign = CENTER,
            margin_bottom = 32
        };
        box.append (status_page);
        box.append (reset_button);

        var toolbar_view = new Adw.ToolbarView () {
            content = box
        };
        toolbar_view.add_top_bar (headerbar);

        reset_button.clicked.connect (() => {
            Services.Database.get_default ().clear_database ();
            Services.Settings.get_default ().reset_settings ();

            Timeout.add (250, () => {
                init_backend ();
                return GLib.Source.REMOVE;
            });
        });

        return toolbar_view;
    }

    // Minimum time between syncs started by a network change while the network stayed
    // available, only to send changes kept offline.
    private const int64 NETWORK_RETRY_MIN_SECONDS = 60;
    private int64 last_offline_retry = 0;

    private void setup_network_monitor () {
        uint network_timeout_id = 0;
        var network_monitor = GLib.NetworkMonitor.get_default ();
        bool was_available = network_monitor.get_network_available ();

        global_signals[network_monitor.network_changed.connect (() => {
            bool available = network_monitor.get_network_available ();

            Services.LogService.get_default ().debug ("NetworkMonitor", "network-changed — available: %s, connectivity: %s".printf (
                available.to_string (), network_monitor.connectivity.to_string ()
            ));

            bool real_reconnect = available && !was_available;
            bool retry_offline_changes = false;
            if (available && was_available) {
                int64 since_last = (GLib.get_monotonic_time () - last_offline_retry) / TimeSpan.SECOND;
                retry_offline_changes = since_last >= NETWORK_RETRY_MIN_SECONDS &&
                                        Services.Database.get_default ().get_all_queue ().size > 0;
            }

            bool reconnected = real_reconnect || retry_offline_changes;
            bool still_offline = !available && !was_available;
            was_available = available;

            if (retry_offline_changes && _did_startup_sync) {
                last_offline_retry = GLib.get_monotonic_time ();
            }

            if (_did_startup_sync == false) {
                Services.LogService.get_default ().debug ("NetworkMonitor", "Ignoring early network change (startup sync not done yet)");
                return;
            }

            // Nothing changed for us: still online, or still offline.
            if ((available && !reconnected) || still_offline) {
                return;
            }

            Services.LogService.get_default ().info ("NetworkMonitor", "Network changed — available: %s".printf (available.to_string ()));

            if (!available) {
                Services.LogService.get_default ().info ("NetworkMonitor", "Network unavailable, skipping sync");
                if (network_timeout_id != 0) {
                    GLib.Source.remove (network_timeout_id);
                    network_timeout_id = 0;
                }
                return;
            }

            if (network_timeout_id != 0) {
                GLib.Source.remove (network_timeout_id);
            }

            network_timeout_id = Timeout.add_seconds (3, () => {
                network_timeout_id = 0;
                Services.LogService.get_default ().info ("NetworkMonitor", "Network stable, triggering sync for all sources");
                foreach (Objects.Source source in Services.Store.instance ().sources) {
                    Services.LogService.get_default ().debug ("NetworkMonitor", "Triggering sync for source: %s".printf (source.display_name));
                    source.run_server ();
                }
                return GLib.Source.REMOVE;
            });
        })] = (GLib.Object) network_monitor;
    }

    // A page remains referenced by Adw.ViewStack until its page-change animation
    // finishes, even when transitions are disabled. Queue cleanup outside that
    // notification: rapid navigation can emit it while the next page is being set.
    private void cleanup_unused_views () {
        // Keep the cache in visit order, including when an existing page is reused
        // or navigation happens again before the pending cleanup runs.
        for (int i = 0; i < view_cache.size; i++) {
            var item = view_cache[i];
            if (item.view == views_stack.visible_child) {
                view_cache.remove_at (i);
                view_cache.add (item);
                break;
            }
        }

        if (cleaning_up_window || view_cleanup_idle_id != 0) {
            return;
        }

        view_cleanup_idle_id = Idle.add (() => {
            view_cleanup_idle_id = 0;
            if (views_stack.transition_running) {
                return Source.REMOVE;
            }

            var to_remove = new Gee.ArrayList<ViewCacheItem> ();
            for (int i = 0; i < view_cache.size; i++) {
                var item = view_cache[i];
                if (item.view != views_stack.visible_child &&
                    (item.invalidated || i < view_cache.size - 2)) {
                    to_remove.add (item);
                }
            }

            foreach (var item in to_remove) {
                view_cache.remove (item);
                cleanup_view (item.view);
                views_stack.remove (item.view);
            }
            return Source.REMOVE;
        });
    }

    private void cleanup_view (Gtk.Widget view) {
        if (view is Views.Project) {
            ((Views.Project) view).clean_up ();
        } else if (view is Views.Today) {
            ((Views.Today) view).clean_up ();
        } else if (view is Views.Scheduled.Scheduled) {
            ((Views.Scheduled.Scheduled) view).clean_up ();
        } else if (view is Views.Filter) {
            ((Views.Filter) view).clean_up ();
        } else if (view is Views.Label) {
            ((Views.Label) view).clean_up ();
        } else if (view is Views.Labels) {
            ((Views.Labels) view).clean_up ();
        }
    }

    private void add_view_to_cache (string view_id, Gtk.Widget view) {
        view_cache.add (new ViewCacheItem (view_id, view));
    }

    private class ViewCacheItem {
        public string view_id;
        public Gtk.Widget view;
        public bool invalidated = false;

        public ViewCacheItem (string id, Gtk.Widget widget) {
            view_id = id;
            view = widget;
        }
    }
}
