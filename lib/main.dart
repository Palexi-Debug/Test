import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/settings.dart';
import 'themes.dart';
import 'thw/data.dart';
import 'thw/storage.dart';
import 'thw/thw_client.dart';
import 'ui/login_page.dart';
import 'ui/shell.dart';
import 'utils/app_lock.dart';
import 'utils/crash_reporter.dart';
import 'utils/look.dart';

const thwBlue = Color(0xFF00338D);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThwSettings.instance.load();
  await CrashReporter.instance.init();
  runApp(const ThwApp());
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => CrashReporter.instance.showPendingIfAny(),
  );
}

class ThwApp extends StatelessWidget {
  const ThwApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = ThwSettings.instance;
    return ValueListenableBuilder<int>(
      valueListenable: s.themeRevision,
      builder: (context, _, __) => DynamicColorBuilder(
        builder: (lightDynamic, darkDynamic) {
          final colorKey = s.getString('color') ?? 'standard';
          Color seed;
          if (colorKey == 'dynamic') {
            seed = lightDynamic?.primary ?? thwBlue;
          } else if (colorKey == 'standard') {
            seed = thwBlue;
          } else {
            seed = Themes.seedColors[colorKey] ?? thwBlue;
          }
          AppLook.anim = s.getInt('look-anim', 1);
          var theme = Themes.getNewTheme(
            seed,
            radius: s.getDouble('look-radius', 20.0),
            density: s.getDouble('look-density', 0.0),
            cardStyle: s.getInt('look-card', 0),
            centerTitle: s.getBool('look-center'),
          );
          if (s.getBool('is-amoled')) theme = Themes.getAmoledThemes(theme);
          final mode = switch (s.getString('theme') ?? 'system') {
            'dark' => ThemeMode.dark,
            'light' => ThemeMode.light,
            _ => ThemeMode.system,
          };
          final font = s.getDouble('look-font', 1.0);

          return MaterialApp(
            title: 'THW Jugend',
            debugShowCheckedModeBanner: false,
            navigatorKey: CrashReporter.instance.navigatorKey,
            theme: theme.lightTheme,
            darkTheme: theme.darkTheme,
            themeMode: mode,
            locale: const Locale('de'),
            supportedLocales: const [Locale('de')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              if (child == null) return const SizedBox();
              final mq = MediaQuery.of(context);
              final scaled = font == 1.0
                  ? child
                  : MediaQuery(
                      data: mq.copyWith(
                        textScaler: TextScaler.linear(mq.textScaler.scale(1.0) * font),
                      ),
                      child: child,
                    );
              return AppLockGate(child: scaled);
            },
            home: const Gate(),
          );
        },
      ),
    );
  }
}

enum _Phase { loading, login, home }

/// Entscheidet beim Start zwischen Anmeldung und Startseite.
class Gate extends StatefulWidget {
  const Gate({super.key});

  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  final ThwClient _client = ThwClient();
  _Phase _phase = _Phase.loading;
  String? _message;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final creds = await ThwStorage.readCredentials();
    if (!mounted) return;
    if (creds != null) {
      _client.setCredentials(creds.user, creds.password);
      setState(() => _phase = _Phase.home);
    } else {
      setState(() => _phase = _Phase.login);
    }
  }

  Future<void> _logout({String? message}) async {
    await _client.logout();
    await ThwStorage.clear();
    ThwData.instance.clear();
    if (!mounted) return;
    setState(() {
      _message = message;
      _phase = _Phase.login;
    });
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.loading:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case _Phase.login:
        return LoginPage(
          client: _client,
          message: _message,
          onDone: () => setState(() {
            _message = null;
            _phase = _Phase.home;
          }),
        );
      case _Phase.home:
        return HomeShell(client: _client, onLogout: _logout);
    }
  }
}
