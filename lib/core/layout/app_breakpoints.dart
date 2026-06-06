import '../constants/app_constants.dart';

/// 全站响应式断点与水平留白。
///
/// **桌面 / 大屏 Web**：宽度 ≥ [shellLayoutCompactMaxWidth] 时，主区水平内边距仍为
/// [AppConstants.adminPageContentHorizontalInset]（20），与改造前一致。
abstract final class AppBreakpoints {
  AppBreakpoints._();

  /// 与 [AdminShellPage] 一致：小于此宽度时一级 + 二级菜单收入 Drawer。
  static const double shellLayoutCompactMaxWidth = 900;

  /// 更窄视口（典型手机竖屏）再收紧水平留白。
  static const double phoneLayoutMaxWidth = 600;

  /// 主内容区水平内边距（逻辑像素）。
  static double pageHorizontalInsetForWidth(double width) {
    if (width >= shellLayoutCompactMaxWidth) {
      return AppConstants.adminPageContentHorizontalInset;
    }
    if (width >= phoneLayoutMaxWidth) {
      return 16;
    }
    return 12;
  }

  /// 用于「比主内边距略窄」的标题区等（保证不为负）。
  static double pageHorizontalInsetMinus(
    double width,
    double delta,
  ) {
    final double base = pageHorizontalInsetForWidth(width);
    final double v = base - delta;
    return v < 6 ? 6 : v;
  }
}
