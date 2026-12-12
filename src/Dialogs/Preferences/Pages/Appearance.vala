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

/*
 * Style (System, Light or Dark), colors (Planify or Adwaita) and, for Planify's colors in
 * the dark style, the dark theme (Gray or Blue). They're stored in the existing keys:
 *   System → system-appearance; Light / Dark → dark-mode
 *   Planify / Adwaita → use-adwaita-colors; Gray / Blue → appearance (Dark / Dark Blue)
 */
public class Dialogs.Preferences.Pages.Appearance : Dialogs.Preferences.Pages.BasePage {
    private Adw.ToggleGroup style_group;
    private Adw.PreferencesGroup style_preferences_group;
    private Gtk.CheckButton planify_radio;
    private Gtk.CheckButton adwaita_radio;
    private Adw.PreferencesRow dark_themes_row;
    private Gtk.CheckButton gray_radio;
    private Gtk.CheckButton blue_radio;
    private Adw.Bin planify_dark_swatch;
    private Gtk.Switch system_accent_switch;
    private Adw.ActionRow system_accent_row;
    private Adw.Bin accent_dot;

    // Set while the controls are updated from the settings, so they don't write them back.
    private bool syncing = false;

    public Appearance (Adw.PreferencesDialog preferences_dialog) {
        Object (
            preferences_dialog: preferences_dialog,
            title: _("Appearance")
        );
    }

    ~Appearance () {
        debug ("Destroying - Dialogs.Preferences.Pages.Appearance\n");
    }

    construct {
        // Style
        style_group = new Adw.ToggleGroup () {
            hexpand = true
        };
        style_group.add (new Adw.Toggle () {
            name = "system",
            label = _("System")
        });
        style_group.add (new Adw.Toggle () {
            name = "light",
            label = _("Light")
        });
        style_group.add (new Adw.Toggle () {
            name = "dark",
            label = _("Dark")
        });

        style_preferences_group = new Adw.PreferencesGroup () {
            title = _("Style")
        };
        style_preferences_group.add (style_group);

        // Colors
        planify_radio = new Gtk.CheckButton () {
            valign = CENTER
        };

        adwaita_radio = new Gtk.CheckButton () {
            group = planify_radio,
            valign = CENTER
        };

        // Its dark swatch follows the dark theme picked in the Dark Theme row.
        planify_dark_swatch = new Adw.Bin () {
            css_classes = { "palette-swatch", "palette-planify-dark" }
        };

        var colors_group = new Adw.PreferencesGroup () {
            title = _("Colors")
        };
        // A Planify option, so it sits under Planify; shown only with Planify in the dark style.
        gray_radio = build_dark_theme_radio (_("Dark Gray"), "dark-mode.svg", null);
        blue_radio = build_dark_theme_radio (_("Dark Blue"), "blue-mode.svg", gray_radio);

        var dark_themes_box = new Gtk.Box (HORIZONTAL, 24) {
            halign = CENTER,
            margin_top = 9,
            margin_bottom = 9
        };
        dark_themes_box.append (gray_radio);
        dark_themes_box.append (blue_radio);

        dark_themes_row = new Adw.PreferencesRow () {
            activatable = false,
            child = dark_themes_box
        };

        colors_group.add (build_colors_row (
            "Planify", _("Planify's light and dark colors"),
            new Adw.Bin () { css_classes = { "palette-swatch", "palette-planify-light" } },
            planify_dark_swatch, planify_radio
        ));
        colors_group.add (dark_themes_row);
        colors_group.add (build_colors_row (
            _("Adwaita"), _("Standard GNOME colors"),
            new Adw.Bin () { css_classes = { "palette-swatch", "palette-adwaita-light" } },
            new Adw.Bin () { css_classes = { "palette-swatch", "palette-adwaita-dark" } },
            adwaita_radio
        ));

        // Accent color
        system_accent_switch = new Gtk.Switch () {
            valign = Gtk.Align.CENTER,
            active = Services.Settings.get_default ().settings.get_boolean ("use-system-accent")
        };

        system_accent_row = new Adw.ActionRow () {
            title = _("Use System Accent Color")
        };
        system_accent_row.add_prefix (new Gtk.Image.from_icon_name ("color-symbolic") {
            pixel_size = 16
        });

        // The system's accent color, shown while it's in use.
        accent_dot = new Adw.Bin () {
            valign = CENTER,
            margin_end = 6,
            css_classes = { "accent-dot" }
        };

        system_accent_row.set_activatable_widget (system_accent_switch);
        system_accent_row.add_suffix (accent_dot);
        system_accent_row.add_suffix (system_accent_switch);

        var accent_group = new Adw.PreferencesGroup () {
            title = _("Accent Color"),
            visible = Adw.StyleManager.get_default ().get_system_supports_accent_colors ()
        };
        accent_group.add (system_accent_row);

        // Font size
        var font_size_scale = new Gtk.Scale.with_range (HORIZONTAL, 0.5, 2, 0.1) {
            hexpand = true,
            draw_value = true,
            margin_top = 9,
            margin_bottom = 6,
            value_pos = RIGHT
        };
        font_size_scale.set_value (Services.Settings.get_default ().get_double ("font-scale"));
        font_size_scale.add_mark (1, LEFT, null);

        var font_size_box = new Gtk.Box (HORIZONTAL, 12) {
            valign = START,
            hexpand = true
        };
        font_size_box.append (new Gtk.Image.from_icon_name ("text-bold-symbolic") {
            pixel_size = 16,
            margin_start = 12
        });
        font_size_box.append (font_size_scale);
        font_size_box.append (new Gtk.Image.from_icon_name ("text-bold-symbolic") {
            pixel_size = 24,
            margin_end = 12
        });

        var font_size_row = new Adw.ActionRow () {
            activatable_widget = font_size_scale,
            child = font_size_box
        };

        var font_size_group = new Adw.PreferencesGroup () {
            title = _("Font Size"),
        };
        font_size_group.add (font_size_row);

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12) {
            margin_start = 12,
            margin_end = 12,
            margin_bottom = 12,
            margin_top = 6
        };
        content_box.append (style_preferences_group);
        content_box.append (colors_group);
        content_box.append (accent_group);
        content_box.append (font_size_group);

        var toolbar_view = new Adw.ToolbarView () {
            content = content_box
        };
        toolbar_view.add_top_bar (new Adw.HeaderBar ());

        child = toolbar_view;
        sync_from_settings ();

        signal_map[style_group.notify["active-name"].connect (on_style_selected)] = style_group;

        signal_map[planify_radio.notify["active"].connect (() => {
            on_colors_selected (planify_radio, false);
        })] = planify_radio;

        signal_map[adwaita_radio.notify["active"].connect (() => {
            on_colors_selected (adwaita_radio, true);
        })] = adwaita_radio;

        signal_map[gray_radio.notify["active"].connect (() => {
            on_dark_theme_selected (gray_radio, 1);
        })] = gray_radio;

        signal_map[blue_radio.notify["active"].connect (() => {
            on_dark_theme_selected (blue_radio, 2);
        })] = blue_radio;

        signal_map[system_accent_switch.notify["active"].connect (() => {
            Services.Settings.get_default ().settings.set_boolean ("use-system-accent",
                                                                    system_accent_switch.active);
            update_accent_info ();
        })] = system_accent_switch;

        var style_manager = Adw.StyleManager.get_default ();
        signal_map[style_manager.notify["accent-color"].connect (update_accent_info)] = style_manager;
        update_accent_info ();

        uint update_timeout_id = 0;
        signal_map[font_size_scale.value_changed.connect (() => {
            if (update_timeout_id != 0) {
                GLib.Source.remove (update_timeout_id);
            }

            update_timeout_id = Timeout.add (300, () => {
                update_timeout_id = 0;
                Services.Settings.get_default ().settings.set_double ("font-scale", font_size_scale.get_value ());
                return GLib.Source.REMOVE;
            });
        })] = font_size_scale;

        var settings = Services.Settings.get_default ().settings;
        signal_map[settings.changed["system-appearance"].connect (sync_from_settings)] = settings;
        signal_map[settings.changed["dark-mode"].connect (sync_from_settings)] = settings;
        signal_map[settings.changed["appearance"].connect (sync_from_settings)] = settings;
        signal_map[settings.changed["use-adwaita-colors"].connect (sync_from_settings)] = settings;

        var color_scheme_settings = ColorSchemeSettings.Settings.get_default ();
        signal_map[color_scheme_settings.notify["prefers-color-scheme"].connect (sync_from_settings)] = color_scheme_settings;
        signal_map[settings.changed["use-system-accent"].connect (() => {
            Util.get_default ().update_theme ();
        })] = settings;

        destroy.connect (() => {
            clean_up ();
        });
    }

    // @light_swatch and @dark_swatch preview the colors in light and in dark mode.
    private Adw.ActionRow build_colors_row (string title, string subtitle, Gtk.Widget light_swatch,
                                            Gtk.Widget dark_swatch, Gtk.CheckButton radio) {
        var preview = new Gtk.Box (HORIZONTAL, 0) {
            valign = CENTER,
            overflow = Gtk.Overflow.HIDDEN,
            css_classes = { "palette-preview" }
        };
        preview.append (light_swatch);
        preview.append (dark_swatch);

        var row = new Adw.ActionRow () {
            title = title,
            subtitle = subtitle,
            activatable_widget = radio
        };
        row.add_prefix (preview);
        row.add_suffix (radio);

        return row;
    }

    // A radio with the theme's image beside it; the name is in the tooltip.
    private Gtk.CheckButton build_dark_theme_radio (string name, string image, Gtk.CheckButton? radio_group) {
        var radio = new Gtk.CheckButton () {
            group = radio_group,
            tooltip_text = name,
            child = new Adw.Avatar (48, null, true) {
                custom_image = new Gtk.Image.from_resource ("/io/github/alainm23/planify/" + image).get_paintable (),
                css_classes = { "theme-mode-image" },
                margin_start = 6
            }
        };
        radio.update_property (Gtk.AccessibleProperty.LABEL, name, -1);
        return radio;
    }

    // @appearance is the "appearance" value: 1 is Dark (gray), 2 is Dark Blue.
    private void on_dark_theme_selected (Gtk.CheckButton radio, int appearance) {
        if (syncing || !radio.active) {
            return;
        }

        Services.Settings.get_default ().settings.set_enum ("appearance", appearance);
    }

    // Names the system's accent color and shows it in a dot, while the row's switch is on.
    private void update_accent_info () {
        bool active = system_accent_switch.active;
        var accent = Adw.StyleManager.get_default ().accent_color;

        system_accent_row.subtitle = active ? get_accent_color_name (accent) : "";
        accent_dot.visible = active;

        if (active) {
            Util.get_default ().set_widget_color (accent.to_rgba ().to_string (), accent_dot);
        }
    }

    private string get_accent_color_name (Adw.AccentColor accent) {
        switch (accent) {
            case Adw.AccentColor.TEAL:
                return _("Teal");
            case Adw.AccentColor.GREEN:
                return _("Green");
            case Adw.AccentColor.YELLOW:
                return _("Yellow");
            case Adw.AccentColor.ORANGE:
                return _("Orange");
            case Adw.AccentColor.RED:
                return _("Red");
            case Adw.AccentColor.PINK:
                return _("Pink");
            case Adw.AccentColor.PURPLE:
                return _("Purple");
            case Adw.AccentColor.SLATE:
                return _("Slate");
            default:
                return _("Blue");
        }
    }

    private void on_style_selected () {
        if (syncing) {
            return;
        }

        var settings = Services.Settings.get_default ().settings;
        string style = style_group.active_name;

        if (style == "system") {
            settings.set_boolean ("system-appearance", true);
            return;
        }

        // Turning system-appearance off resets dark-mode to the system's, so dark-mode goes last.
        settings.set_boolean ("system-appearance", false);
        settings.set_boolean ("dark-mode", style == "dark");
    }

    private void on_colors_selected (Gtk.CheckButton radio, bool adwaita_colors) {
        if (syncing || !radio.active) {
            return;
        }

        Services.Settings.get_default ().settings.set_boolean ("use-adwaita-colors", adwaita_colors);
    }

    private void sync_from_settings () {
        var settings = Services.Settings.get_default ().settings;
        syncing = true;

        if (settings.get_boolean ("system-appearance")) {
            style_group.active_name = "system";
            style_preferences_group.description = Util.get_default ().is_dark_mode_active ()
                ? _("Your system is using the dark style")
                : _("Your system is using the light style");
        } else {
            style_group.active_name = settings.get_boolean ("dark-mode") ? "dark" : "light";
            style_preferences_group.description = null;
        }

        bool adwaita_colors = settings.get_boolean ("use-adwaita-colors");
        if (adwaita_colors) {
            adwaita_radio.active = true;
        } else {
            planify_radio.active = true;
        }

        // An old "Light" value means the gray dark theme.
        bool blue = settings.get_enum ("appearance") == 2;
        if (blue) {
            blue_radio.active = true;
        } else {
            gray_radio.active = true;
        }
        // Shown only while the dark style is in use, chosen or from the system.
        bool show_dark_themes = !adwaita_colors && Util.get_default ().is_dark_mode_active ();
        dark_themes_row.visible = show_dark_themes;

        planify_dark_swatch.remove_css_class (blue ? "palette-planify-dark" : "palette-blue-dark");
        planify_dark_swatch.add_css_class (blue ? "palette-blue-dark" : "palette-planify-dark");

        syncing = false;
    }

    public override void clean_up () {
        foreach (var entry in signal_map.entries) {
            entry.value.disconnect (entry.key);
        }

        signal_map.clear ();
    }
}
