import 'package:flutter/material.dart';

import '../../../core/layout/app_breakpoints.dart';

/// 由 [AdminShellPage] 注入：子菜单折叠态、视口宽度、主区水平内边距等。
class AdminLayoutScope extends InheritedWidget {
  const AdminLayoutScope({
    required this.secondaryMenuCollapsed,
    required this.layoutWidth,
    required this.pageHorizontalInset,
    required this.onExpandSecondaryMenu,
    required super.child,
    super.key,
  });

  final bool secondaryMenuCollapsed;

  /// 当前用于断点判断的视口宽度（与 [MediaQuery.sizeOf] 一致）。
  final double layoutWidth;

  /// 主内容区水平内边距；宽屏下与 [AppConstants.adminPageContentHorizontalInset] 相同。
  final double pageHorizontalInset;

  final VoidCallback onExpandSecondaryMenu;

  static AdminLayoutScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdminLayoutScope>();
  }

  /// 主内容水平内边距；壳外（如登录）按宽度回退计算。
  static double pageHorizontalInsetOf(BuildContext context) {
    final AdminLayoutScope? s = maybeOf(context);
    if (s != null) {
      return s.pageHorizontalInset;
    }
    return AppBreakpoints.pageHorizontalInsetForWidth(
      MediaQuery.sizeOf(context).width,
    );
  }

  /// 比 [pageHorizontalInsetOf] 略窄（标题区等），保证下限避免布局挤爆。
  static double pageHorizontalInsetMinusOf(
    BuildContext context,
    double delta,
  ) {
    final AdminLayoutScope? s = maybeOf(context);
    final double w = s?.layoutWidth ?? MediaQuery.sizeOf(context).width;
    return AppBreakpoints.pageHorizontalInsetMinus(w, delta);
  }

  @override
  bool updateShouldNotify(AdminLayoutScope oldWidget) {
    return oldWidget.secondaryMenuCollapsed != secondaryMenuCollapsed ||
        oldWidget.layoutWidth != layoutWidth ||
        oldWidget.pageHorizontalInset != pageHorizontalInset;
  }
}
