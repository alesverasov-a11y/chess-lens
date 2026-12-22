import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app/theme.dart';
import 'data/training_controller.dart';
import 'ui/root_screen.dart';

void main() {
  runApp(const ChessLensApp());
}

class ChessLensApp extends StatelessWidget {
  const ChessLensApp({super.key, this.receiveShares = true, this.training});

  final bool receiveShares;
  final Training? training;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<Training>(
      create: (_) => (training ?? Training())..load(),
      child: MaterialApp(
        title: 'Chess Lens',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: RootScreen(receiveShares: receiveShares),
      ),
    );
  }
}
