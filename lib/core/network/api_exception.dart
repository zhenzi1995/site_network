/// 统一接口错误，便于页面展示 [message]。
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;

  /// 任意异常转成可读文案（Dio / ApiException / 其它）。
  static String messageOf(Object error) {
    if (error is ApiException) {
      return error.message;
    }
    return error.toString();
  }
}
