import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/feeds.dart';
import '../logic/school_day.dart';
import 'common.dart';

/// Stundenplan der Woche, ein Tag je Ansicht, mit Vertretungen.
class PlanPage extends ConsumerStatefulWidget {
  const PlanPage({super.key});

  @override
  ConsumerState<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends ConsumerState<PlanPage> {
  int? _day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final week = shownWeekStart(now);
    final selected =
        _day ?? (now.weekday <= DateTime.friday ? now.weekday - 1 : 0);
    final date = DateTime(week.year, week.month, week.day + selected);
    final feed = ref.watch(timetableFeedProvider).value;
    final subs = ref.watch(substitutionFeedProvider).value;
    final table = feed?.data;
    final lessons = table == null
        ? const <DayLesson>[]
        : lessonsForDay(timetable: table, subs: subs?.data, date: date);
    final minutes = now.hour * 60 + now.minute;
    const names = ['Mo', 'Di', 'Mi', 'Do', 'Fr'];

    return Scaffold(
      appBar: AppBar(title: const Text('Plan')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (var i = 0; i < 5; i++)
                  ButtonSegment(
                    value: i,
                    label: Text(
                      '${names[i]} ${DateTime(week.year, week.month, week.day + i).day}.',
                      maxLines: 1,
                      softWrap: false,
                    ),
                  ),
              ],
              selected: {selected},
              onSelectionChanged: (s) => setState(() => _day = s.first),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => refreshFeeds(ref),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                children: [
                  StatusLine(
                    fetchedAt: feed?.fetchedAt,
                    offline: feed?.offline ?? false,
                  ),
                  if (table == null)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: (feed == null || feed.loading)
                            ? const CircularProgressIndicator()
                            : const Text(
                                'Der Plan konnte nicht geladen werden.',
                              ),
                      ),
                    )
                  else if (lessons.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('Kein Unterricht.')),
                    )
                  else
                    for (final l in lessons)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Card(
                          child: LessonRow(
                            l,
                            highlight:
                                sameDate(date, now) &&
                                l.start <= minutes &&
                                minutes < l.end,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
