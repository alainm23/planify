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

public class Services.BackupManager : Object {
    private Json.Generator generator;
    private Json.Builder builder;
    private Json.Parser parser;
    private string path;

    private static BackupManager ? _instance;
    public static BackupManager get_default () {
        if (_instance == null) {
            _instance = new BackupManager ();
        }

        return _instance;
    }

    Gee.ArrayList<Objects.Backup> _backups = null;
    public Gee.ArrayList<Objects.Backup> backups {
        get {
            if (_backups == null) {
                _backups = get_backups_collection ();
            }

            return _backups;
        }
    }

    public signal void backup_added (Objects.Backup backup);
    public signal void backup_deleted (Objects.Backup backup);

    // fresh_database: the database was just created with the default data
    // (first run or after deleting the app data); there is nothing to back up yet.
    public void init_auto_backup (bool fresh_database = false) {
        if (fresh_database) {
            Services.LogService.get_default ().info ("BackupManager", "Fresh database, skipping startup backup");
        } else if (Services.Settings.get_default ().settings.get_boolean ("backup-automatic")) {
            _check_missed_backup ();
        }

        Services.EventBus.get_default ().day_changed.connect (() => {
            if (Services.Settings.get_default ().settings.get_boolean ("backup-automatic")) {
                Services.LogService.get_default ().info ("BackupManager", "Auto backup triggered by day change");
                create_and_distribute_backup ();
            } else {
                Services.LogService.get_default ().debug ("BackupManager", "Auto backup skipped — disabled in settings");
            }
        });
    }

    private void _check_missed_backup () {
        var last_date_str = Services.Settings.get_default ().settings.get_string ("backup-last-date");
        var today = new GLib.DateTime.now_local ();

        GLib.DateTime? last_date = null;
        if (last_date_str != "") {
            last_date = new GLib.DateTime.from_iso8601 (last_date_str, new GLib.TimeZone.local ());
        }

        // The setting is lost when settings are reset, but the backup files are
        // kept; fall back to the newest one before assuming there is none.
        if (last_date == null) {
            last_date = get_newest_backup_date ();
        }

        if (last_date == null) {
            Services.LogService.get_default ().info ("BackupManager", "No previous backup found, running initial backup");
            create_and_distribute_backup ();
            return;
        }

        if (today.get_day_of_year () != last_date.get_day_of_year () || today.get_year () != last_date.get_year ()) {
            Services.LogService.get_default ().info ("BackupManager", "Missed backup detected (last: %s), running now".printf (last_date.to_string ()));
            create_and_distribute_backup ();
        }
    }

    private GLib.DateTime? get_newest_backup_date () {
        GLib.DateTime? newest = null;
        foreach (var backup in backups) {
            if (backup.datetime != null && (newest == null || backup.datetime.compare (newest) > 0)) {
                newest = backup.datetime;
            }
        }

        return newest;
    }

    construct {
        generator = new Json.Generator ();
        generator.pretty = true;

        builder = new Json.Builder ();
        parser = new Json.Parser ();
        path = Environment.get_user_data_dir () + "/io.github.alainm23.planify/backups";
        restrict_backup_permissions ();
    }

    // Backups contain account credentials, so only their owner may read them.
    // Older versions created them readable by everyone: tighten what is there.
    private void restrict_backup_permissions () {
        File directory = File.new_for_path (path);
        set_unix_mode (directory, 0700);

        try {
            var children = directory.enumerate_children (
                FileAttribute.STANDARD_NAME + "," + FileAttribute.STANDARD_TYPE,
                GLib.FileQueryInfoFlags.NOFOLLOW_SYMLINKS
            );
            FileInfo file_info = null;

            while ((file_info = children.next_file ()) != null) {
                if (file_info.get_file_type () == FileType.REGULAR && file_info.get_name ().has_suffix (".json")) {
                    set_unix_mode (directory.get_child (file_info.get_name ()), 0600);
                }
            }

            children.close ();
        } catch (Error e) {
            debug ("Error restricting backup permissions: %s", e.message);
        }
    }

    private static void set_unix_mode (File file, uint32 mode) {
        try {
            file.set_attribute_uint32 (FileAttribute.UNIX_MODE, mode, FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
        } catch (Error e) {
            debug ("Error setting permissions of %s: %s", file.get_path (), e.message);
        }
    }

    public Gee.ArrayList<Objects.Backup> get_backups_collection () {
        Gee.ArrayList<Objects.Backup> return_value = new Gee.ArrayList<Objects.Backup> ();

        File directory = File.new_for_path (path);

        try {
            var children = directory.enumerate_children ("standard::*," + FileAttribute.STANDARD_CONTENT_TYPE + "," + FileAttribute.STANDARD_IS_HIDDEN + "," + FileAttribute.STANDARD_IS_SYMLINK + "," + FileAttribute.STANDARD_SYMLINK_TARGET, GLib.FileQueryInfoFlags.NONE);
            FileInfo file_info = null;

            while ((file_info = children.next_file ()) != null) {
                if (file_info.get_is_hidden ()) {
                    continue;
                }

                if (file_info.get_is_symlink ()) {
                    continue;
                } else if (file_info.get_file_type () == FileType.DIRECTORY) {
                    continue;
                } else {
                    string mime_type = file_info.get_content_type ();
                    string uri = directory.get_uri () + "/" + file_info.get_name ().replace ("#", "%23");

                    if (is_backup_file (mime_type)) {
                        var file = File.new_for_uri (uri);
                        var backup = new Objects.Backup.from_file (file);
                        return_value.add (backup);
                    }
                }
            }

            children.close ();
            children.dispose ();
        } catch (Error err) {
            warning ("%s\n", err.message);
        }

        directory.dispose ();

        return return_value;
    }

    public static bool is_backup_file (string mime_type) {
        return mime_type == "application/json";
    }

    public static string get_backup_filename (GLib.DateTime datetime) {
        return "Planify backup %s.json".printf (datetime.format ("%Y-%m-%d_%H-%M-%S"));
    }

    public string export_to_json () {
        return Services.BackupExporter.get_default ().export_to_json ();
    }

    public void create_and_distribute_backup () {
        var backup_file = create_backup ();
        if (backup_file != null) {
            Services.LogService.get_default ().info ("BackupManager", "Backup created: %s".printf (backup_file.get_path ()));
            Services.Settings.get_default ().settings.set_string ("backup-last-date", new GLib.DateTime.now_local ().to_string ());
            copy_to_extra_folders (backup_file);
            prune_old_backups ();
        } else {
            Services.LogService.get_default ().warn ("BackupManager", "Backup failed — create_backup returned null");
            var toast = new Adw.Toast (_("Automatic backup failed")) {
                priority = Adw.ToastPriority.HIGH
            };
            Services.EventBus.get_default ().send_toast (toast);
        }
    }

    public GLib.File? create_backup () {
        var datetime = new GLib.DateTime.now_local ();
        var file_name = get_backup_filename (datetime);
        var file_path = path + "/" + file_name;

        var file = File.new_for_path (file_path);

        try {
            var stream = file.create (FileCreateFlags.PRIVATE, null);
            Services.BackupExporter.get_default ().export_to_stream (stream);
            stream.close (null);

            if (file.query_exists ()) {
                var backup = new Objects.Backup.from_file (file);
                // Update the list before notifying, so listeners see the new backup.
                backups.add (backup);
                backup_added (backup);
                return file;
            }
        } catch (Error e) {
            debug ("Error: %s\n", e.message);
        }

        return null;
    }

    private void copy_to_extra_folders (GLib.File source_file) {
        var extra_folders = Services.Settings.get_default ().settings.get_strv ("backup-extra-folders");
        if (extra_folders.length == 0) {
            Services.LogService.get_default ().debug ("BackupManager", "No extra folders configured, skipping copy");
            return;
        }

        foreach (var folder_path in extra_folders) {
            var dest = File.new_for_path (folder_path + "/" + source_file.get_basename ());
            try {
                source_file.copy (dest, GLib.FileCopyFlags.OVERWRITE);
                Services.LogService.get_default ().info ("BackupManager", "Backup copied to: %s".printf (folder_path));
            } catch (Error e) {
                Services.LogService.get_default ().warn ("BackupManager", "Failed to copy backup to %s: %s".printf (folder_path, e.message));
                var toast = new Adw.Toast (_("Failed to copy backup to %s").printf (folder_path)) {
                    priority = Adw.ToastPriority.HIGH
                };
                Services.EventBus.get_default ().send_toast (toast);
            }
        }
    }

    public void add_extra_folder (string folder_path) {
        var folders = new Gee.ArrayList<string>.wrap (Services.Settings.get_default ().settings.get_strv ("backup-extra-folders"));
        if (!folders.contains (folder_path)) {
            folders.add (folder_path);
            Services.Settings.get_default ().settings.set_strv ("backup-extra-folders", folders.to_array ());
        }
    }

    public void remove_extra_folder (string folder_path) {
        var folders = new Gee.ArrayList<string>.wrap (Services.Settings.get_default ().settings.get_strv ("backup-extra-folders"));
        folders.remove (folder_path);
        Services.Settings.get_default ().settings.set_strv ("backup-extra-folders", folders.to_array ());
    }

    public void delete_backup (Objects.Backup backup) {
        var dialog = new Adw.AlertDialog (
            _("Delete Backup"),
            _("This can not be undone")
        );

        dialog.add_response ("cancel", _("Cancel"));
        dialog.add_response ("delete", _("Delete"));
        dialog.set_response_appearance ("delete", Adw.ResponseAppearance.DESTRUCTIVE);
        dialog.present ((Gtk.Window) Planify.instance.main_window);

        dialog.response.connect ((response) => {
            if (response == "delete") {
                delete_backup_file (backup);
            }
        });
    }

    // Delete a backup's file without a confirmation dialog. Used by both the
    // manual delete (after the user confirms) and automatic pruning.
    private bool delete_backup_file (Objects.Backup backup) {
        File db_file = File.new_for_path (backup.path);
        if (db_file.query_exists ()) {
            try {
                if (db_file.delete ()) {
                    // Update the list before notifying, so listeners see it without the backup.
                    backups.remove (backup);
                    backup.deleted ();
                    backup_deleted (backup);
                    return true;
                }
            } catch (Error err) {
                warning (err.message);
            }
        }

        return false;
    }

    // Enforce the "keep last N backups" retention setting. When
    // backup-max-count is greater than zero, the oldest backups beyond that
    // count are removed. Zero keeps everything (previous behaviour).
    public void prune_old_backups () {
        int max_count = Services.Settings.get_default ().settings.get_int ("backup-max-count");
        if (max_count <= 0) {
            return;
        }

        // Work on a sorted copy: newest first.
        var sorted = new Gee.ArrayList<Objects.Backup> ();
        sorted.add_all (backups);
        sorted.sort ((a, b) => {
            return b.datetime.compare (a.datetime);
        });

        if (sorted.size <= max_count) {
            return;
        }

        for (int i = max_count; i < sorted.size; i++) {
            var old_backup = sorted.get (i);
            if (delete_backup_file (old_backup)) {
                Services.LogService.get_default ().info (
                    "BackupManager", "Pruned old backup: %s".printf (old_backup.title));
            }
        }
    }

    public void save_file_as (Objects.Backup backup) {
        var dialog = new Gtk.FileDialog ();
        dialog.initial_name = get_backup_filename (backup.datetime ?? new GLib.DateTime.now_local ());
        add_filters (dialog);

        dialog.save.begin (Planify._instance.main_window, null, (obj, res) => {
            try {
                var file = dialog.save.end (res);

                if (!file.get_basename ().down ().has_suffix (".json")) {
                    file = File.new_for_path (file.get_path () + ".json");
                }

                var source_file = File.new_for_path (backup.path);
                if (source_file.query_exists ()) {
                    source_file.copy (file, GLib.FileCopyFlags.OVERWRITE);
                } else {
                    debug ("Error during save backup");
                }
            } catch (Error e) {
                debug ("Error during save backup: %s".printf (e.message));
            }
        });
    }

    public async GLib.File ? choose_backup_file () {
        var dialog = new Gtk.FileDialog ();
        add_filters (dialog);

        try {
            var file = yield dialog.open (Planify._instance.main_window, null);

            return file;
        } catch (Error e) {
            debug ("Error during import backup: %s".printf (e.message));
        }

        return null;
    }

    public void patch_backup (Objects.Backup backup) {
        Services.Settings.get_default ().reset_settings ();
        Services.Settings.get_default ().settings.set_string ("local-inbox-project-id", backup.local_inbox_project_id);
        Services.Settings.get_default ().import_preferences (backup.preferences);

        // Clear Database
        Services.Database.get_default ().clear_database ();
        Services.Database.get_default ().init_database ();

        Services.Store.instance ().clear ();
        Util.get_default ().create_local_source ();

        // Create Sources
        foreach (Objects.Source source in backup.sources) {
            Services.Store.instance ().insert_source (source);
        }

        // Create Labels
        foreach (Objects.Label item in backup.labels) {
            Services.Store.instance ().insert_label (item);
        }

        var pending_projects = new Gee.ArrayList<Objects.Project> ();
        pending_projects.add_all (backup.projects);
        bool added_project = true;
        while (pending_projects.size > 0 && added_project) {
            added_project = false;
            foreach (Objects.Project item in pending_projects.to_array ()) {
                if (item.parent_id == "") {
                    Services.Store.instance ().insert_project (item);
                } else {
                    Objects.Project ? project = Services.Store.instance ().get_project (item.parent_id);
                    if (project == null) {
                        continue;
                    }

                    project.add_subproject_if_not_exists (item);
                }

                pending_projects.remove (item);
                added_project = true;
            }
        }

        if (pending_projects.size > 0) {
            Services.LogService.get_default ().warn ("BackupManager", "%d projects without parent were not restored".printf (pending_projects.size));
        }

        // Create Sections
        foreach (Objects.Section item in backup.sections) {
            Objects.Project ? project = Services.Store.instance ().get_project (item.project_id);
            if (project != null) {
                project.add_section_if_not_exists (item);
            }
        }

        var pending_items = new Gee.ArrayList<Objects.Item> ();
        pending_items.add_all (backup.items);
        bool added_item = true;
        while (pending_items.size > 0 && added_item) {
            added_item = false;
            foreach (Objects.Item item in pending_items.to_array ()) {
                if (item.has_parent) {
                    Objects.Item ? _item = Services.Store.instance ().get_item (item.parent_id);
                    if (_item == null) {
                        continue;
                    }

                    _item.add_item_if_not_exists (item);
                } else if (item.section_id != "") {
                    Objects.Section ? section = Services.Store.instance ().get_section (item.section_id);
                    if (section != null) {
                        section.add_item_if_not_exists (item);
                    }
                } else {
                    Objects.Project ? project = Services.Store.instance ().get_project (item.project_id);
                    if (project != null) {
                        project.add_item_if_not_exists (item);
                    }
                }

                pending_items.remove (item);
                added_item = true;
            }
        }

        if (pending_items.size > 0) {
            Services.LogService.get_default ().warn ("BackupManager", "%d subtasks without parent were not restored".printf (pending_items.size));
        }

        show_message ();
    }

    private void show_message () {
        var dialog = new Adw.AlertDialog (
            _("Backup Successfully Imported"),
            _("Planify will restart to apply the changes")
        );

        dialog.add_response ("ok", _("Restart Now"));
        dialog.present (Planify._instance.main_window);

        dialog.response.connect ((response) => {
            restart_application ();
        });
    }

    private void restart_application () {
        Planify._instance.recreate_main_window ();
    }

    private void add_filters (Gtk.FileDialog file_dialog) {
        var filter = new Gtk.FileFilter ();
        filter.set_filter_name (_("Planify Backup Files"));
        filter.add_pattern ("*.json");
        
        var filters = new ListStore (typeof (Gtk.FileFilter));
        filters.append (filter);
        file_dialog.filters = filters;
        file_dialog.default_filter = filter;
    }
}
