import 'dart:async';
import 'dart:math';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/theme.dart';
import '../core/move_sound.dart';
import '../core/puzzle.dart';
import '../core/training.dart';
import '../data/sound_player.dart';
import '../data/training_controller.dart';
import 'widgets/board_scheme.dart';

const Duration replyDelay = Duration(milliseconds: 500);
const Color hintColor = Color(0xCC4A90D9);
const Color successColor = Color(0xFF4CAF50);
const Color failColor = Color(0xFFD9534F);

typedef PuzzleFeed = Puzzle? Function(Training training, Set<String> done);

PuzzleFeed themeFeed(String? theme) => (t, done) => t.next(theme: theme, exclude: done);

PuzzleFeed listFeed(List<Puzzle> puzzles) => (t, done) {
  for (final p in puzzles) {
    if (!done.contains(p.id)) return p;
  }
  return null;
};

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key, required this.title, required this.feed});

  final String title;
  final PuzzleFeed feed;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  late final Training _training;
  late final ChessboardController _board;
  final Set<String> _seen = {};
  PuzzleAttempt? _attempt;
  bool _failed = false;
  bool _recorded = false;
  bool _done = false;
  bool _busy = false;
  Square? _hint;
  RatingChange? _change;
  String _status = '';
  Color _statusColor = AppColors.text;
  int _solvedInSession = 0;
  int _playedInSession = 0;

  @override
  void initState() {
    super.initState();
    _training = context.read<Training>();
    _board = ChessboardController(game: _emptyData);
    _next();
    SoundPlayer.init();
  }

  @override
  void dispose() {
    _board.dispose();
    super.dispose();
  }

  static final GameData _emptyData = GameData(
    fen: Chess.initial.fen,
    playerSide: PlayerSide.none,
    sideToMove: Side.white,
    validMoves: const {},
  );

  Move? get _lastMove {
    final attempt = _attempt;
    if (attempt == null) return null;
    final move = attempt.lastMove;
    if (move != null) return move;
    final uci = attempt.puzzle.lastMove;
    return uci == null ? null : Move.parse(uci);
  }

  GameData _data() {
    final attempt = _attempt;
    if (attempt == null) return _emptyData;
    final pos = attempt.position;
    final canMove = !_done && !_busy && attempt.solverToMove;
    return GameData(
      fen: pos.fen,
      lastMove: _lastMove,
      playerSide: canMove ? (attempt.puzzle.solver == Side.white ? PlayerSide.white : PlayerSide.black) : PlayerSide.none,
      sideToMove: pos.turn,
      validMoves: canMove ? makeLegalMoves(pos) : const {},
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
    );
  }

  void _next() {
    final puzzle = widget.feed(_training, _seen);
    setState(() {
      _failed = false;
      _recorded = false;
      _done = false;
      _busy = false;
      _hint = null;
      _change = null;
      if (puzzle == null) {
        _attempt = null;
        _status = 'Задачи закончились';
        _statusColor = AppColors.textMuted;
        return;
      }
      _seen.add(puzzle.id);
      _attempt = PuzzleAttempt(puzzle);
      _status = 'Ваш ход: ${puzzle.solver == Side.white ? 'белые' : 'чёрные'}';
      _statusColor = AppColors.text;
    });
    _board.updatePosition(_data(), animate: false);
  }

  void _play(Position before, Move move) {
    SoundPlayer.play(soundFor(before, move, player: _attempt!.puzzle.solver));
  }

  void _onMove(Move raw, {bool? viaDragAndDrop}) {
    final attempt = _attempt;
    if (attempt == null || _done || _busy) return;
    final before = attempt.position;
    final move = raw is NormalMove ? before.normalizeMove(raw) : raw;
    if (!before.isLegal(move)) {
      _board.updatePosition(_data());
      return;
    }
    final step = attempt.play(move);
    switch (step) {
      case PuzzleStep.wrong:
        _fail();
        setState(() {
          _status = 'Не лучший ход, попробуйте ещё';
          _statusColor = failColor;
        });
        _board.updatePosition(_data(), animate: false);
      case PuzzleStep.solved:
        _play(before, move);
        _finish();
      case PuzzleStep.correct:
        _play(before, move);
        setState(() {
          _hint = null;
          _busy = true;
          _status = 'Верно! Продолжайте';
          _statusColor = successColor;
        });
        _board.updatePosition(_data());
        _reply(attempt);
    }
  }

  void _reply(PuzzleAttempt attempt) {
    Future<void>.delayed(replyDelay, () {
      if (!mounted || _attempt != attempt) return;
      final before = attempt.position;
      final move = attempt.playReply();
      if (move != null) _play(before, move);
      setState(() => _busy = false);
      _board.updatePosition(_data());
      if (attempt.finished) _finish();
    });
  }

  void _fail() {
    _failed = true;
    if (_recorded) return;
    _recorded = true;
    _playedInSession++;
    _change = _training.record(_attempt!.puzzle, solved: false);
  }

  void _finish() {
    if (!_recorded) {
      _recorded = true;
      _playedInSession++;
      _solvedInSession++;
      _change = _training.record(_attempt!.puzzle, solved: true);
    }
    setState(() {
      _done = true;
      _hint = null;
      _status = _failed ? 'Решено, но не с первой попытки' : 'Решено!';
      _statusColor = _failed ? AppColors.textMuted : successColor;
    });
    _board.updatePosition(_data());
  }

  void _showHint() {
    final move = _attempt?.expectedMove;
    if (move is! NormalMove) return;
    _fail();
    setState(() {
      _hint = move.from;
      _status = 'Подсказка: ходит отмеченная фигура';
      _statusColor = hintColor;
    });
  }

  Future<void> _showSolution() async {
    final attempt = _attempt;
    if (attempt == null || _done) return;
    _fail();
    setState(() {
      _busy = true;
      _hint = null;
      _status = 'Решение';
      _statusColor = AppColors.textMuted;
    });
    while (mounted && _attempt == attempt && !attempt.finished) {
      final before = attempt.position;
      final move = attempt.playReply();
      if (move == null) break;
      _play(before, move);
      _board.updatePosition(_data());
      await Future<void>.delayed(replyDelay);
    }
    if (!mounted || _attempt != attempt) return;
    setState(() {
      _busy = false;
      _done = true;
    });
    _board.updatePosition(_data());
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('$_solvedInSession / $_playedInSession', key: const ValueKey('session-score')),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: attempt == null
            ? _empty()
            : ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  _header(attempt.puzzle),
                  const SizedBox(height: 8),
                  _boardView(attempt.puzzle),
                  const SizedBox(height: 12),
                  Text(
                    _status,
                    key: const ValueKey('puzzle-status'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: _statusColor),
                  ),
                  const SizedBox(height: 12),
                  _actions(),
                  if (_done) ...[const SizedBox(height: 12), _themes(attempt.puzzle)],
                ],
              ),
      ),
    );
  }

  Widget _empty() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_status, style: const TextStyle(fontSize: 18)),
        const SizedBox(height: 8),
        Text('Решено $_solvedInSession из $_playedInSession', style: const TextStyle(color: AppColors.textMuted)),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Готово')),
      ],
    ),
  );

  Widget _header(Puzzle puzzle) {
    final change = _change;
    final rating = _training.state.rating;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                puzzle.isMine ? puzzle.title ?? 'Ошибка из партии' : 'Задача ${puzzle.rating}',
                style: const TextStyle(fontWeight: FontWeight.w600),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text('Рейтинг $rating', style: const TextStyle(color: AppColors.textMuted)),
            if (change != null && change.delta != 0) ...[
              const SizedBox(width: 8),
              Text(
                change.delta > 0 ? '+${change.delta}' : '${change.delta}',
                key: const ValueKey('rating-delta'),
                style: TextStyle(fontWeight: FontWeight.w700, color: change.delta > 0 ? successColor : failColor),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _boardView(Puzzle puzzle) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = min(constraints.maxWidth, MediaQuery.sizeOf(context).height * 0.55);
        final hint = _hint;
        return Center(
          child: Chessboard(
            size: size,
            controller: _board,
            orientation: puzzle.solver,
            onMove: _onMove,
            shapes: hint == null ? const {} : {Circle(color: hintColor, orig: hint)},
            settings: ChessboardSettings(
              colorScheme: boardScheme(AppColors.accent),
              enableCoordinates: true,
              borderRadius: BorderRadius.circular(6),
              enablePremoves: false,
            ),
          ),
        );
      },
    );
  }

  Widget _actions() {
    if (_done) {
      return FilledButton.icon(
        onPressed: _next,
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Следующая'),
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _showHint,
            icon: const Icon(Icons.lightbulb_outline),
            label: const Text('Подсказка'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : _showSolution,
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Решение'),
          ),
        ),
      ],
    );
  }

  Widget _themes(Puzzle puzzle) {
    final names = puzzle.themes.where((t) => t == mineTheme || themeNames.containsKey(t)).map(themeName).toList();
    if (names.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [for (final n in names) Chip(label: Text(n), visualDensity: VisualDensity.compact)],
    );
  }
}
