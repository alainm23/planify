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

public class Widgets.ListBoxBinder : GLib.Object {
    public delegate Gtk.Widget CreateFunc (GLib.Object object);
    public delegate void ReleaseFunc (Gtk.Widget row);

    private weak Gtk.ListBox listbox;
    private GLib.ListModel model;
    private CreateFunc? create = null;
    private ReleaseFunc? release = null;

    private Gee.ArrayList<GLib.Object> objects = new Gee.ArrayList<GLib.Object> ();
    private Gee.ArrayList<Gtk.Widget> rows = new Gee.ArrayList<Gtk.Widget> ();

    public ListBoxBinder (Gtk.ListBox listbox, GLib.ListModel model, owned CreateFunc create, owned ReleaseFunc release) {
        this.listbox = listbox;
        this.model = model;
        this.create = (owned) create;
        this.release = (owned) release;

        on_items_changed (0, 0, model.get_n_items ());
        model.items_changed.connect (on_items_changed);
    }

    private void on_items_changed (uint position, uint removed, uint added) {
        Gtk.Root? root = listbox.get_root ();
        Gtk.Widget? focus = root != null ? root.get_focus () : null;

        var old_rows = new Gee.HashMap<GLib.Object, Gtk.Widget> ();
        for (uint i = 0; i < removed; i++) {
            var row = rows.remove_at ((int) position);
            old_rows[objects.remove_at ((int) position)] = row;
            listbox.remove (row);
        }

        for (int i = (int) position; i < position + added; i++) {
            GLib.Object object = model.get_item (i);
            Gtk.Widget? row = null;
            if (!old_rows.unset (object, out row)) {
                row = create (object);
            }

            objects.insert (i, object);
            rows.insert (i, row);
            listbox.insert (row, i);
        }

        if (focus != null && focus.is_ancestor (listbox)) {
            focus.grab_focus ();
        }

        foreach (Gtk.Widget row in old_rows.values) {
            release (row);
        }
    }

    public void unbind () {
        model.items_changed.disconnect (on_items_changed);
        foreach (Gtk.Widget row in rows) {
            listbox.remove (row);
            release (row);
        }

        rows.clear ();
        objects.clear ();
        create = null;
        release = null;
    }
}
