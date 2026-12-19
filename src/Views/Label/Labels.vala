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

public class Views.Labels : Adw.Bin {
    private Layouts.HeaderBar headerbar;
    private Gtk.ListBox sources_listbox;

    public Gee.HashMap<string, Views.LabelSourceRow> sources_hashmap = new Gee.HashMap<string, Views.LabelSourceRow> ();
    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    ~Labels () {
        debug ("Destroying - Views.Labels\n");
    }

    construct {
        headerbar = new Layouts.HeaderBar () {
            title = Objects.Filters.Labels.get_default ().name
        };

        var view_setting_button = new Gtk.MenuButton () {
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            margin_end = 12,
            popover = build_view_setting_popover (),
            icon_name = "view-sort-descending-rtl-symbolic",
            css_classes = { "flat" },
            tooltip_text = _("View Option Menu")
        };

        headerbar.pack_end (view_setting_button);
        headerbar.open_window_view_id = Objects.Filters.Labels.get_default ().view_id;

        var title_icon = new Gtk.Image.from_icon_name (Objects.Filters.Labels.get_default ().icon_name) {
            pixel_size = 16,
            valign = CENTER,
            halign = CENTER,
            css_classes = { "view-icon" }
        };

        Util.get_default ().set_widget_color (Objects.Filters.Labels.get_default ().theme_color (), title_icon);
        signal_map[Services.EventBus.get_default ().theme_changed.connect (() => {
            Util.get_default ().set_widget_color (Objects.Filters.Labels.get_default ().theme_color (), title_icon);
        })] = Services.EventBus.get_default ();

        var title_label = new Gtk.Label (Objects.Filters.Labels.get_default ().name) {
            css_classes = { "font-bold", "title-2" },
            ellipsize = END,
            halign = START
        };

        var title_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        title_box.append (title_icon);
        title_box.append (title_label);

        sources_listbox = new Gtk.ListBox () {
            hexpand = true,
            valign = Gtk.Align.START,
            css_classes = { "listbox-background" }
        };

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12) {
            hexpand = true,
            vexpand = true,
            margin_start = 24,
            margin_end = 24
        };

        content_box.append (title_box);
        content_box.append (sources_listbox);

        var content_clamp = new Adw.Clamp () {
            maximum_size = 864,
            tightening_threshold = 600,
            margin_bottom = 64,
            child = content_box
        };

        var scrolled_window = new Gtk.ScrolledWindow () {
            hscrollbar_policy = Gtk.PolicyType.NEVER,
            hexpand = true,
            vexpand = true,
            child = content_clamp
        };

        var magic_button = new Widgets.MagicButton ();

        var content_overlay = new Gtk.Overlay () {
            hexpand = true,
            vexpand = true,
            child = scrolled_window
        };

        content_overlay.add_overlay (magic_button);

        var toolbar_view = new Adw.ToolbarView () {
            content = content_overlay
        };
        toolbar_view.add_top_bar (headerbar);

        child = toolbar_view;

        foreach (Objects.Source source in Services.Store.instance ().sources) {
            add_source_row (source);
        }

        signal_map[Services.Store.instance ().source_deleted.connect ((source) => {
            if (sources_hashmap.has_key (source.id)) {
                sources_hashmap.get (source.id).hide_destroy ();
            }
        })] = Services.Store.instance ();

        signal_map[Services.Store.instance ().source_added.connect (add_source_row)] = Services.Store.instance ();

        signal_map[scrolled_window.vadjustment.value_changed.connect (() => {
            headerbar.revealer_title_box (scrolled_window.vadjustment.value >= Constants.HEADERBAR_TITLE_SCROLL_THRESHOLD);            
        })] = scrolled_window.vadjustment;

        signal_map[magic_button.clicked.connect (() => {
            prepare_new_item ();
        })] = magic_button;
    }

    private void add_source_row (Objects.Source source) {
        if (!sources_hashmap.has_key (source.id)) {
            sources_hashmap[source.id] = new Views.LabelSourceRow (source);
            sources_listbox.append (sources_hashmap[source.id]);
        }
    }

    private Gtk.Popover build_view_setting_popover () {
        var show_active_only_item = new Widgets.ContextMenu.MenuSwitch (_("Only Active Projects"), "funnel-outline-symbolic") {
            tooltip_text = _("Only show labels used by tasks in active (non-archived) projects")
        };
        show_active_only_item.active = Services.Settings.get_default ().settings.get_boolean ("labels-show-active-only");

        var remove_unused_item = new Widgets.ContextMenu.MenuItem (_("Remove Unused Labels…"), "user-trash-symbolic");
        remove_unused_item.add_css_class ("menu-item-danger");

        var menu_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_top = 3,
            margin_bottom = 3
        };
        menu_box.append (show_active_only_item);
        menu_box.append (new Widgets.ContextMenu.MenuSeparator ());
        menu_box.append (remove_unused_item);

        var popover = new Gtk.Popover () {
            has_arrow = false,
            position = Gtk.PositionType.BOTTOM,
            child = menu_box,
            width_request = 250
        };

        signal_map[show_active_only_item.activate_item.connect (() => {
            Services.Settings.get_default ().settings.set_boolean ("labels-show-active-only", show_active_only_item.active);
        })] = show_active_only_item;

        signal_map[remove_unused_item.clicked.connect (remove_unused_labels)] = remove_unused_item;

        return popover;
    }

    private void remove_unused_labels () {
        var unused_labels = new Gee.HashMap<string, Objects.Label> ();
        var checks = new Gee.HashMap<string, Gtk.CheckButton> ();

        var labels_listbox = new Gtk.ListBox () {
            css_classes = { "boxed-list" },
            selection_mode = NONE,
            valign = START,
            margin_start = 3,
            margin_end = 3,
            margin_top = 3,
            margin_bottom = 3
        };

        foreach (Objects.Source source in Services.Store.instance ().sources) {
            if (source.source_type == SourceType.TODOIST || !source.is_visible) {
                continue;
            }

            string account_text = source.subheader_text != ""
                ? "%s · %s".printf (source.display_name, source.subheader_text)
                : source.display_name;

            foreach (Objects.Label label in Services.Store.instance ().get_unused_labels (source.id)) {
                unused_labels[label.id] = label;

                var check = new Gtk.CheckButton () {
                    active = true,
                    valign = Gtk.Align.CENTER
                };
                checks[label.id] = check;

                var tag_icon = new Gtk.Image.from_icon_name ("tag-outline-symbolic") {
                    css_classes = { "icon-color" },
                    valign = Gtk.Align.CENTER
                };
                Util.get_default ().set_widget_color (Util.get_default ().get_color (label.color), tag_icon);

                var row = new Adw.ActionRow () {
                    title = label.name,
                    subtitle = account_text,
                    use_markup = false,
                    activatable_widget = check
                };
                row.add_prefix (check);
                row.add_prefix (tag_icon);
                labels_listbox.append (row);
            }
        }

        if (unused_labels.size <= 0) {
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("No unused labels"))
            );
            return;
        }

        var dialog = new Adw.AlertDialog (
            "",
            _("These labels aren't used by any task, including completed tasks. The selected ones will be deleted. This can not be undone")
        ) {
            extra_child = new Gtk.ScrolledWindow () {
                hscrollbar_policy = Gtk.PolicyType.NEVER,
                propagate_natural_height = true,
                max_content_height = 320,
                child = labels_listbox
            }
        };

        dialog.add_response ("cancel", _("Cancel"));
        dialog.add_response ("remove", _("Remove"));
        dialog.set_response_appearance ("remove", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.default_response = "cancel";
        dialog.close_response = "cancel";

        update_remove_unused_dialog (dialog, checks);

        unowned Adw.AlertDialog dialog_ref = dialog;
        foreach (var check in checks.values) {
            check.toggled.connect (() => {
                update_remove_unused_dialog (dialog_ref, checks);
            });
        }

        dialog.response.connect ((response) => {
            if (response == "remove") {
                int removed = 0;

                foreach (var entry in checks.entries) {
                    if (entry.value.active) {
                        Services.Store.instance ().delete_label (unused_labels[entry.key]);
                        removed++;
                    }
                }

                Services.EventBus.get_default ().send_toast (
                    Util.get_default ().create_toast (
                        ngettext ("%d label removed", "%d labels removed", removed).printf (removed)
                    )
                );
            }

            checks.clear ();
        });

        dialog.present ((Gtk.Window) get_root ());
    }

    private void update_remove_unused_dialog (Adw.AlertDialog dialog, Gee.HashMap<string, Gtk.CheckButton> checks) {
        int selected = 0;
        foreach (var check in checks.values) {
            if (check.active) {
                selected++;
            }
        }

        dialog.heading = selected > 0
            ? ngettext ("Remove %d Unused Label?", "Remove %d Unused Labels?", selected).printf (selected)
            : _("Remove Unused Labels?");
        dialog.set_response_enabled ("remove", selected > 0);
    }

    public void prepare_new_item (string content = "") {
        var dialog = new Dialogs.QuickAdd ();
        dialog.update_content (content);
        dialog.present (this);
    }

    public void clean_up () {
        foreach (var row in Util.get_default ().get_children (sources_listbox)) {
            ((Views.LabelSourceRow) row).clean_up ();   
        }

        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        headerbar.clean_up ();
    }
}
