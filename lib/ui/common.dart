import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../thw/thw_client.dart';

typedef LogoutFn = Future<void> Function({String? message});

Future<void> openExternal(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) messenger.showSnackBar(const SnackBar(content: Text('Konnte den Link nicht öffnen.')));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(content: Text('Konnte den Link nicht öffnen.')));
  }
}

/// Dreipunkt-Menü: Alben und Abmelden.
class ThwMenu extends StatelessWidget {
  final ThwClient client;
  final LogoutFn onLogout;

  const ThwMenu({super.key, required this.client, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: (v) {
        if (v == 'logout') {
          onLogout();
        } else if (v == 'alben') {
          final u = client.albumUrl ?? 'https://fotos.nelkert.de/fotos/MDBZqyqM';
          openExternal(context, u);
        } else if (v == 'web') {
          openExternal(context, '$thwBase/intern/');
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'alben',
          child: ListTile(
            leading: Icon(Icons.photo_library_outlined),
            title: Text('Alben der letzten 3 Monate'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'web',
          child: ListTile(
            leading: Icon(Icons.open_in_browser),
            title: Text('Im Browser öffnen'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'logout',
          child: ListTile(
            leading: Icon(Icons.logout),
            title: Text('Abmelden'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

/// Fehleransicht mit "Erneut versuchen".
class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final Widget? extra;

  const ErrorView({super.key, required this.message, required this.onRetry, this.extra});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 80),
        Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        Center(child: FilledButton(onPressed: onRetry, child: const Text('Erneut versuchen'))),
        if (extra != null) ...[const SizedBox(height: 8), Center(child: extra!)],
      ],
    );
  }
}
