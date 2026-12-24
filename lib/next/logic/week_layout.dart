import 'school_day.dart';

/// Stunde mit Spalte innerhalb eines Tages (für gleichzeitige Stunden).
class Placed {
  final DayLesson lesson;
  final int lane;

  /// So viele Spalten teilen sich diese Zeit.
  final int lanes;
  const Placed(this.lesson, this.lane, this.lanes);
}

/// Legt sich überschneidende Stunden nebeneinander.
List<Placed> placeLessons(List<DayLesson> lessons) {
  final sorted = [...lessons]..sort((a, b) => a.start.compareTo(b.start));
  final result = <Placed>[];
  var group = <(DayLesson, int)>[];
  var laneEnds = <int>[];
  var groupEnd = 0;

  void close() {
    for (final (lesson, lane) in group) {
      result.add(Placed(lesson, lane, laneEnds.length));
    }
    group = [];
    laneEnds = [];
  }

  for (final l in sorted) {
    if (group.isNotEmpty && l.start >= groupEnd) close();
    var lane = laneEnds.indexWhere((end) => end <= l.start);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(l.end);
    } else {
      laneEnds[lane] = l.end;
    }
    group.add((l, lane));
    if (group.length == 1 || l.end > groupEnd) groupEnd = l.end;
  }
  close();
  return result;
}
