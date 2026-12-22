import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../core/puzzle.dart';
import '../data/training_controller.dart';
import 'puzzle_screen.dart';

void openPuzzles(BuildContext context, String title, PuzzleFeed feed) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PuzzleScreen(title: title, feed: feed)));
}

class PuzzlesScreen extends StatelessWidget {
  const PuzzlesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final training = context.watch<Training>();
    return Scaffold(
      appBar: AppBar(title: const Text('Задачи')),
      body: SafeArea(
        child: !training.ready
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _ratingCard(context, training),
                  _planCard(context, training),
                  _mineCard(context, training),
                  const SizedBox(height: 8),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: Text('Темы', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  ),
                  _themeGrid(context, training),
                ],
              ),
      ),
    );
  }

  Widget _ratingCard(BuildContext context, Training t) {
    final s = t.state;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Рейтинг в задачах', style: TextStyle(color: AppColors.textMuted)),
                  Text(
                    '${s.rating}',
                    key: const ValueKey('puzzle-rating'),
                    style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'решено ${s.solvedCount} из ${s.attempts} · серия ${s.streak}',
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              onPressed: () => openPuzzles(context, 'Задачи', themeFeed(null)),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Решать'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _planCard(BuildContext context, Training t) {
    final due = t.due().length;
    final mine = t.state.openMine().length;
    final weak = t.state.weakSpots().take(3).map((w) => themeName(w.theme)).toList();
    final today = t.state.solvedOn(DateTime.now());
    final lines = [
      if (due > 0) 'Повторить: $due',
      if (mine > 0) 'Ошибки из партий: ${mine > 3 ? 3 : mine}',
      if (weak.isNotEmpty) 'Слабые темы: ${weak.join(', ')}',
      if (due == 0 && mine == 0 && weak.isEmpty) 'Задачи под ваш рейтинг',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Тренировка дня', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                Text('сегодня решено $today', style: const TextStyle(color: AppColors.textMuted)),
              ],
            ),
            const SizedBox(height: 8),
            for (final l in lines) Text(l),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('start-plan'),
                onPressed: () => openPuzzles(context, 'Тренировка дня', listFeed(t.dailyPlan())),
                child: const Text('Начать'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mineCard(BuildContext context, Training t) {
    final open = t.state.openMine();
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: const Icon(Icons.history_edu, color: AppColors.accent),
        title: const Text('Мои ошибки'),
        subtitle: Text(
          open.isEmpty
              ? 'Разберите партию — ошибки и зевки из неё появятся здесь задачами'
              : 'Позиций, где можно было сыграть лучше: ${open.length}',
        ),
        trailing: open.isEmpty ? null : const Icon(Icons.chevron_right),
        onTap: open.isEmpty ? null : () => openPuzzles(context, 'Мои ошибки', listFeed(open)),
      ),
    );
  }

  Widget _themeGrid(BuildContext context, Training t) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final key in themeNames.keys)
          ActionChip(
            label: Text(_themeLabel(t, key)),
            onPressed: () => openPuzzles(context, themeName(key), themeFeed(key)),
          ),
      ],
    );
  }

  String _themeLabel(Training t, String key) {
    final stat = t.state.themes[key];
    if (stat == null || stat.attempts == 0) return themeName(key);
    return '${themeName(key)} · ${(stat.success * 100).round()}%';
  }
}
