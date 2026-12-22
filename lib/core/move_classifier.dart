import 'dart:math';

import 'package:dartchess/dartchess.dart';

import 'win_probability.dart';

enum MoveCategory {
  brilliant,
  great,
  best,
  excellent,
  good,
  book,
  inaccuracy,
  mistake,
  miss,
  blunder,
  forced,
}

const double goodThreshold = 2;
const double inaccuracyThreshold = 5;
const double mistakeThreshold = 10;
const double blunderThreshold = 35;

const double greatMinGap = 10;
const double greatMaxWinBefore = 80;
const double brilliantMaxWinBefore = 90;
const double brilliantMinWinAfter = 45;
const double missMinOpportunity = 10;

class MoveContext {
  const MoveContext({
    required this.loss,
    this.isBest = false,
    this.isForced = false,
    this.isBook = false,
    this.winBefore = 50,
    this.winAfter = 50,
    this.winPrev,
    this.secondGap,
    this.isSacrifice = false,
    this.isRecapture = false,
    this.missedMate = false,
  });

  final double loss;
  final bool isBest;
  final bool isForced;
  final bool isBook;
  final double winBefore;
  final double winAfter;
  final double? winPrev;
  final double? secondGap;
  final bool isSacrifice;
  final bool isRecapture;
  final bool missedMate;
}

double moveLoss({
  required Score before,
  required Score after,
  required Side mover,
}) {
  final loss = winPercentFor(before, mover) - winPercentFor(after, mover);
  return max(0, loss);
}

MoveCategory classifyByLoss(double loss, {bool isBest = false}) {
  if (isBest) return MoveCategory.best;
  if (loss < goodThreshold) return MoveCategory.excellent;
  if (loss < inaccuracyThreshold) return MoveCategory.good;
  if (loss < mistakeThreshold) return MoveCategory.inaccuracy;
  if (loss < blunderThreshold) return MoveCategory.mistake;
  return MoveCategory.blunder;
}

bool _isMiss(MoveContext c) {
  if (c.loss < mistakeThreshold) return false;
  if (c.missedMate && c.winAfter >= 50) return true;
  final prev = c.winPrev;
  if (prev == null) return false;
  return c.winBefore - prev >= missMinOpportunity &&
      c.winAfter >= prev - inaccuracyThreshold;
}

MoveCategory classifyMove(MoveContext c) {
  if (c.isForced) return MoveCategory.forced;
  if (c.isBook) return MoveCategory.book;
  final base = classifyByLoss(c.loss, isBest: c.isBest);
  final nearBest = base == MoveCategory.best || base == MoveCategory.excellent;
  if (nearBest &&
      c.isSacrifice &&
      c.winBefore <= brilliantMaxWinBefore &&
      c.winAfter >= brilliantMinWinAfter) {
    return MoveCategory.brilliant;
  }
  final gap = c.secondGap;
  if (c.isBest &&
      gap != null &&
      gap >= greatMinGap &&
      c.winBefore < greatMaxWinBefore &&
      !c.isRecapture) {
    return MoveCategory.great;
  }
  if (_isMiss(c)) return MoveCategory.miss;
  return base;
}

bool isError(MoveCategory c) =>
    c == MoveCategory.mistake || c == MoveCategory.miss || c == MoveCategory.blunder;

const double accuracyDecay = 0.05;
const double accuracyCurveScale = 1.4;

double moveAccuracy(double loss) =>
    (103.1668 * exp(-accuracyDecay * loss) - 3.1669).clamp(0, 100).toDouble();

double accuracyWinPercent(Score score, Side side) =>
    winPercentFromCp(score.forSide(side).clampedCp, scale: accuracyCurveScale);

const int volatilityMinWindow = 2;
const int volatilityMaxWindow = 8;
const double volatilityMinWeight = 0.5;
const double volatilityMaxWeight = 12;

List<double> volatilityWeights(List<double> wins) {
  final moves = wins.length - 1;
  if (moves <= 0) return const [];
  final window = (wins.length / 10).round().clamp(volatilityMinWindow, volatilityMaxWindow);
  return [
    for (var i = 0; i < moves; i++)
      _stdev(wins.sublist(max(0, min(max(window, i + 2), wins.length) - window), min(max(window, i + 2), wins.length)))
          .clamp(volatilityMinWeight, volatilityMaxWeight)
          .toDouble(),
  ];
}

double _stdev(List<double> xs) {
  final mean = xs.reduce((a, b) => a + b) / xs.length;
  final variance = xs.fold<double>(0, (s, x) => s + (x - mean) * (x - mean)) / xs.length;
  return sqrt(variance);
}

double? playerAccuracy(List<double> losses, {List<double>? weights}) {
  if (losses.isEmpty) return null;
  final accs = [for (final l in losses) moveAccuracy(l)];
  final w = weights ?? List.filled(accs.length, 1.0);
  var weighted = 0.0;
  var total = 0.0;
  for (var i = 0; i < accs.length; i++) {
    weighted += accs[i] * w[i];
    total += w[i];
  }
  return weighted / total;
}
