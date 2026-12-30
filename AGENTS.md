# AGENTS.md

Notes for AI coding and review agents working on Planify. Humans may find them useful too.
Contributions follow [AI_POLICY.md](AI_POLICY.md): the person who opens a pull request is responsible for it.

## Project

Planify is a task manager for GNOME, written in Vala with GTK 4 and libadwaita.
It syncs with Todoist, Nextcloud and other CalDAV servers, Nextcloud Deck and Google Tasks, and works offline.

- `core/`: models (`core/Objects`), services and the Store (`core/Services/Store.vala`), shared widgets.
- `src/`: the app: views, layouts, widgets and dialogs.
- `quick-add/`, `cli/`, `search-provider/`: the Quick Add window, `planify-cli` and the GNOME Shell search provider.
- `data/`: metainfo, desktop file, GSettings schema, icons, UI resources and CSS (`data/resources/stylesheet/`).
- `test/`: core tests (`test/core`), CLI tests and widget tests.

Read [ARCHITECTURE.md](ARCHITECTURE.md) before changing how data flows or how lists are shown.

## Build and test

```sh
meson setup build -Dprofile=development
ninja -C build
meson test -C build core cli --print-errorlogs
xvfb-run meson test -C build --suite widgets --print-errorlogs
```

The Flatpak manifest used by CI is `build-aux/io.github.alainm23.planify.Devel.json`.
New source files must be added to the right `meson.build`. `po/POTFILES` and the translation files are updated by a GitHub Action, so pull requests don't need to touch `po/`.
Tests in `test/` are welcome but not required.

## Conventions

- Code, identifiers, log messages and comments are in English. Add comments only for non-obvious reasons or workarounds.
- New files start with the GPL-3.0 header used by the other files.
- Build widgets in a `construct` block. Constructors only call `Object (...)`.
- Connect signals through the class's `signal_map` / `signals_map` and disconnect them in `clean_up ()`.
- Services are singletons: `Services.Store.instance ()`, `Services.Settings.get_default ()`, `Services.EventBus.get_default ()`.
- The Store is the source of truth. Views change data through the Store and follow `objects_changed`; they don't add or remove rows themselves.
- Rows in a `Gtk.ListView` are reused for other tasks while scrolling: a row must not keep anything of its former task.
- User-facing strings are marked with `_()`. Don't change existing strings without a reason, since that breaks their translations.
- Changes must keep working for every source: local, Todoist, CalDAV/Nextcloud, Nextcloud Deck and Google Tasks.
- Follow the [GNOME HIG](https://developer.gnome.org/hig/): standard widgets, tooltips on icon-only buttons, keyboard navigation.
- User-facing changes are listed in `data/io.github.alainm23.planify.metainfo.xml.in.in` when a release is prepared.

## Review guidelines

When reviewing a pull request, focus on bugs and regressions rather than style. In particular:

- Signals connected without being disconnected in `clean_up ()`, and objects kept alive by closures.
- State left on a recycled list row, or a row that shows the wrong task after scrolling.
- Changes that only work for one source, or that skip the Store and edit lists directly.
- Data loss: database migrations, backups, deleting or moving tasks, conflicts during sync.
- Credentials, tokens or task contents written to logs, and network requests that ignore errors.
- Missing `_()` on new user-facing strings, missing tooltips on icon-only buttons, new files missing from `meson.build`.

Don't ask for changes to `po/` or for new tests; both are optional for contributors.

Point to the file and line, describe the scenario that fails, and say whether it is certain from the code or needs testing in the app.
Don't comment on formatting that `vala-lint` (`.vala-lint.conf`) already checks.
