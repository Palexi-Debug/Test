import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanis/features/auth/auth_controller.dart';
import 'package:lanis/view/moodle.dart';
import 'package:lanis/widgets/app_kit.dart';
import 'package:liblanis/liblanis.dart';

import 'lesson_dialogs.dart';
import 'more_page.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

Widget _page(String title, List<Widget> groups) => Scaffold(
  appBar: AppBar(title: Text(title)),
  body: ListView(padding: const EdgeInsets.all(12), children: groups),
);

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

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
    if (ok != true || !context.mounted) return;
    // Erst zurück zur untersten Seite, sonst bliebe diese über dem Login liegen.
    final auth = ref.read(authControllerProvider.notifier);
    Navigator.of(context).popUntil((route) => route.isFirst);
    await auth.removeAccountAndContinue(account.localId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _page('Einstellungen', [
      AppGroup(
        children: [
          AppNavTile(
            icon: Icons.palette_rounded,
            title: 'Aussehen',
            subtitle: 'Hell, dunkel und Farbe',
            onTap: () => _open(context, const AppearancePage()),
          ),
          AppNavTile(
            icon: Icons.visibility_off_rounded,
            title: 'Ausgeblendete Stunden',
            subtitle: 'Wieder einblenden',
            onTap: () => showHiddenLessons(context),
          ),
          AppNavTile(
            icon: Icons.science_rounded,
            title: 'Experimentell',
            subtitle: 'Lehrer-Funktionen',
            onTap: () => _open(context, const ExperimentalPage()),
          ),
        ],
      ),
      const SizedBox(height: 12),
      AppGroup(
        children: [
          AppNavTile(
            icon: Icons.logout_rounded,
            title: 'Abmelden',
            subtitle: 'Konto von diesem Gerät entfernen',
            onTap: () => _logout(context, ref),
          ),
        ],
      ),
    ]);
  }
}

class ExperimentalPage extends StatelessWidget {
  const ExperimentalPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _page('Experimentell', [
      AppGroup(
        children: [
          AppNavTile(
            icon: Icons.co_present_rounded,
            title: 'Lehrer-Funktionen',
            subtitle: 'Moodle',
            onTap: () => _open(context, const TeacherFunctionsPage()),
          ),
        ],
      ),
    ]);
  }
}

class TeacherFunctionsPage extends StatelessWidget {
  const TeacherFunctionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _page('Lehrer-Funktionen', [
      AppGroup(
        children: [
          AppNavTile(
            icon: Icons.menu_book_rounded,
            title: 'Moodle',
            subtitle: 'Lernplattform öffnen',
            onTap: () => _open(context, const MoodleWebView()),
          ),
        ],
      ),
    ]);
  }
}
