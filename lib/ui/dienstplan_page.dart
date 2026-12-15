import 'package:flutter/material.dart';

import '../thw/models.dart';
import '../thw/storage.dart';
import '../thw/thw_client.dart';

class DienstplanPage extends StatefulWidget {
  final ThwClient client;
  final Future<void> Function({String? message}) onLogout;

  const DienstplanPage({
    super.key,
    required this.client,
    required this.onLogout,
  });

  @override
  State<DienstplanPage> createState() => _DienstplanPageState();
}

class _DienstplanPageState extends State<DienstplanPage> {
  Dienstplan? _plan;
  List<Termin> _saved = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;
  DateTime? _staleSince;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _initialLoad();
  }

  Future<void> _initialLoad() async {
    final cached = await ThwStorage.readDienstplan();
    if (!mounted) return;
    if (cached != null) {
      setState(() {
        _plan = cached;
        _saved = cached.termine;
      });
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final p = await widget.client.fetchDienstplan();
      await ThwStorage.saveDienstplan(p);
      if (!mounted) return;
      setState(() {
        _plan = p;
        _saved = p.termine;
        _loading = false;
        _error = null;
        _staleSince = null;
        _gen++;
      });
    } on ThwLoginException catch (e) {
      if (!mounted) return;
      await widget.onLogout(message: e.message);
    } on ThwOfflineException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _staleSince = _plan?.stand;
        _error = _plan == null ? e.message : null;
      });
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

  bool get _dirty {
    final p = _plan;
    if (p == null || p.termine.length != _saved.length) return false;
    for (var i = 0; i < p.termine.length; i++) {
      if (p.termine[i].status != _saved[i].status ||
          p.termine[i].bemerkung != _saved[i].bemerkung) {
        return true;
      }
    }
    return false;
  }

  void _update(int i, Termin t) {
    final p = _plan;
    if (p == null) return;
    final list = [...p.termine];
    list[i] = t;
    setState(() => _plan = p.copyWith(termine: list));
  }

  void _reset() {
    final p = _plan;
    if (p == null) return;
    setState(() {
      _plan = p.copyWith(termine: _saved);
      _gen++;
    });
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    final p = _plan;
    if (p == null || _saving) return;
    setState(() => _saving = true);
    try {
      final fresh = await widget.client.saveDienstplan(p);
      await ThwStorage.saveDienstplan(fresh);
      if (!mounted) return;
      setState(() {
        _plan = fresh;
        _saved = fresh.termine;
        _saving = false;
        _staleSince = null;
        _gen++;
      });
      _snack('Gespeichert');
    } on ThwLoginException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await widget.onLogout(message: e.message);
    } on ThwException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Speichern fehlgeschlagen: ${e.message}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Speichern fehlgeschlagen: $e');
    }
  }

  String _hhmm(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}. '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final user = plan?.userName ?? widget.client.userName;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dienstplan'),
            if (user != null)
              Text(user, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Aktualisieren',
            onPressed: _loading || _saving ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'logout') widget.onLogout();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'logout', child: Text('Abmelden')),
            ],
          ),
        ],
        bottom: _loading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(minHeight: 3),
              )
            : null,
      ),
      body: Column(
        children: [
          if (_staleSince != null)
            MaterialBanner(
              content: Text(
                  'Offline – Stand vom ${_hhmm(_staleSince!)}. Änderungen sind erst nach Verbindung möglich.'),
              leading: const Icon(Icons.cloud_off),
              actions: [
                TextButton(onPressed: _refresh, child: const Text('Erneut')),
              ],
            ),
          Expanded(child: _body(plan)),
        ],
      ),
      bottomNavigationBar: _dirty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    OutlinedButton(
                      onPressed: _saving ? null : _reset,
                      child: const Text('Zurücksetzen'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _saving || _staleSince != null ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Speichern'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _body(Dienstplan? plan) {
    if (plan == null) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 80),
            if (_error != null) ...[
              Icon(Icons.error_outline,
                  size: 48, color: Theme.of(context).colorScheme.error),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Center(
                child: FilledButton(
                    onPressed: _refresh, child: const Text('Erneut versuchen')),
              ),
            ] else if (!_loading)
              const Text('Keine Daten.', textAlign: TextAlign.center),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: plan.termine.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: const [
                SizedBox(height: 80),
                Icon(Icons.event_available, size: 48),
                SizedBox(height: 12),
                Text('Keine anstehenden Dienste.', textAlign: TextAlign.center),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: plan.termine.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final t = plan.termine[i];
                return _TerminCard(
                  key: ValueKey('${t.id}-$_gen'),
                  termin: t,
                  enabled: !_saving && _staleSince == null,
                  onStatus: (s) => _update(i, t.copyWith(status: s)),
                  onNote: (n) => _update(i, t.copyWith(bemerkung: n)),
                );
              },
            ),
    );
  }
}

class _TerminCard extends StatelessWidget {
  final Termin termin;
  final bool enabled;
  final ValueChanged<String> onStatus;
  final ValueChanged<String> onNote;

  const _TerminCard({
    super.key,
    required this.termin,
    required this.enabled,
    required this.onStatus,
    required this.onNote,
  });

  IconData? _icon(String value) {
    switch (value) {
      case 'zusage':
        return Icons.check;
      case 'absage':
        return Icons.close;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = termin;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (t.markiert) ...[
                  const Icon(Icons.star, size: 18, color: Colors.amber),
                  const SizedBox(width: 6),
                ],
                Expanded(child: Text(t.datum, style: text.labelLarge)),
                if (t.uhrzeit.isNotEmpty)
                  Text(t.uhrzeit, style: text.labelLarge),
              ],
            ),
            const SizedBox(height: 4),
            Text(t.titel, style: text.titleMedium),
            if (t.editable) ...[
              const SizedBox(height: 16),
              if (t.options.length <= 3)
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    for (final o in t.options)
                      ButtonSegment<String>(
                        value: o.value,
                        label: Text(o.label),
                        icon: _icon(o.value) == null
                            ? null
                            : Icon(_icon(o.value)),
                      ),
                  ],
                  selected: {
                    if (t.status != null) t.status!,
                  },
                  emptySelectionAllowed: true,
                  onSelectionChanged:
                      enabled ? (s) => s.isEmpty ? null : onStatus(s.first) : null,
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: t.status,
                  items: [
                    for (final o in t.options)
                      DropdownMenuItem(value: o.value, child: Text(o.label)),
                  ],
                  onChanged: enabled
                      ? (v) {
                          if (v != null) onStatus(v);
                        }
                      : null,
                ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: t.bemerkung,
                enabled: enabled,
                onChanged: onNote,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Bemerkung (optional)',
                  isDense: true,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
