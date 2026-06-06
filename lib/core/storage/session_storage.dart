import 'package:shared_preferences/shared_preferences.dart';

class SessionStorage {
  SessionStorage(this._prefs);

  final SharedPreferences _prefs;

  static const _tokenKey = 'admin_token';
  static const _usernameKey = 'admin_username';

  String get token => _prefs.getString(_tokenKey) ?? '';
  String get username => _prefs.getString(_usernameKey) ?? '';

  Future<void> saveSession({
    required String token,
    required String username,
  }) async {
    await _prefs.setString(_tokenKey, token);
    await _prefs.setString(_usernameKey, username);
  }

  Future<void> clearSession() async {
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_usernameKey);
  }
}
