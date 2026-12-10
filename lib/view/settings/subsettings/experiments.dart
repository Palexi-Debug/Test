import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/applets/calendar/calendar_new_view.dart'
    show newCalendarUiKey;
import 'package:lanis/applets/timetable/student/student_timetable_settings_new.dart'
    show newTimetableSettingsKey;
import 'package:lanis/applets/substitutions/teacher_note.dart'
    show teacherNotesKey;
import 'package:lanis/view/settings/settings_page_builder.dart';
import 'package:liblanis/liblanis.dart';

/// Experimente: neue Funktionen zum Ausprobieren, standardmäßig aus.
/// Enthält: Stundenplan anpassen, Kalender, Lehrer-Notizen.
class ExperimentsSettings extends ConsumerSettingsColours {
  final bool showBackButton;
  const ExperimentsSettings({super.key, this.showBackButton = true});

  @override
  ConsumerState<ExperimentsSettings> createState() =>
      _ExperimentsSettingsState();
}

class _ExperimentsSettingsState
    extends ConsumerSettingsColoursState<ExperimentsSettings> {
  @override
  Widget build(BuildContext context) {
    final shared = ref.watch(sharedOverAccountSettingsProvider);
    final scheme = Theme.of(context).colorScheme;
    return SettingsPage(
      backgroundColor: backgroundColor,
      title: const Text('Experimente'),
      showBackButton: widget.showBackButton,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16.0),
      children: [
        Text(
          'Neue Funktionen zum Ausprobieren. Sie sind standardmäßig aus und '
          'können sich noch ändern.',
          style: Theme.of(context).textTheme.bodySmall!.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.edit_calendar_rounded),
          title: const Text('Neues Menü „Stundenplan anpassen“'),
          subtitle: const Text(
            'Übersichtlicher: eigene Stunden als Karten, Uhrzeit-Auswahl mit '
            'Zusammenfassung, ausgeblendete Stunden mit „Einblenden“. '
            'Aus = klassisches Menü.',
          ),
          value: shared.getString(newTimetableSettingsKey) == '1',
          onChanged: (v) {
            shared.setString(newTimetableSettingsKey, v ? '1' : '0');
            setState(() {});
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.calendar_month_rounded),
          title: const Text('Neuer Kalender'),
          subtitle: const Text(
            'Reiter „Agenda“ (Termine nach Tagen ab heute) und „Monat“ mit '
            'Tagesliste, Suche und „Heute“-Knopf. Aus = klassischer Kalender.',
          ),
          value: shared.getString(newCalendarUiKey) == '1',
          onChanged: (v) {
            shared.setString(newCalendarUiKey, v ? '1' : '0');
            setState(() {});
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.edit_note_rounded),
          title: const Text('Lehrer-Notizen'),
          subtitle: const Text(
            'In der Kürzel-Ansicht eines Lehrers (Tipp auf ein unterstrichenes '
            'Kürzel im Vertretungsplan) eine Notiz schreiben: tippen oder mit '
            'dem Stift zeichnen. Bleibt auf dem Gerät.',
          ),
          value: shared.getString(teacherNotesKey) == '1',
          onChanged: (v) {
            shared.setString(teacherNotesKey, v ? '1' : '0');
            setState(() {});
          },
        ),
      ],
    );
  }
}
