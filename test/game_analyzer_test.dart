import 'dart:io';

import 'package:chess_lens/core/game_analyzer.dart';
import 'package:chess_lens/core/opening_book.dart';
import 'package:chess_lens/core/game_phase.dart';
import 'package:chess_lens/core/move_classifier.dart';
import 'package:chess_lens/core/notation.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/core/win_probability.dart';
import 'package:chess_lens/engine/engine_service.dart';
import 'package:chess_lens/engine/fake_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('совпадение рокировки с bestmove в формате UCI', () {
    final game = loadPgn('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O *');
    final before = game.positions[6];
    final played = game.moves[6].move;
    expect(isSameMove(before, played, 'e1g1'), isTrue);
    expect(isSameMove(before, played, 'e1h1'), isTrue);
    expect(isSameMove(before, played, 'd2d3'), isFalse);
    expect(isSameMove(before, played, 'zz'), isFalse);
  });

  test('ход чёрных: потеря считается с их стороны', () {
    final game = loadPgn('1. e4 f6 *');
    final analysis = buildAnalysis(game, const [
      PositionEval(Score.cp(30)),
      PositionEval(Score.cp(30), bestMove: 'e7e5'),
      PositionEval(Score.cp(700)),
    ]);
    final f6 = analysis.moves[1];
    expect(f6.loss, closeTo(winPercentFromCp(700) - winPercentFromCp(30), 1e-9));
    expect(f6.category, MoveCategory.blunder);
    expect(f6.phase, GamePhase.opening);
    expect(analysis.countsOf(analysis.moves[1].side)[MoveCategory.blunder], 1);
  });

  test('дебютные ходы, название дебюта и выход из книги', () {
    final book = OpeningBook.parseTsv(File('assets/openings/openings.tsv').readAsStringSync());
    final game = loadPgn('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Kf1 *');
    final evals = List.generate(game.positions.length, (_) => const PositionEval(Score.cp(20)));
    final analysis = buildAnalysis(game, evals, book: book);
    expect(analysis.moves.take(6).every((m) => m.category == MoveCategory.book), isTrue);
    expect(analysis.moves.last.category, isNot(MoveCategory.book));
    expect(analysis.opening!.name, contains('Ruy Lopez'));
  });

  test('книга продолжается после перестановки ходов', () {
    final book = OpeningBook.parseTsv(File('assets/openings/openings.tsv').readAsStringSync());
    final game = loadPgn('1. d4 Nf6 2. Bf4 g6 3. Nf3 Bg7 4. e3 O-O 5. Na3 Na6 6. Nb1 Nb8 *');
    expect(book.contains(game.positions[4]), isFalse);
    expect(bookPlyCount(game, book), 7);
  });

  test('облегчённый профиль считает мельче', () async {
    final book = OpeningBook.parseTsv(File('assets/openings/openings.tsv').readAsStringSync());
    final game = loadPgn('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Kf1 Nf6 *');
    final engine = FakeEngine((_) => const EngineEval(cp: 20));
    await analyzeGame(game, engine, book: book, profile: slimProfile);
    expect(slimProfile.depth, lessThan(fullProfile.depth));
    expect(engine.depths, [
      for (var i = 0; i < 6; i++) slimProfile.bookDepth,
      for (var i = 6; i < game.positions.length; i++) slimProfile.depth,
    ]);
  });

  test('дебютные позиции считаются на меньшей глубине', () async {
    final book = OpeningBook.parseTsv(File('assets/openings/openings.tsv').readAsStringSync());
    final game = loadPgn('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Kf1 Nf6 *');
    expect(bookPlyCount(game, book), 6);
    final engine = FakeEngine((_) => const EngineEval(cp: 20));
    await analyzeGame(game, engine, book: book);
    expect(engine.depths, [
      for (var i = 0; i < 6; i++) bookDepth,
      for (var i = 6; i < game.positions.length; i++) defaultDepth,
    ]);
  });

  test('вторая линия считается только для лучших ходов', () async {
    final game = loadPgn('1. e4 e5 2. Nf3 *');
    final p = game.positions;
    final secondMoves = <List<String>>[];
    final engine = FakeEngine.fromMap(
      {
        p[0].fen: const EngineEval(cp: 30, bestMove: 'e2e4'),
        p[1].fen: const EngineEval(cp: -30, bestMove: 'c7c5'),
        p[2].fen: const EngineEval(cp: 30, bestMove: 'g1f3'),
        p[3].fen: const EngineEval(cp: -30, bestMove: 'b8c6'),
      },
      second: (fen, moves) {
        secondMoves.add(moves);
        return fen == p[0].fen ? const EngineEval(cp: -500) : const EngineEval(cp: 25);
      },
    );
    final analysis = await analyzeGame(game, engine);
    expect(engine.secondRequests, [p[0].fen, p[2].fen]);
    expect(secondMoves.first, isNot(contains('e2e4')));
    expect(secondMoves.first.length, 19);
    expect(analysis.moves[0].category, MoveCategory.great);
    expect(analysis.moves[1].category, isNot(MoveCategory.great));
    expect(analysis.moves[2].category, MoveCategory.best);
  });

  test('UCI рокировки и превращения для searchmoves', () {
    final castle = loadPgn('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 *').positions.last;
    expect(legalUcis(castle), contains('e1g1'));
    final promo = loadPgn('[FEN "8/P6k/8/8/8/8/8/K7 w - - 0 1"]\n\n1. Kb1 *').positions.first;
    expect(legalUcis(promo), containsAll(['a7a8q', 'a7a8n']));
  });

  test('единственный легальный ход — вынужденный', () {
    final game = loadPgn('[FEN "7k/8/8/8/8/8/8/K5R1 b - - 0 1"]\n\n1... Kh7 *');
    final analysis = buildAnalysis(game, const [
      PositionEval(Score.cp(900), bestMove: 'h8g8'),
      PositionEval(Score.cp(900)),
    ]);
    expect(analysis.moves.single.category, MoveCategory.forced);
  });

  test('отличный ход: второй вариант намного хуже; лучшая линия в SAN', () {
    final game = loadPgn('1. e4 e5 2. Nf3 *');
    final analysis = buildAnalysis(game, const [
      PositionEval(Score.cp(30), bestMove: 'e2e4', pv: ['e2e4', 'e7e5', 'g1f3', 'b8c6']),
      PositionEval(Score.cp(30)),
      PositionEval(Score.cp(30), bestMove: 'g1f3', secondScore: Score.cp(-500)),
      PositionEval(Score.cp(30)),
    ]);
    expect(analysis.moves[2].category, MoveCategory.great);
    expect(analysis.keyMoments.single.move.label, '2. Nf3');
    expect(analysis.moves[0].bestMoveSan, 'e4');
    expect(analysis.moves[0].bestLineText, '1. e4 e5 2. Nf3 Nc6');
  });

  test('число оценок должно совпадать с числом позиций', () {
    final game = loadPgn('1. e4 *');
    expect(() => buildAnalysis(game, const [PositionEval(Score.cp(0))]), throwsArgumentError);
  });

  test('прогресс и отмена', () async {
    final game = loadPgn('1. e4 e5 2. Nf3 *');
    final engine = FakeEngine((_) => const EngineEval(cp: 0));
    final progress = <int>[];
    await analyzeGame(game, engine, onProgress: (done, total) {
      expect(total, 4);
      progress.add(done);
    });
    expect(progress, [1, 2, 3, 4]);

    var calls = 0;
    expect(
      analyzeGame(game, engine, isCancelled: () => ++calls > 2),
      throwsA(isA<AnalysisCancelled>()),
    );
  });

  test('пат оценивается без движка как 0', () async {
    final game = loadPgn('[FEN "k7/8/8/1Q6/8/8/8/7K w - - 0 1"]\n\n1. Qb6 *');
    final engine = FakeEngine((_) => const EngineEval(cp: 900, bestMove: 'b5b7'));
    final analysis = await analyzeGame(game, engine);
    expect(engine.requests.length, 1);
    expect(analysis.evals.last.score, const Score.cp(0));
    expect(analysis.moves.single.category, MoveCategory.blunder);
  });
}
