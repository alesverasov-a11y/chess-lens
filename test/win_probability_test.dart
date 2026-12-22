import 'package:chess_lens/core/win_probability.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cp 0 даёт 50%', () {
    expect(winPercentFromCp(0), 50);
  });

  test('симметрия win(cp) + win(-cp) = 100', () {
    for (final cp in [1, 35, 120, 480, 999, 1000, 2500]) {
      expect(winPercentFromCp(cp) + winPercentFromCp(-cp), closeTo(100, 1e-9));
    }
  });

  test('больше cp — больше вероятность', () {
    expect(winPercentFromCp(100), greaterThan(winPercentFromCp(50)));
    expect(winPercentFromCp(-100), lessThan(50));
  });

  test('ограничение на ±1000', () {
    expect(winPercentFromCp(5000), winPercentFromCp(1000));
    expect(winPercentFromCp(-5000), winPercentFromCp(-1000));
    expect(winPercentFromCp(1000), closeTo(97.5, 0.1));
  });

  test('мат даёт крайние значения', () {
    expect(winPercent(const Score.mate(3)), winPercentFromCp(1000));
    expect(winPercent(const Score.mate(-1)), winPercentFromCp(-1000));
  });

  test('перспектива: оценка за чёрных инвертируется', () {
    const s = Score.cp(200);
    expect(winPercentFor(s, Side.black), closeTo(100 - winPercent(s), 1e-9));
    expect(const Score.mate(2).forSide(Side.black), const Score.mate(-2));
  });
}
