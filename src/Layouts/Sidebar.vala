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

public class Layouts.Sidebar : Adw.Bin {
    private Gtk.Revealer filters_revealer;
    private Gtk.ListBox sources_listbox;
    private Widgets.NewVersionPopup update_notification;
    private Gtk.Revealer update_notification_revealer;
    private Gtk.Popover context_menu;
    private Gtk.Stack view_stack;
    private Layouts.SidebarMini? mini_view = null;
    private bool initialized = false;
    private bool mini = false;

    private Layouts.HeaderItem favorites_header;
    public Gee.HashMap<string, Layouts.ProjectRow> favorites_hashmap = new Gee.HashMap<string, Layouts.ProjectRow> ();
    public Gee.HashMap<string, Layouts.SidebarSourceRow> sources_hashmap = new Gee.HashMap<string, Layouts.SidebarSourceRow> ();
    
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    construct {
        filters_revealer = new Gtk.Revealer () {
            hexpand = true,
            vexpand = true,
            transition_type = Gtk.RevealerTransitionType.CROSSFADE
        };

        favorites_header = new Layouts.HeaderItem (_("Favorites")) {
            margin_top = 6,
            placeholder_message = _("No favorites available. Create one by clicking on the '+' button")
        };

        sources_listbox = new Gtk.ListBox () {
            hexpand = true,
            valign = Gtk.Align.START,
            css_classes = { "listbox-background" }
        };

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 12,
            margin_top = 6,
            valign = START
        };

        content_box.append (filters_revealer);
        content_box.append (favorites_header);
        content_box.append (sources_listbox);

        var scrolled_window = new Widgets.ScrolledWindow (content_box);

        view_stack = new Gtk.Stack () {
            transition_type = Gtk.StackTransitionType.CROSSFADE,
            hhomogeneous = false
        };
        view_stack.add_named (scrolled_window, "full");

        update_notification = new Widgets.NewVersionPopup ();

        update_notification_revealer = new Gtk.Revealer () {
            child = update_notification,
            valign = END,
            transition_type = SLIDE_UP 
        };

        var overlay = new Gtk.Overlay () {
            child = view_stack
        };
        overlay.add_overlay (update_notification_revealer);

        child = overlay;
        update_filter_view ();
        create_context_menu ();

        var right_click = new Gtk.GestureClick () {
            button = Gdk.BUTTON_SECONDARY
        };
        add_controller (right_click);
        right_click.pressed.connect (on_right_click);

        update_notification.dismissed.connect (() => {
            update_notification_revealer.reveal_child = false;
            
            string? current_version = update_notification.version;
            if (current_version != null) {
                Services.Settings.get_default ().settings.set_string ("dismissed-update-version", current_version.replace ("v", ""));
            }
        });

        sources_listbox.set_sort_func ((child1, child2) => {
            int item1 = ((Layouts.SidebarSourceRow) child1).source.child_order;
            int item2 = ((Layouts.SidebarSourceRow) child2).source.child_order;
            return item1 - item2;
        });

        signal_map[Services.Settings.get_default ().settings.changed["views-order-visible"].connect (() => {
            if (filters_revealer.child is Gtk.FlowBox) {
                ((Gtk.FlowBox) filters_revealer.child).invalidate_sort ();
                ((Gtk.FlowBox) filters_revealer.child).invalidate_filter ();
            } else if (filters_revealer.child is Gtk.ListBox) {
                ((Gtk.ListBox) filters_revealer.child).invalidate_sort ();
                ((Gtk.ListBox) filters_revealer.child).invalidate_filter ();
            }

            if (mini_view != null) {
                mini_view.filters.invalidate_sort ();
                mini_view.filters.invalidate_filter ();
            }
        })] = Services.Settings.get_default ().settings;

        signal_map[Services.EventBus.get_default ().update_sources_position.connect (() => {
            sources_listbox.invalidate_sort ();
        })] = Services.EventBus.get_default ();

        signal_map[Services.Settings.get_default ().settings.changed["filters-list-view"].connect (update_filter_view)] = Services.Settings.get_default ().settings;
    }
    
    private void create_context_menu () {
        var add_project_item = new Widgets.ContextMenu.MenuItem (_("New Project"), "plus-large-symbolic");
        var add_source_item = new Widgets.ContextMenu.MenuItem (_("Add Account"), "cloud-outline-thick-symbolic");
        var customize_item = new Widgets.ContextMenu.MenuItem (_("Customize Sidebar"), "dock-left-symbolic");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (add_project_item);
        menu_box.append (add_source_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (customize_item);
        
        context_menu = new Gtk.Popover () {
            has_arrow = false,
            child = menu_box,
            position = Gtk.PositionType.BOTTOM,
            width_request = 250
        };

        add_project_item.clicked.connect (() => {
            var default_source = Services.Store.instance ().get_default_source ();
            var source_id = default_source != null ? default_source.id : SourceType.LOCAL.to_string ();
            var dialog = new Dialogs.Project.new (source_id, true);
            dialog.present (Planify._instance.main_window);

            context_menu.popdown ();
        });
        
        add_source_item.clicked.connect (() => {
            var preferences_dialog = new Dialogs.Preferences.PreferencesWindow ();
            preferences_dialog.show_page ("accounts");
            preferences_dialog.present (Planify._instance.main_window);
        });
        
        customize_item.clicked.connect (() => {
            var preferences_dialog = new Dialogs.Preferences.PreferencesWindow ();
            preferences_dialog.show_page ("sidebar-page");
            preferences_dialog.present (Planify._instance.main_window);
        });
    }
    
    private void on_right_click (int n_press, double x, double y) {
        Gdk.Rectangle rect = { (int) x, (int) y, 250, 1 };
        
        context_menu.set_parent (this);
        context_menu.set_pointing_to (rect);
        context_menu.popup ();
    }

    public void select_project (Objects.Project project) {
        Services.EventBus.get_default ().pane_selected (PaneType.PROJECT, project.id);
    }

    private async void check_for_updates () {
        try {
            Objects.Release? latest_release = yield Services.Api.get_default ().get_latest_release ();
            
            if (latest_release != null && Util.compare_versions (latest_release.version, Build.VERSION) > 0) {
                string dismissed_version = Services.Settings.get_default ().settings.get_string ("dismissed-update-version");
                
                if (dismissed_version != latest_release.version) {
                    update_notification.version = latest_release.version;
                    
                    string? release_message = latest_release.get_release_message ();
                    if (release_message != null) {
                        update_notification.description = release_message;
                    }
                    
                    update_notification_revealer.reveal_child = true;
                    
                    Timeout.add (update_notification_revealer.transition_duration, () => {
                        update_notification.show_with_animation ();
                        return Source.REMOVE;
                    });
                }
            }
        } catch (Error e) {
            warning ("Error fetching latest release: %s", e.message);
        }
    }

    public void init () {
        signal_map[Services.Store.instance ().source_added.connect (add_source_row)] = Services.Store.instance ();

        signal_map[Services.Store.instance ().source_deleted.connect ((source) => {
            if (sources_hashmap.has_key (source.id)) {
                sources_hashmap.get (source.id).hide_destroy ();
            }
        })] = Services.Store.instance ();

        signal_map[Services.EventBus.get_default ().favorite_toggled.connect ((project) => {
            if (favorites_hashmap.has_key (project.id)) {
                favorites_hashmap[project.id].hide_destroy ();
                favorites_hashmap.unset (project.id);
            } else {
                add_row_favorite (project);
            }

            favorites_header.reveal = favorites_hashmap.size > 0;
        })] = Services.EventBus.get_default ();

        signal_map[Services.Store.instance ().project_added.connect ((project) => {
            add_row_favorite (project);
        })] = Services.Store.instance ();

        add_all_favorites ();

        foreach (Objects.Source source in Services.Store.instance ().sources) {
            add_source_row (source);
        }

        check_for_updates.begin ();

        // init () runs inside Database.opened, before is_opened is set. Rows built
        // now would miss their badge count, so build the mini view afterwards.
        Idle.add (() => {
            initialized = true;
            update_mini_view ();
            return GLib.Source.REMOVE;
        });
    }

    public void set_mini (bool value) {
        mini = value;
        update_mini_view ();
    }

    private void update_mini_view () {
        if (!mini) {
            view_stack.visible_child_name = "full";
            return;
        }

        // The mini view needs the store, so it is built after init ()
        if (initialized && mini_view == null) {
            mini_view = new Layouts.SidebarMini ((Gtk.ListBox) build_filters_listbox (true));
            view_stack.add_named (mini_view, "mini");
        }

        if (mini_view != null) {
            view_stack.visible_child_name = "mini";
        }
    }

    private void add_source_row (Objects.Source source) {
        if (!sources_hashmap.has_key (source.id)) {
            sources_hashmap[source.id] = new Layouts.SidebarSourceRow (source);
            sources_listbox.append (sources_hashmap[source.id]);
        }
    }

    private void add_all_favorites () {
        foreach (Objects.Project project in Services.Store.instance ().projects) {
            add_row_favorite (project);
        }

        favorites_header.reveal = favorites_hashmap.size > 0;
    }

    private void add_row_favorite (Objects.Project project) {
        if (!project.is_favorite) {
            return;
        }

        if (favorites_hashmap.has_key (project.id)) {
            return;
        }

        favorites_hashmap[project.id] = new Layouts.ProjectRow (project, false, false);
        favorites_header.add_child (favorites_hashmap[project.id]);
    }

    private uint filter_view_timeout_id = 0;

    private void update_filter_view () {
        if (filter_view_timeout_id != 0) {
            GLib.Source.remove (filter_view_timeout_id);
        }
        filters_revealer.reveal_child = false;

        filter_view_timeout_id = Timeout.add (filters_revealer.transition_duration, () => {
            filter_view_timeout_id = 0;
            destroy_current_filter_view ();

            if (Services.Settings.get_default ().settings.get_boolean ("filters-list-view")) {
                filters_revealer.child = build_filters_listbox ();
            } else {
                filters_revealer.child = build_filters_flowbox ();
            }

            filters_revealer.reveal_child = true;
            return GLib.Source.REMOVE;
        });
    }

    private void destroy_current_filter_view () {
        if (filters_revealer.child is Gtk.FlowBox) {
            for (var row = filters_revealer.child.get_first_child (); row != null; row = row.get_next_sibling ()) {
                ((Layouts.FilterPaneChild) row).clean_up ();
            }
        } else if (filters_revealer.child is Gtk.ListBox) {
            Gtk.ListBox ? filters_listbox = (Gtk.ListBox) filters_revealer.child;
            if (filters_listbox != null) {
                foreach (Gtk.ListBoxRow row in Util.get_default ().get_children (filters_listbox)) {
                    ((Layouts.FilterPaneRow) row).clean_up ();
                }
            }
        }

        filters_revealer.child = null;
    }

    private Gtk.Widget build_filters_flowbox () {
        var flowbox = new Gtk.FlowBox () {
            homogeneous = true,
            row_spacing = 9,
            column_spacing = 9,
            margin_start = 3,
            margin_end = 3,
            margin_top = 3,
            margin_bottom = 3,
            min_children_per_line = 2,
            max_children_per_line = 2,
        };

        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Inbox.get_default ()));

        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Today.get_default ()) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Today"), "Ctrl+T")
        });

        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Scheduled.get_default ()) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Scheduled"), "Ctrl+U")
        });
        
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Labels.get_default ()) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Labels"), "Ctrl+L")
        });
        
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Pinboard.get_default ()) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Pinboard"), "Ctrl+P")
        });
        
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Completed.get_default ()));
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Tomorrow.get_default ()));
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Anytime.get_default ()));
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Repeating.get_default ()));
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.Unlabeled.get_default ()));
        flowbox.append (new Layouts.FilterPaneChild (Objects.Filters.AllItems.get_default ()));

        flowbox.child_activated.connect ((child) => {
            var filter = (Layouts.FilterPaneChild) child;
            Services.EventBus.get_default ().pane_selected (PaneType.FILTER, filter.filter_type.view_id);
        });

        flowbox.set_sort_func ((child1, child2) => {
            int item1 = ((Layouts.FilterPaneChild) child1).item_order ();
            int item2 = ((Layouts.FilterPaneChild) child2).item_order ();

            return item1 - item2;
        });

        flowbox.set_filter_func ((child) => {
            return ((Layouts.FilterPaneChild) child).active ();
        });

        return flowbox;
    }

    private Gtk.Widget build_filters_listbox (bool mini = false) {
        var listbox = new Gtk.ListBox () {
            margin_top = 3,
            margin_bottom = 3
        };
        listbox.add_css_class ("bg-transparent");
        listbox.add_css_class ("listbox-separator-3");

        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Inbox.get_default (), mini));

        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Today.get_default (), mini) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Today"), "Ctrl+T")
        });

        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Scheduled.get_default (), mini) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Scheduled"), "Ctrl+U")
        });
        
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Labels.get_default (), mini) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Labels"), "Ctrl+L")
        });
        
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Pinboard.get_default (), mini) {
            tooltip_markup = Util.get_default ().markup_accel_tooltip (_("Go to Pinboard"), "Ctrl+P")
        });
        
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Completed.get_default (), mini));
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Tomorrow.get_default (), mini));
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Anytime.get_default (), mini));
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Repeating.get_default (), mini));
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.Unlabeled.get_default (), mini));
        listbox.append (new Layouts.FilterPaneRow (Objects.Filters.AllItems.get_default (), mini));

        listbox.row_activated.connect ((row) => {
            var filter = (Layouts.FilterPaneRow) row;
            Services.EventBus.get_default ().pane_selected (PaneType.FILTER, filter.filter_type.view_id);
        });

        listbox.set_sort_func ((row1, row2) => {
            int item1 = ((Layouts.FilterPaneRow) row1).item_order ();
            int item2 = ((Layouts.FilterPaneRow) row2).item_order ();

            return item1 - item2;
        });

        listbox.set_filter_func ((row) => {
            return ((Layouts.FilterPaneRow) row).active ();
        });

        return listbox;
    }
    public void clean_up () {
        sources_listbox.set_sort_func (null);
        if (filter_view_timeout_id != 0) {
            GLib.Source.remove (filter_view_timeout_id);
            filter_view_timeout_id = 0;
        }
        destroy_current_filter_view ();
        foreach (var row in favorites_hashmap.values) {
            row.clean_up ();
        }
        favorites_hashmap.clear ();
        foreach (var row in sources_hashmap.values) {
            row.clean_up ();
        }
        sources_hashmap.clear ();
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }
        signal_map.clear ();
    }

}
