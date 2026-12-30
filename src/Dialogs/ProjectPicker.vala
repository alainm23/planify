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

public class Dialogs.ProjectPicker.ProjectPicker : Adw.Dialog {
    public Objects.Source ? source { get; construct; }
    private bool _show_sections = false;
    public bool show_sections {
        get {
            return _show_sections;
        }

        set {
            _show_sections = value;
            update_next_step_projects ();
        }
    }

    private Widgets.ProjectPickerCore project_picker_core;
    private Adw.NavigationView navigation_view;
    private bool showing_sections = false;
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    private string current_source_id = "";
    private string current_project_id = "";
    public Objects.Project project {
        set {
            if (value == null) {
                return;
            }

            current_source_id = value.source_id;
            current_project_id = value.id;
            project_picker_core.set_selected_project (value);
            // Sections of another account aren't offered, so the "›" depends on this.
            update_next_step_projects ();
        }
    }

    public string? current_section_id { get; set; default = null; }

    private Gee.ArrayList<Widgets.IconColorProject> header_icons = new Gee.ArrayList<Widgets.IconColorProject> ();

    public signal void changed (string type, string id);
    public signal void destination_selected (Objects.Project project, string section_id);

    public ProjectPicker.for_source (Objects.Source source) {
        Object (
            source: source,
            title: _("Move"),
            content_width: 350,
            content_height: 420
        );
    }

    public ProjectPicker.for_projects () {
        Object (
            source: null,
            title: _("Move"),
            content_width: 350,
            content_height: 420
        );
    }

    ~ProjectPicker () {
        debug ("Destroying Dialogs.ProjectPicker.ProjectPicker\n");
    }

    construct {
        project_picker_core = new Widgets.ProjectPickerCore (source);

        var toolbar_view = new Adw.ToolbarView () {
            content = project_picker_core
        };
        toolbar_view.add_top_bar (new Adw.HeaderBar ());

        navigation_view = new Adw.NavigationView ();
        navigation_view.add (new Adw.NavigationPage (toolbar_view, _("Move")));

        child = navigation_view;
        Services.EventBus.get_default ().disconnect_all_accels ();

        signal_map[project_picker_core.selected.connect (on_project_selected)] = project_picker_core;

        signal_map[project_picker_core.close.connect (() => {
            if (!showing_sections) {
                close ();
            }
        })] = project_picker_core;

        signal_map[navigation_view.popped.connect (() => {
            showing_sections = false;
        })] = navigation_view;

        closed.connect (() => {
            clean_up ();
            Services.EventBus.get_default ().connect_all_accels ();
        });
    }

    private void update_next_step_projects () {
        var ids = new Gee.HashSet<string> ();
        if (show_sections) {
            foreach (Objects.Project project in Services.Store.instance ().projects) {
                if (get_sections (project).size > 0) {
                    ids.add (project.id);
                }
            }
        }

        project_picker_core.set_next_step_projects (ids);
    }

    private void on_project_selected (Objects.Project project) {
        if (showing_sections) {
            return;
        }

        var sections = get_sections (project);
        if (sections.size <= 0) {
            select_destination (project, null);
            return;
        }

        showing_sections = true;
        navigation_view.push (build_sections_page (project, sections));
    }

    private Gee.ArrayList<Objects.Section> get_sections (Objects.Project project) {
        var return_value = new Gee.ArrayList<Objects.Section> ();
        if (!show_sections || project.is_deck || project.source_type == SourceType.GOOGLE_TASKS ||
            (current_source_id != "" && project.source_id != current_source_id)) {
            return return_value;
        }

        foreach (Objects.Section section in project.sections) {
            if (!section.is_archived) {
                return_value.add (section);
            }
        }

        return_value.sort ((a, b) => a.section_order - b.section_order);
        return return_value;
    }

    private Adw.NavigationPage build_sections_page (Objects.Project project, Gee.ArrayList<Objects.Section> sections) {
        var listbox = new Gtk.ListBox () {
            hexpand = true,
            valign = Gtk.Align.START,
            css_classes = { "listbox-background" },
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 12,
            margin_top = 6,
            selection_mode = Gtk.SelectionMode.SINGLE
        };

        bool same_project = current_section_id != null && project.id == current_project_id;

        listbox.append (build_section_row (null, count_tasks_without_section (project),
                                           same_project && current_section_id == ""));

        foreach (Objects.Section section in sections) {
            listbox.append (build_section_row (section, section.section_count,
                                               same_project && current_section_id == section.id));
        }

        signal_map[listbox.row_activated.connect ((row) => {
            int index = row.get_index ();
            select_destination (project, index == 0 ? null : sections[index - 1]);
            close ();
        })] = listbox;

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        content_box.append (build_sections_header (project, sections.size));
        content_box.append (listbox);

        var toolbar_view = new Adw.ToolbarView () {
            content = new Gtk.ScrolledWindow () {
                hscrollbar_policy = Gtk.PolicyType.NEVER,
                vexpand = true,
                child = content_box
            }
        };
        toolbar_view.add_top_bar (new Adw.HeaderBar ());

        return new Adw.NavigationPage (toolbar_view, project_name (project));
    }

    private static int count_tasks_without_section (Objects.Project project) {
        int count = 0;
        foreach (Objects.Item item in Services.Store.instance ().get_items_by_project (project)) {
            if (item.section_id == "" && !item.checked && !item.was_archived ()) {
                count++;
            }
        }

        return count;
    }

    private static string project_name (Objects.Project project) {
        return project.is_inbox_project ? _("Inbox") : project.name;
    }

    private Gtk.Widget build_sections_header (Objects.Project project, int sections_count) {
        var icon_project = new Widgets.IconColorProject (24) {
            valign = Gtk.Align.CENTER
        };
        icon_project.project = project;
        header_icons.add (icon_project);

        var name_label = new Gtk.Label (project_name (project)) {
            css_classes = { "font-bold" },
            halign = Gtk.Align.START,
            ellipsize = Pango.EllipsizeMode.END
        };

        string sections_text = ngettext ("%d section", "%d sections", sections_count).printf (sections_count);
        var subtitle_label = new Gtk.Label ("%s · %s".printf (project.source.display_name, sections_text)) {
            css_classes = { "caption", "dimmed" },
            halign = Gtk.Align.START,
            ellipsize = Pango.EllipsizeMode.END
        };

        var labels_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 2) {
            valign = Gtk.Align.CENTER
        };
        labels_box.append (name_label);
        labels_box.append (subtitle_label);

        var header_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 9) {
            margin_start = 15,
            margin_end = 15,
            margin_top = 6,
            margin_bottom = 6
        };
        header_box.append (icon_project);
        header_box.append (labels_box);

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
        box.append (header_box);
        box.append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_start = 15,
            margin_end = 15
        });

        return box;
    }

    private void select_destination (Objects.Project project, Objects.Section? section) {
        if (section == null) {
            changed ("project", project.id);
        } else {
            changed ("section", section.id);
        }

        destination_selected (project, section == null ? "" : section.id);
    }

    private Gtk.ListBoxRow build_section_row (Objects.Section? section, int count, bool is_current) {
        var color_bar = new Gtk.Grid () {
            width_request = 3,
            height_request = 16,
            valign = Gtk.Align.CENTER,
            css_classes = { "event-bar" }
        };

        if (section != null) {
            Util.get_default ().set_widget_color (Util.get_default ().get_color (section.color), color_bar);
        } else {
            color_bar.add_css_class ("dimmed");
        }

        var name_label = new Gtk.Label (section == null ? _("No Section") : section.name) {
            valign = Gtk.Align.CENTER,
            ellipsize = Pango.EllipsizeMode.END
        };

        var content_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_start = 3,
            margin_end = 3,
            margin_top = 6,
            margin_bottom = 6
        };
        content_box.append (color_bar);
        content_box.append (name_label);

        if (is_current) {
            name_label.add_css_class ("font-bold");
            content_box.append (new Gtk.Label (_("Current")) {
                css_classes = { "caption", "badge-success" },
                valign = Gtk.Align.CENTER
            });
        }

        var end_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            hexpand = true,
            halign = Gtk.Align.END,
            valign = Gtk.Align.CENTER,
            margin_end = 6
        };

        if (count > 0) {
            end_box.append (new Gtk.Label (count.to_string ()) {
                css_classes = { "caption", "dimmed" }
            });
        }

        content_box.append (end_box);

        return new Gtk.ListBoxRow () {
            css_classes = { "border-radius-6", "no-padding" },
            child = content_box
        };
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }

        signal_map.clear ();

        foreach (var icon in header_icons) {
            icon.clean_up ();
        }

        header_icons.clear ();

        if (project_picker_core != null) {
            project_picker_core.clean_up ();
        }
    }
}
