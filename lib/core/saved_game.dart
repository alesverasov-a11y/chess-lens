import 'dart:convert';

import 'package:dartchess/dartchess.dart';

import 'game_analyzer.dart';
import 'pgn_loader.dart';
import 'win_probability.dart';

enum GameOutcome { win, loss, draw, unknown }

enum TimeClass { bullet, blitz, rapid, classical, daily, unknown }

const int bulletLimitSeconds = 180;
const int blitzLimitSeconds = 600;
const int rapidLimitSeconds = 3600;
const int incrementMoves = 40;
const int savedPvPlies = bestLinePlies;

TimeClass timeClassOf(String? timeControl) {
  final tc = timeControl?.trim();
  if (tc == null || tc.isEmpty || tc == '-' || tc == '?') return TimeClass.unknown;
  if (tc.contains('/')) return TimeClass.daily;
  final parts = tc.split('+');
  final base = int.tryParse(parts.first);
  if (base == null) return TimeClass.unknown;
  final inc = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  final total = base + incrementMoves * inc;
  if (total < bulletLimitSeconds) return TimeClass.bullet;
  if (total < blitzLimitSeconds) return TimeClass.blitz;
  if (total < rapidLimitSeconds) return TimeClass.rapid;
  return TimeClass.classical;
}

GameOutcome outcomeFor(String result, Side side) {
  switch (result.trim()) {
    case '1-0':
      return side == Side.white ? GameOutcome.win : GameOutcome.loss;
    case '0-1':
      return side == Side.black ? GameOutcome.win : GameOutcome.loss;
    case '1/2-1/2':
      return GameOutcome.draw;
  }
  return GameOutcome.unknown;
}

String _escape(String v) => v.replaceAll(r'\', r'\\').replaceAll('"', r'\"');

String pgnOf(LoadedGame game) {
  final b = StringBuffer();
  for (final e in game.headers.entries) {
    b.writeln('[${e.key} "${_escape(e.value)}"]');
  }
  b.writeln();
  final parts = <String>[];
  for (var i = 0; i < game.moves.length; i++) {
    final m = game.moves[i];
    if (m.side == Side.white) {
      parts.add('${m.moveNumber}. ${m.san}');
    } else {
      parts.add(i == 0 ? '${m.moveNumber}... ${m.san}' : m.san);
    }
  }
  parts.add(game.result);
  b.writeln(parts.join(' '));
  return b.toString();
}

Map<String, Object?> _scoreJson(Score s) => s.mate != null ? {'m': s.mate} : {'c': s.cp};

Score _scoreFrom(Map<String, Object?> j) => j['m'] != null ? Score.mate(j['m']! as int) : Score.cp(j['c']! as int);

Map<String, Object?> evalToJson(PositionEval e) => {
  's': _scoreJson(e.score),
  if (e.bestMove != null) 'b': e.bestMove,
  if (e.pv.isNotEmpty) 'p': e.pv.take(savedPvPlies).join(' '),
  if (e.secondScore != null) 's2': _scoreJson(e.secondScore!),
};

PositionEval evalFromJson(Map<String, Object?> j) {
  final pv = j['p'] as String?;
  final second = j['s2'] as Map?;
  return PositionEval(
    _scoreFrom((j['s']! as Map).cast()),
    bestMove: j['b'] as String?,
    pv: pv == null || pv.isEmpty ? const [] : pv.split(' '),
    secondScore: second == null ? null : _scoreFrom(second.cast()),
  );
}

String encodeAnalysis(GameAnalysis analysis) => jsonEncode({
  'pgn': pgnOf(analysis.game),
  'evals': analysis.evals.map(evalToJson).toList(),
});

({LoadedGame game, List<PositionEval> evals}) decodeAnalysis(String body) {
  final j = (jsonDecode(body) as Map).cast<String, Object?>();
  return (
    game: loadPgn(j['pgn']! as String),
    evals: [for (final e in j['evals']! as List) evalFromJson((e as Map).cast())],
  );
}

String? _header(LoadedGame g, String key) {
  final v = g.headers[key]?.trim();
  return v == null || v.isEmpty || v == '?' || v == '-' ? null : v;
}

class GameMeta {
  const GameMeta({
    required this.id,
    required this.white,
    required this.black,
    required this.result,
    required this.moves,
    required this.side,
    required this.savedAt,
    this.whiteElo,
    this.blackElo,
    this.date,
    this.timeControl,
    this.opening,
    this.whiteAccuracy,
    this.blackAccuracy,
    this.compressed = false,
  });

  factory GameMeta.of(GameAnalysis a, {required String id, required Side side, required DateTime savedAt}) {
    final g = a.game;
    return GameMeta(
      id: id,
      white: g.white,
      black: g.black,
      whiteElo: _header(g, 'WhiteElo'),
      blackElo: _header(g, 'BlackElo'),
      result: g.result,
      date: _header(g, 'Date'),
      timeControl: _header(g, 'TimeControl'),
      opening: a.opening?.name,
      moves: (g.moves.length + 1) ~/ 2,
      whiteAccuracy: a.accuracyOf(Side.white),
      blackAccuracy: a.accuracyOf(Side.black),
      side: side,
      savedAt: savedAt,
    );
  }

  factory GameMeta.fromJson(Map<String, Object?> j) => GameMeta(
    id: j['id']! as String,
    white: j['white']! as String,
    black: j['black']! as String,
    whiteElo: j['whiteElo'] as String?,
    blackElo: j['blackElo'] as String?,
    result: j['result']! as String,
    date: j['date'] as String?,
    timeControl: j['tc'] as String?,
    opening: j['opening'] as String?,
    moves: j['moves']! as int,
    whiteAccuracy: (j['accW'] as num?)?.toDouble(),
    blackAccuracy: (j['accB'] as num?)?.toDouble(),
    side: Side.values.byName(j['side']! as String),
    savedAt: DateTime.fromMillisecondsSinceEpoch(j['savedAt']! as int),
    compressed: j['z'] == true,
  );

  final String id;
  final String white;
  final String black;
  final String? whiteElo;
  final String? blackElo;
  final String result;
  final String? date;
  final String? timeControl;
  final String? opening;
  final int moves;
  final double? whiteAccuracy;
  final double? blackAccuracy;
  final Side side;
  final DateTime savedAt;
  final bool compressed;

  Side sideFor(String? username) {
    final name = username?.trim().toLowerCase() ?? '';
    if (name.isNotEmpty && black.trim().toLowerCase() == name) return Side.black;
    return Side.white;
  }

  GameOutcome outcomeOf(String? username) => outcomeFor(result, sideFor(username));

  TimeClass get timeClass => timeClassOf(timeControl);

  GameMeta copyWith({Side? side, bool? compressed}) => GameMeta(
    id: id,
    white: white,
    black: black,
    whiteElo: whiteElo,
    blackElo: blackElo,
    result: result,
    date: date,
    timeControl: timeControl,
    opening: opening,
    moves: moves,
    whiteAccuracy: whiteAccuracy,
    blackAccuracy: blackAccuracy,
    side: side ?? this.side,
    savedAt: savedAt,
    compressed: compressed ?? this.compressed,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'white': white,
    'black': black,
    'whiteElo': whiteElo,
    'blackElo': blackElo,
    'result': result,
    'date': date,
    'tc': timeControl,
    'opening': opening,
    'moves': moves,
    'accW': whiteAccuracy,
    'accB': blackAccuracy,
    'side': side.name,
    'savedAt': savedAt.millisecondsSinceEpoch,
    'z': compressed,
  };
}
