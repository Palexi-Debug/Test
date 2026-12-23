import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:liblanis/liblanis.dart';

import '../logic/board_layout.dart';

/// Einstellungen der neuen App. Eigene Schlüssel mit "next.".
class Prefs {
  final ThemeMode mode;

  /// 0 = Farbe des Systems (Material You).
  final int seed;
  final BoardLayout board;

  const Prefs({required this.mode, required this.seed, required this.board});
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
      board: BoardLayout.decode(store.getString('next.board')),
    );
  }

  void setMode(ThemeMode mode) {
    _store.setString('next.theme', mode.name);
    state = Prefs(mode: mode, seed: state.seed, board: state.board);
  }

  void setSeed(int seed) {
    _store.setString('next.seed', '$seed');
    state = Prefs(mode: state.mode, seed: seed, board: state.board);
  }

  void setBoard(BoardLayout board) {
    _store.setString('next.board', board.encode());
    state = Prefs(mode: state.mode, seed: state.seed, board: board);
  }
}

final prefsProvider = NotifierProvider<PrefsController, Prefs>(
  PrefsController.new,
);
