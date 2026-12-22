import 'dart:math';

import 'package:dartchess/dartchess.dart';

import '../engine/engine_service.dart';
import 'game_phase.dart';
import 'move_classifier.dart';
import 'notation.dart';
import 'opening_book.dart';
import 'pgn_loader.dart';
import 'tactics.dart';
import 'win_probability.dart';

const int defaultDepth = 16;
const int bookDepth = 12;
const int defaultMovetimeMs = 1000;
const int secondDepth = 12;
const int secondMovetimeMs = 700;
const int bestLinePlies = 6;

class EngineProfile {
  const EngineProfile({
    required this.depth,
    required this.bookDepth,
    required this.movetimeMs,
    required this.secondDepth,
    required this.secondMovetimeMs,
  });

  final int depth;
  final int bookDepth;
  final int movetimeMs;
  final int secondDepth;
  final int secondMovetimeMs;
}

const EngineProfile fullProfile = EngineProfile(
  depth: defaultDepth,
  bookDepth: bookDepth,
  movetimeMs: defaultMovetimeMs,
  secondDepth: secondDepth,
  secondMovetimeMs: secondMovetimeMs,
);

const EngineProfile slimProfile = EngineProfile(
  depth: 12,
  bookDepth: 10,
  movetimeMs: 400,
  secondDepth: 10,
  secondMovetimeMs: 300,
);

const Set<MoveCategory> keyMomentCategories = {
  MoveCategory.brilliant,
  MoveCategory.great,
  MoveCategory.miss,
  MoveCategory.mistake,
  MoveCategory.blunder,
};

class PositionEval {
  const PositionEval(
    this.score, {
    this.bestMove,
    this.pv = const [],
    this.secondScore,
  });

  final Score score;
  final String? bestMove;
  final List<String> pv;
  final Score? secondScore;
}

class AnalyzedMove {
  const AnalyzedMove({
    required this.move,
    required this.before,
    required this.after,
    required this.evalBefore,
    required this.evalAfter,
    required this.loss,
    required this.category,
    required this.phase,
  });

  final GameMove move;
  final Position before;
  final Position after;
  final PositionEval evalBefore;
  final PositionEval evalAfter;
  final double loss;
  final MoveCategory category;
  final GamePhase phase;

  Side get side => move.side;

  String? get bestMoveSan => sanOf(before, evalBefore.bestMove);

  List<String> get bestLineSan =>
      lineToSan(before, evalBefore.pv, maxPlies: bestLinePlies);

  String get bestLineText => formatLine(before, bestLineSan);

  bool get playedBest =>
      category == MoveCategory.best ||
      category == MoveCategory.great ||
      category == MoveCategory.brilliant ||
      category == MoveCategory.book ||
      category == MoveCategory.forced;
}

class GameAnalysis {
  const GameAnalysis({
    required this.game,
    required this.evals,
    required this.moves,
    this.opening,
  });

  final LoadedGame game;
  final List<PositionEval> evals;
  final List<AnalyzedMove> moves;
  final Opening? opening;

  Iterable<AnalyzedMove> movesOf(Side side) =>
      moves.where((m) => m.side == side);

  double? accuracyOf(Side side) {
    final weights = volatilityWeights([for (final e in evals) accuracyWinPercent(e.score, Side.white)]);
    final losses = <double>[];
    final ws = <double>[];
    for (var i = 0; i < moves.length; i++) {
      final m = moves[i];
      if (m.side != side) continue;
      losses.add(max(0, accuracyWinPercent(m.evalBefore.score, side) - accuracyWinPercent(m.evalAfter.score, side)));
      ws.add(weights[i]);
    }
    return playerAccuracy(losses, weights: ws);
  }

  Map<MoveCategory, int> countsOf(Side side) {
    final counts = {for (final c in MoveCategory.values) c: 0};
    for (final m in movesOf(side)) {
      counts[m.category] = counts[m.category]! + 1;
    }
    return counts;
  }

  List<AnalyzedMove> get keyMoments =>
      moves.where((m) => keyMomentCategories.contains(m.category)).toList();
}

class AnalysisCancelled implements Exception {
  const AnalysisCancelled();
}

PositionEval? terminalEval(Position position) {
  if (position.isCheckmate) {
    return PositionEval(
      Score.cp(position.turn == Side.white ? -cpLimit : cpLimit),
    );
  }
  if (position.isStalemate) return const PositionEval(Score.cp(0));
  return null;
}

bool isSameMove(Position position, Move played, String uci) {
  final candidate = legalMoveFromUci(position, uci);
  if (candidate == null) return false;
  return position.play(candidate).fen == position.play(played).fen;
}

bool _hasSingleLegalMove(Position position) {
  var count = 0;
  for (final targets in position.legalMoves.values) {
    count += targets.size;
    if (count > 1) return false;
  }
  return count == 1;
}

Future<PositionEval> evaluatePosition(
  Position position,
  EngineService engine, {
  int movetimeMs = defaultMovetimeMs,
  int? depth = defaultDepth,
}) async {
  final terminal = terminalEval(position);
  if (terminal != null) return terminal;
  final e = await engine.evaluate(position.fen, movetimeMs: movetimeMs, depth: depth);
  return PositionEval(
    e.toWhiteScore(position.turn),
    bestMove: e.bestMove,
    pv: e.pv,
    secondScore: e.second?.toWhiteScore(position.turn),
  );
}

Future<List<PositionEval>> evaluatePositions(
  List<Position> positions,
  EngineService engine, {
  int movetimeMs = defaultMovetimeMs,
  int? depth = defaultDepth,
  int shallowCount = 0,
  int bookDepthLimit = bookDepth,
  int secondLineDepth = secondDepth,
  int secondLineMovetimeMs = secondMovetimeMs,
  List<Move>? played,
  void Function(int done, int total)? onProgress,
  bool Function()? isCancelled,
}) async {
  final result = <PositionEval>[];
  for (var i = 0; i < positions.length; i++) {
    if (isCancelled?.call() ?? false) throw const AnalysisCancelled();
    final position = positions[i];
    final d = i < shallowCount && depth != null ? min(depth, bookDepthLimit) : depth;
    var eval = await evaluatePosition(position, engine, movetimeMs: movetimeMs, depth: d);
    if (played != null && i < played.length && i >= shallowCount && _needsSecondLine(positions, played, i, eval)) {
      final best = eval.bestMove!;
      final others = legalUcis(position).where((u) => u != best).toList();
      if (others.isNotEmpty) {
        final second = await engine.evaluate(
          position.fen,
          movetimeMs: secondLineMovetimeMs,
          depth: secondLineDepth,
          searchMoves: others,
        );
        eval = PositionEval(
          eval.score,
          bestMove: eval.bestMove,
          pv: eval.pv,
          secondScore: second.toWhiteScore(position.turn),
        );
      }
    }
    result.add(eval);
    onProgress?.call(result.length, positions.length);
  }
  return result;
}

bool _needsSecondLine(List<Position> positions, List<Move> played, int i, PositionEval eval) {
  final best = eval.bestMove;
  final position = positions[i];
  if (best == null || !isSameMove(position, played[i], best)) return false;
  if (winPercentFor(eval.score, position.turn) >= greatMaxWinBefore) return false;
  if (i > 0 &&
      isRecapture(
        beforePrevious: positions[i - 1],
        previous: played[i - 1],
        before: position,
        move: played[i],
      )) {
    return false;
  }
  return true;
}

const int bookMaxGap = 2;

int bookPlyCount(LoadedGame game, OpeningBook? book) {
  if (book == null) return 0;
  var last = 0;
  for (var k = 1; k <= game.moves.length && k - last <= bookMaxGap + 1; k++) {
    if (book.contains(game.positions[k])) last = k;
  }
  return last;
}

MoveCategory classifySingleMove({
  required Position before,
  required Move move,
  required PositionEval evalBefore,
  required PositionEval evalAfter,
}) {
  if (_hasSingleLegalMove(before)) return MoveCategory.forced;
  final best = evalBefore.bestMove;
  final loss = moveLoss(before: evalBefore.score, after: evalAfter.score, mover: before.turn);
  return classifyByLoss(loss, isBest: best != null && isSameMove(before, move, best));
}

GameAnalysis buildAnalysis(
  LoadedGame game,
  List<PositionEval> evals, {
  OpeningBook? book,
}) {
  if (evals.length != game.positions.length) {
    throw ArgumentError('Оценок ${evals.length}, позиций ${game.positions.length}');
  }
  final moves = <AnalyzedMove>[];
  final bookPlies = bookPlyCount(game, book);
  Opening? opening;
  for (var i = 0; i < game.moves.length; i++) {
    final gm = game.moves[i];
    final side = gm.side;
    final before = game.positions[i];
    final after = game.positions[i + 1];
    final eb = evals[i];
    final ea = evals[i + 1];

    final inBook = i < bookPlies;
    if (inBook) opening = book!.openingOf(after) ?? opening;

    final best = eb.bestMove;
    final isBest = best != null && isSameMove(before, gm.move, best);
    final loss = moveLoss(before: eb.score, after: ea.score, mover: side);
    final winBefore = winPercentFor(eb.score, side);
    final second = eb.secondScore;
    final mateBefore = eb.score.forSide(side).mate;
    final mateAfter = ea.score.forSide(side).mate;

    final category = classifyMove(
      MoveContext(
        loss: loss,
        isBest: isBest,
        isForced: _hasSingleLegalMove(before),
        isBook: inBook,
        winBefore: winBefore,
        winAfter: winPercentFor(ea.score, side),
        winPrev: i > 0 ? winPercentFor(evals[i - 1].score, side) : null,
        secondGap: second == null ? null : winBefore - winPercentFor(second, side),
        isSacrifice: isSacrifice(before, gm.move, after),
        isRecapture: i > 0 &&
            isRecapture(
              beforePrevious: game.positions[i - 1],
              previous: game.moves[i - 1].move,
              before: before,
              move: gm.move,
            ),
        missedMate: mateBefore != null &&
            mateBefore > 0 &&
            !after.isCheckmate &&
            (mateAfter == null || mateAfter <= 0),
      ),
    );

    moves.add(
      AnalyzedMove(
        move: gm,
        before: before,
        after: after,
        evalBefore: eb,
        evalAfter: ea,
        loss: loss,
        category: category,
        phase: phaseOf(before),
      ),
    );
  }
  return GameAnalysis(
    game: game,
    evals: List.unmodifiable(evals),
    moves: List.unmodifiable(moves),
    opening: opening,
  );
}

Future<GameAnalysis> analyzeGame(
  LoadedGame game,
  EngineService engine, {
  OpeningBook? book,
  int movetimeMs = defaultMovetimeMs,
  int? depth = defaultDepth,
  EngineProfile? profile,
  void Function(int done, int total)? onProgress,
  bool Function()? isCancelled,
}) async {
  final evals = await evaluatePositions(
    game.positions,
    engine,
    movetimeMs: profile?.movetimeMs ?? movetimeMs,
    depth: profile?.depth ?? depth,
    bookDepthLimit: profile?.bookDepth ?? bookDepth,
    secondLineDepth: profile?.secondDepth ?? secondDepth,
    secondLineMovetimeMs: profile?.secondMovetimeMs ?? secondMovetimeMs,
    shallowCount: bookPlyCount(game, book),
    played: [for (final m in game.moves) m.move],
    onProgress: onProgress,
    isCancelled: isCancelled,
  );
  return buildAnalysis(game, evals, book: book);
}
