import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/game_analyzer.dart';
import 'category_badge.dart';

const double _rowHeight = 40;
const double _vPadding = 8;

class MoveList extends StatefulWidget {
  const MoveList({
    super.key,
    required this.analysis,
    required this.ply,
    required this.onSelect,
  });

  final GameAnalysis analysis;
  final int ply;
  final ValueChanged<int> onSelect;

  @override
  State<MoveList> createState() => _MoveListState();
}

class _MoveListState extends State<MoveList> {
  final _scroll = ScrollController();
  late List<(int, int?, int?)> _rows = _buildRows();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow(animate: false));
  }

  @override
  void didUpdateWidget(MoveList old) {
    super.didUpdateWidget(old);
    if (old.analysis != widget.analysis) _rows = _buildRows();
    if (old.ply != widget.ply) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow(animate: true));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<(int, int?, int?)> _buildRows() {
    final rows = <(int, int?, int?)>[];
    final moves = widget.analysis.moves;
    for (var i = 0; i < moves.length; i++) {
      final m = moves[i].move;
      if (m.side == Side.white) {
        rows.add((m.moveNumber, i, null));
      } else if (rows.isNotEmpty && rows.last.$1 == m.moveNumber && rows.last.$3 == null) {
        rows[rows.length - 1] = (m.moveNumber, rows.last.$2, i);
      } else {
        rows.add((m.moveNumber, null, i));
      }
    }
    return rows;
  }

  int _rowOf(int moveIndex) {
    for (var r = 0; r < _rows.length; r++) {
      final (_, w, b) = _rows[r];
      if (w == moveIndex || b == moveIndex) return r;
    }
    return 0;
  }

  void _follow({required bool animate}) {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final row = widget.ply == 0 ? 0 : _rowOf(widget.ply - 1);
    final center = _vPadding + row * _rowHeight + _rowHeight / 2;
    final target = min(max(center - position.viewportDimension / 2, 0.0), position.maxScrollExtent);
    if ((target - position.pixels).abs() < 1) return;
    if (animate) {
      _scroll.animateTo(target, duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
    } else {
      _scroll.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: _vPadding),
      itemExtent: _rowHeight,
      itemCount: _rows.length,
      itemBuilder: (context, r) {
        final (number, w, b) = _rows[r];
        return Row(
          children: [
            SizedBox(
              width: 36,
              child: Text('$number.', style: const TextStyle(color: AppColors.textMuted)),
            ),
            Expanded(child: _cell(w)),
            const SizedBox(width: 4),
            Expanded(child: _cell(b)),
          ],
        );
      },
    );
  }

  Widget _cell(int? index) {
    if (index == null) return const SizedBox.shrink();
    final m = widget.analysis.moves[index];
    final selected = widget.ply == index + 1;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => widget.onSelect(index + 1),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent.withValues(alpha: 0.35) : null,
          border: selected ? Border.all(color: AppColors.accent, width: 1.5) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            CategoryBadge(m.category, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                m.move.san,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: selected ? FontWeight.w800 : FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
