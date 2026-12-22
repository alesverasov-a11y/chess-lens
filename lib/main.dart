import 'package:material_ui/material_ui.dart';

import 'app/theme.dart';
import 'ui/home_screen.dart';

void main() {
  runApp(const ChessLensApp());
}

class ChessLensApp extends StatelessWidget {
  const ChessLensApp({super.key, this.receiveShares = true});

  final bool receiveShares;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chess Lens',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: HomeScreen(receiveShares: receiveShares),
    );
  }
}
