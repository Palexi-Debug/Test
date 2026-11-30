import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';
import 'package:lanis/utils/liblanis_ui.dart';
import 'package:lanis/applets/conversations/view/shared.dart';
import 'package:lanis/applets/timetable/definition.dart';
import 'package:lanis/applets/timetable/student/student_timetable_settings.dart';
import 'package:lanis/applets/timetable/student/timetable_helper.dart';
import 'package:lanis/generated/l10n.dart';
import 'package:lanis/l10n/account_type_ui.dart';
import 'package:lanis/utils/root_nav.dart';
import 'package:lanis/view/settings/settings_page_builder.dart';
import 'package:lanis/widgets/combined_applet_builder.dart';

const List<String> _dayShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
const List<String> _dayLong = [
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];

/// Einstellung (Experimente): neues "Stundenplan anpassen"-Menü.
const String newTimetableSettingsKey = 'new-timetable-settings-ui';

/// Wählt je nach Experimente-Schalter das neue oder das klassische Menü.
class TimetableSettingsEntry extends ConsumerWidget {
  final bool showBack;
  const TimetableSettingsEntry({super.key, this.showBack = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on =
        ref
            .watch(sharedOverAccountSettingsProvider)
            .getString(newTimetableSettingsKey) ==
        '1';
    return on
        ? StudentTimetableSettingsNew(showBack: showBack)
        : StudentTimetableSettings(showBack: showBack);
  }
}

/// Neues "Stundenplan anpassen": eigene Stunden hinzufügen, Stunden ausblenden.
class StudentTimetableSettingsNew extends ConsumerSettingsColours {
  final Function? openDrawerCb;
  final bool showBack;
  const StudentTimetableSettingsNew({
    super.key,
    this.openDrawerCb,
    this.showBack = true,
  });

  @override
  ConsumerState<StudentTimetableSettingsNew> createState() =>
      _StudentTimetableSettingsNewState();
}

class _StudentTimetableSettingsNewState
    extends ConsumerSettingsColoursState<StudentTimetableSettingsNew> {
  String _time(BuildContext context, SphTimeOfDay t) =>
      t.toFlutter().format(context);

  String _range(BuildContext context, TimetableSubject l) =>
      '${_time(context, l.startTime)} – ${_time(context, l.endTime)}';

  int _mins(SphTimeOfDay t) => t.hour * 60 + t.minute;

  String _hourName(TimeTableRow h) {
    final n = int.tryParse(h.label.trim());
    return n != null ? '$n. Stunde' : h.label;
  }

  // -------------------------------------------------------------------------
  // Eigene Stunde hinzufügen / bearbeiten
  // -------------------------------------------------------------------------

  void showCustomLessonDialog(
    TimeTable currentTimetable,
    updateSettings,
    Map<String, dynamic> settings,
    List<List<TimetableSubject>>? customLessons,
    int currentDay, {
    TimetableSubject? lesson,
  }) {
    final List<TimeTableRow>? hours = currentTimetable.hours;
    if (hours == null || hours.length <= 1) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).noDataFound)),
      );
      return;
    }

    // Auswahl nur aus echten Unterrichtsstunden (ohne Pausen).
    var choices = [
      for (var i = 0; i < hours.length; i++)
        if (hours[i].type == TimeTableRowType.lesson) i,
    ];
    if (choices.isEmpty) choices = List.generate(hours.length, (i) => i);

    final badges = (currentTimetable.planForAll ?? const [])
        .expand((day) => day.map((l) => l.badge))
        .whereType<String>()
        .toSet()
        .toList();

    final nameController = TextEditingController(text: lesson?.name ?? '');
    final teacherController = TextEditingController(text: lesson?.lehrer ?? '');
    final roomController = TextEditingController(text: lesson?.raum ?? '');

    int startIdx = choices.first;
    int endIdx = choices.first;
    String? badge = lesson?.badge;
    int day = currentDay;

    if (lesson != null) {
      final s = hours.indexWhere(
        (h) =>
            h.type == TimeTableRowType.lesson &&
            _mins(h.startTime) == _mins(lesson.startTime),
      );
      final e = hours.indexWhere(
        (h) =>
            h.type == TimeTableRowType.lesson &&
            _mins(h.endTime) == _mins(lesson.endTime),
      );
      if (s >= 0) startIdx = s;
      endIdx = e >= 0 ? e : startIdx;
    }

    showRootModalBottomSheet(
      showDragHandle: true,
      useSafeArea: true,
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        final text = Theme.of(sheetContext).textTheme;
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24.0,
            right: 16.0,
            left: 16.0,
            top: 4.0,
          ),
          child: StatefulBuilder(
            builder: (sheetContext, setSheet) {
              final valid =
                  nameController.text.trim().isNotEmpty && startIdx <= endIdx;
              final lessonCount = choices
                  .where((i) => i >= startIdx && i <= endIdx)
                  .length;
              final summary = startIdx > endIdx
                  ? 'Das Ende liegt vor dem Beginn.'
                  : '${_dayLong[day]} · '
                        '${_time(sheetContext, hours[startIdx].startTime)} – '
                        '${_time(sheetContext, hours[endIdx].endTime)} · '
                        '$lessonCount ${lessonCount == 1 ? 'Stunde' : 'Stunden'}'
                        '${badge != null ? ' · ${AppLocalizations.of(sheetContext).timetableWeek(badge!)}' : ''}';

              Widget label(String t) => Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 6),
                child: Text(
                  t,
                  style: text.labelLarge?.copyWith(color: scheme.primary),
                ),
              );

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      lesson == null
                          ? 'Eigene Stunde hinzufügen'
                          : 'Stunde bearbeiten',
                      style: text.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'z. B. eine AG oder Nachhilfe. Sie erscheint in deinem '
                      'Stundenplan und wird nur in dieser App gespeichert.',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setSheet(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.edit_outlined),
                        labelText:
                            '${AppLocalizations.of(sheetContext).lessonName}*',
                        helperText:
                            '*${AppLocalizations.of(sheetContext).required}',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: teacherController,
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.person_outline),
                              labelText: AppLocalizations.of(
                                sheetContext,
                              ).teacher,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: roomController,
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.meeting_room_outlined),
                              labelText: AppLocalizations.of(sheetContext).room,
                            ),
                          ),
                        ),
                      ],
                    ),
                    label('Tag'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < 7; i++)
                          ChoiceChip(
                            label: Text(_dayShort[i]),
                            selected: day == i,
                            onSelected: (_) => setSheet(() => day = i),
                          ),
                      ],
                    ),
                    label('Uhrzeit'),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownMenu<int>(
                            expandedInsets: EdgeInsets.zero,
                            label: const Text('Von'),
                            initialSelection: startIdx,
                            onSelected: (v) {
                              if (v != null) setSheet(() => startIdx = v);
                            },
                            dropdownMenuEntries: [
                              for (final i in choices)
                                DropdownMenuEntry(
                                  value: i,
                                  label:
                                      '${_hourName(hours[i])} · ${_time(sheetContext, hours[i].startTime)}',
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownMenu<int>(
                            expandedInsets: EdgeInsets.zero,
                            label: const Text('Bis'),
                            initialSelection: endIdx,
                            onSelected: (v) {
                              if (v != null) setSheet(() => endIdx = v);
                            },
                            dropdownMenuEntries: [
                              for (final i in choices)
                                DropdownMenuEntry(
                                  value: i,
                                  label:
                                      '${_hourName(hours[i])} · ${_time(sheetContext, hours[i].endTime)}',
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (badges.isNotEmpty) ...[
                      label('Woche'),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('Jede Woche'),
                            selected: badge == null,
                            onSelected: (_) => setSheet(() => badge = null),
                          ),
                          for (final b in badges)
                            ChoiceChip(
                              label: Text(
                                AppLocalizations.of(sheetContext).timetableWeek(b),
                              ),
                              selected: badge == b,
                              onSelected: (_) => setSheet(() => badge = b),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: startIdx > endIdx
                            ? scheme.errorContainer
                            : scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            startIdx > endIdx
                                ? Icons.error_outline
                                : Icons.event_available_outlined,
                            size: 20,
                            color: startIdx > endIdx
                                ? scheme.onErrorContainer
                                : scheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              summary,
                              style: TextStyle(
                                color: startIdx > endIdx
                                    ? scheme.onErrorContainer
                                    : scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => popRootDialog(sheetContext),
                            child: const Text('Abbrechen'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.check),
                            onPressed: !valid
                                ? null
                                : () {
                                    final name = nameController.text.trim();
                                    final duration = endIdx - startIdx + 1;
                                    final newLesson = TimetableSubject(
                                      id: 'custom${name.replaceAll('-', '_')}-$day-${hours[startIdx].startTime.hour}-${hours[startIdx].startTime.minute}',
                                      name: name,
                                      raum: roomController.text.trim().isEmpty
                                          ? null
                                          : roomController.text.trim(),
                                      lehrer: teacherController.text.trim(),
                                      badge: badge,
                                      duration: duration,
                                      startTime: hours[startIdx].startTime,
                                      endTime: hours[endIdx].endTime,
                                      stunde: startIdx,
                                    );

                                    if (settings['custom-lessons'] == null) {
                                      settings['custom-lessons'] = ',,,,,,,'
                                          .split(',')
                                          .map((_) => [])
                                          .toList();
                                    }
                                    final List<List<TimetableSubject>> days =
                                        TimeTableHelper.getCustomLessons(
                                          settings,
                                        ) ??
                                        List.generate(
                                          7,
                                          (_) => <TimetableSubject>[],
                                        );
                                    while (days.length <= 6) {
                                      days.add(<TimetableSubject>[]);
                                    }
                                    if (lesson != null) {
                                      days[currentDay].remove(lesson);
                                    }
                                    days[day].add(newLesson);

                                    updateSettings('custom-lessons', days);
                                    popRootDialog(sheetContext);
                                    if (mounted) {
                                      showSnackbar(
                                        context,
                                        AppLocalizations.of(
                                          context,
                                        ).lessonAdded(newLesson.name!),
                                      );
                                    }
                                  },
                            label: Text(
                              lesson == null ? 'Hinzufügen' : 'Speichern',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // Bausteine
  // -------------------------------------------------------------------------

  Widget _section(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hint(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _chip(BuildContext context, String text, {IconData? icon}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: scheme.onSecondaryContainer),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSecondaryContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _lessonTitle(BuildContext context, TimetableSubject l) {
    final details = [
      if ((l.raum ?? '').isNotEmpty) l.raum!,
      if ((l.lehrer ?? '').isNotEmpty) l.lehrer!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.name ?? '',
          style: Theme.of(context).textTheme.titleSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          [_range(context, l), ...details].join(' · '),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (l.badge != null) ...[
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: _chip(
              context,
              AppLocalizations.of(context).timetableWeek(l.badge!),
              icon: Icons.date_range_outlined,
            ),
          ),
        ],
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Seite
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).asData?.value;
    if (session == null) {
      return SettingsPage(
        backgroundColor: backgroundColor,
        title: Text(AppLocalizations.of(context).timeTable),
        showBackButton: widget.showBack,
        children: const [
          Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ],
      );
    }
    return SettingsPage(
      backgroundColor: backgroundColor,
      title: Text(AppLocalizations.of(context).timeTable),
      showBackButton: widget.showBack,
      children: [
        CombinedAppletBuilder<TimeTable>(
          parser: ref.watch(timetableParserProvider),
          phpUrl: timeTableDefinition.appletPhpUrl,
          settingsDefaults: timeTableDefinition.settingsDefaults,
          accountType:
              session.accountTypeOrNull ??
              ref.read(activeAccountProvider)?.accountType ??
              AccountType.student,
          builder: (context, timetable, _, settings, updateSettings, refresh) {
            final ids = settings['hidden-lessons'];
            final Map<int, List<TimetableSubject>> hidden = {};
            for (final (dayIndex, day)
                in (timetable.planForAll ?? const []).indexed) {
              hidden[dayIndex] = [];
              if (ids == null) continue;
              for (final lesson in day) {
                if (ids.contains(lesson.id)) hidden[dayIndex]!.add(lesson);
              }
            }

            final List<List<TimetableSubject>>? customLessons =
                TimeTableHelper.getCustomLessons(settings);

            List<TimetableSubject> customOf(int d) {
              if (customLessons == null || d >= customLessons.length) {
                return <TimetableSubject>[];
              }
              return customLessons[d];
            }

            final scheme = Theme.of(context).colorScheme;
            final today = DateTime.now().weekday - 1; // 0 = Montag

            return DefaultTabController(
              length: 7,
              initialIndex: today,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'Passe deinen Stundenplan an: Füge eigene Stunden hinzu '
                      '(z. B. AG oder Nachhilfe) oder blende Stunden aus, die '
                      'du nicht hast. Wähle oben den Wochentag.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TabBar(
                    tabs: [
                      for (var d = 0; d < 7; d++)
                        Tab(
                          child: Badge(
                            isLabelVisible:
                                customOf(d).isNotEmpty ||
                                (hidden[d]?.isNotEmpty ?? false),
                            label: Text(
                              '${customOf(d).length + (hidden[d]?.length ?? 0)}',
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Text(_dayShort[d]),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        for (var currentDay = 0; currentDay < 7; currentDay++)
                          _dayPage(
                            context,
                            currentDay,
                            hidden[currentDay] ?? const [],
                            [...customOf(currentDay)]..sort(
                              (a, b) => _mins(
                                a.startTime,
                              ).compareTo(_mins(b.startTime)),
                            ),
                            timetable,
                            settings,
                            updateSettings,
                            customLessons,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _dayPage(
    BuildContext context,
    int currentDay,
    List<TimetableSubject> hiddenLessons,
    List<TimetableSubject> customDay,
    TimeTable timetable,
    Map<String, dynamic> settings,
    updateSettings,
    List<List<TimetableSubject>>? customLessons,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text(
          _dayLong[currentDay],
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),

        // --- Eigene Stunden ---
        _section(
          context,
          icon: Icons.add_circle_outline,
          title: AppLocalizations.of(context).customLessons,
          subtitle: 'Stunden, die du selbst in den Stundenplan einträgst',
        ),
        if (customDay.isEmpty)
          _hint(
            context,
            'An diesem Tag gibt es noch keine eigenen Stunden.',
          ),
        for (final lesson in customDay)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              child: Row(
                children: [
                  Expanded(child: _lessonTitle(context, lesson)),
                  IconButton(
                    tooltip: 'Bearbeiten',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => showCustomLessonDialog(
                      timetable,
                      updateSettings,
                      settings,
                      customLessons,
                      currentDay,
                      lesson: lesson,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Löschen',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      final list = customLessons![currentDay];
                      final at = list.indexOf(lesson);
                      setState(() {
                        list.remove(lesson);
                        updateSettings('custom-lessons', customLessons);
                      });
                      ScaffoldMessenger.of(context)
                        ..clearSnackBars()
                        ..showSnackBar(
                          SnackBar(
                            content: Text('„${lesson.name}“ gelöscht'),
                            action: SnackBarAction(
                              label: 'Rückgängig',
                              onPressed: () {
                                setState(() {
                                  list.insert(
                                    (at < 0 || at > list.length)
                                        ? list.length
                                        : at,
                                    lesson,
                                  );
                                  updateSettings('custom-lessons', customLessons);
                                });
                              },
                            ),
                          ),
                        );
                    },
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 4),
        FilledButton.tonalIcon(
          icon: const Icon(Icons.add),
          label: Text(AppLocalizations.of(context).addLesson),
          onPressed: () => showCustomLessonDialog(
            timetable,
            updateSettings,
            settings,
            customLessons,
            currentDay,
          ),
        ),

        const SizedBox(height: 28),

        // --- Ausgeblendete Stunden ---
        _section(
          context,
          icon: Icons.visibility_off_outlined,
          title: AppLocalizations.of(context).hiddenLessons,
          subtitle: 'Stunden, die im Stundenplan nicht mehr erscheinen',
        ),
        if (hiddenLessons.isEmpty)
          _hint(
            context,
            'Keine ausgeblendeten Stunden. Du kannst eine Stunde im '
            'Stundenplan antippen und dort ausblenden.',
          ),
        for (final lesson in hiddenLessons)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                children: [
                  Expanded(child: _lessonTitle(context, lesson)),
                  TextButton.icon(
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Einblenden'),
                    onPressed: () {
                      setState(() {
                        updateSettings(
                          'hidden-lessons',
                          settings['hidden-lessons']..remove(lesson.id),
                        );
                      });
                    },
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                AppLocalizations.of(context).customizeTimetableDisclaimer,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
