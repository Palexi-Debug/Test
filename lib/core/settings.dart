import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Einfacher Einstellungsspeicher (Schlüssel/Wert als Text, in einer Datei).
/// Alles Lesen ist synchron, Schreiben wird gebündelt im Hintergrund erledigt.
class ThwSettings {
  ThwSettings._();
  static final ThwSettings instance = ThwSettings._();

  final Map<String, String> _m = {};
  File? _file;
  Timer? _timer;

  /// Wird erhöht, wenn sich das Aussehen ändert (Farben, Theme, Schrift ...).
  final ValueNotifier<int> themeRevision = ValueNotifier<int>(0);

  Future<void> load() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _file = File('${dir.path}/settings.json');
      if (await _file!.exists()) {
        final data = jsonDecode(await _file!.readAsString());
        if (data is Map) {
          data.forEach((k, v) => _m[k.toString()] = v.toString());
        }
      }
    } catch (_) {}
  }

  String? getString(String key) => _m[key];
  bool getBool(String key, {bool def = false}) =>
      _m.containsKey(key) ? _m[key] == '1' : def;
  double getDouble(String key, double def) =>
      double.tryParse(_m[key] ?? '') ?? def;
  int getInt(String key, int def) => int.tryParse(_m[key] ?? '') ?? def;

  void setString(String key, String value) {
    _m[key] = value;
    _scheduleSave();
  }

  void setBool(String key, bool value) => setString(key, value ? '1' : '0');

  void remove(String key) {
    _m.remove(key);
    _scheduleSave();
  }

  void removeWhere(bool Function(String key) test) {
    _m.removeWhere((k, _) => test(k));
    _scheduleSave();
  }

  /// Aussehen hat sich geändert: App baut das Theme neu (gebündelt).
  void bumpTheme() => themeRevision.value++;

  void _scheduleSave() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () async {
      try {
        await _file?.writeAsString(jsonEncode(_m));
      } catch (_) {}
    });
  }
}
