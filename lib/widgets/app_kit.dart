import 'package:flutter/material.dart';

/// Gemeinsame Bausteine, damit alle Seiten gleich aussehen. Neue Funktionen
/// sollen diese benutzen statt eigene Karten und Zeilen zu bauen.
abstract final class AppSpacing {
  static const double gap = 2;
  static const double s = 8;
  static const double m = 16;
  static const double radius = 24;
}

/// Symbol auf farbiger, abgerundeter Fläche (moderner Android-Stil).
class AppIconBadge extends StatelessWidget {
  final IconData icon;
  const AppIconBadge(this.icon, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, size: 22, color: scheme.onPrimaryContainer),
    );
  }
}

/// Überschrift über einer Gruppe.
class AppSection extends StatelessWidget {
  final String title;
  const AppSection(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s,
        AppSpacing.m,
        AppSpacing.s,
        AppSpacing.s,
      ),
      child: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Zusammengehörige Zeilen als abgerundeter Block.
class AppGroup extends StatelessWidget {
  final List<Widget> children;
  const AppGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppSpacing.radius),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.gap),
            Material(color: color, child: children[i]),
          ],
        ],
      ),
    );
  }
}

/// Eine antippbare Zeile: Symbol, Titel, optional Untertitel.
class AppNavTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  const AppNavTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return ListTile(
      leading: AppIconBadge(icon),
      title: Text(title),
      subtitle: sub == null || sub.isEmpty ? null : Text(sub),
      trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
