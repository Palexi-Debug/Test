import 'package:flutter_test/flutter_test.dart';
import 'package:thw_jugend/ui/dashboard_layout.dart';

void main() {
  test('Kacheln werden ins Raster gesetzt und Lücken gefüllt', () {
    final l = placeTiles(['a', 'b', 'c'], {'a': const TileSpan(2, 1)}, 2);
    expect(l.placed['a']!.col, 0);
    expect(l.placed['b']!.row, 1);
    expect(l.placed['c']!.col, 1);
    expect(l.rows, 2);
  });

  test('Größen werden gespeichert und gelesen', () {
    final enc = encodeSpans({'x': const TileSpan(2, 3), 'y': TileSpan.unit});
    final dec = decodeSpans(enc, null);
    expect(dec['x'], const TileSpan(2, 3));
    expect(dec.containsKey('y'), isFalse);
  });
}
