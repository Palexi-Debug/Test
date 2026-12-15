import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'thw_client.dart';

/// Zugangsdaten (verschlüsselt) und der zuletzt geladene Dienstplan (Offline-Stand).
class ThwStorage {
  static const _storage = FlutterSecureStorage();

  static Future<({String user, String password})?> readCredentials() async {
    try {
      final u = await _storage.read(key: 'thw-user');
      final p = await _storage.read(key: 'thw-password');
      if (u == null || p == null) return null;
      return (user: u, password: p);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveCredentials(String user, String password) async {
    await _storage.write(key: 'thw-user', value: user);
    await _storage.write(key: 'thw-password', value: password);
  }

  static Future<void> clear() async {
    try {
      await _storage.delete(key: 'thw-user');
      await _storage.delete(key: 'thw-password');
      final f = await _cacheFile();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  static Future<File> _cacheFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/dienstplan.json');
  }

  static Future<void> saveDienstplan(Dienstplan plan) async {
    try {
      await (await _cacheFile()).writeAsString(encodeDienstplan(plan));
    } catch (_) {}
  }

  static Future<Dienstplan?> readDienstplan() async {
    try {
      final f = await _cacheFile();
      if (!await f.exists()) return null;
      return decodeDienstplan(await f.readAsString());
    } catch (_) {
      return null;
    }
  }
}
