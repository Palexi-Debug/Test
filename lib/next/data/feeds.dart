import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';

/// Stand eines Datenbereichs, so wie die Oberfläche ihn braucht.
class Feed<T> {
  final T? data;
  final bool offline;
  final bool failed;
  final DateTime? fetchedAt;

  const Feed({this.data, this.offline = false, this.failed = false, this.fetchedAt});

  bool get loading => data == null && !failed;

  static Feed<T> from<T>(FetcherResponse<T>? r) {
    if (r == null) return Feed<T>();
    return Feed<T>(
      data: r.content,
      offline: r.contentStatus == ContentStatus.offline,
      failed: r.status == FetcherStatus.error,
      fetchedAt: r.content == null ? null : r.fetchedAt,
    );
  }
}

/// Verbindet einen Lanis-Leser mit Riverpod und hält die Daten aktuell.
Stream<Feed<T>> _watch<T>(Ref ref, AppletParser<T> parser) {
  final controller = StreamController<Feed<T>>();
  final sub = parser.stream.listen((r) => controller.add(Feed.from<T>(r)));
  controller.add(Feed.from<T>(parser.latestResponse));
  parser.startAutoRefresh();
  unawaited(parser.fetchData());
  ref.onDispose(() {
    parser.stopAutoRefresh();
    sub.cancel();
    controller.close();
  });
  return controller.stream;
}

final timetableFeedProvider = StreamProvider<Feed<TimeTable>>(
  (ref) => _watch(ref, ref.watch(timetableParserProvider)),
);

final substitutionFeedProvider = StreamProvider<Feed<SubstitutionPlan>>(
  (ref) => _watch(ref, ref.watch(substitutionsParserProvider)),
);

/// Beide Bereiche neu laden.
Future<void> refreshFeeds(WidgetRef ref) async {
  await Future.wait([
    ref.read(timetableParserProvider).fetchData(forceRefresh: true),
    ref.read(substitutionsParserProvider).fetchData(forceRefresh: true),
  ]);
}
