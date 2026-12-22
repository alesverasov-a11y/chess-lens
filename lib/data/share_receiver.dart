import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ShareReceiver with WidgetsBindingObserver {
  ShareReceiver(this.onText) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') await _take();
    });
    WidgetsBinding.instance.addObserver(this);
    _take();
  }

  static const _channel = MethodChannel('chess_lens/share');

  final void Function(String text) onText;

  Future<void> _take() async {
    try {
      final text = await _channel.invokeMethod<String>('take');
      if (text != null && text.trim().isNotEmpty) onText(text.trim());
    } on MissingPluginException {
      return;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _take();
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _channel.setMethodCallHandler(null);
  }
}
