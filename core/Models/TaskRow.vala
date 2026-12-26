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

public class Models.TaskRow : GLib.Object {
    public enum Part {
        TASK,
        HEADER,
        FOOTER
    }

    public Part part { get; construct; }
    public GLib.Object? group { get; construct; }
    public Objects.Item? item { get; construct; }
    public string title { get; construct; default = ""; }
    public uint depth { get; set; default = 0; }
    public bool has_subtasks { get; set; default = false; }
    public bool selected { get; set; default = false; }

    public TaskRow (Part part, GLib.Object? group, Objects.Item? item = null, string title = "") {
        Object (part: part, group: group, item: item, title: title);
    }

    internal static string key (Part part, GLib.Object? group, Objects.Item? item, string title) {
        return "%d %p %p %d %s".printf (part, group, item, item != null && item.checked ? 1 : 0, title);
    }
}
