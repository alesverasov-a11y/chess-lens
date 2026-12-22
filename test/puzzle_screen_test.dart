import 'package:chess_lens/app/theme.dart';
import 'package:chess_lens/core/puzzle.dart';
import 'package:chess_lens/data/game_history.dart';
import 'package:chess_lens/data/training_controller.dart';
import 'package:chess_lens/main.dart';
import 'package:chess_lens/ui/puzzle_screen.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'puzzle_test.dart' show mateInOne, mateInTwo;

Future<Training> _training(List<Puzzle> bank) async {
  final t = Training(persist: false, bankLoader: () async => bank);
  await t.load();
  return t;
}

Future<Training> _pump(WidgetTester tester, List<Puzzle> puzzles) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final t = await tester.runAsync(() => _training(puzzles));
  await tester.pumpWidget(
    ChangeNotifierProvider<Training>.value(
      value: t!,
      child: MaterialApp(
        theme: buildTheme(),
        home: PuzzleScreen(title: 'Задачи', feed: listFeed(puzzles)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return t;
}

Future<void> _move(WidgetTester tester, Square from, Square to, Side orientation) async {
  final rect = tester.getRect(find.byType(Chessboard));
  final sq = rect.width / 8;
  Offset center(Square s) => orientation == Side.white
      ? Offset(rect.left + (s.file + 0.5) * sq, rect.top + (7 - s.rank + 0.5) * sq)
      : Offset(rect.left + (7 - s.file + 0.5) * sq, rect.top + (s.rank + 0.5) * sq);
  await tester.tapAt(center(from));
  await tester.pump();
  await tester.tapAt(center(to));
  await tester.pumpAndSettle();
}

String _status(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('puzzle-status'))).data!;

void main() {
  final one = parseLichessPuzzle(mateInOne)!;
  final two = parseLichessPuzzle(mateInTwo)!;

  testWidgets('решение задачи повышает рейтинг', (tester) async {
    final t = await _pump(tester, [one]);
    expect(_status(tester), 'Ваш ход: белые');
    await _move(tester, Square.d4, Square.g7, Side.white);
    expect(_status(tester), 'Решено!');
    expect(t.state.rating, greaterThan(1200));
    expect(find.byKey(const ValueKey('rating-delta')), findsOneWidget);
    await tester.tap(find.text('Следующая'));
    await tester.pumpAndSettle();
    expect(find.text('Задачи закончились'), findsOneWidget);
  });

  testWidgets('неверный ход снимает рейтинг, задачу можно дорешать', (tester) async {
    final t = await _pump(tester, [one]);
    await _move(tester, Square.d4, Square.d5, Side.white);
    expect(_status(tester), startsWith('Не лучший ход'));
    expect(t.state.rating, lessThan(1200));
    final after = t.state.rating;
    await _move(tester, Square.d4, Square.g7, Side.white);
    expect(_status(tester), startsWith('Решено, но'));
    expect(t.state.rating, after);
  });

  testWidgets('задача за чёрных с ответом соперника', (tester) async {
    final t = await _pump(tester, [two]);
    expect(_status(tester), 'Ваш ход: чёрные');
    await _move(tester, Square.d4, Square.d1, Side.black);
    expect(_status(tester), 'Верно! Продолжайте');
    await tester.pump(replyDelay);
    await tester.pumpAndSettle();
    await _move(tester, Square.d1, Square.f1, Side.black);
    expect(_status(tester), 'Решено!');
    expect(t.state.solvedCount, 1);
  });

  testWidgets('подсказка и решение засчитываются как неудача', (tester) async {
    final t = await _pump(tester, [two]);
    await tester.tap(find.text('Подсказка'));
    await tester.pump();
    expect(_status(tester), startsWith('Подсказка'));
    expect(t.state.records[two.id]!.lastOk, isFalse);
    await tester.tap(find.text('Решение'));
    await tester.pump(replyDelay * 4);
    await tester.pumpAndSettle();
    expect(find.text('Следующая'), findsOneWidget);
    expect(t.state.attempts, 1);
  });

  testWidgets('вкладки: задачи и прогресс', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final t = await tester.runAsync(() => _training([one, two]));
    await tester.pumpWidget(ChessLensApp(receiveShares: false, training: t, history: GameHistory(store: MemoryGameStore())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Задачи').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('puzzle-rating')), findsOneWidget);
    expect(find.text('Тренировка дня'), findsOneWidget);
    expect(find.text('Вилка'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('start-plan')));
    await tester.pumpAndSettle();
    expect(find.byType(Chessboard), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Прогресс'));
    await tester.pumpAndSettle();
    expect(find.text('Слабые места'), findsOneWidget);
  });
}
