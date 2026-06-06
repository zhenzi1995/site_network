import 'package:flutter/material.dart';

/// 链接路由状态（后端约定）：1 未生成，2 已生成，0 全部。
String linkRouterStatusLabel(int? n) {
  switch (n) {
    case 1:
      return '未生成';
    case 2:
      return '已生成';
    case 0:
      return '全部';
    default:
      if (n == null) {
        return '—';
      }
      return '未知($n)';
  }
}

Color linkRouterStatusColor(int? n) {
  switch (n) {
    case 1:
      return const Color(0xFF94A3B8);
    case 2:
      return const Color(0xFF7EB6FF);
    case 0:
      return const Color(0xFF94A3B8);
    default:
      return const Color(0xFF94A3B8);
  }
}

Color linkRouterStatusTextColor(int? n) {
  switch (n) {
    case 1:
      return const Color(0xFF6B778C);
    case 2:
      return const Color(0xFF3D4A63);
    case 0:
      return const Color(0xFF6B778C);
    default:
      return const Color(0xFF6B778C);
  }
}

/// 列表「状态」列展示：圆点 + 文字（与任务列表风格一致）。
Widget linkRouterStatusChip(dynamic value) {
  final n = value is num ? value.toInt() : int.tryParse(value?.toString().trim() ?? '');
  final text = linkRouterStatusLabel(n);
  final Color dot = linkRouterStatusColor(n);
  final Color textColor = linkRouterStatusTextColor(n);
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: dot,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 8),
      Text(
        text,
        style: TextStyle(
          color: textColor,
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
      ),
    ],
  );
}

/// 编辑表单：与后端一致的 0 / 1 / 2。
int linkRouterStatusForEdit(dynamic raw) {
  final parsed = raw is num ? raw.toInt() : int.tryParse(raw?.toString().trim() ?? '');
  if (parsed == 0 || parsed == 1 || parsed == 2) {
    return parsed!;
  }
  return 1;
}

const TextStyle _kLinkRouterStatusMenuStyle = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w400,
  color: Color(0xFF0F172A),
);

const List<DropdownMenuItem<int>> kLinkRouterStatusDropdownItems =
    <DropdownMenuItem<int>>[
  DropdownMenuItem<int>(
    value: 0,
    child: Text('全部', style: _kLinkRouterStatusMenuStyle),
  ),
  DropdownMenuItem<int>(
    value: 1,
    child: Text('未生成', style: _kLinkRouterStatusMenuStyle),
  ),
  DropdownMenuItem<int>(
    value: 2,
    child: Text('已生成', style: _kLinkRouterStatusMenuStyle),
  ),
];

/// 将 ISO8601 等字符串格式化为本地可读时间。
String formatLinkRouterDateTime(dynamic raw) {
  final s = raw?.toString().trim() ?? '';
  if (s.isEmpty) {
    return '—';
  }
  final dt = DateTime.tryParse(s);
  if (dt == null) {
    return s;
  }
  final l = dt.toLocal();
  String two(int v) => v < 10 ? '0$v' : '$v';
  return '${l.year}-${two(l.month)}-${two(l.day)} '
      '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}
