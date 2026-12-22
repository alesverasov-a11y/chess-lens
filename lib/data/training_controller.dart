import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/game_analyzer.dart';
import '../core/puzzle.dart';
import '../core/training.dart';

const String puzzleAsset = 'assets/puzzles/puzzles.tsv';
const String trainingKey = 'training.v1';

Future<List<Puzzle>> loadPuzzleBank() async {
  final tsv = await rootBundle.loadString(puzzleAsset);
  return compute(parsePuzzleBank, tsv);
}

class Training extends ChangeNotifier {
  Training({Future<List<Puzzle>> Function()? bankLoader, this.persist = true})
    : _bankLoader = bankLoader ?? loadPuzzleBank;

  final Future<List<Puzzle>> Function() _bankLoader;
  final bool persist;
  TrainingState state = TrainingState();
  List<Puzzle> bank = const [];
  bool ready = false;
  Future<void>? _loading;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(trainingKey);
      if (raw != null) {
        try {
          state = TrainingState.fromJson((jsonDecode(raw) as Map).cast());
        } on Object {
          state = TrainingState();
        }
      }
    }
    bank = await _bankLoader();
    ready = true;
    notifyListeners();
  }

  Future<void> _save() async {
    if (!persist) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(trainingKey, jsonEncode(state.toJson()));
  }

  Puzzle? next({String? theme, Set<String> exclude = const {}}) => state.next(bank, theme: theme, exclude: exclude);

  List<Puzzle> dailyPlan() => state.dailyPlan(bank, DateTime.now());

  List<Puzzle> due() => state.due(bank, DateTime.now());

  RatingChange record(Puzzle puzzle, {required bool solved}) {
    final change = state.record(puzzle, solved: solved, now: DateTime.now());
    notifyListeners();
    _save();
    return change;
  }

  void addGame(GameAnalysis analysis, Side side) {
    state.addGame(analysis, side);
    notifyListeners();
    _save();
  }
}
