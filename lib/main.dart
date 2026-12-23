import 'package:background_fetch/background_fetch.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lanis/bridge/lanis_bootstrap.dart';
import 'package:lanis/bridge/legacy_storage_cleanup.dart';
import 'package:lanis/next/app.dart';
import 'package:lanis/utils/crash_reporter.dart';
import 'package:lanis/utils/glitchtip.dart';
import 'package:lanis/utils/logger.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

// Beta: Hier startet die neue, eigene Oberfläche (lib/next).
Future<void> main() async {
  await initGlitchTip(_startApp);
}

Future<void> _startApp() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    await CrashReporter.instance.init(navigatorKey: nextNavigatorKey);
    await removeLegacyV3StorageArtifacts();
    final overrides = await bootstrapLanisClient();
    syncGlitchTipReportingFromConfig();
    await initializeDateFormatting();

    // Die frühere Beta hatte einen Hintergrundabruf angemeldet; V1 hat keinen.
    try {
      await BackgroundFetch.stop();
    } catch (_) {}

    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(systemNavigationBarColor: Colors.transparent),
    );
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    runApp(
      ProviderScope(
        overrides: overrides,
        child: SentryWidget(child: const NextApp()),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => CrashReporter.instance.showPendingIfAny(),
    );
  } catch (e, st) {
    logger.e(e, stackTrace: st);
    await captureGlitchTipException(e, stackTrace: st);
    runApp(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: SelectableText('Start fehlgeschlagen:\n$e\n\n$st'),
            ),
          ),
        ),
      ),
    );
  }
}
