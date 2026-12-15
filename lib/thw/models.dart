class StatusOption {
  final String value;
  final String label;
  const StatusOption(this.value, this.label);

  Map<String, dynamic> toJson() => {'v': value, 'l': label};
  factory StatusOption.fromJson(Map<String, dynamic> j) =>
      StatusOption(j['v'] as String, j['l'] as String);
}

class Termin {
  final String id;
  final String datum;
  final String uhrzeit;
  final String titel;
  final String? link;
  final bool markiert;
  final List<StatusOption> options;
  final String? status;
  final String bemerkung;

  const Termin({
    required this.id,
    required this.datum,
    required this.uhrzeit,
    required this.titel,
    this.link,
    this.markiert = false,
    this.options = const [],
    this.status,
    this.bemerkung = '',
  });

  /// Nur Zeilen mit Auswahlfeld lassen sich zu-/absagen.
  bool get editable => options.isNotEmpty;

  Termin copyWith({String? status, String? bemerkung}) => Termin(
        id: id,
        datum: datum,
        uhrzeit: uhrzeit,
        titel: titel,
        link: link,
        markiert: markiert,
        options: options,
        status: status ?? this.status,
        bemerkung: bemerkung ?? this.bemerkung,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'datum': datum,
        'uhrzeit': uhrzeit,
        'titel': titel,
        'link': link,
        'markiert': markiert,
        'options': options.map((o) => o.toJson()).toList(),
        'status': status,
        'bemerkung': bemerkung,
      };

  factory Termin.fromJson(Map<String, dynamic> j) => Termin(
        id: j['id'] as String,
        datum: j['datum'] as String,
        uhrzeit: j['uhrzeit'] as String,
        titel: j['titel'] as String,
        link: j['link'] as String?,
        markiert: j['markiert'] as bool? ?? false,
        options: ((j['options'] as List?) ?? const [])
            .map((o) => StatusOption.fromJson(o as Map<String, dynamic>))
            .toList(),
        status: j['status'] as String?,
        bemerkung: j['bemerkung'] as String? ?? '',
      );
}

class Dienstplan {
  final List<Termin> termine;
  final String? csrfToken;
  final String? userName;
  final DateTime stand;

  const Dienstplan({
    required this.termine,
    required this.stand,
    this.csrfToken,
    this.userName,
  });

  Dienstplan copyWith({List<Termin>? termine}) => Dienstplan(
        termine: termine ?? this.termine,
        csrfToken: csrfToken,
        userName: userName,
        stand: stand,
      );

  Map<String, dynamic> toJson() => {
        'termine': termine.map((t) => t.toJson()).toList(),
        'csrf': csrfToken,
        'user': userName,
        'stand': stand.toIso8601String(),
      };

  factory Dienstplan.fromJson(Map<String, dynamic> j) => Dienstplan(
        termine: (j['termine'] as List)
            .map((t) => Termin.fromJson(t as Map<String, dynamic>))
            .toList(),
        csrfToken: j['csrf'] as String?,
        userName: j['user'] as String?,
        stand: DateTime.parse(j['stand'] as String),
      );
}
