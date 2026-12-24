import 'package:flutter/material.dart';

import '../logic/school_day.dart';

/// Kleiner Hinweis, woher die Daten sind.
class StatusLine extends StatelessWidget {
  final DateTime? fetchedAt;
  final bool offline;
  const StatusLine({super.key, this.fetchedAt, this.offline = false});

  @override
  Widget build(BuildContext context) {
    final at = fetchedAt;
    if (at == null && !offline) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final time = at == null ? '' : clock(at.hour * 60 + at.minute);
    final today = at != null && sameDate(at, DateTime.now());
    final stamp = at == null
        ? ''
        : today
        ? 'Stand $time'
        : 'Stand ${at.day}.${at.month}. $time';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        offline ? 'Offline · $stamp' : stamp,
        style: theme.textTheme.bodySmall?.copyWith(
          color: offline
              ? theme.colorScheme.error
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Eine Stunde als Zeile.
class LessonRow extends StatelessWidget {
  final DayLesson lesson;
  final bool highlight;
  /// Feste Schriftfarbe, wenn die Zeile auf einer Fachfarbe liegt.
  final Color? foreground;
  const LessonRow(
    this.lesson, {
    super.key,
    this.highlight = false,
    this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final fg = foreground;
    final theme = fg == null
        ? base
        : base.copyWith(
            textTheme: base.textTheme.apply(bodyColor: fg, displayColor: fg),
          );
    final scheme = theme.colorScheme;
    final muted = lesson.cancelled;
    final details = [
      if (lesson.room.isNotEmpty) lesson.room,
      if (lesson.teacher.isNotEmpty) lesson.teacher,
      if (lesson.badge != null) '${lesson.badge}-Woche',
      if (muted) 'fällt aus' else if (lesson.substituted) 'Vertretung',
      if (lesson.note != null) lesson.note!,
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: fg != null
            ? null
            : highlight
            ? scheme.primaryContainer
            : lesson.substituted
            ? scheme.tertiaryContainer
            : null,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              clock(lesson.start),
              style: theme.textTheme.labelLarge,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lesson.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    decoration: muted ? TextDecoration.lineThrough : null,
                    color: fg ?? (muted ? scheme.outline : null),
                  ),
                ),
                if (details.isNotEmpty)
                  Text(
                    details,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: fg ?? (muted ? scheme.error : scheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
          Text(lesson.hoursLabel, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
