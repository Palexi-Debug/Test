import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:liblanis/liblanis.dart';
import 'package:lanis/applets/definitions.dart';
import 'package:lanis/shell_navigation.dart';
import 'package:lanis/utils/deep_link.dart';
import 'package:lanis/utils/look.dart';
import 'package:lanis/utils/theme_settings.dart';
import 'package:lanis/utils/whats_new.dart';
import 'package:lanis/view/server_status_page.dart';
import 'package:lanis/view/tutorial/tutorial_page.dart';
import 'package:lanis/widgets/app_kit.dart';

/// Ein Eintrag der unteren Leiste (auch von der Vorschau in den Einstellungen genutzt).
class BottomBarItem {
  final String key;
  final String label;
  final Widget icon;
  final Widget selectedIcon;
  final VoidCallback onTap;
  const BottomBarItem(this.key, this.label, this.icon, this.selectedIcon, this.onTap);
}

DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);

const _mainSegments = {'substitutions', 'timetable', 'conversations'};

/// Untere Leiste der App: Vertretungen, Stundenplan, Start (Mitte),
/// Nachrichten und "Mehr". Ersetzt die frühere Seitenleiste.
class AppBottomBar extends ConsumerWidget {
  const AppBottomBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supported = ref.watch(supportedAppletPhpUrlsProvider);
    final accountType =
        ref.watch(activeAccountProvider.select((a) => a?.accountType)) ??
        AccountType.student;
    final path = GoRouterState.of(context).uri.path;

    final all = <AppletDefinition>[
      ...AppDefinitions.homeApplets,
      ...AppDefinitions.navigationApplets,
    ].where(
      (d) =>
          d.supportedAccountTypes.contains(accountType) &&
          supported.contains(d.appletPhpUrl),
    ).toList();

    AppletDefinition? find(String seg) {
      for (final d in all) {
        if (d.pathSegment == seg) return d;
      }
      return null;
    }

    final items = <BottomBarItem>[];
    void addApplet(String seg) {
      final d = find(seg);
      if (d == null) return;
      items.add(
        BottomBarItem(
          seg,
          d.label(context),
          d.icon,
          d.selectedIcon,
          () => context.go(appletHomePath(d, accountType)),
        ),
      );
    }

    items.add(
      BottomBarItem(
        'dashboard',
        'Übersicht',
        const Icon(Icons.home_outlined),
        const Icon(Icons.home_rounded),
        () => context.go('/dashboard'),
      ),
    );
    addApplet('timetable');
    addApplet('substitutions');
    addApplet('conversations');
    items.add(
      BottomBarItem(
        'more',
        'Mehr',
        const Icon(Icons.apps_outlined),
        const Icon(Icons.apps_rounded),
        () => _showMore(context, ref, all, accountType),
      ),
    );

    // Reihenfolge laut Einstellung (nur die Einträge vor "Mehr").
    final orderRaw = ref.watch(themeSettingsProvider)['nav-order'] as String;
    if (orderRaw.isNotEmpty) {
      final order = orderRaw.split(',');
      final more = items.removeLast();
      items.sort((a, b) {
        final ia = order.indexOf(a.key);
        final ib = order.indexOf(b.key);
        return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
      });
      items.add(more);
    }

    var selectedKey = 'more';
    if (path.startsWith('/dashboard')) {
      selectedKey = 'dashboard';
    } else {
      for (final seg in _mainSegments) {
        if (path.contains('/$seg')) selectedKey = seg;
      }
    }
    final selected = items.indexWhere((i) => i.key == selectedKey);

    final theme = ref.watch(themeSettingsProvider);
    final showLabels = theme['nav-labels'] as bool;
    final activeIndex = selected < 0 ? items.length - 1 : selected;

    void onSelect(int index) {
      // Zu schnelles Wechseln ignorieren (verhindert graue Bildschirme).
      final now = DateTime.now();
      if (now.difference(_lastTap) < const Duration(milliseconds: 450)) return;
      _lastTap = now;
      if (items[index].key == selectedKey && selectedKey != 'more') return;
      items[index].onTap();
    }

    return AnimatedBottomBar(
      items: items,
      activeIndex: activeIndex,
      showLabels: showLabels,
      onSelect: onSelect,
    );
  }

  void _showMore(
    BuildContext context,
    WidgetRef ref,
    List<AppletDefinition> all,
    AccountType accountType,
  ) {
    final userData = ref.read(sessionProvider).asData?.value?.userData;
    final account = ref.read(activeAccountProvider);
    final name =
        '${userData?['vorname'] ?? ''} ${userData?['nachname'] ?? ''}'.trim();
    final others = all.where((d) => !_mainSegments.contains(d.pathSegment));

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) {
        void act(VoidCallback f) {
          Navigator.pop(sheet);
          f();
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppGroup(
                  children: [
                    AppNavTile(
                      icon: Icons.person_rounded,
                      title: name.isEmpty ? 'Konto' : name,
                      subtitle: account?.schoolName,
                      trailing: const Icon(Icons.switch_account_rounded),
                      onTap: () => act(() => context.push('/accounts')),
                    ),
                  ],
                ),
                if (others.isNotEmpty) ...[
                  const AppSection('Bereiche'),
                  AppGroup(
                    children: [
                      for (final d in others)
                        AppNavTile(
                          icon: d.icon.icon ?? Icons.apps_rounded,
                          title: d.label(sheet),
                          onTap: () => act(
                            () => context.go(appletHomePath(d, accountType)),
                          ),
                        ),
                    ],
                  ),
                ],
                const AppSection('App'),
                AppGroup(
                  children: [
                    AppNavTile(
                      icon: Icons.settings_rounded,
                      title: 'Einstellungen',
                      onTap: () =>
                          act(() => context.go(SettingsDeepLinks.home)),
                    ),
                    AppNavTile(
                      icon: Icons.dns_rounded,
                      title: 'Serverstatus',
                      onTap: () => act(() => openServerStatus(context)),
                    ),
                    AppNavTile(
                      icon: Icons.school_outlined,
                      title: 'Tutorial',
                      onTap: () => act(() => showTutorial(context)),
                    ),
                    AppNavTile(
                      icon: Icons.info_outline_rounded,
                      title: 'Version',
                      onTap: () => act(() => showLocalUpdateInfo(context)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}


/// Eigene, animierte untere Leiste: gleitende Markierung, hüpfende Symbole,
/// weicher Wechsel zwischen Umriss- und gefülltem Symbol.
class AnimatedBottomBar extends StatelessWidget {
  final List<BottomBarItem> items;
  final int activeIndex;
  final bool showLabels;
  final ValueChanged<int> onSelect;

  /// Wenn gesetzt, lassen sich die Einträge (außer "Mehr") halten und
  /// verschieben (Vorschau in den Einstellungen).
  final void Function(String fromKey, String toKey)? onReorder;

  const AnimatedBottomBar({
    required this.items,
    required this.activeIndex,
    required this.showLabels,
    required this.onSelect,
    this.onReorder,
  });

  Widget _reorderable(
    BuildContext context,
    ColorScheme scheme,
    BottomBarItem item,
    double width,
    Widget button,
  ) {
    final cb = onReorder;
    if (cb == null || item.key == 'more') return button;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != item.key,
      onAcceptWithDetails: (d) => cb(d.data, item.key),
      builder: (context, candidate, rejected) => LongPressDraggable<String>(
        data: item.key,
        delay: const Duration(milliseconds: 200),
        feedback: SizedBox(
          width: width,
          child: Material(
            elevation: 6,
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTheme(
                    data: IconThemeData(color: scheme.onSecondaryContainer),
                    child: item.icon,
                  ),
                  Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: button),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: candidate.isNotEmpty
                ? Border.all(color: scheme.primary, width: 2)
                : null,
          ),
          child: button,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lively = AppLook.anim == 2;
    final curve = lively ? Curves.easeOutBack : Curves.easeOutCubic;
    final slide = AppLook.dur(320);
    final fast = AppLook.dur(220);
    const double top = 10;
    const double pillH = 32;
    final double barH = showLabels ? 72 : 58;

    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: barH,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth / items.length;
              final pillW = math.min(w - 8, 64.0);
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: slide,
                    curve: curve,
                    left: w * activeIndex + (w - pillW) / 2,
                    top: top,
                    width: pillW,
                    height: pillH,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(pillH / 2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < items.length; i++)
                        Expanded(
                          child: _reorderable(
                            context,
                            scheme,
                            items[i],
                            w,
                            _BarButton(
                              item: items[i],
                              selected: i == activeIndex,
                              showLabel: showLabels,
                              top: top,
                              pillH: pillH,
                              fast: fast,
                              lively: lively,
                              onTap: () => onSelect(i),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  final BottomBarItem item;
  final bool selected;
  final bool showLabel;
  final double top;
  final double pillH;
  final Duration fast;
  final bool lively;
  final VoidCallback onTap;

  const _BarButton({
    required this.item,
    required this.selected,
    required this.showLabel,
    required this.top,
    required this.pillH,
    required this.fast,
    required this.lively,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
    final scale = selected ? (lively ? 1.22 : 1.08) : 1.0;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: EdgeInsets.only(top: top),
          child: Column(
            children: [
              SizedBox(
                height: pillH,
                child: Center(
                  child: AnimatedScale(
                    scale: scale,
                    duration: fast,
                    curve: lively ? Curves.elasticOut : Curves.easeOutCubic,
                    child: AnimatedSwitcher(
                      duration: fast,
                      switchInCurve: Curves.easeOut,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(scale: anim, child: child),
                      ),
                      child: IconTheme(
                        key: ValueKey(selected),
                        data: IconThemeData(color: color, size: 24),
                        child: selected ? item.selectedIcon : item.icon,
                      ),
                    ),
                  ),
                ),
              ),
              if (showLabel) ...[
                const SizedBox(height: 4),
                AnimatedDefaultTextStyle(
                  duration: fast,
                  style: Theme.of(context).textTheme.labelSmall!.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  // Seitlicher Abstand, damit lange Namen ("Vertretungen")
                  // nicht an den Nachbarn oder den Rand stoßen.
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: SizedBox(
                      width: double.infinity,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(item.label, maxLines: 1, softWrap: false),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
