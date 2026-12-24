import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/feeds.dart';
import '../data/prefs.dart';
import '../logic/plan_edits.dart';
import '../logic/school_day.dart';
import 'common.dart';
import 'lesson_dialogs.dart';
import 'week_page.dart';

/// Stundenplan der Woche, ein Tag je Ansicht, mit Vertretungen.
class PlanPage extends ConsumerStatefulWidget {
  const PlanPage({super.key});

  @override
  ConsumerState<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends ConsumerState<PlanPage> {
  int? _day;

  Widget _card(DayLesson l, PlanEdits edits, bool current, int weekday) {
    final color = subjectColor(edits, l.subject);
    final foreground =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Opacity(
        opacity: l.cancelled ? 0.4 : 1,
        child: Card(
          color: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: current
                ? BorderSide(
                    color: Theme.of(context).colorScheme.onSurface,
                    width: 3,
                  )
                : BorderSide.none,
          ),
          child: InkWell(
            onTap: () => showLessonMenu(context, ref, l, weekday),
            onLongPress: () => showLessonMenu(context, ref, l, weekday),
            child: LessonRow(l, foreground: foreground),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final week = shownWeekStart(now);
    final selected =
        _day ?? (now.weekday <= DateTime.friday ? now.weekday - 1 : 0);
    final date = DateTime(week.year, week.month, week.day + selected);
    final feed = ref.watch(timetableFeedProvider).value;
    final subs = ref.watch(substitutionFeedProvider).value;
    final edits = ref.watch(prefsProvider.select((p) => p.edits));
    final table = feed?.data;
    final lessons = table == null
        ? const <DayLesson>[]
        : lessonsForDay(
            timetable: table,
            subs: subs?.data,
            date: date,
            edits: edits,
          );
    final minutes = now.hour * 60 + now.minute;
    const names = ['Mo', 'Di', 'Mi', 'Do', 'Fr'];
    final hasHidden =
        edits.hiddenSlots.isNotEmpty || edits.hiddenSubjects.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan'),
        actions: [
          IconButton(
            tooltip: 'Ganze Woche im Vollbild',
            icon: const Icon(Icons.fullscreen),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const WeekPage()),
            ),
          ),
          if (hasHidden)
            IconButton(
              tooltip: 'Ausgeblendete Stunden',
              icon: const Icon(Icons.visibility_off_outlined),
              onPressed: () => showHiddenLessons(context),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'next-add-lesson',
        tooltip: 'Eigene Stunde',
        onPressed: () => editCustomLesson(context, ref, weekday: selected + 1),
        child: const Icon(Icons.add),
      ),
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
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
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
                      _card(
                        l,
                        edits,
                        sameDate(date, now) &&
                            l.start <= minutes &&
                            minutes < l.end,
                        selected + 1,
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
