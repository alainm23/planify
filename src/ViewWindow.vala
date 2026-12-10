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

        MainWindow.apply_theme_classes (this);
        theme_handler_id = Services.EventBus.get_default ().theme_changed.connect (() => {
            MainWindow.apply_theme_classes (this);
        });
    }

    public void add_toast (Adw.Toast toast) {
        toast_overlay.add_toast (toast);
    }

    public void clean_up () {
        if (theme_handler_id != 0) {
            Services.EventBus.get_default ().disconnect (theme_handler_id);
            theme_handler_id = 0;
        }

        today_view.clean_up ();
    }
}
