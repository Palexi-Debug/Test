import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:watch_connectivity/watch_connectivity.dart';
import 'package:lanis/utils/logger.dart';
import 'package:lanis/utils/updater.dart';

/// Uhr-Update über das Handy: Das Handy lädt die Uhr-APK aus dem Release und
/// schickt sie in kleinen Stücken (Nachrichten der Wear-Verbindung) an die
/// Uhr. Die Uhr setzt sie zusammen, prüft die Prüfsumme und öffnet den
/// Installer. Jedes Stück wird einzeln bestätigt, verlorene werden neu gesendet.
const watchApkKind = 'schulportal-apk-v1';
const _ackKind = 'schulportal-apk-ack-v1';

/// Größe eines Stücks (roh). Als Base64 ca. 55 KB, unter dem Nachrichtenlimit.
const _chunkSize = 40 * 1024;

const _screenChannel = MethodChannel('de.palexi.schulportal/screen');

/// Bildschirm anlassen (während der Übertragung), Fehler werden ignoriert.
Future<void> keepScreenOn(bool on) async {
  try {
    await _screenChannel.invokeMethod('keepOn', {'on': on});
  } catch (_) {}
}

/// Ist die App mit diesem Paketnamen installiert? (null = unbekannt)
Future<bool?> isAppInstalled(String package) async {
  try {
    return await _screenChannel.invokeMethod<bool>('isInstalled', {
      'package': package,
    });
  } catch (_) {
    return null;
  }
}

// ===========================================================================
// Handy (Sender)
// ===========================================================================

class _AckWaiter {
  final StreamSubscription<Map<String, dynamic>> _sub;
  final List<Map<String, dynamic>> _buffer = [];
  Completer<void>? _wake;

  _AckWaiter(Stream<Map<String, dynamic>> stream)
    : _sub = stream.listen(null) {
    _sub.onData((m) {
      if (m['kind'] != _ackKind) return;
      _buffer.add(m);
      final w = _wake;
      if (w != null && !w.isCompleted) w.complete();
    });
  }

  /// Wartet auf eine Bestätigung mit passender "op"; null bei Zeitüberschreitung.
  Future<Map<String, dynamic>?> expect(String op, Duration timeout) async {
    final end = DateTime.now().add(timeout);
    while (true) {
      final i = _buffer.indexWhere((m) => m['op'] == op);
      if (i >= 0) return _buffer.removeAt(i);
      final left = end.difference(DateTime.now());
      if (left <= Duration.zero) return null;
      _wake = Completer<void>();
      await _wake!.future.timeout(left, onTimeout: () {});
    }
  }

  void clear() => _buffer.clear();

  Future<void> close() => _sub.cancel();
}

String _two(int v) => v.toString().padLeft(2, '0');

Future<File?> _downloadWearApk(
  UpdateInfo info,
  String abi,
  void Function(double) onProgress,
) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/schulportal-wear-${info.build}-$abi.apk');
  if (await file.exists() &&
      (info.size <= 0 ? await file.length() > 0 : await file.length() == info.size)) {
    onProgress(1);
    return file;
  }
  final part = File('${file.path}.part');
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      if (await part.exists()) await part.delete();
      await Dio().download(
        info.apkUrl,
        part.path,
        onReceiveProgress: (r, t) {
          if (t > 0) onProgress(r / t);
        },
      );
      final len = await part.length();
      if (info.size <= 0 ? len > 0 : len == info.size) {
        if (await file.exists()) await file.delete();
        await part.rename(file.path);
        return file;
      }
    } catch (_) {}
  }
  return null;
}

/// Handy: lädt die neueste Uhr-APK und sendet sie an die Uhr.
/// [onStatus] bekommt Text und Fortschritt (0–1 oder null).
/// Gibt eine Meldung zurück (Erfolg oder Fehler).
Future<String> sendWearUpdateToWatch(
  void Function(String status, double? progress) onStatus,
) async {
  final watch = WatchConnectivity();
  _AckWaiter? waiter;
  try {
    if (!await watch.isPaired) return 'Keine gekoppelte Uhr gefunden.';

    waiter = _AckWaiter(watch.messageStream);

    // 1. Uhr fragen: Prozessor und installierte Version.
    onStatus('Suche die Uhr …', null);
    Map<String, dynamic>? hello;
    for (var i = 0; i < 3 && hello == null; i++) {
      try {
        await watch.sendMessage({'kind': watchApkKind, 'op': 'hello'});
      } catch (_) {}
      hello = await waiter.expect('hello', const Duration(seconds: 8));
    }
    if (hello == null) {
      return 'Keine Antwort von der Uhr. Öffne dort die Schulportal-App '
          '(Seite mit dem Versionstext ganz unten) und versuche es noch '
          'einmal. Bluetooth muss an sein.';
    }
    final abi = (hello['abi'] ?? 'arm64').toString() == 'arm32'
        ? 'arm32'
        : 'arm64';
    final watchBuild = int.tryParse('${hello['build']}') ?? 0;

    // 2. Neueste Uhr-APK suchen.
    onStatus('Suche das neueste Uhr-Update …', null);
    final check = await checkForUpdate(
      wear: true,
      abi: abi,
      ignoreInstalled: true,
    );
    final info = check.info;
    if (info == null) {
      return 'Das Update konnte nicht gefunden werden. Bist du online?';
    }
    if (watchBuild > 0 && info.build <= watchBuild) {
      return 'Die Uhr ist schon aktuell (Build $watchBuild).';
    }

    // 3. Auf dem Handy herunterladen.
    onStatus('Lade Build ${info.build} für die Uhr …', 0);
    final file = await _downloadWearApk(
      info,
      abi,
      (p) => onStatus('Lade Build ${info.build} für die Uhr …', p),
    );
    if (file == null) {
      return 'Download unvollständig. Bitte mit stabiler Verbindung erneut '
          'versuchen.';
    }
    final bytes = await file.readAsBytes();
    final sha = sha256.convert(bytes).toString();
    final total = (bytes.length / _chunkSize).ceil();

    // 4. Übertragung starten.
    await keepScreenOn(true);
    onStatus('Übertrage zur Uhr …', 0);
    waiter.clear();
    Map<String, dynamic>? startAck;
    for (var i = 0; i < 3 && startAck == null; i++) {
      try {
        await watch.sendMessage({
          'kind': watchApkKind,
          'op': 'start',
          'build': info.build,
          'size': bytes.length,
          'chunks': total,
          'sha': sha,
        });
      } catch (_) {}
      startAck = await waiter.expect('start', const Duration(seconds: 10));
    }
    if (startAck == null || startAck['ok'] != true) {
      return 'Die Uhr hat die Übertragung nicht angenommen. '
          '${startAck?['error'] ?? 'Keine Antwort.'}';
    }

    // 5. Stücke senden, jedes wird bestätigt.
    var next = 0;
    var fails = 0;
    final started = DateTime.now();
    while (next < total) {
      final from = next * _chunkSize;
      final to = min(bytes.length, from + _chunkSize);
      try {
        await watch.sendMessage({
          'kind': watchApkKind,
          'op': 'chunk',
          'i': next,
          'd': base64Encode(Uint8List.sublistView(bytes, from, to)),
        });
      } catch (_) {
        fails++;
        if (fails > 8) {
          return 'Verbindung zur Uhr verloren (bei ${next * 100 ~/ total} %). '
              'Bitte noch einmal senden.';
        }
        await Future<void>.delayed(const Duration(seconds: 1));
        continue;
      }
      final ack = await waiter.expect('chunk', const Duration(seconds: 8));
      if (ack == null) {
        fails++;
        if (fails > 8) {
          return 'Die Uhr antwortet nicht mehr (bei ${next * 100 ~/ total} %). '
              'Lass auf der Uhr die Schulportal-App geöffnet und sende noch '
              'einmal.';
        }
        continue;
      }
      if (ack['ok'] != true) {
        return 'Die Uhr hat die Übertragung abgebrochen: '
            '${ack['error'] ?? 'unbekannter Fehler'}';
      }
      final n = (ack['next'] as num?)?.toInt() ?? next + 1;
      if (n != next + 1) fails++;
      if (n > next) fails = 0;
      next = n.clamp(0, total);
      final elapsed = DateTime.now().difference(started).inSeconds;
      final rest = next == 0
          ? 0
          : (elapsed * (total - next) / next).round();
      onStatus(
        'Übertrage zur Uhr … ${next * 100 ~/ total} % '
        '(noch ca. ${rest ~/ 60}:${_two(rest % 60)} min)',
        next / total,
      );
    }

    // 6. Abschluss: Uhr prüft die Prüfsumme und öffnet den Installer.
    onStatus('Uhr prüft die Datei …', 1);
    Map<String, dynamic>? endAck;
    for (var i = 0; i < 3 && endAck == null; i++) {
      try {
        await watch.sendMessage({'kind': watchApkKind, 'op': 'end'});
      } catch (_) {}
      endAck = await waiter.expect('end', const Duration(seconds: 25));
    }
    if (endAck == null) {
      return 'Alles gesendet, aber die Uhr hat nicht bestätigt. Schau auf der '
          'Uhr nach, ob „Installieren“ angeboten wird.';
    }
    if (endAck['ok'] != true) {
      return 'Die Datei kam beschädigt an: ${endAck['error'] ?? ''} '
          'Bitte noch einmal senden.';
    }
    return 'Build ${info.build} ist auf der Uhr angekommen. Bestätige dort '
        'die Installation.';
  } catch (e, s) {
    logger.e('Uhr-Update senden: $e', stackTrace: s);
    return 'Senden an die Uhr ist fehlgeschlagen.';
  } finally {
    await keepScreenOn(false);
    try {
      await waiter?.close();
    } catch (_) {}
  }
}

// ===========================================================================
// Uhr (Empfänger)
// ===========================================================================

enum ApkPhase { idle, receiving, ready, error }

class ApkState {
  final ApkPhase phase;
  final int build;
  final double progress;
  final String message;
  const ApkState(
    this.phase, {
    this.build = 0,
    this.progress = 0,
    this.message = '',
  });
}

class WatchApkReceiver {
  WatchApkReceiver._();
  static final WatchApkReceiver instance = WatchApkReceiver._();

  final ValueNotifier<ApkState> state = ValueNotifier(
    const ApkState(ApkPhase.idle),
  );

  File? _file;
  int _next = 0;
  int _size = 0;
  int _chunks = 0;
  int _build = 0;
  String _sha = '';
  Future<void> _queue = Future<void>.value();

  /// Uhr: Nachricht vom Handy verarbeiten (nacheinander, in Reihenfolge).
  void handle(Map<String, dynamic> m, WatchConnectivity watch) {
    _queue = _queue.then((_) => _handle(m, watch)).catchError((Object e) {
      logger.e('Uhr-Update empfangen: $e');
    });
  }

  Future<void> _ack(
    WatchConnectivity watch,
    String op,
    Map<String, dynamic> extra,
  ) async {
    try {
      await watch.sendMessage({'kind': _ackKind, 'op': op, ...extra});
    } catch (_) {}
  }

  Future<void> _handle(Map<String, dynamic> m, WatchConnectivity watch) async {
    final op = m['op'];
    switch (op) {
      case 'hello':
        var abi = 'arm64';
        try {
          final abis = (await DeviceInfoPlugin().androidInfo).supportedAbis;
          abi = abis.contains('arm64-v8a') ? 'arm64' : 'arm32';
        } catch (_) {}
        await _ack(watch, 'hello', {
          'ok': true,
          'abi': abi,
          'build': currentBuildId,
        });
      case 'start':
        try {
          final dir = await getTemporaryDirectory();
          final f = File('${dir.path}/phone-update.apk');
          if (await f.exists()) await f.delete();
          await f.create();
          _file = f;
          _next = 0;
          _size = (m['size'] as num).toInt();
          _chunks = (m['chunks'] as num).toInt();
          _build = (m['build'] as num).toInt();
          _sha = (m['sha'] ?? '').toString();
          state.value = ApkState(ApkPhase.receiving, build: _build);
          await keepScreenOn(true);
          await _ack(watch, 'start', {'ok': true, 'next': 0});
        } catch (e) {
          state.value = ApkState(ApkPhase.error, message: 'Start fehlgeschlagen');
          await _ack(watch, 'start', {'ok': false, 'error': '$e'});
        }
      case 'chunk':
        final f = _file;
        if (f == null) {
          await _ack(watch, 'chunk', {'ok': false, 'error': 'Kein Start'});
          return;
        }
        final i = (m['i'] as num).toInt();
        if (i == _next) {
          try {
            await f.writeAsBytes(
              base64Decode(m['d'] as String),
              mode: FileMode.append,
            );
            _next++;
            state.value = ApkState(
              ApkPhase.receiving,
              build: _build,
              progress: _chunks == 0 ? 0 : _next / _chunks,
            );
          } catch (e) {
            state.value = const ApkState(
              ApkPhase.error,
              message: 'Speichern fehlgeschlagen (Platz?)',
            );
            await keepScreenOn(false);
            await _ack(watch, 'chunk', {
              'ok': false,
              'error': 'Speichern fehlgeschlagen',
            });
            return;
          }
        }
        // Doppelte/verspätete Stücke: nur sagen, welches als nächstes fehlt.
        await _ack(watch, 'chunk', {'ok': true, 'next': _next});
      case 'end':
        final f = _file;
        await keepScreenOn(false);
        if (f == null || _next != _chunks) {
          state.value = const ApkState(
            ApkPhase.error,
            message: 'Übertragung unvollständig',
          );
          await _ack(watch, 'end', {'ok': false, 'error': 'unvollständig'});
          return;
        }
        final len = await f.length();
        final sha = (await sha256.bind(f.openRead()).first).toString();
        if (len != _size || (_sha.isNotEmpty && sha != _sha)) {
          state.value = const ApkState(
            ApkPhase.error,
            message: 'Datei beschädigt, bitte erneut senden',
          );
          await _ack(watch, 'end', {'ok': false, 'error': 'Prüfsumme'});
          return;
        }
        state.value = ApkState(ApkPhase.ready, build: _build, progress: 1);
        await _ack(watch, 'end', {'ok': true});
        await install();
    }
  }

  /// Installer für die empfangene APK öffnen.
  Future<void> install() async {
    final f = _file;
    if (f == null || !await f.exists()) return;
    try {
      final r = await OpenFile.open(
        f.path,
        type: 'application/vnd.android.package-archive',
      );
      if (r.type != ResultType.done) {
        state.value = ApkState(
          ApkPhase.ready,
          build: _build,
          progress: 1,
          message: 'Installer konnte nicht starten: ${r.message}',
        );
      }
    } catch (_) {}
  }
}
