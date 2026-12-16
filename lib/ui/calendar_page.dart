import 'package:flutter/material.dart';

import '../thw/calendar.dart';
import '../thw/thw_client.dart';
import 'common.dart';

const _wd = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
const _months = [
  'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August',
  'September', 'Oktober', 'November', 'Dezember'
];

String _two(int n) => n.toString().padLeft(2, '0');
String _time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
String _date(DateTime d) => '${_wd[d.weekday - 1]}, ${_two(d.day)}.${_two(d.month)}.${d.year}';

class CalendarPage extends StatefulWidget {
  final ThwClient client;
  final LogoutFn onLogout;

  const CalendarPage({super.key, required this.client, required this.onLogout});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  List<CalEvent> _events = const [];
  bool _loading = true;
  bool _showPast = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final e = await loadCalendar(widget.client);
      if (!mounted) return;
      setState(() {
        _events = e;
        _loading = false;
      });
    } on ThwLoginException catch (e) {
      if (!mounted) return;
      await widget.onLogout(message: e.message);
    } on ThwException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unerwarteter Fehler: $e';
      });
    }
  }

  void _details(CalEvent e) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.title, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(_range(e)),
              if (e.location != null) ...[
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.place_outlined, size: 18),
                  const SizedBox(width: 6),
                  Expanded(child: Text(e.location!)),
                ]),
              ],
              if (e.description != null) ...[
                const SizedBox(height: 12),
                Text(e.description!),
              ],
              if (e.url != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => openExternal(
                      context, Uri.parse(thwBase).resolve(e.url!).toString()),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Im Browser öffnen'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _range(CalEvent e) {
    if (e.allDay) {
      final end = e.end;
      if (end != null && !_sameDay(end, e.start)) {
        return '${_date(e.start)} – ${_date(end)}';
      }
      return '${_date(e.start)}, ganztägig';
    }
    final end = e.end;
    if (end == null) return '${_date(e.start)}, ${_time(e.start)}';
    if (_sameDay(end, e.start)) {
      return '${_date(e.start)}, ${_time(e.start)}–${_time(end)}';
    }
    return '${_date(e.start)} ${_time(e.start)} – ${_date(end)} ${_time(end)}';
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kalender'),
        actions: [
          IconButton(
              tooltip: _showPast ? 'Nur kommende' : 'Auch vergangene',
              onPressed: () => setState(() => _showPast = !_showPast),
              icon: Icon(_showPast ? Icons.history_toggle_off : Icons.history)),
          IconButton(
              tooltip: 'Aktualisieren',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh)),
          ThwMenu(client: widget.client, onLogout: widget.onLogout),
        ],
        bottom: _loading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(minHeight: 3))
            : null,
      ),
      body: RefreshIndicator(onRefresh: _load, child: _body()),
    );
  }

  Widget _body() {
    if (_error != null && _events.isEmpty) {
      return ErrorView(
        message: _error!,
        onRetry: _load,
        extra: TextButton(
          onPressed: () => openExternal(context, '$thwBase/intern/kalender/'),
          child: const Text('Im Browser öffnen'),
        ),
      );
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final list = _events.where((e) {
      if (_showPast) return true;
      final end = e.end ?? e.start;
      return !DateTime(end.year, end.month, end.day).isBefore(today);
    }).toList();
    if (list.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 80),
          const Icon(Icons.event_busy, size: 48),
          const SizedBox(height: 12),
          Text(_loading ? '' : 'Keine ${_showPast ? '' : 'kommenden '}Termine.',
              textAlign: TextAlign.center),
        ],
      );
    }

    final children = <Widget>[];
    int? lastMonth;
    DateTime? lastDay;
    for (final e in list) {
      final key = e.start.year * 12 + e.start.month;
      if (key != lastMonth) {
        lastMonth = key;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Text('${_months[e.start.month - 1]} ${e.start.year}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary)),
        ));
        lastDay = null;
      }
      final showDay = lastDay == null || !_sameDay(lastDay, e.start);
      lastDay = e.start;
      children.add(_EventTile(
        event: e,
        showDay: showDay,
        today: _sameDay(e.start, today),
        onTap: () => _details(e),
      ));
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      children: children,
    );
  }
}

class _EventTile extends StatelessWidget {
  final CalEvent event;
  final bool showDay;
  final bool today;
  final VoidCallback onTap;

  const _EventTile({
    required this.event,
    required this.showDay,
    required this.today,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final e = event;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: showDay
                ? Column(children: [
                    Text(_wd[e.start.weekday - 1],
                        style: text.labelSmall?.copyWith(
                            color: today ? scheme.primary : null)),
                    Text('${e.start.day}',
                        style: text.titleLarge?.copyWith(
                            color: today ? scheme.primary : null,
                            fontWeight: today ? FontWeight.bold : null)),
                  ])
                : null,
          ),
          Expanded(
            child: Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.title, style: text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        e.allDay
                            ? 'ganztägig'
                            : (e.end != null &&
                                    e.end!.day == e.start.day &&
                                    e.end!.month == e.start.month
                                ? '${_time(e.start)}–${_time(e.end!)}'
                                : _time(e.start)),
                        style: text.bodySmall,
                      ),
                      if (e.location != null)
                        Text(e.location!, style: text.bodySmall),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
