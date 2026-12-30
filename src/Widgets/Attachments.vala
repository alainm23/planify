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
public class Widgets.Attachments : Adw.Bin {
    public bool is_board { get; construct; }
    public Objects.Item item { get; set; }

    public Widgets.LoadingButton add_button;
    private Gtk.ListBox listbox;
    private Gtk.Label count_label;

    public bool card {
        set {
            if (value) {
                listbox.add_css_class ("boxed-list");
                listbox.remove_css_class ("listbox-background");
            } else {
                listbox.remove_css_class ("boxed-list");
                listbox.add_css_class ("listbox-background");
            }
        }
    }

    private Models.StoreList? attachments = null;
    private Widgets.ListBoxBinder? attachments_binder = null;

    public signal void update_count (int count);
    public signal void file_selector_opened (bool active);

    public Attachments (bool is_board = false) {
        Object (
            is_board: is_board
        );
    }

    ~Attachments () {
        debug ("Destroying - Widgets.Attachments - %s\n".printf (item.content));
    }

    construct {
        var title = new Gtk.Label (_("Attachments")) {
            css_classes = { "heading", "h4" }
        };

        count_label = new Gtk.Label (null) {
            margin_start = 9,
            halign = Gtk.Align.CENTER,
            css_classes = { "dimmed", "caption" }
        };

        add_button = new Widgets.LoadingButton.with_icon ("plus-large-symbolic", 16) {
            css_classes = { "flat" },
            hexpand = true,
            halign = END
        };

        var headerbox = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0) {
            margin_start = is_board ? 9 : 6,
            margin_end = is_board ? 9 : 6
        };
        headerbox.append (title);
        headerbox.append (count_label);
        headerbox.append (add_button);

        listbox = new Gtk.ListBox () {
            valign = Gtk.Align.START,
            activate_on_single_click = true,
            selection_mode = Gtk.SelectionMode.SINGLE,
            hexpand = true,
            css_classes = { "listbox-background" }
        };

        listbox.set_placeholder (get_placeholder ());

        var listbox_card = new Adw.Bin () {
            child = listbox,
            margin_start = is_board ? 9 : 0,
            margin_end = is_board ? 12 : 0,
            margin_top = is_board ? 6 : 0,
            css_classes = { "transition", "drop-target" }
        };

        var content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            hexpand = true,
            margin_start = is_board ? 3 : 0
        };

        content.append (headerbox);
        content.append (listbox_card);

        child = content;

        add_button.clicked.connect (() => {
            file_selector_opened (true);
            show_file_selector ();
        });

        var dnd_controller = new Gtk.DropTarget (typeof (Gdk.FileList), Gdk.DragAction.COPY);
        listbox_card.add_controller (dnd_controller);
        dnd_controller.drop.connect (on_drag_drop);
    }

    private bool on_drag_drop (Value val, double x, double y) {
        if (!add_button.sensitive)return false;

        var file_list = val as Gdk.FileList;
        if (file_list == null)return false;

        var files = file_list.get_files ();
        if (files.length () == 0)return false;

        File[] files_to_upload = {};
        foreach (var file in files) {
            files_to_upload += file;
        }

        upload_files.begin (files_to_upload, (obj, res) => {
            upload_files.end (res);
        });

        return true;
    }

    void show_file_selector () {
        var chooser = new Gtk.FileDialog () {
            // TRANSLATORS: Open file
            title = _("Open"),
            modal = true
        };

        chooser.open_multiple.begin (Planify._instance.main_window, null, (obj, res) => {
            try {
                var files = chooser.open_multiple.end (res);

                File[] files_to_upload = {};
                var amount_of_files = files.get_n_items ();
                for (var i = 0; i < amount_of_files; i++) {
                    var file = files.get_item (i) as File;

                    if (file != null)
                        files_to_upload += file;
                }

                upload_files.begin (files_to_upload, (obj, res) => {
                    upload_files.end (res);
                });

                file_selector_opened (false);
            } catch (Error e) {
                // User dismissing the dialog also ends here so don't make it sound like
                // it's an error
                warning (@"Couldn't get the result of FileDialog for AttachmentsPage: $(e.message)");
            }
        });
    }

    private async void upload_files (File[] files) {
        if (files.length == 0)return;

        add_button.is_loading = true;

        foreach (File file in files) {
            var attachment = yield Objects.Attachment.from_file (file);
            if (attachment != null) {
                attachment.item_id = item.id;
                item.add_attachment_if_not_exists (attachment);
            }
        }

        add_button.is_loading = false;
    }

    public void present_item (Objects.Item _item) {
        clean_up ();
        item = _item;

        attachments = new Models.StoreList (build_attachments, { typeof (Objects.Attachment) });
        attachments_binder = new Widgets.ListBoxBinder (
            listbox, attachments,
            (object) => new Widgets.AttachmentRow ((Objects.Attachment) object),
            () => {}
        );
        attachments.notify["size"].connect (update_count_label);
        update_count_label ();
    }

    private Gee.ArrayList<GLib.Object> build_attachments () {
        var attachments = new Gee.ArrayList<GLib.Object> ();
        attachments.add_all (item.attachments);
        return attachments;
    }

    private Gtk.Widget get_placeholder () {
        var message_label = new Gtk.Label (_("No attachments found. Add files here.")) {
            wrap = true,
            justify = Gtk.Justification.CENTER,
            hexpand = true,
            vexpand = true,
            margin_top = 6,
            margin_start = 6,
            margin_end = 6,
            margin_bottom = 6
        };

        var placeholder_grid = new Gtk.Grid () {
            hexpand = true,
            vexpand = true,
            margin_top = 24,
            margin_start = 24,
            margin_end = 24,
            margin_bottom = 24
        };

        placeholder_grid.attach (message_label, 0, 0);

        return placeholder_grid;
    }

    public void clean_up () {
        if (attachments == null) {
            return;
        }

        attachments.notify["size"].disconnect (update_count_label);
        attachments_binder.unbind ();
        attachments.close ();
        attachments = null;
    }

    private void update_count_label () {
        int count = (int) attachments.size;
        count_label.label = count <= 0 ? "" : count.to_string ();
        update_count (count);
    }
}
