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

// A view (for now, Today) opened in its own window.
public class ViewWindow : Adw.ApplicationWindow {
    public string view_id { get; construct; }

    private Views.Today today_view;
    private Adw.ToastOverlay toast_overlay;
    private ulong theme_handler_id = 0;

    public static bool supports_view (string view_id) {
        return view_id == Objects.Filters.Today.get_default ().view_id;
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
            title: Objects.Filters.Today.get_default ().name,
            default_width: 480,
            default_height: 720,
            width_request: 360,
            height_request: 360
        );
    }

    ~ViewWindow () {
        debug ("Destroying - ViewWindow\n");
    }

    construct {
        if (Build.PROFILE == "development") {
            add_css_class ("devel");
        }

        today_view = new Views.Today ();

        toast_overlay = new Adw.ToastOverlay () {
            child = today_view
        };

        content = toast_overlay;

        // The app's shortcuts ("a", Ctrl+V) run "win." actions, which only the main window had.
        var actions = new SimpleActionGroup ();

        var add_task = new SimpleAction (Services.ActionManager.ACTION_ADD_TASK, null);
        add_task.activate.connect (() => {
            today_view.prepare_new_item ();
        });
        actions.add_action (add_task);

        var add_task_paste = new SimpleAction (Services.ActionManager.ACTION_ADD_TASK_PASTE, null);
        add_task_paste.activate.connect (() => {
            Gdk.Clipboard clipboard = get_clipboard ();
            clipboard.read_text_async.begin (null, (obj, res) => {
                try {
                    today_view.prepare_new_item (clipboard.read_text_async.end (res) ?? "");
                } catch (GLib.Error e) {
                    debug (e.message);
                }
            });
        });
        actions.add_action (add_task_paste);

        insert_action_group ("win", actions);

        // Same as the main window: Escape or a click outside the task ends "attention at one".
        var key_controller = new Gtk.EventControllerKey ();
        ((Gtk.Widget) this).add_controller (key_controller);
        key_controller.key_pressed.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.Escape && Services.EventBus.get_default ().item_edit_active) {
                Services.EventBus.get_default ().unfocus_item ();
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

        if (theme_handler_id != 0) {
            Services.EventBus.get_default ().disconnect (theme_handler_id);
            theme_handler_id = 0;
        }

        insert_action_group ("win", null);

        today_view.clean_up ();
    }
}
