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

/*
 * What a sidebar filter shows, shared by its grid (FilterPaneChild) and list (FilterPaneRow)
 * widgets: the task count, Today's overdue tasks, and whether it's selected.
 */

public class Layouts.FilterPaneModel : GLib.Object {
    public Objects.BaseObject filter_type { get; construct; }

    public int count { get; private set; default = 0; }
    public int overdue_count { get; private set; default = 0; }
    public bool selected { get; private set; default = false; }

    private bool counting = false;
    private Objects.Project? inbox_project = null;
    private ulong inbox_count_id = 0;
    private Gee.HashMap<ulong, weak GLib.Object> signals_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    public FilterPaneModel (Objects.BaseObject filter_type) {
        Object (
            filter_type: filter_type
        );
    }

    construct {
        var event_bus = Services.EventBus.get_default ();
        signals_map[event_bus.pane_selected.connect ((pane_type, id) => {
            bool is_selected = pane_type == PaneType.FILTER && id == filter_type.view_id;
            if (selected != is_selected) {
                selected = is_selected;
            }
        })] = event_bus;

        var database = Services.Database.get_default ();
        if (database.is_opened) {
            start_counting ();
        }

        signals_map[database.opened.connect (start_counting)] = database;
    }

    private void start_counting () {
        if (!counting) {
            counting = true;

            if (filter_type is Objects.Filters.Inbox) {
                var settings = Services.Settings.get_default ().settings;
                ulong inbox_id = settings.changed["local-inbox-project-id"].connect (watch_inbox_project);
                signals_map[inbox_id] = settings;
            } else {
                signals_map[filter_type.count_updated.connect (update_count)] = filter_type;
            }
        }

        if (filter_type is Objects.Filters.Inbox) {
            watch_inbox_project ();
        } else {
            update_count ();
        }
    }

    private void update_count () {
        if (filter_type is Objects.Filters.Today) {
            var today = (Objects.Filters.Today) filter_type;
            count = today.item_count;
            overdue_count = today.overdeue_count;
        } else {
            count = filter_type.item_count;
        }
    }

    private void watch_inbox_project () {
        disconnect_inbox_project ();

        inbox_project = Services.Store.instance ().get_project (
            Services.Settings.get_default ().settings.get_string ("local-inbox-project-id")
        );

        if (inbox_project == null) {
            count = 0;
            return;
        }

        count = inbox_project.item_count;
        inbox_count_id = inbox_project.count_updated.connect (() => {
            count = inbox_project.item_count;
        });
    }

    private void disconnect_inbox_project () {
        if (inbox_project != null && inbox_count_id != 0) {
            inbox_project.disconnect (inbox_count_id);
        }

        inbox_count_id = 0;
        inbox_project = null;
    }

    public int item_order () {
        string[] views_order = Services.Settings.get_default ().settings.get_strv ("views-order-visible");
        for (int i = 0; i < views_order.length; i++) {
            if (views_order[i] == filter_type.view_id) {
                return i;
            }
        }

        return -1;
    }

    public bool active () {
        return item_order () != -1;
    }

    public void clean_up () {
        disconnect_inbox_project ();

        foreach (var entry in signals_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signals_map.clear ();
    }
}
