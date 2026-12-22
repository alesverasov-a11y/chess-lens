import 'dart:io';
import 'dart:math';

const minRating = 600;
const maxRating = 2600;
const bucketSize = 100;
const perBucket = 250;
const minPopularity = 85;
const minPlays = 1000;
const maxRatingDeviation = 80;
const minPerTheme = 150;
const themesToFill = [
  'mateIn1', 'mateIn2', 'mateIn3', 'fork', 'pin', 'skewer', 'discoveredAttack', 'doubleCheck',
  'hangingPiece', 'sacrifice', 'deflection', 'attraction', 'backRankMate', 'trappedPiece',
  'defensiveMove', 'quietMove', 'promotion', 'advancedPawn', 'kingsideAttack', 'intermezzo',
  'zugzwang', 'capturingDefender', 'opening', 'rookEndgame', 'pawnEndgame',
];

void main(List<String> args) {
  final input = args.isNotEmpty ? args[0] : 'calibration/puzzles/part.csv';
  final output = args.length > 1 ? args[1] : 'assets/puzzles/puzzles.tsv';
  final buckets = <int, List<List<String>>>{};
  final lines = File(input).readAsLinesSync();
  for (final line in lines.skip(1)) {
    final f = line.split(',');
    if (f.length < 8) continue;
    final rating = int.tryParse(f[3]);
    final deviation = int.tryParse(f[4]);
    final popularity = int.tryParse(f[5]);
    final plays = int.tryParse(f[6]);
    if (rating == null || deviation == null || popularity == null || plays == null) continue;
    if (rating < minRating || rating >= maxRating) continue;
    if (deviation > maxRatingDeviation || popularity < minPopularity || plays < minPlays) continue;
    buckets.putIfAbsent(rating ~/ bucketSize, () => []).add([f[0], f[1], f[2], f[3], f[7]]);
  }
  final random = Random(7);
  final picked = <List<String>>[];
  for (final key in buckets.keys.toList()..sort()) {
    final list = buckets[key]!..shuffle(random);
    picked.addAll(list.take(perBucket));
  }
  final ids = picked.map((p) => p[0]).toSet();
  final pool = buckets.values.expand((l) => l).where((p) => !ids.contains(p[0])).toList()..shuffle(random);
  for (final theme in themesToFill) {
    var have = picked.where((p) => p[4].split(' ').contains(theme)).length;
    for (final p in pool) {
      if (have >= minPerTheme) break;
      if (ids.contains(p[0]) || !p[4].split(' ').contains(theme)) continue;
      picked.add(p);
      ids.add(p[0]);
      have++;
    }
  }
  picked.sort((a, b) => int.parse(a[3]).compareTo(int.parse(b[3])));
  File(output)
    ..createSync(recursive: true)
    ..writeAsStringSync('${picked.map((p) => p.join('\t')).join('\n')}\n');
  final themes = <String, int>{};
  for (final p in picked) {
    for (final t in p[4].split(' ')) {
      themes[t] = (themes[t] ?? 0) + 1;
    }
  }
  final top = themes.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  stdout.writeln('${picked.length} puzzles from ${lines.length - 1}');
  stdout.writeln(top.map((e) => '${e.key}:${e.value}').join(' '));
}
