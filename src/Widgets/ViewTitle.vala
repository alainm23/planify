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
 * Authored by: byquanton
 */

public class Widgets.ViewTitle : Gtk.Box {
    public const int INDENT = 30;
    public const int SECTION_INDENT = 33;
    public const int SECTION_END_MARGIN = 24;

    public Gtk.Label label { get; private set; }

    public ViewTitle (Gtk.Widget icon, string? title = null) {
        Object (orientation: Gtk.Orientation.HORIZONTAL, spacing: 6, margin_start: INDENT);

        label = new Gtk.Label (title) {
            css_classes = { "font-bold", "title-2" },
            ellipsize = Pango.EllipsizeMode.END,
            halign = Gtk.Align.START
        };

        append (icon);
        append (label);
    }

    public ViewTitle.section (Gtk.Widget title_row, int spacing = 0) {
        Object (
            orientation: Gtk.Orientation.VERTICAL,
            spacing: spacing,
            margin_start: SECTION_INDENT,
            margin_end: SECTION_END_MARGIN
        );

        append (title_row);
        append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL));
    }

    public static Gtk.Image create_icon (string? icon_name = null) {
        return new Gtk.Image () {
            icon_name = icon_name,
            pixel_size = 16,
            valign = Gtk.Align.CENTER,
            halign = Gtk.Align.CENTER,
            css_classes = { "view-icon" }
        };
    }
}
