import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'progress_screen.dart';
import 'puzzles_screen.dart';

class RootScreen extends StatefulWidget {
  const RootScreen({super.key, this.receiveShares = true});

  final bool receiveShares;

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          HomeScreen(receiveShares: widget.receiveShares, onShared: () => setState(() => _tab = 0)),
          const PuzzlesScreen(),
          const ProgressScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.analytics_outlined), label: 'Разбор'),
          NavigationDestination(icon: Icon(Icons.extension_outlined), label: 'Задачи'),
          NavigationDestination(icon: Icon(Icons.insights_outlined), label: 'Прогресс'),
        ],
      ),
    );
  }
}
