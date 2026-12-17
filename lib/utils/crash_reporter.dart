import 'dart:io';
import 'dart:ui';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/logger.dart';
import 'updater.dart' show currentBuildId;

/// Fängt Abstürze ab und bietet an, einen Fehlerbericht zu teilen.
/// - Dart-Fehler: Fenster "Log teilen"
/// - Harter Absturz (App wurde beendet): beim nächsten Start Hinweis mit dem
///   zuletzt gesicherten Log. Nach einem Update gibt es keinen Fehlalarm.
class CrashReporter with WidgetsBindingObserver {
  CrashReporter._();
  static final CrashReporter instance = CrashReporter._();

  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
  File? _flag;
  File? _logFile;
  bool _crashedLast = false;
  String? _pendingError;
  DateTime? _lastShown;

  Future<void> init() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _flag = File('${dir.path}/session.flag');
      _logFile = File('${dir.path}/session_log.txt');
      if (await _flag!.exists()) {
        final s = (await _flag!.readAsString()).trim();
        // Nur dieselbe Version zählt als Absturz (sonst war es ein Update).
        _crashedLast = s == 'running:$currentBuildId';
      }
      await _flag!.writeAsString('running:$currentBuildId');
    } catch (_) {}

    WidgetsBinding.instance.addObserver(this);
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      _record('${details.exceptionAsString()}\n${details.stack}');
      previous?.call(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      _record('$error\n$stack');
      return true;
    };
    AppLog.add('Start, Build $currentBuildId');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _flag?.writeAsString('clean').catchError((_) => _flag!);
      _saveLog();
    } else if (state == AppLifecycleState.resumed) {
      _flag?.writeAsString('running:$currentBuildId').catchError((_) => _flag!);
    }
  }

  Future<void> _saveLog() async {
    try {
      await _logFile?.writeAsString(AppLog.dump());
    } catch (_) {}
  }

  bool _ignorable(String text) {
    final t = text.toLowerCase();
    return t.contains('socketexception') ||
        t.contains('timeoutexception') ||
        t.contains('handshakeexception') ||
        t.contains('dioexception') ||
        t.contains('thwofflineexception') ||
        t.contains('missingpluginexception');
  }

  void _record(String text) {
    AppLog.add('FEHLER: ${text.split('\n').first}');
    _saveLog();
    if (_ignorable(text)) return;
    final now = DateTime.now();
    if (_lastShown != null && now.difference(_lastShown!) < const Duration(minutes: 5)) {
      return;
    }
    _lastShown = now;
    _pendingError = text;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showDialog(
        title: 'Ein Fehler ist aufgetreten',
        text: 'Du kannst den Bericht teilen, damit der Fehler behoben werden kann.'));
  }

  /// Nach dem Start aufrufen: zeigt den Hinweis nach hartem Absturz.
  Future<void> showPendingIfAny() async {
    if (!_crashedLast) return;
    _crashedLast = false;
    String saved = '';
    try {
      if (_logFile != null && await _logFile!.exists()) {
        saved = await _logFile!.readAsString();
      }
    } catch (_) {}
    _pendingError = 'Die App wurde unerwartet beendet.\n\nLetztes Log:\n$saved';
    await _showDialog(
        title: 'Die App ist abgestürzt',
        text: 'Möchtest du den Bericht teilen? Er enthält das letzte Log und die Gerätedaten.');
  }

  Future<void> _showDialog({required String title, required String text}) async {
    final ctx = navigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    await showDialog<void>(
      context: ctx,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Schließen')),
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              shareReport();
            },
            child: const Text('Log teilen'),
          ),
        ],
      ),
    );
  }

  /// Bericht (Fehler, Gerät, Build, Log) als Textdatei teilen.
  Future<void> shareReport() async {
    String device = '';
    try {
      final i = await DeviceInfoPlugin().androidInfo;
      device = '${i.manufacturer} ${i.model}, Android ${i.version.release} (SDK ${i.version.sdkInt})';
    } catch (_) {}
    final report = StringBuffer()
      ..writeln('THW Jugend App, Build $currentBuildId')
      ..writeln('Gerät: $device')
      ..writeln('Zeit: ${DateTime.now()}')
      ..writeln()
      ..writeln(_pendingError ?? '(kein Fehler gespeichert)')
      ..writeln()
      ..writeln('--- Log ---')
      ..writeln(AppLog.dump());
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/thw-fehlerbericht.txt');
      await f.writeAsString(report.toString());
      await Share.shareXFiles([XFile(f.path, mimeType: 'text/plain')],
          subject: 'THW Jugend Fehlerbericht');
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: report.toString()));
    }
  }
}
