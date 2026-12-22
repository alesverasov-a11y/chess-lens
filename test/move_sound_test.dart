import 'dart:io' as io;

import 'package:chess_lens/core/move_sound.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

MoveSound _last(String pgn, {Side player = Side.white}) {
  final game = loadPgn(pgn);
  final m = game.moves.last;
  return soundFor(game.positions[game.moves.length - 1], m.move, player: player);
}

void main() {
  test('ход своей стороны и соперника', () {
    expect(_last('1. e4 *'), MoveSound.moveSelf);
    expect(_last('1. e4 e5 *'), MoveSound.moveOpponent);
    expect(_last('1. e4 e5 *', player: Side.black), MoveSound.moveSelf);
  });

  test('взятие, в том числе на проходе', () {
    expect(_last('1. e4 d5 2. exd5 *'), MoveSound.capture);
    expect(_last('1. e4 a6 2. e5 d5 3. exd6 *'), MoveSound.capture);
  });

  test('рокировка', () {
    expect(_last('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5 4. O-O *'), MoveSound.castle);
  });

  test('шах важнее взятия, мат — конец партии', () {
    expect(_last('1. e4 e5 2. Bc4 Nc6 3. Bxf7+ *'), MoveSound.check);
    expect(_last('1. f3 e5 2. g4 Qh4# 0-1'), MoveSound.gameEnd);
  });

  test('у каждого события свой звук, все файлы на месте', () {
    String key(MoveSound s) => moveSoundSteps[s]!.map((e) => '${e.file}/${e.delayMs}/${e.rate}').join('|');
    final keys = {for (final s in MoveSound.values) key(s)};
    expect(keys.length, MoveSound.values.length);
    for (final f in moveSoundFiles) {
      expect(io.File('assets/sounds/$f').existsSync(), isTrue, reason: f);
    }
  });

  test('превращение', () {
    expect(_last('[FEN "8/P6k/7p/8/8/8/8/K7 w - - 0 1"]\n\n1. a8=Q *'), MoveSound.promote);
  });
}
