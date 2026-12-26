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
 * Authored by: byquanton
 */

public class Models.TaskList : Models.StoreList {
    public delegate void FillFunc (Models.TaskList list);

    private FillFunc? fill = null;
    private Gee.HashMap<string, Models.TaskRow> rows = new Gee.HashMap<string, Models.TaskRow> ();

    private Gee.HashMap<string, Models.TaskRow>? next_rows = null;
    private Gee.ArrayList<GLib.Object>? contents = null;
    private Gee.HashSet<Objects.Item> open_parents = new Gee.HashSet<Objects.Item> ();

    public TaskList (owned FillFunc fill) {
        base.with_types ({ typeof (Objects.Item), typeof (Objects.Section), typeof (Objects.Project) });
        this.fill = (owned) fill;

        refresh_on (Services.Settings.get_default ().settings, "changed::always-show-completed-subtasks");
        refresh ();
    }

    public TaskList.for_project (Objects.Project project) {
        this (project_fill (project));

        follow_project (project);
    }

    public void follow_project (Objects.Project project) {
        refresh_on (project, "sorted-by-changed");
        refresh_on (project, "sort-order-changed");
        refresh_on (project, "section-sort-order-changed");
        refresh_on (project, "show-completed-changed");
        refresh_on (project, "filter-added");
        refresh_on (project, "filter-removed");
        refresh_on (project, "filter-updated");
    }

    public override void close () {
        base.close ();
        fill = null;
        rows.clear ();
    }

    protected override Gee.ArrayList<GLib.Object> build () {
        contents = new Gee.ArrayList<GLib.Object> ();
        next_rows = new Gee.HashMap<string, Models.TaskRow> ();

        fill (this);

        foreach (var entry in rows.entries) {
            if (entry.value.selected && !next_rows.has_key (entry.key)) {
                next_rows[entry.key] = entry.value;
            }
        }

        rows = next_rows;
        next_rows = null;
        return (owned) contents;
    }

    // For foreach.
    public new Models.TaskRow get (int index) {
        return (Models.TaskRow) get_item (index);
    }

    public Gee.ArrayList<Models.TaskRow> open_rows () {
        var open = new Gee.ArrayList<Models.TaskRow> ();
        foreach (var row in this) {
            if (row.item != null && !row.item.checked) {
                open.add (row);
            }
        }

        return open;
    }

    public void unselect_all () {
        foreach (var row in rows.values) {
            row.selected = false;
        }
    }

    public void add_header (GLib.Object? group, string title = "") {
        add_row (Models.TaskRow.Part.HEADER, group, null, 0, title);
    }

    private void add_footer (GLib.Object group) {
        add_row (Models.TaskRow.Part.FOOTER, group);
    }

    public void add_tasks (Gee.List<Objects.Item> items, GLib.Object? group = null, uint depth = 0) {
        foreach (Objects.Item item in items) {
            add_task (item, group, depth);
        }
    }

    public void add_cards (Gee.List<Objects.Item> items) {
        foreach (Objects.Item item in items) {
            add_row (Models.TaskRow.Part.TASK, null, item);
        }
    }

    public void add_by_project (Gee.List<Objects.Item> items) {
        Objects.Item? previous = null;
        foreach (Objects.Item item in items) {
            if (previous == null || previous.project_id != item.project_id) {
                add_header (item.project, item.project != null ? item.project.name : "");
            }

            add_task (item);
            previous = item;
        }
    }

    public void add_by_completed_day (Gee.ArrayList<Objects.Item> items) {
        items.sort (compare_completed);

        int64 day = 0;
        foreach (Objects.Item item in items) {
            if (item.completed_day != day) {
                day = item.completed_day;
                if (day != 0) {
                    add_header (null, Utils.Datetime.get_relative_date_from_date (
                        new GLib.DateTime.from_unix_local (day)
                    ));
                }
            }

            add_task (item);
        }
    }

    private void add_task (Objects.Item item, GLib.Object? group = null, uint depth = 0) {
        // Broken data can make a task its own subtask.
        if (open_parents.contains (item)) {
            return;
        }

        var row = add_row (Models.TaskRow.Part.TASK, group, item, depth);

        if (Services.Store.instance ().get_subitems (item).size == 0) {
            row.has_subtasks = false;
            return;
        }

        var subtasks = subtasks_of (item);
        row.has_subtasks = subtasks.size > 0;

        // "collapsed" is true when the subtasks are shown.
        if (item.collapsed) {
            open_parents.add (item);
            add_tasks (subtasks, group, depth + 1);
            open_parents.remove (item);
        }
    }

    private Models.TaskRow add_row (Models.TaskRow.Part part, GLib.Object? group, Objects.Item? item = null,
                                    uint depth = 0, string title = "") {
        string key = Models.TaskRow.key (part, group, item, title);
        while (next_rows.has_key (key)) {
            key += "+";
        }

        Models.TaskRow row = rows[key] ?? new Models.TaskRow (part, group, item, title);
        row.depth = depth;

        next_rows[key] = row;
        contents.add (row);
        return row;
    }

    public static Gee.ArrayList<Objects.Item> subtasks_of (Objects.Item parent) {
        var open = new Gee.ArrayList<Objects.Item> ();
        var completed = new Gee.ArrayList<Objects.Item> ();
        foreach (Objects.Item item in Services.Store.instance ().get_subitems (parent)) {
            if (item.is_trash) {
                continue;
            }

            if (item.checked) {
                completed.add (item);
            } else if (!item.pinned) {
                open.add (item);
            }
        }

        Objects.Project? project = parent.project;
        sort_open (open, project);

        if (completed.size > 0 && ((project != null && project.show_completed) ||
            Services.Settings.get_default ().settings.get_boolean ("always-show-completed-subtasks"))) {
            completed.sort (compare_completed);
            open.add_all (completed);
        }

        return open;
    }

    private static void sort_open (Gee.ArrayList<Objects.Item> items, Objects.Project? project) {
        SortedByType sorted_by = project != null ? project.sorted_by : SortedByType.MANUAL;
        SortOrderType sort_order = project != null ? project.sort_order : SortOrderType.ASC;
        items.sort ((a, b) => Util.get_default ().set_item_sort_func (a, b, sorted_by, sort_order));
    }

    private static int compare_completed (Objects.Item a, Objects.Item b) {
        int64 day_a = a.completed_day;
        int64 day_b = b.completed_day;
        return day_a > day_b ? -1 : (day_a < day_b ? 1 : 0);
    }

    // Static, so that the closure doesn't hold the list.
    private static FillFunc project_fill (Objects.Project project) {
        var inbox = new Objects.Section.no_section ();
        project.bind_property ("id", inbox, "project_id", GLib.BindingFlags.SYNC_CREATE);
        inbox.name = _("(No Section)");

        return (list) => fill_project (list, project, inbox);
    }

    private static void fill_project (Models.TaskList list, Objects.Project project, Objects.Section inbox) {
        unowned Services.Store store = Services.Store.instance ();

        var sections = new Gee.ArrayList<Objects.Section> ();
        foreach (Objects.Section section in store.sections) {
            if (section.project_id == project.id && !section.is_archived) {
                sections.add (section);
            }
        }

        sections.sort ((a, b) => a.section_order - b.section_order);

        if (!project.is_deck) {
            sections.insert (0, inbox);
        }

        Gee.HashMap<string, Gee.ArrayList<Objects.Item> > open, completed;
        tasks_by_section (project, sections, out open, out completed);

        foreach (Objects.Section section in sections) {
            list.add_header (section);

            if (!section.collapsed) {
                continue;
            }

            list.add_tasks (open[section.id], section);
            list.add_footer (section);

            if (project.show_completed) {
                list.add_tasks (completed[section.id], section);
            }
        }
    }

    public static void tasks_by_section (Objects.Project project, Gee.Collection<Objects.Section> sections,
                                         out Gee.HashMap<string, Gee.ArrayList<Objects.Item> > open,
                                         out Gee.HashMap<string, Gee.ArrayList<Objects.Item> > completed) {
        open = new Gee.HashMap<string, Gee.ArrayList<Objects.Item> > ();
        completed = new Gee.HashMap<string, Gee.ArrayList<Objects.Item> > ();
        foreach (Objects.Section section in sections) {
            open[section.id] = new Gee.ArrayList<Objects.Item> ();
            completed[section.id] = new Gee.ArrayList<Objects.Item> ();
        }

        foreach (Objects.Item item in Services.Store.instance ().items) {
            if (item.project_id != project.id || item.has_parent || item.is_trash || !open.has_key (item.section_id)) {
                continue;
            }

            if (item.checked) {
                completed[item.section_id].add (item);
            } else if (!item.pinned && Objects.Filters.FilterItem.matches (item, project.filters)) {
                open[item.section_id].add (item);
            }
        }

        foreach (Objects.Section section in sections) {
            sort_open (open[section.id], project);
            if (project.show_completed) {
                completed[section.id].sort (compare_completed);
            }
        }
    }
}
