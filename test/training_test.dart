import 'dart:convert';
import 'dart:math';

import 'package:chess_lens/core/game_analyzer.dart';
import 'package:chess_lens/core/game_phase.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/core/puzzle.dart';
import 'package:chess_lens/core/training.dart';
import 'package:chess_lens/core/win_probability.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

Puzzle _p(String id, int rating, [List<String> themes = const ['fork']]) => Puzzle(
  id: id,
  fen: Chess.initial.fen,
  solution: const ['e2e4'],
  rating: rating,
  themes: themes,
);

final _foolsMate = buildAnalysis(loadPgn('1. f3 e5 2. g4 Qh4# 0-1'), const [
  PositionEval(Score.cp(30), bestMove: 'e2e4'),
  PositionEval(Score.cp(-60), bestMove: 'e7e5'),
  PositionEval(Score.cp(-30), bestMove: 'b1c3'),
  PositionEval(Score.mate(-1), bestMove: 'd8h4'),
  PositionEval(Score.cp(-cpLimit)),
]);

final _now = DateTime(2026, 12, 23, 18);

void main() {
  group('рейтинг', () {
    test('равные рейтинги: победа и поражение симметричны', () {
      final win = ratingDelta(player: 1500, puzzle: 1500, solved: true, games: 100);
      final loss = ratingDelta(player: 1500, puzzle: 1500, solved: false, games: 100);
      expect(win, 10);
      expect(loss, -10);
    });

    test('в начале рейтинг меняется быстрее', () {
      expect(ratingDelta(player: 1500, puzzle: 1500, solved: true, games: 0), 20);
    });

    test('решил трудную — плюс больше, чем за лёгкую', () {
      final hard = ratingDelta(player: 1200, puzzle: 1600, solved: true, games: 50);
      final easy = ratingDelta(player: 1200, puzzle: 800, solved: true, games: 50);
      expect(hard, greaterThan(easy));
    });

    test('свои ошибки рейтинг не меняют', () {
      final s = TrainingState();
      final mine = Puzzle(
        id: 'g1:0',
        fen: Chess.initial.fen,
        solution: const ['e2e4'],
        rating: 0,
        themes: const [mineTheme],
        source: PuzzleSource.mine,
      );
      final change = s.record(mine, solved: false, now: _now);
      expect(change.delta, 0);
      expect(s.rated, 0);
      expect(s.themes[mineTheme]!.attempts, 1);
    });
  });

  group('запись результатов', () {
    test('решение повышает рейтинг, серия, статистика темы', () {
      final s = TrainingState();
      final change = s.record(_p('a', 1200), solved: true, now: _now);
      expect(change.delta, greaterThan(0));
      expect(s.streak, 1);
      expect(s.themes['fork']!.solved, 1);
      expect(s.solvedOn(_now), 1);
      expect(s.history, [s.rating]);
    });

    test('неудача — повтор завтра, потом через 3 и 7 дней', () {
      final s = TrainingState();
      final p = _p('a', 1200);
      s.record(p, solved: false, now: _now);
      expect(s.streak, 0);
      expect(s.records['a']!.due, DateTime(2026, 12, 24));
      expect(s.due([p], _now), isEmpty);
      final tomorrow = DateTime(2026, 12, 24, 9);
      expect(s.due([p], tomorrow), [p]);
      s.record(p, solved: true, now: tomorrow);
      expect(s.records['a']!.due, DateTime(2026, 12, 27));
      s.record(p, solved: true, now: DateTime(2026, 12, 27));
      expect(s.records['a']!.interval, 7);
    });

    test('после всех интервалов задача выучена', () {
      final s = TrainingState();
      final p = _p('a', 1200);
      s.record(p, solved: false, now: _now);
      for (var i = 0; i < reviewIntervals.length; i++) {
        s.record(p, solved: true, now: _now);
      }
      expect(s.records['a']!.due, isNull);
    });

    test('решённая с первого раза в повтор не попадает', () {
      final s = TrainingState()..record(_p('a', 1200), solved: true, now: _now);
      expect(s.records['a']!.due, isNull);
    });
  });

  group('подбор задач', () {
    final bank = [for (var r = 600; r <= 2600; r += 50) _p('p$r', r, r < 1000 ? ['mateIn1'] : ['fork'])];

    test('задача около рейтинга игрока', () {
      final s = TrainingState()..rating = 1500;
      for (var i = 0; i < 20; i++) {
        final p = s.next(bank, random: Random(i))!;
        expect((p.rating - 1500).abs(), lessThanOrEqualTo(300));
      }
    });

    test('фильтр по теме и исключения', () {
      final s = TrainingState()..rating = 1500;
      final p = s.next(bank, theme: 'mateIn1', random: Random(1))!;
      expect(p.themes, contains('mateIn1'));
      final all = bank.map((p) => p.id).toSet();
      expect(s.next(bank, exclude: all), isNull);
    });

    test('сначала нерешавшиеся задачи', () {
      final s = TrainingState()..rating = 1500;
      final small = [_p('a', 1500), _p('b', 1500)];
      s.record(small.first, solved: true, now: _now);
      for (var i = 0; i < 10; i++) {
        expect(s.next(small, random: Random(i))!.id, 'b');
      }
    });

    test('план дня: повторы, свои ошибки, слабые темы, не больше 10', () {
      final s = TrainingState()..rating = 1200;
      for (var i = 0; i < 6; i++) {
        s.record(bank.first, solved: false, now: _now.subtract(const Duration(days: 3)));
      }
      s.addGame(_foolsMate, Side.white);
      final plan = s.dailyPlan(bank, _now, random: Random(1));
      expect(plan.length, planSize);
      expect(plan.first.id, bank.first.id);
      expect(plan.any((p) => p.isMine), isTrue);
      expect(plan.map((p) => p.id).toSet().length, plan.length);
    });
  });

  group('партии', () {
    test('ошибки игрока становятся задачами', () {
      final s = TrainingState()..addGame(_foolsMate, Side.white);
      expect(s.mine, hasLength(1));
      final p = s.mine.single;
      expect(p.solution, ['b1c3']);
      expect(p.solver, Side.white);
      expect(p.lastMove, 'e7e5');
      expect(p.themes, containsAll([mineTheme, 'opening']));
      expect(p.title, contains('2. g4'));
      expect(s.openMine(), [p]);
    });

    test('повторное добавление той же партии не дублирует', () {
      final s = TrainingState()
        ..addGame(_foolsMate, Side.white)
        ..addGame(_foolsMate, Side.white);
      expect(s.mine, hasLength(1));
      expect(s.games, hasLength(1));
      s.addGame(_foolsMate, Side.black);
      expect(s.mine, isEmpty);
    });

    test('слабые места из партий и задач', () {
      final s = TrainingState()..addGame(_foolsMate, Side.white);
      expect(s.games.single.phaseErrors[GamePhase.opening], 1);
      for (var i = 0; i < 5; i++) {
        s.record(_p('f$i', 1200, ['pin']), solved: i == 0, now: _now);
      }
      final weak = s.weakSpots().map((w) => w.theme).toList();
      expect(weak.first, 'pin');
      expect(weak, containsAll(['opening', 'hangingPiece']));
    });
  });

  test('состояние сохраняется в JSON и читается обратно', () {
    final s = TrainingState()
      ..record(_p('a', 1300), solved: false, now: _now)
      ..record(_p('b', 1100), solved: true, now: _now)
      ..addGame(_foolsMate, Side.white);
    final back = TrainingState.fromJson((jsonDecode(jsonEncode(s.toJson())) as Map).cast());
    expect(back.rating, s.rating);
    expect(back.records['a']!.due, s.records['a']!.due);
    expect(back.themes['fork']!.attempts, 2);
    expect(back.mine.single.solution, ['b1c3']);
    expect(back.games.single.phaseErrors[GamePhase.opening], 1);
    expect(back.solvedOn(_now), 1);
  });
}
