/*
 * Copyright © 2025 Alain M. (https://github.com/alainm23/planify)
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

public class Dialogs.Preferences.Pages.SourceView : Dialogs.Preferences.Pages.BasePage {
    public Objects.Source source { get; construct; }

    private bool cert_has_changes = false;

    public SourceView (Adw.PreferencesDialog preferences_dialog, Objects.Source source) {
        Object (
            preferences_dialog: preferences_dialog,
            source: source,
            title: _("Source")
        );
    }

    ~SourceView () {
        debug ("Destroying Dialogs.Preferences.Pages.SourceView\n");
    }

    construct {
        var avatar = new Adw.Avatar (84, source.user_displayname, true);

        if (source.source_type == SourceType.TODOIST || source.source_type == SourceType.GOOGLE_TASKS) {
            var file = File.new_for_path (Util.get_default ().get_avatar_path (source.avatar_path));
            if (file.query_exists ()) {
                var image = new Gtk.Image.from_file (file.get_path ());
                avatar.custom_image = image.get_paintable ();
            } else if (source.source_type == SourceType.GOOGLE_TASKS) {
                Services.GoogleTasks.get_default ().download_avatar.begin (source, (obj, res) => {
                    if (Services.GoogleTasks.get_default ().download_avatar.end (res)) {
                        avatar.custom_image = new Gtk.Image.from_file (file.get_path ()).get_paintable ();
                    }
                });
            }
        }

        var user_label = new Gtk.Label (source.user_displayname) {
            margin_top = 12,
            css_classes = { "title-1" }
        };

        var email_label = new Gtk.Label (source.user_email) {
            css_classes = { "dimmed" },
            margin_top = 6,
            visible = source.user_email != null && source.user_email != ""
        };

        var user_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            margin_top = 24
        };
        user_box.append (avatar);
        user_box.append (user_label);
        user_box.append (email_label);

        if (source.source_type == SourceType.CALDAV) {
            var url_label = new Gtk.Label (source.caldav_data.server_url) {
                css_classes = { "dimmed" }
            };
            user_box.append (url_label);
        }

        var display_entry = new Adw.EntryRow () {
            title = _("Display Name"),
            text = source.display_name,
            show_apply_button = true
        };

        var sync_server_row = new Adw.SwitchRow ();
        sync_server_row.title = _("Sync Server");
        sync_server_row.subtitle =
            _(
                "Activate this setting so that Planify automatically synchronizes with your account every 15 minutes");
        sync_server_row.active = source.sync_server;

        var last_sync_label = new Gtk.Label (
            Utils.Datetime.get_relative_date_from_date (
                new GLib.DateTime.from_iso8601 (
                    source.last_sync, new GLib.TimeZone.local ()
                )
            )
        );

        var last_sync_row = new Adw.ActionRow ();
        last_sync_row.activatable = false;
        last_sync_row.title = _("Last Sync");
        last_sync_row.add_suffix (last_sync_label);

        var default_group = new Adw.PreferencesGroup () {
            margin_top = 24
        };

        default_group.add (display_entry);

        var sync_group = new Adw.PreferencesGroup () {
            margin_top = 12
        };

        if (source.source_type != SourceType.LOCAL) {
            sync_group.add (sync_server_row);
            sync_group.add (last_sync_row);
        }

        Adw.PreferencesGroup? cert_group = null;
        if (source.source_type == SourceType.CALDAV) {
            cert_group = create_certificate_group ();
        }

        if (source.source_type == SourceType.CALDAV && source.caldav_data.caldav_type == CalDAVType.NEXTCLOUD) {
            var deck_row = new Adw.SwitchRow () {
                title = _("Nextcloud Deck"),
                subtitle = _("Sync boards and cards from Nextcloud Deck"),
                active = source.caldav_data.use_deck
            };

            var deck_group = new Adw.PreferencesGroup () {
                margin_top = 12
            };
            deck_group.add (deck_row);

            var deck_spinner = new Adw.Spinner () {
                valign = Gtk.Align.CENTER,
                visible = false
            };
            deck_row.add_suffix (deck_spinner);

            bool reverting_deck = false;

            deck_row.notify["active"].connect (() => {
                if (reverting_deck) {
                    return;
                }

                if (deck_row.active) {
                    deck_spinner.visible = true;
                    deck_row.sensitive = false;

                    Services.Deck.Core.get_default ().probe.begin (source, (obj, res) => {
                        bool available = Services.Deck.Core.get_default ().probe.end (res);

                        deck_spinner.visible = false;
                        deck_row.sensitive = true;

                        if (available) {
                            source.caldav_data.use_deck = true;
                            Services.Store.instance ().update_source (source);
                            Services.CalDAV.Core.get_default ().sync.begin (source);
                        } else {
                            reverting_deck = true;
                            deck_row.active = false;
                            reverting_deck = false;
                            popup_toast (_("Nextcloud Deck is not available on this server"));
                        }
                    });
                } else {
                    source.caldav_data.use_deck = false;
                    Services.Store.instance ().update_source (source);
                    foreach (var project in Services.Store.instance ().get_projects_by_source (source.id)) {
                        if (project.is_deck) {
                            Services.Store.instance ().delete_project (project);
                        }
                    }
                }
            });

            var delete_button = new Adw.ButtonRow () {
                title = _("Delete Source")
            };
            delete_button.add_css_class ("destructive-action");

            var delete_group = new Adw.PreferencesGroup ();
            delete_group.add (delete_button);

            var delete_spinner = new Adw.Spinner () {
                valign = CENTER,
                halign = CENTER,
                height_request = 32,
                width_request = 32
            };

            var delete_stack = new Gtk.Stack () {
                margin_top = 24
            };
            delete_stack.add_child (delete_group);
            delete_stack.add_child (delete_spinner);

            var main_content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
                vexpand = true,
                hexpand = true
            };
            main_content.append (user_box);
            main_content.append (default_group);
            main_content.append (deck_group);
            main_content.append (sync_group);
            if (cert_group != null) {
                main_content.append (cert_group);
            }
            main_content.append (delete_stack);

            var content_clamp = new Adw.Clamp () {
                maximum_size = 600,
                margin_start = 24,
                margin_end = 24,
                margin_bottom = 24,
                child = main_content
            };

            var scrolled_window = new Gtk.ScrolledWindow () {
                hexpand = true,
                vexpand = true,
                hscrollbar_policy = Gtk.PolicyType.NEVER,
                vscrollbar_policy = Gtk.PolicyType.AUTOMATIC,
                child = content_clamp
            };

            var toolbar_view = new Adw.ToolbarView () {
                content = scrolled_window
            };
            toolbar_view.add_top_bar (new Adw.HeaderBar ());
            child = toolbar_view;

            signal_map[delete_button.activated.connect (() => {
                var dialog = new Adw.AlertDialog (
                    _("Delete Source?"),
                    _("This can not be undone")
                );
                dialog.add_response ("cancel", _("Cancel"));
                dialog.add_response ("delete", _("Delete"));
                dialog.close_response = "cancel";
                dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
                dialog.present (Planify._instance.main_window);
                dialog.response.connect ((response) => {
                    if (response == "delete") {
                        delete_stack.visible_child = delete_spinner;
                        source.delete_source.begin ();
                    }
                });
            })] = delete_button;
        } else {
            var delete_button = new Adw.ButtonRow () {
                title = _("Delete Source")
            };
            delete_button.add_css_class ("destructive-action");

            var delete_group = new Adw.PreferencesGroup ();
            delete_group.add (delete_button);

            var delete_spinner = new Adw.Spinner () {
                valign = CENTER,
                halign = CENTER,
                height_request = 32,
                width_request = 32
            };

            var delete_stack = new Gtk.Stack () {
                margin_top = 24
            };
            delete_stack.add_child (delete_group);
            delete_stack.add_child (delete_spinner);

            var main_content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
                vexpand = true,
                hexpand = true
            };

            if (source.source_type != SourceType.LOCAL) {
                main_content.append (user_box);
            }
            main_content.append (default_group);
            if (source.source_type != SourceType.LOCAL) {
                main_content.append (sync_group);
                if (cert_group != null) {
                    main_content.append (cert_group);
                }
                main_content.append (delete_stack);
            }

            var content_clamp = new Adw.Clamp () {
                maximum_size = 600,
                margin_start = 24,
                margin_end = 24,
                margin_bottom = 24,
                child = main_content
            };

            var scrolled_window = new Gtk.ScrolledWindow () {
                hexpand = true,
                vexpand = true,
                hscrollbar_policy = Gtk.PolicyType.NEVER,
                vscrollbar_policy = Gtk.PolicyType.AUTOMATIC,
                child = content_clamp
            };

            var toolbar_view = new Adw.ToolbarView () {
                content = scrolled_window
            };
            toolbar_view.add_top_bar (new Adw.HeaderBar ());
            child = toolbar_view;

            signal_map[delete_button.activated.connect (() => {
                string current_inbox_id = Services.Settings.get_default ().settings.get_string ("local-inbox-project-id");
                Objects.Project? current_inbox = Services.Store.instance ().get_project (current_inbox_id);

                if (current_inbox != null && current_inbox.source_id == source.id) {
                    show_inbox_warning_dialog ();
                    return;
                }

                var dialog = new Adw.AlertDialog (
                    _("Delete Source?"),
                    _("This can not be undone")
                );
                dialog.add_response ("cancel", _("Cancel"));
                dialog.add_response ("delete", _("Delete"));
                dialog.close_response = "cancel";
                dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
                dialog.present (Planify._instance.main_window);
                dialog.response.connect ((response) => {
                    if (response == "delete") {
                        delete_stack.visible_child = delete_spinner;
                        source.delete_source.begin ();
                    }
                });
            })] = delete_button;
        }

        signal_map[sync_server_row.notify["active"].connect (() => {
            source.sync_server = sync_server_row.active;
            source.save ();
            if (source.sync_server) {
                source.run_server ();
            } else {
                source.remove_sync_server ();
            }
        })] = sync_server_row;

        signal_map[display_entry.apply.connect (() => {
            source.display_name = display_entry.text;
            source.save ();
        })] = display_entry;

        signal_map[source.deleted.connect (() => {
            preferences_dialog.pop_subpage ();
        })] = source;

        destroy.connect (() => {
            clean_up ();
        });
    }

    private void update_apply_button (Widgets.ClientCertificateRow cert_row, Adw.ButtonRow apply_button) {
        apply_button.visible = cert_has_changes && (cert_row.expanded || !cert_row.enable_expansion);
    }

    private Adw.PreferencesGroup create_certificate_group () {
        var cert_row = new Widgets.ClientCertificateRow ();
        cert_row.set_certificate (
            source.caldav_data.client_cert_data,
            source.caldav_data.client_cert_format,
            source.caldav_data.client_cert_password
        );

        var apply_button = new Adw.ButtonRow () {
            title = _("Apply Certificate"),
            visible = false
        };
        apply_button.add_css_class ("suggested-action");

        var cert_group = new Adw.PreferencesGroup () {
            margin_top = 12
        };
        cert_group.add (cert_row);
        cert_group.add (apply_button);

        signal_map[cert_row.changed.connect (() => {
            cert_has_changes = true;
            update_apply_button (cert_row, apply_button);
        })] = cert_row;

        signal_map[cert_row.notify["expanded"].connect (() => {
            update_apply_button (cert_row, apply_button);
        })] = cert_row;

        signal_map[apply_button.activated.connect (() => {
            string new_data = cert_row.has_certificate ? cert_row.cert_data : "";
            string new_format = cert_row.has_certificate ? cert_row.cert_format : "";
            string new_password = cert_row.has_certificate ? cert_row.cert_password : "";

            if (new_data != "") {
                try {
                    Objects.SourceCalDAVData.build_client_certificate (new_data, new_format, new_password);
                } catch (Error e) {
                    popup_toast (_("Invalid certificate: %s").printf (e.message));
                    return;
                }
            }

            source.caldav_data.client_cert_data = new_data;
            source.caldav_data.client_cert_format = new_format;
            source.caldav_data.client_cert_password = new_password;
            source.save ();

            Services.CalDAV.Core.get_default ().remove_client (source.id);
            Services.Deck.Core.get_default ().remove_client (source.id);

            popup_toast (new_data != "" ? _("Client certificate updated") : _("Client certificate removed"));

            cert_has_changes = false;
            update_apply_button (cert_row, apply_button);
        })] = apply_button;

        return cert_group;
    }

    private void show_inbox_warning_dialog () {
        var dialog = new Adw.AlertDialog (
            _("Cannot Delete This Source"),
            _("This source contains your current Inbox project. Please change your Inbox project first.")
        );

        dialog.add_response ("cancel", _("Cancel"));
        dialog.add_response ("change", _("Change Inbox"));
        dialog.set_response_appearance ("change", Adw.ResponseAppearance.SUGGESTED);
        dialog.set_default_response ("change");
        dialog.set_close_response ("cancel");

        dialog.choose.begin (Planify._instance.main_window, null, (obj, res) => {
            string response = dialog.choose.end (res);
            if (response == "change") {
                preferences_dialog.push_subpage (new Dialogs.Preferences.Pages.InboxPage (preferences_dialog));
            }
        });
    }
}
