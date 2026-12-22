import 'package:chess_lens/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('главный экран: ошибка при пустом PGN', (tester) async {
    await tester.pumpWidget(const ChessLensApp(receiveShares: false));
    expect(find.text('Chess Lens'), findsOneWidget);
    await tester.tap(find.text('Анализ'));
    await tester.pump();
    expect(find.text('PGN пустой.'), findsOneWidget);
  });
}
