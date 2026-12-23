import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/features/auth/auth_controller.dart';
import 'package:lanis/utils/version_label.dart';
import 'package:liblanis/liblanis.dart';

import '../data/prefs.dart';

const List<Color> _seeds = [
  Colors.indigo,
  Colors.blue,
  Colors.teal,
  Colors.green,
  Colors.orange,
  Colors.pink,
  Colors.deepPurple,
];

/// Aussehen, Konto und Infos.
class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final account = ref.read(activeAccountProvider);
    if (account == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abmelden?'),
        content: const Text(
          'Das Konto und die gespeicherten Daten werden von diesem Gerät entfernt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abmelden'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref
        .read(authControllerProvider.notifier)
        .removeAccountAndContinue(account.localId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsProvider);
    final controller = ref.read(prefsProvider.notifier);
    final account = ref.watch(activeAccountProvider);
    final scheme = Theme.of(context).colorScheme;

    Widget swatch(int value, Color color, IconData? icon) => InkWell(
      customBorder: const CircleBorder(),
      onTap: () => controller.setSeed(value),
      child: CircleAvatar(
        backgroundColor: color,
        child: prefs.seed == value
            ? const Icon(Icons.check, color: Colors.white)
            : icon == null
            ? null
            : Icon(icon, color: Colors.white),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Mehr')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Aussehen', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                      ),
                      ButtonSegment(value: ThemeMode.light, label: Text('Hell')),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dunkel')),
                    ],
                    selected: {prefs.mode},
                    onSelectionChanged: (s) => controller.setMode(s.first),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      swatch(0, scheme.outline, Icons.auto_awesome),
                      for (final c in _seeds) swatch(c.toARGB32(), c, null),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person),
              title: Text(account?.username ?? ''),
              subtitle: Text(account?.schoolName ?? ''),
              trailing: TextButton(
                onPressed: () => _logout(context, ref),
                child: const Text('Abmelden'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text('Schulportal Beta · ${versionLabel()}'),
              subtitle: const Text(
                'Anmeldung und Portalzugriff stammen von Lanis Mobile (GPLv3).',
              ),
              onTap: () => showLicensePage(context: context),
            ),
          ),
        ],
      ),
    );
  }
}
