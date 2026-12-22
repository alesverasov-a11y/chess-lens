import 'package:flutter/services.dart';

import '../engine/stockfish_engine.dart';

abstract final class BackgroundAnalysis {
  static const _channel = MethodChannel('chess_lens/background');
  static bool _active = false;

  static Future<void> start(int total) {
    _active = true;
    return progress(0, total);
  }

  static Future<void> progress(int done, int total) async {
    if (!_active) return;
    try {
      final ok = await _channel.invokeMethod<bool>('progress', {'done': done, 'total': total});
      if (_active) StockfishEngine.runInBackground = ok ?? false;
    } on MissingPluginException {
      StockfishEngine.runInBackground = false;
    }
  }

  static Future<void> stop() async {
    _active = false;
    StockfishEngine.runInBackground = false;
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      return;
    }
  }
}
