import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/game_analyzer.dart';
import '../../core/move_classifier.dart';
import '../../core/win_probability.dart';

class EvalGraph extends StatelessWidget {
  const EvalGraph({
    super.key,
    required this.analysis,
    required this.ply,
    required this.onSelect,
    this.height = 80,
  });

  final GameAnalysis analysis;
  final int ply;
  final ValueChanged<int> onSelect;
  final double height;

  void _select(Offset local, double width) {
    final n = analysis.evals.length;
    if (n < 2) return;
    final i = (local.dx / width * (n - 1)).round().clamp(0, n - 1);
    onSelect(i);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => _select(d.localPosition, width),
          onHorizontalDragUpdate: (d) => _select(d.localPosition, width),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: CustomPaint(
              size: Size(width, height),
              painter: _GraphPainter(analysis: analysis, ply: ply),
            ),
          ),
        );
      },
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({required this.analysis, required this.ply});

  final GameAnalysis analysis;
  final int ply;

  @override
  void paint(Canvas canvas, Size size) {
    final evals = analysis.evals;
    final n = evals.length;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF3A3C44));
    if (n < 2) return;
    double x(int i) => size.width * i / (n - 1);
    double y(int i) => size.height * (1 - winPercent(evals[i].score) / 100);

    final area = Path()..moveTo(0, size.height);
    for (var i = 0; i < n; i++) {
      area.lineTo(x(i), y(i));
    }
    area
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = const Color(0xFFDADADA));

    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()
        ..color = const Color(0x66888888)
        ..strokeWidth = 1,
    );

    for (var i = 0; i < analysis.moves.length; i++) {
      final c = analysis.moves[i].category;
      if (!isError(c) && c != MoveCategory.brilliant && c != MoveCategory.great) continue;
      canvas.drawCircle(Offset(x(i + 1), y(i + 1)), 3.5, Paint()..color = categoryColors[c]!);
    }

    canvas.drawLine(
      Offset(x(ply), 0),
      Offset(x(ply), size.height),
      Paint()
        ..color = AppColors.accent
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_GraphPainter old) => old.ply != ply || old.analysis != analysis;
}
