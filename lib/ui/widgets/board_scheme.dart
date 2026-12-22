import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

ChessboardColorScheme boardScheme(Color highlight) =>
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
