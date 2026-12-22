import 'package:chess_lens/core/share_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ссылка отдельно', () {
    final r = parseShared('https://www.chess.com/game/live/123456789');
    expect(r, isA<SharedChessComGame>());
    r as SharedChessComGame;
    expect(r.gameId, '123456789');
    expect(r.gameType, 'live');
    expect(r.username, isNull);
  });

  test('ссылка внутри текста с username', () {
    final r = parseShared(
      'Посмотри мою партию на Chess.com! https://www.chess.com/game/daily/987654?username=Alex',
    ) as SharedChessComGame;
    expect(r.gameId, '987654');
    expect(r.gameType, 'daily');
    expect(r.username, 'Alex');
  });

  test('ссылка без протокола и со знаком препинания в конце', () {
    final r = parseShared('глянь: chess.com/game/live/42.') as SharedChessComGame;
    expect(r.gameId, '42');
    expect(r.url, 'https://chess.com/game/live/42');
  });

  test('старый формат пути /live/game/<id>', () {
    final r = parseShared('https://www.chess.com/live/game/555') as SharedChessComGame;
    expect(r.gameId, '555');
    expect(r.gameType, 'live');
  });

  test('PGN вместо ссылки', () {
    const pgn = '[Event "Live Chess"]\n[Site "Chess.com"]\n\n1. e4 e5 *';
    final r = parseShared(pgn);
    expect(r, isA<SharedPgn>());
    expect((r as SharedPgn).pgn, pgn);
  });

  test('только ходы без заголовков', () {
    expect(parseShared('1. e4 e5 2. Nf3 Nc6'), isA<SharedPgn>());
    expect(parseShared('1.d4 d5'), isA<SharedPgn>());
  });

  test('мусор', () {
    expect(parseShared(''), isA<SharedUnknown>());
    expect(parseShared('привет, как дела?'), isA<SharedUnknown>());
    expect(parseShared('https://example.com/game/live/1'), isA<SharedUnknown>());
    expect(parseShared('https://www.chess.com/member/someone'), isA<SharedUnknown>());
  });
}
