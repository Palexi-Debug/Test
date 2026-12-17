import 'package:flutter/foundation.dart';

import 'calendar.dart';
import 'models.dart';
import 'storage.dart';
import 'thw_client.dart';

/// Gemeinsame Daten für die Startseite (nächster Dienst, nächste Termine).
/// Zeigt zuerst den gespeicherten Stand und aktualisiert im Hintergrund.
class ThwData extends ChangeNotifier {
  ThwData._();
  static final ThwData instance = ThwData._();

  Dienstplan? plan;
  List<CalEvent> events = const [];
  DateTime? _lastRefresh;
  bool _busy = false;

  Future<void> loadCached() async {
    plan ??= await ThwStorage.readDienstplan();
    notifyListeners();
  }

  /// [force] ignoriert die 5-Minuten-Sperre.
  Future<void> refresh(ThwClient client, {bool force = false}) async {
    if (_busy) return;
    final last = _lastRefresh;
    if (!force && last != null && DateTime.now().difference(last) < const Duration(minutes: 5)) {
      return;
    }
    _busy = true;
    try {
      try {
        final p = await client.fetchDienstplan();
        plan = p;
        await ThwStorage.saveDienstplan(p);
      } on ThwLoginException {
        rethrow;
      } catch (_) {}
      try {
        events = await loadCalendar(client);
      } on ThwLoginException {
        rethrow;
      } catch (_) {}
      _lastRefresh = DateTime.now();
      notifyListeners();
    } finally {
      _busy = false;
    }
  }

  void clear() {
    plan = null;
    events = const [];
    _lastRefresh = null;
    notifyListeners();
  }
}
