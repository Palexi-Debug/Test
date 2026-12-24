import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/utils/random_color.dart';

import '../data/prefs.dart';
import '../logic/plan_edits.dart';
import '../logic/school_day.dart';

const List<Color> _palette = [
  Color(0xFFE53935),
  Color(0xFFD81B60),
  Color(0xFF8E24AA),
  Color(0xFF5E35B1),
  Color(0xFF3949AB),
  Color(0xFF1E88E5),
  Color(0xFF00ACC1),
  Color(0xFF00897B),
  Color(0xFF43A047),
  Color(0xFFC0CA33),
  Color(0xFFFDD835),
  Color(0xFFFB8C00),
  Color(0xFF6D4C41),
  Color(0xFF546E7A),
];

/// Eigene Farbe, sonst dieselbe automatische Farbe wie in der alten App.
Color subjectColor(PlanEdits edits, String subject) {
  final own = edits.colors[subject];
  return own != null ? Color(own) : RandomColor.bySeed(subject).primary;
}

/// Menü einer Stunde: Farbe, Ausblenden, bei eigenen Stunden Ändern/Löschen.
Future<void> showLessonMenu(
  BuildContext context,
  WidgetRef ref,
  DayLesson lesson,
  int weekday,
) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => Consumer(
      builder: (context, ref, _) {
        final edits = ref.watch(prefsProvider.select((p) => p.edits));
        final controller = ref.read(prefsProvider.notifier);
        final custom = lesson.custom;
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    lesson.subject,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final c in _palette)
                        InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => controller.setEdits(
                            edits.setColor(lesson.subject, c.toARGB32()),
                          ),
                          child: CircleAvatar(
                            backgroundColor: c,
                            child: edits.colors[lesson.subject] == c.toARGB32()
                                ? const Icon(Icons.check, color: Colors.white)
                                : null,
                          ),
                        ),
                      ActionChip(
                        label: const Text('Automatisch'),
                        onPressed: () => controller.setEdits(
                          edits.setColor(lesson.subject, null),
                        ),
                      ),
                    ],
                  ),
                ),
                if (custom == null) ...[
                  ListTile(
                    leading: const Icon(Icons.visibility_off_outlined),
                    title: const Text('Diese Stunde ausblenden'),
                    subtitle: const Text('Nur an diesem Wochentag und Beginn'),
                    onTap: () => Navigator.pop(sheet, 'slot'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.layers_clear_outlined),
                    title: const Text('Ganzes Fach ausblenden'),
                    onTap: () => Navigator.pop(sheet, 'subject'),
                  ),
                ] else ...[
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Ändern'),
                    onTap: () => Navigator.pop(sheet, 'edit'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: const Text('Löschen'),
                    onTap: () => Navigator.pop(sheet, 'delete'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
  if (action == null || !context.mounted) return;
  final edits = ref.read(prefsProvider).edits;
  final controller = ref.read(prefsProvider.notifier);
  switch (action) {
    case 'slot':
      controller.setEdits(
        edits.copyWith(
          hiddenSlots: {
            ...edits.hiddenSlots,
            PlanEdits.slotKey(weekday, lesson.start, lesson.subject),
          },
        ),
      );
    case 'subject':
      controller.setEdits(
        edits.copyWith(
          hiddenSubjects: {...edits.hiddenSubjects, lesson.subject},
        ),
      );
    case 'edit':
      await editCustomLesson(
        context,
        ref,
        weekday: weekday,
        old: lesson.custom,
      );
    case 'delete':
      controller.setEdits(
        edits.copyWith(
          custom: [...edits.custom]..remove(lesson.custom),
        ),
      );
  }
}

/// Liste des Ausgeblendeten zum Zurückholen.
Future<void> showHiddenLessons(BuildContext context) {
  const days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => Consumer(
      builder: (context, ref, _) {
        final edits = ref.watch(prefsProvider.select((p) => p.edits));
        final controller = ref.read(prefsProvider.notifier);
        String label(String key) {
          final p = key.split('|');
          return '${days[int.parse(p[0]) - 1]} ${clock(int.parse(p[1]))} · '
              '${p.sublist(2).join('|')}';
        }

        Widget row(String title, VoidCallback show) => ListTile(
          title: Text(title),
          trailing: TextButton(
            onPressed: show,
            child: const Text('Einblenden'),
          ),
        );

        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              if (edits.hiddenSlots.isEmpty && edits.hiddenSubjects.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Nichts ausgeblendet.'),
                ),
              for (final s in edits.hiddenSubjects)
                row(
                  '$s (ganzes Fach)',
                  () => controller.setEdits(
                    edits.copyWith(
                      hiddenSubjects: {...edits.hiddenSubjects}..remove(s),
                    ),
                  ),
                ),
              for (final k in edits.hiddenSlots)
                row(
                  label(k),
                  () => controller.setEdits(
                    edits.copyWith(
                      hiddenSlots: {...edits.hiddenSlots}..remove(k),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

/// Eigene Stunde anlegen oder ändern.
Future<void> editCustomLesson(
  BuildContext context,
  WidgetRef ref, {
  required int weekday,
  CustomLesson? old,
}) async {
  final result = await showDialog<CustomLesson>(
    context: context,
    builder: (_) => _LessonForm(weekday: weekday, old: old),
  );
  if (result == null) return;
  final edits = ref.read(prefsProvider).edits;
  ref.read(prefsProvider.notifier).setEdits(
    edits.copyWith(
      custom: [
        for (final c in edits.custom)
          if (!identical(c, old)) c,
        result,
      ],
    ),
  );
}

class _LessonForm extends StatefulWidget {
  final int weekday;
  final CustomLesson? old;
  const _LessonForm({required this.weekday, this.old});

  @override
  State<_LessonForm> createState() => _LessonFormState();
}

class _LessonFormState extends State<_LessonForm> {
  late final _name = TextEditingController(text: widget.old?.name);
  late final _room = TextEditingController(text: widget.old?.room);
  late final _teacher = TextEditingController(text: widget.old?.teacher);
  late int _weekday = widget.old?.weekday ?? widget.weekday;
  late int _start = widget.old?.start ?? 14 * 60;
  late int _end = widget.old?.end ?? 14 * 60 + 45;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _room.dispose();
    _teacher.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final value = start ? _start : _end;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: value ~/ 60, minute: value % 60),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final minutes = picked.hour * 60 + picked.minute;
      if (start) {
        _end = (minutes + _end - _start).clamp(0, 24 * 60 - 1);
        _start = minutes;
      } else {
        _end = minutes;
      }
    });
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty || _end <= _start) {
      setState(
        () => _error = name.isEmpty
            ? 'Bitte ein Fach eingeben.'
            : 'Das Ende muss nach dem Beginn liegen.',
      );
      return;
    }
    Navigator.pop(
      context,
      CustomLesson(
        weekday: _weekday,
        name: name,
        room: _room.text.trim(),
        teacher: _teacher.text.trim(),
        start: _start,
        end: _end,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const days = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag'];
    Widget field(TextEditingController c, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: c,
        decoration: InputDecoration(labelText: label),
      ),
    );
    return AlertDialog(
      title: Text(widget.old == null ? 'Eigene Stunde' : 'Stunde ändern'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            field(_name, 'Fach'),
            field(_room, 'Raum'),
            field(_teacher, 'Lehrkraft'),
            DropdownButton<int>(
              isExpanded: true,
              value: _weekday,
              items: [
                for (var i = 0; i < days.length; i++)
                  DropdownMenuItem(value: i + 1, child: Text(days[i])),
              ],
              onChanged: (v) => setState(() => _weekday = v ?? _weekday),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => _pick(true),
                  child: Text('Von ${clock(_start)}'),
                ),
                TextButton(
                  onPressed: () => _pick(false),
                  child: Text('Bis ${clock(_end)}'),
                ),
              ],
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        TextButton(onPressed: _save, child: const Text('Speichern')),
      ],
    );
  }
}
