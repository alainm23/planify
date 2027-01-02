test_caldav_integration = executable(
    'test-caldav-integration',
    'test-caldav-integration.vala',
    dependencies: [ core_dep, glib_dep ],
    install: false
)

test('caldav-integration', test_caldav_integration, timeout: 60, suite: ['caldav-integration'],
    env: ['XDG_DATA_HOME=' + meson.current_build_dir() / 'test-caldav-data'])

test_cli_sources = [
    'test-cli-runner.vala',
    'cli/test-argument-parser.vala',
    'cli/test-task-validator.vala',
    'cli/test-priority-conversion.vala',
    join_paths(meson.project_source_root(), 'cli', 'ArgumentParser.vala'),
    join_paths(meson.project_source_root(), 'cli', 'TaskValidator.vala')
]

test_cli = executable(
    'test-cli',
    test_cli_sources,
    dependencies: [ core_dep, glib_dep ],
    install: false
)

test('cli', test_cli, timeout: 30, suite: ['cli'])

test_core_sources = [
    'test-core-runner.vala',
    'core/scratch-database.vala',
    'core/test-item-sorting.vala',
    'core/test-all-items-filter.vala',
    'core/test-subitem-cache.vala',
    'core/test-item-reparent.vala',
    'core/test-label-unique.vala',
    'core/test-section-cache.vala',
    'core/test-caldav-completion.vala',
    'core/test-caldav-duplicate.vala',
    'core/test-caldav-roundtrip.vala',
    'core/test-caldav-sync-failure.vala',
    'core/test-caldav-uid.vala',
    'core/test-deck-url.vala',
    'core/test-recurring-deadline.vala',
    'core/test-item-memory.vala',
    'core/test-source-lifecycle.vala',
    'core/test-delete-completed-tasks.vala',
    'core/test-delete-async.vala',
    'core/test-section-cache.vala',
    'core/test-store.vala',
    'core/test-clock-jump.vala',
    'core/test-task-list.vala'
]

test_core = executable(
    'test-core',
    test_core_sources,
    dependencies: [ core_dep, glib_dep ],
    install: false
)

test_schema = configure_file(input: '../data/io.github.alainm23.planify.gschema.xml',
    output: 'io.github.alainm23.planify.gschema.xml', copy: true)
test_schemas = custom_target('test-schemas',
    input: test_schema,
    output: 'gschemas.compiled',
    command: [find_program('glib-compile-schemas'), meson.current_build_dir()],
    build_by_default: true)

test('core', test_core, timeout: 30, suite: ['core'], depends: test_schemas,
    env: ['XDG_DATA_HOME=' + meson.current_build_dir() / 'test-core-data',
          'GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(), 'GSETTINGS_BACKEND=memory'])

# Repeated mapped layout transitions need more time under software rendering/profilers.
test('ui-memory', test_ui_memory, timeout: 90, suite: ['widgets'], depends: test_schemas,
    env: ['XDG_DATA_HOME=' + meson.current_build_dir() / 'ui-memory/test-core-data',
          'GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
          'GSETTINGS_BACKEND=memory', 'GTK_A11Y=none'])

# Run under a display (for example xvfb-run); return 77 when GTK is unavailable.
test_calendar_memory = executable(
    'test-calendar-memory',
    'test-calendar-memory.vala',
    dependencies: [ core_dep, glib_dep ],
    install: false
)

test('calendar-memory', test_calendar_memory, timeout: 30, suite: ['widgets'], depends: test_schemas,
    env: ['GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
          'GSETTINGS_BACKEND=memory', 'GTK_A11Y=none'])

test_date_time_picker = executable(
    'test-date-time-picker',
    'test-date-time-picker.vala',
    dependencies: [ core_dep, glib_dep ],
    install: false
)

test('date-time-picker', test_date_time_picker, timeout: 30, suite: ['widgets'], depends: test_schemas,
    env: ['GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
          'GSETTINGS_BACKEND=memory', 'GTK_A11Y=none'])

test_markdown_editor = executable(
    'test-markdown-editor',
    'test-markdown-editor.vala',
    dependencies: [ core_dep, glib_dep ],
    install: false
)

test('markdown-editor', test_markdown_editor, timeout: 30, suite: ['widgets'], depends: test_schemas,
    env: ['GSETTINGS_SCHEMA_DIR=' + meson.current_build_dir(),
          'GSETTINGS_BACKEND=memory', 'GTK_A11Y=none'])
