core_files = files(
    'Enum.vala',
    'Constants.vala',
    'QuickAddCore.vala',

    'Utils/Util.vala',
    'Utils/Datetime.vala',
    'Utils/CalDAVAlarms.vala',
    'Utils/ClockJumpDetector.vala',
    'Utils/MarkdownProcessor.vala',
    'Utils/JsonUtils.vala',
    'Utils/Weak.vala',

    'Services/Settings.vala',
    'Services/EventBus.vala',
    'Services/Database.vala',
    'Services/LogService.vala',
    'Services/Store.vala',
    'Services/HttpResponse.vala',
    'Services/Todoist/Todoist.vala',
    'Services/Todoist/TodoistAuth.vala',
    'Services/Todoist/TodoistItems.vala',
    'Services/Todoist/TodoistProjects.vala',
    'Services/GoogleTasks/GoogleTasksAuth.vala',
    'Services/GoogleTasks/GoogleTasks.vala',
    'Services/BackupExporter.vala',
    'Services/ColorSchemeSettings.vala',

    'Services/CalDAV/Core.vala',
    'Services/CalDAV/CalDAVClient.vala',
    'Services/CalDAV/WebDAVClient.vala',
    'Services/Deck/DeckClient.vala',
    'Services/Deck/Core.vala',
    'Services/CalDAV/Providers/Nextcloud.vala',

    'Models/StoreList.vala',
    'Models/TaskList.vala',
    'Models/TaskRow.vala',

    'Layouts/HeaderItem.vala',

    'Widgets/BounceBin.vala',
    'Widgets/ListBoxBinder.vala',
    'Widgets/LoadingButton.vala',
    'Widgets/FilterChips.vala',
    'Widgets/TextView.vala',
    'Widgets/IconColorProject.vala',
    'Widgets/PinButton.vala',
    'Widgets/PriorityButton.vala',
    'Widgets/ItemLabels.vala',
    'Widgets/ItemLabelChild.vala',
    'Widgets/CircularProgressBar.vala',
    'Widgets/StatusButton.vala',
    'Widgets/MarkdownEditor.vala',
    'Widgets/DeadlineButton.vala',

    'Widgets/Calendar/Calendar.vala',
    'Widgets/Calendar/CalendarDay.vala',
    'Widgets/Calendar/CalendarHeader.vala',
    'Widgets/Calendar/CalendarView.vala',
    'Widgets/Calendar/CalendarWeek.vala',
    'Widgets/Calendar/CalendarMonth.vala',
    'Widgets/Calendar/CalendarScroll.vala',

    'Widgets/ContextMenu/MenuItem.vala',
    'Widgets/ContextMenu/MenuSeparator.vala',
    'Widgets/ContextMenu/MenuPicker.vala',
    'Widgets/ContextMenu/MenuCheckPicker.vala',
    'Widgets/ContextMenu/MenuSwitch.vala',
    
    'Widgets/DateTimePicker/ScheduleButton.vala',
    'Widgets/DateTimePicker/DateTimePicker.vala',
    'Widgets/DateTimePicker/TimePicker.vala',
    'Widgets/DateTimePicker/RepeatConfig.vala',
    
    'Widgets/LabelPicker/LabelPicker.vala',
    'Widgets/LabelPicker/LabelRow.vala',
    'Widgets/LabelPicker/LabelButton.vala',
    'Widgets/LabelPicker/LabelsPickerCore.vala',
    'Widgets/LabelPicker/LabelQuickPicker.vala',


    'Widgets/ProjectPicker/ProjectPickerCore.vala',
    'Widgets/ProjectPicker/ProjectPickerPopover.vala',
    'Widgets/ProjectPicker/ProjectPickerRow.vala',
    'Widgets/ProjectPicker/ProjectPickerButton.vala',

    'Widgets/SectionPicker/SectionButton.vala',
    'Widgets/SectionPicker/SectionPicker.vala',
    'Widgets/SectionPicker/SectionPickerRow.vala',

    'Widgets/ReminderPicker/ReminderButton.vala',
    'Widgets/ReminderPicker/ReminderPicker.vala',
    'Widgets/ReminderPicker/ReminderRow.vala',
    
    'Objects/BaseObject.vala',
    'Objects/Color.vala',
    'Objects/DueDate.vala',
    'Objects/Item.vala',
    'Objects/Label.vala',
    'Objects/Project.vala',
    'Objects/Queue.vala',
    'Objects/Reminder.vala',
    'Objects/Section.vala',
    'Objects/Attachment.vala',
    'Objects/ObjectEvent.vala',
    'Objects/Source.vala',
    'Objects/TranslationMetric.vala',
    'Objects/Release.vala',
    
    'Objects/Filters/Inbox.vala',
    'Objects/Filters/Pinboard.vala',
    'Objects/Filters/Scheduled.vala',
    'Objects/Filters/Today.vala',
    'Objects/Filters/Priority.vala',
    'Objects/Filters/Completed.vala',
    'Objects/Filters/Labels.vala',
    'Objects/Filters/Tomorrow.vala',
    'Objects/Filters/Anytime.vala',
    'Objects/Filters/Repeating.vala',
    'Objects/Filters/Unlabeled.vala',
    'Objects/Filters/FilterItem.vala',
    'Objects/Filters/AllItems.vala'
)

if get_option('evolution')
    core_files += 'Services/CalendarEvents/CalendarEvents.vala'
    core_files += 'Services/CalendarEvents/DateIterator.vala'
    core_files += 'Services/CalendarEvents/DateRange.vala'
    core_files += 'Services/CalendarEvents/Util.vala'
endif

if get_option('goa')
    core_files += 'Services/GOA.vala'
endif

chrono_dep = dependency('chrono', fallback: ['chrono', 'libchrono_dep'])

core_deps = [
  chrono_dep,
  gio_dep,
  glib_dep,
  gee_dep,
  gtk_dep,
  sqlite3_dep,
  libadwaita_dep,
  json_dep,
  libsoup_dep,
  libical_dep,
  libsecret_dep,
  libspelling,
  gtksourceview_dep
]

if get_option('evolution')
    if libecal_dep.found()
        core_deps += libecal_dep
        core_deps += libedataserver_dep
    endif
endif

if get_option('goa')
    if goa_dep.found()
        core_deps += goa_dep
    endif
endif

core_lib = shared_library(
    'planify',
    core_files,
    dependencies: [ core_deps, m_dep ],
    install: true,
    install_dir: [true, join_paths(get_option('includedir'), 'planify'), true],
    soversion: '0',
    version: '0.1'
)

core_dep = declare_dependency(
    link_with: core_lib,
    dependencies: core_deps,
    include_directories: include_directories('.')
)

install_data(
    'planify.deps',
    install_dir: join_paths(get_option('datadir'), 'vala', 'vapi')
)

pkgconfig.generate(
    core_lib,
    filebase: 'planify',
    version: meson.project_version(),
    name: 'Planify',
    description: 'Extension endpoint to the Planify application',
    subdirs: 'planify',
    libraries: core_deps
)

