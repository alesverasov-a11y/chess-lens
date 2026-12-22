import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:chess_lens/core/game_analyzer.dart';
import 'package:chess_lens/core/move_classifier.dart';
import 'package:chess_lens/core/opening_book.dart';
import 'package:chess_lens/core/pgn_loader.dart';
import 'package:chess_lens/core/tactics.dart';
import 'package:chess_lens/core/win_probability.dart';
import 'package:chess_lens/engine/engine_service.dart';
import 'package:dartchess/dartchess.dart' hide File;

const String _remoteDir = '/data/local/tmp/chess_lens_calib';

class AdbEngine implements EngineService {
  AdbEngine(this.cache);

  final Map<String, Map<String, Object?>> cache;
  Process? _process;
  final List<String> _lines = [];
  Completer<void>? _waiter;
  bool Function(String line)? _until;

  @override
  String get id => 'adb';

  Future<Process> _start() async {
    final existing = _process;
    if (existing != null) return existing;
    final local = Platform.environment['SF_EXE'];
    final p = local != null ? await Process.start(local, const []) : await Process.start('adb', ['shell', 'cd $_remoteDir && ./sf']);
    _process = p;
    p.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      _lines.add(line);
      final until = _until;
      if (until != null && until(line)) {
        _until = null;
        _waiter?.complete();
      }
    });
    p.stderr.drain<void>();
    _send('uci');
    await _wait((l) => l == 'uciok');
    _send('setoption name EvalFile value ${local != null ? File('assets/nnue/nn-1a298aa575a0.nnue').absolute.path : '$_remoteDir/nn.nnue'}');
    _send('setoption name Threads value ${local != null ? 10 : 6}');
    _send('setoption name Hash value 128');
    _send('setoption name MultiPV value $engineMultiPv');
    _send('ucinewgame');
    _send('isready');
    await _wait((l) => l == 'readyok');
    return p;
  }

  void _send(String command) => _process!.stdin.writeln(command);

  Future<void> _wait(bool Function(String line) until) {
    final c = Completer<void>();
    _waiter = c;
    _until = until;
    return c.future.timeout(const Duration(seconds: 60));
  }

  @override
  Future<void> init() async {}

  @override
  Future<EngineEval> evaluate(String fen, {required int movetimeMs, int? depth, List<String>? searchMoves}) async {
    final key = '$fen|$depth|$movetimeMs|${searchMoves?.join(',') ?? ''}';
    final cached = cache[key];
    if (cached != null) return _fromJson(cached);
    await _start();
    _lines.clear();
    _send('position fen $fen');
    final limits = depth == null ? 'movetime $movetimeMs' : 'depth $depth movetime $movetimeMs';
    final moves = searchMoves == null || searchMoves.isEmpty ? '' : ' searchmoves ${searchMoves.join(' ')}';
    _send('go $limits$moves');
    await _wait((l) => l.startsWith('bestmove'));
    final eval = EngineEval.parseUciOutput(List.of(_lines))!;
    cache[key] = _toJson(eval);
    return eval;
  }

  @override
  Future<void> dispose() async {
    _process?.stdin.writeln('quit');
    await _process?.exitCode.timeout(const Duration(seconds: 5), onTimeout: () => 0);
  }
}

Map<String, Object?> _toJson(EngineEval e) => {'cp': e.cp, 'mate': e.mate, 'best': e.bestMove, 'pv': e.pv};

EngineEval _fromJson(Map<String, Object?> j) => EngineEval(
  cp: j['cp'] as int?,
  mate: j['mate'] as int?,
  bestMove: j['best'] as String?,
  pv: [for (final m in (j['pv'] as List? ?? const [])) m as String],
);

double _win(int cp, double k, int limit) {
  final c = cp.clamp(-limit, limit);
  return 50 + 50 * (2 / (1 + exp(-k * c)) - 1);
}

int _cpFor(PositionEval e, Side side, int limit) {
  final s = e.score.forSide(side);
  final m = s.mate;
  if (m != null) return m > 0 ? limit : -limit;
  return s.cp!;
}

const _keep = {MoveCategory.book, MoveCategory.forced, MoveCategory.great, MoveCategory.brilliant};

double _stdev(List<double> xs) {
  final mean = xs.reduce((a, b) => a + b) / xs.length;
  return sqrt(xs.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) / xs.length);
}

double _harmonic(List<double> xs) => xs.length / xs.map((x) => 1 / max(x, 1)).reduce((a, b) => a + b);

double _alpha = 0.75;
double _decay = 0.04354;

class _Cfg {
  _Cfg(this.slope, this.t, this.bestEps);
  final double slope;
  final List<double> t;
  final double bestEps;
  @override
  String toString() => 'slope $slope thresholds ${t.join('/')} bestEps $bestEps';
}

(double, double, double) _score(_Cfg cfg, List<GameAnalysis> analyses, List targets, {StringBuffer? report}) {
  final k = 0.00368208 * cfg.slope;
  var accErr = 0.0;
  var hits = 0;
  var total = 0;
  var errHits = 0;
  var errTotal = 0;
  for (var g = 0; g < analyses.length; g++) {
    final a = analyses[g];
    final target = targets[g] as Map;
    final wins = [for (final e in a.evals) _win(_cpFor(e, Side.white, 1000), k, 1000)];
    final window = (wins.length / 10).round().clamp(2, 8);
    final weights = <double>[];
    for (var i = 0; i < a.moves.length; i++) {
      final end = max(window, i + 2).clamp(0, wins.length);
      weights.add(_stdev(wins.sublist(end - window, end)).clamp(0.5, 12).toDouble());
    }
    for (final side in Side.values) {
      final key = side == Side.white ? 'white' : 'black';
      final counts = <String, int>{};
      final accs = <double>[];
      final ws = <double>[];
      for (var i = 0; i < a.moves.length; i++) {
        final m = a.moves[i];
        if (m.side != side) continue;
        final wb = _win(_cpFor(m.evalBefore, side, 1000), k, 1000);
        final wa = _win(_cpFor(m.evalAfter, side, 1000), k, 1000);
        final loss = max(0.0, wb - wa);
        final MoveCategory c;
        if (_keep.contains(m.category)) {
          c = m.category;
        } else if (m.category == MoveCategory.best || loss <= cfg.bestEps) {
          c = MoveCategory.best;
        } else if (m.category == MoveCategory.miss && loss >= cfg.t[2]) {
          c = MoveCategory.miss;
        } else if (loss < cfg.t[0]) {
          c = MoveCategory.excellent;
        } else if (loss < cfg.t[1]) {
          c = MoveCategory.good;
        } else if (loss < cfg.t[2]) {
          c = MoveCategory.inaccuracy;
        } else if (loss < cfg.t[3]) {
          c = MoveCategory.mistake;
        } else {
          c = MoveCategory.blunder;
        }
        counts.update(_label(c), (v) => v + 1, ifAbsent: () => 1);
        accs.add((103.1668 * exp(-_decay * loss) - 3.1669).clamp(0, 100).toDouble());
        ws.add(weights[i]);
      }
      var wsum = 0.0;
      for (var j = 0; j < accs.length; j++) {
        wsum += accs[j] * ws[j];
      }
      final acc = _alpha * wsum / ws.reduce((x, y) => x + y) + (1 - _alpha) * _harmonic(accs);
      final tAcc = ((target['accuracy'] as Map)[key] as num).toDouble();
      accErr += (acc - tAcc).abs();
      final t = Map<String, num>.from((target['counts'] as Map)[key] as Map);
      for (final e in t.entries) {
        final o = counts[e.key] ?? 0;
        hits += min(o, e.value.toInt());
        total += max(o, e.value.toInt());
        if (const {'inaccuracy', 'mistake', 'blunder', 'miss'}.contains(e.key)) {
          errHits += min(o, e.value.toInt());
          errTotal += max(o, e.value.toInt());
        }
      }
      report?.writeln('${target['name']} $key acc ${acc.toStringAsFixed(1)}/$tAcc  '
          '${[for (final e in t.entries) '${e.key} ${counts[e.key] ?? 0}/${e.value}'].join('  ')}');
    }
  }
  return (accErr / (analyses.length * 2), total == 0 ? 0 : 100 * hits / total, 100 * errHits / max(errTotal, 1));
}

void _fit(List<GameAnalysis> analyses, List targets) {
  if (Platform.environment['ALPHA'] != null) {
    for (final slope in [0.75, 1.0, 1.25]) {
      for (final a in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        _alpha = a;
        final (mae, _, _) = _score(_Cfg(slope, [2, 5, 10, 35], 0), analyses, targets);
        stdout.writeln('slope $slope alpha $a accMAE ${mae.toStringAsFixed(2)}');
      }
    }
    return;
  }
  final results = <(double, double, double, _Cfg)>[];
  for (final slope in [0.5, 0.75, 1.0, 1.25]) {
    for (final t0 in [1.0, 2.0, 3.0]) {
      for (final t1 in [4.0, 5.0, 6.0, 7.0]) {
        for (final t2 in [8.0, 10.0, 12.0, 14.0]) {
          for (final t3 in [15.0, 20.0, 25.0, 30.0, 40.0]) {
            for (final bestEps in [0.0, 0.5]) {
              final cfg = _Cfg(slope, [t0, t1, t2, t3], bestEps);
              final (mae, overlap, errs) = _score(cfg, analyses, targets);
              results.add((mae, overlap, errs, cfg));
            }
          }
        }
      }
    }
  }
  void show(String title, int Function((double, double, double, _Cfg), (double, double, double, _Cfg)) cmp) {
    stdout.writeln(title);
    for (final r in (List.of(results)..sort(cmp)).take(10)) {
      stdout.writeln('  accMAE ${r.$1.toStringAsFixed(2)}  overlap ${r.$2.toStringAsFixed(1)}%  errors ${r.$3.toStringAsFixed(1)}%  ${r.$4}');
    }
  }
  show('by categories', (a, b) => b.$2.compareTo(a.$2));
  show('by error categories', (a, b) => b.$3.compareTo(a.$3));
  show('combined', (a, b) => (a.$1 - a.$2 / 5).compareTo(b.$1 - b.$2 / 5));
  final current = _Cfg(1.0, [2, 5, 10, 20], 0);
  final (mae, overlap, errs) = _score(current, analyses, targets);
  stdout.writeln('current: accMAE ${mae.toStringAsFixed(2)}  overlap ${overlap.toStringAsFixed(1)}%  errors ${errs.toStringAsFixed(1)}%');
  final arg = Platform.environment['CFG'];
  if (arg != null) {
    final p = arg.split(',').map(double.parse).toList();
    final report = StringBuffer();
    _score(_Cfg(p[0], p.sublist(1, 5), p[5]), analyses, targets, report: report);
    stdout.write(report);
  }
}

void _fitSpecial(List<GameAnalysis> analyses, List targets) {
  final feats = <List<List<Map<String, Object>>>>[];
  for (final a in analyses) {
    final perSide = [<Map<String, Object>>[], <Map<String, Object>>[]];
    for (var i = 0; i < a.moves.length; i++) {
      final m = a.moves[i];
      if (m.category == MoveCategory.book || m.category == MoveCategory.forced) continue;
      final side = m.side;
      final best = m.evalBefore.bestMove;
      final isBest = best != null && isSameMove(m.before, m.move.move, best);
      final wb = winPercentFor(m.evalBefore.score, side);
      final wa = winPercentFor(m.evalAfter.score, side);
      final second = m.evalBefore.secondScore;
      perSide[side == Side.white ? 0 : 1].add({
        'best': isBest,
        'loss': m.loss,
        'wb': wb,
        'wa': wa,
        'gap': second == null ? -1.0 : wb - winPercentFor(second, side),
        'hangAfter': maxEnPriseValue(m.after.board, side),
        'hangBefore': maxEnPriseValue(m.before.board, side),
        'captured': capturedValue(m.before, m.move.move),
        'recapture': m.category != MoveCategory.great && isBest && second == null,
      });
    }
    feats.add(perSide);
  }
  int cnt(Map t, String side, String key) => (((t['counts'] as Map)[side] as Map)[key] as num?)?.toInt() ?? -1;

  final bResults = <(int, int, String)>[];
  for (final requireBest in [false, true]) {
    for (final requireNew in [false, true]) {
      for (final minAfter in [45.0, 50.0, 60.0]) {
        for (final maxBefore in [90.0, 80.0, 70.0]) {
          var diff = 0;
          var ours = 0;
          for (var g = 0; g < analyses.length; g++) {
            for (var s = 0; s < 2; s++) {
              final t = cnt(targets[g] as Map, s == 0 ? 'white' : 'black', 'brilliant');
              if (t < 0) continue;
              final n = feats[g][s].where((f) {
                final hangA = f['hangAfter'] as int;
                if (hangA < sacrificeMinValue || hangA - (f['captured'] as int) < sacrificeMinNet) return false;
                if (requireNew && hangA <= (f['hangBefore'] as int)) return false;
                final near = (f['best'] as bool) || (!requireBest && (f['loss'] as double) < goodThreshold);
                return near && (f['wb'] as double) <= maxBefore && (f['wa'] as double) >= minAfter;
              }).length;
              diff += (n - t).abs();
              ours += n;
            }
          }
          bResults.add((diff, ours, 'requireBest $requireBest requireNew $requireNew minAfter $minAfter maxBefore $maxBefore'));
        }
      }
    }
  }
  bResults.sort((a, b) => a.$1.compareTo(b.$1));
  stdout.writeln('brilliant (diff, ours):');
  for (final r in bResults.take(8)) {
    stdout.writeln('  ${r.$1} ${r.$2}  ${r.$3}');
  }

  final gResults = <(int, int, String)>[];
  for (final gap in [10.0, 12.0, 15.0, 20.0, 25.0]) {
    for (final maxBefore in [90.0, 80.0, 70.0]) {
      for (final minBefore in [0.0, 20.0, 35.0]) {
        var diff = 0;
        var ours = 0;
        for (var g = 0; g < analyses.length; g++) {
          for (var s = 0; s < 2; s++) {
            final t = cnt(targets[g] as Map, s == 0 ? 'white' : 'black', 'great');
            if (t < 0) continue;
            final n = feats[g][s].where((f) {
              final wb = f['wb'] as double;
              return (f['best'] as bool) && (f['gap'] as double) >= gap && wb < maxBefore && wb >= minBefore;
            }).length;
            diff += (n - t).abs();
            ours += n;
          }
        }
        gResults.add((diff, ours, 'gap $gap maxBefore $maxBefore minBefore $minBefore'));
      }
    }
  }
  gResults.sort((a, b) => a.$1.compareTo(b.$1));
  stdout.writeln('great (diff, ours):');
  for (final r in gResults.take(8)) {
    stdout.writeln('  ${r.$1} ${r.$2}  ${r.$3}');
  }
  var tb = 0;
  var tg = 0;
  for (final t in targets) {
    for (final s in ['white', 'black']) {
      tb += max(0, cnt(t as Map, s, 'brilliant'));
      tg += max(0, cnt(t, s, 'great'));
    }
  }
  stdout.writeln('chess.com totals: brilliant $tb great $tg');
  final cur = gResults.firstWhere((r) => r.$3 == 'gap 10.0 maxBefore 90.0 minBefore 0.0');
  final curB = bResults.firstWhere((r) => r.$3 == 'requireBest false requireNew false minAfter 45.0 maxBefore 90.0');
  stdout.writeln('current: brilliant ${curB.$1} ${curB.$2}  great ${cur.$1} ${cur.$2}');
}

Future<void> _fitSlope(EngineService engine, OpeningBook book) async {
  Future<(List<GameAnalysis>, List)> load(String prefix) async {
    final games = _splitPgn(File('calibration/${prefix}games.pgn').readAsStringSync());
    final targets = (jsonDecode(File('calibration/${prefix}targets.json').readAsStringSync()) as Map)['games'] as List;
    return ([for (final pgn in games) await analyzeGame(loadPgn(pgn), engine, book: book)], targets);
  }
  final (shots, shotTargets) = await load('');
  final (api, apiTargets) = await load('api_');
  if (Platform.environment['DECAY'] != null) {
    for (final dc in [0.04354, 0.05, 0.055, 0.06, 0.065, 0.07, 0.08]) {
      for (final a in [0.5, 0.75, 1.0]) {
        _decay = dc;
        _alpha = a;
        final cfg = _Cfg(1.0, [1, 5, 12, 40], 0);
        final (m1, _, _) = _score(cfg, shots, shotTargets);
        final (m2, _, _) = _score(cfg, api, apiTargets);
        stdout.writeln('decay $dc alpha $a apiMAE ${m2.toStringAsFixed(2)} shotsMAE ${m1.toStringAsFixed(2)}');
      }
    }
    return;
  }
  final results = <(double, double, double, double, _Cfg)>[];
  for (final slope in [1.0, 1.1, 1.2, 1.3, 1.5]) {
    for (final t0 in [1.0, 2.0]) {
      for (final t1 in [4.0, 5.0, 6.0]) {
        for (final t2 in [8.0, 10.0, 12.0]) {
          for (final t3 in [25.0, 30.0, 35.0, 40.0, 50.0]) {
            final cfg = _Cfg(slope, [t0, t1, t2, t3], 0);
            final (mae, overlap, errs) = _score(cfg, shots, shotTargets);
            final (apiMae, _, _) = _score(cfg, api, apiTargets);
            results.add((apiMae, mae, overlap, errs, cfg));
          }
        }
      }
    }
  }
  String fmt((double, double, double, double, _Cfg) r) =>
      'apiMAE ${r.$1.toStringAsFixed(2)}  shotsMAE ${r.$2.toStringAsFixed(2)}  overlap ${r.$3.toStringAsFixed(1)}%  errors ${r.$4.toStringAsFixed(1)}%  ${r.$5}';
  results.sort((a, b) => (a.$1 + a.$2 - a.$3 / 5).compareTo(b.$1 + b.$2 - b.$3 / 5));
  for (final r in results.take(12)) {
    stdout.writeln(fmt(r));
  }
  stdout.writeln('current: ${fmt(results.firstWhere((r) => r.$5.toString() == 'slope 1.0 thresholds 2.0/5.0/10.0/35.0 bestEps 0.0'))}');
}
double _gameRating(GameAnalysis a) {
  final w = int.tryParse(a.game.headers['WhiteElo'] ?? '');
  final b = int.tryParse(a.game.headers['BlackElo'] ?? '');
  if (w == null || b == null) return 1000;
  return (w + b) / 2;
}

double _accuracyFor(GameAnalysis a, Side side, double slope, double decay, double alpha) {
  final k = 0.00368208 * slope;
  final wins = [for (final e in a.evals) _win(_cpFor(e, Side.white, 1000), k, 1000)];
  final window = (wins.length / 10).round().clamp(2, 8);
  final accs = <double>[];
  final ws = <double>[];
  for (var i = 0; i < a.moves.length; i++) {
    final m = a.moves[i];
    if (m.side != side) continue;
    final end = max(window, i + 2).clamp(0, wins.length);
    ws.add(_stdev(wins.sublist(end - window, end)).clamp(0.5, 12).toDouble());
    final wb = _win(_cpFor(m.evalBefore, side, 1000), k, 1000);
    final wa = _win(_cpFor(m.evalAfter, side, 1000), k, 1000);
    accs.add((103.1668 * exp(-decay * max(0.0, wb - wa)) - 3.1669).clamp(0, 100).toDouble());
  }
  var wsum = 0.0;
  for (var j = 0; j < accs.length; j++) {
    wsum += accs[j] * ws[j];
  }
  return alpha * wsum / ws.reduce((x, y) => x + y) + (1 - alpha) * _harmonic(accs);
}

Future<void> _fitRating(EngineService engine, OpeningBook book) async {
  final sets = <String, List<(GameAnalysis, Map)>>{};
  for (final prefix in ['', 'api_', 'rating_']) {
    final games = _splitPgn(File('calibration/${prefix}games.pgn').readAsStringSync());
    final targets = (jsonDecode(File('calibration/${prefix}targets.json').readAsStringSync()) as Map)['games'] as List;
    sets[prefix.isEmpty ? 'shots' : prefix] = [
      for (var g = 0; g < games.length; g++) (await analyzeGame(loadPgn(games[g]), engine, book: book), targets[g] as Map),
    ];
  }
  (double, double, String) eval(double Function(double rating) slopeOf, double decay, double alpha, String label,
      {bool print = false}) {
    final maes = <String, double>{};
    final buckets = <int, List<double>>{};
    for (final e in sets.entries) {
      var err = 0.0;
      var n = 0;
      for (final (a, t) in e.value) {
        final r = _gameRating(a);
        for (final side in Side.values) {
          final key = side == Side.white ? 'white' : 'black';
          final target = ((t['accuracy'] as Map)[key] as num).toDouble();
          final d = _accuracyFor(a, side, slopeOf(r), decay, alpha) - target;
          err += d.abs();
          n++;
          if (e.key == 'rating_') buckets.putIfAbsent(((r + 200) ~/ 400) * 400, () => []).add(d);
        }
      }
      maes[e.key] = err / n;
    }
    if (print) {
      stdout.writeln('  $label');
      for (final b in (buckets.keys.toList()..sort())) {
        final ds = buckets[b]!;
        stdout.writeln('    ~$b: bias ${(ds.reduce((x, y) => x + y) / ds.length).toStringAsFixed(1)}  '
            'mae ${(ds.map((d) => d.abs()).reduce((x, y) => x + y) / ds.length).toStringAsFixed(1)}  n ${ds.length}');
      }
    }
    final all = (maes['shots']! * 12 + maes['api_']! * 40 + maes['rating_']! * 50) / 102;
    return (all, maes['rating_']!, '$label  shots ${maes['shots']!.toStringAsFixed(2)} api ${maes['api_']!.toStringAsFixed(2)} rating ${maes['rating_']!.toStringAsFixed(2)}');
  }

  final results = <(double, double, String)>[];
  for (final decay in [0.04354, 0.05, 0.055, 0.065]) {
    for (final alpha in [0.75, 1.0]) {
      for (final a in [0.8, 1.0, 1.2, 1.4, 1.6]) {
        for (final b in [-0.4, -0.2, 0.0, 0.2, 0.4, 0.6]) {
          results.add(eval((r) => max(0.3, a + b * (r - 1000) / 1000), decay, alpha, 'decay $decay alpha $alpha slope $a + $b*(r-1000)/1000'));
        }
      }
    }
  }
  results.sort((x, y) => x.$1.compareTo(y.$1));
  stdout.writeln('best overall (weighted MAE):');
  for (final r in results.take(10)) {
    stdout.writeln('  ${r.$1.toStringAsFixed(2)}  ${r.$3}');
  }
  stdout.writeln('current formula:');
  stdout.writeln('  ${eval((r) => 1.0, 0.04354, 0.75, 'current', print: true).$3}');
  stdout.writeln('rating-independent candidate:');
  stdout.writeln('  ${eval((r) => 1.0, 0.065, 1.0, 'decay 0.065 alpha 1', print: true).$3}');
  final best = results.first.$3;
  stdout.writeln('best: $best');
}

List<String> _splitPgn(String text) => text
    .split(RegExp(r'\n\s*\n(?=\[Event )'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();

String _label(MoveCategory c) => c == MoveCategory.forced ? 'best' : c.name;

int _depth = defaultDepth;
int _movetime = defaultMovetimeMs;

Future<void> main(List<String> args) async {
  final d = args.indexOf('--depth');
  if (d >= 0) {
    _depth = int.parse(args[d + 1]);
    _movetime = 5000;
  }
  final cacheFile = File(Platform.environment['CACHE'] ?? 'calibration/evals.json');
  final cache = <String, Map<String, Object?>>{
    if (cacheFile.existsSync())
      for (final e in (jsonDecode(cacheFile.readAsStringSync()) as Map<String, dynamic>).entries)
        e.key: Map<String, Object?>.from(e.value as Map),
  };
  final book = OpeningBook.parseTsv(File('assets/openings/openings.tsv').readAsStringSync());
  final prefix = args.contains('--api') ? 'api_' : args.contains('--rating') ? 'rating_' : '';
  final games = _splitPgn(File('calibration/${prefix}games.pgn').readAsStringSync());
  final targets = (jsonDecode(File('calibration/${prefix}targets.json').readAsStringSync()) as Map)['games'] as List;
  final engine = AdbEngine(cache);
  if (args.contains('--ratingfit')) {
    await _fitRating(engine, book);
    return;
  }
  if (args.contains('--slope')) {
    await _fitSlope(engine, book);
    return;
  }
  if (args.contains('--special')) {
    final analyses = [for (final pgn in games) await analyzeGame(loadPgn(pgn), engine, book: book, depth: _depth, movetimeMs: _movetime)];
    await engine.dispose();
    _fitSpecial(analyses, targets);
    return;
  }
  if (args.contains('--fit')) {
    final analyses = [for (final pgn in games) await analyzeGame(loadPgn(pgn), engine, book: book, depth: _depth, movetimeMs: _movetime)];
    await engine.dispose();
    _fit(analyses, targets);
    return;
  }
  var countHits = 0;
  var countTotal = 0;
  var accError = 0.0;
  var accN = 0;
  var accBias = 0.0;
  final out = StringBuffer();
  try {
    for (var g = 0; g < games.length; g++) {
      final game = loadPgn(games[g]);
      final analysis = await analyzeGame(game, engine, book: book, depth: _depth, movetimeMs: _movetime);
      cacheFile.writeAsStringSync(jsonEncode(cache));
      final target = targets[g] as Map;
      out.writeln('=== ${target['name']}');
      for (final side in Side.values) {
        final key = side == Side.white ? 'white' : 'black';
        final ours = <String, int>{};
        for (final m in analysis.movesOf(side)) {
          ours.update(_label(m.category), (v) => v + 1, ifAbsent: () => 1);
        }
        final acc = analysis.accuracyOf(side) ?? 0;
        final tAcc = ((target['accuracy'] as Map)[key] as num).toDouble();
        accError += (acc - tAcc).abs();
        accBias += acc - tAcc;
        accN++;
        out.writeln('$key accuracy ours ${acc.toStringAsFixed(1)} chess.com $tAcc');
        final tCounts = Map<String, num>.from((target['counts'] as Map)[key] as Map);
        final row = StringBuffer('  ');
        for (final c in MoveCategory.values.where((c) => c != MoveCategory.forced)) {
          final o = ours[c.name] ?? 0;
          final t = tCounts[c.name];
          if (t != null) {
            countTotal += t.toInt() > o ? t.toInt() : o;
            countHits += t.toInt() < o ? t.toInt() : o;
          }
          row.write('${c.name} $o${t == null ? '' : '/$t'}  ');
        }
        out.writeln(row);
      }
      final tMoves = Map<String, String>.from(target['moves'] as Map);
      for (final e in tMoves.entries) {
        final m = analysis.moves.where((m) => m.move.label == e.key).firstOrNull;
        out.writeln('  ${e.key}: ours ${m == null ? '?' : _label(m.category)} chess.com ${e.value}'
            '${m == null ? '' : '  loss ${m.loss.toStringAsFixed(1)}'}');
      }
      if (args.contains('--moves')) {
        for (final m in analysis.moves) {
          out.writeln('    ${m.move.label.padRight(12)} ${_label(m.category).padRight(10)} loss ${m.loss.toStringAsFixed(1)}');
        }
      }
    }
  } finally {
    await engine.dispose();
    cacheFile.writeAsStringSync(jsonEncode(cache));
  }
  out.writeln('category overlap ${countTotal == 0 ? '-' : (100 * countHits / countTotal).toStringAsFixed(1)}%  '
      'accuracy mean abs error ${(accError / accN).toStringAsFixed(1)}  bias ${(accBias / accN).toStringAsFixed(1)}  n $accN');
  stdout.write(out);
}
