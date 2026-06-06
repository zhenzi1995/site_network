import 'package:dio/dio.dart';
import 'package:flutter/scheduler.dart';

import '../config/api_config.dart';
import '../presentation/app_notice.dart';
import '../presentation/root_scaffold_messenger.dart';
import '../storage/session_storage.dart';
import 'api_exception.dart';

class ApiClient {
  ApiClient({
    required SessionStorage storage,
    String? baseUrl,
  })  : _storage = storage,
        _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? ApiConfig.baseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 15),
            sendTimeout: const Duration(seconds: 15),
            responseType: ResponseType.json,
            validateStatus: (int? status) =>
                status != null && status >= 200 && status < 300,
          ),
        );

  final Dio _dio;
  final SessionStorage _storage;

  Future<void> Function()? _onSessionExpired;

  /// 由 [AuthRepository] 在应用启动时绑定，用于 HTTP 401 时清理本地登录态。
  void bindSessionExpiredHandler(Future<void> Function()? handler) {
    _onSessionExpired = handler;
  }

  void init() {
    _dio.interceptors.clear();
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _storage.token.trim();
          if (token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  Future<T> post<T>(
    String path, {
    Object? data,
    T Function(dynamic json)? decoder,
  }) async {
    try {
      final response = await _dio.post<dynamic>(path, data: data);
      final body = response.data;
      _throwIfBusinessError(body);
      _maybeShowSuccessMessage(path, body);
      final raw = _unwrap(body);
      if (decoder != null) {
        return decoder(raw);
      }
      return raw as T;
    } on DioException catch (e) {
      await _handleUnauthorizedIfNeeded(path, e);
      final String dioMsg = _messageFromDio(e);
      final bool sessionExpired401 =
          e.response?.statusCode == 401 && !_isAuthLoginOrCaptchaPath(path);
      if (!sessionExpired401 && !_suppressApiErrorNoticeForPath(path)) {
        _showApiErrorNotice(dioMsg);
      }
      throw ApiException(
        dioMsg,
        statusCode: e.response?.statusCode,
      );
    } on ApiException catch (e) {
      if (!_suppressApiErrorNoticeForPath(path)) {
        _showApiErrorNotice(e.message);
      }
      rethrow;
    }
  }

  Future<T> postFormData<T>(
    String path, {
    required FormData data,
    T Function(dynamic json)? decoder,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        options: Options(
          // 明确声明 UTF-8，避免后端按默认 Latin-1 解析文本字段（如 path）出现乱码
          contentType: 'multipart/form-data; charset=utf-8',
          headers: <String, dynamic>{
            'Accept-Charset': 'utf-8',
          },
        ),
      );
      final body = response.data;
      _throwIfBusinessError(body);
      _maybeShowSuccessMessage(path, body);
      final raw = _unwrap(body);
      if (decoder != null) {
        return decoder(raw);
      }
      return raw as T;
    } on DioException catch (e) {
      await _handleUnauthorizedIfNeeded(path, e);
      final String dioMsg = _messageFromDio(e);
      final bool sessionExpired401 =
          e.response?.statusCode == 401 && !_isAuthLoginOrCaptchaPath(path);
      if (!sessionExpired401 && !_suppressApiErrorNoticeForPath(path)) {
        _showApiErrorNotice(dioMsg);
      }
      throw ApiException(
        dioMsg,
        statusCode: e.response?.statusCode,
      );
    } on ApiException catch (e) {
      if (!_suppressApiErrorNoticeForPath(path)) {
        _showApiErrorNotice(e.message);
      }
      rethrow;
    }
  }

  /// 业务层约定：`{ code, data, message }`；常见成功码：`0`、`200`。
  void _throwIfBusinessError(dynamic body) {
    if (body is! Map) {
      return;
    }
    final map = Map<String, dynamic>.from(body);
    if (!map.containsKey('code')) {
      return;
    }
    if (_isBusinessSuccess(map['code'])) {
      return;
    }
    final msg = map['message'] ?? map['msg'] ?? map['error'] ?? '请求失败';
    throw ApiException(msg.toString());
  }

  static bool _suppressApiErrorNoticeForPath(String path) {
    final String p = path.split('?').first.toLowerCase();
    // DNS 逐条创建：由业务页抽屉汇总一条提示，避免每条失败都顶栏报错
    if (p.contains('/cms/dns/create-domain')) {
      return true;
    }
    return false;
  }

  static bool _suppressSuccessNoticeForPath(String path) {
    final String p = path.split('?').first.toLowerCase();
    // 验证码
    if (p.contains('/auth/captcha')) {
      return true;
    }
    // 当前用户信息
    if (p.contains('/current-user')) {
      return true;
    }
    // DNS 逐条创建：页面抽屉内已有执行结果，不打顶栏「请求成功」
    if (p.contains('/cms/dns/create-domain')) {
      return true;
    }
    // 站点文件上传：弹窗内上传完成即会触发；成功提示改在点「确定」或直传完成后由业务层发出
    if (p.contains('/cms/content/create-site-file')) {
      return true;
    }
    // 列表/详情/只读接口不提示
    if (p.contains('list-fields')) {
      return true;
    }
    if (p.contains('-by-id')) {
      return true;
    }
    if (RegExp(r'/get-[\w-]+-list$').hasMatch(p)) {
      return true;
    }
    // 所有 GET/列表类路径（包含 list、detail、get-、page-info 等）
    if (p.contains('/list') ||
        p.contains('/detail') ||
        p.contains('page-info')) {
      return true;
    }
    // 通用：路径以数字结尾（如 /resource/123）视为详情查询
    if (RegExp(r'/\d+$').hasMatch(p)) {
      return true;
    }
    return false;
  }

  static bool _isWritePath(String path) {
    final String p = path.split('?').first.toLowerCase();
    return p.contains('create-') ||
        p.contains('update-') ||
        p.contains('delete-') ||
        p.contains('batch-') ||
        p.contains('clear-') ||
        p.contains('cancel-') ||
        p.contains('export-') ||
        p.contains('genlink') ||
        p.contains('genpage') ||
        p.contains('upload') ||
        p.contains('resolve-domain') ||
        p.endsWith('/auth/login') ||
        p.contains('/auth/logout');
  }

  void _maybeShowSuccessMessage(String path, dynamic body) {
    if (_suppressSuccessNoticeForPath(path)) {
      return;
    }
    if (body is! Map) {
      return;
    }
    final map = Map<String, dynamic>.from(body);
    if (map.containsKey('code') && !_isBusinessSuccess(map['code'])) {
      return;
    }
    final dynamic raw = map['message'] ?? map['msg'];
    String text = raw == null ? '' : raw.toString().trim();
    final String lower = text.toLowerCase();
    if (lower == 'ok' || lower == 'success') {
      text = '';
    }
    // 非写操作路径，不显示 API 返回的成功消息
    if (!_isWritePath(path)) {
      text = '';
    }
    if (text.isEmpty) {
      text = _defaultSuccessCaptionForPath(path);
    }
    if (text.isEmpty) {
      return;
    }
    _scheduleRootNotice(() {
      AppNotice.successRoot(text);
    });
  }

  /// 接口未返回 [message]/[msg] 时的短文案；读接口路径不产生提示。
  static String _defaultSuccessCaptionForPath(String path) {
    if (_suppressSuccessNoticeForPath(path)) {
      return '';
    }
    final String p = path.split('?').first.toLowerCase();
    if (p.contains('/get-') || p.contains('list-fields')) {
      return '';
    }
    if (p.endsWith('/auth/login')) {
      return '登录成功';
    }
    if (p.contains('/auth/logout')) {
      return '已退出登录';
    }
    if (p.contains('update-password') || p.contains('auth/update-password')) {
      return '密码修改成功';
    }
    if (p.contains('batch-delete') ||
        p.contains('delete-all') ||
        p.contains('delete-')) {
      return '删除成功';
    }
    if (p.contains('clear-') && !p.contains('get-')) {
      return '操作成功';
    }
    if (p.contains('cancel-task')) {
      return '任务已取消';
    }
    if (p.contains('export-')) {
      return '导出成功';
    }
    // 文件上传优先于通用 create- 匹配
    if (p.contains('create-site-file')) {
      return '上传成功';
    }
    if (p.contains('create-')) {
      return '新增成功';
    }
    if (p.contains('update-') || p.contains('/cms/auth/update')) {
      return '保存成功';
    }
    if (p.contains('genlink') || p.contains('genpage')) {
      return '生成任务已提交';
    }
    if (p.contains('resolve-domain')) {
      return '解析已触发';
    }
    return '';
  }

  Future<void> _handleUnauthorizedIfNeeded(String path, DioException e) async {
    if (e.response?.statusCode != 401) {
      return;
    }
    if (_isAuthLoginOrCaptchaPath(path)) {
      return;
    }
    final Future<void> Function()? h = _onSessionExpired;
    if (h != null) {
      await h();
    }
    _scheduleRootNotice(() {
      AppNotice.warningRoot('登录已超时，请重新登录');
    });
  }

  static bool _isAuthLoginOrCaptchaPath(String path) {
    final String p = path.split('?').first.toLowerCase();
    return p.endsWith('/auth/login') || p.endsWith('/auth/captcha');
  }

  void _showApiErrorNotice(String message) {
    final String m = message.trim();
    if (m.isEmpty) {
      return;
    }
    _scheduleRootNotice(() {
      AppNotice.errorRoot(m);
    });
  }

  void _scheduleRootNotice(void Function() show) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (kRootScaffoldMessengerKey.currentState != null) {
        show();
      }
    });
  }

  bool _isBusinessSuccess(dynamic code) {
    if (code == null) {
      return true;
    }
    if (code is int) {
      return code == 0 || code == 200;
    }
    if (code is num) {
      final v = code.toInt();
      return v == 0 || v == 200;
    }
    if (code is String) {
      return code == '0' || code == '200';
    }
    return false;
  }

  String _messageFromDio(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final msg = data['message'] ?? data['msg'] ?? data['error'];
      if (msg != null && msg.toString().isNotEmpty) {
        return msg.toString();
      }
    }
    if (data is String && data.trim().isNotEmpty) {
      return data.trim();
    }

    final code = e.response?.statusCode;
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return '请求超时，请稍后重试';
      case DioExceptionType.connectionError:
        return '网络连接失败，请检查接口地址或本机网络';
      case DioExceptionType.badResponse:
        if (code == 400) {
          return '请求参数错误或校验未通过';
        }
        if (code == 401) {
          return '登录已超时，请重新登录';
        }
        if (code == 403) {
          return '没有权限';
        }
        if (code == 404) {
          return '接口不存在';
        }
        if (code != null && code >= 500) {
          return '服务器错误（$code）';
        }
        return '请求失败${code != null ? '（$code）' : ''}';
      default:
        break;
    }
    return e.message?.isNotEmpty == true ? e.message! : '请求失败';
  }

  dynamic _unwrap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      if (raw.containsKey('data')) {
        return raw['data'];
      }
      if (raw.containsKey('result')) {
        return raw['result'];
      }
    }
    return raw;
  }
}
