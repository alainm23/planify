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

public class Views.List : Adw.Bin {
    public Objects.Project project { get; construct; }

    private Widgets.IconColorProject icon_project;
    private Gtk.Label title_label;
    private Widgets.EditableTextView description_widget;
    private Gtk.Image due_image;
    private Gtk.Label due_label;
    private Gtk.Label days_left_label;
    private Gtk.Revealer due_revealer;
    private Widgets.PinnedItemsBox pinned_items_flowbox;

    private Widgets.TaskPage page;
    private Models.TaskList tasks;

    private Gee.HashMap<ulong, GLib.Object> signal_map = new Gee.HashMap<ulong, GLib.Object> ();

    public List (Objects.Project project) {
        Object (
            project: project
        );
    }

    ~List () {
        debug ("Destroying - Views.List\n");
    }

    construct {
        icon_project = new Widgets.IconColorProject (22) {
            project = project
        };
        icon_project.add_css_class ("title-2");
        icon_project.inbox_icon.add_css_class ("view-icon");
        Util.get_default ().set_widget_color (Objects.Filters.Inbox.get_default ().color, icon_project.inbox_icon);
        signal_map[Services.EventBus.get_default ().theme_changed.connect (() => {
            Util.get_default ().set_widget_color (Objects.Filters.Inbox.get_default ().color, icon_project.inbox_icon);
        })] = Services.EventBus.get_default ();

        var title_box = new Widgets.ViewTitle (icon_project);
        title_label = title_box.label;

        description_widget = new Widgets.EditableTextView (_("Note")) {
            text = project.description,
            margin_top = 12,
            margin_start = 32,
            margin_end = 24
        };

        due_revealer = build_due_date_widget ();

        var filters = new Widgets.FilterFlowBox () {
            valign = Gtk.Align.START,
            vexpand = false,
            vexpand_set = true,
            base_object = project
        };

        filters.flowbox.margin_start = 24;
        filters.flowbox.margin_top = 12;
        filters.flowbox.margin_end = 12;
        filters.flowbox.margin_bottom = 3;

        pinned_items_flowbox = new Widgets.PinnedItemsBox (project);

        tasks = new Models.TaskList.for_project (project);
        page = new Widgets.TaskPage (tasks);
        page.placeholder.update_property (Gtk.AccessibleProperty.LABEL,
            _ ("Add Some Tasks. Press 'a' to create a new task"), -1);

        page.header.append (title_box);

        if (!project.is_inbox_project) {
            page.header.append (description_widget);
            page.header.append (due_revealer);
        }

        page.header.append (filters);
        page.header.append (pinned_items_flowbox);

        child = page;
        update_request ();
        check_placeholder ();

        signal_map[tasks.notify["size"].connect (check_placeholder)] = tasks;

        signal_map[project.sorted_by_changed.connect (on_sorted)] = project;
        signal_map[project.sort_order_changed.connect (on_sorted)] = project;

        signal_map[project.updated.connect (() => {
            update_request ();
        })] = project;

        signal_map[project.count_updated.connect (() => {
            check_placeholder ();
            icon_project.update_request ();
        })] = project;

        signal_map[description_widget.changed.connect (() => {
            project.description = description_widget.text;
            project.update ();
        })] = description_widget;

        signal_map[page.vadjustment.value_changed.connect (() => {
            project.handle_scroll_visibility_change (page.vadjustment.value >= Constants.HEADERBAR_TITLE_SCROLL_THRESHOLD);
        })] = page.vadjustment;

        signal_map[Services.EventBus.get_default ().show_multi_select.connect ((active) => {
            if (!active) {
                tasks.unselect_all ();
            }
        })] = Services.EventBus.get_default ();

        signal_map[Services.EventBus.get_default ().dim_content.connect ((active, focused_item_id) => {
            if (active && !Services.EventBus.get_default ().is_dim_target (this)) {
                return;
            }

            title_box.sensitive = !active;
            due_revealer.sensitive = !active;
            filters.sensitive = !active;
            pinned_items_flowbox.sensitive = !active;

            if (active) {
                description_widget.add_css_class ("dimmed");
            } else {
                description_widget.remove_css_class ("dimmed");
            }
        })] = Services.EventBus.get_default ();

        destroy.connect (() => {
            clean_up ();
        });
    }

    private void on_sorted () {
        if (project.sorted_by != SortedByType.MANUAL) {
            page.refresh_from_top ();
        }
    }

    private void check_placeholder () {
        page.empty = project.item_count <= 0 && tasks.size <= (project.is_deck ? 0 : 2);
    }

    public Gee.ArrayList<Models.TaskRow> open_rows () {
        var rows = new Gee.ArrayList<Models.TaskRow> ();
        for (uint i = 0; i < tasks.get_n_items (); i++) {
            var row = (Models.TaskRow) tasks.get_item (i);
            if (row.item != null && !row.item.checked) {
                rows.add (row);
            }
        }

        return rows;
    }

    public bool focus_row (Models.TaskRow row) {
        return page.focus_row (row);
    }

    private Gee.ArrayList<Objects.Item> tasks_with_subtasks () {
        var parents = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item item in Services.Store.instance ().get_items_by_project (project)) {
            if (!item.is_trash && !item.pinned && (!item.checked || project.show_completed) &&
                Models.TaskList.subtasks_of (item).size > 0) {
                parents.add (item);
            }
        }

        return parents;
    }

    // "collapsed" is true when the contents are shown.
    public bool has_expanded (bool expanded) {
        foreach (Objects.Section section in project.sections) {
            if (!section.is_archived && section.collapsed == expanded) {
                return true;
            }
        }

        foreach (Objects.Item item in tasks_with_subtasks ()) {
            if (item.collapsed == expanded) {
                return true;
            }
        }

        return false;
    }

    public void expand_all (bool expand) {
        foreach (Objects.Section section in project.sections) {
            if (section.collapsed != expand) {
                section.collapsed = expand;
                section.update_local ();
            }
        }

        var changed = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item item in tasks_with_subtasks ()) {
            if (item.collapsed != expand) {
                item.collapsed = expand;
                changed.add (item);
            }
        }

        Services.Store.instance ().save_items_collapsed (changed);
    }

    public void prepare_new_item (string content = "") {
        var dialog = new Dialogs.QuickAdd ();
        dialog.for_base_object (project);
        dialog.update_content (content);
        dialog.present (this);
    }

    public void update_request () {
        icon_project.update_request ();
        title_label.label = project.is_inbox_project ? _("Inbox") : project.name;
        description_widget.text = project.description;
        update_duedate ();
    }

    private void update_duedate () {
        due_image.icon_name = "delay-long-small-symbolic";
        due_image.css_classes = {};
        due_label.css_classes = {};
        due_revealer.reveal_child = false;

        if (project.due_date != "") {
            var datetime = Utils.Datetime.get_date_from_string (project.due_date);

            due_label.label = Utils.Datetime.get_short_date_format_from_date (datetime);
            days_left_label.label = Utils.Datetime.get_relative_time_from_date (datetime);

            if (Utils.Datetime.is_today (datetime) || Utils.Datetime.is_overdue (datetime)) {
                due_image.add_css_class ("error");
                due_label.add_css_class ("error");
            } else {
                due_image.css_classes = {};
                due_label.css_classes = {};
            }

            due_revealer.reveal_child = true;
        }
    }

    private Gtk.Revealer build_due_date_widget () {
        due_image = new Gtk.Image.from_icon_name ("delay-long-small-symbolic");

        due_label = new Gtk.Label (null) {
            xalign = 0
        };

        days_left_label = new Gtk.Label (null) {
            xalign = 0,
            yalign = 0.5f
        };
        days_left_label.add_css_class ("dimmed");

        var due_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            margin_start = 3,
            margin_top = 3,
            margin_bottom = 3
        };

        due_box.append (due_image);
        due_box.append (due_label);
        due_box.append (days_left_label);

        var due_content = new Gtk.Box (Gtk.Orientation.VERTICAL, 6) {
            margin_top = 12,
            margin_start = 30
        };
        due_content.append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_start = 3
        });
        due_content.append (due_box);
        due_content.append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
            margin_start = 3
        });

        var due_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = due_content
        };

        var gesture = new Gtk.GestureClick ();
        due_box.add_controller (gesture);
        signal_map[gesture.pressed.connect ((n_press, x, y) => {
            var dialog = new Dialogs.DatePicker (_ ("When?"));

            if (project.due_date != "") {
                dialog.datetime = Utils.Datetime.get_date_from_string (project.due_date);
                dialog.clear = true;
            }

            signal_map[dialog.date_changed.connect (() => {
                if (dialog.datetime == null) {
                    project.due_date = "";
                } else {
                    project.due_date = dialog.datetime.to_string ();
                }

                project.update_local ();
            })] = dialog;

            dialog.present (this);
        })] = gesture;

        return due_revealer;
    }

    public void clean_up () {
        pinned_items_flowbox.clean_up ();
        page.clean_up ();

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}
