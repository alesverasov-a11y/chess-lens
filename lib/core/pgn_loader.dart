import 'package:dartchess/dartchess.dart';

class PgnLoadException implements Exception {
  const PgnLoadException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GameMove {
  const GameMove({
    required this.san,
    required this.move,
    required this.moveNumber,
    required this.side,
  });

  final String san;
  final Move move;
  final int moveNumber;
  final Side side;

  String get label =>
      side == Side.white ? '$moveNumber. $san' : '$moveNumber... $san';
}

class LoadedGame {
  const LoadedGame({
    required this.headers,
    required this.positions,
    required this.moves,
  });

  final Map<String, String> headers;
  final List<Position> positions;
  final List<GameMove> moves;

  String get white => headers['White'] ?? '?';
  String get black => headers['Black'] ?? '?';
  String get result => headers['Result'] ?? '*';

  Side? sideOf(String? username) {
    final name = username?.trim().toLowerCase();
    if (name == null || name.isEmpty) return null;
    if (white.toLowerCase() == name) return Side.white;
    if (black.toLowerCase() == name) return Side.black;
    return null;
  }
}

const Set<String> _standardVariants = {
  'standard',
  'chess',
  'normal',
  'classical',
  'from position',
};

LoadedGame loadPgn(String text) {
  final source = text.trim();
  if (source.isEmpty) throw const PgnLoadException('PGN пустой.');

  final game = PgnGame.parsePgn(source);
  final variant = game.headers['Variant'];
  if (variant != null &&
      !_standardVariants.contains(variant.trim().toLowerCase())) {
    throw PgnLoadException(
      'Вариант «$variant» не поддерживается: разбираются только обычные шахматы.',
    );
  }

  Position position;
  try {
    position = PgnGame.startingPosition(game.headers);
  } on PositionSetupException {
    throw const PgnLoadException('Некорректная начальная позиция (FEN) в PGN.');
  }

  final positions = <Position>[position];
  final moves = <GameMove>[];
  for (final node in game.moves.mainline()) {
    final number = position.fullmoves;
    final side = position.turn;
    final move = position.parseSan(node.san);
    if (move == null) {
      final label = side == Side.white ? '$number.' : '$number...';
      throw PgnLoadException('Недопустимый ход $label ${node.san}.');
    }
    moves.add(
      GameMove(san: node.san, move: move, moveNumber: number, side: side),
    );
    position = position.play(move);
    positions.add(position);
  }

  if (moves.isEmpty) throw const PgnLoadException('В PGN нет ходов.');

  return LoadedGame(
    headers: Map.unmodifiable(game.headers),
    positions: List.unmodifiable(positions),
    moves: List.unmodifiable(moves),
  );
}
