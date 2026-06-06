import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/api/server_api.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/session_storage.dart';
import 'auth_models.dart';

class AuthRepository extends ChangeNotifier {
  AuthRepository({
    required SessionStorage storage,
    required ServerApi api,
  })  : _storage = storage,
        _api = api,
        _token = storage.token,
        _username = storage.username;

  final SessionStorage _storage;
  final ServerApi _api;

  String _token;
  String _username;

  bool get isLoggedIn => _token.isNotEmpty;
  String get token => _token;
  String get username => _username;

  /// 获取图形验证码：兼容 `data` 为字符串(Base64)、或对象 `{ img, cpt_id }`。
  Future<CaptchaInfo> fetchCaptcha() async {
    try {
      final raw = await _api.auth.captcha();
      return _parseCaptchaPayload(raw);
    } catch (_) {
      return const CaptchaInfo(id: '', imageBase64: '');
    }
  }

  CaptchaInfo _parseCaptchaPayload(dynamic raw) {
    if (raw == null) {
      return const CaptchaInfo(id: '', imageBase64: '');
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('{')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map<String, dynamic>) {
            return _parseCaptchaMap(decoded);
          }
        } catch (_) {
          // 当作纯图片串
        }
      }
      return CaptchaInfo(
        id: '',
        imageBase64: _normalizeImageBase64(trimmed),
      );
    }
    if (raw is Map) {
      return _parseCaptchaMap(Map<String, dynamic>.from(raw));
    }
    return const CaptchaInfo(id: '', imageBase64: '');
  }

  CaptchaInfo _parseCaptchaMap(Map<String, dynamic> m) {
    final id = _stringOf(m['cpt_id'] ?? m['id'] ?? m['captcha_id']);
    final imgRaw = m['img'] ?? m['image'] ?? m['data'];
    String image = '';
    if (imgRaw is String) {
      image = _normalizeImageBase64(imgRaw.trim());
    }
    return CaptchaInfo(id: id, imageBase64: image);
  }

  String _stringOf(dynamic v) {
    if (v == null) {
      return '';
    }
    return v.toString();
  }

  /// 去掉 `data:image/...;base64,` 前缀，便于 Image.memory 解码。
  String _normalizeImageBase64(String s) {
    if (s.isEmpty) {
      return '';
    }
    final comma = s.indexOf('base64,');
    if (comma >= 0) {
      return s.substring(comma + 'base64,'.length);
    }
    return s;
  }

  Future<void> login(LoginPayload payload) async {
    final raw = await _api.auth.login(payload.toJson());
    final result = _decodeLoginResult(raw, payload.userName);
    await _saveSession(result);
  }

  /// 解析登录成功返回：支持 `data` 为字符串 token，或对象含 token / access_token。
  LoginResult _decodeLoginResult(dynamic json, String fallbackUserName) {
    if (json == null) {
      throw ApiException('登录失败：服务器未返回数据');
    }
    if (json is String) {
      final t = json.trim();
      if (t.isEmpty) {
        throw ApiException('登录失败：未返回令牌');
      }
      return LoginResult(token: t, username: fallbackUserName);
    }
    if (json is Map) {
      final map = Map<String, dynamic>.from(json);
      final tokenRaw = map['token'] ?? map['access_token'] ?? map['data'];
      String token = '';
      if (tokenRaw is String) {
        token = tokenRaw.trim();
      } else if (tokenRaw != null) {
        token = tokenRaw.toString().trim();
      }
      if (token.isEmpty) {
        throw ApiException('登录失败：未返回令牌');
      }
      final user = map['username'] ?? map['user_name'] ?? fallbackUserName;
      return LoginResult(
        token: token,
        username: user.toString(),
      );
    }
    throw ApiException('登录失败：返回格式无法识别');
  }

  Future<void> logout() async {
    try {
      await _api.auth.logout();
    } catch (_) {
      // 服务端无状态登出失败时，仍然清理本地会话。
    }
    await clearSessionLocally();
  }

  /// 仅清本地会话（不请求服务端登出），供 401 等场景由 [ApiClient] 回调，避免循环依赖。
  Future<void> clearSessionLocally() async {
    _token = '';
    _username = '';
    await _storage.clearSession();
    notifyListeners();
  }

  Future<void> _saveSession(LoginResult result) async {
    _token = result.token;
    _username = result.username;
    await _storage.saveSession(
      token: result.token,
      username: result.username,
    );
    notifyListeners();
  }

  Future<void> syncUsername(String username) async {
    final value = username.trim();
    if (value.isEmpty || value == _username) {
      return;
    }
    _username = value;
    await _storage.saveSession(
      token: _token,
      username: _username,
    );
    notifyListeners();
  }
}
