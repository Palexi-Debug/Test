import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

class TableRowData {
  final List<String> cells;
  final List<String> links; // mailto:/tel: Verweise der Zeile
  const TableRowData(this.cells, this.links);
}

class TableData {
  final List<String> headers;
  final List<TableRowData> rows;
  const TableData(this.headers, this.rows);
}

/// Größte Tabelle im Inhaltsbereich (Adressliste u. Ä.).
TableData? parseMainTable(String body) {
  final doc = html_parser.parse(body);
  final scope = doc.querySelector('#content') ?? doc.body ?? doc.documentElement!;
  Element? best;
  var bestRows = 0;
  for (final t in scope.querySelectorAll('table')) {
    final n = t.querySelectorAll('tr').length;
    if (n > bestRows) {
      bestRows = n;
      best = t;
    }
  }
  if (best == null) return null;

  var headers = <String>[];
  final rows = <TableRowData>[];
  for (final tr in best.querySelectorAll('tr')) {
    final ths = tr.children.where((c) => c.localName == 'th').toList();
    final tds = tr.children.where((c) => c.localName == 'td').toList();
    if (tds.isEmpty && ths.isNotEmpty) {
      if (headers.isEmpty) headers = ths.map((c) => _clean(c.text)).toList();
      continue;
    }
    if (tds.isEmpty) continue;
    final cells = tds.map((c) => _clean(c.text)).toList();
    if (cells.every((c) => c.isEmpty)) continue;
    final links = <String>[];
    for (final a in tr.querySelectorAll('a')) {
      final h = a.attributes['href'] ?? '';
      if (h.startsWith('mailto:') || h.startsWith('tel:')) links.add(h);
    }
    rows.add(TableRowData(cells, links));
  }
  if (rows.isEmpty) return null;
  return TableData(headers, rows);
}

/// Ersatz, falls die Seite keine Tabelle hat: Textzeilen des Inhaltsbereichs.
List<String> parseContentLines(String body) {
  final doc = html_parser.parse(body);
  final scope = doc.querySelector('#content');
  if (scope == null) return const [];
  return scope.text
      .split(RegExp(r'\n+'))
      .map(_clean)
      .where((l) => l.isNotEmpty)
      .toList();
}
