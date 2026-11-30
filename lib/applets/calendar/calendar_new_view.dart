import 'package:dart_date/dart_date.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:lanis/applets/calendar/calendar_event_sheet.dart';
import 'package:lanis/widgets/adaptive_columns.dart';
import 'package:lanis/applets/calendar/calendar_fuzzy_search.dart';
import 'package:lanis/applets/calendar/calendar_search_result_tile.dart';
import 'package:lanis/applets/calendar/calendar_view.dart';
import 'package:lanis/applets/calendar/definition.dart';
import 'package:lanis/generated/l10n.dart';
import 'package:lanis/utils/liblanis_ui.dart';
import 'package:lanis/utils/root_nav.dart';
import 'package:lanis/widgets/combined_applet_builder.dart';
import 'package:lanis/widgets/error_view.dart';
import 'package:liblanis/liblanis.dart';
import 'package:table_calendar/table_calendar.dart';

/// Einstellung: neues Kalender-Design (Experimente).
const String newCalendarUiKey = 'new-calendar-ui';

/// Weiche: neues oder klassisches Kalender-Design.
class CalendarHome extends ConsumerWidget {
  final Function? openDrawerCb;
  const CalendarHome({super.key, this.openDrawerCb});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on =
        ref.watch(sharedOverAccountSettingsProvider).getString(newCalendarUiKey) ==
        '1';
    if (on) return NewCalendarView(openDrawerCb: openDrawerCb);
    return CalendarView(openDrawerCb: openDrawerCb);
  }
}

bool _overlapsDay(CalendarEvent e, DateTime day) {
  final d0 = DateTime(day.year, day.month, day.day);
  final d1 = d0.add(const Duration(days: 1));
  // Ganztägige Termine enden oft um 00:00 des Folgetags.
  final end = e.endTime.isAfter(e.startTime) ? e.endTime : e.startTime;
  return e.startTime.isBefore(d1) &&
      (end.isAfter(d0) || (_sameDay(e.startTime, d0)));
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Neuer Kalender: Reiter "Agenda" (Termine nach Tagen sortiert, ab heute)
/// und "Monat" (Monatsraster mit Tagesliste), Suche, "Heute"-Knopf.
class NewCalendarView extends ConsumerStatefulWidget {
  final Function? openDrawerCb;
  const NewCalendarView({super.key, this.openDrawerCb});

  @override
  ConsumerState<NewCalendarView> createState() => _NewCalendarViewState();
}

class _NewCalendarViewState extends ConsumerState<NewCalendarView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _unescape = HtmlUnescape();
  final _searchCtrl = TextEditingController();
  bool _searching = false;
  DateTime _focused = DateTime.now();
  DateTime _selected = DateTime.now();
  List<CalendarEvent> _events = [];

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>?> _fetchEvent(
    String id, {
    bool secondTry = false,
  }) async {
    try {
      if (secondTry) {
        await ref
            .read(sessionProvider.notifier)
            .authenticate(withoutData: true);
      }
      return await ref.read(calendarParserProvider).getEvent(id);
    } catch (e) {
      if (!secondTry) return _fetchEvent(id, secondTry: true);
    }
    return null;
  }

  Future<void> _openEvent(CalendarEvent event) async {
    try {
      final single = await _fetchEvent(event.id);
      if (single == null || !mounted) return;
      await showRootModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => CalendarEventBottomSheet(
          calendarData: event,
          singleEventData: single,
        ),
      );
    } on NoConnectionException {
      return;
    } on LanisException catch (ex) {
      if (!mounted) return;
      await showRootModalBottomSheet(
        context: context,
        showDragHandle: true,
        builder: (_) => AppletErrorView(error: ex),
      );
    }
  }

  List<CalendarEvent> _eventsOn(DateTime day) {
    final list = _events.where((e) => _overlapsDay(e, day)).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    return list;
  }

  void _goToday() {
    setState(() {
      _focused = DateTime.now();
      _selected = DateTime.now();
    });
  }

  AppBar _appBar(BuildContext context) {
    return AppBar(
      title: _searching
          ? TextField(
              controller: _searchCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Termine suchen',
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() {}),
            )
          : Text(calendarDefinition.label(context)),
      leading: widget.openDrawerCb != null
          ? IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => widget.openDrawerCb!(),
            )
          : null,
      actions: [
        if (!_searching)
          IconButton(
            tooltip: 'Heute',
            icon: const Icon(Icons.today_rounded),
            onPressed: _goToday,
          ),
        IconButton(
          tooltip: _searching ? 'Suche schließen' : 'Suchen',
          icon: Icon(_searching ? Icons.close : Icons.search),
          onPressed: () => setState(() {
            _searching = !_searching;
            if (!_searching) _searchCtrl.clear();
          }),
        ),
      ],
      bottom: _searching
          ? null
          : TabBar(
              controller: _tabs,
              tabs: const [
                Tab(text: 'Agenda', icon: Icon(Icons.view_agenda_outlined)),
                Tab(text: 'Monat', icon: Icon(Icons.calendar_month_outlined)),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(sessionProvider);
    if (sessionAsync case AsyncError(:final error, :final stackTrace)) {
      final ex = error is Exception ? error : UnknownException(error.toString());
      return Scaffold(
        appBar: AppBar(title: Text(calendarDefinition.label(context))),
        body: AppletErrorView(
          error: ex,
          stack: stackTrace,
          retry: () => ref.invalidate(sessionProvider),
        ),
      );
    }
    final session = sessionAsync.asData?.value;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: Text(calendarDefinition.label(context))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: _appBar(context),
      body: CombinedAppletBuilder<List<CalendarEvent>>(
        parser: ref.watch(calendarParserProvider),
        phpUrl: calendarDefinition.appletPhpUrl,
        settingsDefaults: calendarDefinition.settingsDefaults,
        accountType:
            session.accountTypeOrNull ??
            ref.watch(activeAccountProvider)?.accountType ??
            AccountType.student,
        builder: (context, data, accountType, settings, updateSetting, refresh) {
          _events = data;
          if (_searching && _searchCtrl.text.trim().isNotEmpty) {
            return _searchResults();
          }
          if (_searching) {
            return const Center(child: Text('Tippe, um zu suchen'));
          }
          return TabBarView(
            controller: _tabs,
            children: [_agenda(context), _month(context)],
          );
        },
      ),
    );
  }

  Widget _searchResults() {
    final results = fuzzySearchEventList(_events, _searchCtrl.text.trim());
    if (results.isEmpty) {
      return const Center(child: Text('Nichts gefunden'));
    }
    return ListView(
      children: [
        for (final e in results)
          CalendarSearchResultTile(event: e, onTap: () => _openEvent(e)),
      ],
    );
  }

  // ---------------------------------------------------------------- Agenda

  String _dayLabel(DateTime d) {
    final today = DateTime.now();
    final t0 = DateTime(today.year, today.month, today.day);
    final diff = DateTime(d.year, d.month, d.day).difference(t0).inDays;
    final base = d.format('E d. MMMM', 'de_DE');
    if (diff == 0) return 'Heute · $base';
    if (diff == 1) return 'Morgen · $base';
    return base;
  }

  Widget _agenda(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final days = <DateTime, List<CalendarEvent>>{};
    for (var i = 0; i < 120; i++) {
      final day = start.add(Duration(days: i));
      final list = _eventsOn(day);
      if (list.isNotEmpty) days[day] = list;
    }
    if (days.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_available, size: 56, color: scheme.onSurfaceVariant),
            const SizedBox(height: 8),
            Text(
              'Keine Termine in den nächsten 4 Monaten',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        AdaptiveColumns(
          minColumnWidth: 380,
          maxColumns: 3,
          spacing: 16,
          children: [
        for (final entry in days.entries)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Text(
              _dayLabel(entry.key),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: _sameDay(entry.key, today)
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final e in entry.value) _eventCard(context, e, entry.key),
            ],
          ),
          ],
        ),
      ],
    );
  }

  String _timeText(CalendarEvent e, DateTime day) {
    if (e.allDay) return 'Ganztägig';
    final startsToday = _sameDay(e.startTime, day);
    final endsToday = _sameDay(e.endTime, day);
    if (startsToday && endsToday) {
      return '${e.startTime.format('HH:mm', 'de_DE')} – ${e.endTime.format('HH:mm', 'de_DE')}';
    }
    if (startsToday) return 'ab ${e.startTime.format('HH:mm', 'de_DE')}';
    if (endsToday) return 'bis ${e.endTime.format('HH:mm', 'de_DE')}';
    return 'Ganztägig';
  }

  Widget _eventCard(BuildContext context, CalendarEvent e, DateTime day) {
    final scheme = Theme.of(context).colorScheme;
    final color = colorFromArgb(e.colorArgb);
    final sub = _unescape.convert(
      e.place?.trim().isNotEmpty == true
          ? e.place!
          : (e.category?.name ?? ''),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openEvent(e),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: color),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: SizedBox(
                  width: 74,
                  child: Text(
                    _timeText(e, day),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _unescape.convert(e.title),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- Monat

  Widget _month(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dayEvents = _eventsOn(_selected);
    final wide = MediaQuery.sizeOf(context).width >= 820;
    final grid = Column(
      children: [
        TableCalendar<CalendarEvent>(
          locale: AppLocalizations.of(context).locale,
          firstDay: DateTime.utc(2020),
          lastDay: DateTime.utc(2030),
          focusedDay: _focused,
          selectedDayPredicate: (d) => isSameDay(_selected, d),
          calendarFormat: CalendarFormat.month,
          availableCalendarFormats: const {CalendarFormat.month: 'Monat'},
          startingDayOfWeek: StartingDayOfWeek.monday,
          eventLoader: _eventsOn,
          headerStyle: const HeaderStyle(
            formatButtonVisible: false,
            titleCentered: true,
          ),
          calendarStyle: CalendarStyle(
            outsideDaysVisible: false,
            markerSize: 6,
            markersMaxCount: 4,
            markerDecoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.primary,
            ),
            selectedDecoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            todayDecoration: BoxDecoration(
              color: scheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            todayTextStyle: TextStyle(color: scheme.onSecondaryContainer),
          ),
          onDaySelected: (sel, foc) => setState(() {
            _selected = sel;
            _focused = foc;
          }),
          onPageChanged: (f) => _focused = f,
        ),
      ],
    );
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Text(
            _dayLabel(_selected),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (dayEvents.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                AppLocalizations.of(context).noEntries,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                for (final e in dayEvents) _eventCard(context, e, _selected),
              ],
            ),
          ),
      ],
    );
    if (wide) {
      // Tablet / DeX: Monatsraster links, Tagesliste rechts, beide scrollen.
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 6, 24),
              child: grid,
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            flex: 4,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: list,
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [grid, const Divider(height: 1), list],
    );
  }
}
