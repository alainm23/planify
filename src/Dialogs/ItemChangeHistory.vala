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

public class Dialogs.ItemChangeHistory : Adw.Dialog {
    public Objects.Item item { get; construct; }

    private const int PAGE_SIZE = 50;

    private Gtk.ListBox listbox;
    private Gtk.ScrolledWindow listbox_scrolled;
    private int loaded_count = 0;
    private int total_count = 0;
    private bool _loading = false;

    private Widgets.ItemChangeHistoryRow.Category? filter_category = null;
    private Widgets.FilterChips filter_chips;

    private Gee.HashMap<ulong, GLib.Object> signal_map = new Gee.HashMap<ulong, GLib.Object> ();

    public ItemChangeHistory (Objects.Item item) {
        Object (
            item: item,
            title: _("Change History"),
            content_width: 450,
            content_height: 560
        );
    }

    ~ItemChangeHistory () {
        debug ("Destroying - Dialogs.ItemChangeHistory\n");
    }

    construct {
        var headerbar = new Adw.HeaderBar ();
        headerbar.add_css_class ("flat");

        total_count = Services.Database.get_default ().count_events_by_item (item.id);

        listbox = new Gtk.ListBox () {
            hexpand = true,
            valign = START,
            css_classes = { "listbox-background" },
            selection_mode = Gtk.SelectionMode.NONE
        };

        listbox.set_header_func (header_function);
        listbox.set_filter_func (filter_function);
        listbox.set_placeholder (new Gtk.Label (_("Your change history will be displayed here once you start making changes.")) {
            css_classes = { "dimmed" },
            margin_top = 24,
            margin_start = 24,
            margin_end = 24,
            wrap = true,
            justify = Gtk.Justification.CENTER
        });

        var v_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12) {
            hexpand = true,
            valign = Gtk.Align.START,
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 12,
            margin_top = 6
        };

        v_box.append (build_summary ());
        v_box.append (build_filters ());
        v_box.append (listbox);

        listbox_scrolled = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            hexpand = true,
            vexpand = true,
            child = v_box
        };

        var toolbar_view = new Adw.ToolbarView ();
        toolbar_view.add_top_bar (headerbar);
        toolbar_view.content = listbox_scrolled;

        child = toolbar_view;
        fetch_data ();

        signal_map[listbox_scrolled.map.connect (fill_page)] = listbox_scrolled;

        signal_map[listbox_scrolled.vadjustment.value_changed.connect (() => {
            var adj = listbox_scrolled.vadjustment;
            if (adj.value >= adj.upper - adj.page_size - 50) {
                fetch_data ();
            }
        })] = listbox_scrolled.vadjustment;

        closed.connect (() => {
            clean_up ();
        });
    }

    private Gtk.Widget build_summary () {
        var title_label = new Gtk.Label (item.content) {
            css_classes = { "title-4" },
            halign = START,
            xalign = 0,
            wrap = true,
            lines = 2,
            ellipsize = Pango.EllipsizeMode.END
        };

        var parts = new Gee.ArrayList<string> ();
        parts.add (_("Created %s").printf (Utils.Datetime.get_relative_date_from_date (item.added_datetime)));

        if (item.updated_at != "") {
            parts.add (_("Updated %s").printf (Utils.Datetime.get_relative_date_from_date (item.updated_datetime)));
        }

        parts.add (ngettext ("%d change", "%d changes", total_count).printf (total_count));

        var subtitle_label = new Gtk.Label (string.joinv (" · ", parts.to_array ())) {
            css_classes = { "caption", "dimmed" },
            halign = START,
            xalign = 0,
            wrap = true
        };

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 3) {
            margin_start = 6,
            margin_end = 6
        };
        box.append (title_label);
        box.append (subtitle_label);

        return box;
    }

    private Gtk.Widget build_filters () {
        filter_chips = new Widgets.FilterChips () {
            margin_start = 6,
            margin_end = 6
        };

        filter_chips.add_option ("all", _("All"));
        filter_chips.add_option ("dates", _("Dates"));
        filter_chips.add_option ("status", _("Status"));
        filter_chips.add_option ("content", _("Content"));

        signal_map[filter_chips.changed.connect ((id) => {
            filter_category = parse_category (id);
            listbox.invalidate_filter ();
            listbox.invalidate_headers ();
            update_timeline ();

            // A filter can leave few rows; keep loading so older matches show up.
            fill_page ();
        })] = filter_chips;

        return filter_chips;
    }

    private static Widgets.ItemChangeHistoryRow.Category? parse_category (string id) {
        switch (id) {
            case "dates":
                return Widgets.ItemChangeHistoryRow.Category.DATES;
            case "status":
                return Widgets.ItemChangeHistoryRow.Category.STATUS;
            case "content":
                return Widgets.ItemChangeHistoryRow.Category.CONTENT;
            default:
                return null;
        }
    }

    private void fetch_data () {
        if (_loading || loaded_count >= total_count) {
            return;
        }

        _loading = true;

        var events = Services.Database.get_default ().get_events_page_by_item (item.id, PAGE_SIZE, loaded_count);
        foreach (Objects.ObjectEvent object_event in events) {
            listbox.append (new Widgets.ItemChangeHistoryRow (object_event));
        }

        loaded_count += events.size;
        if (events.size == 0) {
            loaded_count = total_count;
        }

        listbox.invalidate_headers ();
        update_timeline ();
        _loading = false;
    }

    private void fill_page () {
        Idle.add (() => {
            var adj = listbox_scrolled.vadjustment;
            if (adj.page_size > 0 && loaded_count < total_count && adj.upper <= adj.page_size) {
                fetch_data ();
                fill_page ();
            }

            return GLib.Source.REMOVE;
        });
    }

    private bool filter_function (Gtk.ListBoxRow row) {
        if (filter_category == null) {
            return true;
        }

        return ((Widgets.ItemChangeHistoryRow) row).category == filter_category;
    }

    private bool is_shown (Widgets.ItemChangeHistoryRow row) {
        return filter_function (row);
    }

    private static bool same_day (Widgets.ItemChangeHistoryRow a, Widgets.ItemChangeHistoryRow b) {
        return a.object_event.date.compare (b.object_event.date) == 0;
    }

    private void update_timeline () {
        Widgets.ItemChangeHistoryRow? previous = null;

        foreach (unowned Gtk.Widget child in Util.get_default ().get_children (listbox)) {
            var row = (Widgets.ItemChangeHistoryRow) child;
            if (!is_shown (row)) {
                continue;
            }

            bool joined = previous != null && same_day (previous, row);
            row.connect_above = joined;
            row.connect_below = false;

            if (joined) {
                previous.connect_below = true;
            }

            previous = row;
        }
    }

    private void header_function (Gtk.ListBoxRow lbrow, Gtk.ListBoxRow ? lbbefore) {
        var row = (Widgets.ItemChangeHistoryRow) lbrow;
        if (row.object_event.event_date == "") {
            row.set_header (null);
            return;
        }

        if (lbbefore != null && same_day ((Widgets.ItemChangeHistoryRow) lbbefore, row)) {
            row.set_header (null);
            return;
        }

        row.set_header (get_header_box (Utils.Datetime.get_relative_date_from_date (row.object_event.date)));
    }

    private Gtk.Widget get_header_box (string title) {
        return new Gtk.Label (title) {
            css_classes = { "caption-heading", "dimmed" },
            halign = START,
            margin_start = 12,
            margin_top = 12,
            margin_bottom = 6
        };
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
        if (filter_chips != null) {
            filter_chips.clean_up ();
        }

        listbox.set_header_func (null);
        listbox.set_filter_func (null);
    }
}
