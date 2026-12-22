import 'package:chess_lens/app/theme.dart';
import 'package:chess_lens/core/game_analyzer.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/core/win_probability.dart';
import 'package:chess_lens/ui/review_screen.dart';
import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _game = loadPgn('1. f3 e5 2. g4 Qh4# 0-1');
final _analysis = buildAnalysis(_game, const [
  PositionEval(Score.cp(30), bestMove: 'e2e4'),
  PositionEval(Score.cp(-60), bestMove: 'e7e5'),
  PositionEval(Score.cp(-30), bestMove: 'b1c3'),
  PositionEval(Score.mate(-1), bestMove: 'd8h4'),
  PositionEval(Score.cp(-cpLimit)),
]);

Future<void> _pump(WidgetTester tester, {PositionEvaluator? evaluator}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: ReviewScreen(
        analysis: _analysis,
        evaluator: evaluator ?? (_) async => const PositionEval(Score.cp(0)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _move(WidgetTester tester, Square from, Square to) async {
  final rect = tester.getRect(find.byType(Chessboard));
  final sq = rect.width / 8;
  Offset center(Square s) => Offset(rect.left + (s.file + 0.5) * sq, rect.top + (7 - s.rank + 0.5) * sq);
  await tester.tapAt(center(from));
  await tester.pump();
  await tester.tapAt(center(to));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('навигация по ходам и советы', (tester) async {
    await _pump(tester);
    expect(find.text('Начальная позиция'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.last_page));
    await tester.pumpAndSettle();
    expect(find.textContaining('2... Qh4#  лучший'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.textContaining('2. g4  зевок'), findsOneWidget);

    await tester.tap(find.text('Советы'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.expand_less));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.chevron_left), findsNothing);
    await tester.tap(find.textContaining('мат в 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2. g4  зевок'), findsOneWidget);
  });

  testWidgets('линия движка над доской', (tester) async {
    await _pump(tester);
    String line() => tester.widget<Text>(find.byKey(const ValueKey('engine-line'))).data!;
    expect(line(), '1. e4');

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(line(), '2... Qh4#');

    await tester.tap(find.byIcon(Icons.last_page));
    await tester.pumpAndSettle();
    expect(line(), 'Мат');
  });

  testWidgets('список ходов прокручивается к текущему ходу', (tester) async {
    final long = loadPgn(
      '1. Nf3 Nf6 2. Ng1 Ng8 3. Nf3 Nf6 4. Ng1 Ng8 5. Nc3 Nc6 6. Nb1 Nb8 7. Nc3 Nc6 8. Nb1 Nb8 '
      '9. Nf3 Nf6 10. Ng1 Ng8 11. Nf3 Nf6 12. Ng1 Ng8 13. Nc3 Nc6 14. Nb1 Nb8 15. e4 e5 *',
    );
    final analysis = buildAnalysis(long, [
      for (var i = 0; i < long.positions.length; i++) const PositionEval(Score.cp(0)),
    ]);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: ReviewScreen(analysis: analysis, evaluator: (_) async => const PositionEval(Score.cp(0))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('15.'), findsNothing);
    await tester.tap(find.byIcon(Icons.last_page));
    await tester.pumpAndSettle();
    expect(find.text('15.'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.first_page));
    await tester.pumpAndSettle();
    expect(find.text('1.'), findsOneWidget);
  });

  testWidgets('удержание кнопки «вперёд» проматывает ходы', (tester) async {
    await _pump(tester);
    final gesture = await tester.startGesture(tester.getCenter(find.byIcon(Icons.chevron_right)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('1. f3'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('2... Qh4#'), findsOneWidget);
  });

  testWidgets('ход партии на доске просто идёт дальше по партии', (tester) async {
    await _pump(tester);
    await _move(tester, Square.f2, Square.f3);
    expect(find.textContaining('1. f3'), findsOneWidget);
    expect(find.text('Свой вариант'), findsNothing);
  });

  testWidgets('свой ход: оценка, категория и возврат к партии', (tester) async {
    final requested = <String>[];
    await _pump(
      tester,
      evaluator: (pos) async {
        requested.add(pos.fen);
        return const PositionEval(Score.cp(30), bestMove: 'e7e5');
      },
    );
    await _move(tester, Square.e2, Square.e4);
    expect(find.text('Свой вариант'), findsOneWidget);
    expect(find.textContaining('1. e4  лучший  +0.30'), findsOneWidget);
    expect(requested.length, 1);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Свой вариант'), findsNothing);
    expect(find.text('Начальная позиция'), findsOneWidget);
  });
}
