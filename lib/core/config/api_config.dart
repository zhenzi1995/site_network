/// 后端 API 根地址（不要以 `/` 结尾）。
///
/// - 默认：`https://api.pim-hex.cc`
/// - 覆盖：`flutter run --dart-define=API_BASE_URL=https://其它地址`
class ApiConfig {
  ApiConfig._();

static const String _defaultBase = 'https://api.pim-hex.cc';
  // static const String _defaultBase = '/api';

  static const String _fromEnv = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get baseUrl {
    final trimmed = _fromEnv.trim();
    if (trimmed.isNotEmpty) {
      return _stripTrailingSlash(trimmed);
    }
    return _defaultBase;
  }

  static String _stripTrailingSlash(String url) {
    if (url.endsWith('/')) {
      return url.substring(0, url.length - 1);
    }
    return url;
  }
}
