import 'package:flutter/material.dart';

import 'thw/storage.dart';
import 'thw/thw_client.dart';
import 'ui/dienstplan_page.dart';
import 'ui/login_page.dart';

const thwBlue = Color(0xFF00338D);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ThwApp());
}

class ThwApp extends StatelessWidget {
  const ThwApp({super.key});

  ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: thwBlue, brightness: b),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'THW Jugend',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeMode.system,
      home: const Gate(),
    );
  }
}

enum _Phase { loading, login, home }

/// Entscheidet beim Start zwischen Anmeldung und Dienstplan.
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
        return DienstplanPage(
          client: _client,
          onLogout: _logout,
        );
    }
  }
}
