import 'package:flutter/material.dart';

import 'root_scaffold_messenger.dart';

enum AppNoticeKind {
  error,
  warning,
  success,
  info,
}

/// 全局轻提示：顶部浮动；错误红、警告黄、成功绿、信息灰蓝。
final class AppNotice {
  AppNotice._();
  static const Duration _duration = Duration(seconds: 4);

  static void show(
    BuildContext context,
    String message, {
    AppNoticeKind kind = AppNoticeKind.info,
  }) {
    if (!context.mounted) {
      return;
    }
    _enqueueSnackBar(
      messenger: ScaffoldMessenger.of(context),
      layoutContext: context,
      message: message,
      kind: kind,
    );
  }

  /// 使用根 [ScaffoldMessenger]（与 [MaterialApp.router] 的 [scaffoldMessengerKey] 一致），供 [ApiClient] 等非 Widget 层调用。
  static void errorRoot(String message) =>
      _showRoot(message, AppNoticeKind.error);

  static void warningRoot(String message) =>
      _showRoot(message, AppNoticeKind.warning);

  static void successRoot(String message) =>
      _showRoot(message, AppNoticeKind.success);

  static void infoRoot(String message) =>
      _showRoot(message, AppNoticeKind.info);

  static void _showRoot(String message, AppNoticeKind kind) {
    final ScaffoldMessengerState? messenger =
        kRootScaffoldMessengerKey.currentState;
    if (messenger == null) {
      return;
    }
    final BuildContext ctx = messenger.context;
    if (!ctx.mounted) {
      return;
    }
    _enqueueSnackBar(
      messenger: messenger,
      layoutContext: ctx,
      message: message,
      kind: kind,
    );
  }

  static void _enqueueSnackBar({
    required ScaffoldMessengerState messenger,
    required BuildContext layoutContext,
    required String message,
    required AppNoticeKind kind,
  }) {
    final String trimmed = message.trim();
    if (trimmed.isEmpty) {
      return;
    }
    messenger.removeCurrentSnackBar();
    Future<void>.microtask(() {
      if (!layoutContext.mounted) {
        return;
      }
      final MediaQueryData mq = MediaQuery.of(layoutContext);
      final double h = mq.size.height;
      const double snackH = 50;
      final double topOffset = 0;
      final double bottomMargin = (h - topOffset - snackH).clamp(0, h);

      late final Color bg;
      late final Color fg;
      late final IconData icon;
      switch (kind) {
        case AppNoticeKind.error:
          bg = const Color(0xFFDC2626);
          fg = Colors.white;
          icon = Icons.error_outline_rounded;
        case AppNoticeKind.warning:
          bg = const Color(0xFFFDE047);
          fg = const Color(0xFF713F12);
          icon = Icons.warning_amber_rounded;
        case AppNoticeKind.success:
          bg = const Color(0xFF16A34A);
          fg = Colors.white;
          icon = Icons.check_circle_outline_rounded;
        case AppNoticeKind.info:
          bg = const Color(0xFF334155);
          fg = Colors.white;
          icon = Icons.notifications_none_rounded;
      }

      messenger.showSnackBar(
        SnackBar(
          content: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, color: fg, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  trimmed,
                  style: TextStyle(
                    color: fg,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: bg,
          behavior: SnackBarBehavior.floating,
          elevation: 0,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          margin: EdgeInsets.fromLTRB(0, 0, 0, bottomMargin),
          duration: _duration,
          dismissDirection: DismissDirection.up,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      );
    });
  }

  static void error(BuildContext context, String message) =>
      show(context, message, kind: AppNoticeKind.error);

  static void warning(BuildContext context, String message) =>
      show(context, message, kind: AppNoticeKind.warning);

  static void success(BuildContext context, String message) =>
      show(context, message, kind: AppNoticeKind.success);

  static void info(BuildContext context, String message) =>
      show(context, message, kind: AppNoticeKind.info);

  /// 按文案粗分类，迁移旧 [SnackBar] 时可用。
  static void showAuto(BuildContext context, String message) {
    final String m = message.trim();
    if (_isErrorPhrase(m)) {
      error(context, m);
      return;
    }
    if (_isWarningPhrase(m)) {
      warning(context, m);
      return;
    }
    if (_isSuccessPhrase(m)) {
      success(context, m);
      return;
    }
    info(context, m);
  }

  static bool _isErrorPhrase(String m) {
    return m.contains('失败') ||
        m.contains('错误') ||
        m.contains('异常') ||
        m.contains('系统内部') ||
        m.contains('无法') ||
        m.contains('不支持') ||
        m.contains('未读取');
  }

  static bool _isWarningPhrase(String m) {
    return m.startsWith('请先') ||
        m.contains('请填写') ||
        m.contains('不能为空') ||
        m.contains('必填') ||
        m.contains('至少') ||
        m.contains('不一致') ||
        m.contains('缺少') ||
        m.contains('需大于') ||
        m.contains('已下线') ||
        m.contains('只读');
  }

  static bool _isSuccessPhrase(String m) {
    return m.startsWith('已') ||
        m.contains('已复制') ||
        m.contains('已更新') ||
        m.contains('已保存') ||
        m.contains('已提交') ||
        m.contains('已触发') ||
        m.contains('已批量') ||
        m.contains('已删除') ||
        m.contains('密码已更新') ||
        m.contains('任务已提交');
  }
}
