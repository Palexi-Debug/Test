import 'package:flutter/material.dart';

import '../core/settings.dart';
import '../themes.dart';
import '../utils/app_lock.dart';
import '../utils/crash_reporter.dart';
import '../widgets/settings_widgets.dart';
import 'about_page.dart';
import 'common.dart';
import 'update_dialog.dart';

const _colorLabels = {
  'standard': 'THW-Blau',
  'dynamic': 'Dynamisch',
  'pink': 'Pink',
  'red': 'Rot',
  'orange': 'Orange',
  'yellow': 'Gelb',
  'lime': 'Limette',
  'light_green': 'Hellgrün',
  'green': 'Grün',
  'teal': 'Petrol',
  'cyan': 'Cyan',
  'blue': 'Blau',
  'indigo': 'Indigo',
  'purple': 'Violett',
};

class SettingsPage extends StatefulWidget {
  final LogoutFn onLogout;
  const SettingsPage({super.key, required this.onLogout});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final s = ThwSettings.instance;

  void _set(String key, String value) {
    setState(() => s.setString(key, value));
    s.bumpTheme();
  }

  Future<void> _toggleLock(bool on) async {
    if (on) {
      final ok = await authenticateDevice('App-Sperre aktivieren');
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Bestätigung fehlgeschlagen. Ist eine Bildschirmsperre eingerichtet?')));
        }
        return;
      }
    }
    setState(() => s.setBool(appLockKey, on));
  }

  Color _seedOf(String key) {
    if (key == 'standard') return const Color(0xFF00338D);
    if (key == 'dynamic') return Colors.grey;
    return Themes.seedColors[key] ?? const Color(0xFF00338D);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = s.getString('color') ?? 'standard';
    final theme = s.getString('theme') ?? 'system';
    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          const SettingsSectionHeader('Darstellung', padding: EdgeInsets.fromLTRB(4, 16, 4, 4)),
          SettingsSegmentField<String>(
            label: 'Modus',
            value: theme,
            options: const {'system': 'System', 'light': 'Hell', 'dark': 'Dunkel'},
            onChanged: (v) => _set('theme', v),
          ),
          SettingsSwitchTile(
            title: 'Schwarzer Hintergrund (AMOLED)',
            subtitle: 'Nur im dunklen Modus',
            icon: Icons.dark_mode_outlined,
            value: s.getBool('is-amoled'),
            onChanged: (v) {
              setState(() => s.setBool('is-amoled', v));
              s.bumpTheme();
            },
          ),
          const SizedBox(height: 8),
          Text('Farbe', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final e in _colorLabels.entries)
                Tooltip(
                  message: e.value,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _set('color', e.key),
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: _seedOf(e.key),
                      child: color == e.key
                          ? const Icon(Icons.check, color: Colors.white)
                          : (e.key == 'dynamic'
                              ? const Icon(Icons.auto_awesome, color: Colors.white, size: 20)
                              : null),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _colorLabels[color] ?? '',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          const SettingsSectionHeader('Aussehen', padding: EdgeInsets.fromLTRB(4, 20, 4, 4)),
          SettingsSegmentField<int>(
            label: 'Animationen',
            value: s.getInt('look-anim', 1),
            options: const {0: 'Aus', 1: 'Dezent', 2: 'Lebendig'},
            onChanged: (v) => _set('look-anim', '$v'),
          ),
          SettingsSegmentField<int>(
            label: 'Schriftgröße',
            value: _nearest((s.getDouble('look-font', 1.0) * 100).round(), const [90, 100, 115, 130]),
            options: const {90: 'Klein', 100: 'Normal', 115: 'Groß', 130: 'Sehr groß'},
            onChanged: (v) => _set('look-font', '${v / 100}'),
          ),
          SettingsSegmentField<int>(
            label: 'Abstände',
            value: _nearest(s.getDouble('look-density', 0.0).round(), const [0, -1, -2]),
            options: const {0: 'Normal', -1: 'Kompakt', -2: 'Sehr kompakt'},
            onChanged: (v) => _set('look-density', '$v'),
          ),
          SettingsSegmentField<int>(
            label: 'Karten',
            value: s.getInt('look-card', 0),
            options: const {0: 'Flach', 1: 'Mit Rand', 2: 'Schatten'},
            onChanged: (v) => _set('look-card', '$v'),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Rundung der Ecken', style: Theme.of(context).textTheme.labelLarge),
          ),
          Slider(
            min: 4,
            max: 32,
            divisions: 14,
            label: s.getDouble('look-radius', 20).round().toString(),
            value: s.getDouble('look-radius', 20).clamp(4, 32).toDouble(),
            onChanged: (v) => setState(() => s.setString('look-radius', '$v')),
            onChangeEnd: (_) => s.bumpTheme(),
          ),
          SettingsSwitchTile(
            title: 'Titel zentrieren',
            icon: Icons.title_rounded,
            value: s.getBool('look-center'),
            onChanged: (v) {
              setState(() => s.setBool('look-center', v));
              s.bumpTheme();
            },
          ),
          const SettingsSectionHeader('Startseite', padding: EdgeInsets.fromLTRB(4, 20, 4, 4)),
          ListTile(
            leading: const Icon(Icons.restart_alt_rounded),
            title: const Text('Startseite zurücksetzen'),
            subtitle: const Text('Anordnung, Größen, Farben und Namen der Kacheln'),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Startseite zurücksetzen?'),
                  content: const Text('Alle Anpassungen der Kacheln gehen verloren.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Zurücksetzen')),
                  ],
                ),
              );
              if (ok == true) {
                s.removeWhere((k) => k.startsWith('dashboard-'));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Zurückgesetzt. Wirkt nach dem nächsten Öffnen der Startseite.')));
                }
              }
            },
          ),
          const SettingsSectionHeader('Sicherheit', padding: EdgeInsets.fromLTRB(4, 12, 4, 4)),
          SettingsSwitchTile(
            title: 'App-Sperre',
            subtitle: 'Beim Öffnen Fingerabdruck, Gesicht oder Geräte-PIN abfragen',
            icon: Icons.lock_outline_rounded,
            value: s.getBool(appLockKey),
            onChanged: _toggleLock,
          ),
          const SettingsSectionHeader('App', padding: EdgeInsets.fromLTRB(4, 12, 4, 4)),
          ListTile(
            leading: const Icon(Icons.system_update_rounded),
            title: const Text('Nach Updates suchen'),
            onTap: () => checkUpdateWithDialog(context),
          ),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Fehlerbericht teilen'),
            subtitle: const Text('Log und Gerätedaten als Textdatei'),
            onTap: () => CrashReporter.instance.shareReport(),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('Über die App'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const AboutPage()),
            ),
          ),
          ListTile(
            leading: Icon(Icons.logout, color: scheme.error),
            title: Text('Abmelden', style: TextStyle(color: scheme.error)),
            onTap: () {
              Navigator.of(context).pop();
              widget.onLogout();
            },
          ),
        ],
      ),
    );
  }

  int _nearest(int v, List<int> opts) {
    var best = opts.first;
    for (final o in opts) {
      if ((o - v).abs() < (best - v).abs()) best = o;
    }
    return best;
  }
}
