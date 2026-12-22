import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';

/// Einstellung (Experimente): Notizen zu Lehrern in der Kürzel-Ansicht.
const String teacherNotesKey = 'teacher-notes';

String _textKey(String kuerzel) => 'teacher-note-text-${kuerzel.toLowerCase()}';
String _inkKey(String kuerzel) => 'teacher-note-ink-${kuerzel.toLowerCase()}';

/// Handschrift: Striche mit Punkten in 0..1 (relativ zur Zeichenfläche).
typedef _Strokes = List<List<Offset>>;

_Strokes _decodeInk(String? raw) {
  if (raw == null || raw.isEmpty) return [];
  try {
    final list = jsonDecode(raw) as List;
    return [
      for (final s in list)
        [
          for (var i = 0; i + 1 < (s as List).length; i += 2)
            Offset((s[i] as num) / 1000, (s[i + 1] as num) / 1000),
        ],
    ];
  } catch (_) {
    return [];
  }
}

String _encodeInk(_Strokes strokes) => jsonEncode([
  for (final s in strokes)
    [
      for (final p in s) ...[
        (p.dx * 1000).round(),
        (p.dy * 1000).round(),
      ],
    ],
]);

class _InkPainter extends CustomPainter {
  final _Strokes strokes;
  final Color color;
  _InkPainter(this.strokes, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.isEmpty) continue;
      final pts = [for (final p in s) Offset(p.dx * size.width, p.dy * size.height)];
      if (pts.length == 1) {
        canvas.drawCircle(pts.first, 1.4, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        final mid = Offset(
          (pts[i - 1].dx + pts[i].dx) / 2,
          (pts[i - 1].dy + pts[i].dy) / 2,
        );
        path.quadraticBezierTo(pts[i - 1].dx, pts[i - 1].dy, mid.dx, mid.dy);
      }
      path.lineTo(pts.last.dx, pts.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _InkPainter old) => true;
}

/// Notiz zu einem Lehrerkürzel: Text tippen und/oder mit dem Stift schreiben.
class TeacherNoteEditor extends ConsumerStatefulWidget {
  final String kuerzel;
  const TeacherNoteEditor({super.key, required this.kuerzel});

  @override
  ConsumerState<TeacherNoteEditor> createState() => _TeacherNoteEditorState();
}

class _TeacherNoteEditorState extends ConsumerState<TeacherNoteEditor> {
  late final TextEditingController _text;
  late _Strokes _strokes;
  bool _open = false;
  bool _penMode = false; // false = Tippen, true = Stift

  @override
  void initState() {
    super.initState();
    final s = ref.read(sharedOverAccountSettingsProvider);
    _text = TextEditingController(text: s.getString(_textKey(widget.kuerzel)) ?? '');
    _strokes = _decodeInk(s.getString(_inkKey(widget.kuerzel)));
    _open = _text.text.isNotEmpty || _strokes.isNotEmpty;
    _penMode = _text.text.isEmpty && _strokes.isNotEmpty;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _saveText() => ref
      .read(sharedOverAccountSettingsProvider)
      .setString(_textKey(widget.kuerzel), _text.text);

  void _saveInk() => ref
      .read(sharedOverAccountSettingsProvider)
      .setString(_inkKey(widget.kuerzel), _encodeInk(_strokes));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!_open) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _open = true),
          icon: const Icon(Icons.edit_note_rounded),
          label: const Text('Notiz'),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.edit_note_rounded, size: 18),
              const SizedBox(width: 6),
              Text(
                'Notiz',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const Spacer(),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.keyboard_rounded, size: 16),
                    label: Text('Tippen'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.draw_rounded, size: 16),
                    label: Text('Stift'),
                  ),
                ],
                selected: {_penMode},
                onSelectionChanged: (v) => setState(() => _penMode = v.first),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!_penMode)
            TextField(
              controller: _text,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'z. B. Raum, Sprechstunde, Kursleitung …',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => _saveText(),
            )
          else
            _InkCanvas(
              strokes: _strokes,
              color: scheme.onSurface,
              onChanged: () => setState(() {}),
              onStrokeEnd: _saveInk,
            ),
          if (!_penMode && _strokes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              height: 90,
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(10),
              ),
              child: CustomPaint(painter: _InkPainter(_strokes, scheme.onSurface)),
            ),
          ],
          if (_penMode && _text.text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _text.text,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (_penMode)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: _strokes.isEmpty
                      ? null
                      : () {
                          setState(() => _strokes.removeLast());
                          _saveInk();
                        },
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('Zurück'),
                ),
                TextButton.icon(
                  onPressed: _strokes.isEmpty
                      ? null
                      : () {
                          setState(() => _strokes.clear());
                          _saveInk();
                        },
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Löschen'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _InkCanvas extends StatefulWidget {
  final _Strokes strokes;
  final Color color;
  final VoidCallback onChanged;
  final VoidCallback onStrokeEnd;
  const _InkCanvas({
    required this.strokes,
    required this.color,
    required this.onChanged,
    required this.onStrokeEnd,
  });

  @override
  State<_InkCanvas> createState() => _InkCanvasState();
}

class _InkCanvasState extends State<_InkCanvas> {
  static const double _height = 180;

  Offset _norm(Offset local, Size size) => Offset(
    (local.dx / size.width).clamp(0.0, 1.0),
    (local.dy / size.height).clamp(0.0, 1.0),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, _height);
        // Eager: die Fläche gewinnt den Gestenkampf gegen das Scrollen des Dialogs.
        return RawGestureDetector(
          gestures: {
            EagerGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                  () => EagerGestureRecognizer(),
                  (_) {},
                ),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              widget.strokes.add([_norm(e.localPosition, size)]);
              widget.onChanged();
            },
            onPointerMove: (e) {
              if (widget.strokes.isEmpty) return;
              widget.strokes.last.add(_norm(e.localPosition, size));
              widget.onChanged();
            },
            onPointerUp: (_) => widget.onStrokeEnd(),
            onPointerCancel: (_) => widget.onStrokeEnd(),
            child: Container(
              height: _height,
              width: double.infinity,
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(10),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: CustomPaint(
                  painter: _InkPainter(widget.strokes, widget.color),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
