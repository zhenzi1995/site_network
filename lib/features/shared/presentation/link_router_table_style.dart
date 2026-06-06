import 'package:flutter/material.dart';

/// 链接路由工作台表格（[_LinkRouterCompactTable]）的 DataTable 视觉规范，全站有表格的页面统一引用。
abstract final class LinkRouterTableStyle {
  static const double headerHeight = 46;
  static const double dataRowHeight = 48;
  static const Color headingRowColor = Color(0xFFF5F7FA);
  static const TextStyle headingTextStyle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 12,
    color: Color(0xFF374151),
  );
  static const double horizontalMargin = 0;
  static const double checkboxHorizontalMargin = 0;
  static const double columnSpacing = 14;
  /// 行与行之间浅横线（与 Material [DataTable] 在 `dividerThickness`>0 时一致）。
  static const double rowDividerThickness = 1;
  /// 冻结表等需要画出单元格分隔线时使用（链接路由主表 DataTable 为 border: null）。
  static const Color cellDividerColor = Color(0xFFF1F5F9);
}
