import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/feeds.dart';
import '../data/prefs.dart';
import '../logic/school_day.dart';
import '../logic/week_layout.dart';
import 'lesson_dialogs.dart';

const double _timeWidth = 40;
const double _headerHeight = 30;

/// Die ganze Woche im Vollbild, alle Tage nebeneinander.
class WeekPage extends ConsumerStatefulWidget {
  const WeekPage({super.key});

  @override
  ConsumerState<WeekPage> createState() => _WeekPageState();
}

class _WeekPageState extends ConsumerState<WeekPage> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _tick = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _tick.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final week = shownWeekStart(now);
    final table = ref.watch(timetableFeedProvider).value?.data;
    final subs = ref.watch(substitutionFeedProvider).value?.data;
    final edits = ref.watch(prefsProvider.select((p) => p.edits));
    final dates = [
      for (var i = 0; i < 5; i++)
        DateTime(week.year, week.month, week.day + i),
    ];
    final days = [
      for (final date in dates)
        table == null
            ? const <DayLesson>[]
            : lessonsForDay(
                timetable: table,
                subs: subs,
                date: date,
                edits: edits,
              ),
    ];
    final all = days.expand((d) => d).toList();
    final first = all.isEmpty ? 8 * 60 : all.map((l) => l.start).reduce(min);
    final last = all.isEmpty ? 14 * 60 : all.map((l) => l.end).reduce(max);
    final minutes = now.hour * 60 + now.minute;
    const names = ['Mo', 'Di', 'Mi', 'Do', 'Fr'];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: _headerHeight,
              child: Row(
                children: [
                  SizedBox(
                    width: _timeWidth,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.close, size: 22),
                    ),
                  ),
                  for (var i = 0; i < 5; i++)
                    Expanded(
                      child: Center(
                        child: Text(
                          '${names[i]} ${dates[i].day}.',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: sameDate(dates[i], now)
                                ? scheme.primary
                                : null,
                            fontWeight: sameDate(dates[i], now)
                                ? FontWeight.w800
                                : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: table == null
                  ? const Center(child: Text('Der Plan ist noch nicht da.'))
                  : LayoutBuilder(
                      builder: (context, box) {
                        // Passt auf den Schirm, sonst wird gescrollt.
                        final scale = max(
                          1.0,
                          (box.maxHeight - 8) / max(1, last - first),
                        );
                        final column = (box.maxWidth - _timeWidth) / 5;
                        final height = (last - first) * scale + 8;
                        return SingleChildScrollView(
                          child: SizedBox(
                            height: height,
                            child: Stack(
                              children: [
                                for (final start
                                    in all.map((l) => l.start).toSet())
                                  Positioned(
                                    left: 2,
                                    top: (start - first) * scale,
                                    child: Text(
                                      clock(start),
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ),
                                for (var i = 0; i < 5; i++)
                                  for (final p in placeLessons(days[i]))
                                    Positioned(
                                      left:
                                          _timeWidth +
                                          i * column +
                                          p.lane * column / p.lanes,
                                      width: column / p.lanes,
                                      top: (p.lesson.start - first) * scale,
                                      height:
                                          (p.lesson.end - p.lesson.start) *
                                          scale,
                                      child: _Block(
                                        lesson: p.lesson,
                                        color: subjectColor(
                                          edits,
                                          p.lesson.subject,
                                        ),
                                        onTap: () => showLessonMenu(
                                          context,
                                          ref,
                                          p.lesson,
                                          i + 1,
                                        ),
                                      ),
                                    ),
                                for (var i = 0; i < 5; i++)
                                  if (sameDate(dates[i], now) &&
                                      minutes >= first &&
                                      minutes <= last)
                                    Positioned(
                                      left: _timeWidth + i * column,
                                      width: column,
                                      top: (minutes - first) * scale,
                                      height: 3,
                                      child: const IgnorePointer(
                                        child: ColoredBox(color: Colors.red),
                                      ),
                                    ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Block extends StatelessWidget {
  final DayLesson lesson;
  final Color color;
  final VoidCallback onTap;
  const _Block({
    required this.lesson,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final foreground =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return Padding(
      padding: const EdgeInsets.all(1.5),
      child: Opacity(
        opacity: lesson.cancelled ? 0.35 : 1,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            // Schneidet ab, statt bei kleinen Kästen überzulaufen.
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(4),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: foreground, fontSize: 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      lesson.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        decoration: lesson.cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (lesson.room.isNotEmpty) Text(lesson.room),
                    if (lesson.substituted) const Text('Vertretung'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
