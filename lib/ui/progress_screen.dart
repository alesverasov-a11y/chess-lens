import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../core/game_phase.dart';
import '../core/puzzle.dart';
import '../data/training_controller.dart';
import 'puzzle_screen.dart';
import 'puzzles_screen.dart';

const Map<GamePhase, String> _phaseNames = {
  GamePhase.opening: 'Дебют',
  GamePhase.middlegame: 'Миттельшпиль',
  GamePhase.endgame: 'Эндшпиль',
};

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Training>();
    final s = t.state;
    final attempts = s.attempts;
    final weak = s.weakSpots();
    final themes = s.themes.entries.where((e) => e.key != mineTheme && e.value.attempts > 0).toList()
      ..sort((a, b) => a.value.success.compareTo(b.value.success));
    return Scaffold(
      appBar: AppBar(title: const Text('Прогресс')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Рейтинг в задачах', style: TextStyle(color: AppColors.textMuted)),
                    Text('${s.rating}', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800)),
                    if (s.history.length >= 2) ...[
                      const SizedBox(height: 8),
                      SizedBox(height: 80, width: double.infinity, child: CustomPaint(painter: _HistoryPainter(s.history))),
                    ],
                  ],
                ),
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    _stat('${s.solvedCount}', 'решено'),
                    _stat(attempts == 0 ? '—' : '${(s.solvedCount * 100 / attempts).round()}%', 'с первой попытки'),
                    _stat('${s.bestStreak}', 'лучшая серия'),
                    _stat('${s.solvedOn(DateTime.now())}', 'сегодня'),
                  ],
                ),
              ),
            ),
            _section('Слабые места'),
            if (weak.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Пока мало данных: решите задачи по темам и разберите несколько партий.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            for (final w in weak)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.trending_down, color: Color(0xFFE8873A)),
                  title: Text(themeName(w.theme)),
                  subtitle: Text(w.reason),
                  trailing: const Icon(Icons.play_arrow),
                  onTap: () => openPuzzles(context, themeName(w.theme), themeFeed(w.theme)),
                ),
              ),
            if (themes.isNotEmpty) ...[
              _section('Темы'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      for (final e in themes)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(flex: 3, child: Text(themeName(e.key))),
                              Expanded(
                                flex: 3,
                                child: LinearProgressIndicator(
                                  value: e.value.success,
                                  minHeight: 6,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              SizedBox(
                                width: 64,
                                child: Text(
                                  '${e.value.solved}/${e.value.attempts}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(color: AppColors.textMuted),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            if (s.games.isNotEmpty) ...[
              _section('Разобранные партии: ${s.games.length}'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final phase in GamePhase.values)
                        Text('${_phaseNames[phase]}: ошибок и зевков ${s.games.fold(0, (n, g) => n + (g.phaseErrors[phase] ?? 0))}'),
                      Text('Пропущено матов: ${s.games.fold(0, (n, g) => n + g.missedMates)}'),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
  );

  Widget _stat(String value, String label) => Expanded(
    child: Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text(label, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ],
    ),
  );
}

class _HistoryPainter extends CustomPainter {
  _HistoryPainter(this.values);

  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = values.reduce(min) - 20;
    final hi = values.reduce(max) + 20;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height * (1 - (values[i] - lo) / (hi - lo));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_HistoryPainter old) => old.values != values || old.values.length != values.length;
}
