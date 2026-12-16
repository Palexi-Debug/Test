import 'package:flutter/material.dart';

import '../thw/tables.dart';
import '../thw/thw_client.dart';
import 'common.dart';

class AddressPage extends StatefulWidget {
  final ThwClient client;
  final LogoutFn onLogout;

  const AddressPage({super.key, required this.client, required this.onLogout});

  @override
  State<AddressPage> createState() => _AddressPageState();
}

class _AddressPageState extends State<AddressPage> {
  TableData? _table;
  List<String> _lines = const [];
  bool _loading = true;
  String? _error;
  String _query = '';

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
      final res = await widget.client
          .fetchPage(Uri.parse('$thwBase/intern/adressliste/'));
      if (!mounted) return;
      final t = parseMainTable(res.body);
      setState(() {
        _table = t;
        _lines = t == null ? parseContentLines(res.body) : const [];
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Adressliste'),
        actions: [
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
    if (_error != null && _table == null) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    final t = _table;
    if (t == null) {
      if (_loading) return ListView();
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Die Adressliste hat ein unbekanntes Format. Rohtext:'),
          const SizedBox(height: 8),
          for (final l in _lines) SelectableText(l),
        ],
      );
    }
    final q = _query.toLowerCase();
    final rows = q.isEmpty
        ? t.rows
        : t.rows.where((r) => r.cells.any((c) => c.toLowerCase().contains(q))).toList();
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: rows.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Suchen',
                isDense: true,
              ),
            ),
          );
        }
        return _PersonCard(headers: t.headers, row: rows[i - 1]);
      },
    );
  }
}

final _emailRe = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+');
final _phoneRe = RegExp(r'\+?\d[\d\s/()\-]{6,}\d');

class _PersonCard extends StatelessWidget {
  final List<String> headers;
  final TableRowData row;

  const _PersonCard({required this.headers, required this.row});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cells = row.cells;
    String header(int i) => i < headers.length ? headers[i] : '';

    // Titel: Spalten mit "Name" im Kopf, sonst erste nicht leere Zelle
    final nameIdx = [
      for (var i = 0; i < cells.length; i++)
        if (header(i).toLowerCase().contains('name') && cells[i].isNotEmpty) i
    ];
    final titleIdx = nameIdx.isNotEmpty
        ? nameIdx
        : [cells.indexWhere((c) => c.isNotEmpty)];
    final title = titleIdx.where((i) => i >= 0).map((i) => cells[i]).join(' ');

    final details = <MapEntry<String, String>>[];
    final mails = <String>{};
    final phones = <String>{};
    for (var i = 0; i < cells.length; i++) {
      final c = cells[i];
      if (c.isEmpty || titleIdx.contains(i)) continue;
      details.add(MapEntry(header(i), c));
      for (final m in _emailRe.allMatches(c)) {
        mails.add(m.group(0)!);
      }
      for (final m in _phoneRe.allMatches(c)) {
        final p = m.group(0)!.replaceAll(RegExp(r'[^\d+]'), '');
        if (p.length >= 7) phones.add(p);
      }
    }
    for (final l in row.links) {
      if (l.startsWith('mailto:')) mails.add(l.substring(7));
      if (l.startsWith('tel:')) phones.add(l.substring(4));
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.isEmpty ? '–' : title, style: text.titleMedium),
            const SizedBox(height: 6),
            for (final d in details)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text.rich(TextSpan(children: [
                  if (d.key.isNotEmpty)
                    TextSpan(text: '${d.key}: ', style: text.bodySmall),
                  TextSpan(text: d.value),
                ])),
              ),
            if (mails.isNotEmpty || phones.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final p in phones)
                  ActionChip(
                    avatar: const Icon(Icons.call, size: 18),
                    label: Text(p),
                    onPressed: () => openExternal(context, 'tel:$p'),
                  ),
                for (final m in mails)
                  ActionChip(
                    avatar: const Icon(Icons.mail_outline, size: 18),
                    label: Text(m),
                    onPressed: () => openExternal(context, 'mailto:$m'),
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
