import '../../core/win_probability.dart';

String formatScore(Score s) {
  final m = s.mate;
  if (m != null) return m > 0 ? 'M$m' : '-M${-m}';
  final v = s.cp! / 100;
  if (v == 0) return '0.00';
  return v > 0 ? '+${v.toStringAsFixed(2)}' : v.toStringAsFixed(2);
}

String formatScoreShort(Score s) {
  final m = s.mate;
  if (m != null) return 'M${m.abs()}';
  return (s.cp!.abs() / 100).toStringAsFixed(1);
}

String formatAccuracy(double? a) => a == null ? '—' : a.toStringAsFixed(1);
