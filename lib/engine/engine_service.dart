import 'package:dartchess/dartchess.dart';

import '../core/win_probability.dart';

const int engineMultiPv = 1;

Score relativeToWhite({int? cp, int? mate, required Side turn}) {
  final Score relative;
  if (mate != null) {
    relative = mate == 0 ? const Score.cp(-cpLimit) : Score.mate(mate);
  } else {
    relative = Score.cp(cp ?? 0);
  }
  return relative.forSide(turn);
}

class EngineLine {
  const EngineLine({this.cp, this.mate, this.pv = const []});

  final int? cp;
  final int? mate;
  final List<String> pv;

  Score toWhiteScore(Side turn) => relativeToWhite(cp: cp, mate: mate, turn: turn);
}

class EngineEval {
  const EngineEval({
    this.cp,
    this.mate,
    this.bestMove,
    this.pv = const [],
    this.second,
  });

  final int? cp;
  final int? mate;
  final String? bestMove;
  final List<String> pv;
  final EngineLine? second;

  Score toWhiteScore(Side turn) => relativeToWhite(cp: cp, mate: mate, turn: turn);

  static EngineEval? parseUciOutput(Iterable<String> lines) {
    final byIndex = <int, EngineLine>{};
    for (final raw in lines) {
      final tokens = raw.trim().split(RegExp(r'\s+'));
      if (tokens.isEmpty) continue;
      if (tokens.first == 'info') {
        final line = _parseInfo(tokens);
        if (line != null) byIndex[line.$1] = line.$2;
      } else if (tokens.first == 'bestmove') {
        final move = tokens.length > 1 && tokens[1] != '(none)' ? tokens[1] : null;
        final top = byIndex[1];
        final pv = top?.pv ?? const <String>[];
        return EngineEval(
          cp: top?.cp,
          mate: top?.mate,
          bestMove: move,
          pv: pv.isNotEmpty && pv.first == move ? pv : [?move],
          second: byIndex[2],
        );
      }
    }
    return null;
  }

  static (int, EngineLine)? _parseInfo(List<String> tokens) {
    final s = tokens.indexOf('score');
    if (s < 0 || s + 2 >= tokens.length) return null;
    final value = int.tryParse(tokens[s + 2]);
    if (value == null) return null;
    final m = tokens.indexOf('multipv');
    final index = m >= 0 && m + 1 < tokens.length ? int.tryParse(tokens[m + 1]) ?? 1 : 1;
    final p = tokens.indexOf('pv');
    final pv = p >= 0 ? tokens.sublist(p + 1) : const <String>[];
    return switch (tokens[s + 1]) {
      'cp' => (index, EngineLine(cp: value, pv: pv)),
      'mate' => (index, EngineLine(mate: value, pv: pv)),
      _ => null,
    };
  }
}

abstract interface class EngineService {
  String get id;

  Future<void> init();

  Future<EngineEval> evaluate(
    String fen, {
    required int movetimeMs,
    int? depth,
    List<String>? searchMoves,
  });

  Future<void> dispose();
}
