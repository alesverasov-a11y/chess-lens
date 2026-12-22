import 'package:chess_lens/core/advice.dart';
import 'package:chess_lens/core/game_analyzer.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/core/win_probability.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

PositionEval _cp(int cp, [String? best]) => PositionEval(Score.cp(cp), bestMove: best);

void main() {
  group('пропущенный мат', () {
    final game = loadPgn('1. e4 e5 2. Bc4 Nc6 3. Qh5 Nf6 4. d3 *');
    final analysis = buildAnalysis(game, [
      _cp(30),
      _cp(30),
      _cp(30),
      _cp(30),
      _cp(30),
      _cp(30),
      const PositionEval(Score.mate(1), bestMove: 'h5f7'),
      _cp(30),
    ]);

    test('у белых есть совет про пропущенный мат на 4-м ходу', () {
      final advice = buildAdvice(analysis, Side.white);
      final missed = advice.where((a) => a.kind == AdviceKind.missedMate).single;
      expect(missed.moveNumber, 4);
      expect(missed.text, contains('4. d3'));
      expect(missed.text, contains('мат в 1'));
      expect(missed.text, contains('Qxf7#'));
    });

    test('у чёрных — зевок мата на 3-м ходу', () {
      final advice = buildAdvice(analysis, Side.black);
      final blunder = advice.where((a) => a.kind == AdviceKind.blunder).single;
      expect(blunder.moveNumber, 3);
      expect(blunder.text, contains('3... Nf6'));
      expect(blunder.text, contains('Qxf7#'));
    });
  });

  test('зевок материала: соперник забирает ферзя', () {
    final game = loadPgn('1. e4 e5 2. Qh5 Nc6 3. Qxe5+ *');
    final analysis = buildAnalysis(game, [
      _cp(30),
      _cp(30),
      _cp(30),
      _cp(0),
      _cp(0),
      _cp(-900, 'c6e5'),
    ]);
    final blunder = buildAdvice(analysis, Side.white)
        .where((a) => a.kind == AdviceKind.blunder)
        .single;
    expect(blunder.moveNumber, 3);
    expect(blunder.text, contains('ферзя'));
    expect(blunder.text, contains('Nxe5'));
  });

  test('равный размен не считается зевком', () {
    final game = loadPgn('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Bxc6 *');
    final evals = List.generate(game.positions.length, (_) => _cp(20));
    evals[7] = _cp(20, 'd7c6');
    final analysis = buildAnalysis(game, evals);
    expect(buildAdvice(analysis, Side.white), isEmpty);
  });

  group('фазы и повторяющийся паттерн', () {
    final game = loadPgn('1. a3 e5 2. h3 d5 3. b3 *');
    final analysis = buildAnalysis(game, [
      _cp(0),
      _cp(-300),
      _cp(-300),
      _cp(-700),
      _cp(-700),
      _cp(-700),
    ]);
    final advice = buildAdvice(analysis, Side.white);

    test('два зевка в дебюте — паттерн', () {
      final pattern = advice.where((a) => a.kind == AdviceKind.pattern).single;
      expect(pattern.text, contains('в дебюте'));
      expect(pattern.text, contains('1. a3, 2. h3'));
      expect(pattern.moveNumber, 1);
    });

    test('худшая фаза — дебют, самый дорогой ход 1. a3', () {
      final phase = advice.where((a) => a.kind == AdviceKind.phase).single;
      expect(phase.text, contains('в дебюте'));
      expect(phase.text, contains('1. a3'));
      expect(phase.moveNumber, 1);
    });
  });

  test('худшая фаза выбирается по средней потере', () {
    const fen = 'r3k3/pp6/8/8/8/8/PP6/R3K3 w - - 0 40';
    final game = loadPgn('[FEN "$fen"]\n\n40. a3 a6 41. b3 *');
    final analysis = buildAnalysis(game, [_cp(0), _cp(-400), _cp(-400), _cp(-400)]);
    final phase = buildAdvice(analysis, Side.white).where((a) => a.kind == AdviceKind.phase).single;
    expect(phase.text, contains('в эндшпиле'));
    expect(phase.moveNumber, 40);
  });
}
