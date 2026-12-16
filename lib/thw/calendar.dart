import 'dart:convert';

import 'package:html/parser.dart' as html_parser;

import 'thw_client.dart';

class CalEvent {
  final String title;
  final DateTime start;
  final DateTime? end;
  final bool allDay;
  final String? location;
  final String? description;
  final String? url;

  const CalEvent({
    required this.title,
    required this.start,
    this.end,
    this.allDay = false,
    this.location,
    this.description,
    this.url,
  });
}

String _unescape(String s) => s
    .replaceAll(r'\n', '\n')
    .replaceAll(r'\N', '\n')
    .replaceAll(r'\,', ',')
    .replaceAll(r'\;', ';')
    .replaceAll(r'\\', r'\');

({DateTime date, bool allDay})? _icsDate(String value, String params) {
  final v = value.trim();
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$').firstMatch(v);
  if (m == null) return null;
  final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), d = int.parse(m.group(3)!);
  if (m.group(4) == null) {
    return (date: DateTime(y, mo, d), allDay: true);
  }
  final h = int.parse(m.group(4)!), mi = int.parse(m.group(5)!);
  final se = int.tryParse(m.group(6) ?? '0') ?? 0;
  if (m.group(7) == 'Z') {
    return (date: DateTime.utc(y, mo, d, h, mi, se).toLocal(), allDay: false);
  }
  return (date: DateTime(y, mo, d, h, mi, se), allDay: false);
}

/// Einfacher iCalendar-Leser (VEVENT mit Titel, Zeit, Ort, Beschreibung, Link).
List<CalEvent> parseIcs(String text) {
  final unfolded = text.replaceAll(RegExp(r'\r?\n[ \t]'), '');
  final events = <CalEvent>[];
  Map<String, ({String params, String value})>? cur;
  for (final raw in unfolded.split(RegExp(r'\r?\n'))) {
    final line = raw.trimRight();
    if (line == 'BEGIN:VEVENT') {
      cur = {};
      continue;
    }
    if (line == 'END:VEVENT') {
      final c = cur;
      cur = null;
      if (c == null) continue;
      final ds = c['DTSTART'];
      if (ds == null) continue;
      final start = _icsDate(ds.value, ds.params);
      if (start == null) continue;
      final de = c['DTEND'];
      final end = de == null ? null : _icsDate(de.value, de.params);
      var endDate = end?.date;
      // Ganztägig: DTEND ist exklusiv
      if (start.allDay && endDate != null) {
        endDate = endDate.subtract(const Duration(days: 1));
        if (endDate.isBefore(start.date)) endDate = null;
      }
      String? opt(String k) {
        final v = c[k]?.value;
        if (v == null) return null;
        final u = _unescape(v).trim();
        return u.isEmpty ? null : u;
      }
      events.add(CalEvent(
        title: opt('SUMMARY') ?? '(ohne Titel)',
        start: start.date,
        end: endDate,
        allDay: start.allDay,
        location: opt('LOCATION'),
        description: opt('DESCRIPTION'),
        url: opt('URL'),
      ));
      continue;
    }
    if (cur == null) continue;
    final i = line.indexOf(':');
    if (i <= 0) continue;
    final head = line.substring(0, i);
    final semi = head.indexOf(';');
    final key = (semi < 0 ? head : head.substring(0, semi)).toUpperCase();
    final params = semi < 0 ? '' : head.substring(semi + 1);
    cur[key] = (params: params, value: line.substring(i + 1));
  }
  return events;
}

/// FullCalendar-JSON: Liste oder {"events": [...]}
List<CalEvent> parseEventJson(String text) {
  final data = jsonDecode(text);
  final list = data is List
      ? data
      : (data is Map && data['events'] is List ? data['events'] as List : const []);
  final out = <CalEvent>[];
  for (final e in list) {
    if (e is! Map) continue;
    final title = (e['title'] ?? e['name'] ?? '').toString();
    final s = DateTime.tryParse((e['start'] ?? '').toString());
    if (s == null) continue;
    final en = DateTime.tryParse((e['end'] ?? '').toString());
    final allDay = e['allDay'] == true || !(e['start'].toString().contains(RegExp(r'[T ]\d')));
    out.add(CalEvent(
      title: title.isEmpty ? '(ohne Titel)' : title,
      start: s.isUtc ? s.toLocal() : s,
      end: en,
      allDay: allDay,
      url: e['url']?.toString(),
      location: e['location']?.toString(),
      description: e['description']?.toString(),
    ));
  }
  return out;
}

/// Sucht auf der Kalenderseite den iCal-Link ("ICAL für Outlook") und ggf.
/// JSON-Quellen und liest daraus die Termine.
Future<List<CalEvent>> loadCalendar(ThwClient client) async {
  final page = await client.fetchPage(Uri.parse('$thwBase/intern/kalender/'));
  final doc = html_parser.parse(page.body);

  final ical = <Uri>[];
  for (final a in doc.querySelectorAll('a')) {
    final href = a.attributes['href'] ?? '';
    if (href.isEmpty) continue;
    if (RegExp(r'ical|\.ics|webcal', caseSensitive: false).hasMatch(href)) {
      var h = href.replaceFirst(RegExp(r'^webcals?://'), 'https://');
      ical.add(page.url.resolve(h));
    }
  }

  final events = <CalEvent>[];
  Object? lastError;
  for (final u in ical) {
    try {
      final raw = await client.fetchRaw(u);
      if (raw.contains('BEGIN:VCALENDAR')) events.addAll(parseIcs(raw));
    } catch (e) {
      lastError = e;
    }
  }

  if (events.isEmpty) {
    // Ersatz: JSON-Adressen aus den Skripten der Seite
    final scripts = doc.querySelectorAll('script').map((s) => s.text).join('\n');
    final seen = <String>{};
    for (final m in RegExp(r'''["']((?:https?://[^"']+|/[^"']+))["']''').allMatches(scripts)) {
      final u = m.group(1)!;
      if (!u.contains('/intern/')) continue;
      if (RegExp(r'\.(js|css|png|gif|jpg)(\?|$)').hasMatch(u)) continue;
      if (!RegExp(r'json|event|feed|termine|kalender', caseSensitive: false).hasMatch(u)) continue;
      if (!seen.add(u)) continue;
      try {
        final raw = await client.fetchRaw(page.url.resolve(u));
        events.addAll(parseEventJson(raw));
      } catch (e) {
        lastError = e;
      }
    }
  }

  if (events.isEmpty && (ical.isEmpty || lastError != null)) {
    throw const ThwException(
        'Die Kalenderdaten konnten nicht gelesen werden. Du kannst den Kalender im Browser öffnen.');
  }
  final seen = <String>{};
  final out = events
      .where((e) => seen.add('${e.title}|${e.start.toIso8601String()}'))
      .toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  return out;
}
