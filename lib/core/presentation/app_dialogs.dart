import 'package:flutter/material.dart';

/// 全站统一 [showDialog]：默认不可点遮罩关闭（须点弹框内按钮关闭）。
/// 不使用 [PopScope](canPop: false)，否则会拦截部分场景下的 [Navigator.pop]，例如域名「新增」成功后关闭表单弹窗。
/// 若个别场景需在成功后点遮罩关闭，可传 [barrierDismissible: true]。
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = false,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor,
    barrierLabel: barrierLabel,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    builder: builder,
  );
}

/// 通用确认对话框，返回 `true` 表示用户点击了确认按钮。
///
/// [confirmColor] 默认使用主题主色；危险操作请用 [showConfirmDangerDialog]。
Future<bool> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String content,
  String cancelText = '取消',
  String confirmText = '确定',
  Color? confirmColor,
}) async {
  final Color color =
      confirmColor ?? Theme.of(context).colorScheme.primary;
  final bool? result = await showAppDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text(title),
      content: Text(content),
      actions: <Widget>[
        TextButton(
          style: TextButton.styleFrom(foregroundColor: color),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelText),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return result == true;
}

/// 危险操作确认对话框（确认按钮为红色），返回 `true` 表示用户确认执行。
///
/// 适用于删除、清空等不可逆操作。
Future<bool> showConfirmDangerDialog({
  required BuildContext context,
  required String title,
  required String content,
  String cancelText = '取消',
  String confirmText = '确认删除',
}) async {
  const Color dangerColor = Color(0xFFDC2626);
  final bool? result = await showAppDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      backgroundColor: Colors.white,
      title: Text(title),
      content: Text(content),
      actions: <Widget>[
        TextButton(
          style: TextButton.styleFrom(foregroundColor: dangerColor),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelText),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: dangerColor,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return result == true;
}
