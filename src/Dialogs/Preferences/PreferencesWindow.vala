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

public class Dialogs.Preferences.PreferencesWindow : Adw.PreferencesDialog {
    public Gee.HashMap<ulong, weak GLib.Object> signal_map = new Gee.HashMap<ulong, weak GLib.Object> ();
    private Gee.HashMap<string, Dialogs.Preferences.Pages.BasePage> page_map = new Gee.HashMap<string, Dialogs.Preferences.Pages.BasePage> ();
    private Gtk.ShortcutController shortcut_controller;

    public PreferencesWindow () {
        Object (
            content_width: 450,
            content_height: 600
        );
    }

    ~PreferencesWindow () {
        debug ("Destroying - Dialogs.Preferences.PreferencesWindow\n");
    }

    construct {
        var page = new Adw.PreferencesPage ();
        page.title = _("Preferences");
        page.name = "preferences";
        page.icon_name = "applications-system-symbolic";

        // Accounts
        var accounts_row = new Adw.ActionRow ();
        accounts_row.activatable = true;
        accounts_row.add_prefix (generate_icon ("cloud-outline-thick-symbolic"));
        accounts_row.add_suffix (generate_icon ("go-next-symbolic"));
        accounts_row.title = _("Accounts");
        update_accounts_subtitle (accounts_row);

        var store = Services.Store.instance ();
        signal_map[store.source_added.connect (() => {
            update_accounts_subtitle (accounts_row);
        })] = store;
        signal_map[store.source_deleted.connect (() => {
            update_accounts_subtitle (accounts_row);
        })] = store;

        signal_map[accounts_row.activated.connect (() => {
            push_subpage (build_page ("accounts"));
        })] = accounts_row;

        var accounts_group = new Adw.PreferencesGroup ();
        accounts_group.add (accounts_row);

        page.add (accounts_group);

        // Personalization
        var home_page_row = new Adw.ActionRow () {
            activatable = true,
            title = _("Home View"),
            subtitle = _("Set the view shown at first launch")
        };
        home_page_row.add_prefix (generate_icon ("go-home-symbolic"));
        home_page_row.add_suffix (generate_icon ("go-next-symbolic"));
        
        signal_map[home_page_row.activated.connect (() => {
            push_subpage (build_page ("home-view"));
        })] = home_page_row;


        var general_row = new Adw.ActionRow ();
        general_row.activatable = true;
        general_row.add_prefix (generate_icon ("settings-symbolic"));
        general_row.add_suffix (generate_icon ("go-next-symbolic"));
        general_row.title = _("General");
        general_row.subtitle = _("Tasks, reminders, dates and system");

        signal_map[general_row.activated.connect (() => {
            push_subpage (build_page ("general-page"));
        })] = general_row;


        var sidebar_row = new Adw.ActionRow ();
        sidebar_row.activatable = true;
        sidebar_row.add_prefix (generate_icon ("dock-left-symbolic"));
        sidebar_row.add_suffix (generate_icon ("go-next-symbolic"));
        sidebar_row.title = _("Sidebar");
        sidebar_row.subtitle = _("Customize your sidebar");

        signal_map[sidebar_row.activated.connect (() => {
            push_subpage (build_page ("sidebar-page"));
        })] = sidebar_row;

        var appearance_row = new Adw.ActionRow ();
        appearance_row.activatable = true;
        appearance_row.add_prefix (generate_icon ("color-symbolic"));
        appearance_row.add_suffix (generate_icon ("go-next-symbolic"));
        appearance_row.title = _("Appearance");
        appearance_row.subtitle = Util.get_default ().get_theme_name ();

        signal_map[appearance_row.activated.connect (() => {
            push_subpage (build_page ("appearance"));
        })] = appearance_row;

#if WITH_EVOLUTION
        var calendar_events_row = new Adw.ActionRow () {
            activatable = true,
            title = _("Calendar Events"),
            subtitle = _("Manage which calendars are shown")
        };
        calendar_events_row.add_prefix (generate_icon ("month-symbolic"));
        calendar_events_row.add_suffix (generate_icon ("go-next-symbolic"));

        signal_map[calendar_events_row.activated.connect (() => {
            push_subpage (build_page ("calendar-events"));
        })] = calendar_events_row;
#endif

        var quick_add_row = new Adw.ActionRow ();
        quick_add_row.activatable = true;
        quick_add_row.add_prefix (generate_icon ("tab-new-symbolic"));
        quick_add_row.add_suffix (generate_icon ("go-next-symbolic"));
        quick_add_row.title = _("Quick Add");
        quick_add_row.subtitle = _("Add tasks from anywhere");

        signal_map[quick_add_row.activated.connect (() => {
            push_subpage (build_page ("quick-add"));
        })] = quick_add_row;

        var backups_row = new Adw.ActionRow ();
        backups_row.activatable = true;
        backups_row.add_prefix (generate_icon ("arrow3-down-symbolic"));
        backups_row.add_suffix (generate_icon ("go-next-symbolic"));
        backups_row.title = _("Backups");
        backups_row.subtitle = _("Back up or migrate from Planner");

        var tutorial_row = new Adw.ActionRow ();
        tutorial_row.activatable = true;
        tutorial_row.add_prefix (generate_icon ("rescue-symbolic"));
        tutorial_row.title = _("Create Tutorial Project");
        tutorial_row.subtitle = _("Learn the app step by step with a short tutorial project");

        var personalization_group = new Adw.PreferencesGroup ();
        personalization_group.add (home_page_row);
        personalization_group.add (general_row);
        personalization_group.add (sidebar_row);
        personalization_group.add (appearance_row);
#if WITH_EVOLUTION
        personalization_group.add (calendar_events_row);
#endif
        personalization_group.add (quick_add_row);
        personalization_group.add (backups_row);
        personalization_group.add (tutorial_row);

        page.add (personalization_group);

        var supporting_us_row = new Adw.ActionRow ();
        supporting_us_row.activatable = true;
        supporting_us_row.add_prefix (generate_icon ("heart-outline-thick-symbolic"));
        supporting_us_row.add_suffix (generate_icon ("external-link-symbolic"));
        supporting_us_row.title = _("Donate");
        supporting_us_row.subtitle = _("Want to buy me a drink?");

        signal_map[supporting_us_row.activated.connect (() => {
            try {
                AppInfo.launch_default_for_uri (Constants.DONATE_URL, null);
            } catch (Error e) {
                warning ("%s\n", e.message);
            }
        })] = supporting_us_row;

        var issue_row = new Adw.ActionRow ();
        issue_row.activatable = true;
        issue_row.add_prefix (generate_icon ("lightbulb-symbolic"));
        issue_row.add_suffix (generate_icon ("external-link-symbolic"));
        issue_row.title = _("Report Issue or Request Feature");
        issue_row.subtitle = _("Share bugs or ideas on GitHub");

        signal_map[issue_row.activated.connect (() => {
            try {
                AppInfo.launch_default_for_uri (Constants.ISSUE_URL, null);
            } catch (Error e) {
                warning ("%s\n", e.message);
            }
        })] = issue_row;

        var translation_row = new Widgets.TranslationRow ();
        translation_row.icon_name = "language-symbolic";
        setup_visibility_detection (translation_row);
        
        var click_gesture = new Gtk.GestureClick ();
        translation_row.add_controller (click_gesture);
        
        signal_map[click_gesture.pressed.connect (() => {
            try {
                AppInfo.launch_default_for_uri (Constants.WEBLATE_URL, null);
            } catch (Error e) {
                warning ("%s\n", e.message);
            }
        })] = click_gesture;

        var collaboration_group = new Adw.PreferencesGroup ();
        collaboration_group.title = _("Get Involved");

        collaboration_group.add (supporting_us_row);
        collaboration_group.add (issue_row);
        collaboration_group.add (translation_row);

        page.add (collaboration_group);

        var privacy_group = new Adw.PreferencesGroup ();
        privacy_group.title = _("Privacy");

        var privacy_policy_row = new Adw.ActionRow ();
        privacy_policy_row.activatable = true;
        privacy_policy_row.add_prefix (generate_icon ("shield-safe-symbolic"));
        privacy_policy_row.add_suffix (generate_icon ("external-link-symbolic"));
        privacy_policy_row.title = _("Privacy Policy");
        privacy_policy_row.subtitle = _("We have nothing on you");

        var delete_row = new Adw.ActionRow ();
        delete_row.activatable = true;
        delete_row.add_prefix (generate_icon ("user-trash-symbolic"));
        delete_row.title = _("Delete App Data");
        delete_row.add_css_class ("error");

        privacy_group.add (privacy_policy_row);
        privacy_group.add (delete_row);

        page.add (privacy_group);

        var reach_us_box = new Gtk.Box (HORIZONTAL, 12) {
            halign = CENTER,
            homogeneous = true,
            margin_top = 6
        };
        reach_us_box.append (build_reach_us_button (
            "mail-symbolic", _("Contact Us"), _("Request a feature or ask us anything"),
            "mailto:%s".printf (Constants.CONTACT_US)
        ));
        reach_us_box.append (build_reach_us_button (
            "external-link-symbolic", _("Mastodon"), _("Share some love"), Constants.MASTODON_URL
        ));
        reach_us_box.append (build_reach_us_button (
            "chat-bubble-text-symbolic", _("Tweet Us"), _("Share some love"), Constants.TWITTER_URL
        ));
        reach_us_box.append (build_reach_us_button (
            "navigate-symbolic", _("Discord"), _("Discuss and share your feedback"), Constants.DISCORD_URL
        ));

        var version_label = new Gtk.Label ("Planify %s".printf (Build.DISPLAY_VERSION)) {
            halign = CENTER,
            margin_top = 12,
            selectable = true,
            css_classes = { "caption", "dimmed" }
        };

        var reach_us_group = new Adw.PreferencesGroup ();
        reach_us_group.add (reach_us_box);
        reach_us_group.add (version_label);

        page.add (reach_us_group);

        signal_map[tutorial_row.activated.connect (() => {
            Util.get_default ().create_tutorial_project ();
            add_toast (Util.get_default ().create_toast (_("A tutorial project has been created")));
        })] = tutorial_row;

        signal_map[backups_row.activated.connect (() => {
            push_subpage (build_page ("backups-page"));
        })] = backups_row;

        signal_map[privacy_policy_row.activated.connect (() => {
            try {
                AppInfo.launch_default_for_uri (Constants.PRIVACY_POLICY_URL, null);
            } catch (Error e) {
                warning ("%s\n", e.message);
            }
        })] = privacy_policy_row;

        signal_map[delete_row.activated.connect (() => {
            Util.get_default ().clear_database (_("Delete All Data?"),
                                                _("Deletes all your lists, tasks, and reminders irreversibly"),
                                                Planify.instance.main_window, () => {
                close ();
                Planify.instance.recreate_main_window ();
            });
        })] = delete_row;

        add (page);
        Services.EventBus.get_default ().disconnect_typing_accel ();

        var shortcut = new Gtk.Shortcut (new Gtk.KeyvalTrigger (Gdk.Key.Escape, 0), new Gtk.CallbackAction ((widget, args) => {
            close ();
            return true;
        }));

        shortcut_controller = new Gtk.ShortcutController ();
        shortcut_controller.add_shortcut (shortcut);
        add_controller (shortcut_controller);

        closed.connect (() => {
            clean_up ();
            Services.EventBus.get_default ().connect_typing_accel ();
        });
    }

    private void update_accounts_subtitle (Adw.ActionRow row) {
        int count = 0;
        foreach (Objects.Source source in Services.Store.instance ().sources) {
            if (source.source_type != SourceType.LOCAL) {
                count++;
            }
        }

        if (count == 0) {
            row.subtitle = _("Sync your favorite to-do providers");
        } else {
            row.subtitle = ngettext ("%d account connected", "%d accounts connected", count).printf (count);
        }
    }

    private Gtk.Button build_reach_us_button (string icon_name, string label, string description, string uri) {
        var icon = new Adw.Bin () {
            halign = CENTER,
            css_classes = { "reach-us-icon" },
            child = new Gtk.Image.from_icon_name (icon_name) {
                pixel_size = 16
            }
        };

        var content = new Gtk.Box (VERTICAL, 6);
        content.append (icon);
        content.append (new Gtk.Label (label) {
            wrap = true,
            wrap_mode = Pango.WrapMode.WORD_CHAR,
            justify = Gtk.Justification.CENTER,
            css_classes = { "caption" }
        });

        var button = new Gtk.Button () {
            child = content,
            tooltip_text = description,
            css_classes = { "flat", "reach-us-button" }
        };

        signal_map[button.clicked.connect (() => {
            try {
                AppInfo.launch_default_for_uri (uri, null);
            } catch (Error e) {
                warning ("%s\n", e.message);
            }
        })] = button;

        return button;
    }

    private Gtk.Widget generate_icon (string icon_name, int size = 16) {
        return new Gtk.Image.from_icon_name (icon_name) {
                   pixel_size = size
        };
    }

    private Adw.NavigationPage ? build_page (string page) {
        if (page_map.has_key (page)) {
            return page_map[page];
        }
        
        switch (page) {
            case "accounts":
                page_map[page] = new Dialogs.Preferences.Pages.Accounts (this);
                break;
            case "home-view":
                page_map[page] = new Dialogs.Preferences.Pages.HomeView (this);
                break;
            case "appearance":
                page_map[page] = new Dialogs.Preferences.Pages.Appearance (this);
                break;
            case "backups-page":
                page_map[page] = new Dialogs.Preferences.Pages.Backup (this);
                break;
            case "sidebar-page":
                page_map[page] = new Dialogs.Preferences.Pages.Sidebar (this);
                break;
#if WITH_EVOLUTION
            case "calendar-events":
                page_map[page] = new Dialogs.Preferences.Pages.CalendarEvents (this);
                break;
#endif
            case "general-page":
                page_map[page] = new Dialogs.Preferences.Pages.General (this);
                break;
            case "quick-add":
                page_map[page] = new Dialogs.Preferences.Pages.QuickAdd (this);
                break;
            default:
                warning ("The page %s does not exist\n", page);
                return null;
        }

        return page_map[page];
    }

    public void show_page (string page_key) {
        var page = build_page (page_key);
        if (page != null) {
            push_subpage (page);
        }
    }

    public void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();

        if (shortcut_controller != null) {
            remove_controller (shortcut_controller);
            shortcut_controller = null;
        }

        foreach (Dialogs.Preferences.Pages.BasePage page in page_map.values) {
            page.clean_up ();
        }

        page_map.clear ();
    }

    private void setup_visibility_detection (Widgets.TranslationRow translation_row) {
        translation_row.load_translation_data.begin ();
        
        translation_row.map.connect (() => {
            Timeout.add (1500, () => {
                translation_row.trigger_animation ();
                return false;
            });
        });
    }
}
