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
 *
 * Authored by: Alain M. <alainmh23@gmail.com>
 */

// A view (Today, Scheduled, Labels, one label, a filter or a project) opened in its own window.
public class ViewWindow : Adw.ApplicationWindow {
    public string view_id { get; construct; }

    private Gtk.Widget view;
    private Adw.ToastOverlay toast_overlay;
    private ulong theme_handler_id = 0;

    private Adw.OverlaySplitView split_view;
    private Layouts.ItemSidebarView item_sidebar_view;
    private ulong open_item_handler_id = 0;
    private ulong close_item_handler_id = 0;

    // Labels: the list of labels, and one label opened from it in the same window.
    private Gtk.Stack? labels_stack = null;
    private Views.Labels? labels_view = null;
    private Views.Label? label_view = null;
    private ulong label_deleted_handler_id = 0;

    private Views.Project? project_view = null;
    private Gee.HashMap<ulong, weak GLib.Object> project_handler_ids = new Gee.HashMap<ulong, weak GLib.Object> ();

    private static string project_title (Objects.Project project) {
        return project.is_inbox_project ? _("Inbox") : project.name;
    }

    public static bool supports_view (string view_id) {
        return view_id == Objects.Filters.Today.get_default ().view_id ||
               view_id == Objects.Filters.Scheduled.get_default ().view_id ||
               view_id == Objects.Filters.Labels.get_default ().view_id ||
               label_for_view (view_id) != null ||
               project_for_view (view_id) != null ||
               filter_for_view (view_id) != null;
    }

    // Projects (Inbox included) use their own view id, "project-<id>".
    private static Objects.Project? project_for_view (string view_id) {
        if (!view_id.has_prefix ("project-")) {
            return null;
        }

        foreach (Objects.Project project in Services.Store.instance ().projects) {
            if (project.view_id == view_id && !project.is_archived) {
                return project;
            }
        }

        return null;
    }

    private const string LABEL_VIEW_PREFIX = "label-";

    // One label in its own window.
    public static string label_view_id (Objects.Label label) {
        return LABEL_VIEW_PREFIX + label.id;
    }

    private static Objects.Label? label_for_view (string view_id) {
        if (!view_id.has_prefix (LABEL_VIEW_PREFIX)) {
            return null;
        }

        return Services.Store.instance ().get_label (view_id.substring (LABEL_VIEW_PREFIX.length));
    }

    /*
     * Dragging tasks, sections or projects between windows isn't supported: the drop handlers
     * act on the view the widget was dragged from. Drop handlers call this first and ignore
     * the drop when the dragged widget is in another window.
     */
    public static bool same_window (Gtk.Widget target, GLib.Value value) {
        if (!value.holds (typeof (Gtk.Widget))) {
            return true;
        }

        // A dragged row that is scrolled out of view has no root.
        var source = (Gtk.Widget) value.get_object ();
        return source == null || source.get_root () == null || source.get_root () == target.get_root ();
    }

    /*
     * Default Gtk.DropTarget accept check plus same_window (), so a drag from another window
     * isn't highlighted as a drop. Connect it with accept_same_window () or call it first in
     * an existing accept handler.
     */
    public static bool accepts_drop (Gtk.DropTarget drop_target, Gdk.Drop drop) {
        if ((drop.actions & drop_target.actions) == 0) {
            return false;
        }

        if (drop_target.formats != null && !drop_target.formats.match (drop.formats)) {
            return false;
        }

        if (drop.drag == null) {
            return true;
        }

        GLib.Value value = Value (typeof (Gtk.Widget));
        try {
            drop.drag.content.get_value (ref value);
        } catch (Error e) {
            return true;
        }

        return same_window (drop_target.widget, value);
    }

    public static void accept_same_window (Gtk.DropTarget drop_target) {
        drop_target.accept.connect (accepts_drop);
    }

    // Opening a label from the Labels window shows it there; elsewhere, in the main window.
    public static void open_label (Gtk.Widget from, string label_id) {
        var window = from.get_root () as ViewWindow;
        if (window != null && window.labels_stack != null) {
            window.show_label (label_id);
            return;
        }

        Services.EventBus.get_default ().pane_selected (PaneType.LABEL, label_id);
    }

    public void show_label (string label_id) {
        Objects.Label? label = Services.Store.instance ().get_label (label_id);
        if (label == null || labels_stack == null) {
            return;
        }

        if (label_view == null) {
            label_view = new Views.Label ();
            labels_stack.add_named (label_view, "label");
        }

        label_view.label = label;
        labels_stack.visible_child_name = "label";
        title = label.name;
    }

    public void show_labels () {
        if (labels_stack == null) {
            return;
        }

        labels_stack.visible_child_name = "labels";
        title = Objects.Filters.Labels.get_default ().name;
    }

    // The filters shown with Views.Filter, by their view id.
    private static Objects.BaseObject? filter_for_view (string view_id) {
        Objects.BaseObject[] filters = {
            Objects.Filters.Pinboard.get_default (),
            Objects.Filters.Completed.get_default (),
            Objects.Filters.Tomorrow.get_default (),
            Objects.Filters.Anytime.get_default (),
            Objects.Filters.InProgress.get_default (),
            Objects.Filters.Repeating.get_default (),
            Objects.Filters.Unlabeled.get_default (),
            Objects.Filters.AllItems.get_default ()
        };

        foreach (var filter in filters) {
            if (filter.view_id == view_id) {
                return filter;
            }
        }

        if (view_id.has_prefix ("priority-")) {
            return Objects.Filters.Priority.get_default (int.parse (view_id.substring ("priority-".length)));
        }

        return null;
    }

    public static ViewWindow? for_view (Gtk.Application application, string view_id) {
        if (!supports_view (view_id)) {
            return null;
        }

        return new ViewWindow (application, view_id);
    }

    private ViewWindow (Gtk.Application application, string view_id) {
        Object (
            application: application,
            icon_name: Build.APPLICATION_ID,
            view_id: view_id,
            title: view_title (view_id),
            default_width: 480,
            default_height: 720,
            width_request: 360,
            height_request: 360
        );
    }

    private static string view_title (string view_id) {
        if (view_id == Objects.Filters.Scheduled.get_default ().view_id) {
            return Objects.Filters.Scheduled.get_default ().name;
        }

        if (view_id == Objects.Filters.Labels.get_default ().view_id) {
            return Objects.Filters.Labels.get_default ().name;
        }

        Objects.Label? label = label_for_view (view_id);
        if (label != null) {
            return label.name;
        }

        Objects.Project? project = project_for_view (view_id);
        if (project != null) {
            return project_title (project);
        }

        Objects.BaseObject? filter = filter_for_view (view_id);
        if (filter is Objects.Filters.Priority) {
            // Priority filters don't set a name.
            return ((Objects.Filters.Priority) filter).title;
        } else if (filter != null) {
            return filter.name;
        }

        return Objects.Filters.Today.get_default ().name;
    }

    private Gtk.Widget build_view () {
        if (view_id == Objects.Filters.Scheduled.get_default ().view_id) {
            return new Views.Scheduled.Scheduled ();
        }

        if (view_id == Objects.Filters.Labels.get_default ().view_id) {
            labels_view = new Views.Labels ();
            labels_stack = new Gtk.Stack () {
                transition_type = Gtk.StackTransitionType.SLIDE_LEFT_RIGHT,
                hhomogeneous = false
            };
            labels_stack.add_named (labels_view, "labels");

            // The open label was deleted: back to the list instead of an empty view.
            label_deleted_handler_id = Services.Store.instance ().label_deleted.connect ((label) => {
                if (labels_stack.visible_child == label_view && label_view.label == label) {
                    show_labels ();
                }
            });

            return labels_stack;
        }

        Objects.Project? window_project = project_for_view (view_id);
        if (window_project != null) {
            project_view = new Views.Project (window_project);

            // Same name as in the view, and nothing left to show once it's gone.
            project_handler_ids[window_project.updated.connect (() => {
                title = project_title (window_project);
            })] = window_project;

            project_handler_ids[Services.Store.instance ().project_deleted.connect ((project) => {
                if (project == window_project) {
                    close ();
                }
            })] = Services.Store.instance ();

            project_handler_ids[Services.Store.instance ().project_archived.connect ((project) => {
                if (project == window_project) {
                    close ();
                }
            })] = Services.Store.instance ();

            return project_view;
        }

        Objects.Label? single_label = label_for_view (view_id);
        if (single_label != null) {
            label_view = new Views.Label () {
                show_back = false
            };
            label_view.label = single_label;

            // The label was deleted: nothing left to show.
            label_deleted_handler_id = Services.Store.instance ().label_deleted.connect ((label) => {
                if (label == label_view.label) {
                    close ();
                }
            });

            return label_view;
        }

        Objects.BaseObject? filter = filter_for_view (view_id);
        if (filter != null) {
            return new Views.Filter (filter);
        }

        return new Views.Today ();
    }

    private void prepare_new_item (string content = "") {
        if (labels_stack != null) {
            if (labels_stack.visible_child == label_view) {
                label_view.prepare_new_item (content);
            } else {
                labels_view.prepare_new_item (content);
            }
        } else if (label_view != null) {
            label_view.prepare_new_item (content);
        } else if (project_view != null) {
            project_view.prepare_new_item (content);
        } else if (view is Views.Today) {
            ((Views.Today) view).prepare_new_item (content);
        } else if (view is Views.Scheduled.Scheduled) {
            ((Views.Scheduled.Scheduled) view).prepare_new_item (content);
        } else if (view is Views.Filter) {
            ((Views.Filter) view).prepare_new_item (content);
        }
    }

    private void clean_up_view () {
        if (label_deleted_handler_id != 0) {
            Services.Store.instance ().disconnect (label_deleted_handler_id);
            label_deleted_handler_id = 0;
        }

        if (labels_stack != null) {
            labels_view.clean_up ();
            if (label_view != null) {
                label_view.clean_up ();
            }
        } else if (label_view != null) {
            label_view.clean_up ();
        } else if (project_view != null) {
            foreach (var entry in project_handler_ids.entries) {
                if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                    entry.value.disconnect (entry.key);
                }
            }
            project_handler_ids.clear ();

            project_view.clean_up ();
        } else if (view is Views.Today) {
            ((Views.Today) view).clean_up ();
        } else if (view is Views.Scheduled.Scheduled) {
            ((Views.Scheduled.Scheduled) view).clean_up ();
        } else if (view is Views.Filter) {
            ((Views.Filter) view).clean_up ();
        }
    }

    ~ViewWindow () {
        debug ("Destroying - ViewWindow\n");
    }

    construct {
        if (Build.PROFILE == "development") {
            add_css_class ("devel");
        }

        view = build_view ();

        item_sidebar_view = new Layouts.ItemSidebarView ();

        split_view = new Adw.OverlaySplitView () {
            sidebar_position = Gtk.PackType.END,
            collapsed = true,
            max_sidebar_width = 360,
            min_sidebar_width = 360,
            content = view,
            sidebar = item_sidebar_view,
            show_sidebar = false
        };

        split_view.notify["show-sidebar"].connect (() => {
            if (!split_view.show_sidebar) {
                item_sidebar_view.clean_up ();

                var opener = Services.EventBus.get_default ().get_item_opener (this);
                if (opener != null) {
                    opener.grab_focus ();
                }
            }
        });

        open_item_handler_id = Services.EventBus.get_default ().open_item.connect ((item) => {
            if (!Services.EventBus.get_default ().is_item_window (this)) {
                return;
            }

            split_view.show_sidebar = true;
            item_sidebar_view.present_item (item);
        });

        close_item_handler_id = Services.EventBus.get_default ().close_item.connect (() => {
            if (Services.EventBus.get_default ().is_item_window (this)) {
                split_view.show_sidebar = false;
            }
        });

        toast_overlay = new Adw.ToastOverlay () {
            child = split_view
        };

        content = toast_overlay;

        // The app's shortcuts ("a", Ctrl+V) run "win." actions, which only the main window had.
        var actions = new SimpleActionGroup ();

        var add_task = new SimpleAction (Services.ActionManager.ACTION_ADD_TASK, null);
        add_task.activate.connect (() => {
            prepare_new_item ();
        });
        actions.add_action (add_task);

        var add_task_paste = new SimpleAction (Services.ActionManager.ACTION_ADD_TASK_PASTE, null);
        add_task_paste.activate.connect (() => {
            Gdk.Clipboard clipboard = get_clipboard ();
            clipboard.read_text_async.begin (null, (obj, res) => {
                try {
                    prepare_new_item (clipboard.read_text_async.end (res) ?? "");
                } catch (GLib.Error e) {
                    debug (e.message);
                }
            });
        });
        actions.add_action (add_task_paste);

        if (project_view != null) {
            var new_section = new SimpleAction (Services.ActionManager.ACTION_NEW_SECTION, null);
            new_section.activate.connect (() => {
                project_view.prepare_new_section ();
            });
            actions.add_action (new_section);
        }

        var close_window = new SimpleAction (Services.ActionManager.ACTION_QUIT_W, null);
        close_window.activate.connect (() => {
            close ();
        });
        actions.add_action (close_window);

        var quit = new SimpleAction (Services.ActionManager.ACTION_QUIT_Q, null);
        quit.activate.connect (() => {
            var main_window = Planify.instance.main_window;
            if (main_window != null) {
                main_window.activate_action_variant (
                    Services.ActionManager.ACTION_PREFIX + Services.ActionManager.ACTION_QUIT_Q, null
                );
            }
        });
        actions.add_action (quit);

        insert_action_group ("win", actions);

        ((Gtk.Widget) this).add_controller (MainWindow.create_undo_shortcut ());

        var key_controller = new Gtk.EventControllerKey ();
        ((Gtk.Widget) this).add_controller (key_controller);
        key_controller.key_pressed.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Escape && Services.EventBus.get_default ().item_edit_active) {
                Services.EventBus.get_default ().unfocus_item ();
                return true;
            }

            if (keyval == Gdk.Key.Escape && Services.EventBus.get_default ().multi_select_active_in (this)) {
                Services.EventBus.get_default ().multi_select_enabled = false;
                Services.EventBus.get_default ().show_multi_select (false);
                Services.EventBus.get_default ().unselect_all ();
                return true;
            }

            if (keyval == Gdk.Key.Escape && split_view.show_sidebar) {
                split_view.show_sidebar = false;
                return true;
            }

            return false;
        });

        var click_gesture = new Gtk.GestureClick ();
        toast_overlay.add_controller (click_gesture);
        click_gesture.pressed.connect ((n_press, x, y) => {
            if (!Services.EventBus.get_default ().item_edit_active) {
                return;
            }

            for (var widget = toast_overlay.pick (x, y, Gtk.PickFlags.DEFAULT); widget != null; widget = widget.get_parent ()) {
                if (widget.has_css_class ("task-editing")) {
                    return;
                }
            }

            Services.EventBus.get_default ().unfocus_item ();
        });

        MainWindow.apply_theme_classes (this);
        theme_handler_id = Services.EventBus.get_default ().theme_changed.connect (() => {
            MainWindow.apply_theme_classes (this);
        });
    }

    public void add_toast (Adw.Toast toast) {
        toast_overlay.add_toast (toast);
    }

    public void clean_up () {
        if (Services.EventBus.get_default ().item_edit_active && Services.EventBus.get_default ().dim_window == this) {
            Services.EventBus.get_default ().unfocus_item ();
        }

        if (Services.EventBus.get_default ().multi_select_enabled && Services.EventBus.get_default ().multi_select_window == this) {
            Services.EventBus.get_default ().multi_select_enabled = false;
            Services.EventBus.get_default ().show_multi_select (false);
            Services.EventBus.get_default ().unselect_all ();
        }

        if (theme_handler_id != 0) {
            Services.EventBus.get_default ().disconnect (theme_handler_id);
            theme_handler_id = 0;
        }

        insert_action_group ("win", null);

        if (open_item_handler_id != 0) {
            Services.EventBus.get_default ().disconnect (open_item_handler_id);
            open_item_handler_id = 0;
        }

        if (close_item_handler_id != 0) {
            Services.EventBus.get_default ().disconnect (close_item_handler_id);
            close_item_handler_id = 0;
        }

        if (Services.EventBus.get_default ().item_window == this) {
            Services.EventBus.get_default ().item_window = null;
        }

        item_sidebar_view.clean_up ();
        clean_up_view ();
    }
}
