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
 */

public class Widgets.TaskHeader : Gtk.Box {
    public string title { get; construct; }

    public TaskHeader (string title) {
        Object (
            title: title,
            orientation: Gtk.Orientation.VERTICAL,
            spacing: 6,
            margin_top: 12,
            margin_start: 34,
            margin_bottom: 6
        );
    }

    construct {
        append (new Gtk.Label (title) {
            css_classes = { "font-bold" },
            ellipsize = Pango.EllipsizeMode.END,
            halign = START
        });
        append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL));

        Services.EventBus.get_default ().dim_content.connect (on_dim_content);
    }

    private void on_dim_content (bool active, string focused_item_id) {
        if (!active || Services.EventBus.get_default ().is_dim_target (this)) {
            sensitive = !active;
        }
    }
}
