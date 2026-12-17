import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import '../core/settings.dart';

const String appLockKey = 'app-lock';

/// Fragt Fingerabdruck/Gesicht bzw. Geräte-PIN ab. `true` bei Erfolg.
Future<bool> authenticateDevice(String reason) async {
  try {
    final auth = LocalAuthentication();
    if (!await auth.isDeviceSupported()) return false;
    return await auth.authenticate(localizedReason: reason);
  } catch (_) {
    return false;
  }
}

/// Sperrt die App beim Wiederöffnen, wenn die App-Sperre aktiv ist.
class AppLockGate extends StatefulWidget {
  final Widget child;
  const AppLockGate({super.key, required this.child});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _busy = false;
  DateTime? _pausedAt;

  bool get _enabled => ThwSettings.instance.getString(appLockKey) == '1';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_enabled) {
      _locked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_busy) return;
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      // Kurze Unterbrechungen (Teilen-Dialog, Browser) sperren nicht.
      final away = _pausedAt == null
          ? Duration.zero
          : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (!_locked && _enabled && away > const Duration(seconds: 30)) {
        setState(() => _locked = true);
      }
      if (_locked) _unlock();
    }
  }

  Future<void> _unlock() async {
    if (_busy) return;
    _busy = true;
    final ok = await authenticateDevice('THW Jugend entsperren');
    // kurz warten, damit das Schließen des Dialogs nicht als Pause zählt
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _busy = false;
    if (mounted && ok) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset('assets/logo.png', width: 120, height: 120),
                    const SizedBox(height: 16),
                    Text('THW Jugend ist gesperrt',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _unlock,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text('Entsperren'),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
