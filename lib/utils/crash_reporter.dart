import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lanis/utils/logger.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const String _buildId = String.fromEnvironment(
  'BUILD_ID',
  defaultValue: 'dev',
);

/// Erkennt Abstürze und Fehler und zeigt danach ein Fenster zum Teilen des Logs
/// (ab Build 81 ohne Fehlalarm nach Updates; ab Build 82 mit Absturzgrund von Android).
///
/// - Unbehandelte Dart-/Flutter-Fehler werden sofort gemeldet (Netzwerkfehler
///   und Zeitüberschreitungen werden ignoriert, es ist nur ein Fenster pro
///   Fehlerart alle 5 Minuten).
/// - Harte Abstürze (App wird im Vordergrund beendet) erkennt eine Markierung:
///   beim nächsten Start steht sie noch auf "running", dann erscheint das
///   Fenster mit dem zuletzt gesicherten Log.
class CrashReporter with WidgetsBindingObserver {
  CrashReporter._();
  static final CrashReporter instance = CrashReporter._();

  GlobalKey<NavigatorState>? _navigatorKey;
  Directory? _dir;
  String? _pending;
  bool _pendingIsCrash = false;
  bool _dialogOpen = false;
  int _reshown = 0;
  DateTime? _lastShown;
  String? _lastSignature;
  Timer? _timer;
  int _lastLogLength = -1;
  int _retries = 0;

  static const _channel = MethodChannel('de.palexi.schulportal/screen');

  static const _reasons = {
    1: 'selbst beendet',
    2: 'vom System per Signal beendet',
    3: 'zu wenig Arbeitsspeicher',
    4: 'Absturz (Java/Kotlin)',
    5: 'Absturz (nativ)',
    6: 'App reagierte nicht (ANR)',
    7: 'Startfehler',
    8: 'Berechtigung geändert',
    9: 'zu hoher Ressourcenverbrauch',
    10: 'vom Nutzer beendet',
    11: 'vom Nutzer gestoppt',
    12: 'abhängiger Prozess beendet',
    13: 'anderer Grund',
    14: 'eingefroren',
    15: 'Paketstatus geändert',
    16: 'App aktualisiert',
  };

  /// Letzte Prozess-Enden laut Android (Grund, Signal, Beschreibung).
  Future<String> _exitInfoText() async {
    try {
      final list = await _channel.invokeMethod<List<Object?>>('exitInfo');
      if (list == null || list.isEmpty) return '';
      final b = StringBuffer();
      for (final raw in list) {
        final m = Map<String, Object?>.from(raw as Map);
        final reason = (m['reason'] as num?)?.toInt() ?? 0;
        final t = DateTime.fromMillisecondsSinceEpoch(
          (m['time'] as num?)?.toInt() ?? 0,
        ).toIso8601String();
        final desc = '${m['description']}';
        final name = _reasons[reason] ?? 'Grund $reason';
        b.writeln(
          '$t: $name (Signal/Status ${m['status']}, '
          'Wichtigkeit ${m['importance']})'
          '${desc.isEmpty ? '' : ' – $desc'}',
        );
        final tr = '${m['trace'] ?? ''}';
        if (tr.isNotEmpty) b.writeln(tr);
      }
      return b.toString();
    } catch (_) {
      return '';
    }
  }

  Future<String> _javaCrashText() async {
    try {
      return await _channel.invokeMethod<String>('javaCrash') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Zeigt die Spur auf einen Teil mit nativem Plugin: Schutz dafür einschalten.
  Future<void> _blameFromTrace(String trace) async {
    final t = trace.toLowerCase();
    final names = <String>[
      if (t.contains('garmin') || t.contains('connectiq')) 'garmin',
      if (t.contains('wearable') || t.contains('watch_connectivity') || t.contains('watchconnectivity')) 'wear',
    ];
    for (final n in names) {
      try {
        await File('${_dir!.path}/guard_$n.flag').writeAsString('1', flush: true);
      } catch (_) {}
    }
  }

  File get _flag => File('${_dir!.path}/session.flag');
  File get _sessionLog => File('${_dir!.path}/session_log.txt');
  File get _reportFile => File('${_dir!.path}/crash_report.txt');

  /// Einmal beim Start aufrufen (nach `WidgetsFlutterBinding.ensureInitialized`).
  Future<void> init({required GlobalKey<NavigatorState> navigatorKey}) async {
    _navigatorKey = navigatorKey;
    try {
      _dir = await getApplicationSupportDirectory();

      final exitText = await _exitInfoText();
      if (exitText.isNotEmpty) {
        logger.i('Letzte Prozess-Enden:\n$exitText');
      }
      final javaTrace = await _javaCrashText();
      if (javaTrace.isNotEmpty) {
        logger.e('Java-Absturzspur:\n$javaTrace');
        await _blameFromTrace(javaTrace);
      }
      String previous = '';
      if (await _flag.exists()) previous = (await _flag.readAsString()).trim();
      // Nur ein Absturz, wenn dieselbe Version zuletzt lief: ein Update oder
      // eine neue Installation beendet die App ebenfalls ohne "clean".
      if (previous == 'running:$_buildId') {
        final oldLog = await _sessionLog.exists()
            ? await _sessionLog.readAsString()
            : '';
        _pending = await _compose(
          'Die App wurde unerwartet beendet (Absturz).',
          previousLog: oldLog,
          exitInfo: exitText,
          javaTrace: javaTrace,
        );
        _pendingIsCrash = true;
        await _reportFile.writeAsString(_pending!);
      }
      await _flag.writeAsString('running:$_buildId');

      WidgetsBinding.instance.addObserver(this);
      _timer = Timer.periodic(const Duration(seconds: 15), (_) => _persistLog());
      _installHandlers();
    } catch (_) {
      // Der Absturz-Detektor darf die App nie selbst stören.
    }
  }

  /// Log sofort sichern (vor riskanten nativen Aufrufen).
  void flushLog() => _persistLog(force: true);

  /// Nach dem ersten Bild aufrufen: zeigt ein offenes Absturz-Fenster.
  void showPendingIfAny() => _maybeShow();

  // -------------------------------------------------------------------------
  // Lebenszyklus: sauberes Beenden markieren
  // -------------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_dir == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _persistLog(force: true);
      _flag.writeAsString('clean').catchError((_) => _flag);
    } else if (state == AppLifecycleState.resumed) {
      _flag.writeAsString('running:$_buildId').catchError((_) => _flag);
    }
  }

  void _persistLog({bool force = false}) {
    try {
      final h = logger.getHistory();
      if (!force && h.length == _lastLogLength) return;
      _lastLogLength = h.length;
      _sessionLog.writeAsString(h).catchError((_) => _sessionLog);
    } catch (_) {}
  }

  // -------------------------------------------------------------------------
  // Fehler abfangen
  // -------------------------------------------------------------------------

  void _installHandlers() {
    final prevFlutter = FlutterError.onError;
    FlutterError.onError = (details) {
      record(details.exception, details.stack, source: 'Flutter-Fehler');
      prevFlutter?.call(details);
    };
    final prevPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack, source: 'Dart-Fehler');
      return prevPlatform?.call(error, stack) ?? false;
    };
  }

  static bool _ignorable(Object error) {
    if (error is SocketException || error is TimeoutException) return true;
    final t = '${error.runtimeType} $error'.toLowerCase();
    // Hintergrund-Dienst (background_fetch) in einer Flutter-Umgebung ohne
    // Plugin-Anbindung, z. B. wenn die App aus den letzten Apps gewischt wird:
    // harmlos, der Dienst wird beim nächsten normalen Start neu eingerichtet.
    if (t.contains('missingpluginexception') &&
        (t.contains('transistorsoft') || t.contains('background_fetch'))) {
      return true;
    }
    const harmless = [
      'socketexception',
      'timeoutexception',
      'handshakeexception',
      'httpexception',
      'clientexception',
      'failed host lookup',
      'connection closed',
      'connection reset',
      'connection refused',
      'network is unreachable',
      'networkimage',
    ];
    return harmless.any(t.contains);
  }

  /// Einen unbehandelten Fehler festhalten und (gedrosselt) anzeigen.
  void record(Object error, StackTrace? stack, {String source = 'Fehler'}) {
    try {
      if (_ignorable(error)) return;
      logger.e('[$source] $error', stackTrace: stack);

      final sig = '${error.runtimeType}:${error.toString().split('\n').first}';
      final now = DateTime.now();
      if (sig == _lastSignature &&
          _lastShown != null &&
          now.difference(_lastShown!) < const Duration(minutes: 5)) {
        return;
      }
      if (_dialogOpen || _pending != null) return;
      _lastSignature = sig;
      unawaited(_handle(source, error, stack));
    } catch (_) {}
  }

  Future<void> _handle(String source, Object error, StackTrace? stack) async {
    final report = await _compose(
      'Es ist ein Fehler aufgetreten.',
      source: source,
      error: error,
      stack: stack,
    );
    try {
      if (_dir != null) await _reportFile.writeAsString(report);
    } catch (_) {}
    _pending = report;
    _pendingIsCrash = false;
    _retries = 0;
    _maybeShow();
  }

  Future<String> _compose(
    String title, {
    String? source,
    Object? error,
    StackTrace? stack,
    String? previousLog,
    String exitInfo = '',
    String javaTrace = '',
  }) async {
    final b = StringBuffer()
      ..writeln('Schulportal – Fehlerbericht')
      ..writeln(title)
      ..writeln('Zeit: ${DateTime.now().toIso8601String()}')
      ..writeln('Build: $_buildId')
      ..writeln('Modus: ${kReleaseMode ? 'release' : 'debug'}');
    try {
      if (Platform.isAndroid) {
        final a = await DeviceInfoPlugin().androidInfo;
        b.writeln(
          'Gerät: ${a.manufacturer} ${a.model}, Android ${a.version.release} '
          '(SDK ${a.version.sdkInt})',
        );
      }
    } catch (_) {}
    if (error != null) {
      b
        ..writeln()
        ..writeln('[${source ?? 'Fehler'}]')
        ..writeln(error);
      if (stack != null) {
        b.writeln(stack.toString().split('\n').take(60).join('\n'));
      }
    }
    if (exitInfo.isNotEmpty) {
      b
        ..writeln()
        ..writeln('--- Warum Android die App zuletzt beendet hat ---')
        ..writeln(exitInfo);
    }
    if (javaTrace.isNotEmpty) {
      b
        ..writeln()
        ..writeln('--- Java-Absturzspur ---')
        ..writeln(javaTrace);
    }
    b
      ..writeln()
      ..writeln('--- Log (letzte Einträge) ---')
      ..writeln(
        previousLog != null && previousLog.isNotEmpty
            ? previousLog
            : logger.getHistory(),
      );
    return b.toString();
  }

  // -------------------------------------------------------------------------
  // Fenster
  // -------------------------------------------------------------------------

  void _maybeShow() {
    final report = _pending;
    if (report == null || _dialogOpen) return;
    final nav = _navigatorKey?.currentState;
    final overlayContext = nav?.overlay?.context;
    if (nav == null || overlayContext == null) {
      // Die Oberfläche ist noch nicht bereit: später nochmal versuchen.
      if (_retries++ < 20) Timer(const Duration(seconds: 1), _maybeShow);
      return;
    }
    _dialogOpen = true;
    _lastShown = DateTime.now();
    final crashed = _pendingIsCrash;
    _pending = null;
    var handled = false;
    nav
        .push(
          DialogRoute<void>(
            context: overlayContext,
            barrierDismissible: false,
            builder: (_) => _CrashDialog(
              report: report,
              crashed: crashed,
              onHandled: () => handled = true,
            ),
          ),
        )
        .whenComplete(() {
          _dialogOpen = false;
          // Wurde das Fenster von der App selbst weggeräumt (z. B. beim
          // Start/Anmelden), ohne dass der Nutzer gewählt hat: nochmal zeigen.
          if (!handled && _reshown < 3) {
            _reshown++;
            _pending = report;
            _pendingIsCrash = crashed;
            _retries = 0;
            Timer(const Duration(seconds: 2), _maybeShow);
          }
        });
  }
}

class _CrashDialog extends StatelessWidget {
  final String report;
  final bool crashed;
  final VoidCallback onHandled;
  const _CrashDialog({
    required this.report,
    required this.crashed,
    required this.onHandled,
  });

  Future<void> _share(BuildContext context) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/schulportal-fehlerlog.txt');
      await file.writeAsString(report, flush: true);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/plain')],
        subject: 'Schulportal Fehlerlog',
        text: 'Schulportal Fehlerlog (Build $_buildId)',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Teilen ist fehlgeschlagen.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lines = report.split('\n');
    final start = lines.indexWhere((l) => l.startsWith('['));
    final preview = (start >= 0 ? lines.skip(start) : lines.skip(4))
        .take(6)
        .join('\n');
    return AlertDialog(
      icon: Icon(Icons.bug_report_outlined, color: scheme.error, size: 32),
      title: Text(
        crashed ? 'Die App ist abgestürzt' : 'Es ist ein Fehler aufgetreten',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Möchtest du den Fehlerlog teilen? Das hilft, den Fehler zu '
              'beheben.',
            ),
            const SizedBox(height: 8),
            Text(
              'Der Log kann Namen oder Schulinfos enthalten. Teile ihn nur '
              'mit dem Entwickler.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (preview.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  preview,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            onHandled();
            Navigator.of(context).pop();
          },
          child: const Text('Schließen'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.ios_share),
          label: const Text('Log teilen'),
          onPressed: () async {
            onHandled();
            await _share(context);
            if (context.mounted) Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}
