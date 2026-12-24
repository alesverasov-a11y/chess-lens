import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app/theme.dart';
import 'data/game_history.dart';
import 'data/settings.dart';
import 'data/training_controller.dart';
import 'ui/root_screen.dart';

void main() {
  runApp(const ChessLensApp());
}

class ChessLensApp extends StatelessWidget {
  const ChessLensApp({super.key, this.receiveShares = true, this.training, this.history, this.settings});

  final bool receiveShares;
  final Training? training;
  final GameHistory? history;
  final Settings? settings;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<Settings>(create: (_) => (settings ?? Settings())..load()),
        ChangeNotifierProvider<Training>(create: (_) => (training ?? Training())..load()),
        ChangeNotifierProvider<GameHistory>(create: (_) => (history ?? GameHistory())..load()),
      ],
      child: MaterialApp(
        title: 'Chess Lens',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: RootScreen(receiveShares: receiveShares),
      ),
    );
  }
}
