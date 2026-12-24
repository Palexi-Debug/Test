import 'package:flutter_test/flutter_test.dart';
import 'package:lanis/next/logic/board_layout.dart';
import 'package:lanis/next/logic/plan_edits.dart';
import 'package:lanis/next/logic/school_day.dart';
import 'package:lanis/next/logic/week_layout.dart';
import 'package:liblanis/liblanis.dart';

TimetableSubject subject(String name, int hour) => TimetableSubject(
  id: name,
  name: name,
  raum: 'R1',
  lehrer: 'ABC',
  badge: null,
  duration: 1,
  startTime: SphTimeOfDay(hour: hour, minute: 0),
  endTime: SphTimeOfDay(hour: hour, minute: 45),
  stunde: hour - 7,
);

TimeTableRow row(int hour) => TimeTableRow(
  TimeTableRowType.lesson,
  SphTimeOfDay(hour: hour, minute: 0),
  SphTimeOfDay(hour: hour, minute: 45),
  '${hour - 7}. Stunde',
  hour - 8,
);

void main() {
  // Montag
  final monday = DateTime(2026, 1, 5);
  final table = TimeTable(
    planForOwn: [
      [subject('Mathe', 8), subject('Deutsch', 9)],
      [],
    ],
    hours: [row(8), row(9)],
  );

  group('Schultag', () {
    test('Ausfall wird markiert und zählt nicht als nächste Stunde', () {
      final subs = SubstitutionPlan(
        days: [
          SubstitutionDay(
            parsedDate: '05.01.2026',
            substitutions: [
              Substitution(
                tag: '05.01.2026',
                tag_en: '2026-01-05',
                stunde: '1',
                fach: 'Mathe',
                art: 'Entfall',
              ),
            ],
          ),
        ],
      );
      final lessons = lessonsForDay(
        timetable: table,
        subs: subs,
        date: monday,
      );
      expect(lessons.map((l) => l.cancelled), [true, false]);
      expect(nowAndNext(lessons, 7 * 60).next?.name, 'Deutsch');
    });

    test('leerer Tag und Wochenende', () {
      expect(
        lessonsForDay(timetable: table, subs: null, date: DateTime(2026, 1, 6)),
        isEmpty,
      );
      expect(
        lessonsForDay(timetable: table, subs: null, date: DateTime(2026, 1, 10)),
        isEmpty,
      );
    });

    test('am Wochenende wird die nächste Woche gezeigt', () {
      expect(shownWeekStart(DateTime(2026, 1, 10)), DateTime(2026, 1, 12));
      expect(shownWeekStart(DateTime(2026, 1, 9)), monday);
    });
  });

  group('Eigene Änderungen', () {
    const custom = CustomLesson(
      weekday: 1,
      name: 'AG',
      start: 14 * 60,
      end: 15 * 60,
    );

    test('ausgeblendet verschwindet, eigene Stunde kommt dazu', () {
      final edits = PlanEdits(
        hiddenSlots: {PlanEdits.slotKey(1, 8 * 60, 'Mathe')},
        custom: const [custom],
      );
      final lessons = lessonsForDay(
        timetable: table,
        subs: null,
        date: monday,
        edits: edits,
      );
      expect(lessons.map((l) => l.name), ['Deutsch', 'AG']);
    });

    test('alles ausgeblendet lässt eigene Stunden stehen', () {
      const edits = PlanEdits(
        hiddenSubjects: {'Mathe', 'Deutsch'},
        custom: [custom],
      );
      final lessons = lessonsForDay(
        timetable: table,
        subs: null,
        date: monday,
        edits: edits,
      );
      expect(lessons.single.custom, isNotNull);
    });

    test('Speichern und Laden', () {
      final edits = const PlanEdits(
        hiddenSubjects: {'Sport'},
        custom: [custom],
      ).setColor('Mathe', 0xFF112233);
      expect(PlanEdits.decode(edits.encode()).encode(), edits.encode());
      expect(PlanEdits.decode('kaputt').custom, isEmpty);
    });
  });

  group('Wochenansicht', () {
    DayLesson at(String name, int start, int end) =>
        DayLesson(name: name, start: start, end: end);

    test('gleichzeitige Stunden stehen nebeneinander', () {
      final placed = placeLessons([
        at('A', 480, 570),
        at('B', 500, 545),
        at('C', 545, 590),
        at('D', 600, 645),
      ]);
      expect(
        [for (final p in placed) (p.lesson.name, p.lane, p.lanes)],
        [('A', 0, 2), ('B', 1, 2), ('C', 1, 2), ('D', 0, 1)],
      );
    });

    test('leerer Tag', () {
      expect(placeLessons(const []), isEmpty);
    });
  });

  group('Brett', () {
    test('Standard: Verknüpfungen zu viert in einer Reihe', () {
      final row = BoardLayout.standard.pack().where((s) => s.y == 4).toList();
      expect(row.length, 4);
      expect(
        BoardLayout.standard.resize(TileKind.now, 1, 2).tiles.first.width,
        minTileWidth,
      );
    });

    test('Kacheln überlappen nicht', () {
      final layout = BoardLayout.standard
          .resize(TileKind.now, 2, 3)
          .resize(TileKind.substitutions, 2, 2);
      final cells = <(int, int)>{};
      for (final s in layout.pack()) {
        for (var x = s.x; x < s.x + s.tile.width; x++) {
          for (var y = s.y; y < s.y + s.tile.height; y++) {
            expect(x, lessThan(boardColumns));
            expect(cells.add((x, y)), isTrue);
          }
        }
      }
    });

    test('Größe bleibt in den Grenzen', () {
      final tile = BoardLayout.standard.resize(TileKind.now, 99, 0).tiles.first;
      expect((tile.width, tile.height), (boardColumns, minTileHeight));
    });

    test('Speichern, Laden, Verschieben, Ausblenden', () {
      final layout = BoardLayout.standard
          .move(TileKind.today, TileKind.now)
          .setVisible(TileKind.now, false);
      final loaded = BoardLayout.decode(layout.encode());
      expect(loaded.encode(), layout.encode());
      expect(loaded.tiles.first.kind, TileKind.today);
      // "Stunden" ist von Haus aus und "Jetzt" hier ausgeblendet.
      expect(loaded.pack().length, TileKind.values.length - 2);
    });

    test('kaputte Daten ergeben das Standard-Brett', () {
      expect(
        BoardLayout.decode('kaputt').encode(),
        BoardLayout.standard.encode(),
      );
    });
  });
}
