# Planify Cross-Platform Application Specification

**Document status:** Draft for a Linux/macOS implementation
**Source application:** Planify, version 4.21.3 in this repository
**Primary purpose:** Define user-visible behavior and compatibility requirements for a cross-platform implementation in another programming language.

## 1. Executive Summary

Planify is an offline-first personal task manager. A user organizes tasks as a hierarchy of projects, sections, tasks, and subtasks, with labels, priorities, dates, recurrence, reminders, attachments, favorites, and archive/trash states.

The implementation must provide:

- A native desktop application for Linux and macOS.
- A persistent local data store that survives restarts and remains usable offline.
- Synchronization with one or more external task or calendar sources.
- Project and task views, quick entry, search, filtering, sorting, reminders, and productivity summaries.
- Backup, restore, migration, localization, command-line, and desktop integration.
- User-configurable appearance, window layout, notification behavior, and task-editing preferences.
- User CSV export for Stylesheets

The target implementation may replace GTK/Vala, GSettings, D-Bus, and GNOME libraries, but it must preserve the product behavior, SQLite compatibility, backup compatibility, and integration semantics described below.

## 2. Scope and Terminology

### 2.1 In scope

- Core task-management behavior.
- Local SQLite persistence and JSON backup/restore.
- Todoist, CalDAV, Nextcloud, Google Tasks, and Evolution/GOA integration behavior.
- Desktop notifications, deep links, CLI use, quick add, search provider behavior, and background operation.
- Linux/macOS packaging and platform substitutions.
- Accessibility, localization, responsive layout, date/time, and recurrence behavior.

### 2.2 Out of scope for the initial specification

- Preserving the GTK widget implementation or Vala class layout.
- Requiring GNOME-specific services on macOS.
- Reproducing the existing visual design pixel for pixel.
- Implementing a public web service or browser client.
- Server-side multi-user collaboration beyond provider capabilities.

### 2.3 Core terms

| Term | Meaning |
|---|---|
| Source | A local or remote provider that owns projects and tasks, such as Local, Todoist, CalDAV, or Google Tasks. |
| Project | A top-level list or calendar-backed collection; projects may be nested. |
| Section | A named grouping inside a project. |
| Item/Task | A task with content, description, due data, priority, labels, reminders, and optional subtasks. |
| Subtask | An item with a non-empty parent task ID. |
| Label | A reusable name and color associated with tasks and owned by a source. |
| Queue | A pending local mutation that could not be sent to a remote source. |
| OEvent | An auditable history/change record for an item or project. |

## 3. Platform and Deployment Requirements

### 3.1 Linux

- Support common Linux distributions with a native desktop package or self-contained bundle.
- Integrate with desktop notifications and the session desktop.
- Store application data in the platform user-data directory.
- Optionally integrate with system credentials, desktop portals, startup registration, and Evolution/calendar services.
- Support Unicode, locale-aware dates, 12/24-hour formats, and alternate week starts.

### 3.2 macOS

- Provide a native macOS application package or universal build.
- Store application data in the macOS application-support location.
- Use macOS secure credential storage rather than plain-text credentials.
- Use macOS notifications and wake/resume events.
- Register deep links with the application, without assuming Linux D-Bus or freedesktop paths.
- Use native file panels and native app menu conventions.
- Support locale, system appearance, accessibility, and locale-aware date/time behavior.

### 3.3 Common runtime rules

- Opening the app must work offline.
- The app must not require provider credentials for the local source.
- The UI must be responsive while network operations and large imports run.
- A provider failure must not prevent the user from reading or editing locally stored tasks.
- Background operation must preserve notifications and pending sync work.
- The implementation must use one consistent local time-zone model and handle clock jumps and system sleep.

## 4. Architecture Constraints

The target should use an offline-first model:

1. Load source, project, section, item, label, reminder, and attachment state from local storage.
2. Render the UI from local state immediately.
3. Apply user mutations locally first.
4. Publish a provider-specific mutation when the source is connected.
5. Queue mutations for retry when the provider is unavailable.
6. Merge provider changes from a complete or incremental synchronization.

An event bus or equivalent observer mechanism must notify relevant views after source, project, section, item, label, reminder, attachment, pin, archive, deletion, and reorder changes.

The implementation must maintain an in-memory store/index layer but treat SQLite as the durable source of truth.

## 5. Domain Model

### 5.1 Source

Required fields:

- `id`: globally unique source ID.
- `source_type`: `none`, `local`, `todoist`, `google-tasks`, or `caldav`.
- `display_name`.
- `added_at`, `updated_at`, `last_sync`.
- `is_visible`, `child_order`, `sync_server`.
- provider-specific credentials, account names, server URLs, calendars, sync tokens, and timestamps.

Rules:

- A local source must exist after startup if no source exists.
- Sources can be enabled/disabled and ordered in the sidebar.
- Source deletion removes its projects and provider-owned dependent data according to provider and cascade rules.
- Synchronization of one source must not block or duplicate synchronization of another source.
- A source sync already in progress must ignore duplicate triggers until the active sync finishes.

### 5.2 Project

Required fields:

- `id`, `name`, `color`.
- `source_id` and provider/backend type.
- `parent_id` for nested projects.
- `inbox_project`, `team_inbox`.
- archive/delete/favorite flags.
- list or board view style.
- sort order and sorted-by mode.
- icon style and emoji.
- completed-task visibility.
- description, due date, markdown setting, and extra provider data.

Rules:

- The inbox is a special project identified by the `local-inbox-project-id` preference.
- Projects may be nested.
- Deleting or archiving a project must remove or archive its visible child state consistently.
- Project lists and project sections must support stable manual ordering.
- Project sorting can be manual or alphabetical, ascending or descending.
- A project can expose list view or board view.
- The implementation must preserve project data belonging to disconnected providers.

### 5.3 Section

Required fields:

- `id`, `name`, `project_id`.
- `archived_at`, `added_at`, `section_order`.
- collapsed, deleted, archived, hidden states.
- description and provider extra data.

Rules:

- Sections belong to exactly one project.
- Sections have stable display order.
- Archiving and deleting a section must update the project and task views.
- A CalDAV-backed section may correspond to a calendar/list and hold provider ETag or iCalendar metadata.

### 5.4 Task

Required fields:

- `id`, `content`, `description`.
- `due` data, `added_at`, `completed_at`, `updated_at`.
- `project_id`, `section_id`, `parent_id`.
- priority, child order, day order.
- checked/completed and deletion/trash states.
- pinned/collapsed states.
- label IDs/names.
- provider extra data.
- `item_type`, calendar event UID, deadline date, responsible UID.

Rules:

- Tasks have 1–4 presentation priority levels:
  - priority 1: high;
  - priority 2: medium;
  - priority 3: low;
  - priority 4: no priority.
- Internally, existing provider-compatible values can use the reverse numeric scale. New implementations must use a stable externally documented mapping.
- A task can belong to a project and optionally a section.
- A subtask is identified by `parent_id`.
- Moving a task updates project, section, and parent atomically.
- Moving/reparenting a task must invalidate old and new subtask caches.
- Completed subtasks and completed parent tasks must not produce broken task counts.
- Completing a task must set completion time and emit completion-specific UI behavior.
- Uncompleting a task must clear completion time.
- Deleted, archived, trash, and completed states must remain distinguishable.

### 5.5 Due dates and recurrence

Required due fields:

- date/time string.
- recurrence description.
- time zone.
- recurrence type: minute, hour, day, week, month, year, or none.
- interval, count, end date, end count, last-day-of-month, and completion-relative behavior.

Rules:

- A date-only task has no time component.
- A timed task preserves its date, time, and zone.
- Recurrence can be provider-defined or locally configured.
- Completing a recurring task creates or advances to the next occurrence without deleting the recurrence definition.
- Recurrence does not end before the configured end date/count.
- Invalid or unreadable provider dates must not crash or fire repeatedly.
- Smart date recognition is user-configurable.

### 5.6 Reminder

Required fields:

- `id`, `item_id`, `notify_uid`.
- absolute or relative type.
- absolute due date or offset in minutes.
- deleted state and last fired occurrence.

Rules:

- A completed task must not retain an active reminder.
- Absolute reminders fire at their configured date/time.
- Relative reminders fire relative to the task due date.
- Automatic reminders are user-configurable: at due time or 10, 30, 45, 60, 120, or 180 minutes before.
- Once fired, a one-off reminder is deleted.
- Recurring-task reminders persist and track the occurrence already fired.
- Moving a reminder or task to another time cancels the old timer and creates a new schedule.
- Past reminders encountered during startup should be handled once; they must not be sent repeatedly.
- A reminder with no valid date/time cannot be scheduled.

### 5.7 Label

Required fields:

- `id`, `name`, `color`, `item_order`.
- deleted/favorite flags.
- backend type and source ID.

Rules:

- Labels are unique by name within a source.
- A label belongs to a source.
- Label counts must reflect active tasks and update after task add/update/delete/archive/label changes.
- A label can be favorite, favorite-only filtering can be enabled.
- Renaming or deleting a label must update all associated tasks.

### 5.8 Attachments

Required fields:

- `id`, `item_id`, `file_type`, `file_name`, `file_size`, `file_path`.

Rules:

- Copy a selected file into application-managed storage when possible.
- If copying fails, preserve an original file link and do not pretend the copy succeeded.
- Deleting an item removes or orphan-cleans its attachments according to deletion policy.
- Opening an attachment must use the platform file launcher.

### 5.9 Change history and queue

OEvent records must capture event type, date, object type/ID, key, old/new value, and parent item/project context.

The queue must capture:

- unique operation ID;
- object ID and temporary ID;
- operation name/query;
- serialized arguments;
- source ID;
- creation date.

Pending mutations must survive restarts. The implementation must not enqueue duplicate operations for the same mutation/version.

## 6. Persistence Specification

### 6.1 Local data location

The existing application stores data at:

`<platform user data dir>/io.github.alainm23.planify/database.db`

The cross-platform implementation must honor the platform’s application-data directory. Linux compatibility should retain the existing XDG-style path. macOS compatibility may use an application-support path but must provide migration from an existing Linux copy only through an explicit import/restore operation.

### 6.2 SQLite tables

The implementation must support or migrate the following logical tables:

- `Labels`
- `Projects`
- `Sections`
- `Items`
- `Reminders`
- `Queue`
- `CurTempIds`
- `Attachments`
- `OEvents`
- `Sources`

Minimum relational behavior:

- `Sections.project_id` references `Projects.id`.
- `Reminders.item_id` references `Items.id`.
- `Attachments.item_id` references `Items.id`.
- Labels have a unique `(name, source_id)` constraint.
- Foreign-key cascading must cover supported deletion operations.
- Items and projects use text IDs rather than numeric database identities.

The new implementation must run schema patches/migrations for an existing database, preserve unknown columns where practical, verify database integrity at startup, and show a recoverable database error view if integrity fails.

### 6.3 Index and cache requirements

Indexes must support at least reminders by item and attachments by item. The implementation should add indexes for common project, section, source, parent, completion, and due-date queries.

Cache invalidation is required when:

- a task is added, updated, deleted, completed, moved, reparented, or archived;
- a project or section changes;
- labels or reminders change;
- a source is deleted or replaced.

## 7. Core Functional Requirements

### 7.1 Startup

On startup:

1. Initialize localization and application configuration.
2. Open and migrate the SQLite database.
3. Verify database integrity.
4. Load sources, projects, sections, tasks, labels, reminders, attachments, and preferences.
5. Create a local source if none exists.
6. Create a local inbox and tutorial project only for a fresh database.
7. Initialize notifications and periodic time monitoring.
8. Restore the window, pane, sidebar, and home view.
9. Start connected source synchronization asynchronously.
10. Schedule periodic synchronization.
11. Render local data before network sync completes.

The app must support opening, resetting, hidden/background, help, version, and language options.

### 7.2 Inbox

- The inbox is the default capture location.
- Creating a task without a destination uses the inbox unless a preference or UI action specifies otherwise.
- The inbox remains identifiable across backup restore.

### 7.3 Today

- Show tasks due today.
- Include overdue tasks when configured.
- Support completed-task visibility.
- Support configured sort order and ascending/descending behavior.
- Update at midnight and after system resume.

### 7.4 Scheduled

- Provide day, range, month, and overdue presentations.
- The week start is configurable.
- Tasks must move consistently when their due date changes.
- Completed/archived tasks must follow configured filters.

### 7.5 Projects

- Support list and board views.
- Support project nesting.
- Support sections, section collapse, manual sort, alphabetical sort, and project reorder.
- Support favorite projects.
- Support archived projects and project trash/deletion state.
- Support project description and emoji/icon presentation.

### 7.6 Tasks

- Create, edit, duplicate, delete, archive, unarchive, complete, uncomplete, pin, move, reparent, and reorder tasks.
- Edit content and description inline or in a details panel.
- Assign project, section, parent, labels, priority, due date/time, deadline, reminders, and attachments.
- A task details panel must open and close independently for separate app windows.
- Multi-select must support bulk completion, movement, deletion, and unselection.
- Drag-and-drop must support moving tasks between project/section/parent positions.
- Undo must reverse the latest supported user action.

### 7.7 Labels and filters

- Create, rename, recolor, reorder, favorite, and delete labels.
- Support label-based views.
- Support active filters for priority, project, label, due/scheduled, complete, recurring, unlabeled, and custom saved combinations.
- Filter state and sort state must survive restarts.

### 7.8 Search

- Search task content and relevant metadata.
- Support quick find by task, project, section, label, and filter.
- Search provider/D-Bus integration must expose app searches to the desktop when available.

### 7.9 Productivity

- Track completed tasks.
- Provide summaries, heat maps, daily/weekly goals, and completion totals.
- Support dynamically calculated goals if enabled.

## 8. Interaction and UI Requirements

- Responsive layout must support a collapsed sidebar below approximately 675 CSS pixels or equivalent app window width.
- The details sidebar can be enabled independently and have a minimum practical width.
- Window size, maximum state, pane split position, mobile/responsive state, and home view must persist.
- Light, dark, and system appearance must be available.
- Optional accent/color modes must not reduce text contrast.
- Markdown rendering and editing must be configurable globally and per project.
- Task completion can happen instantly or after a 2.5-second confirmation window.
- Keyboard shortcuts must include navigation, quick add, search, task completion, and undo.
- Drag and drop must use stable IDs and avoid duplicate insertion during async updates.

## 9. Synchronization Requirements

### 9.1 General behavior

- Network synchronization is periodic, manual, and startup-triggered.
- Offline mutations are saved locally and queued for provider delivery.
- Each source has independent status: idle, syncing, finished, failed, or rate-limited.
- Duplicate sync triggers must not create overlapping provider sync operations.
- Provider limits and transient failures must trigger bounded retry/backoff.
- Sync must not overwrite newer local edits without a conflict policy.
- Provider IDs and ETags must remain stable across a round trip.
- Temporary IDs must be replaced with provider IDs and referenced in pending operations.

### 9.2 Todoist

- Authentication supports browser OAuth callback and direct token entry.
- Resource synchronization uses projects, sections, tasks, labels, reminders, and sync tokens.
- Sync status codes from provider operations must be surfaced.
- The implementation must queue mutations and merge provider changes.
- 429/rate-limit responses must schedule retry and display a resume time.
- Migration/reconnection must be available after provider API changes.
- The app must identify provider-owned data and not present it as local.

### 9.3 CalDAV

- Discover and authenticate CalDAV endpoints.
- Support standard servers and provider-specific Nextcloud login flows.
- Support basic authentication, bearer/session credentials, ignore-SSL policy only when explicitly selected, and optional client certificates.
- Use WebDAV `PROPFIND`, `REPORT`, and calendar/task methods.
- Support iCalendar UID/ETag round trips.
- Preserve tasks with duplicate/conflicting UIDs without overwriting existing records.
- Queue mutations while offline and flush pending operations during sync.
- Detect server conflicts and preserve a conflict status instead of silently replacing local changes.

### 9.4 Google Tasks

- Support OAuth authorization and refresh tokens.
- Synchronize task lists and tasks incrementally when supported.
- Honor provider updated timestamps and deletion markers.
- Preserve parent task relationships and provider task IDs.

### 9.5 Evolution/GOA

- Evolution and GNOME Online Accounts integration are optional platform integrations.
- Discover linked calendar sources and events when enabled.
- Map calendar components to tasks only according to explicit user settings.
- Removing a component must detach it from the linked task rather than delete unrelated task data.

### 9.6 Local source

- The local source never performs network sync.
- It supports all core task operations.
- It can be exported, backed up, and restored.

## 10. Backup and Restore

### 10.1 Backup JSON

Backup format version must remain identifiable as `2.0` or advance through an explicit, backwards-readable format.

Top-level required data:

- `version`
- `date`
- `settings`
- `sources`
- `labels`
- `projects`
- `sections`
- `items`
- `reminders`
- `attachments`

Settings must include:

- the local inbox project ID;
- preferences that should be portable;
- machine/window/background fields only when explicitly intended.

Provider account data must be exported only according to the backup implementation’s security design. Existing backup compatibility must not expose credentials in logs or UI text.

### 10.2 Restore

- Read future and older backup versions without crashing.
- Skip unknown fields and unknown preference keys.
- Validate enum values and preference types.
- Restore portable preferences and the local inbox.
- Restore provider sources and provider-owned objects only if credentials/data can be restored safely.
- Do not silently replace a database with partial restore data.
- Offer an explicit merge/replace policy when restoring into a non-empty database.

### 10.3 Automatic backup

- Support automatic backup after a fresh database or according to user preference.
- Store a configurable maximum number of backups.
- Record the last backup date.
- Support extra backup folders.

## 11. Command-Line Interface

The implementation must expose a CLI with at least:

- `list-projects`
- `list`
- `add`
- `update`
- `backup`
- `delete`

Required options include project/section IDs and names, task ID, content, description, parent ID, priority, due date, labels, pinned state, and completion state.

Priority CLI input must remain user-friendly:

- `1` = high;
- `2` = medium;
- `3` = low;
- `4` = none.

Task IDs and project/section IDs must take precedence over names.

CLI output must provide machine-readable JSON for list and project operations. Errors must identify invalid IDs and fields and return a non-zero process status.

The CLI must operate against the same SQLite database and synchronize with or notify a running app through the platform’s IPC mechanism.

## 12. Desktop and Process Integration

### 12.1 Deep links

Support application URLs such as:

- `planify://auth?...`
- `planify://project/<project-id>`
- `planify://item/<item-id>`

Deep links must activate the app and select/open the referenced project or item.

### 12.2 Quick add

- Provide a separate quick-add entry point.
- Preserve last project/section if configured.
- Optionally keep quick add open after creation.
- Close on focus loss if configured.
- Keep properties such as project/section by preference.

### 12.3 Desktop IPC/search

- A desktop search provider should expose searchable application items.
- The running application should receive add/update/delete notifications from the CLI or other local process.
- Linux may use D-Bus; macOS must use an equivalent IPC mechanism or local service.

### 13. Security and Privacy

- Store OAuth and account credentials in secure platform credential storage.
- Never include credentials or access tokens in logs, backups, issue reports, or UI text.
- OAuth state must use a sufficient random anti-CSRF value.
- Callback URLs must be validated before account creation.
- Network timeouts and TLS verification must be explicit.
- Disabling TLS verification or trusting a client certificate is opt-in and clearly identified.
- Attachment paths must not be executed or interpreted as remote content.
- Exported JSON must exclude secrets unless an explicit encrypted secret export is implemented.
- Crash logs must avoid task content and account identifiers where possible.

## 14. Internationalization and Accessibility

- Externalize all user-visible strings.
- Support RTL languages, non-Latin text, and pluralization.
- Use locale-aware date and time formatting.
- Preserve locale-independent provider and database IDs.
- Use accessible labels, keyboard navigation, focus indication, and screen-reader metadata.
- Do not rely on color alone for priority or status.
- Support font scaling and high text contrast.
- Validate text layout and wrapping for long project/task names.

## 15. Preferences

The implementation must preserve these preference categories:

- new-task position;
- clock format;
- project sort mode/order;
- task-completion behavior;
- appearance/system appearance;
- default priority and week start;
- window geometry and pane layout;
- quick-add behavior;
- Today, All Tasks, Label, and Scheduled sorting/filtering;
- underline completed tasks;
- inbox project ID;
- startup/background behavior;
- home view;
- mobile/slim layout;
- Markdown, spelling, smart dates, and details sidebar;
- automatic reminders;
- accent and font settings;
- dynamic and fixed productivity goals;
- backup behavior and extra folders;
- calendar source enablement.

Unknown, removed, or type-incompatible preference values must fall back safely to defaults.

## 16. Platform Dependency Mapping

| Existing dependency | Required behavior | Linux/macOS substitute |
|---|---|---|
| GTK4/libadwaita | Desktop UI and responsive split views | Native UI toolkit or shared cross-platform UI framework |
| Vala/GLib | Application/runtime primitives | Language/runtime with equivalent async, locale, file, JSON, and date support |
| GSettings | Preferences | Native settings plus portable settings import/export |
| SQLite | Durable local database | SQLite library or embedded equivalent with compatible schema |
| libsoup/JSON-GLib | HTTP and JSON | Standard HTTP/JSON libraries |
| Secret Service/libsecret | Credential storage | Keychain/credential manager on macOS and Linux |
| D-Bus | Desktop IPC | D-Bus on Linux; native IPC/XPC or local socket on macOS |
| libportal | Desktop portal operations | Native file/open integrations |
| Evolution/GOA | Calendar/account discovery | Optional native account/calendar integrations |
| libical | Calendar parsing | Compatible iCalendar library |
| gettext/POT/PO | Localization | Native localization catalogs or equivalent |
| libspelling/GTKSourceView | Text editing/spell check | Platform or embedded Markdown editor |

## 17. Migration Requirements

The implementation must include or define a migration path for:

- existing SQLite databases;
- existing GSettings/preferences;
- existing backup JSON;
- Todoist, CalDAV, Google Tasks, and provider account metadata;
- temporary ID mappings;
- provider sync tokens;
- reminder timers and fired occurrences;
- attachment copies and original file links;
- installed CLI name/data location;
- deep link and IPC registration;
- translations and application resources.

The migration must be versioned and reversible enough that a failed migration leaves the original database intact or provides a backup.

## 18. Acceptance Criteria

### 18.1 Data and lifecycle

1. Fresh startup creates a local source, inbox project, tutorial project, and default labels.
2. Restart restores projects, sections, tasks, labels, reminders, attachments, preferences, and window state.
3. Database integrity failure presents a recoverable error view.
4. Deleting a project cascades consistently to sections/tasks or marks them unavailable.
5. Reparenting and moving tasks update both old and new hierarchy caches.
6. Duplicate label names within a source are rejected.
7. Completed tasks keep completion timestamps and can be restored.

### 18.2 Views and interaction

1. Inbox, Today, Scheduled, Labels, All Tasks, and project views show the same source-of-truth data.
2. List/board switches preserve project task membership.
3. Manual and alphabetical project sort modes work in both directions.
4. Drag/reorder operations remain stable across restart and sync.
5. Multi-select operations do not leave stale UI rows.
6. Quick add creates tasks in the selected or saved project.
7. Search returns tasks and project objects consistently.

### 18.3 Time and reminders

1. Midnight rechecks change Today/Scheduled views.
2. System sleep/resume or clock jump reschedules reminders.
3. A past one-off reminder fires once.
4. A recurring reminder persists and waits for the next occurrence.
5. Mute/automatic-reminder settings consume or schedule reminders according to the selected behavior.

### 18.4 Sync

1. Provider sync does not block local startup or UI editing.
2. Repeated sync triggers do not overlap for the same source.
3. Offline mutations survive restart and are retried.
4. Provider conflict responses are surfaced and not silently destructive.
5. Todoist sync tokens, CalDAV ETags/UIDs, and Google updated timestamps survive a round trip.
6. Temporary IDs are replaced consistently.

### 18.5 Backup, CLI, and desktop integration

1. Version 2 backup data exports and imports on both platforms.
2. A restore with unknown fields/preferences succeeds with safe defaults.
3. CLI add/list/update/delete/backup operations affect the same database as the desktop app.
4. CLI invalid input and missing IDs return clear errors and non-zero status.
5. Deep links open the correct project/task.
6. Notifications fire and remain actionable after app restart.

### 18.6 Cross-platform parity

1. Linux and macOS builds share one domain-model test suite.
2. The same SQLite fixture yields the same task hierarchy and due/reminder state.
3. The same backup fixture produces equivalent source, project, section, task, label, and reminder data.
4. Locale and timezone fixtures pass on both platforms.
5. Credentials are never written to application plaintext storage.

## 19. Test Baseline

The current repository provides test categories that should be retained or recreated in the new implementation:

- CLI argument parsing and task validation.
- Priority conversion.
- Store and database behavior.
- Item sorting, reparenting, cache invalidation, and label uniqueness.
- Section cache behavior.
- Source lifecycle and deletion.
- CalDAV completion, UID, round-trip, and sync-failure behavior.
- Recurring deadlines and clock jumps.
- Delete/completed-task behavior.
- UI memory and transition scenarios.

The target implementation should add macOS-specific tests for keychain access, app wake/resume, notification permissions, deep links, native file paths, and application-support storage.

## 20. Open Implementation Decisions

The report intentionally leaves these implementation choices open:

- Cross-platform UI framework.
- Shared/local model architecture and language runtime.
- macOS packaging and update mechanism.
- Linux package/bundle strategy.
- Exact secure credential export policy.
- Whether to continue maintaining a CalDAV queue in SQLite or use a provider-neutral operation journal.
- Conflict-resolution UX for server-side edits.
- Whether a macOS release supports Evolution/GOA-style integrations or replaces them with native account/calendar APIs.

The implementation team must resolve these decisions with versioned decisions and compatibility tests before the first production migration.
