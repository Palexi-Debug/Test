import 'package:liblanis/liblanis.dart';
import 'package:lanis/applets/timetable/student/apply_substitutions.dart';
import 'package:lanis/applets/timetable/student/cancelled.dart';
import 'package:lanis/applets/timetable/student/timetable_week_selection.dart';

/// Eine Unterrichtsstunde eines bestimmten Tages, fertig zum Anzeigen.
class DayLesson {
  final String name;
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
    this.room = '',
    this.teacher = '',
    this.hours = const {},
    this.cancelled = false,
    this.substituted = false,
    this.note,
    this.badge,
  });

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
}) {
  final own = timetable.planForOwn;
  final plan = own != null && own.any((d) => d.isNotEmpty)
      ? own
      : timetable.planForAll ?? const <TimetableDay>[];
  final rows = timetable.hours ?? const <TimeTableRow>[];
  final weekStart = timetableWeekStart(date);
  final replaced = applySubstitutions(
    plan: plan,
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
  if (index < 0) return const [];

  final cancels = <Substitution>[
    for (final day in subs?.days ?? const <SubstitutionDay>[])
      if (sameDate(day.dateTime, date))
        ...day.substitutions.where(isCancelSubstitution),
  ];

  String clean(String? s) =>
      (s ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();

  final result = <DayLesson>[];
  for (final l in data.timetableDays[index]) {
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
        room: clean(l.raum),
        teacher: clean(l.lehrer),
        start: l.startTime.hour * 60 + l.startTime.minute,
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
