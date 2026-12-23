import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/features/auth/auth_controller.dart';
import 'package:lanis/utils/glitchtip.dart';
import 'package:lanis/utils/login_errors.dart';
import 'package:lanis/utils/privacy_policy.dart';
import 'package:lanis/utils/safe_launch.dart';
import 'package:liblanis/liblanis.dart';

const int _schoolId = 6110;
const String _schoolName = 'Philipp-Reis-Schule';

/// Zuletzt eingegebener Name, damit er nach einem Fehlversuch stehen bleibt.
String _lastUsername = '';

String loginMessage(Object error) =>
    friendlyLoginError(error) ??
    (error is LanisException ? error.cause : 'Unbekannter Fehler.');

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  late final _user = TextEditingController(text: _lastUsername);
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final failed = ref.read(authControllerProvider).exception;
    if (failed != null) _error = loginMessage(failed);
  }

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy || !_form.currentState!.validate()) return;
    final username = _user.text.trim().toLowerCase();
    final password = _password.text;
    _lastUsername = username;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final shared = ref.read(sharedOverAccountSettingsProvider);
      acceptPrivacyPolicy(shared);
      setGlitchTipEnabled(shared, false);
      // Erst prüfen, ob die Zugangsdaten stimmen, dann speichern.
      await LanisSession.getLoginURL(
        ClearTextAccount(
          localId: -1,
          schoolID: _schoolId,
          username: username,
          password: password,
          schoolName: '',
        ),
        ref.read(lanisConfigProvider),
      );
      final id = await ref
          .read(accountsProvider.notifier)
          .add(
            schoolId: _schoolId,
            schoolName: _schoolName,
            username: username,
            password: password,
          );
      // Ab hier zeigt die App den Ladebildschirm; Fehler stehen im AuthState.
      await ref
          .read(authControllerProvider.notifier)
          .loginWithAccount(id, removeAccountOnFailure: true);
    } catch (e) {
      if (mounted) setState(() => _error = loginMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v) =>
      v == null || v.isEmpty ? 'Bitte ausfüllen' : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.school,
                        size: 64,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Anmelden',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium,
                      ),
                      const Text(_schoolName, textAlign: TextAlign.center),
                      const SizedBox(height: 32),
                      TextFormField(
                        controller: _user,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Benutzername',
                        ),
                        validator: _required,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        obscureText: true,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _login(),
                        decoration: const InputDecoration(
                          labelText: 'Passwort',
                        ),
                        validator: _required,
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            _error!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _login,
                        child: _busy
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                ),
                              )
                            : const Text('Anmelden'),
                      ),
                      TextButton(
                        onPressed: () => safeLaunchUrl(
                          Uri.parse(privacyPolicyUrl),
                          context: context,
                        ),
                        child: const Text(
                          'Mit dem Anmelden akzeptierst du die Datenschutzerklärung',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
