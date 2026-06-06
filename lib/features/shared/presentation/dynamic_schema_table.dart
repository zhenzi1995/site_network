import 'package:flutter/material.dart';

import '../../../core/platform/clipboard_copy.dart';
import '../../../core/presentation/app_notice.dart';
import '../domain/dynamic_list_fields.dart';
import 'admin_table_surface.dart';
import 'link_router_table_style.dart';

/// 按 [DynamicColumnDef] 渲染的横向可滚动表格，单元格为行 Map 中对应 key。
class DynamicSchemaTable extends StatefulWidget {
  const DynamicSchemaTable({
    super.key,
    required this.columns,
    required this.rows,
    this.emptyHint = '暂无数据',
    this.actionsColumnLabel = '操作',
    this.actionsBuilder,
  });

  final List<DynamicColumnDef> columns;
  final List<Map<String, dynamic>> rows;
  final String emptyHint;

  /// 非空时在表格最右侧增加一列，用于「详情 / 菜单」等自定义操作。
  final String actionsColumnLabel;
  final Widget Function(BuildContext context, int index, Map<String, dynamic> row)? actionsBuilder;

  @override
  State<DynamicSchemaTable> createState() => _DynamicSchemaTableState();
}

class _DynamicSchemaTableState extends State<DynamicSchemaTable> {
  final ScrollController _horizontalScroll = ScrollController();

  @override
  void dispose() {
    _horizontalScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.columns.isEmpty) {
      return Center(child: Text(widget.emptyHint));
    }
    if (widget.rows.isEmpty) {
      return Center(
        child: Text(
          widget.emptyHint,
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return AdminTableSurface(
          child: Scrollbar(
            controller: _horizontalScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _horizontalScroll,
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: SingleChildScrollView(
                  child: DataTable(
                    headingRowHeight: LinkRouterTableStyle.headerHeight,
                    headingRowColor: WidgetStateProperty.all(
                      LinkRouterTableStyle.headingRowColor,
                    ),
                    border: null,
                    horizontalMargin: LinkRouterTableStyle.horizontalMargin,
                    checkboxHorizontalMargin:
                        LinkRouterTableStyle.checkboxHorizontalMargin,
                    columnSpacing: LinkRouterTableStyle.columnSpacing,
                    dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
                    dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
                    headingTextStyle: LinkRouterTableStyle.headingTextStyle,
                  columns: <DataColumn>[
                    ...widget.columns.map(
                      (c) => DataColumn(
                        label: Text(
                          c.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (widget.actionsBuilder != null)
                      DataColumn(
                        label: Text(
                          widget.actionsColumnLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  rows: <DataRow>[
                    for (var i = 0; i < widget.rows.length; i++)
                      DataRow(
                        cells: <DataCell>[
                          ...widget.columns.map(
                            (c) => DataCell(
                              DynamicSchemaTableCell(
                                column: c,
                                row: widget.rows[i],
                              ),
                            ),
                          ),
                          if (widget.actionsBuilder != null)
                            DataCell(widget.actionsBuilder!(context, i, widget.rows[i])),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        );
      },
    );
  }
}

/// 供动态表与链接路由等复用的单元格渲染。
class DynamicSchemaTableCell extends StatelessWidget {
  const DynamicSchemaTableCell({
    super.key,
    required this.column,
    required this.row,
  });

  final DynamicColumnDef column;
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final dynamic value = _resolveValue(column.key, row);
    if (_isProgressColumn(column.key, column.label)) {
      return _buildProgress(value);
    }
    if (_isStatusColumn(column.key, column.label)) {
      return _buildStatus(value);
    }
    final bool asDateTime = _columnLooksLikeDateTime(column.key, column.label);
    final String text =
        asDateTime ? formatDynamicSchemaDateTimeCell(value) : _formatValue(value);
    final Widget inner = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 72, maxWidth: 320),
      child: Tooltip(
        message: text,
        child: Text(
          text,
          maxLines: asDateTime ? 1 : 3,
          softWrap: !asDateTime,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, height: 1.35),
        ),
      ),
    );
    return WorkbenchTapToCopy.wrapForSchemaColumn(
      column: column,
      row: row,
      child: inner,
    );
  }

  /// 状态、进度、时间类列不响应「点击复制」。
  static bool columnCopyDisabled(DynamicColumnDef column) {
    if (_isProgressColumn(column.key, column.label)) {
      return true;
    }
    if (_isStatusColumn(column.key, column.label)) {
      return true;
    }
    if (_columnLooksLikeDateTime(column.key, column.label)) {
      return true;
    }
    return false;
  }

  static dynamic _resolveValue(String key, Map<String, dynamic> row) {
    if (row.containsKey(key)) {
      return row[key];
    }
    final lower = key.toLowerCase();
    for (final e in row.entries) {
      if (e.key.toLowerCase() == lower) {
        return e.value;
      }
    }
    return null;
  }

  static bool _isProgressColumn(String key, String label) {
    final k = key.toLowerCase();
    if (k == 'progress' || k.contains('progress')) {
      return true;
    }
    return label.contains('进度');
  }

  static bool _isStatusColumn(String key, String label) {
    final k = key.toLowerCase();
    if (k == 'status' || k.contains('status')) {
      return true;
    }
    return label.contains('状态');
  }

  static Widget _buildProgress(dynamic value) {
    final s = value?.toString().trim() ?? '';
    final percent = s.replaceAll('%', '');
    final n = double.tryParse(percent) ?? 0;
    final v = (n / 100).clamp(0.0, 1.0);
    return SizedBox(
      width: 140,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          LinearProgressIndicator(
            value: v,
            minHeight: 8,
            borderRadius: BorderRadius.circular(999),
          ),
          const SizedBox(height: 4),
          Text(
            s.isEmpty ? '—' : s,
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }

  static Widget _buildStatus(dynamic value) {
    final raw = value?.toString().trim() ?? '';
    final n = value is num ? value.toInt() : int.tryParse(raw);
    if (n == 0 || n == 1) {
      final on = n == 1;
      final color = on ? const Color(0xFF16A34A) : const Color(0xFF64748B);
      final text = on ? '启用' : '停用';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(26),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
        ),
      );
    }
    if (raw.isEmpty) {
      return const Text('—', style: TextStyle(fontSize: 13));
    }
    if (n != null && n != 0 && n != 1) {
      const color = Color(0xFFF59E0B);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withAlpha(26),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '状态 $raw',
          style: const TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
        ),
      );
    }
    final done = raw.contains('完成') || raw.contains('成功');
    final color = done ? const Color(0xFF16A34A) : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        raw,
        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }

  static bool _columnLooksLikeDateTime(String key, String label) {
    final String k = key.toLowerCase();
    final String l = label.toLowerCase();
    return k.contains('updated_at') ||
        k.contains('updatedat') ||
        k.contains('created_at') ||
        k.contains('createdat') ||
        k.contains('time') ||
        l.contains('更新') ||
        l.contains('创建') ||
        l.contains('时间');
  }

  static String _formatValue(dynamic value) {
    if (value == null) {
      return '—';
    }
    final s = value.toString().trim();
    return s.isEmpty ? '—' : s;
  }

  /// 列表单元格统一时间展示：`yyyy-MM-dd HH:mm:ss`（解析失败则回退原文）。
  static String formatDynamicSchemaDateTimeCell(dynamic value) {
    if (value == null) {
      return '—';
    }
    final String s = value.toString().trim();
    if (s.isEmpty) {
      return '—';
    }
    final DateTime? dt = DateTime.tryParse(s);
    if (dt == null) {
      return s;
    }
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  /// 与列表单元格相同的取值与格式化（不含状态/进度等自定义 UI）。
  static String plainTextForColumn(
    DynamicColumnDef column,
    Map<String, dynamic> row,
  ) {
    final dynamic value = _resolveValue(column.key, row);
    if (_columnLooksLikeDateTime(column.key, column.label)) {
      return formatDynamicSchemaDateTimeCell(value);
    }
    return _formatValue(value);
  }
}

/// 工作台表格：点击单元格复制展示文案（状态 / 进度 / 时间列不复制）。
class WorkbenchTapToCopy extends StatelessWidget {
  const WorkbenchTapToCopy({
    super.key,
    required this.child,
    required this.copyText,
  });

  final Widget child;
  final String copyText;

  /// [plain] 去空白后非空且非 `—` 时包一层点击复制。
  static Widget wrapPlainIfCopyable({
    required String plain,
    required Widget child,
  }) {
    final String t = plain.trim();
    if (t.isEmpty || t == '—') {
      return child;
    }
    return WorkbenchTapToCopy(copyText: t, child: child);
  }

  /// 与 [DynamicSchemaTableCell] 相同的列排除规则。
  static Widget wrapForSchemaColumn({
    required DynamicColumnDef column,
    required Map<String, dynamic> row,
    required Widget child,
  }) {
    if (DynamicSchemaTableCell.columnCopyDisabled(column)) {
      return child;
    }
    return wrapPlainIfCopyable(
      plain: DynamicSchemaTableCell.plainTextForColumn(column, row),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final String t = copyText.trim();
    if (t.isEmpty) {
      return child;
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () async {
          final bool ok = await tryCopyPlainText(t);
          if (!ok) {
            AppNotice.errorRoot(
              '复制失败，请手动复制。Web 在 HTTP 下剪贴板受限，生产环境请使用 HTTPS',
            );
            return;
          }
          AppNotice.successRoot('已复制');
        },
        child: Tooltip(
          message: '点击复制',
          child: child,
        ),
      ),
    );
  }
}
