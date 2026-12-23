import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';

import '../data/feeds.dart';
import '../logic/board_layout.dart';
import '../logic/school_day.dart';
import 'common.dart';

String tileTitle(TileKind kind) => switch (kind) {
  TileKind.now => 'Jetzt',
  TileKind.substitutions => 'Vertretungen',
  TileKind.today => 'Stunden',
};

/// Inhalt einer Kachel. Passt die Kachel nicht, wird innen gescrollt.
class TileContent extends ConsumerWidget {
  final TileKind kind;
  final DateTime now;
  const TileContent(this.kind, {super.key, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final timetable = ref.watch(timetableFeedProvider).value;
    final subs = ref.watch(substitutionFeedProvider).value;
    final (title, body) = switch (kind) {
      TileKind.now => ('Jetzt', _now(context, timetable, subs?.data)),
      TileKind.substitutions => ('Vertretungen', _subs(context, subs)),
      TileKind.today => _day(context, timetable, subs?.data),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Expanded(child: SingleChildScrollView(child: body)),
        ],
      ),
    );
  }

  Widget _hint(Feed<Object?>? feed, String empty) {
    if (feed == null || feed.loading) return const Text('Wird geladen …');
    if (feed.data == null) return const Text('Konnte nicht geladen werden.');
    return Text(empty);
  }

  Widget _now(
    BuildContext context,
    Feed<TimeTable>? feed,
    SubstitutionPlan? subs,
  ) {
    final table = feed?.data;
    if (table == null) return _hint(feed, '');
    final lessons = lessonsForDay(timetable: table, subs: subs, date: now);
    final state = nowAndNext(lessons, now.hour * 60 + now.minute);
    final text = Theme.of(context).textTheme;
    final current = state.current;
    final next = state.next;
    if (current == null && next == null) {
      return Text(
        lessons.isEmpty ? 'Heute kein Unterricht.' : 'Für heute bist du fertig.',
        style: text.titleLarge,
      );
    }
    final main = current ?? next!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(main.name, style: text.headlineSmall),
        Text(
          [
            current != null
                ? 'bis ${clock(main.end)}'
                : 'ab ${clock(main.start)}',
            if (main.room.isNotEmpty) main.room,
            if (main.teacher.isNotEmpty) main.teacher,
          ].join(' · '),
        ),
        if (current != null && next != null)
          Text(
            'Danach: ${next.name} um ${clock(next.start)}',
            style: text.bodySmall,
          ),
      ],
    );
  }

  Widget _subs(BuildContext context, Feed<SubstitutionPlan>? feed) {
    final plan = feed?.data;
    if (plan == null) return _hint(feed, '');
    final today = DateTime(now.year, now.month, now.day);
    final days = plan.days
        .where((d) => !d.dateTime.isBefore(today) && d.substitutions.isNotEmpty)
        .toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    if (days.isEmpty) return const Text('Keine Vertretungen.');
    String clean(String? s) {
      final t = (s ?? '').replaceAll(RegExp(r'<[^>]*>'), '').trim();
      return t == '-' || t == '---' ? '' : t;
    }

    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final day in days) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              sameDate(day.dateTime, now) ? 'Heute' : day.parsedDate,
              style: text.labelLarge,
            ),
          ),
          for (final s in day.substitutions)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                [
                  '${clean(s.stunde)}. Std',
                  clean(s.fach ?? s.fach_alt),
                  clean(s.art),
                  clean(s.raum),
                  clean(s.hinweis),
                ].where((e) => e.isNotEmpty).join(' · '),
              ),
            ),
        ],
      ],
    );
  }

  /// Heute, nach der letzten Stunde der nächste Schultag.
  (String, Widget) _day(
    BuildContext context,
    Feed<TimeTable>? feed,
    SubstitutionPlan? subs,
  ) {
    final table = feed?.data;
    if (table == null) return ('Heute', _hint(feed, ''));
    var date = DateTime(now.year, now.month, now.day);
    var lessons = lessonsForDay(timetable: table, subs: subs, date: date);
    final minutes = now.hour * 60 + now.minute;
    var title = 'Heute';
    if (lessons.every((l) => l.end <= minutes)) {
      for (var i = 1; i <= 7; i++) {
        final next = DateTime(now.year, now.month, now.day + i);
        final found = lessonsForDay(timetable: table, subs: subs, date: next);
        if (found.isEmpty) continue;
        lessons = found;
        date = next;
        const names = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
        title = '${names[date.weekday - 1]}, ${date.day}.${date.month}.';
        break;
      }
    }
    if (lessons.isEmpty) return (title, const Text('Kein Unterricht.'));
    return (title, Column(children: [for (final l in lessons) LessonRow(l)]));
  }
}
