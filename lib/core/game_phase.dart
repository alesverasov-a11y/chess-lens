import 'package:dartchess/dartchess.dart';

enum GamePhase { opening, middlegame, endgame }

const int openingLastMove = 10;
const int endgameMaxMaterial = 16;

const Map<Role, int> pieceValues = {
  Role.pawn: 1,
  Role.knight: 3,
  Role.bishop: 3,
  Role.rook: 5,
  Role.queen: 9,
  Role.king: 0,
};

int nonPawnMaterial(Board board) {
  var total = 0;
  for (final role in const [Role.knight, Role.bishop, Role.rook, Role.queen]) {
    total += board.byRole(role).size * pieceValues[role]!;
  }
  return total;
}

GamePhase phaseOf(Position position) {
  if (nonPawnMaterial(position.board) <= endgameMaxMaterial) {
    return GamePhase.endgame;
  }
  if (position.fullmoves <= openingLastMove) return GamePhase.opening;
  return GamePhase.middlegame;
}
