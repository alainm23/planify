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

/* Regression coverage for the text styles of the description editor. */
namespace Planify.Tests.MarkdownEditor {
    private Gtk.TextView? find_text_view (Gtk.Widget widget) {
        if (widget is Gtk.TextView) {
            return (Gtk.TextView) widget;
        }
        for (var child = widget.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var found = find_text_view (child);
            if (found != null) {
                return found;
            }
        }
        return null;
    }

    private void assert_style_after_moving_cursor (string text, int offset, string style) {
        var editor = new Widgets.MarkdownEditor ();
        editor.set_text (text);
        var buffer = find_text_view (editor).buffer;
        Gtk.TextIter iter;
        buffer.get_end_iter (out iter);
        buffer.place_cursor (iter);

        buffer.get_iter_at_offset (out iter, offset);
        buffer.place_cursor (iter);

        buffer.get_iter_at_offset (out iter, offset);
        assert_true (iter.has_tag (buffer.tag_table.lookup (style)));
    }

    public void test_moving_cursor_keeps_styles () {
        assert_style_after_moving_cursor ("https://example.com", 0, "link");
        assert_style_after_moving_cursor ("Notes\nhttps://example.com", 6, "link");
        assert_style_after_moving_cursor ("```\ncode\n```", 4, "code");
        assert_style_after_moving_cursor ("**two\nlines**", 6, "bold");
    }
}

int main (string[] args) {
    Test.init (ref args);
    if (!Gtk.init_check ()) {
        return 77;
    }
    Adw.init ();
    Test.add_func ("/widgets/markdown_editor/moving_cursor_keeps_styles",
                   Planify.Tests.MarkdownEditor.test_moving_cursor_keeps_styles);
    return Test.run ();
}
