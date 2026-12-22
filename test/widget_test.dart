import 'package:chess_lens/data/game_history.dart';
import 'package:chess_lens/data/training_controller.dart';
import 'package:chess_lens/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('главный экран: ошибка при пустом PGN', (tester) async {
    await tester.pumpWidget(
      ChessLensApp(
        receiveShares: false,
        training: Training(persist: false, bankLoader: () async => const []),
        history: GameHistory(store: MemoryGameStore()),
      ),
    );
    expect(find.text('Chess Lens'), findsOneWidget);
    await tester.tap(find.text('Анализ'));
    await tester.pump();
    expect(find.text('PGN пустой.'), findsOneWidget);
  });
}
