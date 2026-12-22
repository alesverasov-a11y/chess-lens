import 'package:dartchess/dartchess.dart';

import 'game_analyzer.dart';
import 'notation.dart';

enum PuzzleSource { lichess, mine }

const String mineTheme = 'mine';

const Map<String, String> themeNames = {
  'mateIn1': 'Мат в 1 ход',
  'mateIn2': 'Мат в 2 хода',
  'mateIn3': 'Мат в 3 хода',
  'fork': 'Вилка',
  'pin': 'Связка',
  'skewer': 'Сквозной удар',
  'discoveredAttack': 'Вскрытое нападение',
  'doubleCheck': 'Двойной шах',
  'hangingPiece': 'Незащищённая фигура',
  'sacrifice': 'Жертва',
  'deflection': 'Отвлечение',
  'attraction': 'Завлечение',
  'backRankMate': 'Мат по последней линии',
  'trappedPiece': 'Ловля фигуры',
  'capturingDefender': 'Уничтожение защиты',
  'intermezzo': 'Промежуточный ход',
  'defensiveMove': 'Защита',
  'quietMove': 'Тихий ход',
  'zugzwang': 'Цугцванг',
  'promotion': 'Превращение пешки',
  'advancedPawn': 'Продвинутая пешка',
  'kingsideAttack': 'Атака на короля',
  'opening': 'Дебют',
  'middlegame': 'Миттельшпиль',
  'endgame': 'Эндшпиль',
  'rookEndgame': 'Ладейный эндшпиль',
  'pawnEndgame': 'Пешечный эндшпиль',
};

String themeName(String key) => key == mineTheme ? 'Мои ошибки' : themeNames[key] ?? key;

class Puzzle {
  const Puzzle({
    required this.id,
    required this.fen,
    required this.solution,
    required this.rating,
    required this.themes,
    this.lastMove,
    this.source = PuzzleSource.lichess,
    this.title,
  });

  factory Puzzle.fromJson(Map<String, Object?> json) => Puzzle(
    id: json['id']! as String,
    fen: json['fen']! as String,
    solution: (json['solution']! as List).cast<String>(),
    rating: json['rating']! as int,
    themes: (json['themes']! as List).cast<String>(),
    lastMove: json['lastMove'] as String?,
    source: PuzzleSource.values.byName(json['source']! as String),
    title: json['title'] as String?,
  );

  final String id;
  final String fen;
  final List<String> solution;
  final int rating;
  final List<String> themes;
  final String? lastMove;
  final PuzzleSource source;
  final String? title;

  bool get isMine => source == PuzzleSource.mine;

  Position get position => Chess.fromSetup(Setup.parseFen(fen));

  Side get solver => Setup.parseFen(fen).turn;

  Map<String, Object?> toJson() => {
    'id': id,
    'fen': fen,
    'solution': solution,
    'rating': rating,
    'themes': themes,
    'lastMove': lastMove,
    'source': source.name,
    'title': title,
  };
}

Puzzle? parseLichessPuzzle(String line) {
  final f = line.split('\t');
  if (f.length < 5) return null;
  final moves = f[2].trim().split(' ');
  final rating = int.tryParse(f[3]);
  if (moves.length < 2 || rating == null) return null;
  try {
    final start = Chess.fromSetup(Setup.parseFen(f[1]));
    final setup = legalMoveFromUci(start, moves.first);
    if (setup == null) return null;
    return Puzzle(
      id: f[0],
      fen: start.play(setup).fen,
      lastMove: moves.first,
      solution: moves.sublist(1),
      rating: rating,
      themes: f[4].trim().split(' '),
    );
  } on Object {
    return null;
  }
}

List<Puzzle> parsePuzzleBank(String tsv) => tsv
    .split('\n')
    .where((l) => l.trim().isNotEmpty)
    .map(parseLichessPuzzle)
    .whereType<Puzzle>()
    .toList();

enum PuzzleStep { correct, solved, wrong }

class PuzzleAttempt {
  PuzzleAttempt(this.puzzle) : position = puzzle.position;

  final Puzzle puzzle;
  Position position;
  int index = 0;
  Move? lastMove;

  bool get finished => index >= puzzle.solution.length || position.isCheckmate;

  bool get solverToMove => !finished && index.isEven;

  Move? get expectedMove => finished ? null : legalMoveFromUci(position, puzzle.solution[index]);

  PuzzleStep play(Move move) {
    final expected = puzzle.solution[index];
    final after = position.play(move);
    if (!isSameMove(position, move, expected) && !after.isCheckmate) return PuzzleStep.wrong;
    _advance(move, after);
    return finished ? PuzzleStep.solved : PuzzleStep.correct;
  }

  Move? playReply() {
    final move = expectedMove;
    if (move == null) return null;
    _advance(move, position.play(move));
    return move;
  }

  void _advance(Move move, Position after) {
    position = after;
    lastMove = move;
    index++;
  }
}
