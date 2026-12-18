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

public class Services.EventBus : Object {
    private static EventBus ? _instance;
    public static EventBus get_default () {
        if (_instance == null) {
            _instance = new EventBus ();
        }

        return _instance;
    }

    // Shortcuts
    public signal void disconnect_typing_accel ();
    public signal void connect_typing_accel ();
    public signal void disconnect_all_accels ();
    public signal void connect_all_accels ();
    public signal void escape_pressed ();

    // General
    public signal void theme_changed ();
    public signal void delete_row_project (Objects.Project project);
    public signal void pane_selected (PaneType panel_type, string id);
    public signal void item_selected (string ? id);
    public signal void task_selected (string ? uid);
    public signal void avatar_downloaded ();
    public signal void magic_button_activated (bool activated);
    public signal void project_picker_changed (string id);
    public signal void section_picker_changed (string id);
    public signal void project_parent_changed (Objects.Project project, string old_parent_id, bool collapsed = false);
    public signal void update_inserted_project_map (Gtk.Widget row, string old_parent_id);
    public signal void checked_toggled (Objects.Item item, bool old_checked);
    public signal void favorite_toggled (Objects.Project project);
    public signal void item_moved (Objects.Item item, string old_project_id, string old_section_id, string old_parent_id = "");
    public signal void update_inserted_item_map (Gtk.Widget row, string old_section_id, string old_parent_id);
    public signal void update_section_sort_func (string project_id, string section_id, bool active);
    public signal void item_reordered (Gtk.Widget row, Objects.Item item);
    public signal void day_changed ();
    public signal void section_sort_order_changed (string project_id);
    public signal void drag_n_drop_active (string project_id, bool active);
    public signal void expand_all (string project_id, bool active);
    public signal void projects_drag_begin (string source_id);
    public signal void projects_drag_end (string source_id);
    public signal void drag_items_end (string project_id);
    public signal void update_sources_position ();

    // OAuth
    public signal void oauth_callback (string uri);

    // Read on first use rather than at construction, so code that only connects to the bus
    // (Store, and core tests run without the app's GSettings schema) doesn't need the schema.
    private bool? _mobile_mode = null;
    public bool mobile_mode {
        set {
            _mobile_mode = value;
            mobile_mode_change ();
        }

        get {
            if (_mobile_mode == null) {
                _mobile_mode = Services.Settings.get_default ().settings.get_boolean ("mobile-mode");
            }

            return _mobile_mode;
        }
    }

    public signal void mobile_mode_change ();

    // Notifications
    public signal void send_toast (Adw.Toast toast);

    private Adw.Toast? undo_toast = null;

    public void register_undo_toast (Adw.Toast toast) {
        undo_toast = toast;

        toast.dismissed.connect ((sender) => {
            if (undo_toast == sender) {
                undo_toast = null;
            }
        });
    }

    public bool undo_last () {
        var toast = undo_toast;
        if (toast == null) {
            return false;
        }

        undo_toast = null;
        GLib.Signal.emit_by_name (toast, "button-clicked");
        toast.dismiss ();
        return true;
    }

    public signal void send_error_toast (int error_code, string error_message);
    public signal void send_conflict_toast (Objects.Source source);
    public signal void send_task_completed_toast (string project_id);

    // Multi Select
    public bool multi_select_enabled = false;
    public signal void show_multi_select (bool enabled);
    public signal void select_item (Gtk.Widget itemrow);
    public signal void select_range (Gtk.Widget itemrow);
    public signal void unselect_item (Gtk.Widget itemrow);
    public signal void unselect_all ();

    public weak Gtk.Window? multi_select_window = null;

    public void begin_multi_select_from (Gtk.Widget widget) {
        multi_select_window = widget.get_root () as Gtk.Window;
    }

    public bool is_multi_select_target (Gtk.Widget widget) {
        return multi_select_window == null || widget.get_root () == multi_select_window;
    }

    public bool multi_select_active_in (Gtk.Widget widget) {
        return multi_select_enabled && is_multi_select_target (widget);
    }

    public bool multi_select_active_elsewhere (Gtk.Widget widget) {
        return multi_select_enabled && !is_multi_select_target (widget);
    }

    // Magic Button
    public signal void magic_button_visible (bool active);

    // Navigate
    public signal void open_item (Objects.Item item);
    public signal void push_item (Objects.Item item);
    public signal void close_item ();

    // Item Edit Backdrop
    public signal void close_item_edit ();
    public signal void dim_content (bool active, string focused_item_id = "");    
    public bool item_edit_active = false;

    // The window of the task being edited; only that window dims, so a view opened in its
    // own window doesn't grey out the main window (and the other way round).
    public weak Gtk.Window? dim_window = null;

    public bool is_dim_target (Gtk.Widget widget) {
        Gtk.Window? root = widget.get_root () as Gtk.Window;
        return dim_window == null || root == dim_window;
    }

    public void focus_item (Gtk.Widget row, string item_id) {
        dim_window = row.get_root () as Gtk.Window;
        item_edit_active = true;
        dim_content (true, item_id);
    }

    // The window whose details sidebar open_item () and close_item () act on. Every window
    // has its own sidebar; null means the main window.
    public weak Gtk.Window? item_window = null;

    // The task row the details sidebar was opened from; weak, the row can go away meanwhile.
    private GLib.WeakRef item_opener = GLib.WeakRef (null);

    public void open_item_from (Gtk.Widget widget, Objects.Item item) {
        item_window = widget.get_root () as Gtk.Window;
        item_opener.set (widget);
        open_item (item);
    }

    // The row that opened the details sidebar, if it's still shown in @window.
    public Gtk.Widget? get_item_opener (Gtk.Window window) {
        var opener = item_opener.get () as Gtk.Widget;
        if (opener == null || opener.get_root () != window || !opener.get_mapped ()) {
            return null;
        }

        return opener;
    }

    public void close_item_from (Gtk.Widget widget) {
        item_window = widget.get_root () as Gtk.Window;
        close_item ();
    }

    public weak Gtk.Window? drag_window = null;

    public void drag_started_from (Gtk.Widget widget, string project_id) {
        drag_window = widget.get_root () as Gtk.Window;
        drag_n_drop_active (project_id, true);
    }

    public bool is_drag_target (Gtk.Widget widget) {
        return drag_window == null || widget.get_root () == drag_window;
    }

    public bool is_item_window (Gtk.Window window, bool is_main_window = false) {
        return item_window == null ? is_main_window : item_window == window;
    }

    public void unfocus_item () {
        item_edit_active = false;
        dim_content (false, "");
    }
}
