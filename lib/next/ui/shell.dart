import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/feeds.dart';
import 'board_page.dart';
import 'more_page.dart';
import 'plan_page.dart';

/// Plan und Start, rechts das Menü "Mehr"; Start liegt in der Mitte.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  static const int _start = 1;
  int _index = _start;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refreshFeeds(ref);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _index == _start,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _index = _start);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            const PlanPage(),
            BoardPage(onOpenPlan: () => setState(() => _index = 0)),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) {
            // "Mehr" klappt nur auf, die Seite darunter bleibt.
            if (i == 2) {
              showMoreMenu(context, ref);
            } else {
              setState(() => _index = i);
            }
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.calendar_view_day_outlined),
              selectedIcon: Icon(Icons.calendar_view_day),
              label: 'Plan',
            ),
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Start',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu),
              label: 'Mehr',
            ),
          ],
        ),
      ),
    );
  }
}
