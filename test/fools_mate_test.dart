import 'package:chess_lens/core/advice.dart';
import 'package:chess_lens/core/game_analyzer.dart';
import 'package:chess_lens/core/move_classifier.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/engine/engine_service.dart';
import 'package:chess_lens/engine/fake_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

const _pgn = '''
[Event "Test"]
[White "A"]
[Black "B"]
[Result "0-1"]

1. f3 e5 2. g4 Qh4# 0-1
''';

void main() {
  test('мат дурака на FakeEngine', () async {
    final game = loadPgn(_pgn);
    final p = game.positions;
    final engine = FakeEngine.fromMap({
      p[0].fen: const EngineEval(cp: 30, bestMove: 'e2e4'),
      p[1].fen: const EngineEval(cp: 60, bestMove: 'e7e5'),
      p[2].fen: const EngineEval(cp: -30, bestMove: 'b1c3'),
      p[3].fen: const EngineEval(mate: 1, bestMove: 'd8h4'),
    });

    final analysis = await analyzeGame(game, engine);

    expect(engine.requests.length, 4);
    expect(analysis.moves.map((m) => m.category), [
      MoveCategory.inaccuracy,
      MoveCategory.best,
      MoveCategory.blunder,
      MoveCategory.best,
    ]);

    final white = analysis.accuracyOf(Side.white)!;
    final black = analysis.accuracyOf(Side.black)!;
    expect(white, lessThan(black));

    final advice = buildAdvice(analysis, Side.white);
    final blunder = advice.firstWhere((a) => a.kind == AdviceKind.blunder);
    expect(blunder.moveNumber, 2);
    expect(blunder.text, contains('2. g4'));
    expect(blunder.text, contains('зевок'));
    expect(blunder.text, contains('мат в 1'));
  });
}
