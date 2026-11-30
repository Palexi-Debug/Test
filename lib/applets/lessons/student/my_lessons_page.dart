import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lanis/applets/lessons/definition.dart';
import 'package:lanis/applets/lessons/student/lessons_student_view.dart';
import 'package:lanis/applets/lessons/student/attendances.dart'
    show getCombinedAttendances;
import 'package:lanis/widgets/adaptive_columns.dart';
import 'package:lanis/widgets/combined_applet_builder.dart';
import 'package:lanis/widgets/format_text.dart';
import 'package:liblanis/liblanis.dart';

/// Einstellung: neues Unterricht-UI statt der klassischen Kursliste.
const String newLessonsUiKey = 'new-lessons-ui';

/// Startseite des Unterricht-Bereichs für Schüler: je nach Einstellung
/// das neue "Mein Unterricht" oder die klassische Ansicht.
class LessonsStudentHome extends ConsumerWidget {
  final Function? openDrawerCb;
  const LessonsStudentHome({super.key, this.openDrawerCb});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on =
        ref.watch(sharedOverAccountSettingsProvider).getString(newLessonsUiKey) ==
        '1';
    if (on) return MyLessonsPage(openDrawerCb: openDrawerCb);
    return LessonsStudentView(openDrawerCb: openDrawerCb);
  }
}

/// "Mein Unterricht": übersichtlicher als die normale Kursliste.
/// Drei Reiter: Übersicht, Hausaufgaben, Anwesenheit (Fehlstunden).
/// Erreichbar über Einstellungen → Mein Unterricht.
class MyLessonsPage extends ConsumerWidget {
  final Function? openDrawerCb;
  const MyLessonsPage({super.key, this.openDrawerCb});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).asData?.value;
    if (session == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return CombinedAppletBuilder<Lessons>(
      parser: ref.watch(lessonsStudentParserProvider),
      phpUrl: lessonsDefinition.appletPhpUrl,
      settingsDefaults: lessonsDefinition.settingsDefaults,
      accountType: session.accountTypeOrNull ?? AccountType.student,
      showErrorAppBar: true,
      builder: (context, data, accountType, settings, updateSetting, refresh) {
        return _MyLessonsView(
          openDrawerCb: openDrawerCb,
          lessons: data,
          onRefresh: () async {
            final r = refresh;
            if (r != null) await r();
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Hilfsfunktionen
// ---------------------------------------------------------------------------

const Map<String, String> _entities = {
  '&quot;': '"',
  '&lt;': '<',
  '&gt;': '>',
  '&apos;': "'",
  '&nbsp;': ' ',
  '&auml;': 'ä',
  '&ouml;': 'ö',
  '&uuml;': 'ü',
  '&Auml;': 'Ä',
  '&Ouml;': 'Ö',
  '&Uuml;': 'Ü',
  '&szlig;': 'ß',
  '&amp;': '&',
};

/// Das Portal liefert manche Texte noch HTML-codiert (z. B. `&quot;`).
String _clean(String? s) {
  if (s == null) return '';
  var t = s.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
    final c = int.tryParse(m.group(1)!);
    return c == null ? m.group(0)! : String.fromCharCode(c);
  });
  _entities.forEach((k, v) => t = t.replaceAll(k, v));
  return t.trim();
}

String _teachers(Lesson l) => l.teachers
    .map((e) => e.teacherKuerzel ?? e.teacher ?? '')
    .where((e) => e.isNotEmpty)
    .join(', ');

final DateFormat _dateFormat = DateFormat('dd.MM.yyyy');

String _dateLabel(DateTime? d) {
  if (d == null) return 'ohne Datum';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Heute';
  if (diff == 1) return 'Gestern';
  if (diff == -1) return 'Morgen';
  return _dateFormat.format(d);
}

int _num(String? v) => int.tryParse((v ?? '').trim()) ?? 0;

void _openCourse(BuildContext context, Lesson l) {
  context.push(
    '/student/lessons/course/${l.courseID}'
    '?title=${Uri.encodeComponent(l.name)}',
  );
}

// ---------------------------------------------------------------------------
// Hauptansicht mit Reitern
// ---------------------------------------------------------------------------

class _MyLessonsView extends StatefulWidget {
  final Lessons lessons;
  final Future<void> Function() onRefresh;
  final Function? openDrawerCb;

  const _MyLessonsView({
    required this.lessons,
    required this.onRefresh,
    this.openDrawerCb,
  });

  @override
  State<_MyLessonsView> createState() => _MyLessonsViewState();
}

class _MyLessonsViewState extends State<_MyLessonsView> {
  /// 0 = offen, 1 = erledigt, 2 = alle
  int _hwFilter = 0;
  bool _onlyAbsences = false;

  List<Lesson> get _homework => widget.lessons
      .where((l) => l.currentEntry?.homework != null)
      .toList();

  Future<void> _toggle(WidgetRef ref, Lesson l, bool value) async {
    final entry = l.currentEntry;
    final hw = entry?.homework;
    if (entry == null || hw == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await ref
          .read(lessonsStudentParserProvider)
          .setHomework(l.courseID, entry.entryID, value);
      if (res != '1') {
        messenger.showSnackBar(
          const SnackBar(content: Text('Speichern fehlgeschlagen')),
        );
      } else if (mounted) {
        setState(() => hw.homeWorkDone = value);
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Speichern fehlgeschlagen')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = _homework.where((l) => !l.currentEntry!.homework!.homeWorkDone);
    final openCount = open.length;
    final hasAttendance = widget.lessons.any((l) => l.attendances != null);
    final unexcused = _unexcusedTotal(widget.lessons);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Mein Unterricht'),
          leading: widget.openDrawerCb != null
              ? IconButton(
                  icon: const Icon(Icons.menu),
                  onPressed: () => widget.openDrawerCb!(),
                )
              : null,
          bottom: TabBar(
            tabs: [
              const Tab(
                icon: Icon(Icons.dashboard_rounded),
                text: 'Übersicht',
              ),
              Tab(
                icon: Badge(
                  isLabelVisible: openCount > 0,
                  label: Text('$openCount'),
                  child: const Icon(Icons.task_alt_rounded),
                ),
                text: 'Hausaufgaben',
              ),
              Tab(
                icon: Badge(
                  isLabelVisible: unexcused > 0,
                  backgroundColor: Theme.of(context).colorScheme.error,
                  label: Text('$unexcused'),
                  child: const Icon(Icons.event_busy_rounded),
                ),
                text: hasAttendance ? 'Anwesenheit' : 'Fehlstunden',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _scrollable(_overview(context)),
            _scrollable(_homeworkTab(context)),
            _scrollable(_attendanceTab(context)),
          ],
        ),
      ),
    );
  }

  int _unexcusedTotal(Lessons lessons) {
    var sum = 0;
    for (final l in lessons) {
      final a = l.attendances;
      if (a == null) continue;
      a.forEach((k, v) {
        if (_isUnexcused(k)) sum += _num(v);
      });
    }
    return sum;
  }

  /// Auf sehr breiten Bildschirmen Inhalt begrenzen (max. ca. 1400 px).
  double _sidePad(double w) => w > 1400 ? (w - 1400) / 2 : 0;

  Widget _scrollable(List<Widget> children) {
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          12 + _sidePad(MediaQuery.sizeOf(context).width),
          12,
          12 + _sidePad(MediaQuery.sizeOf(context).width),
          32,
        ),
        children: children,
      ),
    );
  }

  Widget _empty(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 80),
    child: Column(
      children: [
        Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  );

  // -------------------------------------------------------------------------
  // Reiter 1: Übersicht
  // -------------------------------------------------------------------------

  List<Widget> _overview(BuildContext context) {
    final lessons = widget.lessons;
    if (lessons.isEmpty) {
      return [_empty(Icons.search, 'Keine Kurse gefunden')];
    }
    final scheme = Theme.of(context).colorScheme;
    return [
      AdaptiveColumns(
        minColumnWidth: 380,
        maxColumns: 4,
        children: [
      for (final l in lessons)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openCourse(context, l),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _clean(l.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (l.currentEntry?.homework != null &&
                            !l.currentEntry!.homework!.homeWorkDone)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(
                              Icons.task_alt_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                          ),
                        if (_hasUnexcused(l))
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(
                              Icons.event_busy_rounded,
                              size: 18,
                              color: scheme.error,
                            ),
                          ),
                        if ((l.currentEntry?.files.length ?? 0) > 0)
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: Icon(Icons.attach_file, size: 18),
                          ),
                      ],
                    ),
                    if ((l.currentEntry?.topicTitle ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _clean(l.currentEntry!.topicTitle),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          l.teachers.length > 1 ? Icons.people : Icons.person,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _teachers(l),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ),
                        Text(
                          _dateLabel(l.currentEntry?.topicDate),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ],
      ),
    ];
  }

  bool _hasUnexcused(Lesson l) {
    final a = l.attendances;
    if (a == null) return false;
    return a.entries.any((e) => _isUnexcused(e.key) && _num(e.value) > 0);
  }

  // -------------------------------------------------------------------------
  // Reiter 2: Hausaufgaben
  // -------------------------------------------------------------------------

  List<Widget> _homeworkTab(BuildContext context) {
    final all = _homework;
    if (all.isEmpty) {
      return [_empty(Icons.task_alt_rounded, 'Keine Hausaufgaben vorhanden')];
    }
    bool done(Lesson l) => l.currentEntry!.homework!.homeWorkDone;
    final open = all.where((l) => !done(l)).toList();
    final finished = all.where(done).toList();

    int byDate(Lesson a, Lesson b) {
      final da = a.currentEntry?.topicDate;
      final db = b.currentEntry?.topicDate;
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da); // neueste zuerst
    }

    open.sort(byDate);
    finished.sort(byDate);

    final shown = switch (_hwFilter) {
      0 => open,
      1 => finished,
      _ => [...open, ...finished],
    };

    return [
      SegmentedButton<int>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 0, label: Text('Offen (${open.length})')),
          ButtonSegment(value: 1, label: Text('Erledigt (${finished.length})')),
          const ButtonSegment(value: 2, label: Text('Alle')),
        ],
        selected: {_hwFilter},
        onSelectionChanged: (s) => setState(() => _hwFilter = s.first),
      ),
      const SizedBox(height: 12),
      if (shown.isEmpty)
        _empty(
          _hwFilter == 0 ? Icons.celebration_rounded : Icons.inbox_rounded,
          _hwFilter == 0 ? 'Alles erledigt!' : 'Nichts in dieser Liste',
        ),
      for (final l in shown)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Consumer(
            builder: (context, ref, _) => _homeworkCard(
              context,
              l,
              (v) => _toggle(ref, l, v),
            ),
          ),
        ),
    ];
  }

  Widget _homeworkCard(
    BuildContext context,
    Lesson l,
    ValueChanged<bool> onToggle,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final entry = l.currentEntry!;
    final hw = entry.homework!;
    final isDone = hw.homeWorkDone;
    return Opacity(
      opacity: isDone ? 0.6 : 1,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openCourse(context, l),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: isDone,
                  shape: const CircleBorder(),
                  onChanged: (v) {
                    if (v != null) onToggle(v);
                  },
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _clean(l.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                _dateLabel(entry.topicDate),
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: scheme.onSecondaryContainer,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if ((entry.topicTitle ?? '').isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          _clean(entry.topicTitle),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: FormattedText(
                          text: hw.description,
                          formatStyle: DefaultFormatStyle(context: context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Reiter 3: Anwesenheit / Fehlstunden
  // -------------------------------------------------------------------------

  List<Widget> _attendanceTab(BuildContext context) {
    final withData = widget.lessons.where((l) => l.attendances != null).toList();
    if (withData.isEmpty) {
      return [_empty(Icons.event_available_rounded, 'Keine Anwesenheitsdaten')];
    }
    final scheme = Theme.of(context).colorScheme;
    final totals = getCombinedAttendances(withData);

    int sum(bool Function(String) test) => totals.entries
        .where((e) => test(e.key))
        .fold(0, (a, e) => a + _num(e.value));

    final present = sum(_isPresent);
    final unexcused = sum(_isUnexcused);
    final excused = sum(_isExcused);
    final missed = unexcused + excused;
    final denominator = present + missed;
    final quote = denominator == 0 ? 1.0 : present / denominator;

    final courses = [...withData]
      ..sort((a, b) {
        int u(Lesson l) => l.attendances!.entries
            .where((e) => _isUnexcused(e.key))
            .fold(0, (s, e) => s + _num(e.value));
        int x(Lesson l) => l.attendances!.entries
            .where((e) => _isExcused(e.key))
            .fold(0, (s, e) => s + _num(e.value));
        final c = u(b).compareTo(u(a));
        if (c != 0) return c;
        final d = x(b).compareTo(x(a));
        return d != 0 ? d : a.name.compareTo(b.name);
      });

    final shownCourses = _onlyAbsences
        ? courses.where((l) {
            return l.attendances!.entries.any(
              (e) =>
                  (_isUnexcused(e.key) || _isExcused(e.key)) &&
                  _num(e.value) > 0,
            );
          }).toList()
        : courses;

    final orderedKeys = totals.keys.toList()
      ..sort((a, b) => _kindOrder(a).compareTo(_kindOrder(b)));

    return [
      // Zusammenfassung
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            value: quote,
                            strokeWidth: 9,
                            strokeCap: StrokeCap.round,
                            backgroundColor: scheme.surfaceContainerHighest,
                            color: unexcused > 0
                                ? scheme.error
                                : Colors.green.shade400,
                          ),
                        ),
                        Text(
                          '${(quote * 100).round()}%',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Anwesenheit',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          missed == 0
                              ? 'Keine Fehlstunden'
                              : '$missed Fehlstunden insgesamt',
                        ),
                        const SizedBox(height: 2),
                        Text(
                          unexcused > 0
                              ? '$unexcused davon unentschuldigt'
                              : 'Keine unentschuldigten',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: unexcused > 0
                                ? scheme.error
                                : Colors.green.shade400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in orderedKeys)
                    _StatTile(
                      kind: _kind(context, k),
                      value: _num(totals[k]),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Text(
              'Nach Kurs',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          FilterChip(
            label: const Text('Nur mit Fehlstunden'),
            selected: _onlyAbsences,
            onSelected: (v) => setState(() => _onlyAbsences = v),
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (shownCourses.isEmpty)
        _empty(Icons.celebration_rounded, 'Keine Fehlstunden – stark!'),
      for (final l in shownCourses)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _attendanceCard(context, l),
        ),
    ];
  }

  Widget _attendanceCard(BuildContext context, Lesson l) {
    final scheme = Theme.of(context).colorScheme;
    final att = l.attendances!;
    final keys = att.keys.toList()
      ..sort((a, b) => _kindOrder(a).compareTo(_kindOrder(b)));
    final total = att.values.fold<int>(0, (s, v) => s + _num(v));
    final hasMissed = att.entries.any(
      (e) => (_isUnexcused(e.key) || _isExcused(e.key)) && _num(e.value) > 0,
    );

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openCourse(context, l),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _clean(l.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    _teachers(l),
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              if (total > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        for (final k in keys)
                          if (_num(att[k]) > 0)
                            Expanded(
                              flex: _num(att[k]),
                              child: ColoredBox(
                                color: _kind(context, k).color,
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final k in keys)
                    if (_num(att[k]) > 0 || _isUnexcused(k))
                      _MiniChip(kind: _kind(context, k), value: _num(att[k])),
                  if (!hasMissed)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: Colors.green.shade400,
                      ),
                      label: const Text('Keine Fehlstunden'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Anwesenheits-Arten
// ---------------------------------------------------------------------------

bool _isPresent(String k) => k.toLowerCase().trim() == 'anwesend';

bool _isUnexcused(String k) {
  final t = k.toLowerCase();
  return t == 'fehlend' || t.contains('unentsch');
}

bool _isExcused(String k) {
  final t = k.toLowerCase();
  return !t.contains('unentsch') && t.contains('entschuldigt');
}

int _kindOrder(String k) {
  if (_isPresent(k)) return 0;
  if (_isExcused(k)) return 1;
  if (_isUnexcused(k)) return 2;
  return 3;
}

class _AttKind {
  final String label;
  final Color color;
  final IconData icon;
  const _AttKind(this.label, this.color, this.icon);
}

_AttKind _kind(BuildContext context, String key) {
  final scheme = Theme.of(context).colorScheme;
  final k = key.toLowerCase();
  if (_isPresent(k)) {
    return _AttKind('Anwesend', Colors.green.shade400, Icons.check_circle);
  }
  if (_isUnexcused(k)) {
    return _AttKind('Unentschuldigt', scheme.error, Icons.cancel);
  }
  if (_isExcused(k)) {
    return _AttKind('Entschuldigt', Colors.amber.shade600, Icons.event_busy);
  }
  if (k.contains('ausgesetzt')) {
    return _AttKind('Pflicht ausgesetzt', Colors.blueGrey.shade300, Icons.pause_circle);
  }
  if (k.contains('versp')) {
    return _AttKind('Verspätet', Colors.deepOrange.shade300, Icons.schedule);
  }
  final label = key.isEmpty ? key : key[0].toUpperCase() + key.substring(1);
  return _AttKind(label, scheme.outline, Icons.circle_outlined);
}

class _StatTile extends StatelessWidget {
  final _AttKind kind;
  final int value;
  const _StatTile({required this.kind, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 96),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: kind.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(kind.icon, size: 16, color: kind.color),
              const SizedBox(width: 4),
              Text(kind.label, style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: kind.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  final _AttKind kind;
  final int value;
  const _MiniChip({required this.kind, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: kind.color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: kind.color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            '${kind.label} $value',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}
