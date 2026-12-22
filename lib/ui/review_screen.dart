import 'dart:math';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/advice.dart';
import '../core/game_analyzer.dart';
import '../core/move_classifier.dart';
import '../core/move_sound.dart';
import '../core/notation.dart';
import '../data/sound_player.dart';
import '../engine/shared_engine.dart';
import 'widgets/category_badge.dart';
import 'widgets/eval_bar.dart';
import 'widgets/eval_graph.dart';
import 'widgets/format.dart';
import 'widgets/move_list.dart';
import 'widgets/repeat_button.dart';

const Color betterMoveArrow = Color(0xCC4FB07A);
const Color nextMoveArrow = Color(0xAA4A90D9);
const int exploreMovetimeMs = 800;

typedef PositionEvaluator = Future<PositionEval> Function(Position position);

Future<PositionEval> _engineEvaluator(Position position) => SharedEngine.run(
  (engine) => evaluatePosition(position, engine, movetimeMs: exploreMovetimeMs),
);

ChessboardColorScheme _boardScheme(Color highlight) =>
    ChessboardColorScheme.brown.copyWith(
      lightSquare: AppColors.boardLight,
      darkSquare: AppColors.boardDark,
      background: const SolidColorChessboardBackground(
        lightSquare: AppColors.boardLight,
        darkSquare: AppColors.boardDark,
      ),
      whiteCoordBackground: const SolidColorChessboardBackground(
        lightSquare: AppColors.boardLight,
        darkSquare: AppColors.boardDark,
        coordinates: true,
      ),
      blackCoordBackground: const SolidColorChessboardBackground(
        lightSquare: AppColors.boardLight,
        darkSquare: AppColors.boardDark,
        coordinates: true,
        orientation: Side.black,
      ),
      lastMove: HighlightDetails(solidColor: highlight.withValues(alpha: 0.5)),
    );

Square _destination(Move move, Position before) {
  if (move is NormalMove) {
    final piece = before.board.pieceAt(move.from);
    final target = before.board.pieceAt(move.to);
    if (piece?.role == Role.king && target?.role == Role.rook && target?.color == piece?.color) {
      final kingside = move.to.file > move.from.file;
      return Square.fromCoords(File(kingside ? 6 : 2), move.from.rank);
    }
    return move.to;
  }
  return (move as DropMove).to;
}

Arrow? _arrow(Position position, String? uci, Color color) {
  final move = legalMoveFromUci(position, uci);
  if (move is! NormalMove) return null;
  return Arrow(color: color, orig: move.from, dest: _destination(move, position));
}

String _moveLabel(Position before, String san) => before.turn == Side.white
    ? '${before.fullmoves}. $san'
    : '${before.fullmoves}... $san';

bool _bestLike(MoveCategory c) =>
    c == MoveCategory.best ||
    c == MoveCategory.great ||
    c == MoveCategory.brilliant ||
    c == MoveCategory.book ||
    c == MoveCategory.forced;

class _Node {
  _Node(this.position, this.move, this.san);

  final Position position;
  final Move move;
  final String san;
  PositionEval? eval;
}

class _View {
  const _View({
    required this.position,
    this.lastMove,
    this.before,
    this.evalBefore,
    this.evalNow,
    this.category,
    this.label,
  });

  final Position position;
  final Move? lastMove;
  final Position? before;
  final PositionEval? evalBefore;
  final PositionEval? evalNow;
  final MoveCategory? category;
  final String? label;
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.analysis,
    this.player = Side.white,
    this.footer,
    this.evaluator = _engineEvaluator,
  });

  final GameAnalysis analysis;
  final Side player;
  final String? footer;
  final PositionEvaluator evaluator;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final ChessboardController _board;
  late int _ply;
  late Side _orientation;
  late Side _player;
  late List<Advice> _advice;
  bool _expanded = false;
  int? _base;
  List<_Node> _nodes = [];
  int _idx = 0;

  GameAnalysis get _a => widget.analysis;
  int get _maxPly => _a.moves.length;
  bool get _exploring => _base != null;

  @override
  void initState() {
    super.initState();
    _ply = 0;
    _player = widget.player;
    _orientation = widget.player;
    _advice = buildAdvice(_a, _player);
    _board = ChessboardController(game: _gameData(_view()));
    SoundPlayer.init().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _board.dispose();
    super.dispose();
  }

  _View _view() {
    final base = _base;
    if (base == null) {
      if (_ply == 0) {
        return _View(position: _a.game.positions.first, evalNow: _a.evals.first);
      }
      final m = _a.moves[_ply - 1];
      return _View(
        position: m.after,
        lastMove: m.move.move,
        before: m.before,
        evalBefore: m.evalBefore,
        evalNow: m.evalAfter,
        category: m.category,
        label: m.move.label,
      );
    }
    final node = _nodes[_idx - 1];
    final before = _idx == 1 ? _a.game.positions[base] : _nodes[_idx - 2].position;
    final evalBefore = _idx == 1 ? _a.evals[base] : _nodes[_idx - 2].eval;
    final evalNow = node.eval;
    final category = evalBefore != null && evalNow != null
        ? classifySingleMove(before: before, move: node.move, evalBefore: evalBefore, evalAfter: evalNow)
        : null;
    return _View(
      position: node.position,
      lastMove: node.move,
      before: before,
      evalBefore: evalBefore,
      evalNow: evalNow,
      category: category,
      label: _moveLabel(before, node.san),
    );
  }

  GameData _gameData(_View v) {
    final pos = v.position;
    final over = pos.isGameOver;
    return GameData(
      fen: pos.fen,
      lastMove: v.lastMove,
      playerSide: over ? PlayerSide.none : PlayerSide.both,
      sideToMove: pos.turn,
      validMoves: over ? const {} : makeLegalMoves(pos),
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
    );
  }

  void _apply(VoidCallback change) {
    final before = _view().position.fen;
    setState(change);
    final view = _view();
    _board.updatePosition(_gameData(view));
    final move = view.lastMove;
    final from = view.before;
    if (view.position.fen != before && move != null && from != null) {
      SoundPlayer.play(soundFor(from, move, player: _player));
    }
  }

  Future<void> _toggleSound() async {
    await SoundPlayer.setEnabled(!SoundPlayer.enabled);
    if (mounted) setState(() {});
  }

  void _exitExplore() {
    _base = null;
    _nodes = [];
    _idx = 0;
  }

  void _goTo(int ply) {
    _apply(() {
      _expanded = false;
      _exitExplore();
      _ply = ply.clamp(0, _maxPly);
    });
  }

  void _step(int delta) {
    final base = _base;
    if (base == null) {
      _goTo(_ply + delta);
      return;
    }
    final next = _idx + delta;
    if (next <= 0) {
      _goTo(base);
    } else {
      _apply(() => _idx = min(next, _nodes.length));
    }
  }

  void _onMove(Move raw, {bool? viaDragAndDrop}) {
    final view = _view();
    final pos = view.position;
    final move = raw is NormalMove ? pos.normalizeMove(raw) : raw;
    if (!pos.isLegal(move)) {
      _board.updatePosition(_gameData(view));
      return;
    }
    final after = pos.play(move);
    if (!_exploring && _ply < _maxPly && _a.game.positions[_ply + 1].fen == after.fen) {
      _goTo(_ply + 1);
      return;
    }
    if (_exploring && _idx < _nodes.length && _nodes[_idx].position.fen == after.fen) {
      _apply(() => _idx++);
      return;
    }
    final san = pos.makeSan(move).$2;
    final node = _Node(after, move, san);
    _apply(() {
      if (!_exploring) {
        _base = _ply;
        _nodes = [];
        _idx = 0;
      }
      _nodes = [..._nodes.take(_idx), node];
      _idx = _nodes.length;
    });
    widget.evaluator(after).then((eval) {
      if (!mounted) return;
      setState(() => node.eval = eval);
    }, onError: (Object _) {});
  }

  void _setPlayer(Side side) {
    setState(() {
      _player = side;
      _orientation = side;
      _advice = buildAdvice(_a, side);
    });
  }

  int? _plyOf(int moveNumber, Side side) {
    final i = _a.moves.indexWhere((m) => m.move.moveNumber == moveNumber && m.side == side);
    return i < 0 ? null : i + 1;
  }

  @override
  Widget build(BuildContext context) {
    final view = _view();
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Разбор партии'),
          actions: [
            IconButton(
              tooltip: SoundPlayer.enabled ? 'Выключить звук' : 'Включить звук',
              icon: Icon(SoundPlayer.enabled ? Icons.volume_up : Icons.volume_off),
              onPressed: _toggleSound,
            ),
            IconButton(
              tooltip: 'Перевернуть доску',
              icon: const Icon(Icons.swap_vert),
              onPressed: () => setState(() => _orientation = _orientation.opposite),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (!_expanded) ...[
                _engineLine(view),
                _playerStrip(_orientation.opposite),
                _boardRow(view),
                _playerStrip(_orientation),
                _navigation(view),
              ],
              Row(
                children: [
                  const Expanded(
                    child: TabBar(tabs: [Tab(text: 'Ходы'), Tab(text: 'Обзор'), Tab(text: 'Советы')]),
                  ),
                  IconButton(
                    tooltip: _expanded ? 'Показать доску' : 'Развернуть',
                    icon: Icon(_expanded ? Icons.expand_more : Icons.expand_less),
                    onPressed: () => setState(() => _expanded = !_expanded),
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    MoveList(analysis: _a, ply: _exploring ? _base! : _ply, onSelect: _goTo),
                    _overview(),
                    _adviceTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _engineLine(_View view) {
    final pos = view.position;
    final eval = view.evalNow;
    final String line;
    if (pos.isCheckmate) {
      line = 'Мат';
    } else if (pos.isGameOver) {
      line = 'Ничья';
    } else if (eval == null) {
      line = 'Движок считает…';
    } else {
      final uci = eval.pv.isNotEmpty ? eval.pv : [?eval.bestMove];
      line = formatLine(pos, lineToSan(pos, uci, maxPlies: bestLinePlies));
    }
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          const Icon(Icons.memory, size: 16, color: AppColors.textMuted),
          const SizedBox(width: 8),
          if (eval != null && !pos.isGameOver) ...[
            Text(formatScore(eval.score), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              line,
              key: const ValueKey('engine-line'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _playerStrip(Side side) {
    final name = side == Side.white ? _a.game.white : _a.game.black;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: side == Side.white ? Colors.white : Colors.black,
              border: Border.all(color: AppColors.textMuted),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(name, overflow: TextOverflow.ellipsis)),
          Text(
            formatAccuracy(_a.accuracyOf(side)),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _boardRow(_View view) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const barWidth = 18.0;
        const gap = 6.0;
        final screenHeight = MediaQuery.sizeOf(context).height;
        final size = min(constraints.maxWidth - barWidth - gap - 16, screenHeight * 0.5);
        final category = view.category;
        final shapes = <Shape>{};
        final before = view.before;
        if (before != null && category != null && !_bestLike(category)) {
          final better = _arrow(before, view.evalBefore?.bestMove, betterMoveArrow);
          if (better != null) shapes.add(better);
        }
        final next = _arrow(view.position, view.evalNow?.bestMove, nextMoveArrow);
        if (next != null && !shapes.any((s) => s is Arrow && s.orig == next.orig && s.dest == next.dest)) {
          shapes.add(next);
        }
        final annotations = <Square, Annotation>{};
        final last = view.lastMove;
        if (last != null && before != null && category != null) {
          annotations[_destination(last, before)] = Annotation(
            symbol: categorySymbols[category]!,
            color: categoryColors[category]!,
          );
        }
        final score = (view.evalNow ?? view.evalBefore)?.score ?? _a.evals.first.score;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              EvalBar(score: score, orientation: _orientation, height: size, width: barWidth),
              const SizedBox(width: gap),
              Chessboard(
                size: size,
                controller: _board,
                orientation: _orientation,
                onMove: _onMove,
                shapes: shapes,
                annotations: annotations,
                settings: ChessboardSettings(
                  colorScheme: _boardScheme(
                    category == null ? AppColors.accent : categoryColors[category]!,
                  ),
                  enableCoordinates: true,
                  borderRadius: BorderRadius.circular(6),
                  enablePremoves: false,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _navigation(_View view) {
    final category = view.category;
    final String text;
    if (view.label == null) {
      text = _a.opening?.name ?? 'Начальная позиция';
    } else if (view.evalNow == null) {
      text = '${view.label}  оценка…';
    } else {
      final name = category == null ? '' : '  ${categoryNames[category]}';
      text = '${view.label}$name  ${formatScore(view.evalNow!.score)}';
    }
    return Row(
      children: [
        IconButton(icon: const Icon(Icons.first_page), onPressed: () => _goTo(0)),
        RepeatIconButton(iconSize: 30, icon: Icons.chevron_left, onStep: () => _step(-1)),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_exploring)
                const Text('Свой вариант', style: TextStyle(fontSize: 11, color: AppColors.accent)),
              Text(
                text,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: category == null ? AppColors.textMuted : categoryColors[category],
                ),
              ),
            ],
          ),
        ),
        if (_exploring)
          IconButton(
            tooltip: 'Вернуться к партии',
            icon: const Icon(Icons.close),
            onPressed: () => _goTo(_base!),
          ),
        RepeatIconButton(iconSize: 30, icon: Icons.chevron_right, onStep: () => _step(1)),
        IconButton(icon: const Icon(Icons.last_page), onPressed: () => _goTo(_maxPly)),
      ],
    );
  }

  Widget _overview() {
    final opening = _a.opening;
    final white = _a.countsOf(Side.white);
    final black = _a.countsOf(Side.black);
    final moments = _a.keyMoments;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        EvalGraph(analysis: _a, ply: _exploring ? _base! : _ply, onSelect: _goTo),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _bigNumber(formatAccuracy(_a.accuracyOf(Side.white)), _a.game.white)),
                    const Text('точность', style: TextStyle(color: AppColors.textMuted)),
                    Expanded(child: _bigNumber(formatAccuracy(_a.accuracyOf(Side.black)), _a.game.black)),
                  ],
                ),
                if (opening != null) ...[
                  const SizedBox(height: 12),
                  Text('${opening.eco} ${opening.name}', textAlign: TextAlign.center),
                ],
                const SizedBox(height: 12),
                for (final c in MoveCategory.values)
                  if (white[c]! + black[c]! > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(child: Text('${white[c]}', textAlign: TextAlign.center)),
                          CategoryBadge(c, size: 20),
                          SizedBox(
                            width: 120,
                            child: Text('  ${categoryNames[c]}', style: TextStyle(color: categoryColors[c])),
                          ),
                          Expanded(child: Text('${black[c]}', textAlign: TextAlign.center)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
        if (moments.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
            child: Text('Ключевые моменты', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          for (final m in moments)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                leading: CategoryBadge(m.category, size: 26),
                title: Text('${m.move.label} — ${categoryNames[m.category]}'),
                subtitle: m.playedBest || m.bestMoveSan == null ? null : Text('Лучше ${m.bestMoveSan}'),
                onTap: () => _goTo(_a.moves.indexOf(m) + 1),
              ),
            ),
        ],
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 12, 8, 0),
          child: Text(
            'Фигуры на доске можно двигать: движок оценит ваш вариант. Зелёная стрелка — ход сильнее сыгранного, синяя — лучшее продолжение.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ),
        if (widget.footer != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              widget.footer!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _bigNumber(String value, String label) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
        Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.textMuted)),
      ],
    );
  }

  Widget _adviceTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SegmentedButton<Side>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: Side.white, label: Text(_a.game.white, overflow: TextOverflow.ellipsis)),
            ButtonSegment(value: Side.black, label: Text(_a.game.black, overflow: TextOverflow.ellipsis)),
          ],
          selected: {_player},
          onSelectionChanged: (s) => _setPlayer(s.first),
        ),
        const SizedBox(height: 12),
        if (_advice.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Серьёзных ошибок не найдено. Так держать!',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ),
        for (final a in _advice)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: a.moveNumber == null
                  ? null
                  : () {
                      final ply = _plyOf(a.moveNumber!, _player);
                      if (ply != null) _goTo(ply);
                    },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(_adviceIcon(a.kind), color: AppColors.accent),
                    const SizedBox(width: 12),
                    Expanded(child: Text(a.text, style: const TextStyle(fontSize: 15, height: 1.35))),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  IconData _adviceIcon(AdviceKind kind) => switch (kind) {
    AdviceKind.missedMate => Icons.emoji_events_outlined,
    AdviceKind.blunder => Icons.warning_amber_rounded,
    AdviceKind.pattern => Icons.repeat,
    AdviceKind.phase => Icons.insights,
  };
}
