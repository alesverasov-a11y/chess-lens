import 'package:dartchess/dartchess.dart';

import 'game_phase.dart';

const int sacrificeMinValue = 3;
const int sacrificeMinNet = 2;

int _value(Role role) => role == Role.king ? 100 : pieceValues[role]!;

bool isEnPrise(Board board, Square square) {
  final piece = board.pieceAt(square);
  if (piece == null || piece.role == Role.king) return false;
  final attackers = board.attacksTo(square, piece.color.opposite);
  if (attackers.isEmpty) return false;
  final defended = board.attacksTo(square, piece.color).isNotEmpty;
  if (!defended) return true;
  var cheapest = 1000;
  for (final sq in attackers.squares) {
    final role = board.pieceAt(sq)!.role;
    if (role == Role.king) continue;
    if (_value(role) < cheapest) cheapest = _value(role);
  }
  return cheapest < _value(piece.role);
}

int maxEnPriseValue(Board board, Side side) {
  var best = 0;
  for (final sq in board.bySide(side).squares) {
    final role = board.pieceAt(sq)!.role;
    if (role == Role.king || role == Role.pawn) continue;
    if (isEnPrise(board, sq) && pieceValues[role]! > best) best = pieceValues[role]!;
  }
  return best;
}

int capturedValue(Position before, Move move) {
  if (move is! NormalMove) return 0;
  final target = before.board.pieceAt(move.to);
  if (target != null && target.color != before.turn) return pieceValues[target.role]!;
  final piece = before.board.pieceAt(move.from);
  if (piece?.role == Role.pawn && move.to == before.epSquare) return 1;
  return 0;
}

bool isSacrifice(Position before, Move move, Position after) {
  final hanging = maxEnPriseValue(after.board, before.turn);
  if (hanging < sacrificeMinValue) return false;
  if (hanging <= maxEnPriseValue(before.board, before.turn)) return false;
  return hanging - capturedValue(before, move) >= sacrificeMinNet;
}

bool isRecapture({
  required Position beforePrevious,
  required Move previous,
  required Position before,
  required Move move,
}) {
  if (previous is! NormalMove || move is! NormalMove) return false;
  return move.to == previous.to &&
      capturedValue(beforePrevious, previous) > 0 &&
      capturedValue(before, move) > 0;
}
