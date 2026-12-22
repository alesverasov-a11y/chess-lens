import 'package:chess_lens/core/win_probability.dart';
import 'package:chess_lens/engine/engine_service.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('берётся последняя info со score перед bestmove', () {
    final e = EngineEval.parseUciOutput([
      'info depth 10 score cp 15 nodes 1000 pv e2e4',
      'info depth 14 seldepth 20 multipv 1 score cp 34 lowerbound nodes 9000 pv d2d4',
      'info depth 15 currmove g1f3 currmovenumber 3',
      'bestmove d2d4 ponder d7d5',
    ])!;
    expect(e.cp, 34);
    expect(e.mate, isNull);
    expect(e.bestMove, 'd2d4');
  });

  test('мат и bestmove (none)', () {
    final mate = EngineEval.parseUciOutput([
      'info depth 5 score cp 400',
      'info depth 6 score mate -2 pv e8d8',
      'bestmove e8d8',
    ])!;
    expect(mate.mate, -2);
    expect(mate.cp, isNull);
    final none = EngineEval.parseUciOutput(['info depth 0 score mate 0', 'bestmove (none)'])!;
    expect(none.bestMove, isNull);
  });

  test('MultiPV 2: две линии и продолжение', () {
    final e = EngineEval.parseUciOutput([
      'info depth 12 multipv 1 score cp 40 pv e2e4 e7e5 g1f3',
      'info depth 12 multipv 2 score cp 20 pv d2d4 d7d5',
      'info depth 13 multipv 1 score cp 45 pv e2e4 c7c5 g1f3 d7d6',
      'info depth 13 multipv 2 score mate -5 pv a2a4',
      'bestmove e2e4 ponder c7c5',
    ])!;
    expect(e.cp, 45);
    expect(e.pv, ['e2e4', 'c7c5', 'g1f3', 'd7d6']);
    expect(e.second!.mate, -5);
    expect(e.second!.pv, ['a2a4']);
  });

  test('без pv в info продолжение состоит из bestmove', () {
    final e = EngineEval.parseUciOutput(['info depth 1 score cp 5', 'bestmove g1f3'])!;
    expect(e.pv, ['g1f3']);
    expect(e.second, isNull);
  });

  test('без bestmove — null', () {
    expect(EngineEval.parseUciOutput(['info depth 1 score cp 1']), isNull);
  });

  test('приведение к точке зрения белых', () {
    expect(const EngineEval(cp: 50).toWhiteScore(Side.white), const Score.cp(50));
    expect(const EngineEval(cp: 50).toWhiteScore(Side.black), const Score.cp(-50));
    expect(const EngineEval(mate: 3).toWhiteScore(Side.black), const Score.mate(-3));
    expect(const EngineEval(mate: 0).toWhiteScore(Side.black), const Score.cp(cpLimit));
  });
}
