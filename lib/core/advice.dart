import 'package:dartchess/dartchess.dart';

import 'game_analyzer.dart';
import 'game_phase.dart';
import 'move_classifier.dart';
import 'notation.dart';

enum AdviceKind { missedMate, blunder, pattern, phase }

class Advice {
  const Advice({required this.kind, required this.text, this.moveNumber});

  final AdviceKind kind;
  final String text;
  final int? moveNumber;

  @override
  String toString() => text;
}

const int patternMinErrors = 2;

const Map<GamePhase, String> _phaseIn = {
  GamePhase.opening: 'в дебюте',
  GamePhase.middlegame: 'в миттельшпиле',
  GamePhase.endgame: 'в эндшпиле',
};

const Map<MoveCategory, String> categoryNames = {
  MoveCategory.brilliant: 'блестящий',
  MoveCategory.great: 'отличный',
  MoveCategory.best: 'лучший',
  MoveCategory.excellent: 'очень хороший',
  MoveCategory.good: 'хороший',
  MoveCategory.book: 'дебютный',
  MoveCategory.inaccuracy: 'неточность',
  MoveCategory.mistake: 'ошибка',
  MoveCategory.miss: 'упущение',
  MoveCategory.blunder: 'зевок',
  MoveCategory.forced: 'вынужденный',
};

const Map<Role, String> _pieceAccusative = {
  Role.pawn: 'пешку',
  Role.knight: 'коня',
  Role.bishop: 'слона',
  Role.rook: 'ладью',
  Role.queen: 'ферзя',
};

String _pct(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

Piece? _capturedPiece(Position position, String? uci) {
  final move = legalMoveFromUci(position, uci);
  if (move is! NormalMove) return null;
  final target = position.board.pieceAt(move.to);
  if (target == null || target.color == position.turn) return null;
  return target;
}

String _better(AnalyzedMove m) {
  final best = m.bestMoveSan;
  return best == null ? '' : ' Сильнее было $best.';
}

List<Advice> buildAdvice(GameAnalysis analysis, Side player) {
  final mine = analysis.movesOf(player).toList();
  return [
    ..._missedMates(mine),
    ..._blunders(mine),
    ..._patterns(mine),
    ..._worstPhase(mine),
  ];
}

Iterable<Advice> _missedMates(List<AnalyzedMove> moves) sync* {
  for (final m in moves) {
    final mateBefore = m.evalBefore.score.forSide(m.side).mate;
    if (mateBefore == null || mateBefore <= 0) continue;
    if (m.after.isCheckmate) continue;
    final mateAfter = m.evalAfter.score.forSide(m.side).mate;
    if (mateAfter != null && mateAfter > 0) continue;
    yield Advice(
      kind: AdviceKind.missedMate,
      moveNumber: m.move.moveNumber,
      text: 'Ход ${m.move.label}: пропущен форсированный мат в $mateBefore.${_better(m)}',
    );
  }
}

Iterable<Advice> _blunders(List<AnalyzedMove> moves) sync* {
  for (final m in moves) {
    if (!isError(m.category)) continue;
    final name = categoryNames[m.category]!;
    final reply = m.evalAfter.bestMove;
    final replySan = sanOf(m.after, reply);
    final opponentMate = m.evalAfter.score.forSide(m.side.opposite).mate;
    if (opponentMate != null && opponentMate > 0) {
      final via = replySan == null ? '' : ' (начиная с $replySan)';
      yield Advice(
        kind: AdviceKind.blunder,
        moveNumber: m.move.moveNumber,
        text: 'Ход ${m.move.label} — $name: после него у соперника мат в $opponentMate$via.${_better(m)}',
      );
      continue;
    }
    final captured = _capturedPiece(m.after, reply);
    if (captured != null && pieceValues[captured.role]! >= 3) {
      yield Advice(
        kind: AdviceKind.blunder,
        moveNumber: m.move.moveNumber,
        text: 'Ход ${m.move.label} — $name: соперник выигрывает ${_pieceAccusative[captured.role]} ходом $replySan.${_better(m)}',
      );
    }
  }
}

Map<GamePhase, List<AnalyzedMove>> _byPhase(List<AnalyzedMove> moves) {
  final result = <GamePhase, List<AnalyzedMove>>{};
  for (final m in moves) {
    result.putIfAbsent(m.phase, () => []).add(m);
  }
  return result;
}

Iterable<Advice> _patterns(List<AnalyzedMove> moves) sync* {
  for (final entry in _byPhase(moves).entries) {
    final errors = entry.value.where((m) => isError(m.category)).toList();
    if (errors.length < patternMinErrors) continue;
    final list = errors.map((m) => m.move.label).join(', ');
    yield Advice(
      kind: AdviceKind.pattern,
      moveNumber: errors.first.move.moveNumber,
      text: 'Повторяющаяся проблема ${_phaseIn[entry.key]}: ошибок и зевков — ${errors.length} ($list). Стоит отдельно позаниматься этой стадией партии.',
    );
  }
}

Iterable<Advice> _worstPhase(List<AnalyzedMove> moves) sync* {
  final phases = _byPhase(moves);
  GamePhase? worst;
  var worstAvg = -1.0;
  for (final entry in phases.entries) {
    final avg =
        entry.value.fold<double>(0, (s, m) => s + m.loss) / entry.value.length;
    if (avg > worstAvg) {
      worstAvg = avg;
      worst = entry.key;
    }
  }
  if (worst == null) return;
  final phaseMoves = phases[worst]!;
  final costliest = phaseMoves.reduce((a, b) => b.loss > a.loss ? b : a);
  if (costliest.loss < inaccuracyThreshold) return;
  final errors = phaseMoves.where((m) => isError(m.category)).length;
  yield Advice(
    kind: AdviceKind.phase,
    moveNumber: costliest.move.moveNumber,
    text: 'Слабее всего вы сыграли ${_phaseIn[worst]}: средняя потеря ${_pct(worstAvg)}% вероятности выигрыша, ошибок и зевков — $errors. Самый дорогой ход — ${costliest.move.label} (${categoryNames[costliest.category]}).',
  );
}
