import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/win_probability.dart';
import 'format.dart';

class EvalBar extends StatelessWidget {
  const EvalBar({
    super.key,
    required this.score,
    required this.orientation,
    required this.height,
    this.width = 18,
  });

  final Score score;
  final Side orientation;
  final double height;
  final double width;

  @override
  Widget build(BuildContext context) {
    final white = winPercent(score) / 100;
    final whiteOnBottom = orientation == Side.white;
    final whiteAhead = score.clampedCp >= 0;
    final label = formatScoreShort(score);
    final labelOnBottom = whiteAhead == whiteOnBottom;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          children: [
            Container(color: const Color(0xFF3A3C44)),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
              left: 0,
              right: 0,
              top: whiteOnBottom ? height * (1 - white) : 0,
              bottom: whiteOnBottom ? 0 : height * (1 - white),
              child: Container(color: const Color(0xFFECECEC)),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: labelOnBottom ? null : 4,
              bottom: labelOnBottom ? 4 : null,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: whiteAhead ? const Color(0xFF1E1F24) : const Color(0xFFECECEC),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
