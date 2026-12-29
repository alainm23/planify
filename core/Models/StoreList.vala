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

public class Models.StoreList : GLib.Object, GLib.ListModel {
    public delegate Gee.ArrayList<GLib.Object> BuildFunc ();

    public uint size { get; private set; default = 0; }

    public signal void refreshed ();

    private Gee.ArrayList<GLib.Object> objects = new Gee.ArrayList<GLib.Object> ();
    private GLib.Type[] types;
    private BuildFunc? build_func = null;
    private uint refresh_id = 0;
    private bool closed = false;

    public StoreList (owned BuildFunc build_func, GLib.Type[] types) {
        this.with_types (types);
        this.build_func = (owned) build_func;
        refresh ();
    }

    protected StoreList.with_types (GLib.Type[] types) {
        this.types = types;
    }

    construct {
        Services.Store.instance ().objects_changed.connect (on_objects_changed);
    }

    protected virtual Gee.ArrayList<GLib.Object> build () {
        return build_func ();
    }

    public void refresh_on (GLib.Object object, string detailed_signal) {
        GLib.Signal.connect_object (object, detailed_signal, (GLib.Callback) queue_refresh, this,
                                    GLib.ConnectFlags.SWAPPED);
    }

    private void on_objects_changed (GLib.Type type) {
        if (type in types) {
            queue_refresh ();
        }
    }

    public void queue_refresh () {
        if (closed || refresh_id != 0) {
            return;
        }

        refresh_id = GLib.Idle.add (() => {
            refresh_id = 0;
            refresh ();
            return GLib.Source.REMOVE;
        }, GLib.Priority.HIGH_IDLE);
    }

    public void refresh () {
        cancel_refresh ();

        if (!closed) {
            replace (build ());
            refreshed ();
        }
    }

    public virtual void close () {
        cancel_refresh ();
        closed = true;
        build_func = null;
        replace (new Gee.ArrayList<GLib.Object> ());
    }

    private void cancel_refresh () {
        if (refresh_id != 0) {
            GLib.Source.remove (refresh_id);
            refresh_id = 0;
        }
    }

    private void replace (Gee.ArrayList<GLib.Object> fresh) {
        int old_size = objects.size;
        int new_size = fresh.size;
        int shorter = int.min (old_size, new_size);

        int start = 0;
        while (start < shorter && objects[start] == fresh[start]) {
            start++;
        }

        int end = 0;
        while (end < shorter - start && objects[old_size - 1 - end] == fresh[new_size - 1 - end]) {
            end++;
        }

        objects = fresh;

        int removed = old_size - start - end;
        int added = new_size - start - end;
        if (removed == 0 && added == 0) {
            return;
        }

        size = new_size;
        items_changed (start, removed, added);
    }

    public int index_of (GLib.Object object) {
        return objects.index_of (object);
    }

    public GLib.Type get_item_type () {
        return typeof (GLib.Object);
    }

    public uint get_n_items () {
        return objects.size;
    }

    public GLib.Object? get_item (uint position) {
        return position < objects.size ? objects[(int) position] : null;
    }
}
