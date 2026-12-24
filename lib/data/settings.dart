import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String usernameKey = 'settings.username';

class Settings extends ChangeNotifier {
  Settings({this.persist = true, String? username}) : _username = username?.trim() ?? '';

  final bool persist;
  String _username;
  Future<void>? _loading;

  String get username => _username;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _username = prefs.getString(usernameKey) ?? '';
      notifyListeners();
    } on Object {
      _username = '';
    }
  }

  Future<void> setUsername(String value) async {
    _username = value.trim();
    notifyListeners();
    if (!persist) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(usernameKey, _username);
  }
}
