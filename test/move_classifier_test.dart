import 'package:chess_lens/core/move_classifier.dart';
import 'package:chess_lens/core/win_probability.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('границы порогов по потере', () {
    final cases = {
      0.0: MoveCategory.excellent,
      1.9: MoveCategory.excellent,
      2.0: MoveCategory.good,
      4.9: MoveCategory.good,
      5.0: MoveCategory.inaccuracy,
      9.9: MoveCategory.inaccuracy,
      10.0: MoveCategory.mistake,
      34.9: MoveCategory.mistake,
      35.0: MoveCategory.blunder,
      60.0: MoveCategory.blunder,
    };
    cases.forEach((loss, expected) {
      test('$loss → $expected', () {
        expect(classifyMove(MoveContext(loss: loss)), expected);
      });
    });
  });

  test('сыгранный ход = bestmove → «Лучший»', () {
    expect(classifyMove(const MoveContext(loss: 0, isBest: true)), MoveCategory.best);
    expect(classifyMove(const MoveContext(loss: 7, isBest: true)), MoveCategory.best);
  });

  test('вынужденный и дебютный ходы имеют приоритет', () {
    expect(classifyMove(const MoveContext(loss: 30, isForced: true)), MoveCategory.forced);
    expect(classifyMove(const MoveContext(loss: 6, isBook: true)), MoveCategory.book);
  });

  group('блестящий', () {
    test('лучший ход с жертвой в равной позиции', () {
      const c = MoveContext(loss: 0, isBest: true, isSacrifice: true, winBefore: 55, winAfter: 56);
      expect(classifyMove(c), MoveCategory.brilliant);
    });

    test('не блестящий, если уже полностью выиграно', () {
      const c = MoveContext(loss: 0, isBest: true, isSacrifice: true, winBefore: 95, winAfter: 96);
      expect(classifyMove(c), MoveCategory.best);
    });

    test('не блестящий, если после жертвы позиция плохая', () {
      const c = MoveContext(loss: 1, isSacrifice: true, winBefore: 40, winAfter: 39);
      expect(classifyMove(c), MoveCategory.excellent);
    });

    test('не блестящий, если оценка ухудшилась', () {
      const nearBest = MoveContext(loss: 1.5, isSacrifice: true, winBefore: 60, winAfter: 58.5);
      expect(classifyMove(nearBest), MoveCategory.excellent);
      const bestButWorse = MoveContext(loss: 3, isBest: true, isSacrifice: true, winBefore: 60, winAfter: 57);
      expect(classifyMove(bestButWorse), MoveCategory.best);
    });

    test('жертва с большой потерей — просто зевок', () {
      const c = MoveContext(loss: 40, isSacrifice: true, winBefore: 60, winAfter: 20);
      expect(classifyMove(c), MoveCategory.blunder);
    });
  });

  group('отличный', () {
    test('единственный хороший ход', () {
      const c = MoveContext(loss: 0, isBest: true, secondGap: 15, winBefore: 50, winAfter: 50);
      expect(classifyMove(c), MoveCategory.great);
    });

    test('разрыв со вторым ходом мал — просто лучший', () {
      const c = MoveContext(loss: 0, isBest: true, secondGap: 3);
      expect(classifyMove(c), MoveCategory.best);
    });

    test('взятие обратно не считается отличным', () {
      const c = MoveContext(loss: 0, isBest: true, secondGap: 40, isRecapture: true);
      expect(classifyMove(c), MoveCategory.best);
    });

    test('при выигранной позиции не отмечается', () {
      const c = MoveContext(loss: 0, isBest: true, secondGap: 15, winBefore: 95);
      expect(classifyMove(c), MoveCategory.best);
    });
  });

  group('упущение', () {
    test('соперник ошибся, а игрок вернул преимущество', () {
      const c = MoveContext(loss: 25, winPrev: 50, winBefore: 80, winAfter: 55);
      expect(classifyMove(c), MoveCategory.miss);
    });

    test('если стало хуже, чем до ошибки соперника — зевок', () {
      const c = MoveContext(loss: 50, winPrev: 50, winBefore: 80, winAfter: 30);
      expect(classifyMove(c), MoveCategory.blunder);
    });

    test('пропущенный мат при сохранённом перевесе', () {
      const c = MoveContext(loss: 15, missedMate: true, winBefore: 97, winAfter: 82);
      expect(classifyMove(c), MoveCategory.miss);
    });

    test('без возможности — обычная ошибка', () {
      const c = MoveContext(loss: 12, winPrev: 50, winBefore: 52, winAfter: 40);
      expect(classifyMove(c), MoveCategory.mistake);
    });
  });

  test('ошибочные категории', () {
    expect(isError(MoveCategory.mistake), isTrue);
    expect(isError(MoveCategory.miss), isTrue);
    expect(isError(MoveCategory.blunder), isTrue);
    expect(isError(MoveCategory.inaccuracy), isFalse);
  });

  test('потеря не меньше 0', () {
    final loss = moveLoss(
      before: const Score.cp(0),
      after: const Score.cp(300),
      mover: Side.white,
    );
    expect(loss, 0);
  });

  test('перспектива чёрных: оценка инвертируется', () {
    const before = Score.cp(-300);
    const after = Score.cp(0);
    final blackLoss = moveLoss(before: before, after: after, mover: Side.black);
    expect(blackLoss, closeTo(winPercentFromCp(300) - 50, 1e-9));
    expect(moveLoss(before: before, after: after, mover: Side.white), 0);
  });

  test('точность хода и игрока', () {
    expect(moveAccuracy(0), closeTo(100, 0.01));
    expect(moveAccuracy(100), 0);
    expect(moveAccuracy(10), lessThan(moveAccuracy(5)));
    expect(playerAccuracy([]), isNull);
    expect(playerAccuracy([0, 10]), closeTo((moveAccuracy(0) + moveAccuracy(10)) / 2, 1e-9));
    expect(accuracyWinPercent(const Score.cp(200), Side.white), greaterThan(winPercentFromCp(200)));
    expect(accuracyWinPercent(const Score.cp(200), Side.black), lessThan(50));
  });

  test('ошибка в острой позиции весит больше', () {
    final weights = volatilityWeights([50, 50, 50, 50, 90, 10, 90, 50, 50, 50, 50]);
    expect(weights.length, 10);
    expect(weights.first, volatilityMinWeight);
    expect(weights[5], greaterThan(weights.first));
    expect(
      playerAccuracy([0, 30], weights: [1, 10])!,
      lessThan(playerAccuracy([0, 30], weights: [10, 1])!),
    );
  });
}
