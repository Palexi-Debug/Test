import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:lanis/utils/crash_reporter.dart';
import 'package:lanis/utils/logger.dart';

/// Absturz-Schutz für Teile, die in nativen Plugins abstürzen können (Garmin,
/// Wear-Verbindung): Vor dem Aufruf wird eine Markierung geschrieben, danach
/// gelöscht. Steht sie beim nächsten Start noch da, ist die App genau dort
/// abgestürzt, und der Teil wird abgeschaltet statt jedes Mal wieder zu
/// crashen.
Future<File?> _flag(String name) async {
  try {
    final d = await getApplicationSupportDirectory();
    return File('${d.path}/guard_$name.flag');
  } catch (_) {
    return null;
  }
}

/// Führt [job] mit Markierung aus. Der Log wird vorher sofort gesichert.
Future<T> crashGuard<T>(String name, Future<T> Function() job) async {
  final f = await _flag(name);
  try {
    await f?.writeAsString('1', flush: true);
  } catch (_) {}
  logger.i('Schutz: "$name" startet');
  CrashReporter.instance.flushLog();
  try {
    return await job();
  } finally {
    try {
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
  }
}

bool _checked = false;

/// Einmal pro Start: Namen der Teile, bei denen die App zuletzt abgestürzt
/// ist. Die Markierungen werden dabei gelöscht.
Future<List<String>> crashGuardTripped(List<String> names) async {
  if (_checked) return const [];
  _checked = true;
  final out = <String>[];
  for (final n in names) {
    try {
      final f = await _flag(n);
      if (f != null && await f.exists()) {
        await f.delete();
        out.add(n);
        logger.e('Schutz: Absturz in "$n" beim letzten Start erkannt');
      }
    } catch (_) {}
  }
  return out;
}
