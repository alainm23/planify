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

public class Dialogs.ManageSectionOrder : Adw.Dialog {
    public Objects.Project project { get; construct; }

    private Gtk.ListBox listbox;
    private Gtk.ListBox archived_listbox;
    private Gtk.Stack listbox_stack;
    private Widgets.ScrolledWindow scrolled_window;

    private Gtk.Revealer archived_revealer;

    private Models.StoreList sections;
    private Models.StoreList archived_sections;
    private Widgets.ListBoxBinder sections_binder;
    private Widgets.ListBoxBinder archived_binder;

    public ManageSectionOrder (Objects.Project project) {
        Object (
            project: project,
            title: _("Manage Sections"),
            content_width: 320,
            content_height: 450
        );
    }

    ~ManageSectionOrder () {
        debug ("Destroying - Dialogs.ManageSectionOrder\n");
    }

    construct {
        var headerbar = new Adw.HeaderBar ();
        headerbar.add_css_class ("flat");

        listbox = new Gtk.ListBox () {
            hexpand = true,
            valign = START,
            css_classes = { "listbox-background" }
        };

        var label = new Gtk.Label (_("You can sort your sections by dragging and dropping")) {
            css_classes = { "caption", "dimmed" },
            halign = START,
            margin_start = 16,
            margin_end = 16,
            margin_top = 3,
            wrap = true,
            wrap_mode = CHAR,
            natural_wrap_mode = NONE,
            xalign = 0
        };

        var listbox_card = new Adw.Bin () {
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 6,
            margin_top = 1,
            css_classes = { "card" },
            child = listbox,
            valign = START
        };

        var listbox_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        listbox_box.append (listbox_card);
        listbox_box.append (label);

        var add_section_button = new Gtk.Button.with_label (_("New Section")) {
            halign = CENTER
        };
        add_section_button.add_css_class ("pill");
        add_section_button.add_css_class ("suggested-action");

        var placeholder = new Adw.StatusPage () {
            title = _("No Sections"),
            description = _("Add a section to organize your tasks"),
            child = add_section_button,
            vexpand = true
        };

        listbox_stack = new Gtk.Stack () {
            transition_type = Gtk.StackTransitionType.CROSSFADE
        };
        listbox_stack.add_named (listbox_box, "listbox");
        listbox_stack.add_named (placeholder, "placeholder");

        var archived_title = new Gtk.Label (_("Archived")) {
            halign = START,
            css_classes = { "heading", "h4" },
            margin_start = 16
        };

        archived_listbox = new Gtk.ListBox () {
            hexpand = true,
            valign = START,
            css_classes = { "listbox-background" }
        };

        var archived_listbox_card = new Adw.Bin () {
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 6,
            margin_top = 3,
            css_classes = { "card" },
            child = archived_listbox,
            valign = START
        };

        var archived_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 6) {
            margin_top = 12
        };
        archived_box.append (archived_title);
        archived_box.append (archived_listbox_card);

        archived_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = archived_box
        };

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_bottom = 6,
        };
        content_box.append (listbox_stack);
        content_box.append (archived_revealer);

        scrolled_window = new Widgets.ScrolledWindow (content_box);

        var toolbar_view = new Adw.ToolbarView ();
        toolbar_view.add_top_bar (headerbar);
        toolbar_view.content = scrolled_window;

        child = toolbar_view;

        sections = new Models.StoreList (() => build_sections (false), { typeof (Objects.Section) });
        sections_binder = new Widgets.ListBoxBinder (listbox, sections, (object) => {
            var row = new Widgets.SectionItemRow ((Objects.Section) object, "order");
            row.update_section.connect (save_order);
            return row;
        }, clean_up_row);

        archived_sections = new Models.StoreList (() => build_sections (true), { typeof (Objects.Section) });
        archived_binder = new Widgets.ListBoxBinder (
            archived_listbox, archived_sections,
            (object) => new Widgets.SectionItemRow ((Objects.Section) object, "menu"),
            clean_up_row
        );

        sections.notify["size"].connect (check_placeholder);
        archived_sections.notify["size"].connect (check_placeholder);
        check_placeholder ();
        Services.EventBus.get_default ().disconnect_typing_accel ();

        add_section_button.clicked.connect (() => {
            close ();
            var dialog = new Dialogs.Section.new (project);
            dialog.present (Planify._instance.main_window);
        });

        closed.connect (() => {
            clean_up ();
            Services.EventBus.get_default ().connect_typing_accel ();
        });
    }

    private Gee.ArrayList<GLib.Object> build_sections (bool archived) {
        var sections = new Gee.ArrayList<GLib.Object> ();
        foreach (Objects.Section section in project.sections) {
            if (section.was_archived () == archived) {
                sections.add (section);
            }
        }

        sections.sort ((a, b) => ((Objects.Section) a).section_order - ((Objects.Section) b).section_order);
        return sections;
    }

    private static void clean_up_row (Gtk.Widget row) {
        ((Widgets.SectionItemRow) row).clean_up ();
    }

    private void save_order () {
        for (int i = 0; listbox.get_row_at_index (i) != null; i++) {
            var section = ((Widgets.SectionItemRow) listbox.get_row_at_index (i)).section;
            section.section_order = i;
            Services.Store.instance ().update_section (section);

            if (project.is_deck) {
                Services.Deck.Core.get_default ().save_stack.begin (section);
            }
        }

        project.section_sort_order_changed ();
    }

    private void check_placeholder () {
        archived_revealer.reveal_child = archived_sections.size > 0;
        listbox_stack.visible_child_name = sections.size + archived_sections.size > 0 ? "listbox" : "placeholder";
    }

    public void clean_up () {
        sections.notify["size"].disconnect (check_placeholder);
        archived_sections.notify["size"].disconnect (check_placeholder);
        sections_binder.unbind ();
        archived_binder.unbind ();
        sections.close ();
        archived_sections.close ();
    }
}
