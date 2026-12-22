import 'package:chess_lens/core/game_phase.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

Position _pos(String fen) => Chess.fromSetup(Setup.parseFen(fen));

void main() {
  test('материал без пешек', () {
    expect(nonPawnMaterial(Chess.initial.board), 62);
    expect(nonPawnMaterial(_pos('r3k3/8/8/8/8/8/8/R3K3 w - - 0 40').board), 10);
  });

  test('первые 10 ходов — дебют', () {
    expect(phaseOf(Chess.initial), GamePhase.opening);
    expect(
      phaseOf(_pos('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 10')),
      GamePhase.opening,
    );
  });

  test('с 11-го хода при полном материале — миттельшпиль', () {
    expect(
      phaseOf(_pos('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 11')),
      GamePhase.middlegame,
    );
  });

  test('эндшпиль: материал ≤ 16', () {
    expect(phaseOf(_pos('r1b1k3/8/8/8/8/8/8/R1B1K3 w - - 0 30')), GamePhase.endgame);
    expect(
      phaseOf(_pos('rnb1k3/8/8/8/8/8/8/R1B1K3 w - - 0 30')),
      GamePhase.middlegame,
    );
  });
}
