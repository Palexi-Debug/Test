import 'package:dart_date/dart_date.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';

import 'package:lanis/generated/l10n.dart';
import 'package:lanis/utils/applet_settings.dart';
import 'package:lanis/utils/watch_sync.dart';
import 'package:lanis/view/wear/wear_mode.dart';
import 'error_view.dart';

typedef RefreshFunction = Future<void> Function();
typedef UpdateSetting = Future<void> Function(String key, dynamic value);
typedef BuilderFunction<T> =
    Widget Function(
      BuildContext,
      T,
      AccountType,
      Map<String, dynamic>,
      UpdateSetting,
      RefreshFunction? refresh,
    );

class CombinedAppletBuilder<T> extends ConsumerStatefulWidget {
  final AppletParser<T> parser;
  final String phpUrl;
  final Map<String, dynamic> settingsDefaults;
  final AccountType accountType;
  final BuilderFunction<T> builder;
  final bool showErrorAppBar;
  final AppBar? loadingAppBar;

  const CombinedAppletBuilder({
    super.key,
    required this.parser,
    required this.phpUrl,
    required this.settingsDefaults,
    required this.accountType,
    required this.builder,
    this.showErrorAppBar = false,
    this.loadingAppBar,
  });

  @override
  ConsumerState<CombinedAppletBuilder<T>> createState() =>
      _CombinedAppletBuilderState<T>();
}

class _CombinedAppletBuilderState<T>
    extends ConsumerState<CombinedAppletBuilder<T>>
    with WidgetsBindingObserver {
  DateTime? _pausedAt;

  late Map<String, dynamic> appletSettings;
  bool _loading = true;
  bool _fetchStarted = false;

  Widget _loadingState() {
    return Scaffold(
      appBar: widget.loadingAppBar,
      body: const Center(child: CircularProgressIndicator()),
    );
  }

  String _settingKey(String key) => '${widget.phpUrl}/$key';

  void initSettings() {
    final settings = ref.read(accountSpecificSettingsProvider);
    final loaded = <String, dynamic>{};
    for (final entry in widget.settingsDefaults.entries) {
      if (settings == null) {
        loaded[entry.key] = entry.value;
        continue;
      }
      loaded[entry.key] = resolveStoredAppletSetting(
        settings,
        _settingKey(entry.key),
        entry.value,
      );
    }
    appletSettings = loaded;
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _updateSetting(String key, dynamic value) async {
    final settings = ref.read(accountSpecificSettingsProvider);
    if (settings == null) return;
    final namespaced = _settingKey(key);
    persistAppletSetting(settings, namespaced, value);
    if (widget.phpUrl == 'stundenplan.php' &&
        const ['custom-lessons', 'hidden-lessons', 'lesson-colors']
            .contains(key)) {
      syncTimetableToWatch(settings);
    }
    setState(() {
      if (value is Map) {
        appletSettings[key] = Map<String, dynamic>.from(value);
      } else {
        appletSettings[key] = value;
      }
    });
  }

  void _syncVisibility() {
    // IndexedStack disables [TickerMode] for offstage branches.
    final active = TickerMode.of(context);
    if (active) {
      widget.parser.startAutoRefresh();
      if (!_fetchStarted) {
        _fetchStarted = true;
        widget.parser.fetchData();
      }
    } else {
      widget.parser.stopAutoRefresh();
    }
  }

  /// Nach längerer Zeit im Hintergrund beim Zurückkehren sofort aktualisieren
  /// (der Zeitgeber steht im Hintergrund still, die Sitzung ist oft abgelaufen).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _pausedAt;
      _pausedAt = null;
      if (since != null &&
          DateTime.now().difference(since) > const Duration(minutes: 3) &&
          mounted &&
          TickerMode.of(context)) {
        widget.parser.fetchData(forceRefresh: true);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      initSettings();
      _syncVisibility();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncVisibility();
  }

  @override
  void didUpdateWidget(covariant CombinedAppletBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parser != widget.parser ||
        oldWidget.phpUrl != widget.phpUrl) {
      oldWidget.parser.stopAutoRefresh();
      setState(() {
        _loading = true;
        _fetchStarted = false;
      });
      initSettings();
      _syncVisibility();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.parser.stopAutoRefresh();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: widget.parser.stream,
      initialData: widget.parser.latestResponse,
      builder: (context, snapshot) {
        if (snapshot.hasError || snapshot.data?.status == FetcherStatus.error) {
          return Scaffold(
            body: AppletErrorView(
              showAppBar: widget.showErrorAppBar,
              error: snapshot.data!.contentStatus == ContentStatus.offline
                  ? NoConnectionException()
                  : snapshot.data!.error != null
                  ? (snapshot.data!.error!.exception is Exception
                        ? snapshot.data!.error!.exception as Exception
                        : UnknownException(
                            snapshot.data!.error!.exception.toString(),
                          ))
                  : UnknownException(),
              stack: snapshot.data!.error?.stackTrace,
              retry: snapshot.data!.contentStatus == ContentStatus.online
                  ? () => widget.parser.fetchData(forceRefresh: true)
                  : null,
            ),
          );
        } else if (!snapshot.hasData ||
            snapshot.data?.status == FetcherStatus.fetching ||
            _loading) {
          return _loadingState();
        } else {
          return Column(
            mainAxisSize: MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              if (snapshot.data?.contentStatus == ContentStatus.offline &&
                  WearMode.enabled)
                // Uhr: kleiner Hinweis, passt auch auf runde Displays.
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.wifi_off_rounded,
                            size: 12,
                            color: Theme.of(
                              context,
                            ).colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Veraltet · ${snapshot.data?.fetchedAt.format('HH:mm')}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(
                                context,
                              ).colorScheme.onErrorContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (snapshot.data?.contentStatus == ContentStatus.offline)
                Container(
                  width: double.infinity,
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: SafeArea(
                    left: false,
                    right: false,
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12.0,
                        vertical: 8.0,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: Theme.of(
                              context,
                            ).colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Veraltete Daten (offline)',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onErrorContainer,
                                      ),
                                ),
                                Text(
                                  'Stand: ${snapshot.data?.fetchedAt.format('EEEE, dd.MM.yyyy')} um ${snapshot.data?.fetchedAt.format('HH:mm')} Uhr. Die Daten können veraltet sein.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onErrorContainer,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop:
                      snapshot.data?.contentStatus == ContentStatus.offline,
                  child: widget.builder(
                    context,
                    snapshot.data!.content as T,
                    widget.accountType,
                    appletSettings,
                    _updateSetting,
                    () async {
                      await widget.parser.fetchData(forceRefresh: true);
                    },
                  ),
                ),
              ),
            ],
          );
        }
      },
    );
  }
}
