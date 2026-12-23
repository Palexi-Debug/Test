import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/generated/l10n.dart';

import 'data/prefs.dart';
import 'ui/gate.dart';
import 'ui/theme.dart';

final nextNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'next');

/// Die neue App.
class NextApp extends ConsumerWidget {
  const NextApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsProvider);
    return DynamicColorBuilder(
      builder: (light, dark) {
        ColorScheme scheme(Brightness brightness) {
          final system = brightness == Brightness.light ? light : dark;
          if (prefs.seed == 0 && system != null) {
            return ColorScheme.fromSeed(
              seedColor: system.primary,
              brightness: brightness,
            );
          }
          return ColorScheme.fromSeed(
            seedColor: prefs.seed == 0 ? fallbackSeed : Color(prefs.seed),
            brightness: brightness,
          );
        }

        return MaterialApp(
          title: 'Schulportal',
          navigatorKey: nextNavigatorKey,
          theme: nextTheme(scheme(Brightness.light)),
          darkTheme: nextTheme(scheme(Brightness.dark)),
          themeMode: prefs.mode,
          locale: const Locale('de'),
          supportedLocales: const [Locale('de')],
          localizationsDelegates: const [
            // Für wiederverwendete Hilfen wie safeLaunchUrl.
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Gate(),
        );
      },
    );
  }
}
