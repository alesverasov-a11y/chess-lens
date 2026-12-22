import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/move_sound.dart';

const String _enabledKey = 'sound_enabled';

abstract final class SoundPlayer {
  static const _channel = MethodChannel('chess_lens/sound');
  static bool enabled = true;
  static Future<void>? _ready;

  static Future<void> init() => _ready ??= _init();

  static Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(_enabledKey) ?? true;
      await _channel.invokeMethod<void>('load', {
        'assets': [for (final name in moveSoundFiles) 'assets/sounds/$name'],
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, value);
  }

  static Future<void> play(MoveSound sound) async {
    if (!enabled) return;
    await init();
    try {
      await _channel.invokeMethod<void>('play', {
        'steps': [for (final s in moveSoundSteps[sound]!) s.toMap()],
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}
