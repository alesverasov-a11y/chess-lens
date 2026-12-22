import 'dart:io';

import 'package:chess_lens/core/notation.dart';
import 'package:chess_lens/core/puzzle.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';

const mateInTwo = '2A49L\t5r2/pp6/2p3Q1/3kb3/3q4/8/PPP3PP/5R1K w - - 2 35\tf1f8 d4d1 f8f1 d1f1\t614\tendgame mate mateIn2 short';
const mateInOne =
    '34gd6\tr4rk1/pppqb1p1/2bp1n1p/5pN1/3Q3P/1P2P3/PBP1NPP1/2KR3R b - - 0 13\tf6g4 d4g7\t616\tkingsideAttack mate mateIn1 middlegame oneMove';

Move _uci(Position p, String uci) => legalMoveFromUci(p, uci)!;

void main() {
  test('разбор строки Lichess: ход соперника уже сыгран', () {
    final p = parseLichessPuzzle(mateInTwo)!;
    expect(p.id, '2A49L');
    expect(p.lastMove, 'f1f8');
    expect(p.solver, Side.black);
    expect(p.solution, ['d4d1', 'f8f1', 'd1f1']);
    expect(p.rating, 614);
    expect(p.themes, contains('mateIn2'));
    expect(p.position.board.pieceAt(Square.f8)?.role, Role.rook);
  });

  test('мусор не разбирается', () {
    expect(parseLichessPuzzle('abc'), isNull);
    expect(parseLichessPuzzle('x\tbad fen\te2e4 e7e5\t1000\tfork'), isNull);
  });

  test('решение в несколько ходов с ответом соперника', () {
    final a = PuzzleAttempt(parseLichessPuzzle(mateInTwo)!);
    expect(a.solverToMove, isTrue);
    expect(a.play(_uci(a.position, 'd4d1')), PuzzleStep.correct);
    expect(a.solverToMove, isFalse);
    a.playReply();
    expect(a.play(_uci(a.position, 'd1f1')), PuzzleStep.solved);
    expect(a.finished, isTrue);
  });

  test('неверный ход не меняет позицию', () {
    final a = PuzzleAttempt(parseLichessPuzzle(mateInOne)!);
    final fen = a.position.fen;
    expect(a.play(_uci(a.position, 'd4d5')), PuzzleStep.wrong);
    expect(a.position.fen, fen);
    expect(a.play(_uci(a.position, 'd4g7')), PuzzleStep.solved);
  });

  test('другой мат тоже засчитывается', () {
    final p = Puzzle(
      id: 't',
      fen: '6k1/5ppp/8/8/8/8/8/R3R1K1 w - - 0 1',
      solution: const ['a1a8'],
      rating: 800,
      themes: const ['mateIn1'],
    );
    final a = PuzzleAttempt(p);
    expect(a.play(_uci(a.position, 'e1e8')), PuzzleStep.solved);
  });

  test('JSON задачи туда и обратно', () {
    final p = parseLichessPuzzle(mateInTwo)!;
    final back = Puzzle.fromJson(p.toJson());
    expect(back.fen, p.fen);
    expect(back.solution, p.solution);
    expect(back.source, PuzzleSource.lichess);
  });

  test('все задачи из набора корректны', () {
    final bank = parsePuzzleBank(File('assets/puzzles/puzzles.tsv').readAsStringSync());
    expect(bank.length, greaterThan(5000));
    for (final p in bank) {
      final a = PuzzleAttempt(p);
      while (!a.finished) {
        expect(a.playReply(), isNotNull, reason: p.id);
      }
    }
    for (final key in themeNames.keys) {
      expect(bank.where((p) => p.themes.contains(key)).length, greaterThanOrEqualTo(100), reason: key);
    }
  });
}
