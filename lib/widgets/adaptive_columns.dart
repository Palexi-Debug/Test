import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Mehr Spalten auf großen Bildschirmen (Tablet, DeX, Fenstermodus).
/// Die Elemente werden reihum auf die Spalten verteilt (Lesereihenfolge
/// bleibt zeilenweise); bei schmalem Platz ist es eine normale Spalte.
class AdaptiveColumns extends StatelessWidget {
  final List<Widget> children;
  final double minColumnWidth;
  final int maxColumns;
  final double spacing;

  const AdaptiveColumns({
    super.key,
    required this.children,
    this.minColumnWidth = 360,
    this.maxColumns = 4,
    this.spacing = 8,
  });

  /// Anzahl Spalten für eine Breite.
  static int columnsFor(
    double width, {
    double minColumnWidth = 360,
    int maxColumns = 4,
  }) {
    if (!width.isFinite || width <= 0) return 1;
    return (width / minColumnWidth).floor().clamp(1, maxColumns);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final n = columnsFor(
          constraints.maxWidth,
          minColumnWidth: minColumnWidth,
          maxColumns: maxColumns,
        );
        if (n <= 1 || children.length <= 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
        }
        final cols = List.generate(n, (_) => <Widget>[]);
        for (var i = 0; i < children.length; i++) {
          cols[i % n].add(children[i]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var c = 0; c < n; c++) ...[
              if (c > 0) SizedBox(width: spacing),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: cols[c],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Scrollen mit der Maus ziehen (Samsung DeX, Chromebook, Maus am Tablet).
class DragWithMouseScrollBehavior extends MaterialScrollBehavior {
  const DragWithMouseScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
  };
}
