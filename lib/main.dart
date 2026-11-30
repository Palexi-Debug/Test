import 'dart:io';

import 'package:lanis/widgets/adaptive_columns.dart';

import 'package:lanis/view/wear/wear_mode.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lanis/utils/app_lock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lanis/applets/conversations/view/shared.dart';
import 'package:lanis/background_service.dart';
import 'package:lanis/bridge/lanis_bootstrap.dart';
import 'package:lanis/bridge/legacy_storage_cleanup.dart';
import 'package:lanis/generated/l10n.dart';
import 'package:lanis/router.dart';
import 'package:lanis/themes.dart';
import 'package:lanis/utils/look.dart';
import 'package:lanis/utils/crash_reporter.dart';
import 'package:lanis/utils/glitchtip.dart';
import 'package:lanis/utils/logger.dart';
import 'package:lanis/utils/mono_text_viewer.dart';
import 'package:lanis/utils/phoenix.dart';
import 'package:lanis/utils/theme_settings.dart';
import 'package:lanis/view/startup_error_view.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

Future<void> main() async {
  await initGlitchTip(_startApp);
}

Future<void> _startApp() async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    await WearMode.detect();

    // Absturz-Detektor: nach einem Absturz/Fehler Fenster zum Teilen des Logs.
    if (!WearMode.enabled) {
      await CrashReporter.instance.init(navigatorKey: rootNavigatorKey);
    }

    if (kReleaseMode) {
      ErrorWidget.builder = (FlutterErrorDetails details) {
        return errorWidget(details);
      };
    }

    await removeLegacyV3StorageArtifacts();
    final overrides = await bootstrapLanisClient();
    syncGlitchTipReportingFromConfig();

    enableTransparentNavigationBar();

    try {
      // Auf der Uhr kein Hintergrunddienst/Benachrichtigungen (spart Akku).
      if (!WearMode.enabled) {
        await setupBackgroundService();
        await initializeNotifications();
      }
    } catch (e, stack) {
      logger.e('Failed to initialize background service and notifications');
      logger.e(e, stackTrace: stack);
      await captureGlitchTipException(e, stackTrace: stack);
    }

    await initializeDateFormatting();

    runApp(
      ProviderScope(
        overrides: overrides,
        child: Phoenix(
          child: SentryWidget(child: const App()),
        ),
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
          body: StartupErrorView(
            errorDetails: FlutterErrorDetails(exception: e, stack: st),
          ),
        ),
      ),
    );
  }
}

Future<void> enableTransparentNavigationBar() async {
  if (Platform.isAndroid) {
    final androidInfo = await DeviceInfoPlugin().androidInfo;
    if (androidInfo.version.sdkInt >= 29) {
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          systemNavigationBarColor: Colors.transparent,
        ),
      );
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }
}

class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(themeSettingsProvider);
    final router = ref.watch(goRouterProvider);

    late ThemeMode mode;
    late Themes theme;

    mode = snapshot['theme'] == 'system'
        ? ThemeMode.system
        : snapshot['theme'] == 'dark'
        ? ThemeMode.dark
        : ThemeMode.light;

    if (snapshot['color'] == 'standard') {
      theme = Themes.standardTheme;
    } else if (snapshot['color'] != 'standard' &&
        snapshot['color'] != 'dynamic') {
      if (Themes.flutterColorThemes.containsKey(snapshot['color'])) {
        theme = Themes.flutterColorThemes[snapshot['color']!]!;
      } else {
        theme = Themes.standardTheme;
      }
    } else {
      theme = Themes.standardTheme;
    }
    if (snapshot['is-amoled'] == true) {
      theme = Themes.getAmoledThemes(theme);
    }

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        if (lightDynamic != null && darkDynamic != null) {
          Themes.dynamicTheme = Themes.getNewTheme(lightDynamic.primary);
        }
        if (snapshot['color'] == 'dynamic') {
          final dynamicTheme = Themes.dynamicTheme;
          // DynamicColorBuilder may call this before platform colors exist;
          // keep the already-selected fallback theme instead of null themes.
          if (dynamicTheme.lightTheme != null) {
            var darkTheme = dynamicTheme.darkTheme;
            if (snapshot['is-amoled'] == true) {
              darkTheme = Themes.getAmoledThemes(dynamicTheme).darkTheme;
            }
            theme = Themes(dynamicTheme.lightTheme, darkTheme);
          }
        }

        AppLook.anim = snapshot['look-anim'] as int;
        AppLook.ttIntensity = snapshot['tt-intensity'] as double;
        AppLook.greyCancelled = snapshot['tt-grey-cancelled'] as bool;
        final double lookRadius = snapshot['look-radius'] as double;
        final double lookDensity = snapshot['look-density'] as double;
        final Color? customSeed = AppLook.parseHex(
          snapshot['accent-hex'] as String,
        );
        final bool customColor = snapshot['color'] == 'custom';
        final int lookCard = snapshot['look-card'] as int;
        final bool lookCenter = snapshot['look-center'] as bool;
        if (customColor ||
            lookRadius != 20.0 ||
            lookDensity != 0.0 ||
            lookCard != 0 ||
            lookCenter) {
          Color? seed;
          if (customColor) {
            seed = customSeed;
          } else if (snapshot['color'] == 'dynamic') {
            seed = lightDynamic?.primary;
          } else if (snapshot['color'] == 'standard') {
            seed = Colors.indigo;
          } else {
            seed = Themes.seedColors[snapshot['color']];
          }
          seed ??= Colors.indigo;
          theme = Themes.getNewTheme(
            seed,
            radius: lookRadius,
            density: lookDensity,
            cardStyle: lookCard,
            centerTitle: lookCenter,
          );
          if (snapshot['is-amoled'] == true) {
            theme = Themes.getAmoledThemes(theme);
          }
        }

        final lightTheme =
            theme.lightTheme ?? Themes.standardTheme.lightTheme!;
        final darkTheme =
            theme.darkTheme ?? Themes.standardTheme.darkTheme!;
        if (mode == ThemeMode.light ||
            (mode == ThemeMode.system &&
                MediaQuery.of(context).platformBrightness ==
                    Brightness.light)) {
          BubbleStyles.init(lightTheme);
        } else if (mode == ThemeMode.dark ||
            (mode == ThemeMode.system &&
                MediaQuery.of(context).platformBrightness == Brightness.dark)) {
          BubbleStyles.init(darkTheme);
        }

        return MaterialApp.router(
          title: 'Schulportal',
          scrollBehavior: const DragWithMouseScrollBehavior(),
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: mode,
          routerConfig: router,
          builder: (context, child) {
            final font = snapshot['look-font'] as double;
            if (child == null) return const SizedBox();
            if (font == 1.0) return AppLockGate(child: child);
            final mq = MediaQuery.of(context);
            return AppLockGate(
              child: MediaQuery(
                data: mq.copyWith(
                  textScaler: TextScaler.linear(
                    mq.textScaler.scale(1.0) * font,
                  ),
                ),
                child: child,
              ),
            );
          },
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            FlutterQuillLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.delegate.supportedLocales,
        );
      },
    );
  }
}

Widget errorWidget(FlutterErrorDetails details, {BuildContext? context}) {
  // Hardcoded German copy: ErrorWidget can run before AppLocalizations is loaded.
  final error = details.exception.toString();

  return Container(
    color: const Color.fromARGB(255, 249, 222, 220),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 32.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.warning_rounded,
            size: 60,
            color: Color.fromARGB(255, 179, 38, 30),
          ),
          const SizedBox(height: 24),
          const DefaultTextStyle(
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color.fromARGB(255, 179, 38, 30),
            ),
            child: Text(
              'Ein Fehler ist aufgetreten.',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 8),
          DefaultTextStyle(
            style: const TextStyle(
              fontSize: 16,
              color: Color.fromARGB(255, 179, 38, 30),
            ),
            child: Text(
              'Problem: $error',
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: '${details.exception}\n${details.stack.toString()}',
                ),
              );
              if (context != null && context.mounted) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => MonoTextViewer(
                      report:
                          '${details.exception}\n${details.stack.toString()}',
                      title: 'Stack Trace',
                      fileNameStart: 'stack_trace_default',
                    ),
                  ),
                );
              }
            },
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return const Color.fromARGB(255, 198, 40, 32);
                }
                return const Color.fromARGB(255, 179, 38, 30);
              }),
            ),
            child: const Text('Fehler in die Zwischenablage kopieren'),
          ),
        ],
      ),
    ),
  );
}
