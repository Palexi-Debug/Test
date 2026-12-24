import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/features/auth/auth_controller.dart';
import 'package:lanis/utils/version_label.dart';
import 'package:lanis/widgets/app_kit.dart';
import 'package:liblanis/liblanis.dart';

import '../data/prefs.dart';
import 'lesson_dialogs.dart';

const List<Color> _seeds = [
  Colors.indigo,
  Colors.blue,
  Colors.teal,
  Colors.green,
  Colors.orange,
  Colors.pink,
  Colors.deepPurple,
];

/// Das aufklappbare Menü hinter "Mehr".
Future<void> showMoreMenu(BuildContext context, WidgetRef ref) async {
  final account = ref.read(activeAccountProvider);
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) {
      AppNavTile entry(
        IconData icon,
        String title,
        String subtitle,
        String value,
      ) => AppNavTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => Navigator.pop(sheet, value),
      );
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppGroup(
                children: [
                  ListTile(
                    leading: const AppIconBadge(Icons.person_rounded),
                    title: Text(account?.username ?? ''),
                    subtitle: Text(account?.schoolName ?? ''),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppGroup(
                children: [
                  entry(
                    Icons.palette_rounded,
                    'Aussehen',
                    'Hell, dunkel und Farbe',
                    'look',
                  ),
                  entry(
                    Icons.visibility_off_rounded,
                    'Ausgeblendete Stunden',
                    'Wieder einblenden',
                    'hidden',
                  ),
                  entry(
                    Icons.info_rounded,
                    'Version',
                    versionLabel(),
                    'version',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AppGroup(
                children: [
                  entry(
                    Icons.logout_rounded,
                    'Abmelden',
                    'Konto von diesem Gerät entfernen',
                    'logout',
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'look':
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const AppearancePage()),
      );
    case 'version':
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const VersionInfoPage()),
      );
    case 'hidden':
      await showHiddenLessons(context);
    case 'logout':
      await _logout(context, ref);
  }
}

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

class AppearancePage extends ConsumerWidget {
  const AppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(prefsProvider);
    final controller = ref.read(prefsProvider.notifier);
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
      appBar: AppBar(title: const Text('Aussehen')),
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
        ],
      ),
    );
  }
}

class VersionInfoPage extends StatelessWidget {
  const VersionInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Version')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          AppGroup(
            children: [
              ListTile(
                leading: const AppIconBadge(Icons.info_rounded),
                title: const Text('Schulportal Beta'),
                subtitle: Text(versionLabel()),
              ),
              AppNavTile(
                icon: Icons.description_rounded,
                title: 'Lizenzen',
                subtitle:
                    'Anmeldung und Portalzugriff: Lanis Mobile (GPLv3)',
                onTap: () => showLicensePage(context: context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
