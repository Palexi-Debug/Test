import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';

import '../logic/board_layout.dart';
import '../logic/plan_edits.dart';

/// Einstellungen der neuen App. Eigene Schlüssel mit "next.".
class Prefs {
  final ThemeMode mode;

  /// 0 = Farbe des Systems (Material You).
  final int seed;
  final BoardLayout board;

  final PlanEdits edits;

  const Prefs({
    required this.mode,
    required this.seed,
    required this.board,
    required this.edits,
  });

  Prefs copyWith({
    ThemeMode? mode,
    int? seed,
    BoardLayout? board,
    PlanEdits? edits,
  }) => Prefs(
    mode: mode ?? this.mode,
    seed: seed ?? this.seed,
    board: board ?? this.board,
    edits: edits ?? this.edits,
  );
}

class PrefsController extends Notifier<Prefs> {
  TypedSettings get _store => ref.read(sharedOverAccountSettingsProvider);

  @override
  Prefs build() {
    final store = ref.watch(sharedOverAccountSettingsProvider);
    return Prefs(
      mode:
          ThemeMode.values.asNameMap()[store.getString('next.theme')] ??
          ThemeMode.system,
      seed: int.tryParse(store.getString('next.seed') ?? '') ?? 0,
      board: BoardLayout.decode(store.getString('next.board2')),
      edits: PlanEdits.decode(store.getString('next.plan')),
    );
  }

  void setMode(ThemeMode mode) {
    _store.setString('next.theme', mode.name);
    state = state.copyWith(mode: mode);
  }

  void setSeed(int seed) {
    _store.setString('next.seed', '$seed');
    state = state.copyWith(seed: seed);
  }

  void setBoard(BoardLayout board) {
    _store.setString('next.board2', board.encode());
    state = state.copyWith(board: board);
  }

  void setEdits(PlanEdits edits) {
    _store.setString('next.plan', edits.encode());
    state = state.copyWith(edits: edits);
  }
}

final prefsProvider = NotifierProvider<PrefsController, Prefs>(
  PrefsController.new,
);
