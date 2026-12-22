import 'dart:io';

import 'package:chess_lens/core/opening_book.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late OpeningBook book;

  setUpAll(() {
    book = OpeningBook.parseTsv(File('assets/openings/openings.tsv').readAsStringSync());
  });

  test('база загружается', () {
    expect(book.size, greaterThan(3000));
  });

  test('испанская партия есть в базе и называется', () {
    final g = loadPgn('1. e4 e5 2. Nf3 Nc6 3. Bb5 *');
    expect(g.positions.skip(1).every(book.contains), isTrue);
    final opening = book.openingOf(g.positions.last)!;
    expect(opening.eco, 'C60');
    expect(opening.name, contains('Ruy Lopez'));
  });

  test('странная позиция вне базы', () {
    final g = loadPgn('1. h4 h5 2. a4 a5 3. Rh3 Rh6 *');
    expect(book.contains(g.positions.last), isFalse);
  });

  test('перестановка ходов попадает в ту же позицию', () {
    final a = loadPgn('1. d4 Nf6 2. c4 e6 *').positions.last;
    final b = loadPgn('1. c4 e6 2. d4 Nf6 *').positions.last;
    expect(book.contains(a), isTrue);
    expect(book.contains(b), isTrue);
  });
}
