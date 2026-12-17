import 'package:flutter/material.dart';

import '../thw/thw_client.dart';
import 'address_page.dart';
import 'calendar_page.dart';
import 'common.dart';
import 'dashboard_page.dart';
import 'dienstplan_page.dart';
import 'profile_page.dart';
import 'settings_page.dart';

/// Hauptansicht mit unterer Navigation.
class HomeShell extends StatefulWidget {
  final ThwClient client;
  final LogoutFn onLogout;

  const HomeShell({super.key, required this.client, required this.onLogout});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final Set<int> _opened = {0};

  void _openTab(int i) => setState(() {
        _index = i;
        _opened.add(i);
      });

  void _openSettings() => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SettingsPage(onLogout: widget.onLogout),
        ),
      );

  Widget _page(int i) {
    switch (i) {
      case 0:
        return DashboardPage(
          client: widget.client,
          onOpenTab: _openTab,
          onOpenSettings: _openSettings,
          onLogout: widget.onLogout,
        );
      case 1:
        return DienstplanPage(client: widget.client, onLogout: widget.onLogout);
      case 2:
        return CalendarPage(client: widget.client, onLogout: widget.onLogout);
      case 3:
        return AddressPage(client: widget.client, onLogout: widget.onLogout);
      default:
        return ProfilePage(client: widget.client, onLogout: widget.onLogout);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Seiten werden erst beim ersten Öffnen geladen und danach behalten.
      body: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < 5; i++)
            _opened.contains(i) ? _page(i) : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _openTab,
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: 'Start'),
          NavigationDestination(
              icon: Icon(Icons.event_available_outlined),
              selectedIcon: Icon(Icons.event_available),
              label: 'Dienstplan'),
          NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: 'Kalender'),
          NavigationDestination(
              icon: Icon(Icons.contacts_outlined),
              selectedIcon: Icon(Icons.contacts),
              label: 'Adressen'),
          NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Profil'),
        ],
      ),
    );
  }
}
