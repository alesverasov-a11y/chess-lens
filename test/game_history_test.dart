import 'package:chess_lens/app/theme.dart';
import 'package:chess_lens/core/game_analyzer.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/core/saved_game.dart';
import 'package:chess_lens/core/win_probability.dart';
import 'package:chess_lens/data/game_history.dart';
import 'package:chess_lens/data/settings.dart';
import 'package:chess_lens/data/training_controller.dart';
import 'package:chess_lens/main.dart';
import 'package:chess_lens/ui/review_screen.dart';
import 'package:chess_lens/ui/widgets/history_list.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _pgn = '''
[Event "Live \\"Chess\\""]
[Date "2026.12.20"]
[White "Alice"]
[Black "Bob"]
[Result "0-1"]
[WhiteElo "1200"]
[BlackElo "1250"]
[TimeControl "180+2"]

1. f3 {[%clk 0:02:59]} e5 2. g4 Qh4# 0-1
''';

const _evals = [
  PositionEval(Score.cp(30), bestMove: 'e2e4', pv: ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6', 'b5a4', 'g8f6']),
  PositionEval(Score.cp(-60), bestMove: 'e7e5', secondScore: Score.cp(-40)),
  PositionEval(Score.cp(-30), bestMove: 'b1c3'),
  PositionEval(Score.mate(-1), bestMove: 'd8h4'),
  PositionEval(Score.cp(-cpLimit)),
];

GameAnalysis _analysis([String pgn = _pgn]) => buildAnalysis(loadPgn(pgn), _evals);

GameAnalysis _numbered(int n) => _analysis(_pgn.replaceFirst('Alice', 'Alice$n'));

GameHistory _history(MemoryGameStore store, {int limit = plainGameLimit}) =>
    GameHistory(store: store, plainLimit: limit, bookLoader: () async => null);

void main() {
  group('формат', () {
    test('контроль времени', () {
      expect(timeClassOf('60'), TimeClass.bullet);
      expect(timeClassOf('120+1'), TimeClass.bullet);
      expect(timeClassOf('180+2'), TimeClass.blitz);
      expect(timeClassOf('600'), TimeClass.rapid);
      expect(timeClassOf('1800+30'), TimeClass.rapid);
      expect(timeClassOf('3600'), TimeClass.classical);
      expect(timeClassOf('1/86400'), TimeClass.daily);
      expect(timeClassOf(null), TimeClass.unknown);
      expect(timeClassOf('-'), TimeClass.unknown);
    });

    test('исход с точки зрения игрока', () {
      expect(outcomeFor('1-0', Side.white), GameOutcome.win);
      expect(outcomeFor('1-0', Side.black), GameOutcome.loss);
      expect(outcomeFor('0-1', Side.black), GameOutcome.win);
      expect(outcomeFor('1/2-1/2', Side.white), GameOutcome.draw);
      expect(outcomeFor('*', Side.white), GameOutcome.unknown);
    });

    test('разбор восстанавливается из сохранённого текста', () {
      final a = _analysis();
      final data = decodeAnalysis(encodeAnalysis(a));
      expect(data.game.headers, a.game.headers);
      expect(data.game.moves.map((m) => m.san), a.game.moves.map((m) => m.san));
      expect(data.evals[0].pv, hasLength(savedPvPlies));
      expect(data.evals[1].secondScore, const Score.cp(-40));
      expect(data.evals[3].score, const Score.mate(-1));
      final back = buildAnalysis(data.game, data.evals);
      expect(back.moves.map((m) => m.category), a.moves.map((m) => m.category));
      expect(back.accuracyOf(Side.white), a.accuracyOf(Side.white));
    });

    test('партия с позиции и ходом чёрных', () {
      const pgn = '[FEN "4k3/8/8/8/8/8/4P3/4K3 b - - 0 1"]\n[SetUp "1"]\n\n1... Kd7 2. e4 *';
      final g = loadPgn(pgn);
      expect(loadPgn(pgnOf(g)).moves.map((m) => m.san), ['Kd7', 'e4']);
    });

    test('метаданные для истории', () {
      final m = GameMeta.of(_analysis(), id: 'x', side: Side.black, savedAt: DateTime(2026, 12, 23));
      expect(m.white, 'Alice');
      expect(m.blackElo, '1250');
      expect(m.moves, 2);
      expect(m.sideFor('BOB '), Side.black);
      expect(m.sideFor('alice'), Side.white);
      expect(m.sideFor('someone'), Side.white);
      expect(m.sideFor(null), Side.white);
      expect(m.outcomeOf('bob'), GameOutcome.win);
      expect(m.outcomeOf('Alice'), GameOutcome.loss);
      expect(m.outcomeOf('nobody'), GameOutcome.loss);
      expect(m.timeClass, TimeClass.blitz);
      expect(formatGameDate(m), '20.12.2026');
      final back = GameMeta.fromJson(m.toJson());
      expect(back.blackAccuracy, m.blackAccuracy);
      expect(back.side, Side.black);
    });
  });

  group('история', () {
    test('сохранение, повтор той же партии, сторона, удаление', () async {
      final store = MemoryGameStore();
      final h = _history(store);
      expect(await h.save(_analysis()), Side.white);
      expect(await h.save(_analysis(), side: Side.black), Side.black);
      expect(h.games, hasLength(1));
      final opened = await h.open(h.games.single.id);
      expect(opened.moves, hasLength(4));
      await h.delete(h.games.single.id);
      expect(h.games, isEmpty);
      expect(store.rows, isEmpty);
    });

    test('новые сверху, старые сверх лимита сжимаются и открываются', () async {
      final store = MemoryGameStore();
      final h = _history(store, limit: 2);
      for (var i = 0; i < 4; i++) {
        await h.save(_numbered(i), now: DateTime(2026, 12, 1 + i));
      }
      expect(h.games.map((g) => g.white), ['Alice3', 'Alice2', 'Alice1', 'Alice0']);
      expect(h.games.map((g) => g.compressed), [false, false, true, true]);
      final old = store.rows[h.games.last.id]!;
      expect(old.body, isNull);
      expect(old.packed!.length, lessThan(encodeAnalysis(_numbered(0)).length));
      final opened = await h.open(h.games.last.id);
      expect(opened.game.white, 'Alice0');
      final reloaded = _history(store, limit: 2);
      await reloaded.load();
      expect(reloaded.games.where((g) => g.compressed), hasLength(2));
    });
  });

  testWidgets('история на главной: строка как на chess.com, открытие и удаление', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final store = MemoryGameStore();
    final h = _history(store);
    await tester.runAsync(() async {
      await h.save(_analysis(), side: Side.black);
    });
    await tester.pumpWidget(
      ChessLensApp(
        receiveShares: false,
        history: h,
        training: Training(persist: false, bankLoader: () async => const []),
        settings: Settings(persist: false, username: 'bob'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('История · 1'), findsOneWidget);
    expect(find.text('Alice'), findsOneWidget);
    expect(find.text(' (1250)'), findsOneWidget);
    expect(find.text('+'), findsOneWidget);
    expect(find.text('2 ход.'), findsOneWidget);
    expect(find.byIcon(Icons.bolt), findsOneWidget);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('username-field')), 'stranger');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('−'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Alice'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.byType(ReviewScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.drag(find.text('Alice'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(h.games, isEmpty);
    expect(find.text('Здесь появятся разобранные партии'), findsOneWidget);
  });

  test('тема не сломана', () => expect(buildTheme(), isNotNull));
}
