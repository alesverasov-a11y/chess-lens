import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:multistockfish/multistockfish.dart';

import 'engine_service.dart';

const Duration _readyTimeout = Duration(seconds: 15);
const Duration _evalGrace = Duration(seconds: 10);

class StockfishEngine implements EngineService {
  StockfishEngine({this.nnuePath, this.maxThreads = 6, this.hashMb = 128});

  final String? nnuePath;
  final int maxThreads;
  final int hashMb;
  Stockfish? _stockfish;
  StreamSubscription<String>? _subscription;
  final List<String> _lines = [];
  Completer<EngineEval>? _pendingEval;
  Completer<void>? _pendingReady;
  String _name = 'Stockfish';

  bool get isFull => nnuePath != null;

  @override
  String get id => isFull ? '$_name NNUE' : '$_name light';

  int get threads => (Platform.numberOfProcessors - 2).clamp(1, maxThreads);

  @override
  Future<void> init() async {
    if (_stockfish != null) return;
    final sf = await Stockfish.create(
      flavor: isFull ? StockfishFlavor.latestNoNNUE : StockfishFlavor.light,
      nnuePath: nnuePath,
      onStdout: (line) {
        if (line.startsWith('id name ')) _name = line.substring(8).trim();
      },
    );
    _stockfish = sf;
    _subscription = sf.stdout.listen(_onLine);
    _send('setoption name Threads value $threads');
    _send('setoption name Hash value $hashMb');
    _send('setoption name MultiPV value $engineMultiPv');
    _send('ucinewgame');
    await _waitReady();
  }

  Future<void> _waitReady() {
    final c = Completer<void>();
    _pendingReady = c;
    _send('isready');
    return c.future.timeout(_readyTimeout);
  }

  void _send(String command) {
    final sf = _stockfish;
    if (sf == null) throw StateError('Движок не запущен');
    sf.stdin = command;
  }

  void _onLine(String line) {
    if (line == 'readyok') {
      _pendingReady?.complete();
      _pendingReady = null;
      return;
    }
    final pending = _pendingEval;
    if (pending == null) return;
    _lines.add(line);
    if (line.startsWith('bestmove')) {
      _pendingEval = null;
      final eval = EngineEval.parseUciOutput(_lines);
      _lines.clear();
      if (eval == null) {
        pending.completeError(StateError('Не удалось разобрать ответ движка'));
      } else {
        pending.complete(eval);
      }
    }
  }

  @override
  Future<EngineEval> evaluate(
    String fen, {
    required int movetimeMs,
    int? depth,
    List<String>? searchMoves,
  }) async {
    if (_pendingEval != null) throw StateError('Движок уже занят');
    if (_stockfish?.state.value != StockfishState.ready) {
      throw StateError('Движок не готов: ${_stockfish?.state.value}');
    }
    await _whileInBackground();
    final c = Completer<EngineEval>();
    _lines.clear();
    _pendingEval = c;
    _send('position fen $fen');
    final limits = depth == null ? 'movetime $movetimeMs' : 'depth $depth movetime $movetimeMs';
    final moves = searchMoves == null || searchMoves.isEmpty ? '' : ' searchmoves ${searchMoves.join(' ')}';
    _send('go $limits$moves');
    final budget = Duration(milliseconds: movetimeMs) + _evalGrace;
    var stopSent = false;
    while (true) {
      try {
        return await c.future.timeout(budget);
      } on TimeoutException {
        if (!_isForeground) {
          await _whileInBackground();
          continue;
        }
        if (stopSent) {
          if (identical(_pendingEval, c)) _pendingEval = null;
          throw TimeoutException('Движок не ответил вовремя');
        }
        stopSent = true;
        _send('stop');
      }
    }
  }

  static bool runInBackground = false;

  static bool get _isForeground {
    if (runInBackground) return true;
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  static Future<void> _whileInBackground() async {
    while (!_isForeground) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
    final sf = _stockfish;
    _stockfish = null;
    _pendingEval = null;
    _pendingReady = null;
    await sf?.dispose();
  }
}
