import 'dart:convert';

/// Selbst angelegte Stunde, jede Woche am selben Wochentag.
class CustomLesson {
  /// 1 = Montag.
  final int weekday;
  final String name;
  final String room;
  final String teacher;

  /// Minuten seit Mitternacht.
  final int start;
  final int end;

  const CustomLesson({
    required this.weekday,
    required this.name,
    required this.start,
    required this.end,
    this.room = '',
    this.teacher = '',
  });

  Map<String, dynamic> toJson() => {
    'd': weekday,
    'n': name,
    'r': room,
    't': teacher,
    's': start,
    'e': end,
  };

  factory CustomLesson.fromJson(Map<String, dynamic> j) => CustomLesson(
    weekday: j['d'] as int,
    name: j['n'] as String,
    room: j['r'] as String,
    teacher: j['t'] as String,
    start: j['s'] as int,
    end: j['e'] as int,
  );
}

/// Eigene Änderungen am Stundenplan: Farben, Ausgeblendetes, eigene Stunden.
class PlanEdits {
  /// Fach -> ARGB-Farbe.
  final Map<String, int> colors;

  /// Einzelne Stunden, siehe [slotKey].
  final Set<String> hiddenSlots;
  final Set<String> hiddenSubjects;
  final List<CustomLesson> custom;

  const PlanEdits({
    this.colors = const {},
    this.hiddenSlots = const {},
    this.hiddenSubjects = const {},
    this.custom = const [],
  });

  static String slotKey(int weekday, int start, String subject) =>
      '$weekday|$start|$subject';

  bool isHidden(int weekday, int start, String subject) =>
      hiddenSubjects.contains(subject) ||
      hiddenSlots.contains(slotKey(weekday, start, subject));

  PlanEdits copyWith({
    Map<String, int>? colors,
    Set<String>? hiddenSlots,
    Set<String>? hiddenSubjects,
    List<CustomLesson>? custom,
  }) => PlanEdits(
    colors: colors ?? this.colors,
    hiddenSlots: hiddenSlots ?? this.hiddenSlots,
    hiddenSubjects: hiddenSubjects ?? this.hiddenSubjects,
    custom: custom ?? this.custom,
  );

  /// [color] null = wieder automatisch.
  PlanEdits setColor(String subject, int? color) {
    final map = {...colors};
    if (color == null) {
      map.remove(subject);
    } else {
      map[subject] = color;
    }
    return copyWith(colors: map);
  }

  String encode() => jsonEncode({
    'colors': colors,
    'slots': hiddenSlots.toList(),
    'subjects': hiddenSubjects.toList(),
    'custom': [for (final c in custom) c.toJson()],
  });

  static PlanEdits decode(String? source) {
    if (source == null || source.isEmpty) return const PlanEdits();
    try {
      final j = jsonDecode(source) as Map<String, dynamic>;
      return PlanEdits(
        colors: (j['colors'] as Map).cast<String, int>(),
        hiddenSlots: (j['slots'] as List).cast<String>().toSet(),
        hiddenSubjects: (j['subjects'] as List).cast<String>().toSet(),
        custom: [
          for (final c in j['custom'] as List)
            CustomLesson.fromJson(c as Map<String, dynamic>),
        ],
      );
    } catch (_) {
      return const PlanEdits();
    }
  }
}
