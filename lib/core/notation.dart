import 'package:dartchess/dartchess.dart';

Move? legalMoveFromUci(Position position, String? uci) {
  if (uci == null) return null;
  final parsed = Move.parse(uci);
  if (parsed == null) return null;
  final move = parsed is NormalMove ? position.normalizeMove(parsed) : parsed;
  return position.isLegal(move) ? move : null;
}

String uciOf(Position position, Move move) {
  if (move is NormalMove) {
    final piece = position.board.pieceAt(move.from);
    final target = position.board.pieceAt(move.to);
    if (piece?.role == Role.king && target?.role == Role.rook && target?.color == piece?.color) {
      final file = move.to.file > move.from.file ? 6 : 2;
      return '${move.from.name}${Square.fromCoords(File(file), move.from.rank).name}';
    }
  }
  return move.uci;
}

List<String> legalUcis(Position position) {
  final result = <String>[];
  for (final entry in position.legalMoves.entries) {
    final from = entry.key;
    final piece = position.board.pieceAt(from);
    for (final to in entry.value.squares) {
      final promotes = piece?.role == Role.pawn && (to.rank == 0 || to.rank == 7);
      if (promotes) {
        for (final role in const [Role.queen, Role.rook, Role.bishop, Role.knight]) {
          result.add(NormalMove(from: from, to: to, promotion: role).uci);
        }
      } else {
        result.add(uciOf(position, NormalMove(from: from, to: to)));
      }
    }
  }
  return result;
}

String? sanOf(Position position, String? uci) {
  final move = legalMoveFromUci(position, uci);
  return move == null ? null : position.makeSan(move).$2;
}

List<String> lineToSan(Position position, List<String> uci, {int maxPlies = 6}) {
  final result = <String>[];
  var pos = position;
  for (final u in uci.take(maxPlies)) {
    final move = legalMoveFromUci(pos, u);
    if (move == null) break;
    final (next, san) = pos.makeSan(move);
    result.add(san);
    pos = next;
  }
  return result;
}

String formatLine(Position position, List<String> san) {
  final parts = <String>[];
  var number = position.fullmoves;
  var side = position.turn;
  for (var i = 0; i < san.length; i++) {
    if (side == Side.white) {
      parts.add('$number. ${san[i]}');
    } else {
      parts.add(i == 0 ? '$number... ${san[i]}' : san[i]);
      number++;
    }
    side = side.opposite;
  }
  return parts.join(' ');
}
