import 'package:flutter/services.dart';
import 'package:multistockfish/multistockfish.dart';

const String nnueName = Stockfish.latestNNUE;
const String nnueAsset = 'assets/nnue/$nnueName';

abstract final class NnueStore {
  static const _channel = MethodChannel('chess_lens/nnue');

  static Future<String> open() async {
    final path = await _channel.invokeMethod<String>('open', {'asset': nnueAsset, 'name': nnueName});
    if (path == null) throw StateError('Не удалось подготовить сеть движка');
    return path;
  }

  static Future<void> release() => _channel.invokeMethod<void>('release');
}
