import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';

import '../data/feeds.dart';
import '../data/prefs.dart';
import '../logic/board_layout.dart';
import '../logic/plan_edits.dart';
import '../logic/school_day.dart';
import 'common.dart';

String tileTitle(TileKind kind) => switch (kind) {
  TileKind.now => 'Jetzt',
  TileKind.substitutions => 'Vertretungen',
  TileKind.today => 'Stunden',
  TileKind.plan => 'Plan',
  TileKind.messages => 'Nachrichten',
  TileKind.lessons => 'Unterricht',
  TileKind.calendar => 'Kalender',
  TileKind.files => 'Dateien',
  TileKind.groups => 'Lerngruppen',
};

IconData tileIcon(TileKind kind) => switch (kind) {
  TileKind.now => Icons.schedule_rounded,
  TileKind.substitutions => Icons.swap_horiz_rounded,
  TileKind.today => Icons.view_agenda_rounded,
  TileKind.plan => Icons.timelapse_rounded,
  TileKind.messages => Icons.forum_rounded,
  TileKind.lessons => Icons.school_rounded,
  TileKind.calendar => Icons.calendar_month_rounded,
  TileKind.files => Icons.folder_rounded,
  TileKind.groups => Icons.groups_rounded,
};

/// Gibt es den Bereich in der neuen App schon?
bool tileReady(TileKind kind) => switch (kind) {
  TileKind.now ||
  TileKind.substitutions ||
  TileKind.today ||
  TileKind.plan => true,
  _ => false,
};

/// Hintergrund und Schrift je Kachel, wie bei den früheren Kacheln.
(Color, Color) tileColors(ColorScheme s, TileKind kind) {
  if (!tileReady(kind)) return (s.surfaceContainerHighest, s.outline);
  return switch (kind) {
    TileKind.now || TileKind.plan => (
      s.primaryContainer,
      s.onPrimaryContainer,
    ),
    TileKind.substitutions => (s.tertiaryContainer, s.onTertiaryContainer),
    _ => (s.secondaryContainer, s.onSecondaryContainer),
  };
}

/// Inhalt einer Kachel. Passt die Kachel nicht, wird innen gescrollt.
class TileContent extends ConsumerWidget {
  final TileKind kind;
  final DateTime now;
  const TileContent(this.kind, {super.key, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = Theme.of(context);
    final (_, foreground) = tileColors(base.colorScheme, kind);
    final theme = base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
    );
    if (kind == TileKind.plan || !tileReady(kind)) {
      return _shortcut(theme, foreground);
    }
    final edits = ref.watch(prefsProvider.select((p) => p.edits));
    final timetable = ref.watch(timetableFeedProvider).value;
    final subs = ref.watch(substitutionFeedProvider).value;
    return Theme(
      data: theme,
      // Builder, damit die Inhalte die Kachelfarben erben.
      child: Builder(
        builder: (context) {
          final (title, body) = switch (kind) {
            TileKind.substitutions => ('Vertretungen', _subs(context, subs)),
            TileKind.today => _day(context, timetable, subs?.data, edits),
            _ => ('Jetzt', _now(context, timetable, subs?.data, edits)),
          };
          return DefaultTextStyle.merge(
            style: TextStyle(color: foreground),
            child: _frame(theme, foreground, title, body),
          );
        },
      ),
    );
  }

  Widget _shortcut(ThemeData theme, Color foreground) {
    return LayoutBuilder(
      builder: (context, box) {
        final small = box.maxWidth < 130;
        // Text darf schrumpfen, damit er in schmale Kacheln passt.
        Widget fit(String text, TextStyle? style) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(text, maxLines: 1, style: style),
        );
        return Padding(
          padding: EdgeInsets.all(small ? 6 : 14),
          child: Column(
            mainAxisAlignment: small
                ? MainAxisAlignment.center
                : MainAxisAlignment.end,
            crossAxisAlignment: small
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Icon(tileIcon(kind), size: small ? 28 : 32, color: foreground),
              const SizedBox(height: 6),
              fit(
                tileTitle(kind),
                (small
                        ? theme.textTheme.labelMedium
                        : theme.textTheme.titleMedium)
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (!tileReady(kind))
                fit('kommt noch', theme.textTheme.labelSmall),
            ],
          ),
        );
      },
    );
  }

  Widget _frame(ThemeData theme, Color foreground, String title, Widget body) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(tileIcon(kind), size: 18, color: foreground),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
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
    PlanEdits edits,
  ) {
    final table = feed?.data;
    if (table == null) return _hint(feed, '');
    final lessons = lessonsForDay(
      timetable: table,
      subs: subs,
      date: now,
      edits: edits,
    );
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
    final minutes = now.hour * 60 + now.minute;
    final until = main.start - minutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          main.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          [
            if (current != null)
              'noch ${main.end - minutes} Min (bis ${clock(main.end)})'
            else if (until <= 60)
              'in $until Min (${clock(main.start)})'
            else
              'ab ${clock(main.start)}',
            if (main.room.isNotEmpty) main.room,
            if (main.teacher.isNotEmpty) main.teacher,
          ].join(' · '),
        ),
        if (current != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: LinearProgressIndicator(
              value: (minutes - main.start) / (main.end - main.start),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
            ),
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
    PlanEdits edits,
  ) {
    final table = feed?.data;
    if (table == null) return ('Heute', _hint(feed, ''));
    var date = DateTime(now.year, now.month, now.day);
    var lessons = lessonsForDay(
      timetable: table,
      subs: subs,
      date: date,
      edits: edits,
    );
    final minutes = now.hour * 60 + now.minute;
    var title = 'Heute';
    if (lessons.every((l) => l.end <= minutes)) {
      for (var i = 1; i <= 7; i++) {
        final next = DateTime(now.year, now.month, now.day + i);
        final found = lessonsForDay(
          timetable: table,
          subs: subs,
          date: next,
          edits: edits,
        );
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
