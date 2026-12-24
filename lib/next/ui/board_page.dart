import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/feeds.dart';
import '../data/prefs.dart';
import '../logic/board_layout.dart';
import 'common.dart';
import 'tiles.dart';

const double _unit = 56;
const double _gap = 10;

/// Datentyp beim Ziehen am Größen-Griff.
class _ResizeHandle {
  const _ResizeHandle();
}

/// Das Start-Brett: Kacheln verschieben, vergrößern und ausblenden.
class BoardPage extends ConsumerStatefulWidget {
  /// Antippen einer Kachel, die zum Plan führt.
  final VoidCallback onOpenPlan;
  const BoardPage({super.key, required this.onOpenPlan});

  @override
  ConsumerState<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends ConsumerState<BoardPage> {
  bool _editing = false;
  late final Timer _tick;
  DateTime _now = DateTime.now();

  /// Größe beim Beginn des Ziehens und bisher gezogene Strecke.
  BoardTile? _resizing;
  Offset _dragged = Offset.zero;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(seconds: 20),
      (_) => setState(() => _now = DateTime.now()),
    );
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  static String _greeting(DateTime now) => now.hour < 11
      ? 'Guten Morgen'
      : now.hour < 17
      ? 'Guten Tag'
      : 'Guten Abend';

  void _save(BoardLayout board) =>
      ref.read(prefsProvider.notifier).setBoard(board);

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(prefsProvider.select((p) => p.board));
    final feed = ref.watch(timetableFeedProvider).value;
    final hidden = board.tiles.where((t) => !t.visible).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Start'),
        actions: [
          if (_editing)
            IconButton(
              tooltip: 'Zurücksetzen',
              icon: const Icon(Icons.restart_alt),
              onPressed: () => _save(BoardLayout.standard),
            ),
          IconButton(
            tooltip: _editing ? 'Fertig' : 'Brett bearbeiten',
            icon: Icon(_editing ? Icons.check : Icons.dashboard_customize),
            onPressed: () => setState(() => _editing = !_editing),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => refreshFeeds(ref),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                _greeting(_now),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            StatusLine(
              fetchedAt: feed?.fetchedAt,
              offline: feed?.offline ?? false,
            ),
            if (_editing)
              const Padding(
                padding: EdgeInsets.only(bottom: 8, left: 4),
                child: Text(
                  'Lange drücken zum Verschieben, an der Ecke ziehen für die Größe.',
                ),
              ),
            LayoutBuilder(
              builder: (context, constraints) {
                final column =
                    (constraints.maxWidth - _gap * (boardColumns - 1)) /
                    boardColumns;
                final slots = board.pack();
                var rows = 0;
                for (final s in slots) {
                  if (s.y + s.tile.height > rows) rows = s.y + s.tile.height;
                }
                return SizedBox(
                  height: rows * (_unit + _gap),
                  child: Stack(
                    children: [
                      for (final s in slots)
                        AnimatedPositioned(
                          key: ValueKey(s.tile.kind),
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOut,
                          left: s.x * (column + _gap),
                          top: s.y * (_unit + _gap),
                          width:
                              s.tile.width * column + (s.tile.width - 1) * _gap,
                          height:
                              s.tile.height * _unit +
                              (s.tile.height - 1) * _gap,
                          child: _editing
                              ? _editable(board, s.tile, column)
                              : Card(
                                  color: tileColors(
                                    Theme.of(context).colorScheme,
                                    s.tile.kind,
                                  ).$1,
                                  child: InkWell(
                                    onTap: tileReady(s.tile.kind)
                                        ? widget.onOpenPlan
                                        : null,
                                    child: TileContent(s.tile.kind, now: _now),
                                  ),
                                ),
                        ),
                    ],
                  ),
                );
              },
            ),
            if (_editing && hidden.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in hidden)
                    ActionChip(
                      avatar: const Icon(Icons.add),
                      label: Text(tileTitle(t.kind)),
                      onPressed: () => _save(board.setVisible(t.kind, true)),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _editable(BoardLayout board, BoardTile tile, double column) {
    final scheme = Theme.of(context).colorScheme;
    final card = Card(
      color: tileColors(scheme, tile.kind).$1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.primary, width: 2),
      ),
      child: IgnorePointer(child: TileContent(tile.kind, now: _now)),
    );
    return DragTarget<TileKind>(
      onWillAcceptWithDetails: (d) => d.data != tile.kind,
      onAcceptWithDetails: (d) => _save(board.move(d.data, tile.kind)),
      builder: (context, candidates, _) => Stack(
        fit: StackFit.expand,
        children: [
          LongPressDraggable<TileKind>(
            data: tile.kind,
            feedback: Material(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(tileTitle(tile.kind)),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.3, child: card),
            child: Opacity(opacity: candidates.isEmpty ? 1 : 0.6, child: card),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: 'Ausblenden',
              icon: const Icon(Icons.close),
              onPressed: () => _save(board.setVisible(tile.kind, false)),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            // Draggable gewinnt sofort gegen das Scrollen der Seite.
            child: Draggable<_ResizeHandle>(
              data: const _ResizeHandle(),
              feedback: const SizedBox.shrink(),
              onDragStarted: () {
                _resizing = tile;
                _dragged = Offset.zero;
              },
              onDragUpdate: (d) {
                final start = _resizing;
                if (start == null) return;
                _dragged += d.delta;
                final next = ref
                    .read(prefsProvider)
                    .board
                    .resize(
                      start.kind,
                      start.width + (_dragged.dx / (column + _gap)).round(),
                      start.height + (_dragged.dy / (_unit + _gap)).round(),
                    );
                if (next.encode() != ref.read(prefsProvider).board.encode()) {
                  _save(next);
                }
              },
              onDragEnd: (_) => _resizing = null,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    bottomRight: Radius.circular(24),
                  ),
                ),
                child: Icon(Icons.open_in_full, color: scheme.onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
