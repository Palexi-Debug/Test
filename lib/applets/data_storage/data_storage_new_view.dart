import 'package:flutter/material.dart';
import 'package:lanis/widgets/adaptive_columns.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanis/applets/data_storage/data_storage_root_view.dart';
import 'package:lanis/applets/data_storage/file_listtile.dart'
    show FileExists;
import 'package:lanis/applets/data_storage/node_view.dart';
import 'package:lanis/generated/l10n.dart';
import 'package:liblanis/liblanis.dart';

import '../../utils/file_icons.dart';
import '../../utils/file_operations.dart';

/// Einstellung: neues Dateispeicher-Design (Experimente).
const String newStorageUiKey = 'new-storage-ui';

bool _storageUiOn(WidgetRef ref) =>
    ref.watch(sharedOverAccountSettingsProvider).getString(newStorageUiKey) ==
    '1';

/// Weiche für die Startseite des Dateispeichers.
class DataStorageHome extends ConsumerWidget {
  final Function? openDrawerCb;
  const DataStorageHome({super.key, this.openDrawerCb});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (_storageUiOn(ref)) {
      return NewStorageView(openDrawerCb: openDrawerCb);
    }
    return DataStorageRootView(openDrawerCb: openDrawerCb);
  }
}

/// Weiche für einen Unterordner.
class DataStorageNodeSwitch extends ConsumerWidget {
  final int nodeID;
  final String title;
  const DataStorageNodeSwitch({
    super.key,
    required this.nodeID,
    required this.title,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (_storageUiOn(ref)) {
      return NewStorageView(nodeId: nodeID, title: title);
    }
    return DataStorageNodeView(nodeID: nodeID, title: title);
  }
}

enum _Sort { name, nameDesc }

/// Neuer Dateispeicher: Ordner als Karten, Dateien mit Symbol, Größe, Datum
/// und "Auf dem Gerät"-Markierung, Filter im aktuellen Ordner,
/// Herunterziehen zum Aktualisieren und Sortierung.
class NewStorageView extends ConsumerStatefulWidget {
  final int? nodeId; // null = oberste Ebene
  final String? title;
  final Function? openDrawerCb;
  const NewStorageView({
    super.key,
    this.nodeId,
    this.title,
    this.openDrawerCb,
  });

  @override
  ConsumerState<NewStorageView> createState() => _NewStorageViewState();
}

class _NewStorageViewState extends ConsumerState<NewStorageView> {
  bool _loading = true;
  bool _error = false;
  List<FileNode> _files = [];
  List<FolderNode> _folders = [];
  String _filter = '';
  bool _filterOpen = false;
  _Sort _sort = _Sort.name;
  final TextEditingController _filterCtrl = TextEditingController();

  bool get _isRoot => widget.nodeId == null;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final parser = ref.read(dataStorageParserProvider);
      final (files, folders) = _isRoot
          ? await parser.getRoot()
          : await parser.getNode(widget.nodeId!);
      if (!mounted) return;
      setState(() {
        _files = files;
        _folders = folders;
        _loading = false;
        _error = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _loading = false;
      });
    }
  }

  bool _matches(String text) =>
      _filter.isEmpty || text.toLowerCase().contains(_filter.toLowerCase());

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final folders = _folders.where((f) => _matches(f.name)).toList()
      ..sort(
        (a, b) => _sort == _Sort.name
            ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
            : b.name.toLowerCase().compareTo(a.name.toLowerCase()),
      );
    final files = _files.where((f) => _matches(f.name)).toList()
      ..sort(
        (a, b) => _sort == _Sort.name
            ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
            : b.name.toLowerCase().compareTo(a.name.toLowerCase()),
      );

    return Scaffold(
      appBar: AppBar(
        title: _filterOpen
            ? TextField(
                controller: _filterCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'In diesem Ordner filtern',
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _filter = v.trim()),
              )
            : Text(
                _isRoot
                    ? AppLocalizations.of(context).storage
                    : (widget.title ?? ''),
              ),
        leading: _isRoot && widget.openDrawerCb != null
            ? IconButton(
                icon: const Icon(Icons.menu),
                onPressed: () => widget.openDrawerCb!(),
              )
            : null,
        actions: [
          IconButton(
            tooltip: _filterOpen ? 'Filter schließen' : 'Filtern',
            icon: Icon(_filterOpen ? Icons.close : Icons.filter_list_rounded),
            onPressed: () => setState(() {
              _filterOpen = !_filterOpen;
              if (!_filterOpen) {
                _filter = '';
                _filterCtrl.clear();
              }
            }),
          ),
          PopupMenuButton<_Sort>(
            tooltip: 'Sortieren',
            icon: const Icon(Icons.sort_rounded),
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _Sort.name, child: Text('Name A–Z')),
              PopupMenuItem(value: _Sort.nameDesc, child: Text('Name Z–A')),
            ],
          ),
          if (_isRoot) const AsyncSearchAnchor(),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 64, color: scheme.error),
                    const SizedBox(height: 12),
                    Text(
                      AppLocalizations.of(context).couldNotLoadDataStorage,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.refresh),
                      label: const Text('Nochmal versuchen'),
                      onPressed: () {
                        setState(() {
                          _loading = true;
                          _error = false;
                        });
                        _load();
                      },
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: (folders.isEmpty && files.isEmpty)
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        Icon(
                          _filter.isEmpty
                              ? Icons.folder_open_rounded
                              : Icons.search_off_rounded,
                          size: 56,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: Text(
                            _filter.isEmpty
                                ? 'Dieser Ordner ist leer'
                                : 'Nichts gefunden',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                      children: [
                        _Summary(
                          folders: folders.length,
                          files: files.length,
                        ),
                        if (folders.isNotEmpty) ...[
                          const _SectionLabel('Ordner'),
                          AdaptiveColumns(
                            minColumnWidth: 340,
                            maxColumns: 4,
                            children: [
                              for (final f in folders) _FolderCard(folder: f),
                            ],
                          ),
                        ],
                        if (files.isNotEmpty) ...[
                          const _SectionLabel('Dateien'),
                          AdaptiveColumns(
                            minColumnWidth: 340,
                            maxColumns: 4,
                            children: [
                              for (final f in files) _FileCard(file: f),
                            ],
                          ),
                        ],
                      ],
                    ),
            ),
    );
  }
}

class _Summary extends StatelessWidget {
  final int folders;
  final int files;
  const _Summary({required this.folders, required this.files});

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (folders > 0) '$folders Ordner',
      if (files > 0) '$files ${files == 1 ? 'Datei' : 'Dateien'}',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
      child: Text(
        parts.join(' · '),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _FolderCard extends StatelessWidget {
  final FolderNode folder;
  const _FolderCard({required this.folder});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      elevation: 0,
      color: scheme.secondaryContainer.withValues(alpha: 0.55),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          final title = Uri.encodeComponent(folder.name);
          context.push('/common/storage/folder/${folder.id}?title=$title');
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.folder_rounded,
                  color: scheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      folder.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (folder.subfolders > 0 || folder.desc.trim().isNotEmpty)
                      Text(
                        [
                          if (folder.subfolders > 0)
                            '${folder.subfolders} Unterordner',
                          if (folder.desc.trim().isNotEmpty) folder.desc.trim(),
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileCard extends ConsumerStatefulWidget {
  final FileNode file;
  const _FileCard({required this.file});

  @override
  ConsumerState<_FileCard> createState() => _FileCardState();
}

class _FileCardState extends ConsumerState<_FileCard> {
  FileExists _exists = FileExists.loading;

  @override
  void initState() {
    super.initState();
    Future.microtask(_check);
  }

  void _check() {
    final storage = ref.read(storageManagerProvider);
    if (storage == null) {
      if (mounted) setState(() => _exists = FileExists.no);
      return;
    }
    storage.doesFileExist(widget.file.downloadUrl, widget.file.name).then((v) {
      if (!mounted) return;
      setState(() => _exists = v ? FileExists.yes : FileExists.no);
    });
  }

  DownloadableFile get _dl => DownloadableFile(
    name: widget.file.name,
    size: widget.file.groesse,
    url: Uri.parse(widget.file.downloadUrl),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final f = widget.file;
    final onDevice = _exists == FileExists.yes;
    final details = [
      if (f.groesse.trim().isNotEmpty) f.groesse.trim(),
      if (f.aenderung.trim().isNotEmpty) f.aenderung.trim(),
    ].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => launchFile(context, _dl, _check),
        onLongPress: () => showFileModal(context, _dl),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  getIconByFileExtension(f.fileExtension),
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (f.hinweis != null && f.hinweis!.trim().isNotEmpty)
                      Text(
                        f.hinweis!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_exists != FileExists.loading)
                Tooltip(
                  message: onDevice ? 'Auf dem Gerät' : 'Noch nicht geladen',
                  child: Icon(
                    onDevice
                        ? Icons.download_done_rounded
                        : Icons.cloud_download_outlined,
                    color: onDevice ? Colors.green : scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
