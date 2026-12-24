import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/saved_game.dart';
import 'format.dart';

const Color winColor = Color(0xFF4CAF50);
const Color lossColor = Color(0xFFD9534F);
const Color drawColor = Color(0xFF8E9199);

const Map<TimeClass, IconData> timeClassIcons = {
  TimeClass.bullet: Icons.rocket_launch_outlined,
  TimeClass.blitz: Icons.bolt,
  TimeClass.rapid: Icons.timer_outlined,
  TimeClass.classical: Icons.hourglass_bottom,
  TimeClass.daily: Icons.wb_sunny_outlined,
  TimeClass.unknown: Icons.grid_on,
};

const Map<GameOutcome, (String, Color)> outcomeBadges = {
  GameOutcome.win: ('+', winColor),
  GameOutcome.loss: ('−', lossColor),
  GameOutcome.draw: ('=', drawColor),
  GameOutcome.unknown: ('?', drawColor),
};

String formatGameDate(GameMeta g) {
  final parts = g.date?.split('.');
  if (parts != null && parts.length == 3 && !parts.any((s) => int.tryParse(s) == null)) {
    return '${parts[2]}.${parts[1]}.${parts[0]}';
  }
  final d = g.savedAt;
  return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
}

class HistoryRow extends StatelessWidget {
  const HistoryRow({super.key, required this.game, required this.onTap, this.username});

  final GameMeta game;
  final VoidCallback onTap;
  final String? username;

  Side get _side => game.sideFor(username);

  @override
  Widget build(BuildContext context) {
    final (symbol, color) = outcomeBadges[game.outcomeOf(username)]!;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(timeClassIcons[game.timeClass], size: 22, color: AppColors.textMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _player(Side.white, game.white, game.whiteElo),
                  const SizedBox(height: 4),
                  _player(Side.black, game.black, game.blackElo),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _accuracy(game.whiteAccuracy, _side == Side.white),
                const SizedBox(height: 4),
                _accuracy(game.blackAccuracy, _side == Side.black),
              ],
            ),
            const SizedBox(width: 12),
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
              child: Text(
                symbol,
                key: const ValueKey('outcome'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18, height: 1),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 70,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${game.moves} ход.', style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(formatGameDate(game), style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _player(Side side, String name, String? elo) => Row(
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
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: _side == side ? FontWeight.w700 : FontWeight.w400),
        ),
      ),
      if (elo != null) Text(' ($elo)', style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
    ],
  );

  Widget _accuracy(double? value, bool mine) => Text(
    formatAccuracy(value),
    style: TextStyle(
      fontWeight: mine ? FontWeight.w700 : FontWeight.w400,
      color: mine ? AppColors.text : AppColors.textMuted,
    ),
  );
}
