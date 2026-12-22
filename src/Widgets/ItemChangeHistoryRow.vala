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

public class Widgets.ItemChangeHistoryRow : Gtk.ListBoxRow {
    public Objects.ObjectEvent object_event { get; construct; }

    public enum Category {
        DATES,
        STATUS,
        CONTENT
    }

    public Category category { get; private set; }

    public bool connect_above {
        set {
            top_line.opacity = value ? 1 : 0;
        }
    }

    public bool connect_below {
        set {
            bottom_line.opacity = value ? 1 : 0;
            content_box.margin_bottom = value ? 12 : 6;
        }
    }

    private const int MAX_DIFF_TOKENS = 400;

    private Gtk.Box top_line;
    private Gtk.Box bottom_line;
    private Gtk.Box content_box;

    public ItemChangeHistoryRow (Objects.ObjectEvent object_event) {
        Object (
            object_event: object_event
        );
    }

    ~ItemChangeHistoryRow () {
        debug ("Destroying - Widgets.ItemChangeHistoryRow\n");
    }

    construct {
        css_classes = { "no-selectable", "no-padding" };
        activatable = false;
        selectable = false;

        string tone = "neutral";
        category = Category.STATUS;
        string title = build_title (ref tone);

        add_css_class ("history-tone-%s".printf (tone));

        top_line = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            css_classes = { "history-line" },
            halign = Gtk.Align.CENTER,
            height_request = 6
        };

        var icon = new Gtk.Image.from_icon_name (object_event.icon_name) {
            pixel_size = 14,
            halign = Gtk.Align.CENTER,
            valign = Gtk.Align.CENTER
        };

        var icon_bin = new Adw.Bin () {
            css_classes = { "history-icon" },
            width_request = 26,
            height_request = 26,
            halign = Gtk.Align.CENTER,
            child = icon
        };

        bottom_line = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            css_classes = { "history-line" },
            halign = Gtk.Align.CENTER,
            vexpand = true
        };

        var timeline_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) {
            width_request = 26
        };
        timeline_box.append (top_line);
        timeline_box.append (icon_bin);
        timeline_box.append (bottom_line);

        var title_label = new Gtk.Label (title) {
            use_markup = true,
            wrap = true,
            xalign = 0,
            hexpand = true
        };

        var time_label = new Gtk.Label (object_event.time) {
            css_classes = { "dimmed", "caption" },
            valign = Gtk.Align.START,
            margin_top = 2
        };

        var title_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12) {
            margin_top = 10
        };
        title_box.append (title_label);
        title_box.append (time_label);

        content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 6) {
            hexpand = true,
            margin_bottom = 12
        };
        content_box.append (title_box);

        var detail = build_detail ();
        if (detail != null) {
            content_box.append (detail);
        }

        var main_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 12) {
            margin_start = 12,
            margin_end = 12
        };
        main_box.append (timeline_box);
        main_box.append (content_box);

        child = main_box;
    }

    private Objects.Project? get_event_project () {
        if (object_event.parent_project_id == "") {
            return null;
        }

        return Services.Store.instance ().get_project (object_event.parent_project_id);
    }

    private static string project_name (Objects.Project? project) {
        if (project == null) {
            return _("Unknown project");
        }

        return project.is_inbox_project ? _("Inbox") : project.name;
    }

    private static string bold (string text) {
        return "<b>%s</b>".printf (GLib.Markup.escape_text (text));
    }

    private string build_title (ref string tone) {
        if (object_event.event_type == ObjectEventType.INSERT) {
            var project = get_event_project ();
            return project != null ? _("Created in %s").printf (bold (project_name (project))) : _("Created");
        }

        switch (object_event.object_key) {
            case ObjectEventKeyType.CHECKED:
                tone = "success";
                return object_event.object_new_value == "1"
                    ? _("%s the task").printf (bold (_("Completed")))
                    : _("%s the task").printf (bold (_("Reopened")));

            case ObjectEventKeyType.CONTENT:
                tone = "purple";
                category = Category.CONTENT;
                return _("Edited the %s").printf (bold (_("title")));

            case ObjectEventKeyType.DESCRIPTION:
                tone = "purple";
                category = Category.CONTENT;
                return _("Edited the %s").printf (bold (_("description")));

            case ObjectEventKeyType.LABELS:
                tone = "purple";
                category = Category.CONTENT;
                return _("Changed the %s").printf (bold (_("labels")));

            case ObjectEventKeyType.DUE:
                tone = "warning";
                category = Category.DATES;

                bool was_recurring = due_is_recurring (object_event.object_old_value);
                bool is_recurring = due_is_recurring (object_event.object_new_value);
                if (!was_recurring && is_recurring) {
                    return _("Made the task %s").printf (bold (_("repeat")));
                } else if (was_recurring && !is_recurring) {
                    return _("Stopped the task %s").printf (bold (_("repeating")));
                } else if (was_recurring && recurrence_changed ()) {
                    return _("Changed how the task %s").printf (bold (_("repeats")));
                }

                return _("Changed the %s").printf (bold (_("due date")));

            case ObjectEventKeyType.DEADLINE:
                tone = "warning";
                category = Category.DATES;
                return _("Changed the %s").printf (bold (_("deadline")));

            case ObjectEventKeyType.PRIORITY:
                tone = "error";
                return _("Changed the %s").printf (bold (_("priority")));

            case ObjectEventKeyType.PINNED:
                return object_event.object_new_value == "1"
                    ? _("%s the task").printf (bold (_("Pinned")))
                    : _("%s the task").printf (bold (_("Unpinned")));

            case ObjectEventKeyType.PROJECT:
                tone = "accent";
                return _("Moved to %s").printf (
                    bold (project_name (Services.Store.instance ().get_project (object_event.object_new_value)))
                );

            case ObjectEventKeyType.SECTION:
                tone = "accent";
                string project = project_name (get_event_project ());
                if (object_event.object_new_value == "") {
                    return _("Moved to %s").printf (bold (project));
                }

                var section = Services.Store.instance ().get_section (object_event.object_new_value);
                return _("Moved to %s").printf ("%s › %s".printf (
                    bold (project), bold (section != null ? section.name : _("Unknown section"))
                ));

            case ObjectEventKeyType.PARENT:
                tone = "accent";
                if (object_event.object_new_value == "") {
                    return _("No longer a subtask");
                }

                var parent = Services.Store.instance ().get_item (object_event.object_new_value);
                return _("Made a subtask of %s").printf (bold (parent != null ? parent.content : _("Unknown task")));

            default:
                return "%s: %s".printf (object_event.event_type.get_label (), object_event.object_key.get_label ());
        }
    }

    private Gtk.Widget? build_detail () {
        if (object_event.event_type != ObjectEventType.UPDATE) {
            return null;
        }

        switch (object_event.object_key) {
            case ObjectEventKeyType.CONTENT:
            case ObjectEventKeyType.DESCRIPTION:
                return build_text_diff (object_event.object_old_value, object_event.object_new_value);

            case ObjectEventKeyType.DUE:
                return build_chips (due_text (object_event.object_old_value), due_text (object_event.object_new_value));

            case ObjectEventKeyType.DEADLINE:
                return build_chips (deadline_text (object_event.object_old_value), deadline_text (object_event.object_new_value));

            case ObjectEventKeyType.PRIORITY:
                return build_chips (priority_text (object_event.object_old_value), priority_text (object_event.object_new_value));

            case ObjectEventKeyType.LABELS:
                return build_chips (labels_text (object_event.object_old_value), labels_text (object_event.object_new_value));

            default:
                return null;
        }
    }

    private string due_text (string value) {
        if (value == "") {
            return _("No date");
        }

        var due = object_event.get_due_value (value);
        if (due == null || due.datetime == null) {
            return _("No date");
        }

        string date = Utils.Datetime.get_relative_date_from_date (due.datetime);
        if (!due.is_recurring) {
            return date;
        }

        return "%s · %s".printf (date, recurrence_text (due));
    }

    private static string recurrence_text (Objects.DueDate due) {
        string end_label = "";
        if (due.end_type == RecurrencyEndType.ON_DATE) {
            var end_date = Utils.Datetime.get_date_from_string (due.recurrency_end);
            if (end_date != null) {
                end_label = _("until") + " " + Utils.Datetime.get_default_date_format_from_date (
                    Utils.Datetime.get_date_only (end_date)
                );
            }
        } else if (due.end_type == RecurrencyEndType.AFTER) {
            int count = due.recurrency_count;
            end_label = _("for") + " " + "%d %s".printf (count, count > 1 ? _("times") : _("time"));
        }

        return Utils.Datetime.get_recurrency_weeks (
            due.recurrency_type,
            due.recurrency_interval,
            due.recurrency_weeks,
            end_label,
            due.recurrency_last_day_of_month
        ).down ();
    }

    private bool recurrence_changed () {
        var old_due = object_event.get_due_value (object_event.object_old_value);
        var new_due = object_event.get_due_value (object_event.object_new_value);
        if (old_due == null || new_due == null) {
            return false;
        }

        return recurrence_text (old_due) != recurrence_text (new_due);
    }

    private bool due_is_recurring (string value) {
        if (value == "") {
            return false;
        }

        var due = object_event.get_due_value (value);
        return due != null && due.is_recurring;
    }

    private static string deadline_text (string value) {
        var datetime = value != "" ? Utils.Datetime.get_date_from_string (value) : null;
        return datetime != null ? Utils.Datetime.get_relative_date_from_date (datetime) : _("No deadline");
    }

    private static string priority_text (string value) {
        int priority = int.parse (value);
        if (priority < 1 || priority > 4) {
            return _("None");
        }

        return "P%d".printf (5 - priority);
    }

    private string labels_text (string value) {
        string text = object_event.get_labels_value (value);
        return text != "" ? text : _("No labels");
    }

    private Gtk.Widget build_chips (string old_value, string new_value) {
        var old_chip = new Gtk.Label (old_value) {
            css_classes = { "caption", "history-chip", "old" },
            ellipsize = Pango.EllipsizeMode.END
        };

        var arrow = new Gtk.Label ("→") {
            css_classes = { "caption", "dimmed" }
        };

        var new_chip = new Gtk.Label (new_value) {
            css_classes = { "caption", "history-chip", "new" },
            ellipsize = Pango.EllipsizeMode.END
        };

        set_tooltip_if_ellipsized (old_chip);
        set_tooltip_if_ellipsized (new_chip);

        var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6) {
            halign = Gtk.Align.START
        };
        box.append (old_chip);
        box.append (arrow);
        box.append (new_chip);

        return box;
    }

    private static void set_tooltip_if_ellipsized (Gtk.Label label) {
        label.has_tooltip = true;
        label.query_tooltip.connect ((x, y, keyboard, tooltip) => {
            if (!label.get_layout ().is_ellipsized ()) {
                return false;
            }

            tooltip.set_text (label.label);
            return true;
        });
    }

    private Gtk.Widget build_text_diff (string old_text, string new_text) {
        string old_markup, new_markup;
        diff_markup (old_text, new_text, out old_markup, out new_markup);

        var old_label = new Gtk.Label (old_text == "" ? GLib.Markup.escape_text (_("Empty")) : old_markup) {
            css_classes = { "caption", "dimmed" },
            use_markup = true,
            selectable = true,
            wrap = true,
            xalign = 0,
            lines = 2,
            ellipsize = Pango.EllipsizeMode.END
        };

        var new_label = new Gtk.Label (new_text == "" ? GLib.Markup.escape_text (_("Empty")) : new_markup) {
            css_classes = { "caption" },
            use_markup = true,
            selectable = true,
            wrap = true,
            xalign = 0,
            lines = 2,
            ellipsize = Pango.EllipsizeMode.END
        };

        var show_all_button = new Gtk.Button.with_label (_("Show All")) {
            css_classes = { "flat", "caption", "history-show-all" },
            halign = Gtk.Align.END
        };

        var show_all_revealer = new Gtk.Revealer () {
            transition_type = Gtk.RevealerTransitionType.SLIDE_DOWN,
            child = show_all_button
        };

        var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 3) {
            css_classes = { "history-diff" }
        };
        box.append (old_label);
        box.append (new_label);
        box.append (show_all_revealer);

        bool expanded = false;
        show_all_button.clicked.connect (() => {
            expanded = !expanded;
            int lines = expanded ? -1 : 2;
            var ellipsize = expanded ? Pango.EllipsizeMode.NONE : Pango.EllipsizeMode.END;

            old_label.lines = lines;
            old_label.ellipsize = ellipsize;
            new_label.lines = lines;
            new_label.ellipsize = ellipsize;
            show_all_button.label = expanded ? _("Show Less") : _("Show All");
        });

        box.map.connect (() => {
            Idle.add (() => {
                show_all_revealer.reveal_child = old_label.get_layout ().is_ellipsized () ||
                                                 new_label.get_layout ().is_ellipsized ();
                return GLib.Source.REMOVE;
            });
        });

        return box;
    }

    private static Gee.ArrayList<string> tokenize (string text) {
        var tokens = new Gee.ArrayList<string> ();
        try {
            var regex = new GLib.Regex ("\\S+|\\s+");
            GLib.MatchInfo match;
            regex.match (text, 0, out match);
            while (match.matches ()) {
                tokens.add (match.fetch (0));
                match.next ();
            }
        } catch (Error e) {
            tokens.add (text);
        }

        return tokens;
    }

    private static void diff_markup (string old_text, string new_text, out string old_markup, out string new_markup) {
        var old_tokens = tokenize (old_text);
        var new_tokens = tokenize (new_text);
        int n = old_tokens.size;
        int m = new_tokens.size;

        if (n == 0 || m == 0 || n > MAX_DIFF_TOKENS || m > MAX_DIFF_TOKENS) {
            old_markup = GLib.Markup.escape_text (old_text);
            new_markup = GLib.Markup.escape_text (new_text);
            return;
        }

        int[,] lcs = new int[n + 1, m + 1];
        for (int i = n - 1; i >= 0; i--) {
            for (int j = m - 1; j >= 0; j--) {
                lcs[i, j] = old_tokens[i] == new_tokens[j]
                    ? lcs[i + 1, j + 1] + 1
                    : int.max (lcs[i + 1, j], lcs[i, j + 1]);
            }
        }

        bool dark = Adw.StyleManager.get_default ().dark;
        string removed = dark ? "#ff7b63" : "#c01c28";
        string added = dark ? "#8ff0a4" : "#26a269";

        var old_builder = new GLib.StringBuilder ();
        var new_builder = new GLib.StringBuilder ();
        int a = 0, b = 0;

        while (a < n || b < m) {
            if (a < n && b < m && old_tokens[a] == new_tokens[b]) {
                old_builder.append (GLib.Markup.escape_text (old_tokens[a]));
                new_builder.append (GLib.Markup.escape_text (new_tokens[b]));
                a++;
                b++;
            } else if (b < m && (a >= n || lcs[a, b + 1] >= lcs[a + 1, b])) {
                new_builder.append (highlight (new_tokens[b], added, false));
                b++;
            } else {
                old_builder.append (highlight (old_tokens[a], removed, true));
                a++;
            }
        }

        old_markup = old_builder.str;
        new_markup = new_builder.str;
    }

    private static string highlight (string token, string color, bool strike) {
        string escaped = GLib.Markup.escape_text (token);
        if (token.strip () == "") {
            return escaped;
        }

        return strike
            ? "<span foreground=\"%s\" strikethrough=\"true\">%s</span>".printf (color, escaped)
            : "<span foreground=\"%s\" weight=\"bold\">%s</span>".printf (color, escaped);
    }
}
