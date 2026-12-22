import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/move_classifier.dart';

class CategoryBadge extends StatelessWidget {
  const CategoryBadge(this.category, {super.key, this.size = 22});

  final MoveCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: categoryColors[category],
        shape: BoxShape.circle,
      ),
      child: Text(
        categorySymbols[category]!,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.5,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}
