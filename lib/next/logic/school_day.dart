import 'package:liblanis/liblanis.dart';
import 'package:lanis/applets/timetable/student/apply_substitutions.dart';
import 'package:lanis/applets/timetable/student/cancelled.dart';
import 'package:lanis/applets/timetable/student/timetable_week_selection.dart';

import 'plan_edits.dart';

/// Eine Unterrichtsstunde eines bestimmten Tages, fertig zum Anzeigen.
class DayLesson {
  final String name;

  /// Fach laut Plan (bleibt bei Vertretung gleich), für Farbe und Ausblenden.
  final String subject;

  /// Gesetzt bei selbst angelegten Stunden.
  final CustomLesson? custom;
  final String room;
  final String teacher;

  /// Minuten seit Mitternacht.
  final int start;
  final int end;
  final Set<int> hours;
  final bool cancelled;
  final bool substituted;
  final String? note;

  /// A/B-Woche, nur gesetzt wenn die Woche unbekannt ist.
  final String? badge;

  const DayLesson({
    required this.name,
    required this.start,
    required this.end,
    String? subject,
    this.custom,
    this.room = '',
    this.teacher = '',
    this.hours = const {},
    this.cancelled = false,
    this.substituted = false,
    this.note,
    this.badge,
  }) : subject = subject ?? name;

  String get hoursLabel {
    if (hours.isEmpty) return '';
    final sorted = hours.toList()..sort();
    return sorted.length == 1
        ? '${sorted.first}.'
        : '${sorted.first}.–${sorted.last}.';
  }
}

/// Montag der anzuzeigenden Woche: am Wochenende schon die nächste.
DateTime shownWeekStart(DateTime now) {
  final monday = timetableWeekStart(now);
  if (now.weekday <= DateTime.friday) return monday;
  return DateTime(monday.year, monday.month, monday.day + 7);
}

bool sameDate(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Die Stunden an [date] inklusive Vertretungen und Ausfällen.
List<DayLesson> lessonsForDay({
  required TimeTable timetable,
  required SubstitutionPlan? subs,
  required DateTime date,
  PlanEdits edits = const PlanEdits(),
}) {
  final own = timetable.planForOwn;
  final plan = own != null && own.any((d) => d.isNotEmpty)
      ? own
      : timetable.planForAll ?? const <TimetableDay>[];
  final rows = timetable.hours ?? const <TimeTableRow>[];
  String clean(String? s) =>
      (s ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();
  int startOf(TimetableSubject l) => l.startTime.hour * 60 + l.startTime.minute;
  // Ausgeblendetes vorher entfernen; Fachnamen für Vertretungen merken.
  final subjects = <String, String>{};
  final visible = <TimetableDay>[
    for (var d = 0; d < plan.length; d++)
      [
        for (final l in plan[d])
          if (!edits.isHidden(d + 1, startOf(l), clean(l.name))) l,
      ],
  ];
  for (var d = 0; d < visible.length; d++) {
    for (final l in visible[d]) {
      subjects['$d|${startOf(l)}|${l.id}'] = clean(l.name);
    }
  }
  final weekStart = timetableWeekStart(date);
  final replaced = applySubstitutions(
    plan: visible,
    hours: rows,
    subs: subs,
    weekStart: weekStart,
  );
  // Die G/U-Angabe des Portals gilt nur für die Woche, die es selbst nennt.
  final portalWeek = DateTime.tryParse(timetable.weekDate ?? '');
  final badge = portalWeek == null || sameDate(portalWeek, weekStart)
      ? timetable.weekBadge
      : null;
  final data = TimeTableData(replaced, timetable, const {}, badge);
  final index = data.weekdayIndices.indexOf(date.weekday - 1);

  final cancels = <Substitution>[
    for (final day in subs?.days ?? const <SubstitutionDay>[])
      if (sameDate(day.dateTime, date))
        ...day.substitutions.where(isCancelSubstitution),
  ];

  final result = <DayLesson>[
    for (final c in edits.custom)
      if (c.weekday == date.weekday)
        DayLesson(
          name: c.name,
          custom: c,
          room: c.room,
          teacher: c.teacher,
          start: c.start,
          end: c.end,
        ),
  ];
  for (final l
      in index < 0 ? const <TimetableSubject>[] : data.timetableDays[index]) {
    final hours = lessonHourNumbers(l, rows);
    final name = clean(l.name);
    final lower = name.toLowerCase();
    final cancelled = cancels.any((s) {
      if (!substitutionHours(s.stunde).any(hours.contains)) return false;
      final f = clean(s.fach_alt ?? s.fach).toLowerCase();
      return f.isEmpty ||
          lower.isEmpty ||
          lower.contains(f) ||
          f.contains(lower);
    });
    result.add(
      DayLesson(
        name: name,
        subject: subjects['${date.weekday - 1}|${startOf(l)}|${l.id}'],
        room: clean(l.raum),
        teacher: clean(l.lehrer),
        start: startOf(l),
        end: l.endTime.hour * 60 + l.endTime.minute,
        hours: hours,
        cancelled: cancelled,
        substituted: l.substituted,
        note: l.substitutionNote,
        badge: badge == null && (l.badge ?? '').isNotEmpty ? l.badge : null,
      ),
    );
  }
  result.sort((a, b) => a.start.compareTo(b.start));
  return result;
}

/// Laufende und nächste Stunde; Ausfälle zählen nicht.
({DayLesson? current, DayLesson? next}) nowAndNext(
  List<DayLesson> lessons,
  int minutes,
) {
  DayLesson? current;
  DayLesson? next;
  for (final l in lessons) {
    if (l.cancelled) continue;
    if (l.start <= minutes && minutes < l.end) {
      current ??= l;
    } else if (l.start > minutes) {
      next ??= l;
    }
  }
  return (current: current, next: next);
}

String clock(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';
