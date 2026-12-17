import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../utils/updater.dart';
import 'common.dart';
import 'update_dialog.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((p) {
      if (mounted) setState(() => _version = p.version);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Über die App')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(child: Image.asset('assets/logo.png', width: 120, height: 120)),
          const SizedBox(height: 12),
          Text('THW Jugend', textAlign: TextAlign.center, style: text.headlineSmall),
          Text('OV Friedberg/Hessen', textAlign: TextAlign.center, style: text.titleMedium),
          const SizedBox(height: 8),
          Text(
            'Version $_version · Build $currentBuildId',
            textAlign: TextAlign.center,
            style: text.bodySmall,
          ),
          const SizedBox(height: 24),
          const Text(
            'Inoffizielle App für den internen Bereich von jugend.thw-friedberg.de. '
            'Sie ist nicht vom THW veröffentlicht. Die Zugangsdaten bleiben '
            'verschlüsselt auf diesem Gerät, die App spricht nur mit der Website.',
          ),
          const SizedBox(height: 24),
          FilledButton.tonalIcon(
            onPressed: () => checkUpdateWithDialog(context),
            icon: const Icon(Icons.system_update_rounded),
            label: const Text('Nach Updates suchen'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => openExternal(context, 'https://github.com/$updateRepo/issues'),
            icon: const Icon(Icons.bug_report_outlined),
            label: const Text('Fehler melden (GitHub)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'THW Jugend',
              applicationVersion: _version,
            ),
            icon: const Icon(Icons.description_outlined),
            label: const Text('Lizenzen'),
          ),
        ],
      ),
    );
  }
}
