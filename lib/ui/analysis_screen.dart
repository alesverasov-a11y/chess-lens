import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/edition.dart';
import '../app/theme.dart';
import '../core/game_analyzer.dart';
import '../core/pgn_loader.dart';
import '../data/background_analysis.dart';
import '../data/game_history.dart';
import '../data/opening_book_loader.dart';
import '../data/settings.dart';
import '../engine/stockfish_engine.dart';
import '../engine/shared_engine.dart';
import 'review_screen.dart';

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key, required this.game});

  final LoadedGame game;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> with WidgetsBindingObserver {
  int _done = 0;
  bool _cancelled = false;
  String? _error;
  final Stopwatch _watch = Stopwatch();

  String? get _eta {
    if (_done < 3 || _done >= _total) return null;
    final perPosition = _watch.elapsedMilliseconds / _done;
    final seconds = (perPosition * (_total - _done) / 1000).ceil();
    return 'осталось ~$seconds с';
  }

  int get _total => widget.game.positions.length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_run());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_done == 0 || _done >= _total || StockfishEngine.runInBackground) return;
    if (state == AppLifecycleState.resumed) {
      _watch.start();
    } else {
      _watch.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelled = true;
    super.dispose();
  }

  Future<void> _run() async {
    try {
      await BackgroundAnalysis.start(_total);
      final book = await loadOpeningBook();
      final watch = _watch;
      var engineId = '';
      final analysis = await SharedEngine.run((engine) {
        engineId = engine.id;
        watch.start();
        return analyzeGame(
          widget.game,
          engine,
          book: book,
          profile: engineProfile,
          onProgress: (done, total) {
            unawaited(BackgroundAnalysis.progress(done, total));
            if (mounted) setState(() => _done = done);
          },
          isCancelled: () => _cancelled,
        );
      });
      watch.stop();
      final seconds = (watch.elapsedMilliseconds / 1000).toStringAsFixed(1);
      if (!mounted) return;
      final history = context.read<GameHistory?>();
      final side = widget.game.sideOf(context.read<Settings?>()?.username) ?? Side.white;
      if (history != null) {
        try {
          await history.save(analysis, side: side);
        } on Object {
          debugPrint('history save failed');
        }
      }
      if (!mounted) return;
      unawaited(
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => ReviewScreen(
              analysis: analysis,
              player: side,
              footer: 'Анализ: $seconds с, ${analysis.evals.length} позиций, глубина ${engineProfile.depth} · $engineId',
            ),
          ),
        ),
      );
    } on AnalysisCancelled {
      return;
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      await BackgroundAnalysis.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final starting = _done == 0;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.game.white} — ${widget.game.black}')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: _error != null
                ? Text('Ошибка анализа: $_error', textAlign: TextAlign.center)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$_done / $_total',
                        style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        starting ? 'подготовка движка…' : 'позиций проанализировано',
                        style: const TextStyle(color: AppColors.textMuted),
                      ),
                      if (_eta != null) ...[
                        const SizedBox(height: 4),
                        Text(_eta!, style: const TextStyle(color: AppColors.textMuted)),
                      ],
                      const SizedBox(height: 24),
                      LinearProgressIndicator(
                        value: starting ? null : _done / _total,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 24),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Отменить'),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
