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

public abstract class Views.Scheduled.ScheduledSection : Adw.Bin {
    public GLib.DateTime start_date { get; construct; }
    public GLib.DateTime end_date { get; construct; }

    public Gee.ArrayList<Objects.Item> items { get; set; default = new Gee.ArrayList<Objects.Item> (); }

    public virtual bool hidden_when_empty {
        get {
            return false;
        }
    }

    private Gtk.Box header_content;
    private Gtk.Popover menu_popover;
    private int first_day;
    private int last_day;

#if WITH_EVOLUTION
    private Widgets.EventsList? event_list;
    private Gtk.Revealer event_list_revealer;
#endif

    protected abstract Gtk.Widget build_title ();

    construct {
        first_day = Utils.Datetime.calendar_day (start_date);
        last_day = Utils.Datetime.calendar_day (end_date);

        var title_row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            hexpand = true
        };
        title_row.append (build_title ());
        title_row.append (build_button ());

        header_content = new Widgets.ViewTitle.section (title_row) {
            hexpand = true,
            valign = Gtk.Align.START,
            margin_start = Widgets.ViewTitle.SECTION_INDENT - 18,
            margin_top = 6
        };

        margin_start = 18;
        child = header_content;

#if WITH_EVOLUTION
        event_list = create_events_list ();
        if (event_list != null) {
            event_list.hexpand = true;
            event_list.valign = Gtk.Align.START;
            event_list.margin_top = 6;

            event_list_revealer = new Gtk.Revealer () {
                transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
                reveal_child = event_list.has_items,
                child = event_list
            };

            header_content.append (event_list_revealer);
            event_list.change.connect (on_events_changed);
        }
#endif

        Services.EventBus.get_default ().dim_content.connect (on_dim_content);
    }

    public virtual bool contains (Objects.Item item) {
        if (item.has_due) {
            return is_in_range (item.due.datetime);
        }

        return item.has_deadline && is_in_range (item.deadline_datetime);
    }

    protected bool is_in_range (GLib.DateTime date) {
        int day = Utils.Datetime.calendar_day (date);
        return day >= first_day && day <= last_day;
    }

    protected virtual Gtk.Widget build_button () {
        var add_item = new Widgets.ContextMenu.MenuItem (_("Add Task"), "plus-large-symbolic");
        add_item.clicked.connect (add_task);

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        menu_box.margin_top = menu_box.margin_bottom = 3;
        menu_box.append (add_item);

        menu_popover = new Gtk.Popover () {
            has_arrow = false,
            child = menu_box,
            position = Gtk.PositionType.BOTTOM,
            width_request = 250
        };

        build_drop_target ();

        return new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            popover = menu_popover,
            icon_name = "view-more-symbolic",
            tooltip_text = _("More Actions"),
            css_classes = { "flat" }
        };
    }

    private void build_drop_target () {
        var drop_target = new Gtk.DropTarget (typeof (Widgets.MagicButton), Gdk.DragAction.MOVE);
        add_controller (drop_target);
        ViewWindow.accept_same_window (drop_target);

        drop_target.enter.connect ((x, y) => {
            add_css_class ("drop-target");
            return Gdk.DragAction.MOVE;
        });

        drop_target.leave.connect (() => {
            remove_css_class ("drop-target");
        });

        drop_target.drop.connect ((val, x, y) => {
            if (!ViewWindow.same_window (this, val)) {
                return false;
            }

            remove_css_class ("drop-target");
            add_task ();
            return true;
        });
    }

    private void add_task () {
        menu_popover.popdown ();

        var dialog = new Dialogs.QuickAdd ();
        dialog.set_due (Utils.Datetime.get_date_only (start_date));
        dialog.present (this);
    }

    private void on_dim_content (bool active, string focused_item_id) {
        if (!active || Services.EventBus.get_default ().is_dim_target (this)) {
            header_content.sensitive = !active;
        }
    }

#if WITH_EVOLUTION
    protected virtual Widgets.EventsList? create_events_list () {
        return null;
    }

    private void on_events_changed () {
        event_list_revealer.reveal_child = event_list.has_items;
    }
#endif

    public virtual void clean_up () {
#if WITH_EVOLUTION
        if (event_list != null) {
            event_list.clean_up ();
        }
#endif
    }
}
