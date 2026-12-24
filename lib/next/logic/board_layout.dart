import 'dart:convert';

/// Kacheln, die auf dem Start-Brett liegen können.
enum TileKind {
  now,
  substitutions,
  today,
  plan,
  messages,
  lessons,
  calendar,
  files,
  groups,
}

const int boardColumns = 4;
const int minTileWidth = 2;

/// Verknüpfungen dürfen schmaler sein als Kacheln mit Inhalt.
bool isShortcut(TileKind kind) => switch (kind) {
  TileKind.now || TileKind.substitutions || TileKind.today => false,
  _ => true,
};

int minWidthOf(TileKind kind) => isShortcut(kind) ? 1 : minTileWidth;
const int minTileHeight = 2;
const int maxTileHeight = 8;

class BoardTile {
  final TileKind kind;

  /// Breite in Spalten und Höhe in Rastereinheiten.
  final int width;
  final int height;
  final bool visible;

  const BoardTile(this.kind, this.width, this.height, {this.visible = true});

  BoardTile copyWith({int? width, int? height, bool? visible}) => BoardTile(
    kind,
    (width ?? this.width).clamp(minWidthOf(kind), boardColumns),
    (height ?? this.height).clamp(minTileHeight, maxTileHeight),
    visible: visible ?? this.visible,
  );
}

/// Position einer Kachel im Raster.
class TileSlot {
  final BoardTile tile;
  final int x;
  final int y;
  const TileSlot(this.tile, this.x, this.y);
}

class BoardLayout {
  final List<BoardTile> tiles;
  const BoardLayout(this.tiles);

  static const BoardLayout standard = BoardLayout([
    BoardTile(TileKind.now, 4, 2),
    BoardTile(TileKind.substitutions, 4, 2),
    BoardTile(TileKind.plan, 1, 2),
    BoardTile(TileKind.messages, 1, 2),
    BoardTile(TileKind.lessons, 1, 2),
    BoardTile(TileKind.calendar, 1, 2),
    BoardTile(TileKind.files, 1, 2),
    BoardTile(TileKind.groups, 1, 2),
    BoardTile(TileKind.today, 4, 4, visible: false),
  ]);

  BoardLayout _replace(TileKind kind, BoardTile Function(BoardTile) change) =>
      BoardLayout([for (final t in tiles) t.kind == kind ? change(t) : t]);

  BoardLayout resize(TileKind kind, int width, int height) =>
      _replace(kind, (t) => t.copyWith(width: width, height: height));

  BoardLayout setVisible(TileKind kind, bool visible) =>
      _replace(kind, (t) => t.copyWith(visible: visible));

  /// Setzt [moved] an die Stelle von [target].
  BoardLayout move(TileKind moved, TileKind target) {
    final from = tiles.indexWhere((t) => t.kind == moved);
    final to = tiles.indexWhere((t) => t.kind == target);
    if (from < 0 || to < 0 || from == to) return this;
    final list = [...tiles];
    list.insert(to, list.removeAt(from));
    return BoardLayout(list);
  }

  /// Ordnet die sichtbaren Kacheln so weit oben wie möglich an.
  List<TileSlot> pack() {
    final taken = <int>{};
    bool free(int x, int y, BoardTile t) {
      for (var dx = 0; dx < t.width; dx++) {
        for (var dy = 0; dy < t.height; dy++) {
          if (taken.contains((y + dy) * boardColumns + x + dx)) return false;
        }
      }
      return true;
    }

    final slots = <TileSlot>[];
    for (final t in tiles.where((t) => t.visible)) {
      var placed = false;
      for (var y = 0; !placed; y++) {
        for (var x = 0; x + t.width <= boardColumns; x++) {
          if (!free(x, y, t)) continue;
          for (var dx = 0; dx < t.width; dx++) {
            for (var dy = 0; dy < t.height; dy++) {
              taken.add((y + dy) * boardColumns + x + dx);
            }
          }
          slots.add(TileSlot(t, x, y));
          placed = true;
          break;
        }
      }
    }
    return slots;
  }

  String encode() => jsonEncode([
    for (final t in tiles)
      {'k': t.kind.name, 'w': t.width, 'h': t.height, 'v': t.visible},
  ]);

  /// Kaputte oder alte Daten führen nie zu einem leeren Brett.
  static BoardLayout decode(String? source) {
    if (source == null || source.isEmpty) return standard;
    final list = <BoardTile>[];
    try {
      for (final raw in jsonDecode(source) as List) {
        final kind = TileKind.values.asNameMap()[raw['k']];
        if (kind == null || list.any((t) => t.kind == kind)) continue;
        list.add(
          BoardTile(kind, minTileWidth, minTileHeight).copyWith(
            width: raw['w'] as int,
            height: raw['h'] as int,
            visible: raw['v'] as bool,
          ),
        );
      }
    } catch (_) {
      return standard;
    }
    for (final t in standard.tiles) {
      if (!list.any((e) => e.kind == t.kind)) list.add(t);
    }
    return BoardLayout(list);
  }
}
