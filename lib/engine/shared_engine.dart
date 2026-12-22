import 'dart:async';

import '../app/edition.dart';
import '../core/game_analyzer.dart';
import '../data/nnue_store.dart';
import 'engine_service.dart';
import 'stockfish_engine.dart';

abstract final class SharedEngine {
  static StockfishEngine? _engine;
  static Future<void> _tail = Future.value();

  static Future<StockfishEngine> _start() async {
    if (isSlim) {
      final light = StockfishEngine(maxThreads: engineThreads, hashMb: engineHashMb);
      try {
        await light.init();
      } catch (_) {
        await light.dispose();
        rethrow;
      }
      return light;
    }
    final engine = StockfishEngine(nnuePath: await NnueStore.open(), maxThreads: engineThreads, hashMb: engineHashMb);
    try {
      await engine.init();
    } catch (_) {
      await engine.dispose();
      rethrow;
    } finally {
      await NnueStore.release();
    }
    return engine;
  }

  static Future<T> run<T>(Future<T> Function(EngineService engine) task) {
    final done = Completer<void>();
    final previous = _tail;
    _tail = done.future;
    return previous.then((_) async {
      try {
        final engine = _engine ??= await _start();
        return await task(engine);
      } on AnalysisCancelled {
        rethrow;
      } catch (_) {
        final broken = _engine;
        _engine = null;
        await broken?.dispose();
        rethrow;
      }
    }).whenComplete(done.complete);
  }
}
