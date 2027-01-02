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

public class Util : GLib.Object {
    public delegate void DatabaseClearedFunc ();
    private const string[] DATE_PARSER_LANGUAGES = { "en", "es" };
    
    private static Util? _instance;
    public static Util get_default () {
        if (_instance == null) {
            _instance = new Util ();
        }

        return _instance;
    }

    /*
    *  Colors Utils
    */

    private Gee.HashMap<string, Objects.Color>? colors;
    public Gee.HashMap<string, Objects.Color> get_colors () {
        if (colors == null) {
            colors = new Gee.HashMap<string, Objects.Color> ();

            colors.set ("berry_red", new Objects.Color (30, _("Berry Red"), "berry_red", "#c42d78"));
            colors.set ("red", new Objects.Color (31, _("Red"), "red", "#e23d3d"));
            colors.set ("orange", new Objects.Color (32, _("Orange"), "orange", "#ff8a2a"));
            colors.set ("yellow", new Objects.Color (33, _("Yellow"), "yellow", "#f5c400"));
            colors.set ("olive_green", new Objects.Color (34, _("Olive Green"), "olive_green", "#9cab3a"));
            colors.set ("lime_green", new Objects.Color (35, _("Lime Green"), "lime_green", "#70c741"));
            colors.set ("green", new Objects.Color (36, _("Green"), "green", "#27983a"));
            colors.set ("mint_green", new Objects.Color (37, _("Mint Green"), "mint_green", "#55cbb0"));
            colors.set ("teal", new Objects.Color (38, _("Teal"), "teal", "#1492b2"));
            colors.set ("sky_blue", new Objects.Color (39, _("Sky Blue"), "sky_blue", "#139ef7"));
            colors.set ("light_blue", new Objects.Color (40, _("Light Blue"), "light_blue", "#7fb9e8"));
            colors.set ("blue", new Objects.Color (41, _("Blue"), "blue", "#3c6dff"));
            colors.set ("grape", new Objects.Color (42, _("Grape"), "grape", "#7b44e6"));
            colors.set ("violet", new Objects.Color (43, _("Violet"), "violet", "#a02adb"));
            colors.set ("lavender", new Objects.Color (44, _("Lavender"), "lavender", "#d89ae8"));
            colors.set ("magenta", new Objects.Color (45, _("Magenta"), "magenta", "#d6458d"));
            colors.set ("salmon", new Objects.Color (46, _("Salmon"), "salmon", "#f77c70"));
            colors.set ("charcoal", new Objects.Color (47, _("Charcoal"), "charcoal", "#666666"));
            colors.set ("grey", new Objects.Color (48, _("Grey"), "grey", "#a0a0a0"));
            colors.set ("taupe", new Objects.Color (49, _("Taupe"), "taupe", "#b99780"));

        }

        return colors;
    }

    public string get_color_name (string key) {
        return get_colors ().get (key).name;
    }

    public string get_color (string ? key) {
        if (key == null || key == "") {
            return "#1e63ec";
        }
        
        if (get_colors ().has_key (key)) {
            return get_colors ().get (key).hexadecimal;
        }

        var rgba = new Gdk.RGBA ();
        if (rgba.parse (key)) {
            return key;
        }

        return "#1e63ec";
    }

    public string get_random_color () {
        string returned = "berry_red";
        int random = GLib.Random.int_range (30, 50);
        foreach (var entry in get_colors ().entries) {
            if (entry.value.id == random) {
                returned = entry.key;
            }
        }

        return returned;
    }

    // Providers
    private Gee.HashMap<string, Gtk.CssProvider>? providers;
    public void set_widget_color (string ? color, Gtk.Widget ? widget) {
        if (color == null || color == "" || widget == null) {
            return;
        }
        
        if (providers == null) {
            providers = new Gee.HashMap<string, Gtk.CssProvider> ();
        }
 
        if (!providers.has_key (color)) {
            string style = """
                @define-color colorAccent %s;
                @define-color accent_color %s;
            """.printf (color, color);

            var style_provider = new Gtk.CssProvider ();
            style_provider.load_from_string (style);

            providers[color] = style_provider;
        }

        unowned Gtk.StyleContext style_context = widget.get_style_context ();
        style_context.add_provider (providers[color], Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
    }

    public void set_widget_priority (int priority, Gtk.Widget widget) {
        widget.remove_css_class ("priority-1-color");
        widget.remove_css_class ("priority-2-color");
        widget.remove_css_class ("priority-3-color");
        widget.remove_css_class ("priority-4-color");

        if (priority == Constants.PRIORITY_1) {
            widget.add_css_class ("priority-1-color");
        } else if (priority == Constants.PRIORITY_2) {
            widget.add_css_class ("priority-2-color");
        } else if (priority == Constants.PRIORITY_3) {
            widget.add_css_class ("priority-3-color");
        } else if (priority == Constants.PRIORITY_4) {
            widget.add_css_class ("priority-4-color");
        }
    }

    public void download_profile_image (string id, string avatar_url) {
        if (id == null) {
            return;
        }
        
        var file_path = File.new_for_path (get_avatar_path (id));
        var file_from_uri = File.new_for_uri (avatar_url);

        if (!file_path.query_exists ()) {
            MainLoop loop = new MainLoop ();

            file_from_uri.copy_async.begin (file_path, 0, Priority.DEFAULT, null, (current_num_bytes, total_num_bytes) => {}, (obj, res) => {
                try {
                    if (file_from_uri.copy_async.end (res)) {
                        // Services.EventBus.get_default ().avatar_downloaded ();
                    }
                } catch (Error e) {
                    debug ("Error: %s\n", e.message);
                }

                loop.quit ();
            });

            loop.run ();
        }
    }

    public string get_avatar_path (string id) {
        return GLib.Path.build_filename (
            Environment.get_user_data_dir () + "/io.github.alainm23.planify", id + ".jpg"
        );
    }

    public string generate_id (Objects.BaseObject? base_object = null) {
        if (base_object == null) {
            return Uuid.string_random ();
        }

        var collection = Services.Store.instance ().get_collection_by_type (base_object);
        var id = Uuid.string_random ();

        if (check_id_exists (collection, id)) {
            return generate_id (base_object);
        }

        return id;
    }

    private bool check_id_exists (Gee.ArrayList<Objects.BaseObject> items, string id) {
        bool returned = false;
        foreach (Objects.BaseObject base_object in items) {
            if (base_object.id == id) {
                returned = true;
                break;
            }
        }

        return returned;
    }

    public string generate_string () {
        return generate_id ();
    }

    public string get_encode_text (string text) {
        return text.replace ("&", "%26").replace ("#", "%23");
    }

    // "Style · Colors", e.g. "System · Planify".
    public string get_theme_name () {
        var settings = Services.Settings.get_default ().settings;

        string style = _("Light");
        if (settings.get_boolean ("system-appearance")) {
            style = _("System");
        } else if (settings.get_boolean ("dark-mode")) {
            style = _("Dark");
        }

        string colors = "Planify";
        if (settings.get_boolean ("use-adwaita-colors")) {
            colors = _("Adwaita");
        } else if (settings.get_enum ("appearance") == 2 && is_dark_mode_active ()) {
            // The blue theme is only used in the dark style.
            colors = _("Planify Blue");
        }

        return "%s · %s".printf (style, colors);
    }

    public static string get_user_language () {
        string[] languages = Intl.get_language_names ();
        
        if (languages.length > 0) {
            string lang = languages[0];
            
            if ("_" in lang) {
                lang = lang.split ("_")[0];
            } else if ("." in lang) {
                lang = lang.split (".")[0];
            }
            
            return lang.down ();
        }
        
        return "en";
    }

    public static string get_date_parser_language () {
        string lang = get_user_language ();
        return lang in DATE_PARSER_LANGUAGES ? lang : "en";
    }

    public string get_badge_name () {
        string returned = "";
        int badge_count = Services.Settings.get_default ().settings.get_enum ("badge-count");
        
        switch (badge_count) {
            case 0:
                returned = _("None");
                break;
            case 1:
                returned = _("Inbox");
                break;
            case 2:
                returned = _("Today");
                break;
            case 3:
                returned = _("Today + Inbox");
                break;
        }

        return returned;
    }

    public string get_accent_color () {
        if (Services.Settings.get_default ().settings.get_boolean ("use-system-accent")) {
            if (Adw.StyleManager.get_default ().get_system_supports_accent_colors ()) {
                var rgba = Adw.StyleManager.get_default ().get_accent_color_rgba ();
                return "#%02x%02x%02x".printf (
                    (uint) (rgba.red * 255),
                    (uint) (rgba.green * 255),
                    (uint) (rgba.blue * 255)
                );
            }
        }
        return Constants.DEFAULT_ACCENT_COLOR;
    }

    private Gtk.CssProvider ? theme_provider = null;

    public bool is_dark_mode_active () {
        if (Services.Settings.get_default ().settings.get_boolean ("system-appearance")) {
            return ColorSchemeSettings.Settings.get_default ().prefers_color_scheme ==
                   ColorSchemeSettings.Settings.ColorScheme.DARK;
        }

        return Services.Settings.get_default ().settings.get_boolean ("dark-mode");
    }

    public void update_theme () {
        Appearance appearance_mode = Appearance.parse (Services.Settings.get_default ().settings.get_enum ("appearance"));
        bool dark_mode = is_dark_mode_active ();
        bool adwaita_colors = Services.Settings.get_default ().settings.get_boolean ("use-adwaita-colors");

        string accent_color = get_accent_color ();

        string window_bg_color = "";
        string popover_bg_color = "";
        string sidebar_bg_color = "";
        string item_border_color = "";
        string upcoming_bg_color = "";
        string upcoming_fg_color = "";
        string selected_color = "";
        string card_bg_color = "";

        if (adwaita_colors) {
            // Keep libadwaita's surfaces; derive Planify's tokens from its foreground.
            item_border_color = "alpha(@window_fg_color, 0.15)";
            upcoming_bg_color = "alpha(@window_fg_color, 0.08)";
            upcoming_fg_color = "@window_fg_color";
            selected_color = "alpha(@window_fg_color, 0.1)";
        } else if (dark_mode) {
            // "appearance" only picks the dark palette; an old "Light" value means the regular one.
            if (appearance_mode != Appearance.DARK_BLUE) {
                window_bg_color = "#181818";
                popover_bg_color = "#202020";
                sidebar_bg_color = "#1f1f1f";
                item_border_color = "#3a3a3a";
                upcoming_bg_color = "#2d2d2d";
                upcoming_fg_color = "#f0f0f0";
                selected_color = "#2e3a46";
                card_bg_color = "#222222";
            } else {
                window_bg_color = "#0C0D12";
                popover_bg_color = "#16171D";
                sidebar_bg_color = "#14151a";
                item_border_color = "#2d2f35";
                upcoming_bg_color = "#2a2d34";
                upcoming_fg_color = "#e6e9ef";
                selected_color = "#2a303a";
                card_bg_color = "#1E2026";
            }
        } else {
            window_bg_color = "#f9f9f9";
            popover_bg_color = "#ffffff";
            sidebar_bg_color = "#f3f4f6";
            item_border_color = "#dcdfe3";
            upcoming_bg_color = "#f0f1f3";
            upcoming_fg_color = "#2d2e32";
            selected_color = "#dbeafe";
            card_bg_color = "#ffffff";
        }

        Adw.StyleManager.get_default ().color_scheme = dark_mode ? Adw.ColorScheme.FORCE_DARK : Adw.ColorScheme.FORCE_LIGHT;

        string css = """
            @define-color item_border_color %s;
            @define-color upcoming_bg_color %s;
            @define-color upcoming_fg_color %s;
            @define-color selected_color %s;
            @define-color accent_color %s;
            @define-color accent_bg_color %s;
        """.printf (
            item_border_color,
            upcoming_bg_color,
            upcoming_fg_color,
            selected_color,
            accent_color,
            accent_color
        );

        if (!adwaita_colors) {
            css += """
                @define-color window_bg_color %s;
                @define-color popover_bg_color %s;
                @define-color sidebar_bg_color %s;
                @define-color card_bg_color %s;
            """.printf (
                window_bg_color,
                popover_bg_color,
                sidebar_bg_color,
                card_bg_color
            );
        }

        // Replace the previous provider so earlier overrides don't linger.
        if (theme_provider != null) {
            Gtk.StyleContext.remove_provider_for_display (Gdk.Display.get_default (), theme_provider);
        }

        theme_provider = new Gtk.CssProvider ();
        theme_provider.load_from_string (css);

        Gtk.StyleContext.add_provider_for_display (
            Gdk.Display.get_default (), theme_provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        );

        Services.EventBus.get_default ().theme_changed ();
    }

    private Gtk.CssProvider? font_scale_provider = null;

    public void update_font_scale () {
        // Only the window: popovers inherit its size, so scaling them too would apply the scale twice.
        string _css = """
            window {
                font-size: %s%%;
            }
        """;

        if (font_scale_provider == null) {
            font_scale_provider = new Gtk.CssProvider ();
            Gtk.StyleContext.add_provider_for_display ( // vala-lint=deprecated
                Gdk.Display.get_default (), font_scale_provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
            );
        }

        string scale = (100 * Services.Settings.get_default ().get_double ("font-scale")).to_string ();
        font_scale_provider.load_from_string (_css.printf (scale));
    }

    /**
    * Replaces all line breaks with a space and
    * replaces multiple spaces with a single one.
    */
    
    private GLib.Regex line_break_to_space_regex = null;
    public string line_break_to_space (string str) {
        if (line_break_to_space_regex == null) {
            try {
                line_break_to_space_regex = new GLib.Regex ("(^\\s+|\\s+$|\n|\\s\\s+)");
            } catch (GLib.RegexError e) {
                critical (e.message);
            }
        }

        try {
            return line_break_to_space_regex.replace (str, str.length, 0, " ");
        } catch (GLib.RegexError e) {
            warning (e.message);
        }

        return str;
    }

    private Gtk.MediaFile? _audio_media = null;

    public void play_audio () {
        _audio_media = Gtk.MediaFile.for_resource ("/io/github/alainm23/planify/success.ogg");
        _audio_media.loop = false;
        _audio_media.notify["ended"].connect (() => {
            _audio_media = null;
        });
        _audio_media.play ();
    }    

    public bool is_input_valid (Gtk.Entry entry) {
        return entry.get_text_length () > 0;
    }

    public bool is_text_valid (string text) {
        return text.length > 0;
    }

    public string get_short_name (string name, int size = Constants.SHORT_NAME_SIZE) {
        string returned = name;
        
        int char_count = name.char_count ();
        if (char_count > size) {
            returned = name.substring (0, name.index_of_nth_char (size)) + "…";
        }

        return returned;
    }

    // on_cleared: restarts the window instead of asking the user to start Planify again.
    public void clear_database (string title, string message, Gtk.Window window, owned DatabaseClearedFunc? on_cleared = null) {
        var dialog = new Adw.AlertDialog (title, message);

        dialog.body_use_markup = true;
        dialog.add_response ("cancel", _("Cancel"));
        dialog.add_response ("delete", _("Delete All"));
        dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present (window);

        dialog.response.connect ((response) => {
            if (response != "delete") {
                return;
            }

            Services.Database.get_default ().clear_database ();
            Services.Settings.get_default ().reset_settings ();

            if (on_cleared == null) {
                show_alert_destroy (window);
                return;
            }

            Services.Store.instance ().clear ();
            on_cleared ();
        });
    }

    public void show_alert_destroy (Gtk.Window window) {
        var dialog = new Adw.AlertDialog (null, _("Process completed, you need to start Planify again."));

        dialog.add_response ("ok", _("Ok"));
        dialog.present (window);

        dialog.response.connect ((response) => {
            window.destroy ();
        });
    }



    public int get_default_priority () {
        int default_priority = Services.Settings.get_default ().settings.get_enum ("default-priority");
        int returned = 1;

        if (default_priority == 0) {
            returned = 4;
        } else if (default_priority == 1) {
            returned = 3;
        } else if (default_priority == 2) {
            returned = 2;
        } else if (default_priority == 3) {
            returned = 1;
        }

        return returned;
    }

    public int to_caldav_priority (int priority) {
        int returned = 1;

        if (priority == 4) {
            returned = 1;
        } else if (priority == 3) {
            returned = 5;
        } else if (priority == 2) {
            returned = 9;
        } else {
            returned = 0;
        }

        return returned;
    }

    /*
    *   Theme Utils
    */

    public bool is_dark_theme () {
        return Services.Settings.get_default ().settings.get_boolean ("dark-mode");
    }

    public bool is_flatpak () {
        var is_flatpak = Environment.get_variable ("FLATPAK_ID");
        if (is_flatpak != null) {
            return true;
        }
    
        return false;
    }
    
    public List<Gtk.ListBoxRow> get_children (Gtk.ListBox list) {
        List<Gtk.ListBoxRow> response = new List<Gtk.ListBoxRow> ();

        Gtk.ListBoxRow item_row = null;
        var row_index = 0;

        do {
            item_row = list.get_row_at_index (row_index);

            if (item_row != null) {
                response.append (item_row);
            }

            row_index++;
        } while (item_row != null);

        return response;
    }

    public List<Gtk.FlowBoxChild> get_flowbox_children (Gtk.FlowBox list) {
        List<Gtk.FlowBoxChild> response = new List<Gtk.FlowBoxChild> ();

        Gtk.FlowBoxChild item_row = null;
        var row_index = 0;

        do {
            item_row = list.get_child_at_index (row_index);

            if (item_row != null) {
                response.append (item_row);
            }

            row_index++;
        } while (item_row != null);

        return response;
    }

    public Adw.Toast create_toast (string title, uint timeout = 2, Adw.ToastPriority priority = Adw.ToastPriority.NORMAL) {
        var toast = new Adw.Toast (title);
        toast.timeout = timeout;
        toast.priority = priority;

        return toast;
    }

    public Objects.Source create_local_source () {
        Objects.Source local_source = new Objects.Source ();
        local_source.id = SourceType.LOCAL.to_string ();
        local_source.source_type = SourceType.LOCAL;
        local_source.display_name = _("On This Computer");
        Services.Store.instance ().insert_source (local_source);
        return local_source;
    }

    public Objects.Project create_inbox_project () {
        Objects.Project inbox_project = new Objects.Project ();
        inbox_project.source_id = SourceType.LOCAL.to_string ();
        inbox_project.id = Util.get_default ().generate_id (inbox_project);
        inbox_project.name = _("Inbox");
        inbox_project.inbox_project = true;
        inbox_project.color = "blue";

        Services.Store.instance ().insert_project (inbox_project);
        Services.Settings.get_default ().settings.set_string ("local-inbox-project-id", inbox_project.id);

        return inbox_project;
    }

    public void create_tutorial_project () {
        Objects.Project project = new Objects.Project ();
        project.id = Util.get_default ().generate_id (project);
        project.source_id = SourceType.LOCAL.to_string ();
        project.icon_style = ProjectIconStyle.EMOJI;
        project.emoji = "🚀️";
        project.name = _("Meet Planify");
        project.color = "blue";
        project.show_completed = true;
        project.description = _("This project shows you everything you need to know to hit the ground running. Don’t hesitate to play around with it – you can always recreate it from Preferences.");

        Services.Store.instance ().insert_project (project);

        var item_01 = new Objects.Item ();
        item_01.id = Util.get_default ().generate_id (item_01);
        item_01.project_id = project.id;
        item_01.content = _("Tap this task");
        item_01.description = _("You're looking at a to-do! Complete it by tapping the checkbox on the left. ");

        var item_02 = new Objects.Item ();
        item_02.id = Util.get_default ().generate_id (item_02);
        item_02.project_id = project.id;
        item_02.content = _("Create a new task");
        item_02.description = _("Now it's your turn! Tap the '+' button at the bottom of your project, enter a task description, and tap the 'Add Task' button.");

        var item_03 = new Objects.Item ();
        item_03.id = Util.get_default ().generate_id (item_03);
        item_03.project_id = project.id;
        item_03.content = _("Plan this to-do for today or later");
        item_03.description = _("Tap the calendar button at the bottom to decide when to complete this to-do.");

        var item_04 = new Objects.Item ();
        item_04.id = Util.get_default ().generate_id (item_04);
        item_04.project_id = project.id;
        item_04.content = _("Reorder your to-dos");
        item_04.description = _("To reorder your list, tap and hold a to-do, then drag it to where it should go.");

        var item_05 = new Objects.Item ();
        item_05.id = Util.get_default ().generate_id (item_05);
        item_05.project_id = project.id;
        item_05.content = _("Create a project");
        item_05.description = _("Organize your to-dos better! Go to the left panel and click the '+' button in the 'On This Computer' section and add a project of your own.");

        var item_06 = new Objects.Item ();
        item_06.id = Util.get_default ().generate_id (item_06);
        item_06.project_id = project.id;
        item_06.content = _("You’re done!");
        item_06.description = _("""That’s all you really need to know. Feel free to start adding your own projects and to-dos.
You can come back to this project later to learn the advanced features below.
We hope you’ll enjoy using Planify!""");

        project.add_item_if_not_exists (item_01);
        project.add_item_if_not_exists (item_02);
        project.add_item_if_not_exists (item_03);
        project.add_item_if_not_exists (item_04);
        project.add_item_if_not_exists (item_05);
        project.add_item_if_not_exists (item_06);

        var section_01 = new Objects.Section ();
        section_01.id = Util.get_default ().generate_id (section_01);
        section_01.project_id = project.id;
        section_01.name = _("Tune your setup");

        project.add_section_if_not_exists (section_01);

        var item_02_01 = new Objects.Item ();
        item_02_01.id = Util.get_default ().generate_id (item_02_01);
        item_02_01.project_id = project.id;
        item_02_01.section_id = section_01.id;
        item_02_01.content = _("Show your calendar events");
        item_02_01.description = _("You can display your system's calendar events in Planify. Go to 'Preferences' 🡒 General 🡒 Calendar Events to turn it on.");

        var item_02_02 = new Objects.Item ();
        item_02_02.id = Util.get_default ().generate_id (item_02_02);
        item_02_02.project_id = project.id;
        item_02_02.section_id = section_01.id;
        item_02_02.content = _("Enable synchronization with third-party services");
        item_02_02.description = _("Planify not only creates tasks locally, but can also synchronize with your Todoist account. Go to 'Preferences' 🡒 'Accounts'.");

        section_01.add_item_if_not_exists (item_02_01);
        section_01.add_item_if_not_exists (item_02_02);

        var section_02 = new Objects.Section ();
        section_02.id = Util.get_default ().generate_id (section_01);
        section_02.project_id = project.id;
        section_02.name = _("Boost your productivity");

        project.add_section_if_not_exists (section_02);

        var item_03_01 = new Objects.Item ();
        item_03_01.id = Util.get_default ().generate_id (item_03_01);
        item_03_01.project_id = project.id;
        item_03_01.section_id = section_02.id;
        item_03_01.content = _("Drag the plus button!");
        item_03_01.description = _("That blue button you see at the bottom of each screen is more powerful than it looks: it's made to move! Drag it up to create a task wherever you want.");

        var item_03_02 = new Objects.Item ();
        item_03_02.id = Util.get_default ().generate_id (item_03_02);
        item_03_02.project_id = project.id;
        item_03_02.section_id = section_02.id;
        item_03_02.content = _("Add labels to your tasks!");
        item_03_02.description = _("Labels help you organize and categorize your tasks. To add a label, click the label button at the bottom.");

        var item_03_03 = new Objects.Item ();
        item_03_03.id = Util.get_default ().generate_id (item_03_03);
        item_03_03.project_id = project.id;
        item_03_03.section_id = section_02.id;
        item_03_03.content = _("Set timely reminders!");
        item_03_03.description = _("Get notified about important tasks or events. Tap the clock button below to add a reminder.");
        
        section_02.add_item_if_not_exists (item_03_01);
        section_02.add_item_if_not_exists (item_03_02);
        section_02.add_item_if_not_exists (item_03_03);
    }

    public void create_default_labels () {
        var label_01 = new Objects.Label ();
        label_01.id = Util.get_default ().generate_id (label_01);
        label_01.source_id = SourceType.LOCAL.to_string ();
        label_01.name = _("💼️Work");
        label_01.color = "taupe";

        var label_02 = new Objects.Label ();
        label_02.id = Util.get_default ().generate_id (label_02);
        label_02.source_id = SourceType.LOCAL.to_string ();
        label_02.name = _("🎒️School");
        label_02.color = "berry_red";

        var label_03 = new Objects.Label ();
        label_03.id = Util.get_default ().generate_id (label_03);
        label_03.source_id = SourceType.LOCAL.to_string ();
        label_03.name = _("👉️Delegated");
        label_03.color = "yellow";

        var label_04 = new Objects.Label ();
        label_04.id = Util.get_default ().generate_id (label_04);
        label_04.source_id = SourceType.LOCAL.to_string ();
        label_04.name = _("🏡️Home");
        label_04.color = "lime_green";

        var label_05 = new Objects.Label ();
        label_05.id = Util.get_default ().generate_id (label_05);
        label_05.source_id = SourceType.LOCAL.to_string ();
        label_05.name = _("🏃‍♀️️Follow Up");
        label_05.color = "grey";

        Services.Store.instance ().insert_label (label_01);
        Services.Store.instance ().insert_label (label_02);
        Services.Store.instance ().insert_label (label_03);
        Services.Store.instance ().insert_label (label_04);
        Services.Store.instance ().insert_label (label_05);
    }

    public string markup_accel_tooltip (string description, string accel) {
        return "%s\n%s".printf (description, """<span weight="600" size="smaller" alpha="75%">%s</span>""".printf (accel));
    }

    public string markup_accels_tooltip (string description, string[] accels) {
        string result = "%s\n".printf (description);

        for (int index = 0; index < accels.length; index++) {
            string accel = """<span weight="600" size="smaller" alpha="75%">%s</span>""".printf (accels[index]);

            if (index < accels.length - 1) {
                result += accel + ", ";
            } else {
                result += accel;
            }
        }

        return result;
    }

    public static int compare_versions (string a, string b) {
        string[] parts_a = a.strip ().replace ("v", "").split (".");
        string[] parts_b = b.strip ().replace ("v", "").split (".");
        int length = int.max (parts_a.length, parts_b.length);

        for (int i = 0; i < length; i++) {
            int value_a = i < parts_a.length ? int.parse (parts_a[i]) : 0;
            int value_b = i < parts_b.length ? int.parse (parts_b[i]) : 0;

            if (value_a != value_b) {
                return value_a > value_b ? 1 : -1;
            }
        }

        return 0;
    }

    // Empty or broken JSON gives an empty object.
    public static Json.Object parse_json_object (string? text) {
        if (text == null || text == "") {
            return new Json.Object ();
        }

        try {
            var root = Json.from_string (text);
            if (root != null && root.get_node_type () == Json.NodeType.OBJECT) {
                return root.get_object ();
            }

            warning ("Stored JSON is not an object");
        } catch (Error e) {
            warning ("Stored JSON can't be read: %s", e.message);
        }

        return new Json.Object ();
    }

    public static string generate_extra_data (string ical_url, string etag, string data) {
        var builder = new Json.Builder ();
        builder.begin_object ();

        builder.set_member_name ("ical_url");
        builder.add_string_value (ical_url);

        builder.set_member_name ("etag");
        builder.add_string_value (etag);
        
        builder.set_member_name ("calendar-data");
        builder.add_string_value (data);

        builder.end_object ();

        Json.Generator generator = new Json.Generator ();
        Json.Node root = builder.get_root ();
        generator.set_root (root);
        return generator.to_data (null);
    }

    public async void move_backend_type_item (Objects.Item item, Objects.Project target_project, string parent_id = "", bool notify = true) {
        if (item.project.is_deck || target_project.is_deck) {
            item.loading = false;
            item.sensitive = true;

            if (notify) {
                Services.EventBus.get_default ().send_toast (
                    create_toast (_("Moving tasks to or from a Nextcloud Deck board isn't supported yet"), 3)
                );
            }

            return;
        }

        var new_item = item.duplicate ();
        new_item.project_id = target_project.id;
        new_item.parent_id = parent_id;

        item.loading = true;
        item.sensitive = false;

        if (target_project.source_type == SourceType.LOCAL) {
            new_item.id = Util.get_default ().generate_id (new_item);
            yield add_final_duplicate_item (new_item, item, notify);
        } else if (target_project.source_type == SourceType.TODOIST) {
            HttpResponse response = yield Services.Todoist.get_default ().add (new_item);
            item.loading = false;

            if (response.status) {
                new_item.id = response.data;
                yield add_final_duplicate_item (new_item, item, notify);
            }
        } else if (target_project.source_type == SourceType.CALDAV) {
            new_item.id = Util.get_default ().generate_id (new_item);

            var caldav_client = Services.CalDAV.Core.get_default ().get_client (new_item.project.source);
            HttpResponse response = yield caldav_client.add_item (new_item);
            item.loading = false;

            if (response.status) {
                yield add_final_duplicate_item (new_item, item, notify);
            }
        } else if (target_project.source_type == SourceType.GOOGLE_TASKS) {
            var parent_item = Services.Store.instance ().get_item (new_item.parent_id);
            if (parent_item != null && parent_item.has_parent) {
                new_item.parent_id = parent_item.parent_id;
            }

            HttpResponse response = yield Services.GoogleTasks.get_default ().add_task (new_item);
            item.loading = false;
            item.sensitive = true;

            if (response.status) {
                yield add_final_duplicate_item (new_item, item, notify);
            } else {
                Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            }
        }
    }

    public async void add_final_duplicate_item (Objects.Item new_item, Objects.Item item, bool notify = true) {
        if (new_item.has_parent) {
            new_item.parent.add_item_if_not_exists (new_item);
        } else {
            new_item.project.add_item_if_not_exists (new_item);
        }

        foreach (Objects.Reminder reminder in item.reminders) {
            var _reminder = reminder.duplicate ();
            _reminder.id = Util.get_default ().generate_id (_reminder);
            _reminder.item_id = new_item.id;
            new_item.add_reminder_if_not_exists (_reminder);
        }

        foreach (Objects.Attachment attachment in item.attachments) {
            var _attachment = attachment.duplicate ();
            _attachment.id = Util.get_default ().generate_id ();
            _attachment.item_id = new_item.id;
            new_item.add_attachment_if_not_exists (_attachment);
        }

        foreach (Objects.Item subitem in item.items) {
            yield move_backend_type_item (subitem, new_item.project, new_item.id, false);
        }

        if (notify) {
            Services.EventBus.get_default ().send_toast (
                create_toast (_("Moved to %s").printf (GLib.Markup.escape_text (new_item.project.name)))
            );
        }

        item.delete_item ();
    }

    // keep_order: copies inside a duplicated section, project or parent keep the original order.
    public async void duplicate_item (Objects.Item item, string project_id, string section_id = "", string parent_id = "",
                                      bool notify = true, bool keep_order = false) {
        var new_item = item.duplicate ();
        new_item.project_id = project_id;
        new_item.section_id = section_id;
        new_item.parent_id = parent_id;
        new_item.child_order = keep_order ? item.child_order : get_new_child_order (new_item);
        new_item.just_duplicated = !keep_order;

        item.loading = true;
        item.sensitive = false;

        if (new_item.project.source_type == SourceType.LOCAL) {
            new_item.id = Util.get_default ().generate_id (new_item);

            item.loading = false;
            item.sensitive = true;

            yield insert_duplicate_item (new_item, item, notify);
        } else if (new_item.project.source_type == SourceType.TODOIST) {
            HttpResponse response = yield Services.Todoist.get_default ().add (new_item);
            
            item.loading = false;
            item.sensitive = true;

            if (response.status) {
                new_item.id = response.data;
                yield insert_duplicate_item (new_item, item, notify);
            }
        } else if (new_item.project.source_type == SourceType.GOOGLE_TASKS) {
            HttpResponse response = yield Services.GoogleTasks.get_default ().add_task (new_item);

            item.loading = false;
            item.sensitive = true;

            if (response.status) {
                yield insert_duplicate_item (new_item, item, notify);
            } else {
                Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            }
        } else if (new_item.project.source_type == SourceType.CALDAV) {
            new_item.id = Util.get_default ().generate_id (new_item);
            var caldav_client = Services.CalDAV.Core.get_default ().get_client (new_item.project.source);
            HttpResponse response = yield caldav_client.add_item (new_item);
            
            item.loading = false;
            item.sensitive = true;

            if (response.status) {
                yield insert_duplicate_item (new_item, item, notify);
            }
        }
    }

    public int get_new_child_order (Objects.Item item) {
        Objects.BaseObject? container = null;
        if (item.parent_id != "") {
            container = Services.Store.instance ().get_item (item.parent_id);
        } else if (item.section_id != "") {
            container = item.section;
        } else {
            container = item.project;
        }

        if (container == null) {
            return 0;
        }

        var siblings = Services.Store.instance ().get_items_by_baseobject (container);
        if (siblings.size == 0) {
            return 1000;
        }

        int min_order = siblings[0].child_order;
        int max_order = siblings[0].child_order;
        foreach (Objects.Item sibling in siblings) {
            min_order = int.min (min_order, sibling.child_order);
            max_order = int.max (max_order, sibling.child_order);
        }

        return Services.Settings.get_default ().get_new_task_position () == NewTaskPosition.START
            ? min_order - 1000
            : max_order + 1000;
    }

    private async void insert_duplicate_item (Objects.Item new_item, Objects.Item item, bool notify = true) {
        if (new_item.has_parent) {
			new_item.parent.add_item_if_not_exists (new_item);
		} else {
            if (new_item.section_id != "") {
                new_item.section.add_item_if_not_exists (new_item);
            } else {
                new_item.project.add_item_if_not_exists (new_item);
            }
        }

        foreach (Objects.Reminder reminder in item.reminders) {
            var _reminder = reminder.duplicate ();
            _reminder.id = Util.get_default ().generate_id (_reminder);
            _reminder.item_id = new_item.id;
            new_item.add_reminder_if_not_exists (_reminder);
        }

        foreach (Objects.Attachment attachment in item.attachments) {
            var _attachment = attachment.duplicate ();
            _attachment.id = Util.get_default ().generate_id ();
            _attachment.item_id = new_item.id;
            new_item.add_attachment_if_not_exists (_attachment);
        }

        foreach (Objects.Item subitem in item.items) {
            yield duplicate_item (subitem, new_item.project_id, new_item.section_id, new_item.id, notify, true);
        }

        if (notify) {
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("Task duplicated"))
            );
        }
    }

    public async void duplicate_section (Objects.Section section, string project_id, bool notify = true) {
        var new_section = section.duplicate ();
        new_section.project_id = project_id;

        section.loading = true;
        section.sensitive = false;

        if (new_section.project.source_type == SourceType.LOCAL) {
            new_section.id = Util.get_default ().generate_id (new_section);
            yield insert_duplicate_section (new_section, section, notify);
        } else if (new_section.project.source_type == SourceType.TODOIST) {
            HttpResponse response = yield Services.Todoist.get_default ().add (new_section);
            if (response.status) {
                new_section.id = response.data;
                yield insert_duplicate_section (new_section, section, notify);
            }
        } else if (new_section.project.source_type == SourceType.CALDAV && !new_section.project.is_deck) {
            new_section.id = Util.get_default ().generate_id (new_section);

            var caldav_client = Services.CalDAV.Core.get_default ().get_client (new_section.project.source);
            HttpResponse response = yield caldav_client.add_section (new_section);

            if (response.status) {
                yield insert_duplicate_section (new_section, section, notify);
            } else {
                section.loading = false;
                section.sensitive = true;
                Services.EventBus.get_default ().send_error_toast (response.error_code, response.error);
            }
        }
    }

    private async void insert_duplicate_section (Objects.Section new_section, Objects.Section section, bool notify = true) {
        new_section.project.add_section_if_not_exists (new_section);

        foreach (Objects.Item item in section.items) {
            yield duplicate_item (item, new_section.project_id, new_section.id, item.parent_id, false, true);
        }

        section.loading = false;
        section.sensitive = true;

        if (notify) {
            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("Section duplicated"))
            );
        }
    }

    public async void duplicate_project (Objects.Project project, string parent_id = "") {
        var new_project = project.duplicate ();
        new_project.parent_id = parent_id;

        project.loading = true;

        if (project.source_type == SourceType.LOCAL) {
            new_project.id = Util.get_default ().generate_id (new_project);
            Services.Store.instance ().insert_project (new_project);

            foreach (Objects.Item item in project.items) {
                yield duplicate_item (item, new_project.id, item.section_id, item.parent_id, false, true);
            }

            foreach (Objects.Section section in project.sections) {
                yield duplicate_section (section, new_project.id, false);
            }

            project.loading = false;

            Services.EventBus.get_default ().send_toast (
                Util.get_default ().create_toast (_("Project duplicated"))
            );
        } else if (project.source_type == SourceType.TODOIST) {            
            Services.Todoist.get_default ().duplicate_project.begin (project, (obj, res) => {
                project.loading = false;
                
                if (Services.Todoist.get_default ().duplicate_project.end (res).status) {
                    Services.Todoist.get_default ().sync.begin (project.source);
                }
            });
        } else if (project.source_type == SourceType.CALDAV) {
            new_project.id = Util.get_default ().generate_id (new_project);
            
            var caldav_client = Services.CalDAV.Core.get_default ().get_client (new_project.source);
            HttpResponse response = yield caldav_client.create_project (new_project);

            if (response.status) {
                Services.Store.instance ().insert_project (new_project);
            
                foreach (Objects.Item item in project.items) {
                    yield duplicate_item (item, new_project.id, "", item.parent_id, false, true);
                }

                if (!project.is_deck) {
                    foreach (Objects.Section section in project.sections) {
                        yield duplicate_section (section, new_project.id, false);
                    }
                }
    
                project.loading = false;
    
                Services.EventBus.get_default ().send_toast (
                    Util.get_default ().create_toast (_("Project duplicated"))
                );
            }
        }
    }

    public static int get_reminders_mm_offset () {
        int value = Services.Settings.get_default ().settings.get_enum ("automatic-reminders");
        int return_value = 0;

        switch (value) {
            case 0:
                return_value = 0;
                break;
            case 1:
                return_value = 10;
                break;
            case 2:
                return_value = 30;
                break;
            case 3:
                return_value = 45;
                break;
            case 4:
                return_value = 60;
                break;
            case 5:
                return_value = 120;
                break;
            case 6:
                return_value = 180;
                break;
        }

        return return_value;
    }

    public static string get_reminders_mm_offset_text (int value) {
        string return_value = "";

        switch (value) {
            case 0:
                return_value = _("At due time");
                break;
            case 10:
                return_value = _("10 minutes before");
                break;
            case 30:
                return_value = _("30 minutes before");
                break;
            case 45:
                return_value = _("45 minutes before");
                break;
            case 60:
                return_value = _("1 hour before");
                break;
            case 120:
                return_value = _("2 hours before");
                break;
            case 180:
                return_value = _("3 hours before");
                break;
        }

        return return_value;
    }

    // https://wiki.gnome.org/Projects/Vala/AsyncSamples#Async_sleep_example
    public static async void nap (uint interval, int priority = GLib.Priority.DEFAULT) {
        GLib.Timeout.add (interval, () => {
            nap.callback ();
            return false;
        }, priority);

        yield;
    }

    /**
     * Compares two items for a view that groups tasks by project: by project name, then by
     * project id so two projects sharing a name never interleave, and finally by priority
     * (highest first, ties broken by date added) inside a group.
     *
     * sort_order flips the grouping only. Priority stays highest first in both directions,
     * because the toggle controls the grouping, not the ranking inside it.
     */
    public int set_item_project_sort_func (Objects.Item item1, Objects.Item item2, SortOrderType sort_order) {
        // A project may be missing for an orphaned task, so fall back to empty values
        // rather than dereferencing null while sorting.
        Objects.Project ? project1 = item1.project;
        Objects.Project ? project2 = item2.project;

        int result = (project1 == null ? "" : project1.name).collate (
            project2 == null ? "" : project2.name
        );

        if (result == 0) {
            // Opaque identifiers: compare bytes, not locale collation.
            result = strcmp (
                project1 == null ? "" : project1.id,
                project2 == null ? "" : project2.id
            );
        }

        if (result != 0) {
            return sort_order == SortOrderType.ASC ? result : -result;
        }

        return set_item_sort_func (item1, item2, SortedByType.PRIORITY, SortOrderType.ASC);
    }

    public int set_item_sort_func (Objects.Item item1, Objects.Item item2, SortedByType sorted_by, SortOrderType sort_order) {
        int result = 0;
        
        if (sorted_by == SortedByType.MANUAL) {
            result = item1.child_order - item2.child_order;
        } else if (sorted_by == SortedByType.NAME) {
            result = strcmp (item1.content_sort_key, item2.content_sort_key);
        } else if (sorted_by == SortedByType.DUE_DATE) {
            if (item1.has_due && item2.has_due) {
                var date1 = item1.due.datetime;
                var date2 = item2.due.datetime;

                result = date1.compare (date2);
                if (result == 0) {
                    result = item2.priority - item1.priority;
                }
            } else if (!item1.has_due && item2.has_due) {
                result = 1;
            } else if (item1.has_due && !item2.has_due) {
                result = -1;
            }
        } else if (sorted_by == SortedByType.DEADLINE) {
            // Like the date: earliest deadline first, tasks without one at the end.
            if (item1.has_deadline && item2.has_deadline) {
                result = item1.deadline_datetime.compare (item2.deadline_datetime);
                if (result == 0) {
                    result = item2.priority - item1.priority;
                }
            } else if (!item1.has_deadline && item2.has_deadline) {
                result = 1;
            } else if (item1.has_deadline && !item2.has_deadline) {
                result = -1;
            }
        } else if (sorted_by == SortedByType.ADDED_DATE) {
            result = item1.added_datetime.compare (item2.added_datetime);
        } else if (sorted_by == SortedByType.UPDATED_DATE) {
            var date1 = item1.updated_at != "" ? item1.updated_datetime : item1.added_datetime;
            var date2 = item2.updated_at != "" ? item2.updated_datetime : item2.added_datetime;
            result = date1.compare (date2);
        } else if (sorted_by == SortedByType.PRIORITY) {
            result = item2.priority - item1.priority;
            if (result == 0) {
                result = item1.added_datetime.compare (item2.added_datetime);
            }
        }

        return sort_order == SortOrderType.ASC ? result : -result;
    }
}
