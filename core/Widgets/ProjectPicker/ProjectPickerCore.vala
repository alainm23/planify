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

public class Widgets.ProjectPickerCore : Adw.Bin {
    public Objects.Source ? source { get; construct; }
    public bool multiselect { get; construct; default = false; }

    private const int MAX_DEPTH = 10;
    private int next_position = 0;

    private Gtk.ListBox listbox;
    private Gtk.Revealer search_entry_revealer;
    private Objects.Project _selected_project;
    private Gee.ArrayList<string> _selected_ids = new Gee.ArrayList<string> ();

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public signal void selected (Objects.Project project);
    public signal void multiselect_changed (Gee.ArrayList<string> ids);
    public signal void close ();

    public ProjectPickerCore (Objects.Source ? source = null) {
        Object (
            source: source,
            multiselect: false
        );
    }

    public ProjectPickerCore.with_multiselect (Objects.Source ? source = null) {
        Object (
            source: source,
            multiselect: true
        );
    }

    ~ProjectPickerCore () {
        debug ("Destroying - Widgets.ProjectPicker.ProjectPickerPopover\n");
    }

    construct {
        var search_entry = new Gtk.SearchEntry () {
            placeholder_text = _("Type a search"),
            margin_start = 12,
            margin_end = 12
        };

        search_entry_revealer = new Gtk.Revealer () {
            child = search_entry,
            reveal_child = true
        };

        listbox = new Gtk.ListBox () {
            hexpand = true,
            valign = Gtk.Align.START,
            css_classes = { "listbox-background" },
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 12,
            margin_top = 6,
            selection_mode = multiselect ? Gtk.SelectionMode.NONE : Gtk.SelectionMode.SINGLE
        };

        listbox.set_sort_func (sort_source_function);

        if (source == null) {
            listbox.set_header_func (header_project_function);
        }

        listbox.set_filter_func ((row) => {
            var project = ((Widgets.ProjectPicker.ProjectPickerRow) row).project;
            return search_entry.text.down () in project.name.down ();
        });
        
        var scrolled_window = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            hexpand = true,
            vexpand = true,
            child = listbox
        };

        var toolbar_view = new Adw.ToolbarView ();
        toolbar_view.add_top_bar (search_entry_revealer);
        toolbar_view.content = scrolled_window;

        child = toolbar_view;
        add_projects ();

        signal_map[search_entry.search_changed.connect (() => {
            scrolled_window.vadjustment.value = 0;
            listbox.invalidate_filter ();
        })] = search_entry;

        if (!multiselect) {
            signal_map[listbox.row_activated.connect ((row) => {
                var project_row = (Widgets.ProjectPicker.ProjectPickerRow) row;
                update_selected_project (project_row.project);
                selected (_selected_project);
                close ();
            })] = listbox;
        }

        var listbox_controller_key = new Gtk.EventControllerKey ();
        listbox.add_controller (listbox_controller_key);
        signal_map[listbox_controller_key.key_pressed.connect ((keyval, keycode, state) => {
            var key = Gdk.keyval_name (keyval).replace ("KP_", "");

            if (key == "Up") {
                var selected_row = listbox.get_selected_row ();
                
                if (selected_row != null) {
                    Gtk.ListBoxRow first_visible_row = null;
                    int index = 0;
                    while (true) {
                        var row = listbox.get_row_at_index (index);
                        if (row == null) break;
                        if (row.get_child_visible ()) {
                            first_visible_row = row;
                            break;
                        }
                        index++;
                    }
                    
                    if (first_visible_row != null && selected_row == first_visible_row) {
                        search_entry.grab_focus ();
                        search_entry.set_position (search_entry.text.length);
                        return true;
                    }
                }
            } else if (key == "Down") {
            } else if (key == "Enter" || key == "Return" || key == "KP_Enter") {
            } else if (key == "BackSpace") {
                if (!search_entry.has_focus && search_entry.text.length > 0) {
                    search_entry.grab_focus ();
                    int pos = search_entry.text.length;
                    search_entry.delete_text (pos - 1, pos);
                    search_entry.set_position (pos - 1);
                    return true;
                }
            } else {
                if (!search_entry.has_focus) {
                    unichar c = Gdk.keyval_to_unicode (keyval);
                    if (c.isprint ()) {
                        search_entry.grab_focus ();
                        int pos = search_entry.text.length;
                        search_entry.insert_text (c.to_string (), -1, ref pos);
                        search_entry.set_position (pos);
                        return true;
                    }
                }
            }

            return false;
        })] = listbox_controller_key;

        var search_entry_ctrl_key = new Gtk.EventControllerKey ();
        search_entry.add_controller (search_entry_ctrl_key);
        signal_map[search_entry_ctrl_key.key_pressed.connect ((keyval, keycode, state) => {
            var key = Gdk.keyval_name (keyval).replace ("KP_", "");
            
            if (keyval == Gdk.Key.Escape) {
                close ();
            } else if (key == "Down") {
                listbox.get_row_at_index (0).grab_focus ();
                return true;
            }

            return false;
        })] = search_entry_ctrl_key;
    }

    private void add_projects () {
        Objects.Project inbox_project = Services.Store.instance ().get_project (
            Services.Settings.get_default ().settings.get_string ("local-inbox-project-id")
        );

        if (source == null) {
            listbox.append (build_project_row (inbox_project));
        }

        foreach (Objects.Project project in Services.Store.instance ().projects) {
            if (is_listed (project, inbox_project) && !is_listed (project.parent, inbox_project)) {
                add_project_tree (project, inbox_project, 0);
            }
        }
    }

    private bool is_listed (Objects.Project? project, Objects.Project inbox_project) {
        if (project == null || project.id == inbox_project.id) {
            return false;
        }

        if (source != null && source.id != project.source.id) {
            return false;
        }

        return project.source.is_visible && !project.is_archived;
    }

    private void add_project_tree (Objects.Project project, Objects.Project inbox_project, int depth) {
        listbox.append (build_project_row (project, depth));

        if (depth >= MAX_DEPTH) {
            return;
        }

        foreach (Objects.Project subproject in Services.Store.instance ().get_subprojects (project)) {
            if (is_listed (subproject, inbox_project)) {
                add_project_tree (subproject, inbox_project, depth + 1);
            }
        }
    }

    private Gtk.Widget build_project_row (Objects.Project project, int depth = 0) {
        var row = new Widgets.ProjectPicker.ProjectPickerRow (project, multiselect) {
            depth = depth,
            position = next_position++
        };

        signal_map[row.selected.connect (() => {
            if (multiselect) {
                if (_selected_ids.contains (row.project.id)) {
                    _selected_ids.remove (row.project.id);
                    row.is_selected = false;
                } else {
                    _selected_ids.add (row.project.id);
                    row.is_selected = true;
                }
                multiselect_changed (_selected_ids);
            } else {
                update_selected_project (row.project);
                selected (_selected_project);
                close ();
            }
        })] = row;

        return row;
    }

    private int sort_source_function (Gtk.ListBoxRow row1, Gtk.ListBoxRow ? row2) {
        var project1 = ((Widgets.ProjectPicker.ProjectPickerRow) row1).project;
        var project2 = ((Widgets.ProjectPicker.ProjectPickerRow) row2).project;
        
        if (project1.is_inbox_project && !project2.is_inbox_project) {
            return -1;
        }
        if (!project1.is_inbox_project && project2.is_inbox_project) {
            return 1;
        }
        
        int by_source = project2.source.id.collate (project1.source.id);
        if (by_source != 0) {
            return by_source;
        }

        return ((Widgets.ProjectPicker.ProjectPickerRow) row1).position -
               ((Widgets.ProjectPicker.ProjectPickerRow) row2).position;
    }

    private void header_project_function (Gtk.ListBoxRow lbrow, Gtk.ListBoxRow ? lbbefore) {
        if (!(lbrow is Widgets.ProjectPicker.ProjectPickerRow)) {
            return;
        }

        var row = (Widgets.ProjectPicker.ProjectPickerRow) lbrow;

        if (row.project.is_inbox_project) {
            row.margin_top = 6;
            row.margin_bottom = 6;
            row.set_header (null);
            return;
        }

        if (lbbefore != null && lbbefore is Widgets.ProjectPicker.ProjectPickerRow) {
            var before = (Widgets.ProjectPicker.ProjectPickerRow) lbbefore;

            if (source != null) {
                if (before.project.is_inbox_project) {
                    row.set_header (get_header_box (_("Projects")));
                } else {
                    row.set_header (null);
                }
                return;
            }

            if (before.project.is_inbox_project) {
                row.set_header (get_header_box (row.project.source.header_text));
                return;
            }

            if (row.project.source.id == before.project.source.id) {
                row.set_header (null);
                return;
            }
        }

        row.set_header (get_header_box (source != null ? _("Projects") : row.project.source.header_text));
    }

    private Gtk.Widget get_header_box (string title) {
        var header_label = new Gtk.Label (title) {
            css_classes = { "heading" },
            halign = START,
            margin_start = 3
        };

        var header_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 6) {
            margin_top = 3,
            margin_bottom = 6
        };

        header_box.append (header_label);
        header_box.append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_start = 3,
            margin_end = 6
        });

        return header_box;
    }

    private void update_selected_project (Objects.Project project) {
        _selected_project = project;
        
        foreach (unowned Gtk.Widget child in Util.get_default ().get_children (listbox)) {
            var row = (Widgets.ProjectPicker.ProjectPickerRow) child;
            row.is_selected = row.project.id == project.id;
        }
    }

    public void set_selected_project (Objects.Project project) {
        update_selected_project (project);
    }

    public void set_next_step_projects (Gee.Collection<string> ids) {
        foreach (unowned Gtk.Widget child in Util.get_default ().get_children (listbox)) {
            var row = (Widgets.ProjectPicker.ProjectPickerRow) child;
            row.has_next_step = ids.contains (row.project.id);
        }
    }

    public void set_selected_ids (Gee.ArrayList<string> ids) {
        _selected_ids = ids;
        foreach (unowned Gtk.Widget child in Util.get_default ().get_children (listbox)) {
            var row = (Widgets.ProjectPicker.ProjectPickerRow) child;
            row.is_selected = _selected_ids.contains (row.project.id);
        }
    }

    public void clean_up () {
        listbox.set_sort_func (null);
        listbox.set_header_func (null);
        listbox.set_filter_func (null);

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        foreach (unowned Gtk.Widget child in Util.get_default ().get_children (listbox)) {
            ((Widgets.ProjectPicker.ProjectPickerRow) child).clean_up ();
        }
    }
}
