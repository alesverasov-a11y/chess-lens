import 'dart:math';

import 'package:dartchess/dartchess.dart';

const int cpLimit = 1000;
const double _winK = 0.00368208;

class Score {
  const Score.cp(int this.cp) : mate = null;
  const Score.mate(int this.mate) : cp = null;

  final int? cp;
  final int? mate;

  bool get isMate => mate != null;

  Score negate() {
    final m = mate;
    return m != null ? Score.mate(-m) : Score.cp(-cp!);
  }

  Score forSide(Side side) => side == Side.white ? this : negate();

  int get clampedCp {
    final m = mate;
    if (m != null) return m > 0 ? cpLimit : -cpLimit;
    return cp!.clamp(-cpLimit, cpLimit);
  }

  @override
  bool operator ==(Object other) =>
      other is Score && other.cp == cp && other.mate == mate;

  @override
  int get hashCode => Object.hash(cp, mate);

  @override
  String toString() => mate != null ? 'M$mate' : 'cp$cp';
}

double winPercentFromCp(int cp, {double scale = 1}) {
  final c = cp.clamp(-cpLimit, cpLimit);
  return 50 + 50 * (2 / (1 + exp(-_winK * scale * c)) - 1);
}

double winPercent(Score score) => winPercentFromCp(score.clampedCp);

double winPercentFor(Score score, Side side) => winPercent(score.forSide(side));
