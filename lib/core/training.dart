import 'dart:math';

import 'package:dartchess/dartchess.dart';

import 'advice.dart';
import 'game_analyzer.dart';
import 'game_phase.dart';
import 'move_classifier.dart';
import 'notation.dart';
import 'puzzle.dart';

const int initialRating = 1200;
const int provisionalPuzzles = 20;
const int provisionalK = 40;
const int stableK = 20;
const int ratingWindow = 100;
const int minCandidates = 10;
const int historyLimit = 200;
const int minePuzzleLimit = 300;
const int gameSummaryLimit = 25;
const List<int> reviewIntervals = [1, 3, 7, 21];
const int weakThemeMinAttempts = 5;
const double weakThemeMaxSuccess = 0.7;
const int planReviews = 5;
const int planMine = 3;
const int planPerWeakTheme = 2;
const int planWeakThemes = 3;
const int planSize = 10;

const Set<MoveCategory> puzzleCategories = {MoveCategory.mistake, MoveCategory.miss, MoveCategory.blunder};

const Map<GamePhase, String> phaseThemes = {
  GamePhase.opening: 'opening',
  GamePhase.middlegame: 'middlegame',
  GamePhase.endgame: 'endgame',
};

int ratingDelta({required int player, required int puzzle, required bool solved, required int games}) {
  final k = games < provisionalPuzzles ? provisionalK : stableK;
  final expected = 1 / (1 + pow(10, (puzzle - player) / 400));
  return (k * ((solved ? 1 : 0) - expected)).round();
}

String gameId(GameAnalysis analysis) {
  final g = analysis.game;
  final text = [g.white, g.black, g.headers['Date'] ?? '', ...g.moves.map((m) => m.san)].join('|');
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16);
}

String _day(DateTime t) => '${t.year}-${t.month}-${t.day}';

DateTime _startOfDay(DateTime t) => DateTime(t.year, t.month, t.day);

class PuzzleRecord {
  PuzzleRecord({this.attempts = 0, this.solved = 0, this.lastOk = false, this.interval = 0, this.due});

  factory PuzzleRecord.fromJson(Map<String, Object?> j) => PuzzleRecord(
    attempts: j['a']! as int,
    solved: j['s']! as int,
    lastOk: j['ok']! as bool,
    interval: j['i']! as int,
    due: j['due'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['due']! as int),
  );

  int attempts;
  int solved;
  bool lastOk;
  int interval;
  DateTime? due;

  Map<String, Object?> toJson() => {
    'a': attempts,
    's': solved,
    'ok': lastOk,
    'i': interval,
    'due': due?.millisecondsSinceEpoch,
  };
}

class ThemeStat {
  ThemeStat({this.attempts = 0, this.solved = 0});

  factory ThemeStat.fromJson(Map<String, Object?> j) => ThemeStat(attempts: j['a']! as int, solved: j['s']! as int);

  int attempts;
  int solved;

  double get success => attempts == 0 ? 0 : solved / attempts;

  Map<String, Object?> toJson() => {'a': attempts, 's': solved};
}

class GameSummary {
  const GameSummary({
    required this.id,
    required this.title,
    required this.side,
    required this.phaseErrors,
    required this.missedMates,
    required this.blunders,
  });

  factory GameSummary.fromJson(Map<String, Object?> j) => GameSummary(
    id: j['id']! as String,
    title: j['title']! as String,
    side: Side.values.byName(j['side']! as String),
    phaseErrors: {
      for (final e in (j['phases']! as Map).entries) GamePhase.values.byName(e.key as String): e.value as int,
    },
    missedMates: j['mates']! as int,
    blunders: j['blunders']! as int,
  );

  final String id;
  final String title;
  final Side side;
  final Map<GamePhase, int> phaseErrors;
  final int missedMates;
  final int blunders;

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'side': side.name,
    'phases': {for (final e in phaseErrors.entries) e.key.name: e.value},
    'mates': missedMates,
    'blunders': blunders,
  };
}

class RatingChange {
  const RatingChange(this.before, this.after);

  final int before;
  final int after;

  int get delta => after - before;
}

class WeakSpot {
  const WeakSpot(this.theme, this.reason);

  final String theme;
  final String reason;
}

class TrainingState {
  TrainingState();

  factory TrainingState.fromJson(Map<String, Object?> j) {
    final s = TrainingState()
      ..rating = j['rating']! as int
      ..rated = j['rated']! as int
      ..streak = j['streak']! as int
      ..bestStreak = j['bestStreak']! as int
      ..history.addAll((j['history']! as List).cast<int>());
    for (final e in (j['records']! as Map).entries) {
      s.records[e.key as String] = PuzzleRecord.fromJson((e.value as Map).cast());
    }
    for (final e in (j['themes']! as Map).entries) {
      s.themes[e.key as String] = ThemeStat.fromJson((e.value as Map).cast());
    }
    for (final e in (j['daily']! as Map).entries) {
      s.daily[e.key as String] = e.value as int;
    }
    s.mine.addAll((j['mine']! as List).map((p) => Puzzle.fromJson((p as Map).cast())));
    s.games.addAll((j['games']! as List).map((g) => GameSummary.fromJson((g as Map).cast())));
    return s;
  }

  int rating = initialRating;
  int rated = 0;
  int streak = 0;
  int bestStreak = 0;
  final List<int> history = [];
  final Map<String, PuzzleRecord> records = {};
  final Map<String, ThemeStat> themes = {};
  final Map<String, int> daily = {};
  final List<Puzzle> mine = [];
  final List<GameSummary> games = [];

  int get attempts => records.values.fold(0, (s, r) => s + r.attempts);

  int get solvedCount => records.values.fold(0, (s, r) => s + r.solved);

  int solvedOn(DateTime day) => daily[_day(day)] ?? 0;

  Map<String, Object?> toJson() => {
    'rating': rating,
    'rated': rated,
    'streak': streak,
    'bestStreak': bestStreak,
    'history': history,
    'records': {for (final e in records.entries) e.key: e.value.toJson()},
    'themes': {for (final e in themes.entries) e.key: e.value.toJson()},
    'daily': daily,
    'mine': mine.map((p) => p.toJson()).toList(),
    'games': games.map((g) => g.toJson()).toList(),
  };

  RatingChange record(Puzzle puzzle, {required bool solved, required DateTime now}) {
    final before = rating;
    if (!puzzle.isMine) {
      rating += ratingDelta(player: rating, puzzle: puzzle.rating, solved: solved, games: rated);
      rated++;
      history.add(rating);
      if (history.length > historyLimit) history.removeAt(0);
    }
    streak = solved ? streak + 1 : 0;
    bestStreak = max(bestStreak, streak);
    for (final t in puzzle.themes) {
      if (t != mineTheme && !themeNames.containsKey(t)) continue;
      final stat = themes.putIfAbsent(t, ThemeStat.new);
      stat.attempts++;
      if (solved) stat.solved++;
    }
    final r = records.putIfAbsent(puzzle.id, PuzzleRecord.new);
    final reviewing = r.due != null || r.attempts > 0 && !r.lastOk;
    r.attempts++;
    r.lastOk = solved;
    if (solved) {
      r.solved++;
      if (reviewing) {
        final next = reviewIntervals.indexOf(r.interval) + 1;
        if (next >= reviewIntervals.length) {
          r.interval = 0;
          r.due = null;
        } else {
          r.interval = reviewIntervals[next];
          r.due = _startOfDay(now).add(Duration(days: r.interval));
        }
      }
      final key = _day(now);
      daily[key] = (daily[key] ?? 0) + 1;
    } else {
      r.interval = reviewIntervals.first;
      r.due = _startOfDay(now).add(Duration(days: r.interval));
    }
    return RatingChange(before, rating);
  }

  void addGame(GameAnalysis analysis, Side side) {
    final id = gameId(analysis);
    games.removeWhere((g) => g.id == id);
    mine.removeWhere((p) => p.id.startsWith('g$id:'));
    final g = analysis.game;
    final title = '${g.white} — ${g.black}';
    final moves = analysis.movesOf(side).toList();
    final advice = buildAdvice(analysis, side);
    games.add(
      GameSummary(
        id: id,
        title: title,
        side: side,
        phaseErrors: {
          for (final phase in GamePhase.values)
            phase: moves.where((m) => m.phase == phase && isError(m.category)).length,
        },
        missedMates: advice.where((a) => a.kind == AdviceKind.missedMate).length,
        blunders: moves.where((m) => m.category == MoveCategory.blunder).length,
      ),
    );
    if (games.length > gameSummaryLimit) games.removeAt(0);
    mine.addAll(puzzlesFromGame(analysis, side, id: id, title: title));
    while (mine.length > minePuzzleLimit) {
      mine.removeAt(0);
    }
  }

  List<WeakSpot> weakSpots() {
    final result = <WeakSpot>[];
    final weak = themes.entries
        .where((e) => e.key != mineTheme && e.value.attempts >= weakThemeMinAttempts && e.value.success < weakThemeMaxSuccess)
        .toList()
      ..sort((a, b) => a.value.success.compareTo(b.value.success));
    for (final e in weak) {
      result.add(WeakSpot(e.key, 'решено ${(e.value.success * 100).round()}% задач'));
    }
    if (games.isNotEmpty) {
      final phases = {for (final p in GamePhase.values) p: games.fold(0, (s, g) => s + (g.phaseErrors[p] ?? 0))};
      final worst = phases.entries.reduce((a, b) => b.value > a.value ? b : a);
      if (worst.value > 0) {
        result.add(WeakSpot(phaseThemes[worst.key]!, 'больше всего ошибок в партиях (${worst.value})'));
      }
      final mates = games.fold(0, (s, g) => s + g.missedMates);
      if (mates > 0) result.add(WeakSpot('mateIn2', 'пропущено матов в партиях: $mates'));
      final blunders = games.fold(0, (s, g) => s + g.blunders);
      if (blunders > 0) result.add(WeakSpot('hangingPiece', 'зевков в партиях: $blunders'));
    }
    final seen = <String>{};
    return result.where((w) => seen.add(w.theme)).toList();
  }

  List<Puzzle> due(List<Puzzle> bank, DateTime now) {
    final byId = {for (final p in [...bank, ...mine]) p.id: p};
    return [
      for (final e in records.entries)
        if (e.value.due != null && !e.value.due!.isAfter(now) && byId[e.key] != null) byId[e.key]!,
    ];
  }

  List<Puzzle> openMine() => [
    for (final p in mine.reversed)
      if (records[p.id]?.lastOk != true) p,
  ];

  Puzzle? next(List<Puzzle> bank, {String? theme, Set<String> exclude = const {}, Random? random}) {
    final rnd = random ?? Random();
    final pool = bank.where((p) => (theme == null || p.themes.contains(theme)) && !exclude.contains(p.id)).toList();
    if (pool.isEmpty) return null;
    final fresh = pool.where((p) => !records.containsKey(p.id)).toList();
    final source = fresh.isEmpty ? pool : fresh;
    for (var window = ratingWindow; ; window += ratingWindow) {
      final near = source.where((p) => (p.rating - rating).abs() <= window).toList();
      if (near.length >= minCandidates || near.length == source.length || window > 3000) {
        return (near.isEmpty ? source : near)[rnd.nextInt(near.isEmpty ? source.length : near.length)];
      }
    }
  }

  List<Puzzle> dailyPlan(List<Puzzle> bank, DateTime now, {Random? random}) {
    final plan = <Puzzle>[];
    final ids = <String>{};
    void add(Puzzle? p) {
      if (p != null && plan.length < planSize && ids.add(p.id)) plan.add(p);
    }

    due(bank, now).take(planReviews).forEach(add);
    openMine().take(planMine).forEach(add);
    for (final w in weakSpots().take(planWeakThemes)) {
      for (var i = 0; i < planPerWeakTheme; i++) {
        add(next(bank, theme: w.theme, exclude: ids, random: random));
      }
    }
    while (plan.length < planSize) {
      final p = next(bank, exclude: ids, random: random);
      if (p == null) break;
      add(p);
    }
    return plan;
  }
}

List<Puzzle> puzzlesFromGame(GameAnalysis analysis, Side side, {required String id, required String title}) {
  final result = <Puzzle>[];
  for (var i = 0; i < analysis.moves.length; i++) {
    final m = analysis.moves[i];
    final best = m.evalBefore.bestMove;
    if (m.side != side || !puzzleCategories.contains(m.category) || best == null || m.playedBest) continue;
    if (legalMoveFromUci(m.before, best) == null) continue;
    result.add(
      Puzzle(
        id: 'g$id:$i',
        fen: m.before.fen,
        lastMove: i == 0 ? null : uciOf(analysis.moves[i - 1].before, analysis.moves[i - 1].move.move),
        solution: [best],
        rating: 0,
        themes: [mineTheme, phaseThemes[m.phase]!],
        source: PuzzleSource.mine,
        title: '$title, ${m.move.label}',
      ),
    );
  }
  return result;
}
