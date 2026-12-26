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

public class Layouts.SidebarSourceRow : Gtk.ListBoxRow {
    public Objects.Source source { get; construct; }

    private Layouts.HeaderItem group;
    private Gtk.Revealer main_revealer;
    private Models.StoreList projects;
    private Widgets.ListBoxBinder projects_binder;

    public SidebarSourceRow (Objects.Source source) {
        Object (
            source: source
        );
    }

    private Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();

    construct {
        css_classes = { "no-selectable", "no-padding" };

        group = new Layouts.HeaderItem (source.display_name) {
            reveal = true,
            show_separator = true,
            subheader_title = source.subheader_text
        };
        group.placeholder_message = _("No project available. Create one by clicking on the '+' button");
        group.margin_top = 12;

        if (source.source_type == SourceType.TODOIST || source.source_type == SourceType.CALDAV ||
            source.source_type == SourceType.GOOGLE_TASKS) {
            var sync_button = new Widgets.SyncButton () {
                reveal_child = true
            };
            group.add_widget_end (sync_button);

            sync_button.clicked.connect (() => {
                if (source.source_type == SourceType.TODOIST) {
                    if (source.needs_migration ()) {
                        var preferences_dialog = new Dialogs.Preferences.PreferencesWindow ();
                        preferences_dialog.show_page ("accounts");
                        preferences_dialog.present (Planify._instance.main_window);
                        return;
                    }
                    
                    Services.Todoist.get_default ().sync.begin (source);
                } else if (source.source_type == SourceType.CALDAV) {
                    Services.CalDAV.Core.get_default ().sync.begin (source);
                } else if (source.source_type == SourceType.GOOGLE_TASKS) {
                    Services.GoogleTasks.get_default ().sync.begin (source);
                }
            });

            signal_map[source.sync_started.connect (() => {
                sync_button.sync_started ();
            })] = source;

            signal_map[source.sync_finished.connect (() => {
                sync_button.sync_finished ();
            })] = source;

            signal_map[source.sync_failed.connect ((status) => {
                if (status != null) {
                    sync_button.sync_failed ("<b>%s</b>\n%s".printf (status.title, status.description));
                } else if (source.source_type == SourceType.TODOIST && source.needs_migration ()) {
                    sync_button.sync_failed ("<b>%s</b>\n%s".printf (
                        _("Account Migration Required"),
                        _("Todoist has updated their API. Please reconnect your account in Preferences to continue syncing.")
                    ));
                } else {
                    sync_button.sync_failed ();
                }
            })] = source;
        }

        var add_button = new Gtk.Button.from_icon_name ("plus-large-symbolic") {
            valign = Gtk.Align.CENTER,
            css_classes = { "flat", "header-item-button" },
            tooltip_text = _("Add Project")
        };

        group.add_widget_end (add_button);

        main_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = group
        };

        child = main_revealer;
        build_last_drag_and_drop ();

        Timeout.add (main_revealer.transition_duration, () => {
            main_revealer.reveal_child = source.is_visible;
            return GLib.Source.REMOVE;
        });

        var settings = Services.Settings.get_default ().settings;
        projects = new Models.StoreList (build_projects, { typeof (Objects.Project) });
        projects.refresh_on (settings, "changed::projects-sort-by");
        projects.refresh_on (settings, "changed::projects-ordered");
        projects_binder = new Widgets.ListBoxBinder (
            group.listbox, projects,
            (object) => new Layouts.ProjectRow ((Objects.Project) object),
            (row) => ((Layouts.ProjectRow) row).clean_up ()
        );

        signal_map[source.updated.connect (() => {
            group.header_title = source.display_name;
            main_revealer.reveal_child = source.is_visible;
        })] = source;

        add_button.clicked.connect (() => {
            prepare_new_project (source.id);
        });

        signal_map[Services.EventBus.get_default ().projects_drag_begin.connect ((source_id) => {
            if (source_id == source.id) {
                group.drop_target_end_revealer.reveal_child = true;
            }
        })] = Services.EventBus.get_default ();

        signal_map[Services.EventBus.get_default ().projects_drag_end.connect ((source_id) => {
            if (source_id == source.id) {
                group.drop_target_end_revealer.reveal_child = false;
            }
        })] = Services.EventBus.get_default ();
    }

    private Gee.ArrayList<GLib.Object> build_projects () {
        var projects = new Gee.ArrayList<GLib.Object> ();
        projects.add_all (Services.Store.instance ().get_projects_in_order (source.id));
        return projects;
    }

    private void prepare_new_project (string id) {
        var dialog = new Dialogs.Project.new (id);
        dialog.present (Planify._instance.main_window);
    }

    private void build_last_drag_and_drop () {
        var drop_order_target = new Gtk.DropTarget (typeof (Layouts.ProjectRow), Gdk.DragAction.MOVE);
        group.drop_target_end.add_controller (drop_order_target);

        drop_order_target.drop.connect ((value, x, y) => {
            if (!ViewWindow.same_window (this, value)) {
                return false;
            }

            var project = ((Layouts.ProjectRow) value).project;
            Services.EventBus.get_default ().projects_drag_end (project.source_id);
            Layouts.ProjectRow.place_project (project, "");
            return true;
        });
    }

    public void clean_up () {
        projects_binder.unbind ();
        projects.close ();
        foreach (var entry in signal_map.entries) {
            if (entry.value != null && GLib.SignalHandler.is_connected (entry.value, entry.key)) {
                entry.value.disconnect (entry.key);
            }
        }
        signal_map.clear ();
    }

}
