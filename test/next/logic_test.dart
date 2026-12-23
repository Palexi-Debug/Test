import 'package:flutter_test/flutter_test.dart';
import 'package:lanis/next/logic/board_layout.dart';
import 'package:lanis/next/logic/school_day.dart';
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

  group('Brett', () {
    test('Kacheln überlappen nicht', () {
      final layout = BoardLayout.standard
          .resize(TileKind.now, 2, 3)
          .resize(TileKind.substitutions, 2, 2);
      final slots = layout.pack();
      expect((slots[0].x, slots[0].y), (0, 0));
      expect((slots[1].x, slots[1].y), (2, 0));
      expect((slots[2].x, slots[2].y), (0, 3));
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
      expect(loaded.pack().length, 2);
    });

    test('kaputte Daten ergeben das Standard-Brett', () {
      expect(
        BoardLayout.decode('kaputt').encode(),
        BoardLayout.standard.encode(),
      );
    });
  });
}
