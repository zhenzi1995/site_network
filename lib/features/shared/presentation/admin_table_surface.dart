import 'package:flutter/material.dart';

/// 后台列表表格外壳：圆角、白底；默认无描边（与全站模块去框线一致）。
class AdminTableSurface extends StatelessWidget {
  const AdminTableSurface({
    super.key,
    required this.child,
    this.borderRadius = 16,
    this.showBorder = false,
  });

  final Widget child;
  final double borderRadius;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
          side: showBorder
              ? const BorderSide(color: Color(0xFFE2E8F0))
              : BorderSide.none,
        ),
        child: Theme(
          data: Theme.of(context).copyWith(
            dividerTheme: const DividerThemeData(
              thickness: 1,
              color: Color(0xFFF1F5F9),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
