import 'package:flutter/material.dart';

import '../utils/updater.dart';

/// Sucht nach einem neuen Build und bietet Download und Installation an.
Future<void> checkUpdateWithDialog(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Suche nach Updates …')));
  final r = await checkForUpdate();
  if (!context.mounted) return;
  messenger.hideCurrentSnackBar();
  switch (r.result) {
    case UpdateCheckResult.failed:
      messenger.showSnackBar(const SnackBar(
          content: Text('Update-Suche fehlgeschlagen. Bist du online? Es gibt evtl. noch keine veröffentlichte Version.')));
      return;
    case UpdateCheckResult.upToDate:
      messenger.showSnackBar(SnackBar(
          content: Text('Du hast die neueste Version (Build $currentBuildId).')));
      return;
    case UpdateCheckResult.newer:
      await _offer(context, r.info!);
  }
}

Future<void> _offer(BuildContext context, UpdateInfo info) async {
  double progress = 0;
  bool busy = false;
  String? error;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text('Update auf Build ${info.build}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(info.notes.trim().isEmpty ? 'Neue Version verfügbar.' : info.notes.trim()),
              if (busy) ...[
                const SizedBox(height: 16),
                LinearProgressIndicator(value: progress > 0 ? progress : null),
              ],
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(ctx),
            child: const Text('Später'),
          ),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    set(() {
                      busy = true;
                      error = null;
                    });
                    final err = await downloadAndInstall(
                      info,
                      (p) => set(() => progress = p),
                    );
                    if (!ctx.mounted) return;
                    if (err == null) {
                      Navigator.pop(ctx);
                    } else {
                      set(() {
                        busy = false;
                        error = err;
                      });
                    }
                  },
            child: const Text('Installieren'),
          ),
        ],
      ),
    ),
  );
}
