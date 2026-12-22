import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/core/tactics.dart';
import 'package:flutter_test/flutter_test.dart';

bool _lastIsSacrifice(String pgn) {
  final g = loadPgn(pgn);
  final i = g.moves.length - 1;
  return isSacrifice(g.positions[i], g.moves[i].move, g.positions[i + 1]);
}

void main() {
  test('Bxf7+ — жертва слона за пешку', () {
    expect(_lastIsSacrifice('1. e4 e5 2. Nf3 Nc6 3. Bc4 Nf6 4. Bxf7+ *'), isTrue);
  });

  test('размен слона на коня — не жертва', () {
    expect(_lastIsSacrifice('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Bxc6 *'), isFalse);
  });

  test('обычный развивающий ход — не жертва', () {
    expect(_lastIsSacrifice('1. e4 e5 2. Nf3 *'), isFalse);
  });

  test('фигура уже висела до хода — не жертва', () {
    expect(_lastIsSacrifice('1. e4 e5 2. Nf3 d6 3. Ng5 *'), isTrue);
    expect(_lastIsSacrifice('1. e4 e5 2. Nf3 d6 3. Ng5 h6 4. a3 *'), isFalse);
  });

  test('взятие обратно', () {
    final g = loadPgn('1. e4 d5 2. exd5 Qxd5 *');
    bool at(int i) => isRecapture(
          beforePrevious: g.positions[i - 1],
          previous: g.moves[i - 1].move,
          before: g.positions[i],
          move: g.moves[i].move,
        );
    expect(at(3), isTrue);
    expect(at(2), isFalse);
  });
}
