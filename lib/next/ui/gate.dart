import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/features/auth/auth_controller.dart';
import 'package:lanis/utils/privacy_policy.dart';
import 'package:lanis/utils/safe_launch.dart';
import 'package:liblanis/liblanis.dart';

import 'login_page.dart';
import 'shell.dart';

/// Entscheidet, ob Laden, Anmelden, Fehler oder die App gezeigt wird.
class Gate extends ConsumerStatefulWidget {
  const Gate({super.key});

  @override
  ConsumerState<Gate> createState() => _GateState();
}

class _GateState extends ConsumerState<Gate> {
  bool _needsConsent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final accounts = await ref.read(accountsProvider.future);
    if (!mounted) return;
    final shared = ref.read(sharedOverAccountSettingsProvider);
    if (accounts.isNotEmpty && !isPrivacyPolicyAccepted(shared)) {
      setState(() => _needsConsent = true);
      return;
    }
    await ref.read(authControllerProvider.notifier).bootstrapIfNeeded();
  }

  @override
  Widget build(BuildContext context) {
    if (_needsConsent) {
      return _Message(
        text: 'Die Datenschutzerklärung wurde geändert.',
        primary: 'Akzeptieren',
        onPrimary: () {
          acceptPrivacyPolicy(ref.read(sharedOverAccountSettingsProvider));
          setState(() => _needsConsent = false);
          ref.read(authControllerProvider.notifier).bootstrap();
        },
        secondary: 'Lesen',
        onSecondary: () =>
            safeLaunchUrl(Uri.parse(privacyPolicyUrl), context: context),
      );
    }
    final auth = ref.watch(authControllerProvider);
    final accounts = ref.watch(accountsProvider).value;
    final session = ref.watch(sessionProvider).value;
    final account = ref.watch(activeAccountProvider);

    switch (auth.phase) {
      case AuthPhase.authenticated:
        if (session != null && account != null) {
          return Shell(key: ValueKey(account.localId));
        }
      case AuthPhase.unauthenticated:
        return const LoginPage();
      case AuthPhase.error:
        if (accounts != null && accounts.isEmpty) return const LoginPage();
        return _Message(
          text: loginMessage(auth.exception!),
          primary: 'Erneut versuchen',
          onPrimary: () => ref.read(authControllerProvider.notifier).retry(),
          secondary: 'Neu anmelden',
          onSecondary: () {
            final id = account?.localId ?? accounts?.firstOrNull?.localId;
            if (id != null) {
              ref
                  .read(authControllerProvider.notifier)
                  .removeAccountAndContinue(id);
            }
          },
        );
      case AuthPhase.authenticating:
        break;
    }
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class _Message extends StatelessWidget {
  final String text;
  final String primary;
  final String secondary;
  final VoidCallback onPrimary;
  final VoidCallback onSecondary;

  const _Message({
    required this.text,
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(onPressed: onPrimary, child: Text(primary)),
              TextButton(onPressed: onSecondary, child: Text(secondary)),
            ],
          ),
        ),
      ),
    );
  }
}
