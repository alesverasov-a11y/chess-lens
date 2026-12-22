import 'package:chess_lens/core/pgn_loader.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

const _chessComPgn = '''
[Event "Live Chess"]
[Site "Chess.com"]
[Date "2026.12.01"]
[White "Alexander"]
[Black "Opponent"]
[Result "1-0"]
[TimeControl "600"]
[Link "https://www.chess.com/game/live/123456789"]

1. e4 {[%clk 0:09:58.5]} 1... e5 {[%clk 0:09:57.1]} 2. Nf3 {[%clk 0:09:55]} 2... Nc6 {[%clk 0:09:50.2]} 3. Bb5 {[%clk 0:09:49]} 3... a6 {[%clk 0:09:40]} 4. O-O 1-0
''';

void main() {
  test('заголовки, ходы и результат', () {
    final game = loadPgn(_chessComPgn);
    expect(game.white, 'Alexander');
    expect(game.black, 'Opponent');
    expect(game.result, '1-0');
    expect(game.headers['Link'], 'https://www.chess.com/game/live/123456789');
    expect(game.moves.map((m) => m.san), ['e4', 'e5', 'Nf3', 'Nc6', 'Bb5', 'a6', 'O-O']);
    expect(game.positions.length, game.moves.length + 1);
    expect(game.positions.first.fen, Chess.initial.fen);
  });

  test('номера ходов, стороны и подписи', () {
    final game = loadPgn(_chessComPgn);
    expect(game.moves[0].label, '1. e4');
    expect(game.moves[1].label, '1... e5');
    expect(game.moves[6].moveNumber, 4);
    expect(game.moves[6].side, Side.white);
    expect(game.positions.last.turn, Side.black);
  });

  test('комментарии с часами не мешают разбору', () {
    final game = loadPgn(_chessComPgn);
    expect(game.moves.length, 7);
  });

  test('определение стороны по username', () {
    final game = loadPgn(_chessComPgn);
    expect(game.sideOf('alexander'), Side.white);
    expect(game.sideOf(' OPPONENT '), Side.black);
    expect(game.sideOf('nobody'), isNull);
    expect(game.sideOf(null), isNull);
  });

  test('PGN без заголовков', () {
    final game = loadPgn('1. d4 d5 2. c4 *');
    expect(game.moves.length, 3);
  });

  test('нестандартный вариант отклоняется с понятной ошибкой', () {
    const pgn = '[Variant "Chess960"]\n[FEN "bbqnnrkr/pppppppp/8/8/8/8/PPPPPPPP/BBQNNRKR w HFhf - 0 1"]\n\n1. e4 *';
    expect(
      () => loadPgn(pgn),
      throwsA(isA<PgnLoadException>().having((e) => e.message, 'message', contains('Chess960'))),
    );
    expect(() => loadPgn('[Variant "Crazyhouse"]\n\n1. e4 *'), throwsA(isA<PgnLoadException>()));
  });

  test('вариант Standard принимается', () {
    expect(loadPgn('[Variant "Standard"]\n\n1. e4 *').moves.length, 1);
  });

  test('недопустимый ход', () {
    expect(
      () => loadPgn('1. e4 e5 2. Ke3 *'),
      throwsA(isA<PgnLoadException>().having((e) => e.message, 'message', contains('2. Ke3'))),
    );
  });

  test('пустой текст и текст без ходов', () {
    expect(() => loadPgn('   '), throwsA(isA<PgnLoadException>()));
    expect(() => loadPgn('[Event "x"]'), throwsA(isA<PgnLoadException>()));
  });
}
