// ignore_for_file: prefer_const_constructors, use_build_context_synchronously, deprecated_member_use, unused_element, unused_element_parameter

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/api/server_api.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/config/api_config.dart';
import '../../../core/layout/app_breakpoints.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/presentation/app_notice.dart';
import '../../../core/platform/clipboard_copy.dart';
import '../../../core/platform/open_url_in_new_tab.dart';
import '../../auth/domain/auth_repository.dart';
import '../../shared/domain/dynamic_list_fields.dart';
import '../../shared/domain/real_module_repository.dart';
import '../../shared/presentation/admin_table_surface.dart';
import '../../shared/presentation/dynamic_schema_table.dart';
import '../../shared/presentation/link_router_status.dart';
import '../../shared/presentation/site_file_upload_helper.dart';
import '../../shared/presentation/link_router_table_style.dart';
import '../../shared/presentation/workbench_list_widgets.dart';
import '../../shared/presentation/highlight_html_code_field.dart';
import '../../shared/presentation/page_widgets.dart';
import '../../dashboard/presentation/admin_layout_scope.dart';
import '../domain/domain_batch_add_store.dart';

final ScrollBehavior _desktopDragScrollBehavior =
    const MaterialScrollBehavior().copyWith(
  dragDevices: <PointerDeviceKind>{
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.unknown,
  },
);

void _popOrGoList(BuildContext context, String listPath) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(listPath);
  }
}

/// 站群内容库客户端分页总页数（无数据时为 1，便于分页条展示）。
int _contentLibraryClientTotalPages(int itemCount, int pageSize) {
  if (pageSize < 1) {
    return 1;
  }
  if (itemCount <= 0) {
    return 1;
  }
  return (itemCount - 1) ~/ pageSize + 1;
}

/// 当前页数据切片（[page] 为 1-based）。
List<T> _contentLibraryClientPageSlice<T>(
  List<T> items,
  int page,
  int pageSize,
) {
  if (items.isEmpty || pageSize < 1) {
    return <T>[];
  }
  final int tp = _contentLibraryClientTotalPages(items.length, pageSize);
  final int p = page.clamp(1, tp);
  final int start = (p - 1) * pageSize;
  if (start >= items.length) {
    return <T>[];
  }
  final int end = math.min(start + pageSize, items.length);
  return items.sublist(start, end);
}

/// 链接路由表头：接口常返回英文 [field_name]，按列 key 统一为中文显示。
String _linkRouterFieldLabelZh(String key, String serverLabel) {
  final String lower = key.trim().toLowerCase();
  const Map<String, String> zh = <String, String>{
    'id': 'ID',
    'root': '根域名',
    'host': '主机',
    'class': '分类',
    'item': '项目',
    'meta': '元信息',
    'tmpl': '模板',
    'link': '链接',
    'status': '状态',
    'updated_at': '更新时间',
    'created_at': '创建时间',
    'domain': '域名',
    'updatedat': '更新时间',
    'createdat': '创建时间',
  };
  final String? t = zh[lower];
  if (t != null) {
    return t;
  }
  return serverLabel;
}

/// 链接路由中默认可变长文本列：按内容测宽、单行不换行（可被接口 `auto_width` 覆盖）。
bool _linkRouterDefaultAutoWidthKey(String key) {
  switch (key.trim().toLowerCase()) {
    case 'host':
    case 'meta':
    case 'link':
    case 'domain':
    case 'root':
    case 'tmpl':
    case 'class':
    case 'item':
      return true;
    default:
      return false;
  }
}

double _linkRouterMeasureTextWidth(String text, TextStyle style) {
  final String t = text.isEmpty ? ' ' : text;
  final TextPainter tp = TextPainter(
    text: TextSpan(text: t, style: style),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout(minWidth: 0, maxWidth: double.infinity);
  return tp.size.width;
}

/// 为 [autoWidth] 列计算统一列宽（表头与各行的最大值 + 内边距）。
Map<String, double> _linkRouterComputeAutoColumnWidths({
  required List<DynamicColumnDef> columns,
  required List<Map<String, dynamic>> rows,
  required String Function(DynamicColumnDef c, Map<String, dynamic> row)
      plainTextForMeasure,
}) {
  const TextStyle cellStyle = TextStyle(fontSize: 12, height: 1.35);
  final Map<String, double> out = <String, double>{};
  for (final DynamicColumnDef c in columns) {
    if (!c.autoWidth) {
      continue;
    }
    double w = _linkRouterMeasureTextWidth(
      c.label,
      LinkRouterTableStyle.headingTextStyle,
    );
    for (final Map<String, dynamic> row in rows) {
      final String cell = plainTextForMeasure(c, row);
      final String display = cell.isEmpty ? '-' : cell;
      w = math.max(
        w,
        _linkRouterMeasureTextWidth(display, cellStyle),
      );
    }
    out[c.key] = (w + 28).clamp(72.0, 720.0);
  }
  return out;
}

List<DynamicColumnDef> _mapLinkRouterColumnLabelsToZh(
  List<DynamicColumnDef> list,
) {
  return list
      .map(
        (DynamicColumnDef c) => DynamicColumnDef(
          key: c.key,
          label: _linkRouterFieldLabelZh(c.key, c.label),
          autoWidth: c.autoWidth || _linkRouterDefaultAutoWidthKey(c.key),
        ),
      )
      .toList();
}

String _pageInfoFieldLabelZh(String key, String serverLabel) {
  final String lower = key.trim().toLowerCase();
  const Map<String, String> zh = <String, String>{
    'id': 'ID',
    'link': '链接',
    'title': '标题',
    'meta': '元信息',
    'meta_data': '元信息',
    'metadata': '元信息',
    'thumbnail': '主图',
    'thumbnail_path': '主图',
    'updated_at': '更新时间',
    'created_at': '创建时间',
    'updatedat': '更新时间',
    'createdat': '创建时间',
    'status': '状态',
  };
  final String? t = zh[lower];
  if (t != null) {
    return t;
  }
  return serverLabel;
}

List<DynamicColumnDef> _mapPageInfoColumnLabelsToZh(
  List<DynamicColumnDef> list,
) {
  return list
      .map(
        (DynamicColumnDef c) => DynamicColumnDef(
          key: c.key,
          label: _pageInfoFieldLabelZh(c.key, c.label),
          autoWidth: c.autoWidth,
        ),
      )
      .toList();
}

/// 图一：列表/列显隐入口——左侧两枚圆角小方框，右侧每行三条短横线。
class _LinkRouterListConfigGlyphPainter extends CustomPainter {
  const _LinkRouterListConfigGlyphPainter({
    this.color = const Color(0xFF5D72ED),
  });

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final double s = size.shortestSide;
    final double box = s * 0.24;
    final double left = s * 0.05;
    final double vGap = s * 0.09;
    final RRect a = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, s * 0.13, box, box),
      const Radius.circular(1.4),
    );
    final RRect b = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, s * 0.13 + box + vGap, box, box),
      const Radius.circular(1.4),
    );
    canvas.drawRRect(a, stroke);
    canvas.drawRRect(b, stroke);
    final double lineLeft = left + box + s * 0.1;
    final double w = s * 0.52;
    final double d = box / 2.1;
    for (int row = 0; row < 2; row++) {
      final double yBase = s * 0.13 + row * (box + vGap) + d * 0.32;
      for (int i = 0; i < 3; i++) {
        final double y = yBase + i * d * 0.52;
        canvas.drawLine(Offset(lineLeft, y), Offset(lineLeft + w, y), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LinkRouterToolbarIconShell extends StatelessWidget {
  const _LinkRouterToolbarIconShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFFD6DEEB)),
      ),
      child: Center(child: child),
    );
  }
}

class _LinkRouterColumnConfigIconButton extends StatelessWidget {
  const _LinkRouterColumnConfigIconButton(
      {required this.onPressed, this.tooltip = '自定义显示列'});

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(4),
          child: _LinkRouterToolbarIconShell(
            child: CustomPaint(
              size: const Size(18, 18),
              painter: const _LinkRouterListConfigGlyphPainter(),
            ),
          ),
        ),
      ),
    );
  }
}

/// 排序：与列配置同尺寸白底方钮；蓝色箭头表示当前为升序/降序，菜单内可选升序/降序（创建时间）。
class _LinkRouterSortOrderMenuButton extends StatelessWidget {
  const _LinkRouterSortOrderMenuButton({
    required this.sortDesc,
    required this.onOrderSelected,
  });

  final bool sortDesc;
  final ValueChanged<String> onOrderSelected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '排序（创建时间）',
      child: Material(
        type: MaterialType.transparency,
        child: PopupMenuButton<String>(
          offset: const Offset(0, 40),
          color: Colors.white,
          surfaceTintColor: Colors.white,
          tooltip: '',
          child: _LinkRouterToolbarIconShell(
            child: Icon(
              sortDesc ? Icons.south : Icons.north,
              size: 20,
              color: const Color(0xFF5D72ED),
            ),
          ),
          onSelected: onOrderSelected,
          itemBuilder: (BuildContext context) {
            return <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: 'ASC',
                child: Row(
                  children: <Widget>[
                    if (!sortDesc)
                      const Icon(
                        Icons.check,
                        size: 18,
                        color: Color(0xFF5269F3),
                      )
                    else
                      const SizedBox(width: 18),
                    const SizedBox(width: 8),
                    const Text('升序（创建时间）'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'DESC',
                child: Row(
                  children: <Widget>[
                    if (sortDesc)
                      const Icon(
                        Icons.check,
                        size: 18,
                        color: Color(0xFF5269F3),
                      )
                    else
                      const SizedBox(width: 18),
                    const SizedBox(width: 8),
                    const Text('降序（创建时间）'),
                  ],
                ),
              ),
            ];
          },
        ),
      ),
    );
  }
}

/// 与链接路由页「查询」主按钮一致：弹窗在壳层 [Theme] 下须显式使用，否则 [FilledButton] 会走全局 [ColorScheme.primary] 偏灰。
ButtonStyle _linkRouterWorkbenchPrimaryFilledStyle() {
  return ButtonStyle(
    shape: WidgetStateProperty.all(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
      ),
    ),
    minimumSize: WidgetStateProperty.all(
      Size(0, AppConstants.workbenchFilledButtonHeight),
    ),
    maximumSize: WidgetStateProperty.all(
      Size(double.infinity, AppConstants.workbenchFilledButtonHeight),
    ),
    padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(horizontal: 12, vertical: 0),
    ),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    foregroundColor: const WidgetStatePropertyAll(Colors.white),
    backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
    shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    elevation: const WidgetStatePropertyAll(0),
    backgroundBuilder:
        (BuildContext context, Set<WidgetState> states, Widget? child) {
      return Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              Color(0xFF8684F6),
              Color(0xFF7485F5),
              Color(0xFF5269F3),
            ],
          ),
        ),
        child: child,
      );
    },
  );
}

class _LinkColumnConfigResult {
  const _LinkColumnConfigResult(this.order, this.visible);

  final List<String> order;
  final Map<String, bool> visible;
}

/// 浅色「自定义显示列」：白底、拖拽排序、确定/取消；修改仅在点「确定」后生效。
class _LinkRouterColumnConfigDialog extends StatefulWidget {
  const _LinkRouterColumnConfigDialog({
    required this.columns,
    required this.initialOrder,
    required this.initialVisible,
  });

  final List<DynamicColumnDef> columns;
  final List<String> initialOrder;
  final Map<String, bool> initialVisible;

  @override
  State<_LinkRouterColumnConfigDialog> createState() =>
      _LinkRouterColumnConfigDialogState();
}

class _LinkRouterColumnConfigDialogState
    extends State<_LinkRouterColumnConfigDialog> {
  static const Color _kSurface = Color(0xFFFFFFFF);
  static const Color _kText = Color(0xFF0F172A);
  static const Color _kHint = Color(0xFFEA580C);
  static const Color _kRowFill = Color(0xFFFFFFFF);
  static const Color _kBorder = Color(0xFFE2E8F0);
  static const Color _kMutBorder = Color(0xFFCBD5E1);
  static const Color _kMutedIcon = Color(0xFF94A3B8);

  late List<String> _order;
  late Map<String, bool> _vis;

  @override
  void initState() {
    super.initState();
    _order = List<String>.from(widget.initialOrder);
    _vis = Map<String, bool>.from(widget.initialVisible);
  }

  String _label(String key) {
    for (final DynamicColumnDef c in widget.columns) {
      if (c.key == key) {
        return c.label;
      }
    }
    return key;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _kSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: const BorderSide(color: _kBorder, width: 1),
      ),
      child: SizedBox(
        width: 400,
        height: 500,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 4, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 0, 4),
                child: Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        '自定义显示列',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _kText,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop<void>(null),
                      style: IconButton.styleFrom(foregroundColor: _kText),
                      icon: const Icon(Icons.close, size: 22),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  '注：可手动拖拽排序',
                  style: TextStyle(
                    color: _kHint,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
              ),
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                  buildDefaultDragHandles: false,
                  itemCount: _order.length,
                  onReorder: (int oldI, int newI) {
                    setState(() {
                      if (oldI < newI) {
                        newI -= 1;
                      }
                      final String k = _order.removeAt(oldI);
                      _order.insert(newI, k);
                    });
                  },
                  itemBuilder: (BuildContext context, int i) {
                    final String k = _order[i];
                    return Material(
                      key: ValueKey<String>(k),
                      color: Colors.transparent,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          color: _kRowFill,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: _kBorder),
                        ),
                        child: Row(
                          children: <Widget>[
                            Checkbox(
                              value: _vis[k] != false,
                              onChanged: (bool? v) {
                                if (v == null) {
                                  return;
                                }
                                if (!v) {
                                  int n = 0;
                                  for (final DynamicColumnDef c
                                      in widget.columns) {
                                    final bool cur = c.key == k
                                        ? false
                                        : (_vis[c.key] != false);
                                    if (cur) {
                                      n++;
                                    }
                                  }
                                  if (n < 1) {
                                    return;
                                  }
                                }
                                setState(() {
                                  _vis[k] = v;
                                });
                              },
                              activeColor: const Color(0xFF5269F3),
                              checkColor: Colors.white,
                              side: const BorderSide(
                                color: _kMutBorder,
                                width: 1,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                _label(k),
                                style: const TextStyle(
                                  color: _kText,
                                  fontSize: 14,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.fromLTRB(4, 0, 8, 0),
                                child: Icon(
                                  Icons.drag_indicator,
                                  color: _kMutedIcon,
                                  size: 22,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop<void>(null),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF64748B),
                        side: const BorderSide(color: _kBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                      ),
                      child: const Text('取消'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      style: _linkRouterWorkbenchPrimaryFilledStyle().copyWith(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        ),
                      ),
                      onPressed: () {
                        int onCount = 0;
                        for (final DynamicColumnDef c in widget.columns) {
                          if (_vis[c.key] != false) {
                            onCount++;
                          }
                        }
                        if (onCount < 1) {
                          AppNotice.showAuto(context, '请至少保留一列');
                          return;
                        }
                        Navigator.of(context).pop(
                          _LinkColumnConfigResult(
                            _order,
                            _vis,
                          ),
                        );
                      },
                      child: const Text('确定'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 紧凑列表 [DataTable] 表头行高；空表占位 [Stack] 的 [Positioned.top] 须与此一致。

/// 顶栏返回按钮：浅灰圆形底 + 深色箭头（与内容区顶栏常见样式一致）。
class _TitleLeadingBackChip extends StatelessWidget {
  const _TitleLeadingBackChip({
    required this.onPressed,
    this.tooltip = '返回列表',
  });

  final VoidCallback onPressed;
  final String tooltip;

  static const double _d = 36;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          child: Ink(
            width: _d,
            height: _d,
            decoration: const BoxDecoration(shape: BoxShape.circle),
            child: const Center(
              child: Icon(
                Icons.arrow_back_ios_new,
                size: 16,
                color: Color(0xFF334155),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditableTextItem {
  _EditableTextItem({
    this.id,
    this.order = 0,
    required this.controller,
  });

  final int? id;
  final int order;
  final TextEditingController controller;
}

class _NamedOption {
  const _NamedOption({
    required this.id,
    required this.title,
  });

  final int id;
  final String title;
}

String _buildAssetUrl(String rawPath) {
  final String path = rawPath.trim();
  if (path.isEmpty) {
    return '';
  }
  if (path.startsWith('http://') || path.startsWith('https://')) {
    return path;
  }
  final String base = ApiConfig.baseUrl;
  if (path.startsWith('/')) {
    return '$base$path';
  }
  return '$base/$path';
}

/// 文件库顶栏「按后缀筛选」与高级搜索「扩展名」下拉：图片类型 + 静态类型（小写、不含点）。
const List<String> _kFileLibraryFilterExtensionCodes = <String>[
  'png',
  'jpeg',
  'jpg',
  'gif',
  'webp',
  'svg',
  'css',
  'js',
  'json',
  'woff',
  'woff2',
  'ttf',
  'otf',
  'map',
  'txt',
];

bool _workbenchFileExtensionIsImage(String extension) {
  switch (extension.toLowerCase().replaceFirst('.', '')) {
    case 'jpg':
    case 'jpeg':
    case 'png':
    case 'gif':
    case 'webp':
    case 'svg':
    case 'bmp':
    case 'ico':
      return true;
    default:
      return false;
  }
}

/// 文件库列表/卡片：图片显示缩略图；常见静态类型用色块字标；其它非图扩展名用通用文件图标。
Widget _workbenchFileTypeChip({
  required double size,
  required String label,
  required Color background,
  Color foreground = Colors.white,
  Color? borderColor,
  double borderWidth = 0,
}) {
  return Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 2),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      color: background,
      border: borderColor == null || borderWidth <= 0
          ? null
          : Border.all(color: borderColor, width: borderWidth),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w800,
          fontSize: 12,
          height: 1,
        ),
      ),
    ),
  );
}

Widget _workbenchFileListThumbnail({
  required Map<String, dynamic> row,
  required String extension,
  double size = 44,
}) {
  final String ext = extension.toLowerCase().replaceFirst('.', '');
  if (_workbenchFileExtensionIsImage(ext)) {
    final String path = '${row['link'] ?? row['path'] ?? ''}'.trim();
    final String url = _buildAssetUrl(path);
    if (url.isEmpty) {
      return Icon(
        Icons.image_not_supported_outlined,
        size: size * 0.55,
        color: const Color(0xFF94A3B8),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(
          Icons.broken_image_outlined,
          size: size * 0.55,
          color: const Color(0xFF94A3B8),
        ),
      ),
    );
  }
  if (ext == 'css') {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFF264DE4), Color(0xFF2965F1)],
        ),
      ),
      child: const Text(
        'CSS',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 12,
          height: 1,
        ),
      ),
    );
  }
  if (ext == 'js' || ext == 'mjs' || ext == 'cjs') {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: const Color(0xFF0F172A),
        border: Border.all(color: const Color(0xFFF7DF1E), width: 2),
      ),
      child: Text(
        ext == 'js' ? 'JS' : ext.toUpperCase(),
        style: const TextStyle(
          color: Color(0xFFF7DF1E),
          fontWeight: FontWeight.w800,
          fontSize: 13,
          height: 1,
        ),
      ),
    );
  }
  if (ext == 'json') {
    return _workbenchFileTypeChip(
      size: size,
      label: 'JSON',
      background: const Color(0xFF1E293B),
      borderColor: const Color(0xFFFBBF24),
      borderWidth: 2,
    );
  }
  if (ext == 'woff' || ext == 'woff2') {
    return _workbenchFileTypeChip(
      size: size,
      label: ext == 'woff2' ? 'WOFF2' : 'WOFF',
      background: const Color(0xFF7C3AED),
    );
  }
  if (ext == 'ttf') {
    return _workbenchFileTypeChip(
      size: size,
      label: 'TTF',
      background: const Color(0xFF0369A1),
    );
  }
  if (ext == 'otf') {
    return _workbenchFileTypeChip(
      size: size,
      label: 'OTF',
      background: const Color(0xFF0D9488),
    );
  }
  if (ext == 'map') {
    return _workbenchFileTypeChip(
      size: size,
      label: 'MAP',
      background: const Color(0xFF4B5563),
      borderColor: const Color(0xFF22D3EE),
      borderWidth: 1.5,
    );
  }
  if (ext == 'txt') {
    return _workbenchFileTypeChip(
      size: size,
      label: 'TXT',
      background: const Color(0xFF64748B),
    );
  }
  return Icon(
    Icons.insert_drive_file_outlined,
    size: size * 0.58,
    color: const Color(0xFF64748B),
  );
}

/// 模板「类型」展示文案（列表、编辑器、预览卡片共用）。
String _normalizeTemplateTypeLabel(String raw) {
  final String v = raw.trim().toLowerCase();
  if (v.isEmpty) {
    return '';
  }
  if (v == '首页' ||
      v == 'index' ||
      v == 'home' ||
      v == 'homepage' ||
      v == '首页-index') {
    return '首页';
  }
  if (v == '列表页' || v == 'list' || v == '列表页-list') {
    return '列表页';
  }
  if (v == '详情页' ||
      v == 'detail' ||
      v == 'details' ||
      v == '详情页-detail') {
    return '详情页';
  }
  if (v == '支持页' || v == 'support') {
    return '列表页';
  }
  if (v == '政策页' || v == 'policy' || v == 'privacy') {
    return '详情页';
  }
  return raw.trim();
}

/// 模板类型统一为接口枚举：`index` / `list` / `detail`。
String _templateTypeToApi(String raw) {
  final String v = raw.trim().toLowerCase();
  if (v.isEmpty) {
    return 'index';
  }
  if (v == 'index' ||
      v == '首页' ||
      v == 'home' ||
      v == 'homepage' ||
      v.contains('index')) {
    return 'index';
  }
  if (v == 'list' || v == '列表页' || v.contains('list')) {
    return 'list';
  }
  if (v == 'detail' ||
      v == '详情页' ||
      v == 'details' ||
      v.contains('detail')) {
    return 'detail';
  }
  if (v == 'support' || v == '支持页') {
    return 'list';
  }
  if (v == 'policy' || v == 'privacy' || v == '政策页') {
    return 'detail';
  }
  return 'index';
}

/// 页面模块 `type`：接口为 `support` / `policy` / `page`；兼容历史 `index` / `list` / `detail`。
String _normalizeSitePageModuleType(String raw) {
  final String v = raw.trim().toLowerCase();
  switch (v) {
    case 'support':
    case 'policy':
    case 'page':
      return v;
    case 'index':
      return 'page';
    case 'list':
      return 'support';
    case 'detail':
      return 'policy';
    default:
      return v;
  }
}

String _uploadDirFromClass(_NamedOption item) {
  final String title = item.title.trim();
  if (title.isEmpty) {
    return '/images';
  }
  final String normalized = title
      .replaceAll('\\', '/')
      .replaceAll(RegExp(r'/+'), '/')
      .replaceAll(RegExp(r'^/+|/+$'), '');
  if (normalized.isEmpty) {
    return '/images';
  }
  return '/$normalized';
}

/// 页面信息列表专用：勾选 + 固定列 ID / 链接 / 主图 / 标题 / Meta / 更新时间 / 操作。
class _PageInfoCompactTable extends StatelessWidget {
  const _PageInfoCompactTable({
    required this.rows,
    required this.selectedIds,
    required this.onSelectAll,
    required this.onRowSelectionChanged,
    required this.onDetail,
  });

  final List<Map<String, dynamic>> rows;
  final Set<int> selectedIds;
  final ValueChanged<bool?> onSelectAll;
  final void Function(int id, bool? selected) onRowSelectionChanged;
  final void Function(Map<String, dynamic> row) onDetail;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isEmpty = rows.isEmpty;
        final bool allSelected = rows.isNotEmpty &&
            rows.every((Map<String, dynamic> r) {
              final int? id = r['id'] as int?;
              return id != null && selectedIds.contains(id);
            });
        final bool partiallySelected = selectedIds.isNotEmpty && !allSelected;
        if (isEmpty) {
          final double bodyHeight =
              constraints.maxHeight.isFinite ? constraints.maxHeight : 280;
          return AdminTableSurface(
            borderRadius: 4,
            showBorder: false,
            child: Scrollbar(
              child: SizedBox(
                height: bodyHeight,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: <Widget>[
                    Positioned.fill(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints:
                              BoxConstraints(minWidth: constraints.maxWidth),
                          child: DataTable(
                            headingRowHeight: LinkRouterTableStyle.headerHeight,
                            headingRowColor: WidgetStateProperty.all(
                              LinkRouterTableStyle.headingRowColor,
                            ),
                            border: null,
                            horizontalMargin:
                                LinkRouterTableStyle.horizontalMargin,
                            checkboxHorizontalMargin:
                                LinkRouterTableStyle.checkboxHorizontalMargin,
                            columnSpacing: LinkRouterTableStyle.columnSpacing,
                            dataRowMinHeight:
                                LinkRouterTableStyle.dataRowHeight,
                            dataRowMaxHeight:
                                LinkRouterTableStyle.dataRowHeight,
                            headingTextStyle:
                                LinkRouterTableStyle.headingTextStyle,
                            // 首列为交互 Checkbox，无法与后续列合并为单个 const 列表。
                            // ignore: prefer_const_literals_to_create_immutables
                            columns: [
                              DataColumn(
                                label: workbenchListCheckboxRail(
                                  context,
                                  height: LinkRouterTableStyle.headerHeight,
                                  activeFillColor: const Color(0xFF5D72ED),
                                  checkbox: const Checkbox(
                                    tristate: true,
                                    value: false,
                                    onChanged: null,
                                  ),
                                ),
                              ),
                              ...const <DataColumn>[
                                DataColumn(label: Text('ID')),
                                DataColumn(label: Text('链接')),
                                DataColumn(label: Text('主图')),
                                DataColumn(label: Text('标题')),
                                DataColumn(label: Text('Meta')),
                                DataColumn(label: Text('更新时间')),
                                DataColumn(label: Text('操作')),
                              ],
                            ],
                            rows: const <DataRow>[],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: LinkRouterTableStyle.headerHeight,
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: Text(
                            '暂无数据',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: const Color(0xFF64748B),
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return AdminTableSurface(
          borderRadius: 4,
          showBorder: false,
          child: Scrollbar(
            child: SingleChildScrollView(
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
                    columns: [
                      DataColumn(
                        label: workbenchListCheckboxRail(
                          context,
                          height: LinkRouterTableStyle.headerHeight,
                          activeFillColor: const Color(0xFF5D72ED),
                          checkbox: Checkbox(
                            tristate: true,
                            value: allSelected
                                ? true
                                : (partiallySelected ? null : false),
                            onChanged: rows.isEmpty
                                ? null
                                : (bool? v) => onSelectAll(v),
                          ),
                        ),
                      ),
                      ...const <DataColumn>[
                        DataColumn(label: Text('ID')),
                        DataColumn(label: Text('链接')),
                        DataColumn(label: Text('主图')),
                        DataColumn(label: Text('标题')),
                        DataColumn(label: Text('Meta')),
                        DataColumn(label: Text('更新时间')),
                        DataColumn(label: Text('操作')),
                      ],
                    ],
                    rows: <DataRow>[
                      for (var i = 0; i < rows.length; i++)
                        DataRow(
                          cells: <DataCell>[
                            DataCell(
                              workbenchListCheckboxRail(
                                context,
                                height: LinkRouterTableStyle.dataRowHeight,
                                activeFillColor: const Color(0xFF5D72ED),
                                checkbox: Checkbox(
                                  value: selectedIds.contains(
                                    rows[i]['id'] as int?,
                                  ),
                                  onChanged: (bool? value) {
                                    final int? id = rows[i]['id'] as int?;
                                    if (id == null) {
                                      return;
                                    }
                                    onRowSelectionChanged(id, value);
                                  },
                                ),
                              ),
                            ),
                            DataCell(
                              WorkbenchTapToCopy.wrapPlainIfCopyable(
                                plain: '${rows[i]['id']}',
                                child: Text('${rows[i]['id']}'),
                              ),
                            ),
                            DataCell(
                              WorkbenchTapToCopy.wrapPlainIfCopyable(
                                plain: '${rows[i]['link']}',
                                child: SizedBox(
                                  width: 260,
                                  child: Text(
                                    '${rows[i]['link']}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                            DataCell(
                              WorkbenchTapToCopy.wrapPlainIfCopyable(
                                plain:
                                    '${rows[i]['thumbnail_path'] ?? ''}'.trim(),
                                child: _PageThumbCell(
                                  path:
                                      '${rows[i]['thumbnail_path'] ?? ''}',
                                ),
                              ),
                            ),
                            DataCell(
                              WorkbenchTapToCopy.wrapPlainIfCopyable(
                                plain: '${rows[i]['title']}',
                                child: SizedBox(
                                  width: 160,
                                  child: Text(
                                    '${rows[i]['title']}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                            DataCell(
                              WorkbenchTapToCopy.wrapPlainIfCopyable(
                                plain: '${rows[i]['meta'] ?? ''}',
                                child: SizedBox(
                                  width: 150,
                                  child: Text(
                                    '${rows[i]['meta'] ?? ''}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                            DataCell(Text('${rows[i]['updated_at'] ?? ''}')),
                            DataCell(
                              FilledButton.tonal(
                                onPressed: () => onDetail(rows[i]),
                                child: const Text('查看详情'),
                              ),
                            ),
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

/// 链接路由列表：与 [ _PageInfoCompactTable ] 相同的 DataTable 表头/斑马纹/滚动容器，保留勾选与动态列。
class _LinkRouterCompactTable extends StatelessWidget {
  const _LinkRouterCompactTable({
    required this.columns,
    required this.rows,
    required this.selectedIds,
    required this.onSelectAll,
    required this.onRowSelectionChanged,
    required this.cellBuilder,
    required this.plainTextForMeasure,
    required this.onEditRow,
    required this.onDeleteRow,
  });

  final List<DynamicColumnDef> columns;
  final List<Map<String, dynamic>> rows;
  final Set<int> selectedIds;
  final ValueChanged<bool?> onSelectAll;
  final void Function(int id, bool? selected) onRowSelectionChanged;
  final Widget Function(DynamicColumnDef c, Map<String, dynamic> row)
      cellBuilder;
  /// 与单元格展示一致的纯文本，用于 [DynamicColumnDef.autoWidth] 列宽测量。
  final String Function(DynamicColumnDef c, Map<String, dynamic> row)
      plainTextForMeasure;
  final void Function(Map<String, dynamic> row) onEditRow;
  final void Function(Map<String, dynamic> row) onDeleteRow;

  static Widget _wrapCell(
    DynamicColumnDef c,
    Widget child,
    Map<String, double> autoWidths,
  ) {
    if (c.autoWidth) {
      final double? w = autoWidths[c.key];
      if (w != null) {
        return SizedBox(
          width: w,
          child: Align(
            alignment: Alignment.centerLeft,
            child: child,
          ),
        );
      }
    }
    final String k = c.key.toLowerCase();
    if (k == 'class' || k == 'item') {
      return SizedBox(width: 150, child: child);
    }
    if (k == 'host' || k == 'tmpl') {
      return SizedBox(width: 120, child: child);
    }
    if (k == 'meta') {
      return SizedBox(width: 90, child: child);
    }
    if (k == 'domain' || k == 'root') {
      return SizedBox(width: 110, child: child);
    }
    if (k == 'id') {
      return SizedBox(width: 56, child: child);
    }
    return child;
  }

  static double _estimatedColumnWidth(
    DynamicColumnDef c,
    Map<String, double> autoWidths,
  ) {
    if (c.autoWidth) {
      return autoWidths[c.key] ?? 100;
    }
    final String k = c.key.toLowerCase();
    if (k == 'id') return 56;
    if (k == 'link') return 360;
    if (k == 'class' || k == 'item') return 150;
    if (k == 'host' || k == 'tmpl') return 120;
    if (k == 'domain' || k == 'root') return 110;
    if (k == 'meta') return 90;
    if (k == 'status') return 90;
    if (k.contains('created') || k.contains('updated')) return 130;
    return 100;
  }

  /// 操作列固定宽度，与 [DataTable] 行高对齐（供侧栏 [ _LinkRouterStickyActionColumn ] 使用）。
  static const double kActionColumnWidth = 100;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isEmpty = rows.isEmpty;
        final bool allSelected = rows.isNotEmpty &&
            rows.every((Map<String, dynamic> r) {
              final int? id = r['id'] as int?;
              return id != null && selectedIds.contains(id);
            });
        final bool partiallySelected = selectedIds.isNotEmpty && !allSelected;

        final Map<String, double> autoColW = _linkRouterComputeAutoColumnWidths(
          columns: columns,
          rows: rows,
          plainTextForMeasure: plainTextForMeasure,
        );

        final List<DataColumn> dataTableColumns = <DataColumn>[
          DataColumn(
            label: workbenchListCheckboxRail(
              context,
              height: LinkRouterTableStyle.headerHeight,
              activeFillColor: const Color(0xFF5D72ED),
              checkbox: Checkbox(
                tristate: true,
                value: isEmpty
                    ? false
                    : (allSelected ? true : (partiallySelected ? null : false)),
                onChanged: isEmpty ? null : (bool? v) => onSelectAll(v),
              ),
            ),
          ),
          ...columns.map(
            (DynamicColumnDef c) => DataColumn(label: Text(c.label)),
          ),
        ];

        // 可滚动区列宽估算（不含固定「操作」列）
        final double estimatedDataWidth = columns
                .map(
                  (DynamicColumnDef c) =>
                      _estimatedColumnWidth(c, autoColW),
                )
                .fold<double>(0, (sum, w) => sum + w) +
            kWorkbenchCheckboxRailWidth;
        const double baseColumnSpacing = 14;
        final int spacingSlots = math.max(dataTableColumns.length - 1, 1);
        final double viewWidth =
            constraints.hasBoundedWidth ? constraints.maxWidth : 800;
        // 给固定操作列与左表之间预留安全间距，避免最后一列被右侧遮挡却无法横向滚动。
        final double leftViewport =
            math.max(0, viewWidth - kActionColumnWidth - 12);
        final double extraSpace = leftViewport -
            estimatedDataWidth -
            (baseColumnSpacing * spacingSlots) -
            16;
        final double resolvedColumnSpacing = baseColumnSpacing +
            (extraSpace > 0 ? (extraSpace / spacingSlots) : 0);
        final double leftMinWidth = math.max(estimatedDataWidth, leftViewport);

        Widget dataTableView({required List<DataRow> dataRows}) {
          return DataTable(
            headingRowHeight: LinkRouterTableStyle.headerHeight,
            headingRowColor: WidgetStateProperty.all(
              LinkRouterTableStyle.headingRowColor,
            ),
            border: null,
            horizontalMargin: LinkRouterTableStyle.horizontalMargin,
            checkboxHorizontalMargin:
                LinkRouterTableStyle.checkboxHorizontalMargin,
            columnSpacing: resolvedColumnSpacing,
            dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
            dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
            headingTextStyle: LinkRouterTableStyle.headingTextStyle,
            columns: dataTableColumns,
            rows: dataRows,
          );
        }

        final Widget opColumnRaw = _LinkRouterStickyActionColumn(
          tableHeaderHeight: LinkRouterTableStyle.headerHeight,
          dataRowHeight: LinkRouterTableStyle.dataRowHeight,
          rowCount: rows.length,
          rows: rows,
          onEditRow: onEditRow,
          onDeleteRow: onDeleteRow,
          scrollable: false,
        );

        if (isEmpty) {
          final double bodyHeight =
              constraints.maxHeight.isFinite ? constraints.maxHeight : 280;
          return AdminTableSurface(
            borderRadius: 0,
            showBorder: false,
            child: SizedBox(
              height: bodyHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: <Widget>[
                        Positioned.fill(
                          child: ScrollConfiguration(
                            behavior: _desktopDragScrollBehavior,
                            child: Scrollbar(
                              thumbVisibility: true,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: leftMinWidth,
                                  ),
                                  child: dataTableView(
                                    dataRows: const <DataRow>[],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: LinkRouterTableStyle.headerHeight,
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: IgnorePointer(
                            child: Center(
                              child: Text(
                                '暂无数据',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: const Color(0xFF64748B),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  opColumnRaw,
                ],
              ),
            ),
          );
        }

        final double linkRouterTableBodyHeight =
            LinkRouterTableStyle.headerHeight +
                LinkRouterTableStyle.dataRowHeight * rows.length;
        final Widget opColumnFixed = SizedBox(
          height: linkRouterTableBodyHeight,
          child: opColumnRaw,
        );

        final bool boundedTableHeight =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0;
        final Widget wideTableRow = ScrollConfiguration(
          behavior: _desktopDragScrollBehavior,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints inner) {
                    final double effectiveLeft = math.max(0, inner.maxWidth);
                    final double extraSpaceInner = effectiveLeft -
                        estimatedDataWidth -
                        (baseColumnSpacing * spacingSlots) -
                        16;
                    final double spacingInner = baseColumnSpacing +
                        (extraSpaceInner > 0
                            ? (extraSpaceInner / spacingSlots)
                            : 0);
                    final double minWidthInner =
                        math.max(estimatedDataWidth, effectiveLeft);
                    return Scrollbar(
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(minWidth: minWidthInner),
                          child: DataTable(
                            headingRowHeight: LinkRouterTableStyle.headerHeight,
                            headingRowColor: WidgetStateProperty.all(
                              LinkRouterTableStyle.headingRowColor,
                            ),
                            border: null,
                            horizontalMargin:
                                LinkRouterTableStyle.horizontalMargin,
                            checkboxHorizontalMargin:
                                LinkRouterTableStyle.checkboxHorizontalMargin,
                            columnSpacing: spacingInner,
                            dataRowMinHeight:
                                LinkRouterTableStyle.dataRowHeight,
                            dataRowMaxHeight:
                                LinkRouterTableStyle.dataRowHeight,
                            headingTextStyle:
                                LinkRouterTableStyle.headingTextStyle,
                            columns: dataTableColumns,
                            rows: <DataRow>[
                              for (var i = 0; i < rows.length; i++)
                                DataRow(
                                  color: WidgetStateProperty.all(Colors.white),
                                  cells: <DataCell>[
                                    DataCell(
                                      workbenchListCheckboxRail(
                                        context,
                                        height:
                                            LinkRouterTableStyle.dataRowHeight,
                                        activeFillColor:
                                            const Color(0xFF5D72ED),
                                        checkbox: Checkbox(
                                          value: selectedIds.contains(
                                            rows[i]['id'] as int?,
                                          ),
                                          onChanged: (bool? value) {
                                            final int? id =
                                                rows[i]['id'] as int?;
                                            if (id == null) {
                                              return;
                                            }
                                            onRowSelectionChanged(
                                              id,
                                              value,
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                    ...columns.map(
                                      (DynamicColumnDef c) => DataCell(
                                        _wrapCell(
                                          c,
                                          cellBuilder(c, rows[i]),
                                          autoColW,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              opColumnFixed,
            ],
          ),
        );

        return AdminTableSurface(
          borderRadius: 0,
          showBorder: false,
          child: boundedTableHeight
              ? SizedBox(
                  height: constraints.maxHeight,
                  width: double.infinity,
                  child: Scrollbar(
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      child: SizedBox(
                        height: linkRouterTableBodyHeight,
                        child: wideTableRow,
                      ),
                    ),
                  ),
                )
              : wideTableRow,
        );
      },
    );
  }
}

/// 链接路由表右侧固定「操作」列，主表横向滚动时保持贴右可见。
class _LinkRouterStickyActionColumn extends StatelessWidget {
  const _LinkRouterStickyActionColumn({
    required this.tableHeaderHeight,
    required this.dataRowHeight,
    required this.rowCount,
    required this.rows,
    required this.onEditRow,
    required this.onDeleteRow,
    this.scrollable = true,
  });

  final double tableHeaderHeight;
  final double dataRowHeight;
  final int rowCount;
  final List<Map<String, dynamic>> rows;
  final void Function(Map<String, dynamic> row) onEditRow;
  final void Function(Map<String, dynamic> row) onDeleteRow;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 0,
      child: Container(
        width: _LinkRouterCompactTable.kActionColumnWidth,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            left: BorderSide(color: Color(0xFFE5EAF0)),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Color(0x140F172A),
              blurRadius: 8,
              offset: Offset(-4, 0),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              height: tableHeaderHeight,
              alignment: Alignment.center,
              color: const Color(0xFFF5F7FA),
              child: const Text(
                '操作',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: Color(0xFF374151),
                ),
              ),
            ),
            if (scrollable)
              SingleChildScrollView(child: _buildActionsList())
            else
              _buildActionsList(),
          ],
        ),
      ),
    );
  }

  Widget _buildActionsList() {
    return Column(
      children: <Widget>[
        for (int i = 0; i < rowCount; i++)
          Container(
            height: dataRowHeight,
            alignment: Alignment.center,
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  onPressed: () => onEditRow(rows[i]),
                  style: const ButtonStyle(
                    overlayColor: WidgetStatePropertyAll(Colors.transparent),
                    splashFactory: NoSplash.splashFactory,
                  ),
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: Color(0xFF5D72ED),
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: const EdgeInsets.all(4),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  onPressed: () => onDeleteRow(rows[i]),
                  style: const ButtonStyle(
                    overlayColor: WidgetStatePropertyAll(Colors.transparent),
                    splashFactory: NoSplash.splashFactory,
                  ),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: Color(0xFFEF4444),
                  ),
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  padding: const EdgeInsets.all(4),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PageThumbCell extends StatelessWidget {
  const _PageThumbCell({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final p = path.trim();
    final String assetUrl = _buildAssetUrl(p);
    if (p.isEmpty) {
      return Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.image_not_supported_outlined,
            size: 22, color: Color(0xFF94A3B8)),
      );
    }
    if (assetUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Image.network(
          assetUrl,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              const Icon(Icons.broken_image_outlined, size: 28),
        ),
      );
    }
    return Tooltip(
      message: p,
      child: Container(
        width: 56,
        height: 56,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
        ),
        alignment: Alignment.center,
        child: Text(
          p,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 9, height: 1.1),
        ),
      ),
    );
  }
}

class LinkRouterWorkbenchPage extends StatefulWidget {
  const LinkRouterWorkbenchPage({super.key});

  @override
  State<LinkRouterWorkbenchPage> createState() =>
      _LinkRouterWorkbenchPageState();
}

class _LinkRouterWorkbenchPageState extends State<LinkRouterWorkbenchPage> {
  /// 列显隐与顺序是否已从本地恢复（仅首次 [ _load ] 前读一次）。
  bool _linkRouterColumnPrefsLoaded = false;

  static const String _kPrefLinkRouterColVisible =
      'link_router_workbench_col_visible';
  static const String _kPrefLinkRouterColOrder =
      'link_router_workbench_col_order';

  Future<void> _restoreLinkRouterColumnPrefs() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      final String? visRaw = p.getString(_kPrefLinkRouterColVisible);
      final String? ordRaw = p.getString(_kPrefLinkRouterColOrder);
      if (!mounted) {
        return;
      }
      setState(() {
        if (visRaw != null && visRaw.isNotEmpty) {
          final Object? decoded = jsonDecode(visRaw);
          if (decoded is Map) {
            decoded.forEach((Object? k, Object? v) {
              if (v is bool) {
                _linkRouterColumnVisible['$k'] = v;
              }
            });
          }
        }
        if (ordRaw != null && ordRaw.isNotEmpty) {
          final Object? decoded = jsonDecode(ordRaw);
          if (decoded is List) {
            _linkRouterColumnOrderKeys
              ..clear()
              ..addAll(decoded.map((Object? e) => '$e'));
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _persistLinkRouterColumnPrefs() async {
    try {
      final SharedPreferences p = await SharedPreferences.getInstance();
      await p.setString(
        _kPrefLinkRouterColVisible,
        jsonEncode(_linkRouterColumnVisible),
      );
      await p.setString(
        _kPrefLinkRouterColOrder,
        jsonEncode(_linkRouterColumnOrderKeys),
      );
    } catch (_) {}
  }

  /// 大于等于此宽度时顶栏、搜索条、底栏使用 PC 横向 [Row]（避免 [Wrap] 在宽屏下挤压表格可用宽度）。
  static const double _kWideLayoutBreakpoint =
      AppBreakpoints.shellLayoutCompactMaxWidth;

  /// 与 [AppTheme.light] 主题主色一致。
  static const Color _kPrimary = Color(0xFF2563EB);
  /// 根域名；顶栏与「高级搜索」抽屉共用 [_keywordController]，内容实时同步。
  final TextEditingController _keywordController = TextEditingController();
  List<DynamicColumnDef> _columns =
      DynamicListFieldsParser.linkRouterFallback();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];

  /// 仅表格拉数时；不再整页 [CircularProgressIndicator]，搜索区/表头/底栏保持不动。
  bool _tableBusy = true;

  /// 列配置已取过后不再请求，减少表头因列重算而整表重建。
  bool _linkRouterListFieldsReady = false;
  String? _error;
  final Set<int> _selectedIds = <int>{};
  int _page = 1;
  int _pageSize = 20;
  int _total = 0;

  final TextEditingController _advClassController = TextEditingController();
  final TextEditingController _advHostController = TextEditingController();
  final TextEditingController _advItemController = TextEditingController();
  final TextEditingController _advMetaController = TextEditingController();
  final TextEditingController _advTmplController = TextEditingController();
  final TextEditingController _advLinkController = TextEditingController();
  int _advPanelStatus = 0;
  bool _linkRouterAdvFiltersActive = false;

  /// 列 key -> 是否显示；缺省视为 true，与 `get-link-router-list-fields` 同步键名。
  final Map<String, bool> _linkRouterColumnVisible = <String, bool>{};

  /// 表头与「自定义显示列」中的列顺序；空则与 [_columns] 一致。
  final List<String> _linkRouterColumnOrderKeys = <String>[];

  /// 与接口 `sort` 一致，按创建时间升序/降序。
  bool _linkRouterSortDesc = true;

  bool get _linkRouterToolbarFilterBadge =>
      _linkRouterAdvFiltersActive ||
      _keywordController.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _keywordController.addListener(_onLinkRouterKeywordChanged);
    _load();
  }

  void _onLinkRouterKeywordChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _keywordController.removeListener(_onLinkRouterKeywordChanged);
    _keywordController.dispose();
    _advClassController.dispose();
    _advHostController.dispose();
    _advItemController.dispose();
    _advMetaController.dispose();
    _advTmplController.dispose();
    _advLinkController.dispose();
    super.dispose();
  }

  static const TextStyle _linkRouterAdvInputStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: Color(0xFF0F172A),
  );

  /// 高级搜索抽屉分隔线（避免主题默认偏黑）。
  static const Color _linkRouterAdvDividerColor = Color(0xFFE2E8F0);

  InputDecoration _linkRouterAdvOutlineDecoration({String? hint}) {
    final Color primary = Theme.of(context).colorScheme.primary;
    return InputDecoration(
      hintText: hint,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      hintStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: Color(0xFF94A3B8),
      ),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: Color(0xFFD6DEEB)),
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: Color(0xFFD6DEEB)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: primary),
      ),
    );
  }

  Widget _linkRouterAdvLabeledField(
    String title,
    TextEditingController controller, {
    String hint = '选填',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            height: 1.2,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          style: _linkRouterAdvInputStyle,
          textAlignVertical: TextAlignVertical.center,
          decoration: _linkRouterAdvOutlineDecoration(hint: hint),
        ),
      ],
    );
  }

  bool _linkRouterAdvConditionsActiveForStatus(int statusVal) {
    return statusVal != 0 ||
        _advClassController.text.trim().isNotEmpty ||
        _advHostController.text.trim().isNotEmpty ||
        _advItemController.text.trim().isNotEmpty ||
        _advMetaController.text.trim().isNotEmpty ||
        _advTmplController.text.trim().isNotEmpty ||
        _advLinkController.text.trim().isNotEmpty;
  }

  Future<void> _openLinkRouterAdvancedEndDrawer() async {
    final List<int> statusDraft = <int>[_advPanelStatus];
    final List<bool> sortDescDraft = <bool>[_linkRouterSortDesc];
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (BuildContext dialogContext, Animation<double> a1,
          Animation<double> a2) {
        return StatefulBuilder(
          builder: (BuildContext ctx, void Function(void Function()) setLocal) {
            return Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SafeArea(
                child: Material(
                  color: Colors.white,
                  elevation: 16,
                  shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.horizontal(left: Radius.circular(4)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    width: math.min(440, MediaQuery.sizeOf(ctx).width * 0.92),
                    height: MediaQuery.sizeOf(ctx).height,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 4, 8),
                          child: Row(
                            children: <Widget>[
                              const Text(
                                '高级搜索',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: '关闭',
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                        ),
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: _linkRouterAdvDividerColor,
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                const Text(
                                  '以下为可选筛选条件。根域名与顶栏输入框同步；留空表示不参与对应项。',
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.35,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: _linkRouterAdvLabeledField(
                                        '根域名',
                                        _keywordController,
                                        hint: '请输入根域名',
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _linkRouterAdvLabeledField(
                                        '分类',
                                        _advClassController,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: _linkRouterAdvLabeledField(
                                        '主机',
                                        _advHostController,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _linkRouterAdvLabeledField(
                                        '项目',
                                        _advItemController,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: _linkRouterAdvLabeledField(
                                        '元信息',
                                        _advMetaController,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: _linkRouterAdvLabeledField(
                                        '模板',
                                        _advTmplController,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                _linkRouterAdvLabeledField(
                                  '链接',
                                  _advLinkController,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          const Text(
                                            '状态',
                                            style: TextStyle(
                                              fontSize: 13,
                                              height: 1.2,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          DropdownButtonFormField<int>(
                                            value: statusDraft.first,
                                            style: _linkRouterAdvInputStyle,
                                            decoration: InputDecoration(
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 8,
                                              ),
                                              border: const OutlineInputBorder(
                                                borderRadius: BorderRadius.all(
                                                  Radius.circular(4),
                                                ),
                                                borderSide: BorderSide(
                                                  color: Color(0xFFD6DEEB),
                                                ),
                                              ),
                                              enabledBorder:
                                                  const OutlineInputBorder(
                                                borderRadius: BorderRadius.all(
                                                  Radius.circular(4),
                                                ),
                                                borderSide: BorderSide(
                                                  color: Color(0xFFD6DEEB),
                                                ),
                                              ),
                                              focusedBorder:
                                                  const OutlineInputBorder(
                                                borderRadius: BorderRadius.all(
                                                  Radius.circular(4),
                                                ),
                                                borderSide: BorderSide(
                                                  color: Color(0xFF2563EB),
                                                ),
                                              ),
                                            ),
                                            items: kLinkRouterStatusDropdownItems,
                                            onChanged: (int? v) {
                                              if (v != null) {
                                                setLocal(
                                                    () => statusDraft[0] = v);
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          const Text(
                                            '排序时间',
                                            style: TextStyle(
                                              fontSize: 13,
                                              height: 1.2,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          DropdownButtonFormField<bool>(
                                            value: sortDescDraft.first,
                                            style: _linkRouterAdvInputStyle,
                                            decoration: InputDecoration(
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 8,
                                              ),
                                              border: const OutlineInputBorder(
                                                borderRadius: BorderRadius.all(
                                                  Radius.circular(4),
                                                ),
                                                borderSide: BorderSide(
                                                  color: Color(0xFFD6DEEB),
                                                ),
                                              ),
                                              enabledBorder:
                                                  const OutlineInputBorder(
                                                borderRadius: BorderRadius.all(
                                                  Radius.circular(4),
                                                ),
                                                borderSide: BorderSide(
                                                  color: Color(0xFFD6DEEB),
                                                ),
                                              ),
                                              focusedBorder:
                                                  const OutlineInputBorder(
                                                borderRadius: BorderRadius.all(
                                                  Radius.circular(4),
                                                ),
                                                borderSide: BorderSide(
                                                  color: Color(0xFF2563EB),
                                                ),
                                              ),
                                            ),
                                            items: <
                                                DropdownMenuItem<bool>>[
                                              DropdownMenuItem<bool>(
                                                value: true,
                                                child: Text(
                                                  '创建时间降序',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w400,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                ),
                                              ),
                                              DropdownMenuItem<bool>(
                                                value: false,
                                                child: Text(
                                                  '创建时间升序',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w400,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                ),
                                              ),
                                            ],
                                            onChanged: (bool? v) {
                                              if (v != null) {
                                                setLocal(() =>
                                                    sortDescDraft[0] = v);
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: _linkRouterAdvDividerColor,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Row(
                            children: <Widget>[
                              TextButton(
                                onPressed: () {
                                  _keywordController.clear();
                                  _advClassController.clear();
                                  _advHostController.clear();
                                  _advItemController.clear();
                                  _advMetaController.clear();
                                  _advTmplController.clear();
                                  _advLinkController.clear();
                                  setState(() {
                                    _advPanelStatus = 0;
                                    statusDraft[0] = 0;
                                    _linkRouterSortDesc = true;
                                    sortDescDraft[0] = true;
                                    _linkRouterAdvFiltersActive = false;
                                    _page = 1;
                                  });
                                  setLocal(() {});
                                  Navigator.of(dialogContext).pop();
                                  _load();
                                },
                                child: const Text('清空条件'),
                              ),
                              const Spacer(),
                              FilledButton(
                                onPressed: () {
                                  final bool active =
                                      _linkRouterAdvConditionsActiveForStatus(
                                          statusDraft.first);
                                  setState(() {
                                    _advPanelStatus = statusDraft.first;
                                    _linkRouterSortDesc = sortDescDraft.first;
                                    _linkRouterAdvFiltersActive = active;
                                    _page = 1;
                                  });
                                  Navigator.of(dialogContext).pop();
                                  _load();
                                },
                                child: const Text('应用'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (BuildContext ctx, Animation<double> animation,
          Animation<double> secondary, Widget child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
          ),
          child: child,
        );
      },
    );
  }

  Future<void> _load() async {
    if (!_linkRouterColumnPrefsLoaded) {
      await _restoreLinkRouterColumnPrefs();
      _linkRouterColumnPrefsLoaded = true;
    }
    setState(() {
      _tableBusy = true;
      _error = null;
    });
    var columns = _columns;
    if (!_linkRouterListFieldsReady) {
      try {
        final rawFields =
            await context.read<ServerApi>().links.getLinkRouterListFields();
        final parsed = DynamicListFieldsParser.parse(rawFields);
        if (parsed.isNotEmpty) {
          columns = parsed;
        }
        _linkRouterListFieldsReady = true;
      } catch (_) {
        // 列定义接口失败时沿用当前/默认列
        columns = DynamicListFieldsParser.linkRouterFallback();
      }
    }
    try {
      final String root = _keywordController.text.trim();
      String classFilter = '';
      String host = '';
      String item = '';
      String meta = '';
      String tmpl = '';
      String link = '';
      int status = 0;
      if (_linkRouterAdvFiltersActive) {
        classFilter = _advClassController.text.trim();
        host = _advHostController.text.trim();
        item = _advItemController.text.trim();
        meta = _advMetaController.text.trim();
        tmpl = _advTmplController.text.trim();
        link = _advLinkController.text.trim();
        status = _advPanelStatus;
      }
      final String sort =
          _linkRouterSortDesc ? 'created_at DESC' : 'created_at ASC';
      final result =
          await context.read<RealModuleRepository>().fetchLinkRouterPage(
                page: _page,
                size: _pageSize,
                sort: sort,
                root: root,
                classFilter: classFilter,
                host: host,
                item: item,
                meta: meta,
                tmpl: tmpl,
                link: link,
                status: status,
              );
      if (!mounted) {
        return;
      }
      final List<DynamicColumnDef> columnsZh =
          _mapLinkRouterColumnLabelsToZh(columns);
      setState(() {
        _columns = columnsZh;
        for (final DynamicColumnDef c in columnsZh) {
          _linkRouterColumnVisible.putIfAbsent(c.key, () => true);
        }
        _linkRouterColumnVisible.removeWhere((String k, _) =>
            !columnsZh.any((DynamicColumnDef c) => c.key == k));
        if (_linkRouterColumnOrderKeys.isEmpty) {
          _linkRouterColumnOrderKeys
              .addAll(columnsZh.map((DynamicColumnDef c) => c.key));
        } else {
          _linkRouterColumnOrderKeys.removeWhere(
            (String k) => !columnsZh.any((DynamicColumnDef c) => c.key == k),
          );
          for (final DynamicColumnDef c in columnsZh) {
            if (!_linkRouterColumnOrderKeys.contains(c.key)) {
              _linkRouterColumnOrderKeys.add(c.key);
            }
          }
        }
        _rows = result.rows;
        _total = result.total;
        _selectedIds.clear();
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = ApiException.messageOf(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _tableBusy = false;
        });
      }
    }
  }

  void _showTopError(String message) {
    if (!mounted) {
      return;
    }
    AppNotice.error(context, message);
  }

  void _showTopWarning(String message) {
    if (!mounted) {
      return;
    }
    AppNotice.warning(context, message);
  }

  Future<void> _exportWithDialog(BuildContext context, String key) async {
    final selected =
        _rows.where((r) => _selectedIds.contains(r['id'] as int?)).toList();
    try {
      final api = context.read<ServerApi>().links;
      final List<String> all;
      switch (key) {
        case 'root':
          all = _extractStringList(await api.exportLinkRoot());
          break;
        case 'domain':
          all = _extractStringList(await api.exportLinkDomain());
          break;
        case 'class':
          all = _extractStringList(await api.exportLinkClass());
          break;
        case 'item':
          all = _extractStringList(await api.exportLinkItem());
          break;
        case 'image':
          final rawItems = _extractStringList(await api.exportLinkItem());
          all = rawItems
              .where((line) => line.contains(RegExp(
                  r'\.(jpg|jpeg|png|gif|webp|svg|bmp|ico)',
                  caseSensitive: false)))
              .toList();
          break;
        default:
          return;
      }
      List<String> result;
      if (selected.isEmpty) {
        // 无勾选时导出全部
        result = all;
      } else {
        result = _filterExportLines(key, all, selected);
        if (result.isEmpty) {
          result = _fallbackExportFromRows(key, selected);
        }
      }
      if (!context.mounted) {
        return;
      }
      final title = _exportTitle(key);
      final String text = result.join('\n');
      final String displayText = text.isEmpty ? '暂无导出数据' : text;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          titlePadding: const EdgeInsets.fromLTRB(24, 20, 8, 0),
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              IconButton(
                tooltip: '复制全部',
                onPressed: () async {
                  final bool ok = await tryCopyPlainText(text);
                  if (!ctx.mounted) {
                    return;
                  }
                  if (ok) {
                    AppNotice.showAuto(ctx, '已复制');
                  } else {
                    AppNotice.errorRoot(
                      '复制失败，请手动复制。Web 在 HTTP 下剪贴板受限，生产环境请使用 HTTPS',
                    );
                  }
                },
                icon: const Icon(Icons.copy, size: 20),
                color: const Color(0xFF2563EB),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 32,
                  minHeight: 32,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 560,
            height: 360,
            child: SingleChildScrollView(
              child: SelectableText(
                displayText,
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    height: 1.4,
                    color: displayText == '暂无导出数据'
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF0F172A)),
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('关闭'),
            ),
          ],
        ),
      );
    } on ApiException catch (error) {
      if (!context.mounted) {
        return;
      }
      _showTopError(error.message);
    }
  }

  String _exportTitle(String key) {
    switch (key) {
      case 'root':
        return '导出根域名';
      case 'image':
        return '导出图片';
      case 'class':
        return '导出分类';
      case 'item':
        return '导出项目';
      default:
        return '导出所有链接';
    }
  }

  List<String> _filterExportLines(
    String key,
    List<String> all,
    List<Map<String, dynamic>> selected,
  ) {
    switch (key) {
      case 'root':
        final set = selected
            .map((e) => e['root']?.toString().trim())
            .whereType<String>()
            .where((s) => s.isNotEmpty)
            .toSet();
        return all.where((line) => set.contains(line.trim())).toList();
      case 'domain':
        final set = selected
            .map((e) => e['domain']?.toString().trim())
            .whereType<String>()
            .where((s) => s.isNotEmpty)
            .toSet();
        return all.where((line) => set.contains(line.trim())).toList();
      default:
        final links = selected
            .map((e) => e['link']?.toString().trim())
            .whereType<String>()
            .where((s) => s.isNotEmpty)
            .toList();
        return all.where((line) {
          final t = line.trim();
          return links.any((l) => l == t || l.contains(t) || t.contains(l));
        }).toList();
    }
  }

  List<String> _fallbackExportFromRows(
      String key, List<Map<String, dynamic>> selected) {
    switch (key) {
      case 'root':
        return selected
            .map((e) => '${e['root'] ?? ''}')
            .where((s) => s.trim().isNotEmpty)
            .toSet()
            .toList();
      case 'domain':
        return selected
            .map((e) => '${e['domain'] ?? ''}')
            .where((s) => s.trim().isNotEmpty)
            .toSet()
            .toList();
      case 'class':
      case 'item':
      case 'image':
        return selected
            .map((e) => '${e['link'] ?? ''}')
            .where((s) => s.trim().isNotEmpty)
            .toList();
      default:
        return <String>[];
    }
  }

  Future<void> _editRow(BuildContext context, Map<String, dynamic> row) async {
    final id = row['id'] as int?;
    if (id == null) {
      return;
    }
    final metaController = TextEditingController(
      text: '${row['meta'] ?? row['theme'] ?? ''}',
    );
    final tmplController = TextEditingController(
      text: '${row['tmpl'] ?? ''}',
    );
    var statusValue = linkRouterStatusForEdit(row['status']);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setDialogState) {
          return AlertDialog(
            backgroundColor: Colors.white,
            title: const Text('修改链接路由'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text('元信息'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: metaController,
                      decoration: const InputDecoration(
                        hintText: 'meta',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('模板'),
                    const SizedBox(height: 6),
                    TextField(
                      controller: tmplController,
                      decoration: const InputDecoration(
                        hintText: 'tmpl',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('状态'),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      value: statusValue,
                      decoration: const InputDecoration(
                        hintText: '状态',
                        isDense: true,
                      ),
                      items: kLinkRouterStatusDropdownItems,
                      onChanged: (int? v) {
                        if (v != null) {
                          setDialogState(() => statusValue = v);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF5D72ED),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF5D72ED),
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (!mounted) {
                    return;
                  }
                  setState(() => _tableBusy = true);
                  try {
                    await context.read<RealModuleRepository>().update(
                      'link-router',
                      id,
                      <String, dynamic>{
                        'meta': metaController.text.trim(),
                        'tmpl': tmplController.text.trim(),
                        'status': statusValue,
                      },
                    );
                    if (!mounted) {
                      return;
                    }
                    Navigator.of(dialogContext).pop();
                    await _load();
                  } on ApiException catch (error) {
                    if (!mounted) {
                      return;
                    }
                    setState(() => _tableBusy = false);
                    if (dialogContext.mounted) {
                      _showTopError(error.message);
                    }
                  }
                },
                child: const Text('保存'),
              ),
            ],
          );
        },
      ),
    );
    metaController.dispose();
    tmplController.dispose();
  }

  Future<void> _deleteRow(
      BuildContext context, Map<String, dynamic> row) async {
    final id = row['id'] as int?;
    if (id == null) {
      return;
    }
    final String rootPath = '${row['root'] ?? ''}'.trim();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('删除确认'),
        content: Text('确定删除根域名 ${rootPath.isEmpty ? '-' : rootPath} 的链接路由吗？'),
        actions: <Widget>[
          TextButton(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF5D72ED),
              ),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF5D72ED),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    setState(() => _tableBusy = true);
    try {
      await context.read<RealModuleRepository>().delete('link-router', id);
      if (!mounted) {
        return;
      }
      await _load();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _tableBusy = false);
      _showTopError(error.message);
    }
  }

  Future<void> _batchDelete(BuildContext context) async {
    if (_selectedIds.isEmpty) {
      _showTopWarning('请先勾选要删除的行');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('批量删除'),
        content: Text('确定删除选中的 ${_selectedIds.length} 条记录吗？'),
        actions: <Widget>[
          TextButton(
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF5D72ED),
              ),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消')),
          FilledButton(
            style: _linkRouterWorkbenchPrimaryFilledStyle(),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    setState(() => _tableBusy = true);
    try {
      await context
          .read<ServerApi>()
          .links
          .batchDeleteLinkRouter(_selectedIds.toList());
      if (!mounted) {
        return;
      }
      await _load();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _tableBusy = false);
      _showTopError(error.message);
    }
  }

  bool? _linkRouterSelectAllCheckboxValue() {
    if (_rows.isEmpty) {
      return false;
    }
    final bool allSelected = _rows.every((Map<String, dynamic> r) {
      final int? id = r['id'] as int?;
      return id != null && _selectedIds.contains(id);
    });
    final bool partiallySelected = _selectedIds.isNotEmpty && !allSelected;
    return allSelected ? true : (partiallySelected ? null : false);
  }

  void _applyLinkRouterSelectAll(bool? selected) {
    setState(() {
      if (selected == true) {
        for (final Map<String, dynamic> r in _rows) {
          final int? id = r['id'] as int?;
          if (id != null) {
            _selectedIds.add(id);
          }
        }
      } else {
        _selectedIds.clear();
      }
    });
  }

  Future<void> _updateAllRouterStatus(BuildContext context) async {
    int statusValue = 2;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext _, StateSetter setDialogState) {
          return AlertDialog(
            backgroundColor: Colors.white,
            title: const Text('修改所有状态'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    '该操作会将全部链接路由统一修改为同一状态（不区分当前筛选和勾选）。',
                    style: TextStyle(color: Color(0xFF334155)),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '后果提示：已上线/已停用状态都会被覆盖，可能导致线上路由批量启停，请确认后操作。',
                    style: TextStyle(
                      color: Color(0xFFB45309),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('目标状态'),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    initialValue: statusValue,
                    items: kLinkRouterStatusDropdownItems,
                    onChanged: (int? value) {
                      if (value != null) {
                        setDialogState(() => statusValue = value);
                      }
                    },
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '请选择状态',
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF5D72ED),
                ),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                style: _linkRouterWorkbenchPrimaryFilledStyle(),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('确定修改'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    setState(() => _tableBusy = true);
    try {
      await context
          .read<ServerApi>()
          .links
          .updateAllLinkRouterStatus(statusValue);
      if (!mounted) {
        return;
      }
      await _load();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _tableBusy = false);
      _showTopError(error.message);
    }
  }

  Future<void> _clearAllRouter(BuildContext context) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('清空所有数据'),
        content: const SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '该操作会清空全部链接路由记录（不区分当前筛选和勾选）。',
                style: TextStyle(color: Color(0xFF334155)),
              ),
              SizedBox(height: 8),
              Text(
                '后果提示：清空后将影响所有路由匹配，站点页面可能无法按预期访问。请确保已完成备份。',
                style: TextStyle(
                  color: Color(0xFFB91C1C),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    setState(() => _tableBusy = true);
    try {
      await context.read<ServerApi>().links.deleteAllLinkRouter();
      if (!mounted) {
        return;
      }
      await _load();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _tableBusy = false);
      _showTopError(error.message);
    }
  }

  dynamic _linkRouterPickCellValue(String key, Map<String, dynamic> row) {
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

  String _linkRouterPlainForMeasure(
    DynamicColumnDef c,
    Map<String, dynamic> row,
  ) {
    final dynamic value = _linkRouterPickCellValue(c.key, row);
    if (_linkRouterColumnIsStatus(c)) {
      return (value?.toString() ?? '').trim();
    }
    if (_linkRouterColumnIsUpdatedTime(c)) {
      return formatLinkRouterDateTime(value);
    }
    return (value?.toString() ?? '').trim();
  }

  bool _linkRouterColumnIsStatus(DynamicColumnDef c) {
    final k = c.key.toLowerCase();
    return k == 'status' || c.label.contains('状态');
  }

  bool _linkRouterColumnIsUpdatedTime(DynamicColumnDef c) {
    final k = c.key.toLowerCase();
    return k.contains('updated_at') ||
        k.contains('updatedat') ||
        k.contains('created_at') ||
        k.contains('createdat') ||
        c.label.contains('更新时间') ||
        c.label.contains('创建时间');
  }

  Widget _linkRouterTableCell(DynamicColumnDef c, Map<String, dynamic> row) {
    final dynamic value = _linkRouterPickCellValue(c.key, row);
    final String text = (value?.toString() ?? '').trim();
    if (_linkRouterColumnIsStatus(c)) {
      return linkRouterStatusChip(value);
    }
    if (_linkRouterColumnIsUpdatedTime(c)) {
      final String t = formatLinkRouterDateTime(value);
      return Tooltip(
        message: t,
        child: Text(
          t,
          style: const TextStyle(fontSize: 12, height: 1.35),
        ),
      );
    }
    final bool isLink = c.key.toLowerCase() == 'link';
    final bool singleLine = c.autoWidth;
    final Widget cell = Tooltip(
      message: text.isNotEmpty ? text : c.label,
      child: Text(
        text.isNotEmpty ? text : '-',
        maxLines: singleLine ? 1 : (isLink ? 1 : 2),
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12, height: 1.35),
      ),
    );
    return WorkbenchTapToCopy.wrapPlainIfCopyable(plain: text, child: cell);
  }

  int get _totalPages {
    if (_total <= 0) {
      return 1;
    }
    return ((_total + _pageSize - 1) / _pageSize).floor();
  }

  List<DynamicColumnDef> _orderLinkRouterColumns(
    List<DynamicColumnDef> cols,
  ) {
    if (_linkRouterColumnOrderKeys.isEmpty) {
      return cols;
    }
    final Map<String, DynamicColumnDef> m = <String, DynamicColumnDef>{
      for (final DynamicColumnDef c in cols) c.key: c
    };
    final List<DynamicColumnDef> out = <DynamicColumnDef>[];
    for (final String k in _linkRouterColumnOrderKeys) {
      final DynamicColumnDef? c = m[k];
      if (c != null) {
        out.add(c);
        m.remove(k);
      }
    }
    for (final DynamicColumnDef c in cols) {
      if (m.containsKey(c.key)) {
        out.add(c);
      }
    }
    return out;
  }

  List<DynamicColumnDef> get _linkRouterVisibleColumns {
    final List<DynamicColumnDef> ordered = _orderLinkRouterColumns(_columns);
    final List<DynamicColumnDef> list = ordered
        .where(
          (DynamicColumnDef c) => _linkRouterColumnVisible[c.key] != false,
        )
        .toList();
    if (list.isEmpty) {
      return ordered;
    }
    return list;
  }

  Future<void> _showLinkRouterColumnVisibilityDialog() async {
    final List<String> orderInit = <String>[];
    if (_linkRouterColumnOrderKeys.isNotEmpty) {
      orderInit.addAll(_linkRouterColumnOrderKeys);
    } else {
      for (final DynamicColumnDef c in _columns) {
        orderInit.add(c.key);
      }
    }
    orderInit.removeWhere(
      (String k) => !_columns.any((DynamicColumnDef c) => c.key == k),
    );
    for (final DynamicColumnDef c in _columns) {
      if (!orderInit.contains(c.key)) {
        orderInit.add(c.key);
      }
    }
    final Map<String, bool> visInit = <String, bool>{
      for (final DynamicColumnDef c in _columns)
        c.key: _linkRouterColumnVisible[c.key] != false,
    };
    final WorkbenchColumnConfigResult? r =
        await showDialog<WorkbenchColumnConfigResult>(
      context: context,
      builder: (BuildContext ctx) {
        return WorkbenchColumnConfigDialog(
          columns: _columns,
          initialOrder: orderInit,
          initialVisible: visInit,
        );
      },
    );
    if (r == null) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _linkRouterColumnOrderKeys
        ..clear()
        ..addAll(r.order);
      for (final MapEntry<String, bool> e in r.visible.entries) {
        _linkRouterColumnVisible[e.key] = e.value;
      }
    });
    await _persistLinkRouterColumnPrefs();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints c) {
                  final Widget titleBlock = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (adminLayout != null &&
                          adminLayout.secondaryMenuCollapsed) ...<Widget>[
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: InkWell(
                            onTap: adminLayout.onExpandSecondaryMenu,
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: <Color>[
                                    Color(0xFF8684F6),
                                    Color(0xFF7485F5),
                                    Color(0xFF5269F3),
                                  ],
                                ),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.chevron_right,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const Text(
                        '链接路由',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ],
                  );
                  final Widget actionsBlock = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      workbenchHeaderRefreshButton(
                        context,
                        onPressed: () => _load(),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: AppConstants.workbenchFilledButtonHeight,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _kPrimary,
                            side: const BorderSide(color: _kPrimary),
                            minimumSize: const Size(
                              0,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            maximumSize: Size(
                              double.infinity,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 0,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              context.push('/plugins/link-generator'),
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          label: const Text('生成'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        height: AppConstants.workbenchFilledButtonHeight,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(
                              0,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            maximumSize: Size(
                              double.infinity,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 0,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              context.go('/link-management/link-router/create'),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('新增'),
                        ),
                      ),
                    ],
                  );
                  if (c.maxWidth >= _kWideLayoutBreakpoint) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        titleBlock,
                        const Spacer(),
                        actionsBlock,
                      ],
                    );
                  }
                  return SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        titleBlock,
                        actionsBlock,
                      ],
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          LayoutBuilder(
                            builder: (BuildContext context,
                                BoxConstraints constraints) {
                              final double maxW = constraints.maxWidth;
                              final Widget keywordInput = TextField(
                                controller: _keywordController,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF0F172A),
                                ),
                                textAlignVertical: TextAlignVertical.center,
                                decoration: InputDecoration(
                                  hintText: '请输入根域名',
                                  hintStyle: const TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF94A3B8),
                                  ),
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 0,
                                  ),
                                  border: const OutlineInputBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(4),
                                    ),
                                    borderSide: BorderSide(
                                      color: Color(0xFFD6DEEB),
                                    ),
                                  ),
                                  enabledBorder: const OutlineInputBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(4),
                                    ),
                                    borderSide: BorderSide(
                                      color: Color(0xFFD6DEEB),
                                    ),
                                  ),
                                  focusedBorder: const OutlineInputBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(4),
                                    ),
                                    borderSide: BorderSide(
                                      color: Color(0xFF2563EB),
                                    ),
                                  ),
                                  suffixIconConstraints: const BoxConstraints(
                                    minWidth: 36,
                                    minHeight: 36,
                                  ),
                                  suffixIcon: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: IconButton(
                                      tooltip: '清空输入',
                                      icon: const Icon(
                                        Icons.close,
                                        size: 16,
                                      ),
                                      constraints: const BoxConstraints(
                                        minWidth: 20,
                                        minHeight: 36,
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      onPressed: () {
                                        _keywordController.clear();
                                        setState(() {});
                                      },
                                    ),
                                  ),
                                ),
                                onSubmitted: (_) {
                                  setState(() {
                                    _page = 1;
                                  });
                                  _load();
                                },
                              );
                              const Widget rootPathLabel = SizedBox(
                                width: 48,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '根域名',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              );
                              final Widget queryButton = SizedBox(
                                height: 36,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(88, 36),
                                    maximumSize: const Size(120, 36),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 0,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _page = 1;
                                    });
                                    _load();
                                  },
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Icon(Icons.search, size: 18),
                                      SizedBox(width: 6),
                                      Text(
                                        '查询',
                                        style: TextStyle(fontSize: 14),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                              final Widget advancedButton = TextButton(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 0,
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  splashFactory: NoSplash.splashFactory,
                                  overlayColor: Colors.transparent,
                                ),
                                onPressed: _openLinkRouterAdvancedEndDrawer,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      Icons.tune,
                                      size: 18,
                                      color: _linkRouterToolbarFilterBadge
                                          ? const Color(0xFF4338CA)
                                          : const Color(0xFF5269F3),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '高级搜索',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: _linkRouterToolbarFilterBadge
                                            ? const Color(0xFF4338CA)
                                            : const Color(0xFF5269F3),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                              final Widget sortButton =
                                  WorkbenchSortOrderMenuButton(
                                sortDesc: _linkRouterSortDesc,
                                iconOutlineColor: _kPrimary,
                                onOrderSelected: (String v) {
                                  final bool desc = v == 'DESC';
                                  if (desc == _linkRouterSortDesc) {
                                    return;
                                  }
                                  setState(() {
                                    _linkRouterSortDesc = desc;
                                    _page = 1;
                                  });
                                  _load();
                                },
                              );
                              final Widget columnConfigButton =
                                  WorkbenchColumnConfigIconButton(
                                iconOutlineColor: _kPrimary,
                                onPressed:
                                    _showLinkRouterColumnVisibilityDialog,
                              );
                              if (maxW >= _kWideLayoutBreakpoint) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: <Widget>[
                                    rootPathLabel,
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width:
                                          kWorkbenchLinkRouterKeywordFieldWidth,
                                      height: AppConstants
                                          .workbenchFilledButtonHeight,
                                      child: keywordInput,
                                    ),
                                    const SizedBox(width: 12),
                                    queryButton,
                                    const SizedBox(width: 8),
                                    sortButton,
                                    const SizedBox(width: 8),
                                    advancedButton,
                                    const Spacer(),
                                    columnConfigButton,
                                  ],
                                );
                              }
                              final double fieldWidth = math
                                  .min(
                                    kWorkbenchLinkRouterKeywordFieldWidth,
                                    math.max(120.0, maxW - 24),
                                  )
                                  .clamp(120.0,
                                      kWorkbenchLinkRouterKeywordFieldWidth);
                              return Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  rootPathLabel,
                                  SizedBox(
                                    width: fieldWidth,
                                    height: 36,
                                    child: keywordInput,
                                  ),
                                  queryButton,
                                  sortButton,
                                  advancedButton,
                                  const SizedBox(
                                    width: kWorkbenchToolbarIconSpacing,
                                  ),
                                  columnConfigButton,
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical:
                              AppConstants.workbenchDividerToBodySpacing,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            _LinkRouterCompactTable(
                              columns: _linkRouterVisibleColumns,
                              rows: _rows,
                              selectedIds: _selectedIds,
                              onSelectAll: _applyLinkRouterSelectAll,
                              onRowSelectionChanged: (int id, bool? value) {
                                setState(() {
                                  if (value == true) {
                                    _selectedIds.add(id);
                                  } else {
                                    _selectedIds.remove(id);
                                  }
                                });
                              },
                              cellBuilder: _linkRouterTableCell,
                              plainTextForMeasure: _linkRouterPlainForMeasure,
                              onEditRow: (Map<String, dynamic> row) =>
                                  _editRow(context, row),
                              onDeleteRow: (Map<String, dynamic> row) =>
                                  _deleteRow(context, row),
                            ),
                            if (_error != null)
                              Positioned.fill(
                                child: ColoredBox(
                                  color: Colors.white,
                                  child: Center(
                                    child: ErrorCard(message: _error!),
                                  ),
                                ),
                              ),
                            if (_tableBusy)
                              const WorkbenchListTableBusyOverlay(
                                progressColor: Color(0xFF5D72ED),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 14),
                      child: LayoutBuilder(
                        builder:
                            (BuildContext context, BoxConstraints constraints) {
                          final Color batchPrimary = _kPrimary;
                          final Widget batchScroll = SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: <Widget>[
                                workbenchListCheckboxRail(
                                  context,
                                  height:
                                      AppConstants.workbenchFilledButtonHeight,
                                  activeFillColor: batchPrimary,
                                  checkbox: Checkbox(
                                    tristate: true,
                                    value: _linkRouterSelectAllCheckboxValue(),
                                    onChanged: _rows.isEmpty
                                        ? null
                                        : _applyLinkRouterSelectAll,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  height:
                                      AppConstants.workbenchFilledButtonHeight,
                                  child: OutlinedButton.icon(
                                    style: _kTextLibraryBatchOutlinedStyle(
                                      batchPrimary,
                                    ),
                                    onPressed: _selectedIds.isEmpty
                                        ? null
                                        : () => _batchDelete(context),
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18),
                                    label: const Text('批量删除'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                MenuAnchor(
                                  style: const MenuStyle(
                                    backgroundColor:
                                        WidgetStatePropertyAll(Colors.white),
                                  ),
                                  builder: (BuildContext context,
                                      MenuController controller,
                                      Widget? child) {
                                    return SizedBox(
                                      height: AppConstants
                                          .workbenchFilledButtonHeight,
                                      child: OutlinedButton.icon(
                                        style: _kTextLibraryBatchOutlinedStyle(
                                          batchPrimary,
                                        ),
                                        icon: const Icon(
                                          Icons.file_download_outlined,
                                          size: 18,
                                        ),
                                        label: const Text('导出所有链接'),
                                        onPressed: () {
                                          if (controller.isOpen) {
                                            controller.close();
                                          } else {
                                            controller.open();
                                          }
                                        },
                                      ),
                                    );
                                  },
                                  menuChildren: <Widget>[
                                    MenuItemButton(
                                      onPressed: () =>
                                          _exportWithDialog(context, 'root'),
                                      child: const Text('导出根域名'),
                                    ),
                                    MenuItemButton(
                                      onPressed: () =>
                                          _exportWithDialog(context, 'class'),
                                      child: const Text('导出分类'),
                                    ),
                                    MenuItemButton(
                                      onPressed: () =>
                                          _exportWithDialog(context, 'item'),
                                      child: const Text('导出项目'),
                                    ),
                                    MenuItemButton(
                                      onPressed: () =>
                                          _exportWithDialog(context, 'image'),
                                      child: const Text('导出图片'),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  height:
                                      AppConstants.workbenchFilledButtonHeight,
                                  child: OutlinedButton.icon(
                                    style: _kTextLibraryBatchOutlinedStyle(
                                      batchPrimary,
                                    ),
                                    onPressed: () =>
                                        _updateAllRouterStatus(context),
                                    icon: const Icon(Icons.sync_alt, size: 18),
                                    label: const Text('修改所有状态'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  height:
                                      AppConstants.workbenchFilledButtonHeight,
                                  child: OutlinedButton.icon(
                                    style: _kTextLibraryBatchOutlinedStyle(
                                      batchPrimary,
                                    ),
                                    onPressed: () => _clearAllRouter(context),
                                    icon: const Icon(
                                        Icons.warning_amber_rounded,
                                        size: 18),
                                    label: const Text('清空所有数据'),
                                  ),
                                ),
                              ],
                            ),
                          );
                          final Widget pager = _LinkRouterPagerBar(
                            page: _page,
                            pageSize: _pageSize,
                            total: _total,
                            totalPages: _totalPages,
                            onPrev: _page <= 1
                                ? null
                                : () {
                                    setState(() => _page -= 1);
                                    _load();
                                  },
                            onNext: _page >= _totalPages
                                ? null
                                : () {
                                    setState(() => _page += 1);
                                    _load();
                                  },
                            onPageSizeChanged: (int v) {
                              setState(() {
                                _pageSize = v;
                                _page = 1;
                              });
                              _load();
                            },
                            onPageJump: (int v) {
                              final int target = v.clamp(1, _totalPages);
                              if (target == _page) {
                                return;
                              }
                              setState(() => _page = target);
                              _load();
                            },
                          );
                          if (constraints.maxWidth < _kWideLayoutBreakpoint) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                batchScroll,
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: pager,
                                  ),
                                ),
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: <Widget>[
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: batchScroll,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Flexible(
                                flex: 0,
                                fit: FlexFit.loose,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: pager,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<String> _extractStringList(dynamic raw) {
    if (raw is List) {
      return raw
          .map((item) => item.toString())
          .where((item) => item.trim().isNotEmpty)
          .toList();
    }
    if (raw is Map<String, dynamic>) {
      final data = raw['list'] ?? raw['items'] ?? raw['data'];
      if (data is List) {
        return data
            .map((item) => item.toString())
            .where((item) => item.trim().isNotEmpty)
            .toList();
      }
    }
    return <String>[];
  }
}

class _LinkRouterPagerBar extends StatelessWidget {
  const _LinkRouterPagerBar({
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
    required this.onPrev,
    required this.onNext,
    required this.onPageSizeChanged,
    required this.onPageJump,
  });

  final int page;
  final int pageSize;
  final int total;
  final int totalPages;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final ValueChanged<int> onPageSizeChanged;
  final ValueChanged<int> onPageJump;

  @override
  Widget build(BuildContext context) {
    final List<Widget> line = <Widget>[
      Text(
        '共 $total 条',
        style: const TextStyle(color: Color(0xFF6B7280), fontSize: 13),
      ),
      DropdownButton<int>(
        value: pageSize,
        style: const TextStyle(fontSize: 13, color: Color(0xFF374151)),
        items: const <DropdownMenuItem<int>>[
          DropdownMenuItem<int>(value: 10, child: Text('10条/页')),
          DropdownMenuItem<int>(value: 20, child: Text('20条/页')),
          DropdownMenuItem<int>(value: 50, child: Text('50条/页')),
          DropdownMenuItem<int>(value: 100, child: Text('100条/页')),
        ],
        onChanged: (int? v) {
          if (v != null) {
            onPageSizeChanged(v);
          }
        },
      ),
      IconButton(
        tooltip: '上一页',
        onPressed: onPrev,
        icon: const Icon(Icons.chevron_left, size: 18),
      ),
      Text(
        '$page',
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Color(0xFF2563EB),
        ),
      ),
      IconButton(
        tooltip: '下一页',
        onPressed: onNext,
        icon: const Icon(Icons.chevron_right, size: 18),
      ),
      SizedBox(
        height: 32,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            const Text(
              '前往',
              style: TextStyle(
                color: Color(0xFF6B7280),
                fontSize: 13,
                height: 1.0,
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 48,
              height: 32,
              child: TextField(
                textAlign: TextAlign.center,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 0,
                    vertical: 7,
                  ),
                  hintText: '$page',
                ),
                keyboardType: TextInputType.number,
                onSubmitted: (String value) {
                  final int? v = int.tryParse(value.trim());
                  if (v != null) {
                    onPageJump(v);
                  }
                },
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              '页',
              style: TextStyle(
                color: Color(0xFF6B7280),
                fontSize: 13,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        const double kPagerWrapBreakpoint = 560;
        if (c.maxWidth < kPagerWrapBreakpoint) {
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: line,
          );
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            line[0],
            const SizedBox(width: 10),
            line[1],
            const SizedBox(width: 6),
            line[2],
            const SizedBox(width: 4),
            line[3],
            const SizedBox(width: 4),
            line[4],
            const SizedBox(width: 10),
            line[5],
          ],
        );
      },
    );
  }
}

class LinkRouterCreatePage extends StatefulWidget {
  const LinkRouterCreatePage({super.key});

  @override
  State<LinkRouterCreatePage> createState() => _LinkRouterCreatePageState();
}

class _LinkRouterCreatePageState extends State<LinkRouterCreatePage> {
  final TextEditingController _controller = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    try {
      await context.read<RealModuleRepository>().create(
        'link-router',
        <String, dynamic>{'link': _controller.text.trim()},
      );
      if (!mounted) {
        return;
      }
      context.go('/link-management/link-router');
    } catch (e) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, ApiException.messageOf(e));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // 顶行单独减小左侧内边距（比 Transform 可靠）；表单区仍保持全站 20px。
    return ColoredBox(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
              0,
              AdminLayoutScope.pageHorizontalInsetOf(context),
              8,
            ),
            child: Row(
              children: <Widget>[
                _TitleLeadingBackChip(
                  onPressed: () => context.go('/link-management/link-router'),
                ),
                const SizedBox(width: 6),
                const Text(
                  '新增链接',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF334155),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  height: AppConstants.workbenchFilledButtonHeight,
                  child: FilledButton.icon(
                    style: _linkRouterWorkbenchPrimaryFilledStyle(),
                    onPressed: _saving ? null : _submit,
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(_saving ? '提交中...' : '提交创建'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: AdminLayoutScope.pageHorizontalInsetOf(context),
              ),
              child: SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const Text(
                      '链接文本，格式为：主域名|主机|分类|项目|元信息|模板标识',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        expands: true,
                        maxLines: null,
                        minLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        decoration: const InputDecoration(
                          hintText:
                              'baidu.com|www.baidu.com|www.baidu.com/news|www.baidu.com/news/1|word|index',
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PageInfoListPage extends StatefulWidget {
  const PageInfoListPage({super.key});

  @override
  State<PageInfoListPage> createState() => _PageInfoListPageState();
}

/// 表格数据区独立 [notifyListeners]，避免仅刷新行数据时重建列标题行。
class _PageInfoListTableData extends ChangeNotifier {
  bool loading = true;
  List<Map<String, dynamic>> _allRows = <Map<String, dynamic>>[];
  int page = 1;
  int pageSize = 20;
  final Set<int> selectedIds = <int>{};

  List<Map<String, dynamic>> get allRows => _allRows;

  int get totalPages {
    if (_allRows.isEmpty) {
      return 1;
    }
    return ((_allRows.length + pageSize - 1) / pageSize).floor();
  }

  List<Map<String, dynamic>> get pagedRows {
    if (_allRows.isEmpty) {
      return const <Map<String, dynamic>>[];
    }
    final int start = (page - 1) * pageSize;
    if (start >= _allRows.length) {
      return const <Map<String, dynamic>>[];
    }
    final int end = math.min(start + pageSize, _allRows.length);
    return _allRows.sublist(start, end);
  }

  bool get allOnCurrentPageSelected {
    final List<Map<String, dynamic>> pr = pagedRows;
    if (pr.isEmpty) {
      return false;
    }
    return pr.every((Map<String, dynamic> row) {
      final int? id = row['id'] as int?;
      return id != null && selectedIds.contains(id);
    });
  }

  /// 底部全选复选框：与表头勾选同一数据源。
  bool? get footerSelectAllCheckboxValue {
    final List<Map<String, dynamic>> pr = pagedRows;
    if (pr.isEmpty) {
      return false;
    }
    bool any = false;
    bool all = true;
    for (final Map<String, dynamic> row in pr) {
      final int? id = row['id'] as int?;
      if (id == null) {
        continue;
      }
      if (selectedIds.contains(id)) {
        any = true;
      } else {
        all = false;
      }
    }
    if (!any) {
      return false;
    }
    return all ? true : null;
  }

  void setLoading(bool v) {
    if (loading == v) {
      return;
    }
    loading = v;
    notifyListeners();
  }

  void replaceAllRows(List<Map<String, dynamic>> filtered) {
    _allRows = filtered;
    selectedIds.removeWhere(
      (int id) => !_allRows.any((Map<String, dynamic> r) => r['id'] == id),
    );
    final int maxPage = totalPages;
    if (page > maxPage) {
      page = maxPage;
    }
    notifyListeners();
  }

  void selectAllOnPage(bool? selected) {
    if (selected == true) {
      for (final Map<String, dynamic> r in pagedRows) {
        final int? id = r['id'] as int?;
        if (id != null) {
          selectedIds.add(id);
        }
      }
    } else {
      selectedIds.clear();
    }
    notifyListeners();
  }

  void toggleRowSelection(int id, bool? value) {
    if (value == true) {
      selectedIds.add(id);
    } else {
      selectedIds.remove(id);
    }
    notifyListeners();
  }

  void setPage(int p) {
    page = p;
    notifyListeners();
  }

  void setPageSize(int v) {
    pageSize = v;
    page = 1;
    notifyListeners();
  }
}

class _PageInfoListPageState extends State<PageInfoListPage> {
  static const double _kPageInfoFooterWideBreakpoint =
      AppBreakpoints.shellLayoutCompactMaxWidth;

  /// 与 [AppTheme.light] 主题主色一致。
  static const Color _kPrimary = Color(0xFF2563EB);

  final TextEditingController _keywordController = TextEditingController();
  List<DynamicColumnDef> _columns = DynamicListFieldsParser.pageInfoFallback();
  bool _pageInfoListFieldsReady = false;
  final Map<String, bool> _pageInfoColumnVisible = <String, bool>{};
  final List<String> _pageInfoColumnOrderKeys = <String>[];
  final _PageInfoListTableData _table = _PageInfoListTableData();
  bool _generating = false;
  String _searchField = 'link';
  bool _sortDesc = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _table.dispose();
    super.dispose();
  }

  List<DynamicColumnDef> _buildPageInfoColumnsZh(
      List<DynamicColumnDef> columns) {
    return _mapPageInfoColumnLabelsToZh(
      columns,
    ).where((DynamicColumnDef c) {
      final String k = c.key.trim().toLowerCase();
      final String l = c.label.trim().toLowerCase();
      const Set<String> denyKeys = <String>{
        'action',
        'actions',
        'operation',
        'operate',
        'op',
      };
      if (denyKeys.contains(k)) {
        return false;
      }
      if (l == '操作' || l.contains('详情')) {
        return false;
      }
      return true;
    }).toList();
  }

  void _syncPageInfoColumnMaps(List<DynamicColumnDef> columnsZh) {
    for (final DynamicColumnDef c in columnsZh) {
      _pageInfoColumnVisible.putIfAbsent(c.key, () => true);
    }
    _pageInfoColumnVisible.removeWhere((String key, _) =>
        !columnsZh.any((DynamicColumnDef c) => c.key == key));
    if (_pageInfoColumnOrderKeys.isEmpty) {
      _pageInfoColumnOrderKeys
          .addAll(columnsZh.map((DynamicColumnDef c) => c.key));
    } else {
      _pageInfoColumnOrderKeys.removeWhere(
          (String key) => !columnsZh.any((DynamicColumnDef c) => c.key == key));
      for (final DynamicColumnDef c in columnsZh) {
        if (!_pageInfoColumnOrderKeys.contains(c.key)) {
          _pageInfoColumnOrderKeys.add(c.key);
        }
      }
    }
  }

  bool _pageInfoColumnKeysChanged(List<DynamicColumnDef> next) {
    if (_columns.length != next.length) {
      return true;
    }
    for (var i = 0; i < next.length; i++) {
      if (_columns[i].key != next[i].key) {
        return true;
      }
    }
    return false;
  }

  Future<void> _refresh() async {
    _table.setLoading(true);
    var columns = _columns;
    bool pageInfoFieldsFetchOk = false;
    if (!_pageInfoListFieldsReady) {
      try {
        final rawFields =
            await context.read<ServerApi>().links.getPageInfoListFields();
        final parsed = DynamicListFieldsParser.parse(rawFields);
        if (parsed.isNotEmpty) {
          columns = parsed;
        }
        pageInfoFieldsFetchOk = true;
      } catch (_) {
        columns = DynamicListFieldsParser.pageInfoFallback();
      }
    }
    final String keyword = _keywordController.text.trim().toLowerCase();
    final rows = await context.read<RealModuleRepository>().list('page-info');
    final List<Map<String, dynamic>> filteredRows = keyword.isEmpty
        ? rows
        : rows.where((row) {
            final String value = _searchField == 'meta_data'
                ? '${row['meta_data'] ?? row['metaData'] ?? row['metadata'] ?? row['meta'] ?? ''}'
                : '${row['link'] ?? ''}';
            final String lower = value.toLowerCase();
            return lower.contains(keyword);
          }).toList(growable: false);
    filteredRows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      final DateTime ta = _parsePageInfoSortTime(a);
      final DateTime tb = _parsePageInfoSortTime(b);
      final int cmp = ta.compareTo(tb);
      return _sortDesc ? -cmp : cmp;
    });
    if (!mounted) {
      return;
    }
    final List<DynamicColumnDef> columnsZh = _buildPageInfoColumnsZh(columns);
    final bool awaitingFirstFields = !_pageInfoListFieldsReady;
    final bool needColumnFrame =
        awaitingFirstFields || _pageInfoColumnKeysChanged(columnsZh);
    if (needColumnFrame) {
      setState(() {
        _columns = columnsZh;
        _syncPageInfoColumnMaps(columnsZh);
        if (awaitingFirstFields && pageInfoFieldsFetchOk) {
          _pageInfoListFieldsReady = true;
        }
      });
    } else {
      _syncPageInfoColumnMaps(columnsZh);
    }
    _table.replaceAllRows(filteredRows);
    _table.setLoading(false);
  }

  double _pageInfoColumnWidth(DynamicColumnDef c) {
    final String k = c.key.toLowerCase();
    if (k == 'id') {
      return 56;
    }
    if (k == 'link') {
      return 210;
    }
    if (k == 'meta') {
      return 90;
    }
    if (k == 'title') {
      return 120;
    }
    if (k.contains('updated') || k.contains('created')) {
      return 172;
    }
    if (k.contains('thumbnail') || c.label.contains('主图')) {
      return 88;
    }
    return 96;
  }

  DateTime _parsePageInfoSortTime(Map<String, dynamic> row) {
    final String raw =
        '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'
            .trim();
    if (raw.isEmpty) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  List<DynamicColumnDef> _orderPageInfoColumns(List<DynamicColumnDef> cols) {
    if (_pageInfoColumnOrderKeys.isEmpty) {
      return cols;
    }
    final Map<String, DynamicColumnDef> m = <String, DynamicColumnDef>{
      for (final DynamicColumnDef c in cols) c.key: c,
    };
    final List<DynamicColumnDef> out = <DynamicColumnDef>[];
    for (final String key in _pageInfoColumnOrderKeys) {
      final DynamicColumnDef? c = m[key];
      if (c != null) {
        out.add(c);
        m.remove(key);
      }
    }
    for (final DynamicColumnDef c in cols) {
      if (m.containsKey(c.key)) {
        out.add(c);
      }
    }
    return out;
  }

  List<DynamicColumnDef> get _pageInfoVisibleColumns {
    final List<DynamicColumnDef> ordered = _orderPageInfoColumns(_columns);
    final List<DynamicColumnDef> list = ordered
        .where((DynamicColumnDef c) => _pageInfoColumnVisible[c.key] != false)
        .toList();
    if (list.isEmpty) {
      return ordered;
    }
    return list;
  }

  Future<void> _openPageInfoAiGenerateDialog() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'AI 生成页面信息',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _PageGeneratorAiTriggerPanel(
                    onSuccess: () {
                      Navigator.of(dialogContext).pop();
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) {
                          return;
                        }
                        AppNotice.showAuto(context, '页面生成任务已提交');
                        _refresh();
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showPageInfoColumnVisibilityDialog() async {
    final List<String> orderInit = <String>[];
    if (_pageInfoColumnOrderKeys.isNotEmpty) {
      orderInit.addAll(_pageInfoColumnOrderKeys);
    } else {
      orderInit.addAll(_columns.map((DynamicColumnDef c) => c.key));
    }
    orderInit.removeWhere(
      (String key) => !_columns.any((DynamicColumnDef c) => c.key == key),
    );
    for (final DynamicColumnDef c in _columns) {
      if (!orderInit.contains(c.key)) {
        orderInit.add(c.key);
      }
    }
    final Map<String, bool> visInit = <String, bool>{
      for (final DynamicColumnDef c in _columns)
        c.key: _pageInfoColumnVisible[c.key] != false,
    };
    final WorkbenchColumnConfigResult? r =
        await showDialog<WorkbenchColumnConfigResult>(
      context: context,
      builder: (BuildContext ctx) {
        return WorkbenchColumnConfigDialog(
          columns: _columns,
          initialOrder: orderInit,
          initialVisible: visInit,
        );
      },
    );
    if (r == null || !mounted) {
      return;
    }
    setState(() {
      _pageInfoColumnOrderKeys
        ..clear()
        ..addAll(r.order);
      for (final MapEntry<String, bool> e in r.visible.entries) {
        _pageInfoColumnVisible[e.key] = e.value;
      }
    });
  }

  Future<void> _batchDeletePageInfo(BuildContext context) async {
    if (_table.selectedIds.isEmpty) {
      AppNotice.showAuto(context, '请先勾选要删除的行');
      return;
    }
    final List<String> links = _table.allRows
        .where((Map<String, dynamic> r) =>
            _table.selectedIds.contains(r['id'] as int?))
        .map((Map<String, dynamic> r) => '${r['link'] ?? ''}'.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    if (links.isEmpty) {
      AppNotice.showAuto(context, '选中的行缺少有效链接，无法删除');
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('批量删除'),
        content: Text('确定删除选中的 ${links.length} 条页面信息吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    _table.setLoading(true);
    try {
      await context.read<ServerApi>().links.batchDeletePageInfo(links);
      if (!mounted) {
        return;
      }
      await _refresh();
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
      _table.setLoading(false);
    }
  }

  Future<void> _deletePageInfoRow(
      BuildContext context, Map<String, dynamic> row) async {
    final String link = '${row['link'] ?? ''}'.trim();
    if (link.isEmpty) {
      AppNotice.showAuto(context, '当前行缺少有效链接，无法删除');
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        final Color primary = Theme.of(ctx).colorScheme.primary;
        return AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('删除确认'),
          content: Text('确定删除链接 ${link.isEmpty ? '-' : link} 的页面信息吗？'),
          actions: <Widget>[
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: primary,
              ),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) {
      return;
    }
    _table.setLoading(true);
    try {
      await context.read<ServerApi>().links.batchDeletePageInfo(<String>[link]);
      if (!mounted) {
        return;
      }
      await _refresh();
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
      _table.setLoading(false);
    }
  }

  Future<void> _clearAllPageInfo(BuildContext context) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) {
        final Color primary = Theme.of(ctx).colorScheme.primary;
        return AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('清空所有数据'),
          content: const Text('该操作会清空全部页面信息记录，确定继续吗？'),
          actions: <Widget>[
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: primary,
              ),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('清空'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) {
      return;
    }
    _table.setLoading(true);
    try {
      await context.read<ServerApi>().links.clearPageInfo();
      if (!mounted) {
        return;
      }
      await _refresh();
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
      _table.setLoading(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '页面信息',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const Spacer(),
                  workbenchHeaderRefreshButton(
                    context,
                    onPressed: () => _refresh(),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _openPageInfoAiGenerateDialog(),
                      icon: const Icon(Icons.auto_awesome, size: 18),
                      label: const Text('AI生成页面'),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Container(
                            width: kWorkbenchSearchFieldDropdownWidth,
                            height: AppConstants.workbenchFilledButtonHeight,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              border:
                                  Border.all(color: const Color(0xFFD6DEEB)),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: DropdownButtonFormField<String>(
                              initialValue: _searchField,
                              iconSize: 20,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF0F172A),
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                              ),
                              items: const <DropdownMenuItem<String>>[
                                DropdownMenuItem<String>(
                                    value: 'link', child: Text('链接')),
                                DropdownMenuItem<String>(
                                  value: 'meta_data',
                                  child: Text('元信息'),
                                ),
                              ],
                              onChanged: (String? value) {
                                if (value == null) {
                                  return;
                                }
                                setState(() => _searchField = value);
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            width: kWorkbenchLinkRouterKeywordFieldWidth,
                            height: AppConstants.workbenchFilledButtonHeight,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(4),
                              border:
                                  Border.all(color: const Color(0xFFD6DEEB)),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: TextField(
                              controller: _keywordController,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF0F172A),
                              ),
                              textAlignVertical: TextAlignVertical.center,
                              decoration: InputDecoration(
                                hintText: '请输入搜索内容',
                                hintStyle: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF94A3B8),
                                ),
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 0,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                suffixIconConstraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                suffixIcon: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: IconButton(
                                    tooltip: '清空输入',
                                    icon: const Icon(Icons.close, size: 16),
                                    constraints: const BoxConstraints(
                                      minWidth: 20,
                                      minHeight: 36,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    onPressed: () {
                                      _keywordController.clear();
                                      setState(() {});
                                    },
                                  ),
                                ),
                              ),
                              onSubmitted: (_) => _refresh(),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: Size(
                                  88,
                                  AppConstants.workbenchFilledButtonHeight,
                                ),
                                maximumSize: Size(
                                  120,
                                  AppConstants.workbenchFilledButtonHeight,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 0,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              onPressed: () {
                                _table.setPage(1);
                                _refresh();
                              },
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(Icons.search, size: 18),
                                  SizedBox(width: 6),
                                  Text(
                                    '查询',
                                    style: TextStyle(fontSize: 14),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(
                            width: kWorkbenchToolbarIconSpacing,
                          ),
                          WorkbenchSortOrderMenuButton(
                            sortDesc: _sortDesc,
                            iconOutlineColor: _kPrimary,
                            onOrderSelected: (String v) {
                              final bool desc = v == 'DESC';
                              if (desc == _sortDesc) {
                                return;
                              }
                              setState(() => _sortDesc = desc);
                              _refresh();
                            },
                          ),
                          const Spacer(),
                          WorkbenchColumnConfigIconButton(
                            iconOutlineColor: _kPrimary,
                            onPressed: _showPageInfoColumnVisibilityDialog,
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical:
                              AppConstants.workbenchDividerToBodySpacing,
                        ),
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.zero,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Expanded(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(0, 0, 0, 8),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: <Widget>[
                                      FrozenDynamicSchemaTable(
                                        columns: _pageInfoVisibleColumns,
                                        rows: const <Map<String, dynamic>>[],
                                        bodyListenable: _table,
                                        bodyRowsGetter: () => _table.pagedRows,
                                        bodySelectedIdsGetter: () =>
                                            _table.selectedIds,
                                        showOuterBorder: false,
                                        outerBorderRadius: 0,
                                        flatTableBackground: true,
                                        checkboxActiveFillColor:
                                            const Color(0xFF5D72ED),
                                        headerHeight: 46,
                                        rowHeight: 48,
                                        cellHorizontalPadding: 4,
                                        columnWidthResolver:
                                            _pageInfoColumnWidth,
                                        showCheckboxColumn: true,
                                        pinCheckboxColumn: false,
                                        selectedIds: const <int>{},
                                        onSelectAll: _table.selectAllOnPage,
                                        onRowSelectionChanged:
                                            _table.toggleRowSelection,
                                        actionsColumnLabel: '操作',
                                        rightColumnWidth: 56,
                                        actionsBuilder: (
                                          BuildContext context,
                                          int index,
                                          Map<String, dynamic> row,
                                        ) {
                                          return IconButton(
                                            tooltip: '查看详情',
                                            onPressed: () => context.go(
                                              '/link-management/page-info/${row['id']}',
                                            ),
                                            style: const ButtonStyle(
                                              overlayColor:
                                                  WidgetStatePropertyAll(
                                                      Colors.transparent),
                                              splashFactory:
                                                  NoSplash.splashFactory,
                                            ),
                                            icon: const Icon(
                                              Icons.visibility_outlined,
                                              size: 18,
                                              color: Color(0xFF5D72ED),
                                            ),
                                            constraints: const BoxConstraints(
                                              minWidth: 28,
                                              minHeight: 28,
                                            ),
                                            padding: const EdgeInsets.all(4),
                                            visualDensity:
                                                VisualDensity.compact,
                                          );
                                        },
                                      ),
                                      ListenableBuilder(
                                        listenable: _table,
                                        builder:
                                            (BuildContext context, Widget? _) {
                                          if (!_table.loading) {
                                            return const SizedBox.shrink();
                                          }
                                          return const WorkbenchListTableBusyOverlay(
                                            progressColor: Color(0xFF5D72ED),
                                          );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(
                                  height: 1, color: Color(0xFFEFF2F6)),
                              ListenableBuilder(
                                listenable: _table,
                                builder: (BuildContext context, Widget? _) {
                                  final bool allPageSelected =
                                      _table.allOnCurrentPageSelected;
                                  final Color batchPrimary = _kPrimary;
                                  return Padding(
                                    padding:
                                        const EdgeInsets.fromLTRB(0, 10, 0, 14),
                                    child: LayoutBuilder(
                                      builder: (BuildContext context,
                                          BoxConstraints constraints) {
                                        final Widget batchScroll =
                                            SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: <Widget>[
                                              workbenchListCheckboxRail(
                                                context,
                                                height: AppConstants
                                                    .workbenchFilledButtonHeight,
                                                activeFillColor: batchPrimary,
                                                checkbox: Checkbox(
                                                  tristate: true,
                                                  value: _table
                                                      .footerSelectAllCheckboxValue,
                                                  onChanged: _table
                                                          .pagedRows.isEmpty
                                                      ? null
                                                      : _table.selectAllOnPage,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              SizedBox(
                                                height: AppConstants
                                                    .workbenchFilledButtonHeight,
                                                child: OutlinedButton.icon(
                                                  style:
                                                      _kTextLibraryBatchOutlinedStyle(
                                                    batchPrimary,
                                                  ),
                                                  onPressed: allPageSelected
                                                      ? () =>
                                                          _batchDeletePageInfo(
                                                              context)
                                                      : null,
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                    size: 18,
                                                  ),
                                                  label: const Text('批量删除'),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              SizedBox(
                                                height: AppConstants
                                                    .workbenchFilledButtonHeight,
                                                child: OutlinedButton.icon(
                                                  style:
                                                      _kTextLibraryBatchOutlinedStyle(
                                                    batchPrimary,
                                                  ),
                                                  onPressed: () =>
                                                      _clearAllPageInfo(
                                                          context),
                                                  icon: const Icon(
                                                    Icons.delete_sweep_outlined,
                                                    size: 18,
                                                  ),
                                                  label: const Text('清空所有数据'),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                        final Widget pager =
                                            _LinkRouterPagerBar(
                                          page: _table.page,
                                          pageSize: _table.pageSize,
                                          total: _table.allRows.length,
                                          totalPages: _table.totalPages,
                                          onPrev: _table.page <= 1
                                              ? null
                                              : () => _table.setPage(
                                                    _table.page - 1,
                                                  ),
                                          onNext:
                                              _table.page >= _table.totalPages
                                                  ? null
                                                  : () => _table.setPage(
                                                        _table.page + 1,
                                                      ),
                                          onPageSizeChanged: (int v) {
                                            _table.setPageSize(v);
                                          },
                                          onPageJump: (int v) {
                                            final int target = v.clamp(
                                              1,
                                              _table.totalPages,
                                            );
                                            if (target == _table.page) {
                                              return;
                                            }
                                            _table.setPage(target);
                                          },
                                        );
                                        if (constraints.maxWidth <
                                            _kPageInfoFooterWideBreakpoint) {
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: <Widget>[
                                              batchScroll,
                                              const SizedBox(height: 8),
                                              pager,
                                            ],
                                          );
                                        }
                                        return Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: <Widget>[
                                            Expanded(child: batchScroll),
                                            const SizedBox(width: 12),
                                            pager,
                                          ],
                                        );
                                      },
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PageInfoDetailDesignerPage extends StatefulWidget {
  const PageInfoDetailDesignerPage({
    required this.id,
    super.key,
  });

  final int id;

  @override
  State<PageInfoDetailDesignerPage> createState() =>
      _PageInfoDetailDesignerPageState();
}

class _PageInfoDetailDesignerPageState
    extends State<PageInfoDetailDesignerPage> {
  final TextEditingController _metaController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();
  final TextEditingController _jsonController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final TextEditingController _linkController = TextEditingController();
  final TextEditingController _thumbnailController = TextEditingController();
  bool _loading = true;

  final List<_EditableTextItem> _comments = <_EditableTextItem>[];
  final List<_EditableTextItem> _paragraphs = <_EditableTextItem>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _metaController.dispose();
    _titleController.dispose();
    _descController.dispose();
    _summaryController.dispose();
    _jsonController.dispose();
    _contentController.dispose();
    _linkController.dispose();
    _thumbnailController.dispose();
    for (final item in _comments) {
      item.controller.dispose();
    }
    for (final item in _paragraphs) {
      item.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final raw =
        await context.read<ServerApi>().links.getPageInfoById(widget.id);
    final row = _extractDetailRow(raw);
    if (!mounted) {
      return;
    }
    _metaController.text = '${row['meta'] ?? ''}';
    _titleController.text = '${row['title'] ?? ''}';
    _descController.text = '${row['description'] ?? ''}';
    _summaryController.text = '${row['summary'] ?? ''}';
    _jsonController.text = _metaDataFromRow(row);
    _contentController.text = '${row['content'] ?? ''}';
    _linkController.text = '${row['link'] ?? ''}';
    _thumbnailController.text = '${row['thumbnail_path'] ?? ''}';
    await _loadPageRelatedData();
    setState(() => _loading = false);
  }

  String _metaDataFromRow(Map<String, dynamic>? row) {
    if (row == null) {
      return '{}';
    }
    final dynamic raw = row['metaData'] ?? row['meta_data'] ?? row['metadata'];
    if (raw is Map || raw is List) {
      return const JsonEncoder.withIndent('  ').convert(raw);
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final parsed = json.decode(raw);
        if (parsed is Map || parsed is List) {
          return const JsonEncoder.withIndent('  ').convert(parsed);
        }
      } catch (_) {
        return raw;
      }
      return raw;
    }
    return '{}';
  }

  Future<void> _loadPageRelatedData() async {
    final link = _linkController.text.trim();
    if (link.isEmpty) {
      return;
    }
    try {
      final api = context.read<ServerApi>();
      final commentRaw = await api.links.getPageCommentList(link);
      final paragraphRaw = await api.links.getPageParagraphList(link);
      final commentRows = _extractRows(commentRaw);
      final paragraphRows = _extractRows(paragraphRaw);
      commentRows.sort(_comparePageSectionOrder);
      paragraphRows.sort(_comparePageSectionOrder);

      for (final item in _comments) {
        item.controller.dispose();
      }
      for (final item in _paragraphs) {
        item.controller.dispose();
      }

      _comments
        ..clear()
        ..addAll(
          commentRows.map(
            (row) => _EditableTextItem(
              id: int.tryParse('${row['id'] ?? ''}'),
              order: _extractPageSectionOrder(row),
              controller: TextEditingController(
                text: '${row['content'] ?? ''}',
              ),
            ),
          ),
        );
      _paragraphs
        ..clear()
        ..addAll(
          paragraphRows.map(
            (row) => _EditableTextItem(
              id: int.tryParse('${row['id'] ?? ''}'),
              order: _extractPageSectionOrder(row),
              controller: TextEditingController(
                text: '${row['content'] ?? ''}',
              ),
            ),
          ),
        );
    } catch (_) {
      // 页面主体仍可编辑，不因为评论/段落接口失败而阻塞。
    }
  }

  int _extractPageSectionOrder(Map<String, dynamic> row) {
    final dynamic raw = row['sort'] ??
        row['serial'] ??
        row['seq'] ??
        row['order'] ??
        row['index'];
    if (raw is num) {
      return raw.toInt();
    }
    return int.tryParse('$raw') ?? 0;
  }

  int _comparePageSectionOrder(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) {
    final int oa = _extractPageSectionOrder(a);
    final int ob = _extractPageSectionOrder(b);
    if (oa != ob) {
      return oa.compareTo(ob);
    }
    final int ia = int.tryParse('${a['id'] ?? 0}') ?? 0;
    final int ib = int.tryParse('${b['id'] ?? 0}') ?? 0;
    return ia.compareTo(ib);
  }

  Future<void> _savePage() async {
    if (!mounted) {
      return;
    }
    AppNotice.showAuto(context, '页面信息已调整为只读展示，不支持编辑保存');
  }

  List<Map<String, dynamic>> _extractRows(dynamic raw) {
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    if (raw is Map<String, dynamic>) {
      final list = raw['list'] ?? raw['items'] ?? raw['data'];
      if (list is List) {
        return list
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    }
    return <Map<String, dynamic>>[];
  }

  Future<void> _fillAi(TextEditingController controller, String label) async {
    if (!mounted) {
      return;
    }
    AppNotice.showAuto(context, 'AI 生成功能已下线');
  }

  String _extractText(dynamic raw) {
    if (raw == null) {
      return '';
    }
    if (raw is String) {
      return raw;
    }
    if (raw is List && raw.isNotEmpty) {
      return _extractText(raw.first);
    }
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      for (final key in <String>[
        'content',
        'text',
        'message',
        'result',
        'title',
        'summary',
        'description',
      ]) {
        final value = map[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
    }
    return raw.toString();
  }

  Future<void> _deletePageComment(_EditableTextItem item) async {
    if (!mounted) {
      return;
    }
    AppNotice.showAuto(context, '评论编辑功能已下线');
  }

  Future<void> _deletePageParagraph(_EditableTextItem item) async {
    if (!mounted) {
      return;
    }
    AppNotice.showAuto(context, '段落编辑功能已下线');
  }

  Future<void> _fillAiComment(_EditableTextItem item) async {
    if (!mounted) {
      return;
    }
    AppNotice.showAuto(context, 'AI 生成功能已下线');
  }

  Future<void> _fillAiParagraph(_EditableTextItem item) async {
    if (!mounted) {
      return;
    }
    AppNotice.showAuto(context, 'AI 生成功能已下线');
  }

  @override
  Widget build(BuildContext context) {
    // 与「新增链接」一致：顶行单独减小左侧内边距，正文区保持全站 20px，标题与下方正文左缘对齐。
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          ignoring: _loading,
          child: ColoredBox(
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
                    0,
                    AdminLayoutScope.pageHorizontalInsetOf(context),
                    8,
                  ),
                  child: Row(
                    children: <Widget>[
                      _TitleLeadingBackChip(
                        onPressed: () =>
                            context.go('/link-management/page-info'),
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          '页面信息详情',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: AdminLayoutScope.pageHorizontalInsetOf(context),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          flex: 3,
                          child: ListView(
                            children: <Widget>[
                              SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const SectionTitle(title: '商品信息'),
                                    const SizedBox(height: 16),
                                    LabeledField(
                                      label: '标题',
                                      child: TextField(
                                        controller: _titleController,
                                        readOnly: true,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    LabeledField(
                                      label: '页面描述',
                                      child: TextField(
                                        controller: _descController,
                                        maxLines: 4,
                                        readOnly: true,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    LabeledField(
                                      label: '摘要',
                                      child: TextField(
                                        controller: _summaryController,
                                        maxLines: 4,
                                        readOnly: true,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    LabeledField(
                                      label: '内容',
                                      child: TextField(
                                        controller: _contentController,
                                        minLines: 8,
                                        maxLines: 12,
                                        readOnly: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const SectionTitle(
                                      title: '页面评论',
                                      trailing: Text(
                                        '只读',
                                        style:
                                            TextStyle(color: Color(0xFF64748B)),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (_comments.isEmpty)
                                      const Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 12),
                                        child: Text(
                                          '暂无评论数据',
                                          style: TextStyle(
                                              color: Color(0xFF64748B)),
                                        ),
                                      )
                                    else
                                      ..._comments.asMap().entries.map(
                                            (entry) => ReadOnlyListRow(
                                              title:
                                                  '评论 #${entry.value.order > 0 ? entry.value.order : entry.key + 1}',
                                              content:
                                                  entry.value.controller.text,
                                            ),
                                          ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const SectionTitle(
                                      title: '页面段落',
                                      trailing: Text(
                                        '只读',
                                        style:
                                            TextStyle(color: Color(0xFF64748B)),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (_paragraphs.isEmpty)
                                      const Padding(
                                        padding:
                                            EdgeInsets.symmetric(vertical: 12),
                                        child: Text(
                                          '暂无段落数据',
                                          style: TextStyle(
                                              color: Color(0xFF64748B)),
                                        ),
                                      )
                                    else
                                      ..._paragraphs.asMap().entries.map(
                                            (entry) => ReadOnlyListRow(
                                              title:
                                                  '段落 #${entry.value.order > 0 ? entry.value.order : entry.key + 1}',
                                              content:
                                                  entry.value.controller.text,
                                            ),
                                          ),
                                           const SizedBox(height: 12),
                                    LabeledField(
                                      label: '元数据（JSON）',
                                      child: ReadOnlyCodePanel(
                                        content: _jsonController.text,
                                        minHeight: 200,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: ListView(
                            children: <Widget>[
                              SectionCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const SectionTitle(title: '页面信息概览'),
                                    const SizedBox(height: 12),
                                    LabeledField(
                                      label: '元信息',
                                      child: TextField(
                                        controller: _metaController,
                                        readOnly: true,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    LabeledField(
                                      label: '链接',
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: TextButton.icon(
                                          onPressed: () {
                                            final String url = _buildPreviewUrl(
                                                _linkController.text.trim());
                                            if (url.isEmpty) {
                                              AppNotice.showAuto(
                                                  context, '链接为空，无法打开');
                                              return;
                                            }
                                            openUrlInNewTab(url);
                                          },
                                          icon: const Icon(Icons.open_in_new,
                                              size: 16),
                                          label: Text(
                                            _linkController.text.trim().isEmpty
                                                ? '暂无链接'
                                                : _linkController.text.trim(),
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 1,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_loading)
          const WorkbenchListTableBusyOverlay(
            progressColor: Color(0xFF2563EB),
          ),
      ],
    );
  }

  void _showLinkEditDialog(BuildContext context) {
    final controller = TextEditingController(text: _linkController.text);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改页面链接'),
        content: TextField(controller: controller),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              setState(() => _linkController.text = controller.text.trim());
              Navigator.of(context).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _showPreviewDialog(BuildContext context) async {
    final url = _buildPreviewUrl(_linkController.text.trim());
    if (url.isEmpty) {
      AppNotice.showAuto(context, '请先填写页面链接');
      return;
    }
    openUrlInNewTab(url);
  }

  Future<void> _showShareDialog(BuildContext context) async {
    final url = _buildPreviewUrl(_linkController.text.trim());
    if (url.isEmpty) {
      AppNotice.showAuto(context, '请先填写页面链接');
      return;
    }
    final shareText = '${_titleController.text.trim()}\n$url';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('分享内容'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              '以下内容可直接复制发送：',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 10),
            SelectableText(shareText),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
          FilledButton.icon(
            onPressed: () async {
              final bool ok = await tryCopyPlainText(shareText);
              if (!dialogContext.mounted) {
                return;
              }
              if (!ok) {
                AppNotice.errorRoot(
                  '复制失败，请手动复制。Web 在 HTTP 下剪贴板受限，生产环境请使用 HTTPS',
                );
                return;
              }
              Navigator.of(dialogContext).pop();
              if (!mounted) {
                return;
              }
              AppNotice.showAuto(context, '分享内容已复制');
            },
            icon: const Icon(Icons.content_copy_outlined, size: 16),
            label: const Text('复制分享文案'),
          ),
        ],
      ),
    );
  }

  String _buildPreviewUrl(String link) {
    final l = link.trim();
    if (l.isEmpty) {
      return '';
    }
    if (l.startsWith('http://') || l.startsWith('https://')) {
      return l;
    }
    if (l.startsWith('/')) {
      return l;
    }
    return 'https://$l';
  }

  Future<void> _showThumbnailPathDialog(BuildContext context) async {
    final controller = TextEditingController(text: _thumbnailController.text);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('主图路径'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: '图片 URL 或站点内静态资源路径，保存后生效',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                _thumbnailController.text = controller.text.trim();
              });
              Navigator.of(dialogContext).pop();
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
  }
}

class MetadataWorkbenchPage extends StatefulWidget {
  const MetadataWorkbenchPage({super.key});

  @override
  State<MetadataWorkbenchPage> createState() => _MetadataWorkbenchPageState();
}

class _MetadataWorkbenchPageState extends State<MetadataWorkbenchPage> {
  final TextEditingController _keywordController = TextEditingController();
  List<DynamicColumnDef> _columns = DynamicListFieldsParser.metadataFallback();
  final Map<String, bool> _columnVisible = <String, bool>{};
  final List<String> _columnOrderKeys = <String>[];
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  bool _tableBusy = true;
  String? _error;
  String _searchField = 'theme';
  bool _sortDesc = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _tableBusy = true;
      _error = null;
    });
    var columns = DynamicListFieldsParser.metadataFallback();
    try {
      final rawFields =
          await context.read<ServerApi>().links.getMetaDataListFields();
      final parsed = DynamicListFieldsParser.parse(rawFields);
      if (parsed.isNotEmpty) {
        columns = parsed;
      }
    } catch (_) {
      // 使用默认列
    }
    try {
      final String keyword = _keywordController.text.trim().toLowerCase();
      final rows = await context.read<RealModuleRepository>().list('metadata');
      final List<Map<String, dynamic>> filteredRows = keyword.isEmpty
          ? rows
          : rows.where((Map<String, dynamic> row) {
              final String value = '${row[_searchField] ?? ''}'.toLowerCase();
              return value.contains(keyword);
            }).toList(growable: false);
      filteredRows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
        final DateTime ta = _parseSortTime(a);
        final DateTime tb = _parseSortTime(b);
        final int cmp = ta.compareTo(tb);
        return _sortDesc ? -cmp : cmp;
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _columns = columns;
        for (final DynamicColumnDef c in columns) {
          _columnVisible.putIfAbsent(c.key, () => true);
        }
        _columnVisible.removeWhere(
          (String key, _) => !columns.any((DynamicColumnDef c) => c.key == key),
        );
        if (_columnOrderKeys.isEmpty) {
          _columnOrderKeys.addAll(columns.map((DynamicColumnDef c) => c.key));
        } else {
          _columnOrderKeys.removeWhere(
            (String key) => !columns.any((DynamicColumnDef c) => c.key == key),
          );
          for (final DynamicColumnDef c in columns) {
            if (!_columnOrderKeys.contains(c.key)) {
              _columnOrderKeys.add(c.key);
            }
          }
        }
        _rows = filteredRows;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = ApiException.messageOf(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _tableBusy = false;
        });
      }
    }
  }

  DateTime _parseSortTime(Map<String, dynamic> row) {
    final String raw =
        '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'
            .trim();
    if (raw.isEmpty) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  List<DynamicColumnDef> get _visibleColumns {
    final List<DynamicColumnDef> ordered = _orderColumns(_columns);
    final List<DynamicColumnDef> list = ordered
        .where((DynamicColumnDef c) => _columnVisible[c.key] != false)
        .toList();
    if (list.isEmpty) {
      return ordered;
    }
    return list;
  }

  List<DynamicColumnDef> _orderColumns(List<DynamicColumnDef> cols) {
    if (_columnOrderKeys.isEmpty) {
      return cols;
    }
    final Map<String, DynamicColumnDef> m = <String, DynamicColumnDef>{
      for (final DynamicColumnDef c in cols) c.key: c,
    };
    final List<DynamicColumnDef> out = <DynamicColumnDef>[];
    for (final String key in _columnOrderKeys) {
      final DynamicColumnDef? c = m[key];
      if (c != null) {
        out.add(c);
        m.remove(key);
      }
    }
    for (final DynamicColumnDef c in cols) {
      if (m.containsKey(c.key)) {
        out.add(c);
      }
    }
    return out;
  }

  Future<void> _showColumnVisibilityDialog() async {
    final List<String> orderInit = <String>[];
    if (_columnOrderKeys.isNotEmpty) {
      orderInit.addAll(_columnOrderKeys);
    } else {
      orderInit.addAll(_columns.map((DynamicColumnDef c) => c.key));
    }
    orderInit.removeWhere(
      (String key) => !_columns.any((DynamicColumnDef c) => c.key == key),
    );
    for (final DynamicColumnDef c in _columns) {
      if (!orderInit.contains(c.key)) {
        orderInit.add(c.key);
      }
    }
    final Map<String, bool> visInit = <String, bool>{
      for (final DynamicColumnDef c in _columns)
        c.key: _columnVisible[c.key] != false,
    };
    final WorkbenchColumnConfigResult? r =
        await showDialog<WorkbenchColumnConfigResult>(
      context: context,
      builder: (BuildContext ctx) {
        return WorkbenchColumnConfigDialog(
          columns: _columns,
          initialOrder: orderInit,
          initialVisible: visInit,
        );
      },
    );
    if (r == null || !mounted) {
      return;
    }
    setState(() {
      _columnOrderKeys
        ..clear()
        ..addAll(r.order);
      for (final MapEntry<String, bool> e in r.visible.entries) {
        _columnVisible[e.key] = e.value;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AdminPageFrame(
      title: '元数据',
      actions: const <Widget>[],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SectionCard(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      SizedBox(
                        width: kWorkbenchSearchFieldDropdownWidth,
                        height: 36,
                        child: DropdownButtonFormField<String>(
                          initialValue: _searchField,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Color(0xFF0F172A),
                          ),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                                horizontal: 12, vertical: 0),
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(4)),
                              borderSide: BorderSide(color: Color(0xFFD6DEEB)),
                            ),
                          ),
                          items: const <DropdownMenuItem<String>>[
                            DropdownMenuItem<String>(
                                value: 'theme', child: Text('主题')),
                            DropdownMenuItem<String>(
                                value: 'prefix', child: Text('前缀')),
                            DropdownMenuItem<String>(
                                value: 'content', child: Text('内容')),
                          ],
                          onChanged: (String? value) {
                            if (value == null) {
                              return;
                            }
                            setState(() => _searchField = value);
                          },
                        ),
                      ),
                      SizedBox(
                        width: kWorkbenchKeywordFieldWidth,
                        height: 36,
                        child: TextField(
                          controller: _keywordController,
                          textAlignVertical: TextAlignVertical.center,
                          decoration: InputDecoration(
                            hintText: '请输入搜索内容',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 0),
                            border: const OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(4)),
                              borderSide: BorderSide(color: Color(0xFFD6DEEB)),
                            ),
                            suffixIcon: IconButton(
                              tooltip: '清空输入',
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () {
                                _keywordController.clear();
                                setState(() {});
                              },
                            ),
                          ),
                          onSubmitted: (_) => _load(),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.search, size: 18),
                        label: const Text('查询'),
                      ),
                      WorkbenchSortOrderMenuButton(
                        sortDesc: _sortDesc,
                        onOrderSelected: (String value) {
                          final bool desc = value == 'DESC';
                          if (desc == _sortDesc) {
                            return;
                          }
                          setState(() => _sortDesc = desc);
                          _load();
                        },
                      ),
                      const SizedBox(
                        width: kWorkbenchToolbarIconSpacing,
                      ),
                      WorkbenchColumnConfigIconButton(
                        onPressed: _showColumnVisibilityDialog,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: _error != null
                ? ErrorCard(message: _error!)
                : Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      SectionCard(
                        padding: EdgeInsets.zero,
                        child: _rows.isEmpty
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text(
                                    '暂无元数据',
                                    style: TextStyle(color: Color(0xFF64748B)),
                                  ),
                                ),
                              )
                            : Padding(
                                padding: const EdgeInsets.fromLTRB(0, 8, 0, 14),
                                child: FrozenDynamicSchemaTable(
                                  columns: _visibleColumns,
                                  rows: _rows,
                                  showCheckboxColumn: false,
                                  showOuterBorder: false,
                                  outerBorderRadius: 0,
                                  flatTableBackground: true,
                                  actionsColumnLabel: '操作',
                                  rightColumnWidth: 104,
                                  actionsBuilder: (BuildContext context,
                                      int index, Map<String, dynamic> row) {
                                    return TextButton(
                                      onPressed: () => context
                                          .go('/link-management/metadata/'
                                              '${row['id']}'),
                                      child: const Text('查看 JSON'),
                                    );
                                  },
                                ),
                              ),
                      ),
                      if (_tableBusy) const WorkbenchListTableBusyOverlay(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class MetadataJsonPage extends StatelessWidget {
  const MetadataJsonPage({
    required this.id,
    super.key,
  });

  final int id;

  String _beautifyMetadataKey(String key) {
    const labels = <String, String>{
      'id': '记录 ID',
      'prefix': '站群标签前缀',
      'theme': '主题',
      'content': '同步内容',
      'updated_at': '更新时间',
      'created_at': '创建时间',
      'link': '关联链接',
      'title': '标题',
      'description': '描述',
      'summary': '摘要',
    };
    return labels[key] ?? key;
  }

  List<MapEntry<String, dynamic>> _displayEntries(Map<String, dynamic> row) {
    final entries = row.entries.toList();
    entries.sort((a, b) {
      final bool aCore = const <String>{
        'id',
        'prefix',
        'theme',
        'content',
        'updated_at',
      }.contains(a.key);
      final bool bCore = const <String>{
        'id',
        'prefix',
        'theme',
        'content',
        'updated_at',
      }.contains(b.key);
      if (aCore == bCore) {
        return a.key.compareTo(b.key);
      }
      return aCore ? -1 : 1;
    });
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: context.read<RealModuleRepository>().getById('metadata', id),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Stack(
            fit: StackFit.expand,
            children: <Widget>[
              ColoredBox(
                color: Colors.white,
                child: SizedBox.expand(),
              ),
              WorkbenchListTableBusyOverlay(),
            ],
          );
        }
        final row = snapshot.data ?? <String, dynamic>{};
        final pretty = const JsonEncoder.withIndent('  ').convert(row);
        return AdminPageFrame(
          title: '元数据 JSON 详情',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SectionTitle(title: '站群标签使用说明'),
                    const SizedBox(height: 10),
                    const Text(
                      '元数据用于承接其他系统同步过来的主题标签与描述信息，建议先看可视化字段，再按需查看原始 JSON。',
                      style: TextStyle(color: Color(0xFF64748B), height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        StatusChip(
                            text: '主题: ${row['theme'] ?? ''}',
                            color: const Color(0xFF2563EB)),
                        StatusChip(
                            text: '前缀: ${row['prefix'] ?? ''}',
                            color: const Color(0xFF7C3AED)),
                        StatusChip(
                            text: '记录ID: ${row['id'] ?? '-'}',
                            color: const Color(0xFF0EA5E9)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const SectionTitle(title: '可视化字段'),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: _displayEntries(row).map((entry) {
                        return Container(
                          width: 320,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                _beautifyMetadataKey(entry.key),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF334155),
                                ),
                              ),
                              const SizedBox(height: 6),
                              SelectableText(
                                '${entry.value ?? ''}',
                                style: const TextStyle(
                                  color: Color(0xFF0F172A),
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SectionTitle(title: '原始 JSON'),
                      const SizedBox(height: 12),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: SingleChildScrollView(
                            child: SelectableText(
                              pretty,
                              style: const TextStyle(
                                color: Color(0xFFE2E8F0),
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 文本库底部「批量删除 / 清空」：透明底、主题色描边；禁用时浅灰边与字色（高度 36 与「新增文本」一致）。
ButtonStyle _kTextLibraryBatchOutlinedStyle(Color primary) {
  const double h = AppConstants.workbenchFilledButtonHeight;
  const Color disabledFg = Color(0xFF94A3B8);
  const Color disabledBorder = Color(0xFFE2E8F0);
  return OutlinedButton.styleFrom(
    minimumSize: const Size(0, h),
    maximumSize: const Size(double.infinity, h),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    elevation: 0,
    shadowColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    backgroundColor: Colors.transparent,
    disabledBackgroundColor: Colors.transparent,
    foregroundColor: primary,
    disabledForegroundColor: disabledFg,
    iconColor: primary,
    disabledIconColor: disabledFg,
    side: BorderSide(color: primary, width: 1),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
  ).copyWith(
    side: WidgetStateBorderSide.resolveWith((Set<WidgetState> s) {
      if (s.contains(WidgetState.disabled)) {
        return const BorderSide(color: disabledBorder, width: 1);
      }
      return BorderSide(color: primary, width: 1);
    }),
    overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
  );
}

/// 文件库「批量删除 / 清空」及目录管理弹窗内同功能按钮：高度与顶栏「上传文件」「+ 新增」一致。
ButtonStyle _kFileLibraryWorkbenchOutlinedStyle(Color primary) {
  const double h = AppConstants.workbenchFilledButtonHeight;
  return ButtonStyle(
    minimumSize: WidgetStatePropertyAll<Size>(Size(0, h)),
    maximumSize: WidgetStatePropertyAll<Size>(Size(double.infinity, h)),
    padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(horizontal: 12, vertical: 0),
    ),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    elevation: const WidgetStatePropertyAll<double>(0),
    shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    backgroundColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) {
      if (s.contains(WidgetState.disabled)) {
        return const Color(0xFF94A3B8);
      }
      return primary;
    }),
    side: WidgetStateBorderSide.resolveWith((Set<WidgetState> s) {
      if (s.contains(WidgetState.disabled)) {
        return const BorderSide(color: Color(0xFFE2E8F0), width: 1);
      }
      return BorderSide(color: primary, width: 1);
    }),
    overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    shape: const WidgetStatePropertyAll<OutlinedBorder>(
      RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4))),
    ),
  );
}

/// 目录管理弹窗底部「批量删除 / 清空」：与标题栏「+ 新增」同为 [FilledButton] 布局（等高），外观为白底描边。
ButtonStyle _kPathDialogBatchFilledOutlineStyle(Color primary) {
  const double h = AppConstants.workbenchFilledButtonHeight;
  return ButtonStyle(
    minimumSize: const WidgetStatePropertyAll<Size>(Size(0, h)),
    maximumSize: WidgetStatePropertyAll<Size>(Size(double.infinity, h)),
    padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
      EdgeInsets.symmetric(horizontal: 12, vertical: 0),
    ),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.compact,
    elevation: const WidgetStatePropertyAll<double>(0),
    shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    backgroundColor: const WidgetStatePropertyAll<Color>(Colors.white),
    foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> s) {
      if (s.contains(WidgetState.disabled)) {
        return const Color(0xFF94A3B8);
      }
      return primary;
    }),
    side: WidgetStateBorderSide.resolveWith((Set<WidgetState> s) {
      if (s.contains(WidgetState.disabled)) {
        return const BorderSide(color: Color(0xFFE2E8F0), width: 1);
      }
      return BorderSide(color: primary, width: 1);
    }),
    overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
    shape: WidgetStatePropertyAll<OutlinedBorder>(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
  );
}

class TextLibraryShowcasePage extends StatefulWidget {
  const TextLibraryShowcasePage({super.key});

  @override
  State<TextLibraryShowcasePage> createState() =>
      _TextLibraryShowcasePageState();
}

class _TextLibraryShowcasePageState extends State<TextLibraryShowcasePage> {
  /// 与 [AppTheme.light] 中 ColorScheme.primary 一致，保证顶栏/底部/查询按钮主色统一。
  static const Color _kTextLibPrimary = Color(0xFF2563EB);

  final TextEditingController _keywordController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  final Set<int> _selectedIds = <int>{};

  /// 表格区加载遮罩（与链接路由一致）。
  bool _tableBusy = true;

  /// 客户端列表按更新时间排序：true 为降序（新在前）。
  bool _textSortDesc = true;

  /// 与列表请求体中的检索字段一致（仅 title / label，与接口文档一致）。
  String _textSearchField = 'title';

  String _textSearchHintForField(String field) {
    switch (field) {
      case 'label':
        return '按标识搜索';
      case 'title':
      default:
        return '按标题搜索';
    }
  }

  /// true 为卡片宫格；false 为与文件库列表同款 [DataTable]。
  bool _textGridMode = true;
  List<String> _textListColumnOrderKeys = <String>[];
  Map<String, bool> _textListColumnVisible = <String, bool>{};
  List<DynamicColumnDef> _textTableColumnDefs =
      DynamicListFieldsParser.textLibraryFallback();

  /// 列表/卡片客户端分页（与接口全量列表配合）。
  int _textListPage = 1;
  int _textListPageSize = 20;

  @override
  void initState() {
    super.initState();
    const Set<String> kFields = <String>{'title', 'label'};
    if (!kFields.contains(_textSearchField)) {
      _textSearchField = 'title';
    }
    final List<DynamicColumnDef> initDefs = _textTableColumnDefs;
    _textListColumnOrderKeys =
        initDefs.map((DynamicColumnDef e) => e.key).toList();
    _textListColumnVisible = <String, bool>{
      for (final DynamicColumnDef c in initDefs) c.key: true,
    };
    _load();
    _refreshTextTableFields();
    _loadTextSettings();
  }

  Future<void> _loadTextSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _textGridMode = prefs.getBool('text_grid_mode') ?? true;
      final savedOrder = prefs.getStringList('text_col_order');
      if (savedOrder != null && savedOrder.isNotEmpty) {
        _textListColumnOrderKeys = List<String>.from(savedOrder);
      }
      final savedVisRaw = prefs.getString('text_col_vis');
      if (savedVisRaw != null && savedVisRaw.isNotEmpty) {
        try {
          final map = json.decode(savedVisRaw) as Map<String, dynamic>;
          _textListColumnVisible = map.map((k, v) => MapEntry(k, v == true));
        } catch (_) {}
      }
    });
  }

  Future<void> _saveTextGridMode(bool v) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('text_grid_mode', v);
  }

  Future<void> _saveTextColumnSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('text_col_order', _textListColumnOrderKeys);
    await prefs.setString('text_col_vis', json.encode(_textListColumnVisible));
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    setState(() => _tableBusy = true);
    try {
      final rows = await context.read<RealModuleRepository>().list(
            'text-library',
            keyword: _keywordController.text.trim(),
            searchField: _textSearchField,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _rows = rows;
        _textListPage = 1;
        _selectedIds.removeWhere(
          (int id) => !_rows.any((Map<String, dynamic> r) => r['id'] == id),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _tableBusy = false);
      }
    }
  }

  Future<void> _openTextEditor({int? id}) async {
    final changed = await context.push<bool>(
      id == null
          ? '/site-content/text-library/create'
          : '/site-content/text-library/$id/edit',
    );
    if (changed == true) {
      await _load(silent: true);
    }
  }

  Future<void> _deleteText(int id) async {
    try {
      await context.read<RealModuleRepository>().delete('text-library', id);
      _selectedIds.remove(id);
      await _load(silent: true);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    }
  }

  Future<void> _batchDeleteSelected() async {
    if (_selectedIds.isEmpty) {
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('批量删除'),
        content: Text('确定删除选中的 ${_selectedIds.length} 条站点文本？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<ServerApi>().content.batchDeleteSiteText(
            _selectedIds.toList(),
          );
      if (!mounted) {
        return;
      }
      setState(() => _selectedIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    }
  }

  Future<void> _clearAllSiteTexts() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('清空所有站点文本'),
        content: const Text(
          '将删除全部站点文本记录，操作不可恢复。是否继续？',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<ServerApi>().content.deleteAllSiteText();
      if (!mounted) {
        return;
      }
      setState(() => _selectedIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    }
  }

  DateTime _parseTextRowTime(Map<String, dynamic> row) {
    final String raw =
        '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'
            .trim();
    if (raw.isEmpty) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  bool _everyVisibleSelected(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    for (final Map<String, dynamic> r in rows) {
      if (!_selectedIds.contains(r['id'] as int)) {
        return false;
      }
    }
    return true;
  }

  bool _someVisibleSelected(List<Map<String, dynamic>> rows) {
    for (final Map<String, dynamic> r in rows) {
      if (_selectedIds.contains(r['id'] as int)) {
        return true;
      }
    }
    return false;
  }

  bool? _selectAllCheckboxValue(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    if (_everyVisibleSelected(rows)) {
      return true;
    }
    if (_someVisibleSelected(rows)) {
      return null;
    }
    return false;
  }

  void _onSelectAllChanged(
    List<Map<String, dynamic>> rows,
    bool? next,
  ) {
    if (rows.isEmpty) {
      return;
    }
    setState(() {
      if (next == true) {
        for (final Map<String, dynamic> r in rows) {
          _selectedIds.add(r['id'] as int);
        }
      } else {
        for (final Map<String, dynamic> r in rows) {
          _selectedIds.remove(r['id'] as int);
        }
      }
    });
  }

  String _textContentPreview(Map<String, dynamic> row) {
    final String s = _textLibraryRawContent(row);
    if (s.length <= 100) {
      return s;
    }
    return '${s.substring(0, 100)}…';
  }

  String _textRowTimeLabel(Map<String, dynamic> row) {
    final String raw =
        '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'
            .trim();
    return DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(
        raw.isEmpty ? null : raw);
  }

  Future<void> _refreshTextTableFields() async {
    try {
      final dynamic raw =
          await context.read<ServerApi>().content.getSiteTextListFields();
      final List<DynamicColumnDef> parsed = DynamicListFieldsParser.parse(raw);
      if (!mounted || parsed.isEmpty) {
        return;
      }
      setState(() {
        _textTableColumnDefs = parsed;
        final Set<String> keys =
            parsed.map((DynamicColumnDef e) => e.key).toSet();
        _textListColumnOrderKeys.removeWhere((String k) => !keys.contains(k));
        for (final DynamicColumnDef c in parsed) {
          if (!_textListColumnOrderKeys.contains(c.key)) {
            _textListColumnOrderKeys.add(c.key);
          }
          _textListColumnVisible.putIfAbsent(c.key, () => true);
        }
      });
    } catch (_) {
      // 保持 [textLibraryFallback]
    }
  }

  List<DynamicColumnDef> _visibleOrderedTextListColumns() {
    final Map<String, DynamicColumnDef> byKey = <String, DynamicColumnDef>{
      for (final DynamicColumnDef c in _textTableColumnDefs) c.key: c,
    };
    final List<DynamicColumnDef> out = <DynamicColumnDef>[];
    for (final String k in _textListColumnOrderKeys) {
      if (_textListColumnVisible[k] == false) {
        continue;
      }
      final DynamicColumnDef? c = byKey[k];
      if (c != null) {
        out.add(c);
      }
    }
    return out;
  }

  String _textListCellText(Map<String, dynamic> row, String columnKey) {
    switch (columnKey) {
      case 'content':
        return _textContentPreview(row);
      case 'updated_at':
      case 'updatedAt':
        return _textRowTimeLabel(row);
      case 'created_at':
      case 'createdAt':
        return DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(
          row['created_at'] ?? row['createdAt'],
        );
      default:
        return '${row[columnKey] ?? ''}'.trim();
    }
  }

  Future<void> _openTextListColumnConfig() async {
    final List<DynamicColumnDef> defs = _textTableColumnDefs;
    final List<String> orderInit = List<String>.from(_textListColumnOrderKeys);
    orderInit.removeWhere(
      (String k) => !defs.any((DynamicColumnDef c) => c.key == k),
    );
    for (final DynamicColumnDef c in defs) {
      if (!orderInit.contains(c.key)) {
        orderInit.add(c.key);
      }
    }
    final Map<String, bool> visInit = <String, bool>{
      for (final DynamicColumnDef c in defs)
        c.key: _textListColumnVisible[c.key] != false,
    };
    final WorkbenchColumnConfigResult? r =
        await showDialog<WorkbenchColumnConfigResult>(
      context: context,
      builder: (BuildContext ctx) => WorkbenchColumnConfigDialog(
        columns: defs,
        initialOrder: orderInit,
        initialVisible: visInit,
      ),
    );
    if (r == null || !mounted) {
      return;
    }
    setState(() {
      _textListColumnOrderKeys
        ..clear()
        ..addAll(r.order);
      for (final MapEntry<String, bool> e in r.visible.entries) {
        _textListColumnVisible[e.key] = e.value;
      }
      _saveTextColumnSettings();
    });
  }

  String _textLibraryColumnHeadingZh(String key, String serverLabel) {
    final String k = key.trim().toLowerCase();
    const Map<String, String> zh = <String, String>{
      'id': 'ID',
      'title': '标题',
      'label': '标签',
      'content': '内容',
      'updated_at': '更新时间',
      'updatedat': '更新时间',
      'created_at': '创建时间',
      'createdat': '创建时间',
    };
    return zh[k] ?? serverLabel;
  }

  /// 与文件库列表模式同款 [DataTable] 样式（[LinkRouterTableStyle]）。
  Widget _buildTextLibraryListTable(List<Map<String, dynamic>> pageRows) {
    final List<DynamicColumnDef> cols = _visibleOrderedTextListColumns();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return ScrollConfiguration(
          behavior: _desktopDragScrollBehavior,
          child: Stack(
            children: <Widget>[
              Scrollbar(
                thumbVisibility: true,
                child: SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(minWidth: constraints.maxWidth),
                      child: DataTable(
                        headingRowHeight: LinkRouterTableStyle.headerHeight,
                        headingRowColor: WidgetStateProperty.all<Color>(
                          LinkRouterTableStyle.headingRowColor,
                        ),
                        headingTextStyle: LinkRouterTableStyle.headingTextStyle,
                        dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
                        dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
                        horizontalMargin: LinkRouterTableStyle.horizontalMargin,
                        checkboxHorizontalMargin:
                            LinkRouterTableStyle.checkboxHorizontalMargin,
                        columnSpacing: LinkRouterTableStyle.columnSpacing,
                        dividerThickness:
                            LinkRouterTableStyle.rowDividerThickness,
                        border: null,
                        columns: <DataColumn>[
                          DataColumn(
                            label: workbenchListCheckboxRail(
                              context,
                              height: LinkRouterTableStyle.headerHeight,
                              activeFillColor: _kTextLibPrimary,
                              checkbox: Checkbox(
                                tristate: true,
                                value: _selectAllCheckboxValue(pageRows),
                                onChanged: pageRows.isEmpty
                                    ? null
                                    : (bool? v) =>
                                        _onSelectAllChanged(pageRows, v),
                              ),
                            ),
                          ),
                          ...cols.map(
                            (DynamicColumnDef c) => DataColumn(
                              label: Text(
                                _textLibraryColumnHeadingZh(c.key, c.label),
                                style: LinkRouterTableStyle.headingTextStyle,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '操作',
                              style: LinkRouterTableStyle.headingTextStyle,
                            ),
                          ),
                        ],
                        rows: pageRows.map((Map<String, dynamic> row) {
                          final int id = row['id'] as int;
                          return DataRow(
                            cells: <DataCell>[
                              DataCell(
                                workbenchListCheckboxRail(
                                  context,
                                  height: LinkRouterTableStyle.dataRowHeight,
                                  activeFillColor: _kTextLibPrimary,
                                  checkbox: Checkbox(
                                    value: _selectedIds.contains(id),
                                    onChanged: (bool? v) {
                                      setState(() {
                                        if (v == true) {
                                          _selectedIds.add(id);
                                        } else {
                                          _selectedIds.remove(id);
                                        }
                                      });
                                    },
                                  ),
                                ),
                              ),
                              ...cols.map(
                                (DynamicColumnDef c) => DataCell(
                                  WorkbenchTapToCopy.wrapForSchemaColumn(
                                    column: c,
                                    row: row,
                                    child: Text(
                                      _textListCellText(row, c.key),
                                      style: const TextStyle(fontSize: 13),
                                      maxLines: c.key == 'content' ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    IconButton(
                                      tooltip: '编辑',
                                      constraints:
                                          const BoxConstraints.tightFor(
                                        width: 32,
                                        height: 32,
                                      ),
                                      padding: EdgeInsets.zero,
                                      icon: Icon(
                                        Icons.edit_outlined,
                                        size: 20,
                                        color: _kTextLibPrimary,
                                      ),
                                      onPressed: () => _openTextEditor(id: id),
                                    ),
                                    IconButton(
                                      tooltip: '删除',
                                      constraints:
                                          const BoxConstraints.tightFor(
                                        width: 32,
                                        height: 32,
                                      ),
                                      padding: EdgeInsets.zero,
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 20,
                                        color: Color(0xFFDC2626),
                                      ),
                                      onPressed: () => _deleteText(id),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
              if (pageRows.isEmpty)
                Positioned(
                  top: LinkRouterTableStyle.headerHeight,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: const IgnorePointer(
                    child: Center(
                      child: Text(
                        '暂无文本',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    final List<Map<String, dynamic>> visibleRows =
        List<Map<String, dynamic>>.from(_rows);
    visibleRows.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
      final int c = _parseTextRowTime(a).compareTo(_parseTextRowTime(b));
      return _textSortDesc ? -c : c;
    });
    final int textTotalPages =
        _contentLibraryClientTotalPages(visibleRows.length, _textListPageSize);
    final int textSafePage = _textListPage.clamp(1, textTotalPages);
    if (textSafePage != _textListPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _textListPage = textSafePage);
        }
      });
    }
    final List<Map<String, dynamic>> pagedTextRows =
        _contentLibraryClientPageSlice(
      visibleRows,
      textSafePage,
      _textListPageSize,
    );
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '文本库',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const Spacer(),
                  workbenchHeaderRefreshButton(
                    context,
                    onPressed: () => _load(silent: false),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _openTextEditor(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('新增文本'),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 14, 0, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          WorkbenchKeywordFilterRow(
                            fieldHeight: 36,
                            controller: _keywordController,
                            hintText: _textSearchHintForField(_textSearchField),
                            searchFields: const <WorkbenchSearchField>[
                              WorkbenchSearchField(key: 'title', label: '标题'),
                              WorkbenchSearchField(key: 'label', label: '标识'),
                            ],
                            selectedField: _textSearchField,
                            onFieldChanged: (String? value) {
                              if (value == null) {
                                return;
                              }
                              setState(() => _textSearchField = value);
                            },
                            onQuery: () => _load(silent: false),
                            inlineQuery: true,
                          ),
                          const SizedBox(
                            width: kWorkbenchToolbarIconSpacing,
                          ),
                          WorkbenchSortOrderMenuButton(
                            sortDesc: _textSortDesc,
                            tooltip: '排序（更新时间）',
                            iconOutlineColor: _kTextLibPrimary,
                            onOrderSelected: (String v) {
                              final bool desc = v == 'DESC';
                              if (desc == _textSortDesc) {
                                return;
                              }
                              setState(() {
                                _textSortDesc = desc;
                                _textListPage = 1;
                              });
                            },
                          ),
                          const Spacer(),
                          Tooltip(
                            message: _textGridMode ? '切换为列表' : '切换为卡片',
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: () => setState(() {
                                  _textGridMode = !_textGridMode;
                                  _textListPage = 1;
                                  _saveTextGridMode(_textGridMode);
                                }),
                                borderRadius: BorderRadius.circular(4),
                                child: WorkbenchToolbarIconShell(
                                  outlineColor: _kTextLibPrimary,
                                  child: Icon(
                                    _textGridMode
                                        ? Icons.view_list_outlined
                                        : Icons.grid_view_outlined,
                                    size: 18,
                                    color: _kTextLibPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (!_textGridMode) ...<Widget>[
                            const SizedBox(
                              width: kWorkbenchToolbarIconSpacing,
                            ),
                            WorkbenchColumnConfigIconButton(
                              tooltip: '显示列',
                              iconOutlineColor: _kTextLibPrimary,
                              onPressed: _openTextListColumnConfig,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical:
                              AppConstants.workbenchDividerToBodySpacing,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            _textGridMode
                                ? (visibleRows.isEmpty
                                    ? const Center(
                                        child: Padding(
                                          padding: EdgeInsets.all(24),
                                          child: Text(
                                            '暂无文本',
                                            style: TextStyle(
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                        ),
                                      )
                                    : GridView.builder(
                                        gridDelegate:
                                            SliverGridDelegateWithMaxCrossAxisExtent(
                                          // 主向高度由 mainAxisExtent 固定，与框架列数算法一致，避免手写 aspect 与格宽不同步导致溢出
                                          maxCrossAxisExtent: 200,
                                          crossAxisSpacing: 14,
                                          mainAxisSpacing: 14,
                                          mainAxisExtent: 148,
                                          childAspectRatio: 1.0,
                                        ),
                                        itemCount: pagedTextRows.length,
                                        itemBuilder: (context, index) {
                                          final Map<String, dynamic> row =
                                              pagedTextRows[index];
                                          final int id = row['id'] as int;
                                          return SizedBox.expand(
                                            child: _TextAssetCard(
                                              row: row,
                                              selected: _selectedIds
                                                  .contains(id),
                                              onSelectionChanged: (bool? v) {
                                                setState(() {
                                                  if (v == true) {
                                                    _selectedIds.add(id);
                                                  } else {
                                                    _selectedIds.remove(id);
                                                  }
                                                });
                                              },
                                              onEdit: () =>
                                                  _openTextEditor(id: id),
                                              onDelete: () => _deleteText(id),
                                            ),
                                          );
                                        },
                                      ))
                                : _buildTextLibraryListTable(pagedTextRows),
                            if (_tableBusy)
                              WorkbenchListTableBusyOverlay(
                                progressColor: _kTextLibPrimary,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          workbenchListCheckboxRail(
                            context,
                            height: AppConstants.workbenchFilledButtonHeight,
                            activeFillColor: _kTextLibPrimary,
                            checkbox: Checkbox(
                              tristate: true,
                              value: _selectAllCheckboxValue(pagedTextRows),
                              onChanged: pagedTextRows.isEmpty
                                  ? null
                                  : (bool? v) => _onSelectAllChanged(
                                        pagedTextRows,
                                        v,
                                      ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: OutlinedButton.icon(
                              style: _kTextLibraryBatchOutlinedStyle(
                                _kTextLibPrimary,
                              ),
                              onPressed: _selectedIds.isEmpty
                                  ? null
                                  : _batchDeleteSelected,
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text('批量删除'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: OutlinedButton.icon(
                              style: _kTextLibraryBatchOutlinedStyle(
                                _kTextLibPrimary,
                              ),
                              onPressed: visibleRows.isEmpty
                                  ? null
                                  : _clearAllSiteTexts,
                              icon: const Icon(
                                Icons.delete_sweep_outlined,
                                size: 18,
                              ),
                              label: const Text('清空所有数据'),
                            ),
                          ),
                          const Spacer(),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: _LinkRouterPagerBar(
                              page: textSafePage,
                              pageSize: _textListPageSize,
                              total: visibleRows.length,
                              totalPages: textTotalPages,
                              onPrev: textSafePage <= 1
                                  ? null
                                  : () => setState(
                                        () => _textListPage = textSafePage - 1,
                                      ),
                              onNext: textSafePage >= textTotalPages
                                  ? null
                                  : () => setState(
                                        () => _textListPage = textSafePage + 1,
                                      ),
                              onPageSizeChanged: (int v) {
                                setState(() {
                                  _textListPageSize = v;
                                  _textListPage = 1;
                                });
                              },
                              onPageJump: (int v) {
                                final int target = v.clamp(1, textTotalPages);
                                if (target == textSafePage) {
                                  return;
                                }
                                setState(() => _textListPage = target);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 图五：顶部分割线 + 横向滚动；选中项主题色字 + 底边线；点击后将当前项滚入可视区（靠边分类可滑到中间）。
class _UnderlineFilterTabBar extends StatefulWidget {
  const _UnderlineFilterTabBar({super.key, required this.tabs});

  final List<({String label, bool selected, VoidCallback onTap})> tabs;

  @override
  State<_UnderlineFilterTabBar> createState() => _UnderlineFilterTabBarState();
}

class _UnderlineFilterTabBarState extends State<_UnderlineFilterTabBar> {
  static const Color _kPrimary = Color(0xFF2563EB);

  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SingleChildScrollView(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (int i = 0; i < widget.tabs.length; i++)
                InkWell(
                  key: ValueKey<String>(
                    '${widget.tabs[i].label}#$i',
                  ),
                  onTap: widget.tabs[i].onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: IntrinsicWidth(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            widget.tabs[i].label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: widget.tabs[i].selected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: widget.tabs[i].selected
                                  ? _kPrimary
                                  : const Color(0xFF334155),
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 2,
                            child: ColoredBox(
                              color: widget.tabs[i].selected
                                  ? _kPrimary
                                  : Colors.transparent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class TemplateLibraryShowcasePage extends StatefulWidget {
  const TemplateLibraryShowcasePage({super.key});

  @override
  State<TemplateLibraryShowcasePage> createState() =>
      _TemplateLibraryShowcasePageState();
}

class _TemplateLibraryShowcasePageState
    extends State<TemplateLibraryShowcasePage> {
  static const List<String> _templateTypeApiPresets = <String>[
    'index',
    'list',
    'detail',
  ];

  static const List<String> _templateTypeMenuLabels = <String>[
    '首页',
    '列表页',
    '详情页',
  ];

  final TextEditingController _keywordController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  String? _selectedType;
  bool _tableBusy = true;
  bool _templateSortDesc = true;

  /// true 为卡片网格；false 为与文本库列表同款 [DataTable]。
  bool _templateGridMode = true;
  final Set<int> _selectedTemplateIds = <int>{};
  static const Color _kTmplPrimary = Color(0xFF2563EB);
  List<String> _templateListColumnOrderKeys = <String>[];
  Map<String, bool> _templateListColumnVisible = <String, bool>{};
  List<DynamicColumnDef> _templateTableColumnDefs =
      DynamicListFieldsParser.templateLibraryFallback();
  int _templateListPage = 1;
  int _templateListPageSize = 20;

  @override
  void initState() {
    super.initState();
    final List<DynamicColumnDef> initDefs = _templateTableColumnDefs;
    _templateListColumnOrderKeys =
        initDefs.map((DynamicColumnDef e) => e.key).toList();
    _templateListColumnVisible = <String, bool>{
      for (final DynamicColumnDef c in initDefs) c.key: true,
    };
    _load();
    _refreshTemplateTableFields();
    _loadTmplSettings();
  }

  Future<void> _loadTmplSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _templateGridMode = prefs.getBool('tmpl_grid_mode') ?? true;
      final savedOrder = prefs.getStringList('tmpl_col_order');
      if (savedOrder != null && savedOrder.isNotEmpty) {
        _templateListColumnOrderKeys = List<String>.from(savedOrder);
      }
      final savedVisRaw = prefs.getString('tmpl_col_vis');
      if (savedVisRaw != null && savedVisRaw.isNotEmpty) {
        try {
          final map = json.decode(savedVisRaw) as Map<String, dynamic>;
          _templateListColumnVisible =
              map.map((k, v) => MapEntry(k, v == true));
        } catch (_) {}
      }
    });
  }

  Future<void> _saveTmplGridMode(bool v) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('tmpl_grid_mode', v);
  }

  Future<void> _saveTmplColumnSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('tmpl_col_order', _templateListColumnOrderKeys);
    await prefs.setString(
        'tmpl_col_vis', json.encode(_templateListColumnVisible));
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  DateTime _parseTemplateRowTime(Map<String, dynamic> row) {
    final String raw =
        '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'
            .trim();
    if (raw.isEmpty) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<void> _load({bool silent = false}) async {
    setState(() => _tableBusy = true);
    try {
      final rows = await context.read<RealModuleRepository>().list(
            'template-library',
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _rows = rows;
        _templateListPage = 1;
        _selectedTemplateIds.removeWhere(
          (int id) => !_rows.any((Map<String, dynamic> r) => r['id'] == id),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _tableBusy = false);
      }
    }
  }

  int _typeFilterMenuSelectedIndex() {
    if (_selectedType == null || _selectedType!.isEmpty) {
      return 0;
    }
    final int i = _templateTypeApiPresets.indexOf(_selectedType!);
    return i < 0 ? 0 : i + 1;
  }

  Future<void> _openTemplateEditor({int? id}) async {
    final changed = await context.push<bool>(
      id == null
          ? '/site-content/template-library/create'
          : '/site-content/template-library/$id/edit',
    );
    if (changed == true) {
      await _load(silent: true);
    }
  }

  Future<void> _editTemplate({Map<String, dynamic>? row}) async {
    final titleController =
        TextEditingController(text: '${row?['title'] ?? ''}');
    String selectedType = _templateTypeToApi('${row?['type'] ?? ''}');
    if (!_templateTypeApiPresets.contains(selectedType)) {
      selectedType = _templateTypeApiPresets.first;
    }
    final thumbController =
        TextEditingController(text: '${row?['thumbnail_path'] ?? ''}');
    final contentController =
        TextEditingController(text: '${row?['content'] ?? ''}');
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(row == null ? '新增模板' : '编辑模板'),
          content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        hintText: '标题',
                        isDense: true,
                      )),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedType,
                    decoration: const InputDecoration(
                      hintText: '类型',
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (int i = 0; i < _templateTypeApiPresets.length; i++)
                        DropdownMenuItem<String>(
                          value: _templateTypeApiPresets[i],
                          child: Text(_templateTypeMenuLabels[i]),
                        ),
                    ],
                    onChanged: (String? value) => setDialogState(
                      () => selectedType =
                          value ?? _templateTypeApiPresets.first,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: thumbController,
                    readOnly: true,
                    decoration: const InputDecoration(
                      hintText: '缩略图路径',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final String classUploadPath =
                            _defaultUploadPathForTemplateThumb(
                          thumbController.text,
                        );
                        final uploadedPath =
                            await SiteFileUploadHelper.pickAndUploadImageDirect(
                          context: dialogContext,
                          api: context.read<ServerApi>(),
                          path: classUploadPath,
                        );
                        if (uploadedPath == null ||
                            uploadedPath.trim().isEmpty) {
                          return;
                        }
                        setDialogState(() {
                          thumbController.text = uploadedPath.trim();
                        });
                      },
                      icon: const Icon(Icons.upload_file_outlined, size: 16),
                      label: const Text('上传缩略图'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: contentController,
                    decoration: const InputDecoration(
                      hintText: '模板内容',
                      isDense: true,
                    ),
                    maxLines: 8,
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final String typeValue = selectedType.trim();
                  final String rawLabel = '${row?['label'] ?? ''}'.trim();
                  final payload = <String, dynamic>{
                    'title': titleController.text.trim(),
                    'label': rawLabel.isEmpty
                        ? _templateLabelFallback(
                            title: titleController.text.trim(),
                            type: typeValue,
                          )
                        : rawLabel,
                    'type': typeValue,
                    'thumbnail_path': thumbController.text.trim(),
                    'content': contentController.text.trim(),
                  };
                  if (row == null) {
                    await context
                        .read<RealModuleRepository>()
                        .create('template-library', payload);
                  } else {
                    await context.read<RealModuleRepository>().update(
                          'template-library',
                          row['id'] as int,
                          payload,
                        );
                  }
                  if (!mounted) {
                    return;
                  }
                  Navigator.of(dialogContext).pop();
                  await _load(silent: true);
                } on ApiException catch (error) {
                  if (!dialogContext.mounted) {
                    return;
                  }
                  AppNotice.error(dialogContext, error.message);
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteTemplate(int id) async {
    try {
      await context.read<RealModuleRepository>().delete('template-library', id);
      _selectedTemplateIds.remove(id);
      await _load(silent: true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    }
  }

  Future<void> _batchDeleteSelectedTemplates() async {
    if (_selectedTemplateIds.isEmpty) {
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('批量删除'),
        content: Text('确定删除选中的 ${_selectedTemplateIds.length} 条站点模板？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<ServerApi>().content.batchDeleteSiteTmpl(
            _selectedTemplateIds.toList(),
          );
      if (!mounted) {
        return;
      }
      setState(() => _selectedTemplateIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    }
  }

  Future<void> _clearAllSiteTmpl() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('清空所有站点模板'),
        content: const Text(
          '将删除全部站点模板记录，操作不可恢复。是否继续？',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<ServerApi>().content.deleteAllSiteTmpl();
      if (!mounted) {
        return;
      }
      setState(() => _selectedTemplateIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    }
  }

  bool _everyTplVisibleSelected(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    for (final Map<String, dynamic> r in rows) {
      if (!_selectedTemplateIds.contains(r['id'] as int)) {
        return false;
      }
    }
    return true;
  }

  bool _someTplVisibleSelected(List<Map<String, dynamic>> rows) {
    for (final Map<String, dynamic> r in rows) {
      if (_selectedTemplateIds.contains(r['id'] as int)) {
        return true;
      }
    }
    return false;
  }

  bool? _selectAllTplCheckboxValue(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    if (_everyTplVisibleSelected(rows)) {
      return true;
    }
    if (_someTplVisibleSelected(rows)) {
      return null;
    }
    return false;
  }

  void _onSelectAllTplChanged(
    List<Map<String, dynamic>> rows,
    bool? next,
  ) {
    if (rows.isEmpty) {
      return;
    }
    setState(() {
      if (next == true) {
        for (final Map<String, dynamic> r in rows) {
          _selectedTemplateIds.add(r['id'] as int);
        }
      } else {
        for (final Map<String, dynamic> r in rows) {
          _selectedTemplateIds.remove(r['id'] as int);
        }
      }
    });
  }

  String _templateRowTimeLabel(Map<String, dynamic> row) {
    final String raw =
        '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'
            .trim();
    return DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(
        raw.isEmpty ? null : raw);
  }

  String _templateColumnLabelZh(String key, String fallback) {
    switch (key.toLowerCase()) {
      case 'id':
        return 'ID';
      case 'title':
        return '标题';
      case 'label':
        return '标签';
      case 'type':
        return '类型';
      case 'class_id':
        return '分类';
      case 'thumbnail_path':
        return '缩略图路径';
      case 'updated_at':
        return '更新时间';
      case 'created_at':
        return '创建时间';
      case 'content':
        return '内容';
      default:
        return fallback;
    }
  }

  List<DynamicColumnDef> _templateColumnsWithZh(List<DynamicColumnDef> defs) {
    return defs
        .map(
          (DynamicColumnDef c) => DynamicColumnDef(
            key: c.key,
            label: _templateColumnLabelZh(c.key, c.label),
            autoWidth: c.autoWidth,
          ),
        )
        .toList();
  }

  Future<void> _refreshTemplateTableFields() async {
    try {
      final dynamic raw =
          await context.read<ServerApi>().content.getSiteTmplListFields();
      final List<DynamicColumnDef> parsed = DynamicListFieldsParser.parse(raw);
      if (!mounted || parsed.isEmpty) {
        return;
      }
      final List<DynamicColumnDef> zh = _templateColumnsWithZh(parsed);
      setState(() {
        _templateTableColumnDefs = zh;
        final Set<String> keys = zh.map((DynamicColumnDef e) => e.key).toSet();
        _templateListColumnOrderKeys
            .removeWhere((String k) => !keys.contains(k));
        for (final DynamicColumnDef c in zh) {
          if (!_templateListColumnOrderKeys.contains(c.key)) {
            _templateListColumnOrderKeys.add(c.key);
          }
          _templateListColumnVisible.putIfAbsent(c.key, () => true);
        }
      });
    } catch (_) {
      // 保持 [templateLibraryFallback]
    }
  }

  List<DynamicColumnDef> _visibleOrderedTemplateListColumns() {
    final Map<String, DynamicColumnDef> byKey = <String, DynamicColumnDef>{
      for (final DynamicColumnDef c in _templateTableColumnDefs) c.key: c,
    };
    final List<DynamicColumnDef> out = <DynamicColumnDef>[];
    for (final String k in _templateListColumnOrderKeys) {
      if (_templateListColumnVisible[k] == false) {
        continue;
      }
      final DynamicColumnDef? c = byKey[k];
      if (c != null) {
        out.add(c);
      }
    }
    return out;
  }

  String _templateListCellText(Map<String, dynamic> row, String columnKey) {
    switch (columnKey) {
      case 'type':
        final String typeLabel = _normalizeTemplateTypeLabel('${row['type'] ?? ''}');
        return typeLabel.isEmpty ? '${row['type'] ?? '-'}' : typeLabel;
      case 'updated_at':
      case 'updatedAt':
        return _templateRowTimeLabel(row);
      case 'created_at':
      case 'createdAt':
        return DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(
          row['created_at'] ?? row['createdAt'],
        );
      case 'thumbnail_path':
      case 'thumbnailPath':
        return '';
      default:
        return '${row[columnKey] ?? ''}'.trim();
    }
  }

  Future<void> _openTemplateListColumnConfig() async {
    final List<DynamicColumnDef> defs = _templateTableColumnDefs;
    final List<String> orderInit =
        List<String>.from(_templateListColumnOrderKeys);
    orderInit.removeWhere(
      (String k) => !defs.any((DynamicColumnDef c) => c.key == k),
    );
    for (final DynamicColumnDef c in defs) {
      if (!orderInit.contains(c.key)) {
        orderInit.add(c.key);
      }
    }
    final Map<String, bool> visInit = <String, bool>{
      for (final DynamicColumnDef c in defs)
        c.key: _templateListColumnVisible[c.key] != false,
    };
    final WorkbenchColumnConfigResult? r =
        await showDialog<WorkbenchColumnConfigResult>(
      context: context,
      builder: (BuildContext ctx) => WorkbenchColumnConfigDialog(
        columns: defs,
        initialOrder: orderInit,
        initialVisible: visInit,
      ),
    );
    if (r == null || !mounted) {
      return;
    }
    setState(() {
      _templateListColumnOrderKeys
        ..clear()
        ..addAll(r.order);
      for (final MapEntry<String, bool> e in r.visible.entries) {
        _templateListColumnVisible[e.key] = e.value;
      }
      _saveTmplColumnSettings();
    });
  }

  /// 与文本库列表模式同款 [DataTable] 样式（[LinkRouterTableStyle]）。
  Widget _buildTemplateLibraryListTable(
    List<Map<String, dynamic>> pageRows,
  ) {
    final List<DynamicColumnDef> cols = _visibleOrderedTemplateListColumns();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return ScrollConfiguration(
          behavior: _desktopDragScrollBehavior,
          child: Stack(
            children: <Widget>[
              Scrollbar(
                thumbVisibility: true,
                child: SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(minWidth: constraints.maxWidth),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: DataTable(
                          headingRowHeight: LinkRouterTableStyle.headerHeight,
                          headingRowColor: WidgetStateProperty.all<Color>(
                            LinkRouterTableStyle.headingRowColor,
                          ),
                          headingTextStyle:
                              LinkRouterTableStyle.headingTextStyle,
                          dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
                          dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
                          horizontalMargin:
                              LinkRouterTableStyle.horizontalMargin,
                          checkboxHorizontalMargin:
                              LinkRouterTableStyle.checkboxHorizontalMargin,
                          columnSpacing: LinkRouterTableStyle.columnSpacing,
                          dividerThickness:
                              LinkRouterTableStyle.rowDividerThickness,
                          border: null,
                          columns: <DataColumn>[
                            DataColumn(
                              label: workbenchListCheckboxRail(
                                context,
                                height: LinkRouterTableStyle.headerHeight,
                                activeFillColor: _kTmplPrimary,
                                checkbox: Checkbox(
                                  tristate: true,
                                  value: _selectAllTplCheckboxValue(pageRows),
                                  onChanged: pageRows.isEmpty
                                      ? null
                                      : (bool? v) =>
                                          _onSelectAllTplChanged(pageRows, v),
                                ),
                              ),
                            ),
                            ...cols.map(
                              (DynamicColumnDef c) => DataColumn(
                                label: Text(
                                  c.label,
                                  style: LinkRouterTableStyle.headingTextStyle,
                                ),
                              ),
                            ),
                            DataColumn(
                              label: Text(
                                '操作',
                                style: LinkRouterTableStyle.headingTextStyle,
                              ),
                            ),
                          ],
                          rows: pageRows.map((Map<String, dynamic> row) {
                            final int id = row['id'] as int;
                            return DataRow(
                              cells: <DataCell>[
                                DataCell(
                                  workbenchListCheckboxRail(
                                    context,
                                    height: LinkRouterTableStyle.dataRowHeight,
                                    activeFillColor: _kTmplPrimary,
                                    checkbox: Checkbox(
                                      value: _selectedTemplateIds.contains(id),
                                      onChanged: (bool? v) {
                                        setState(() {
                                          if (v == true) {
                                            _selectedTemplateIds.add(id);
                                          } else {
                                            _selectedTemplateIds.remove(id);
                                          }
                                        });
                                      },
                                    ),
                                  ),
                                ),
                                ...cols.map(
                                  (DynamicColumnDef c) {
                                    final bool isThumb =
                                        c.key == 'thumbnail_path' ||
                                            c.key == 'thumbnailPath';
                                    if (isThumb) {
                                      return DataCell(
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 4,
                                          ),
                                          child: _PageModuleTableThumb(
                                            row: row,
                                          ),
                                        ),
                                      );
                                    }
                                    return DataCell(
                                      WorkbenchTapToCopy.wrapForSchemaColumn(
                                        column: c,
                                        row: row,
                                        child: Text(
                                          _templateListCellText(row, c.key),
                                          style: const TextStyle(fontSize: 13),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      IconButton(
                                        tooltip: '编辑',
                                        constraints:
                                            const BoxConstraints.tightFor(
                                          width: 32,
                                          height: 32,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 20,
                                          color: _kTmplPrimary,
                                        ),
                                        onPressed: () =>
                                            _openTemplateEditor(id: id),
                                      ),
                                      IconButton(
                                        tooltip: '删除',
                                        constraints:
                                            const BoxConstraints.tightFor(
                                          width: 32,
                                          height: 32,
                                        ),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 20,
                                          color: Color(0xFFDC2626),
                                        ),
                                        onPressed: () => _deleteTemplate(id),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (pageRows.isEmpty)
                Positioned(
                  top: LinkRouterTableStyle.headerHeight,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: const IgnorePointer(
                    child: Center(
                      child: Text(
                        '暂无模板',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _templateLabelFallback({
    required String title,
    required String type,
  }) {
    final String base = title.trim().isNotEmpty ? title.trim() : type.trim();
    if (base.isEmpty) {
      return 'tmpl_${DateTime.now().millisecondsSinceEpoch}';
    }
    return base
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5_-]'), '');
  }

  String _defaultUploadPathForTemplateThumb(String currentPath) {
    final value = currentPath.trim();
    if (value.isEmpty) {
      return '/';
    }
    final idx = value.lastIndexOf('/');
    if (idx <= 0) {
      return '/';
    }
    return value.substring(0, idx);
  }

  @override
  Widget build(BuildContext context) {
    final List<Map<String, dynamic>> visibleRows =
        List<Map<String, dynamic>>.from(
      _rows.where((row) {
        final String keyword = _keywordController.text.trim().toLowerCase();
        if (_selectedType != null && _selectedType!.isNotEmpty) {
          return _templateTypeToApi('${row['type'] ?? ''}') == _selectedType;
        }
        if (keyword.isNotEmpty) {
          final value = '${row['title'] ?? ''}'.toLowerCase();
          if (!value.contains(keyword)) {
            return false;
          }
        }
        return true;
      }),
    )..sort((Map<String, dynamic> a, Map<String, dynamic> b) {
            final int c =
                _parseTemplateRowTime(a).compareTo(_parseTemplateRowTime(b));
            return _templateSortDesc ? -c : c;
          });
    final int tmplTotalPages = _contentLibraryClientTotalPages(
      visibleRows.length,
      _templateListPageSize,
    );
    final int tmplSafePage = _templateListPage.clamp(1, tmplTotalPages);
    if (tmplSafePage != _templateListPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _templateListPage = tmplSafePage);
        }
      });
    }
    final List<Map<String, dynamic>> pagedTemplateRows =
        _contentLibraryClientPageSlice(
      visibleRows,
      tmplSafePage,
      _templateListPageSize,
    );
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '模板库',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const Spacer(),
                  workbenchHeaderRefreshButton(
                    context,
                    onPressed: () => _load(silent: false),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _kTmplPrimary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _openTemplateEditor(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('新增模板'),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          const Text(
                            '标题：',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF475569),
                            ),
                          ),
                          const SizedBox(width: 8),
                          WorkbenchKeywordFilterRow(
                            controller: _keywordController,
                            hintText: '请输入标题',
                            fieldWidth: kWorkbenchKeywordFieldWidth,
                            fieldHeight: kWorkbenchSearchFieldHeight,
                            onQuery: () =>
                                setState(() => _templateListPage = 1),
                            inlineQuery: true,
                          ),
                          const SizedBox(
                            width: kWorkbenchToolbarIconSpacing,
                          ),
                          WorkbenchIndexOptionMenuButton(
                            tooltip: '按类型筛选',
                            allLabel: '全部类型',
                            optionLabels: _templateTypeMenuLabels,
                            selectedIndex: _typeFilterMenuSelectedIndex(),
                            onSelectedIndex: (int i) {
                              setState(() {
                                _selectedType =
                                    i == 0 ? null : _templateTypeApiPresets[i - 1];
                                _templateListPage = 1;
                              });
                            },
                            accentColor: _kTmplPrimary,
                            iconOutlineColor: _kTmplPrimary,
                          ),
                          const SizedBox(
                            width: kWorkbenchToolbarIconSpacing,
                          ),
                          WorkbenchSortOrderMenuButton(
                            sortDesc: _templateSortDesc,
                            tooltip: '排序（更新时间）',
                            iconOutlineColor: _kTmplPrimary,
                            onOrderSelected: (String v) {
                              final bool desc = v == 'DESC';
                              if (desc == _templateSortDesc) {
                                return;
                              }
                              setState(() {
                                _templateSortDesc = desc;
                                _templateListPage = 1;
                              });
                            },
                          ),
                          const Spacer(),
                          Tooltip(
                            message: _templateGridMode ? '切换为列表' : '切换为卡片',
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: () => setState(() {
                                  _templateGridMode = !_templateGridMode;
                                  _templateListPage = 1;
                                  _saveTmplGridMode(_templateGridMode);
                                }),
                                borderRadius: BorderRadius.circular(4),
                                child: WorkbenchToolbarIconShell(
                                  outlineColor: _kTmplPrimary,
                                  child: Icon(
                                    _templateGridMode
                                        ? Icons.view_list_outlined
                                        : Icons.grid_view_outlined,
                                    size: 18,
                                    color: _kTmplPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (!_templateGridMode) ...<Widget>[
                            const SizedBox(width: 4),
                            WorkbenchColumnConfigIconButton(
                              tooltip: '显示列',
                              iconOutlineColor: _kTmplPrimary,
                              onPressed: _openTemplateListColumnConfig,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          0,
                          AppConstants.workbenchDividerToBodySpacing,
                          0,
                          12,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Expanded(
                                  child: _templateGridMode
                                      ? (visibleRows.isEmpty
                                          ? const Center(
                                              child: Padding(
                                                padding: EdgeInsets.all(24),
                                                child: Text(
                                                  '暂无模板',
                                                  style: TextStyle(
                                                    color: Color(0xFF64748B),
                                                  ),
                                                ),
                                              ),
                                            )
                                          : GridView.builder(
                                              gridDelegate:
                                                  SliverGridDelegateWithMaxCrossAxisExtent(
                                                maxCrossAxisExtent: 280,
                                                crossAxisSpacing: 16,
                                                mainAxisSpacing: 16,
                                                mainAxisExtent: 176,
                                                childAspectRatio: 1.0,
                                              ),
                                              itemCount:
                                                  pagedTemplateRows.length,
                                              itemBuilder:
                                                  (BuildContext context,
                                                      int index) {
                                                final Map<String, dynamic>
                                                    row =
                                                    pagedTemplateRows[index];
                                                final int id = row['id'] as int;
                                                return Align(
                                                  alignment:
                                                      Alignment.topCenter,
                                                  child: _TemplatePreviewCard(
                                                    row: row,
                                                    selected:
                                                        _selectedTemplateIds
                                                            .contains(id),
                                                    onSelectionChanged:
                                                        (bool? v) {
                                                      setState(() {
                                                        if (v == true) {
                                                          _selectedTemplateIds
                                                              .add(id);
                                                        } else {
                                                          _selectedTemplateIds
                                                              .remove(id);
                                                        }
                                                      });
                                                    },
                                                    onEdit: () =>
                                                        _openTemplateEditor(
                                                            id: id),
                                                    onDelete: () =>
                                                        _deleteTemplate(id),
                                                  ),
                                                );
                                              },
                                            ))
                                      : _buildTemplateLibraryListTable(
                                          pagedTemplateRows,
                                        ),
                                ),
                              ],
                            ),
                            if (_tableBusy)
                              WorkbenchListTableBusyOverlay(
                                progressColor: _kTmplPrimary,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          workbenchListCheckboxRail(
                            context,
                            height: AppConstants.workbenchFilledButtonHeight,
                            activeFillColor: _kTmplPrimary,
                            checkbox: Checkbox(
                              tristate: true,
                              value: _selectAllTplCheckboxValue(
                                pagedTemplateRows,
                              ),
                              onChanged: pagedTemplateRows.isEmpty
                                  ? null
                                  : (bool? v) => _onSelectAllTplChanged(
                                        pagedTemplateRows,
                                        v,
                                      ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: OutlinedButton.icon(
                              style: _kTextLibraryBatchOutlinedStyle(
                                _kTmplPrimary,
                              ),
                              onPressed: _selectedTemplateIds.isEmpty
                                  ? null
                                  : _batchDeleteSelectedTemplates,
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text('批量删除'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: OutlinedButton.icon(
                              style: _kTextLibraryBatchOutlinedStyle(
                                _kTmplPrimary,
                              ),
                              onPressed: visibleRows.isEmpty
                                  ? null
                                  : _clearAllSiteTmpl,
                              icon: const Icon(
                                Icons.delete_sweep_outlined,
                                size: 18,
                              ),
                              label: const Text('清空所有数据'),
                            ),
                          ),
                          const Spacer(),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: _LinkRouterPagerBar(
                              page: tmplSafePage,
                              pageSize: _templateListPageSize,
                              total: visibleRows.length,
                              totalPages: tmplTotalPages,
                              onPrev: tmplSafePage <= 1
                                  ? null
                                  : () => setState(
                                        () => _templateListPage =
                                            tmplSafePage - 1,
                                      ),
                              onNext: tmplSafePage >= tmplTotalPages
                                  ? null
                                  : () => setState(
                                        () => _templateListPage =
                                            tmplSafePage + 1,
                                      ),
                              onPageSizeChanged: (int v) {
                                setState(() {
                                  _templateListPageSize = v;
                                  _templateListPage = 1;
                                });
                              },
                              onPageJump: (int v) {
                                final int target = v.clamp(1, tmplTotalPages);
                                if (target == tmplSafePage) {
                                  return;
                                }
                                setState(() => _templateListPage = target);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TextLibraryEditorPage extends StatefulWidget {
  const TextLibraryEditorPage({
    this.id,
    super.key,
  });

  final int? id;

  @override
  State<TextLibraryEditorPage> createState() => _TextLibraryEditorPageState();
}

class _TextLibraryEditorPageState extends State<TextLibraryEditorPage> {
  /// 与 [kWorkbenchSearchFieldContentPadding]、图二单行框视觉一致（约 44 逻辑像素高）。
  static const double _kSingleLineFieldHeight = 44;

  static const TextStyle _kFieldHintStyle = TextStyle(
    fontSize: 14,
    height: 1.35,
    color: Color(0xFF94A3B8),
  );
  static const InputBorder _kFieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
    borderSide: BorderSide(color: Color(0xFFD6DEEB)),
  );
  static const InputBorder _kFieldFocusedBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
    borderSide: BorderSide(color: Color(0xFF2563EB)),
  );

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();
  final _contentController = createHighlightXmlCodeController();
  bool _loading = true;
  bool _saving = false;

  bool get _isEdit => widget.id != null && widget.id! > 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _labelController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_isEdit) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final raw =
          await context.read<ServerApi>().content.getSiteTextById(widget.id!);
      final row = _extractDetailRow(raw);
      if (!mounted) {
        return;
      }
      _titleController.text = '${row['title'] ?? ''}';
      _labelController.text = '${row['label'] ?? ''}';
      _contentController.text = '${row['content'] ?? ''}';
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'title': _titleController.text.trim(),
        'label': _labelController.text.trim(),
        'content': _contentController.text.trim(),
      };
      if (_isEdit) {
        await context
            .read<RealModuleRepository>()
            .update('text-library', widget.id!, payload);
      } else {
        await context
            .read<RealModuleRepository>()
            .create('text-library', payload);
      }
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          IgnorePointer(
            ignoring: _loading,
            child: ColoredBox(
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
                      0,
                      AdminLayoutScope.pageHorizontalInsetOf(context),
                      8,
                    ),
                    child: Row(
                      children: <Widget>[
                        _TitleLeadingBackChip(
                          onPressed: () => _popOrGoList(
                              context, '/site-content/text-library'),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _isEdit ? '编辑文本' : '新增文本',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                        const Spacer(),
                        SizedBox(
                          height: AppConstants.workbenchFilledButtonHeight,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(
                                0,
                                AppConstants.workbenchFilledButtonHeight,
                              ),
                              maximumSize: Size(
                                double.infinity,
                                AppConstants.workbenchFilledButtonHeight,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 0,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: _saving ? null : _save,
                            icon: const Icon(Icons.save_outlined),
                            label: Text(_saving ? '保存中...' : '保存'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
                        0,
                        AdminLayoutScope.pageHorizontalInsetOf(context),
                        0,
                      ),
                      child: SectionCard(
                        padding: const EdgeInsets.all(16),
                        borderRadius: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      const Text('标题'),
                                      const SizedBox(height: 6),
                                      TextField(
                                        controller: _titleController,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFF0F172A),
                                        ),
                                        textAlignVertical:
                                            TextAlignVertical.center,
                                        decoration: InputDecoration(
                                          hintText: '标题',
                                          hintStyle: _kFieldHintStyle,
                                          isDense: true,
                                          contentPadding:
                                              kWorkbenchSearchFieldContentPadding,
                                          constraints:
                                              const BoxConstraints.tightFor(
                                            height: _kSingleLineFieldHeight,
                                          ),
                                          border: _kFieldBorder,
                                          enabledBorder: _kFieldBorder,
                                          focusedBorder: _kFieldFocusedBorder,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      const Text('标签'),
                                      const SizedBox(height: 6),
                                      TextField(
                                        controller: _labelController,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFF0F172A),
                                        ),
                                        textAlignVertical:
                                            TextAlignVertical.center,
                                        decoration: InputDecoration(
                                          hintText: '标签',
                                          hintStyle: _kFieldHintStyle,
                                          isDense: true,
                                          contentPadding:
                                              kWorkbenchSearchFieldContentPadding,
                                          constraints:
                                              const BoxConstraints.tightFor(
                                            height: _kSingleLineFieldHeight,
                                          ),
                                          border: _kFieldBorder,
                                          enabledBorder: _kFieldBorder,
                                          focusedBorder: _kFieldFocusedBorder,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Text('内容'),
                            const SizedBox(height: 6),
                            const Text(
                              '支持 HTML / 大段文本',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Expanded(
                              child: HighlightHtmlCodeField(
                                controller: _contentController,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const WorkbenchListTableBusyOverlay(
              progressColor: Color(0xFF2563EB),
            ),
        ],
      ),
    );
  }
}

class TemplateLibraryEditorPage extends StatefulWidget {
  const TemplateLibraryEditorPage({
    this.id,
    super.key,
  });

  final int? id;

  @override
  State<TemplateLibraryEditorPage> createState() =>
      _TemplateLibraryEditorPageState();
}

class _TemplateLibraryEditorPageState extends State<TemplateLibraryEditorPage> {
  static const List<String> _templateTypeApiPresets = <String>[
    'index',
    'list',
    'detail',
  ];

  static const List<String> _templateTypeMenuLabels = <String>[
    '首页',
    '列表页',
    '详情页',
  ];

  static const Color _kEditorPrimary = Color(0xFF2563EB);

  /// 与 [kWorkbenchSearchFieldContentPadding] 配套，仅本页单行框；与文本库解耦。
  static const double _kSingleLineFieldHeight = 44;
  /// 较路径输入框矮 5px，并用 [Transform.translate] 上移 2px 以对齐视觉。
  static const double _kThumbUploadButtonHeight = 38;
  static const TextStyle _kFieldHintStyle = TextStyle(
    fontSize: 14,
    height: 1.35,
    color: Color(0xFF94A3B8),
  );
  static const TextStyle _kFieldLabelStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: Color(0xFF475569),
  );
  static const InputBorder _kFieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
    borderSide: BorderSide(color: Color(0xFFD6DEEB)),
  );
  static const InputBorder _kFieldFocusedBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
    borderSide: BorderSide(color: Color(0xFF2563EB)),
  );
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();
  final TextEditingController _thumbController = TextEditingController();
  final _contentController = createHighlightXmlCodeController();
  String _selectedType = _templateTypeApiPresets.first;
  List<SiteUploadOption> _thumbDirOptions = const <SiteUploadOption>[];
  String? _selectedThumbUploadDir;
  bool _loading = true;
  bool _saving = false;

  bool get _isEdit => widget.id != null && widget.id! > 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _labelController.dispose();
    _thumbController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  String _templateLabelFallback({
    required String title,
    required String type,
  }) {
    final String base = title.trim().isNotEmpty ? title.trim() : type.trim();
    if (base.isEmpty) {
      return 'tmpl_${DateTime.now().millisecondsSinceEpoch}';
    }
    return base
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5_-]'), '');
  }

  String _defaultUploadPathForTemplateThumb(String currentPath) {
    final value = currentPath.trim();
    if (value.isEmpty) {
      return '/';
    }
    final idx = value.lastIndexOf('/');
    if (idx <= 0) {
      return '/';
    }
    return value.substring(0, idx);
  }

  List<SiteUploadOption> _buildThumbUploadDirOptions(
    List<Map<String, dynamic>> rows,
  ) {
    final List<SiteUploadOption> out = <SiteUploadOption>[];
    final Set<String> seen = <String>{};
    for (final Map<String, dynamic> row in rows) {
      final String path = '${row['path'] ?? ''}'.trim();
      if (path.isEmpty || !seen.add(path)) {
        continue;
      }
      final String name = '${row['name'] ?? ''}'.trim();
      out.add(
        SiteUploadOption(
          label: name.isEmpty ? path : '$name ($path)',
          value: path,
        ),
      );
    }
    return out;
  }

  void _syncSelectedThumbDirFromController() {
    final String thumb = _thumbController.text.trim();
    if (thumb.isEmpty || _thumbDirOptions.isEmpty) {
      return;
    }
    final String dir = _defaultUploadPathForTemplateThumb(thumb);
    for (final SiteUploadOption o in _thumbDirOptions) {
      if (o.value == dir) {
        _selectedThumbUploadDir = o.value;
        return;
      }
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final dynamic pathRaw =
          await context.read<ServerApi>().content.getSitePathList();
      final List<Map<String, dynamic>> pathRows = _extractRowsFromAny(pathRaw);
      final List<SiteUploadOption> dirOpts = _buildThumbUploadDirOptions(pathRows);
      if (_isEdit) {
        final raw =
            await context.read<ServerApi>().content.getSiteTmplById(widget.id!);
        final row = _extractDetailRow(raw);
        _titleController.text = '${row['title'] ?? ''}';
        _labelController.text = '${row['label'] ?? ''}';
        _thumbController.text = '${row['thumbnail_path'] ?? ''}';
        _contentController.text = '${row['content'] ?? ''}';
        final String type = _templateTypeToApi('${row['type'] ?? ''}');
        _selectedType = _templateTypeApiPresets.contains(type)
            ? type
            : _templateTypeApiPresets.first;
        _thumbDirOptions = dirOpts;
        _syncSelectedThumbDirFromController();
      } else {
        _thumbDirOptions = dirOpts;
        _selectedThumbUploadDir = null;
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final String labelTrim = _labelController.text.trim();
      final payload = <String, dynamic>{
        'title': _titleController.text.trim(),
        'label': labelTrim.isNotEmpty
            ? labelTrim
            : _templateLabelFallback(
                title: _titleController.text.trim(),
                type: _selectedType,
              ),
        'type': _selectedType,
        'thumbnail_path': _thumbController.text.trim(),
        'content': _contentController.text.trim(),
      };
      if (_isEdit) {
        await context
            .read<RealModuleRepository>()
            .update('template-library', widget.id!, payload);
      } else {
        await context
            .read<RealModuleRepository>()
            .create('template-library', payload);
      }
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          ignoring: _loading,
          child: ColoredBox(
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
                    0,
                    AdminLayoutScope.pageHorizontalInsetOf(context),
                    8,
                  ),
                  child: Row(
                    children: <Widget>[
                      _TitleLeadingBackChip(
                        onPressed: () => _popOrGoList(
                            context, '/site-content/template-library'),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _isEdit ? '编辑模板' : '新增模板',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        height: AppConstants.workbenchFilledButtonHeight,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: _kEditorPrimary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(
                              0,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            maximumSize: Size(
                              double.infinity,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 0,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _saving ? null : _save,
                          icon: const Icon(Icons.save_outlined),
                          label: Text(_saving ? '保存中...' : '保存'),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
                      0,
                      AdminLayoutScope.pageHorizontalInsetOf(context),
                      0,
                    ),
                    child: SectionCard(
                      padding: const EdgeInsets.all(16),
                      borderRadius: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child:
                                          Text('标题', style: _kFieldLabelStyle),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _titleController,
                                      textAlignVertical:
                                          TextAlignVertical.center,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF334155),
                                      ),
                                      decoration: InputDecoration(
                                        hintText: '标题',
                                        hintStyle: _kFieldHintStyle,
                                        isDense: true,
                                        border: _kFieldBorder,
                                        enabledBorder: _kFieldBorder,
                                        focusedBorder: _kFieldFocusedBorder,
                                        contentPadding:
                                            kWorkbenchSearchFieldContentPadding,
                                        constraints:
                                            const BoxConstraints.tightFor(
                                          height: _kSingleLineFieldHeight,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child:
                                          Text('类型', style: _kFieldLabelStyle),
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      height: _kSingleLineFieldHeight,
                                      child: DropdownButtonFormField<String>(
                                        value: _selectedType,
                                        isExpanded: true,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFF334155),
                                        ),
                                        decoration: InputDecoration(
                                          hintText: '类型',
                                          hintStyle: _kFieldHintStyle,
                                          isDense: true,
                                          border: _kFieldBorder,
                                          enabledBorder: _kFieldBorder,
                                          focusedBorder: _kFieldFocusedBorder,
                                          contentPadding:
                                              kWorkbenchDropdownFieldContentPadding,
                                          constraints:
                                              const BoxConstraints.tightFor(
                                            height: _kSingleLineFieldHeight,
                                          ),
                                        ),
                                        items: <DropdownMenuItem<String>>[
                                          for (int i = 0;
                                              i <
                                                  _templateTypeApiPresets
                                                      .length;
                                              i++)
                                            DropdownMenuItem<String>(
                                              value: _templateTypeApiPresets[i],
                                              child: Text(
                                                  _templateTypeMenuLabels[i]),
                                            ),
                                        ],
                                        onChanged: (String? value) {
                                          setState(
                                            () => _selectedType = value ??
                                                _templateTypeApiPresets.first,
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child:
                                          Text('标签', style: _kFieldLabelStyle),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _labelController,
                                      textAlignVertical:
                                          TextAlignVertical.center,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF334155),
                                      ),
                                      decoration: InputDecoration(
                                        hintText: '标签',
                                        hintStyle: _kFieldHintStyle,
                                        isDense: true,
                                        border: _kFieldBorder,
                                        enabledBorder: _kFieldBorder,
                                        focusedBorder: _kFieldFocusedBorder,
                                        contentPadding:
                                            kWorkbenchSearchFieldContentPadding,
                                        constraints:
                                            const BoxConstraints.tightFor(
                                          height: _kSingleLineFieldHeight,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '缩略图路径',
                              style: _kFieldLabelStyle,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: _kSingleLineFieldHeight,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: <Widget>[
                                SizedBox(
                                  width: 240,
                                  height: _kSingleLineFieldHeight,
                                  child: TextField(
                                    controller: _thumbController,
                                    readOnly: true,
                                    textAlignVertical:
                                        TextAlignVertical.center,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: Color(0xFF334155),
                                    ),
                                    decoration: InputDecoration(
                                      hintText: '缩略图路径',
                                      hintStyle: _kFieldHintStyle,
                                      isDense: true,
                                      border: _kFieldBorder,
                                      enabledBorder: _kFieldBorder,
                                      focusedBorder: _kFieldFocusedBorder,
                                      contentPadding:
                                          kWorkbenchSearchFieldContentPadding,
                                      constraints:
                                          const BoxConstraints.tightFor(
                                        height: _kSingleLineFieldHeight,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Transform.translate(
                                  offset: const Offset(0, -3),
                                  child: SizedBox(
                                    height: _kThumbUploadButtonHeight,
                                    child: Material(
                                      type: MaterialType.transparency,
                                      color: Colors.transparent,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(4),
                                        onTap: _saving
                                            ? null
                                            : () async {
                                              final String? uploadedPath =
                                                  await SiteFileUploadHelper
                                                      .pickAndUploadImagePathDialog(
                                                context: context,
                                                api: context.read<ServerApi>(),
                                                selectorOptions:
                                                    _thumbDirOptions.isEmpty
                                                        ? null
                                                        : _thumbDirOptions,
                                                initialFreeTextPath:
                                                    _defaultUploadPathForTemplateThumb(
                                                  _thumbController.text,
                                                ),
                                                initialSelectedSelectorValue:
                                                    _selectedThumbUploadDir,
                                              );
                                              if (uploadedPath == null ||
                                                  uploadedPath.trim().isEmpty) {
                                                return;
                                              }
                                              setState(() {
                                                _thumbController.text =
                                                    uploadedPath.trim();
                                                _syncSelectedThumbDirFromController();
                                              });
                                            },
                                        child: Ink(
                                          height: _kThumbUploadButtonHeight,
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                            border: Border.all(
                                              color: _saving
                                                  ? const Color(0xFFD6DEEB)
                                                  : _kEditorPrimary,
                                            ),
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Icon(
                                                Icons.upload_file_outlined,
                                                size: 18,
                                                color: _saving
                                                    ? const Color(0xFF94A3B8)
                                                    : _kEditorPrimary,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                '上传缩略图',
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.0,
                                                  color: _saving
                                                      ? const Color(0xFF94A3B8)
                                                      : _kEditorPrimary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          ),
                          const SizedBox(height: 12),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text('模板内容', style: _kFieldLabelStyle),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            '支持 HTML / 大段文本',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: HighlightHtmlCodeField(
                              controller: _contentController,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_loading)
          const WorkbenchListTableBusyOverlay(
            progressColor: _kEditorPrimary,
          ),
      ],
    );
  }
}

/// 站点页面编辑（无缩略图；类型与接口一致：support / policy / page）。
class PageModuleEditorPage extends StatefulWidget {
  const PageModuleEditorPage({
    this.id,
    super.key,
  });

  final int? id;

  @override
  State<PageModuleEditorPage> createState() => _PageModuleEditorPageState();
}

class _PageModuleEditorPageState extends State<PageModuleEditorPage> {
  static const List<({String label, String value})> _pageTypes =
      <({String label, String value})>[
    (label: '支持页', value: 'support'),
    (label: '政策页', value: 'policy'),
    (label: '单页', value: 'page'),
  ];

  static const Color _kEditorPrimary = Color(0xFF2563EB);
  static const double _kSingleLineFieldHeight = 44;
  static const TextStyle _kFieldHintStyle = TextStyle(
    fontSize: 14,
    height: 1.35,
    color: Color(0xFF94A3B8),
  );
  static const TextStyle _kFieldLabelStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    color: Color(0xFF475569),
  );
  static const InputBorder _kFieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
    borderSide: BorderSide(color: Color(0xFFD6DEEB)),
  );
  static const InputBorder _kFieldFocusedBorder = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(4)),
    borderSide: BorderSide(color: Color(0xFF2563EB)),
  );

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _labelController = TextEditingController();
  final _contentController = createHighlightXmlCodeController();
  String _selectedTypeValue = _pageTypes.first.value;
  bool _loading = true;
  bool _saving = false;

  bool get _isEdit => widget.id != null && widget.id! > 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _labelController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  String _pageLabelFallback({
    required String title,
    required String typeValue,
  }) {
    final String base =
        title.trim().isNotEmpty ? title.trim() : typeValue.trim();
    if (base.isEmpty) {
      return 'page_${DateTime.now().millisecondsSinceEpoch}';
    }
    return base
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5_-]'), '');
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      if (_isEdit) {
        final Map<String, dynamic>? row = await context
            .read<RealModuleRepository>()
            .getById('page-module', widget.id!);
        if (!mounted || row == null) {
          return;
        }
        _titleController.text = '${row['title'] ?? ''}';
        _labelController.text = '${row['label'] ?? ''}';
        _contentController.text = '${row['content'] ?? ''}';
        final String normalized =
            _normalizeSitePageModuleType('${row['type'] ?? ''}');
        final bool known =
            _pageTypes.any((({String label, String value}) e) => e.value == normalized);
        _selectedTypeValue = known ? normalized : _pageTypes.first.value;
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    final String title = _titleController.text.trim();
    if (title.isEmpty) {
      AppNotice.showAuto(context, '请填写标题');
      return;
    }
    final String labelRaw = _labelController.text.trim();
    final String typeVal = _selectedTypeValue;
    final payload = <String, dynamic>{
      'title': title,
      'label': labelRaw.isNotEmpty
          ? labelRaw
          : _pageLabelFallback(title: title, typeValue: typeVal),
      'type': typeVal,
      'content': _contentController.text.trim(),
    };
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await context
            .read<RealModuleRepository>()
            .update('page-module', widget.id!, payload);
      } else {
        await context.read<RealModuleRepository>().create('page-module', payload);
      }
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          ignoring: _loading,
          child: ColoredBox(
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
                    0,
                    AdminLayoutScope.pageHorizontalInsetOf(context),
                    8,
                  ),
                  child: Row(
                    children: <Widget>[
                      _TitleLeadingBackChip(
                        onPressed: () =>
                            _popOrGoList(context, '/site-content/page-module'),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _isEdit ? '编辑页面' : '新增页面',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const Spacer(),
                      SizedBox(
                        height: AppConstants.workbenchFilledButtonHeight,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: _kEditorPrimary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(
                              0,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            maximumSize: Size(
                              double.infinity,
                              AppConstants.workbenchFilledButtonHeight,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 0,
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: _saving ? null : _save,
                          icon: const Icon(Icons.save_outlined),
                          label: Text(_saving ? '保存中...' : '保存'),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
                      0,
                      AdminLayoutScope.pageHorizontalInsetOf(context),
                      0,
                    ),
                    child: SectionCard(
                      padding: const EdgeInsets.all(16),
                      borderRadius: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '标题',
                                        style: _kFieldLabelStyle,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _titleController,
                                      textAlignVertical:
                                          TextAlignVertical.center,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF334155),
                                      ),
                                      decoration: InputDecoration(
                                        hintText: '标题',
                                        hintStyle: _kFieldHintStyle,
                                        isDense: true,
                                        border: _kFieldBorder,
                                        enabledBorder: _kFieldBorder,
                                        focusedBorder: _kFieldFocusedBorder,
                                        contentPadding:
                                            kWorkbenchSearchFieldContentPadding,
                                        constraints:
                                            const BoxConstraints.tightFor(
                                          height: _kSingleLineFieldHeight,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '标识',
                                        style: _kFieldLabelStyle,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _labelController,
                                      textAlignVertical:
                                          TextAlignVertical.center,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: Color(0xFF334155),
                                      ),
                                      decoration: InputDecoration(
                                        hintText: '标识',
                                        hintStyle: _kFieldHintStyle,
                                        isDense: true,
                                        border: _kFieldBorder,
                                        enabledBorder: _kFieldBorder,
                                        focusedBorder: _kFieldFocusedBorder,
                                        contentPadding:
                                            kWorkbenchSearchFieldContentPadding,
                                        constraints:
                                            const BoxConstraints.tightFor(
                                          height: _kSingleLineFieldHeight,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    const Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '类型',
                                        style: _kFieldLabelStyle,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      height: _kSingleLineFieldHeight,
                                      child: DropdownButtonFormField<String>(
                                        value: _selectedTypeValue,
                                        isExpanded: true,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          color: Color(0xFF334155),
                                        ),
                                        decoration: InputDecoration(
                                          hintText: '类型',
                                          hintStyle: _kFieldHintStyle,
                                          isDense: true,
                                          border: _kFieldBorder,
                                          enabledBorder: _kFieldBorder,
                                          focusedBorder: _kFieldFocusedBorder,
                                          contentPadding:
                                              kWorkbenchDropdownFieldContentPadding,
                                          constraints:
                                              const BoxConstraints.tightFor(
                                            height: _kSingleLineFieldHeight,
                                          ),
                                        ),
                                        items: <DropdownMenuItem<String>>[
                                          for (final ({String label, String value}) e
                                              in _pageTypes)
                                            DropdownMenuItem<String>(
                                              value: e.value,
                                              child: Text(e.label),
                                            ),
                                        ],
                                        onChanged: (String? value) {
                                          setState(() {
                                            _selectedTypeValue =
                                                value ?? _pageTypes.first.value;
                                          });
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text('页面内容', style: _kFieldLabelStyle),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            '支持 HTML / 大段文本',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: HighlightHtmlCodeField(
                              controller: _contentController,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_loading)
          const WorkbenchListTableBusyOverlay(
            progressColor: _kEditorPrimary,
          ),
      ],
    );
  }
}

class AccountProfilePage extends StatefulWidget {
  const AccountProfilePage({super.key});

  @override
  State<AccountProfilePage> createState() => _AccountProfilePageState();
}

class _AccountProfilePageState extends State<AccountProfilePage> {
  static const TextStyle _kAccountProfileInputStyle = TextStyle(
    fontSize: 14,
    height: 1.35,
    color: Color(0xFF334155),
  );
  static const TextStyle _kAccountProfileHintStyle = TextStyle(
    fontSize: 14,
    height: 1.35,
    color: Color(0xFF94A3B8),
  );

  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _oldPasswordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _loading = true;
  bool _savingInfo = false;
  bool _savingPassword = false;
  String? _error;
  Map<String, dynamic> _user = <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _extractUser(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final dynamic data = raw['data'];
      if (data is Map<String, dynamic>) {
        return Map<String, dynamic>.from(data);
      }
      return Map<String, dynamic>.from(raw);
    }
    return <String, dynamic>{};
  }

  Future<void> _loadUser() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await context.read<ServerApi>().auth.currentUser();
      final user = _extractUser(raw);
      final username = '${user['username'] ?? user['user_name'] ?? ''}'.trim();
      if (!mounted) {
        return;
      }
      if (username.isNotEmpty) {
        _usernameController.text = username;
        await context.read<AuthRepository>().syncUsername(username);
      }
      setState(() => _user = user);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = error.message);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _saveUserInfo() async {
    final username = _usernameController.text.trim();
    if (username.isEmpty) {
      AppNotice.showAuto(context, '用户名不能为空');
      return;
    }
    setState(() => _savingInfo = true);
    try {
      await context.read<ServerApi>().auth.updateInfo(<String, dynamic>{
        'username': username,
      });
      await context.read<AuthRepository>().syncUsername(username);
      if (!mounted) {
        return;
      }
      await _loadUser();
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() => _savingInfo = false);
      }
    }
  }

  Future<void> _savePassword() async {
    final oldPassword = _oldPasswordController.text.trim();
    final newPassword = _newPasswordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();
    if (oldPassword.isEmpty || newPassword.isEmpty) {
      AppNotice.showAuto(context, '旧密码和新密码不能为空');
      return;
    }
    if (newPassword.length < 6) {
      AppNotice.showAuto(context, '新密码至少 6 位');
      return;
    }
    if (newPassword != confirmPassword) {
      AppNotice.showAuto(context, '两次输入的新密码不一致');
      return;
    }
    setState(() => _savingPassword = true);
    try {
      await context.read<ServerApi>().auth.updatePassword(<String, dynamic>{
        'old_pass_word': oldPassword,
        'new_pass_word': newPassword,
      });
      if (!mounted) {
        return;
      }
      _oldPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      await context.read<AuthRepository>().logout();
      if (!mounted) {
        return;
      }
      context.go(AppConstants.loginRoute);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() => _savingPassword = false);
      }
    }
  }

  InputDecoration _accountProfileFieldDecoration(
    BuildContext context,
    String hint,
  ) {
    final Color primary = Theme.of(context).colorScheme.primary;
    const Color border = Color(0xFFD6DEEB);
    return InputDecoration(
      hintText: hint,
      hintStyle: _kAccountProfileHintStyle,
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: primary, width: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    final Color onPrimary = Theme.of(context).colorScheme.onPrimary;
    return AdminPageFrame(
      title: '用户中心',
      titleFontSize: 16,
      actions: <Widget>[
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: primary,
            side: BorderSide(color: primary),
          ),
          onPressed: _loading ? null : _loadUser,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('获取用户信息', style: TextStyle(fontSize: 14)),
        ),
      ],
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          IgnorePointer(
            ignoring: _loading,
            child: _loading
                ? const ColoredBox(
                    color: Colors.white,
                    child: SizedBox.expand(),
                  )
                : _error != null
                    ? ErrorCard(message: _error!)
                    : SingleChildScrollView(
                        child: Column(
                          children: <Widget>[
                            SectionCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const SectionTitle(
                                      title: '修改用户信息', titleFontSize: 16),
                                  const SizedBox(height: 12),
                                  const Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text('用户名'),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _usernameController,
                                    style: _kAccountProfileInputStyle,
                                    decoration: _accountProfileFieldDecoration(
                                      context,
                                      '用户名',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: primary,
                                        foregroundColor: onPrimary,
                                      ),
                                      onPressed:
                                          _savingInfo ? null : _saveUserInfo,
                                      icon: const Icon(Icons.save_outlined,
                                          size: 18),
                                      label: Text(
                                        _savingInfo ? '保存中...' : '保存用户信息',
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            SectionCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  const SectionTitle(
                                      title: '修改密码', titleFontSize: 16),
                                  const SizedBox(height: 12),
                                  const Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text('旧密码'),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _oldPasswordController,
                                    obscureText: true,
                                    style: _kAccountProfileInputStyle,
                                    decoration: _accountProfileFieldDecoration(
                                      context,
                                      '旧密码',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  const Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text('新密码'),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _newPasswordController,
                                    obscureText: true,
                                    style: _kAccountProfileInputStyle,
                                    decoration: _accountProfileFieldDecoration(
                                      context,
                                      '新密码（至少 6 位）',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  const Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text('确认新密码'),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _confirmPasswordController,
                                    obscureText: true,
                                    style: _kAccountProfileInputStyle,
                                    decoration: _accountProfileFieldDecoration(
                                      context,
                                      '确认新密码',
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: primary,
                                        foregroundColor: onPrimary,
                                      ),
                                      onPressed: _savingPassword
                                          ? null
                                          : _savePassword,
                                      icon: const Icon(
                                          Icons.lock_reset_outlined,
                                          size: 18),
                                      label: Text(
                                        _savingPassword ? '更新中...' : '更新密码',
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            
                          ],
                        ),
                      ),
          ),
          if (_loading) const WorkbenchListTableBusyOverlay(),
        ],
      ),
    );
  }
}

class TaskDetailPage extends StatefulWidget {
  const TaskDetailPage({
    required this.id,
    super.key,
  });

  final int id;

  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  bool _loading = true;
  Map<String, dynamic> _detail = <String, dynamic>{};
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _taskStatusOf(Map<String, dynamic> row) {
    final raw = row['status'];
    if (raw is num) {
      return raw.toInt();
    }
    return int.tryParse('${raw ?? ''}') ?? 0;
  }

  String _taskStatusLabel(int status) {
    const map = <int, String>{
      0: '全部',
      1: '运行中',
      2: '已完成',
      3: '失败',
      4: '已取消',
    };
    return map[status] ?? '状态$status';
  }

  Color _taskStatusColor(int status) {
    switch (status) {
      case 1:
        return const Color(0xFF2563EB);
      case 2:
        return const Color(0xFF16A34A);
      case 3:
        return const Color(0xFFDC2626);
      case 4:
        return const Color(0xFF64748B);
      default:
        return const Color(0xFF94A3B8);
    }
  }

  /// 接口 [log] 可能为真实换行或字面量 `\n`，统一成换行供暗色日志框展示。
  String _taskDetailLogText(Map<String, dynamic> detail) {
    final dynamic v = detail['log'];
    if (v == null) {
      return '';
    }
    String s = v.toString();
    if (s.isEmpty) {
      return '';
    }
    s = s.replaceAll('\\r\\n', '\n').replaceAll('\\n', '\n').replaceAll('\\r', '\n');
    s = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    return s.trimRight();
  }

  Map<String, dynamic> _taskDetailMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final dynamic data = raw['data'];
      if (data is Map<String, dynamic>) {
        return Map<String, dynamic>.from(data);
      }
      return Map<String, dynamic>.from(raw);
    }
    if (raw is List && raw.isNotEmpty && raw.first is Map<String, dynamic>) {
      return Map<String, dynamic>.from(raw.first as Map<String, dynamic>);
    }
    return <String, dynamic>{};
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await context.read<ServerApi>().task.getTaskDetail(widget.id);
      final detail = _taskDetailMap(raw);
      if (!mounted) {
        return;
      }
      setState(() => _detail = detail);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _error = error.message);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              AdminLayoutScope.pageHorizontalInsetMinusOf(context, 10),
              0,
              AdminLayoutScope.pageHorizontalInsetOf(context),
              8,
            ),
            child: Row(
              children: <Widget>[
                _TitleLeadingBackChip(
                  onPressed: () => _popOrGoList(context, '/plugins/tasks'),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '任务详情 #${widget.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
                const Spacer(),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.primary,
                    side: BorderSide(
                        color: Theme.of(context).colorScheme.primary),
                  ),
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text(
                    '刷新',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: AdminLayoutScope.pageHorizontalInsetOf(context),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  IgnorePointer(
                    ignoring: _loading,
                    child: _loading
                        ? const ColoredBox(
                            color: Colors.white,
                            child: SizedBox.expand(),
                          )
                        : _error != null
                            ? ErrorCard(message: _error!)
                            : SectionCard(
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Builder(
                                        builder: (BuildContext context) {
                                          final int st =
                                              _taskStatusOf(_detail);
                                          final Color c =
                                              _taskStatusColor(st);
                                          return Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: c,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              boxShadow: <BoxShadow>[
                                                BoxShadow(
                                                  color: c.withValues(
                                                      alpha: 0.35),
                                                  blurRadius: 8,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: Text(
                                              _taskStatusLabel(st),
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                                letterSpacing: 0.2,
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      const SizedBox(height: 20),
                                      const Text(
                                        '标题',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF64748B),
                                          height: 1.2,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      SelectableText(
                                        '${_detail['title'] ?? _detail['name'] ?? '-'}',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF0F172A),
                                          height: 1.35,
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                const Text(
                                                  '创建时间',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight:
                                                        FontWeight.w600,
                                                    color: Color(0xFF64748B),
                                                    height: 1.2,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                SelectableText(
                                                  DynamicSchemaTableCell
                                                      .formatDynamicSchemaDateTimeCell(
                                                    _detail['created_at'] ??
                                                        _detail['createdAt'],
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight:
                                                        FontWeight.w500,
                                                    color: Color(0xFF334155),
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 24),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                const Text(
                                                  '更新时间',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight:
                                                        FontWeight.w600,
                                                    color: Color(0xFF64748B),
                                                    height: 1.2,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                SelectableText(
                                                  DynamicSchemaTableCell
                                                      .formatDynamicSchemaDateTimeCell(
                                                    _detail['updated_at'] ??
                                                        _detail['updatedAt'],
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight:
                                                        FontWeight.w500,
                                                    color: Color(0xFF334155),
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 22),
                                      const Text(
                                        '执行日志',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF334155),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      ReadOnlyCodePanel(
                                        content: () {
                                          final String log =
                                              _taskDetailLogText(_detail);
                                          if (log.isEmpty) {
                                            return '暂无执行日志';
                                          }
                                          return log;
                                        }(),
                                        minHeight: 260,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                  ),
                  if (_loading) const WorkbenchListTableBusyOverlay(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FileLibraryShowcasePage extends StatefulWidget {
  const FileLibraryShowcasePage({super.key});

  @override
  State<FileLibraryShowcasePage> createState() =>
      _FileLibraryShowcasePageState();
}

class _FileLibraryShowcasePageState extends State<FileLibraryShowcasePage> {
  static const Color _kFilePrimary = Color(0xFF2563EB);

  final TextEditingController _keywordController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _paths = <Map<String, dynamic>>[];
  String? _selectedPath;
  String? _selectedExtension;
  bool _tableBusy = true;
  bool _fileSortDesc = true;
  final Set<int> _selectedFileIds = <int>{};

  /// true 为卡片网格，false 为表格列表（展示目录、后缀等列）。
  bool _fileGridMode = false;

  /// 与顶栏「名称」组合；对应接口 `extension` / `link` / `path` / `size` / `sort`。
  final TextEditingController _fileAdvExtensionController =
      TextEditingController();
  final TextEditingController _fileAdvLinkController = TextEditingController();
  final TextEditingController _fileAdvPathController = TextEditingController();
  final TextEditingController _fileAdvSizeController = TextEditingController();
  final TextEditingController _fileAdvSortController = TextEditingController();
  final TextEditingController _fileAdvNameController = TextEditingController();
  List<String> _fileListColumnOrderKeys = <String>[];
  Map<String, bool> _fileListColumnVisible = <String, bool>{};
  List<DynamicColumnDef> _fileTableColumnDefs =
      List<DynamicColumnDef>.from(DynamicListFieldsParser.fileLibraryFallback());
  int _fileListPage = 1;
  int _fileListPageSize = 20;

  Future<void> _refreshFileTableFields() async {
    try {
      final dynamic raw =
          await context.read<ServerApi>().content.getSiteFileListFields();
      final List<DynamicColumnDef> parsed = DynamicListFieldsParser.parse(raw);
      if (!mounted || parsed.isEmpty) {
        return;
      }
      final List<DynamicColumnDef> zh = parsed
          .map(
            (DynamicColumnDef c) => DynamicColumnDef(
              key: c.key,
              label: _fileColumnLabelZh(c.key, c.label),
              autoWidth: c.autoWidth,
            ),
          )
          .toList();
      setState(() {
        _fileTableColumnDefs = zh;
        final Set<String> keys = zh.map((DynamicColumnDef e) => e.key).toSet();
        _fileListColumnOrderKeys.removeWhere((String k) => !keys.contains(k));
        for (final DynamicColumnDef c in zh) {
          if (!_fileListColumnOrderKeys.contains(c.key)) {
            _fileListColumnOrderKeys.add(c.key);
          }
          _fileListColumnVisible.putIfAbsent(c.key, () => true);
        }
      });
    } catch (_) {
      // 保持 [_fileTableColumnDefs] 回退
    }
  }

  String _fileColumnLabelZh(String key, String serverLabel) {
    final String k = key.trim().toLowerCase();
    const Map<String, String> zh = <String, String>{
      'id': 'ID',
      'name': '名称',
      'catalog': '目录',
      'extension': '扩展名',
      'size': '大小',
      'updated_at': '更新时间',
      'updatedat': '更新时间',
      'created_at': '创建时间',
      'createdat': '创建时间',
      'link': '链接',
      'path': '路径',
    };
    final String? byKey = zh[k];
    if (byKey != null) {
      return byKey;
    }
    final String sl = serverLabel.trim();
    if (sl.toLowerCase() == 'createdat') {
      return '创建时间';
    }
    return serverLabel;
  }

  @override
  void initState() {
    super.initState();
    final List<DynamicColumnDef> defs = _fileTableColumnDefs;
    _fileListColumnOrderKeys = defs.map((DynamicColumnDef e) => e.key).toList();
    _fileListColumnVisible = <String, bool>{
      for (final DynamicColumnDef c in defs) c.key: true,
    };
    // 文件库列表默认隐藏扩展名列
    _fileListColumnVisible['extension'] = false;
    _load();
    _loadFileSettings();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshFileTableFields();
    });
  }

  Future<void> _loadFileSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _fileGridMode = prefs.getBool('file_grid_mode') ?? false;
      final savedOrder = prefs.getStringList('file_col_order');
      if (savedOrder != null && savedOrder.isNotEmpty) {
        _fileListColumnOrderKeys = List<String>.from(savedOrder);
      }
      final savedVisRaw = prefs.getString('file_col_vis');
      if (savedVisRaw != null && savedVisRaw.isNotEmpty) {
        try {
          final map = json.decode(savedVisRaw) as Map<String, dynamic>;
          _fileListColumnVisible = map.map((k, v) => MapEntry(k, v == true));
        } catch (_) {}
      }
    });
  }

  Future<void> _saveFileGridMode(bool v) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('file_grid_mode', v);
  }

  Future<void> _saveFileColumnSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('file_col_order', _fileListColumnOrderKeys);
    await prefs.setString('file_col_vis', json.encode(_fileListColumnVisible));
  }

  /// [DropdownButtonFormField] 的 [value] 须落在可选目录内；无效时视为「全部目录」。
  String? _fileLibraryDirectoryDropdownValue() {
    if (_selectedPath == null || _selectedPath!.isEmpty) {
      return null;
    }
    final bool exists = _paths.any(
      (Map<String, dynamic> row) =>
          '${row['path'] ?? ''}' == _selectedPath,
    );
    return exists ? _selectedPath : null;
  }

  Widget _fileLibraryAdvancedSearchTextLink() {
    final bool active = _fileLibraryAdvConditionsActive();
    final Color accent =
        active ? const Color(0xFF1E40AF) : _kFilePrimary;
    return Tooltip(
      message: '高级搜索',
      child: SizedBox(
        height: kWorkbenchSearchFieldHeight,
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _openFileLibraryAdvancedDrawer,
              borderRadius: BorderRadius.circular(4),
              splashFactory: NoSplash.splashFactory,
              overlayColor: const WidgetStatePropertyAll<Color>(
                Colors.transparent,
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(
                  '高级搜索',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.1,
                    color: accent,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fileLibraryDirectoryToolbarPopup() {
    final bool hasDir =
        _selectedPath != null && _selectedPath!.trim().isNotEmpty;
    final Color accent =
        hasDir ? const Color(0xFF1E40AF) : _kFilePrimary;
    return Tooltip(
      message: '目录筛选',
      child: Theme(
        data: Theme.of(context).copyWith(
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: PopupMenuButton<String>(
          padding: EdgeInsets.zero,
          offset: const Offset(0, kWorkbenchToolbarIconExtent + 4),
          tooltip: '',
          onSelected: (String v) {
            setState(() {
              _selectedPath = v.isEmpty ? null : v;
              _fileListPage = 1;
            });
          },
          itemBuilder: (BuildContext menuContext) {
            final List<PopupMenuEntry<String>> entries =
                <PopupMenuEntry<String>>[
              PopupMenuItem<String>(
                value: '',
                child: Row(
                  children: <Widget>[
                    if (_selectedPath == null || _selectedPath!.isEmpty)
                      Icon(Icons.check, size: 18, color: _kFilePrimary)
                    else
                      const SizedBox(width: 18),
                    const SizedBox(width: 8),
                    const Text('全部目录'),
                  ],
                ),
              ),
            ];
            for (final Map<String, dynamic> row in _paths) {
              final String path = '${row['path'] ?? ''}'.trim();
              if (path.isEmpty) {
                continue;
              }
              final String label =
                  '${row['name'] ?? row['path'] ?? ''}'.trim();
              final String display = label.isEmpty ? path : label;
              final bool sel = _selectedPath == path;
              entries.add(
                PopupMenuItem<String>(
                  value: path,
                  child: Row(
                    children: <Widget>[
                      if (sel)
                        Icon(Icons.check, size: 18, color: _kFilePrimary)
                      else
                        const SizedBox(width: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          display,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return entries;
          },
          child: SizedBox(
            height: kWorkbenchToolbarIconExtent,
            width: kWorkbenchToolbarIconExtent,
            child: WorkbenchToolbarIconShell(
              outlineColor: accent,
              child: Icon(
                Icons.folder_outlined,
                size: 18,
                color: accent,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 与顶栏「按后缀筛选」同源，供高级搜索扩展名下拉。
  List<String> _fileLibraryExtensionFilterCodes() {
    final Set<String> fromRows = _rows
        .map(_extensionOf)
        .where((String e) => e.isNotEmpty)
        .map((String e) => e.toLowerCase())
        .toSet();
    final Set<String> known = _kFileLibraryFilterExtensionCodes.toSet();
    final List<String> extras =
        fromRows.where((String e) => !known.contains(e)).toList()..sort();
    return <String>[..._kFileLibraryFilterExtensionCodes, ...extras];
  }

  @override
  void dispose() {
    _keywordController.dispose();
    _fileAdvExtensionController.dispose();
    _fileAdvLinkController.dispose();
    _fileAdvPathController.dispose();
    _fileAdvSizeController.dispose();
    _fileAdvSortController.dispose();
    _fileAdvNameController.dispose();
    super.dispose();
  }

  bool _fileLibraryAdvConditionsActive() {
    return (_selectedPath != null && _selectedPath!.isNotEmpty) ||
        _fileAdvExtensionController.text.trim().isNotEmpty ||
        _fileAdvLinkController.text.trim().isNotEmpty ||
        _fileAdvPathController.text.trim().isNotEmpty ||
        _fileAdvSizeController.text.trim().isNotEmpty ||
        _fileAdvSortController.text.trim().isNotEmpty ||
        _fileAdvNameController.text.trim().isNotEmpty;
  }

  /// [DropdownButtonFormField] 要求 [value] 必须落在 [items] 的 value 集合内。
  String _coerceFileAdvSortDropdownValue() {
    String v = _fileAdvSortController.text.trim();
    if (v == 'updated_at DESC') {
      v = 'created_at DESC';
    } else if (v == 'updated_at ASC') {
      v = 'created_at ASC';
    }
    const Set<String> allowed = <String>{
      '',
      'created_at DESC',
      'created_at ASC',
    };
    return allowed.contains(v) ? v : '';
  }

  Map<String, dynamic> _siteFileListRequestBody() {
    final String sortBase =
        _fileSortDesc ? 'created_at DESC' : 'created_at ASC';
    var sortAdv = _fileAdvSortController.text.trim();
    if (sortAdv == 'updated_at DESC') {
      sortAdv = 'created_at DESC';
    } else if (sortAdv == 'updated_at ASC') {
      sortAdv = 'created_at ASC';
    }
    final Map<String, dynamic> body = <String, dynamic>{
      'page': 1,
      'size': 200,
      'sort': sortAdv.isNotEmpty ? sortAdv : sortBase,
    };
    final String advName = _fileAdvNameController.text.trim();
    final String keywordName = _keywordController.text.trim();
    final String name = advName.isNotEmpty ? advName : keywordName;
    if (name.isNotEmpty) {
      body['name'] = name;
    }
    final String ext = _fileAdvExtensionController.text.trim();
    if (ext.isNotEmpty) {
      body['extension'] = ext.startsWith('.') ? ext : '.$ext';
    }
    final String link = _fileAdvLinkController.text.trim();
    if (link.isNotEmpty) {
      body['link'] = link;
    }
    final String path = _fileAdvPathController.text.trim();
    if (path.isNotEmpty) {
      body['path'] = path;
    }
    final String sizeRaw = _fileAdvSizeController.text.trim();
    if (sizeRaw.isNotEmpty) {
      final int? sz = int.tryParse(sizeRaw);
      if (sz != null) {
        body['size'] = sz;
      }
    }
    return body;
  }

  Future<void> _openFileLibraryAdvancedDrawer() async {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black45,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (BuildContext dialogContext, Animation<double> a1,
          Animation<double> a2) {
        return StatefulBuilder(
          builder: (BuildContext ctx, void Function(void Function()) setLocal) {
            InputDecoration advDecoration({String? hint}) {
              return InputDecoration(
                hintText: hint,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                hintStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  height: 1.35,
                  color: Color(0xFF94A3B8),
                ),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Color(0xFFD6DEEB)),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Color(0xFFD6DEEB)),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Color(0xFF2563EB)),
                ),
              );
            }

            Widget labeled(String title, TextEditingController c, String hint) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: c,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFF0F172A),
                    ),
                    decoration: advDecoration(hint: hint),
                  ),
                ],
              );
            }

            return Align(
              alignment: AlignmentDirectional.centerEnd,
              child: SafeArea(
                child: Material(
                  color: Colors.white,
                  elevation: 16,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    width: math.min(440, MediaQuery.sizeOf(ctx).width * 0.92),
                    height: MediaQuery.sizeOf(ctx).height,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                          child: Row(
                            children: <Widget>[
                              const Expanded(
                                child: Text(
                                  '高级搜索',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '关闭',
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                icon: const Icon(Icons.close),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1, thickness: 1),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                const Text(
                                  '以下为可选筛选条件，可与顶栏「名称」组合；留空表示不参与。',
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.35,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: labeled(
                                        '名称',
                                        _fileAdvNameController,
                                        '选填，文件名关键词',
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Builder(
                                        builder: (BuildContext _) {
                                          final List<String> baseCodes =
                                              _fileLibraryExtensionFilterCodes();
                                          final String raw =
                                              _fileAdvExtensionController.text
                                                  .trim();
                                          final String norm = raw.isEmpty
                                              ? ''
                                              : (raw.startsWith('.')
                                                  ? raw
                                                      .substring(1)
                                                      .toLowerCase()
                                                  : raw.toLowerCase());
                                          final List<String> codes =
                                              norm.isNotEmpty &&
                                                      !baseCodes.contains(norm)
                                                  ? (<String>{
                                                      ...baseCodes,
                                                      norm
                                                    }.toList()
                                                    ..sort())
                                                  : baseCodes;
                                          final String dropdownValue =
                                              norm.isNotEmpty &&
                                                      codes.contains(norm)
                                                  ? norm
                                                  : '';
                                          return Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              const Text(
                                                '扩展名',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  height: 1.2,
                                                  color: Color(0xFF64748B),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              LayoutBuilder(
                                                builder: (BuildContext __,
                                                    BoxConstraints bc) {
                                                  final double w = math.min(
                                                    200,
                                                    bc.maxWidth,
                                                  );
                                                  return SizedBox(
                                                    width: w,
                                                    child:
                                                        DropdownButtonFormField<
                                                            String>(
                                                      isDense: true,
                                                      isExpanded: false,
                                                      value: dropdownValue,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w400,
                                                        color:
                                                            Color(0xFF0F172A),
                                                      ),
                                                      decoration:
                                                          advDecoration(
                                                        hint: '后缀',
                                                      ),
                                                      items: <
                                                          DropdownMenuItem<
                                                              String>>[
                                                        const DropdownMenuItem<
                                                            String>(
                                                          value: '',
                                                          child: Text(
                                                            '全部（不筛选）',
                                                            style: const TextStyle(
                                                              fontSize: 13,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w400,
                                                              color: Color(
                                                                  0xFF0F172A),
                                                            ),
                                                          ),
                                                        ),
                                                        ...codes.map(
                                                          (String c) =>
                                                              DropdownMenuItem<
                                                                  String>(
                                                            value: c,
                                                            child: Text(
                                                              '.$c',
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w400,
                                                                color: Color(
                                                                    0xFF0F172A),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                      onChanged: (String? v) {
                                                        setLocal(() {
                                                          _fileAdvExtensionController
                                                                  .text =
                                                              (v == null ||
                                                                      v.isEmpty)
                                                                  ? ''
                                                                  : '.$v';
                                                        });
                                                      },
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: labeled(
                                        '链接',
                                        _fileAdvLinkController,
                                        '选填',
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: labeled(
                                        '路径',
                                        _fileAdvPathController,
                                        '选填',
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          const Text(
                                            '目录',
                                            style: TextStyle(
                                              fontSize: 13,
                                              height: 1.2,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          LayoutBuilder(
                                            builder: (BuildContext __,
                                                BoxConstraints bc) {
                                              final double w = math.min(
                                                200,
                                                bc.maxWidth,
                                              );
                                              return SizedBox(
                                                width: w,
                                                child:
                                                    DropdownButtonFormField<
                                                        String?>(
                                                  isDense: true,
                                                  isExpanded: false,
                                                  value:
                                                      _fileLibraryDirectoryDropdownValue(),
                                                  hint: const Text(
                                                    '全部目录',
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w400,
                                                      color: Color(0xFF94A3B8),
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w400,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                  decoration: advDecoration(),
                                                  items: <DropdownMenuItem<
                                                      String?>>[
                                                    DropdownMenuItem<String?>(
                                                      value: null,
                                                      child: Text(
                                                        '全部目录',
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w400,
                                                          color: Color(
                                                              0xFF0F172A),
                                                        ),
                                                      ),
                                                    ),
                                                    ..._paths.map(
                                                      (Map<String, dynamic>
                                                          row) {
                                                        final String path =
                                                            '${row['path'] ?? ''}'
                                                                .trim();
                                                        if (path.isEmpty) {
                                                          return null;
                                                        }
                                                        final String label =
                                                            '${row['name'] ?? row['path'] ?? ''}'
                                                                .trim();
                                                        final String display =
                                                            label.isEmpty
                                                                ? path
                                                                : label;
                                                        return DropdownMenuItem<
                                                            String?>(
                                                          value: path,
                                                          child: Text(
                                                            display,
                                                            overflow: TextOverflow
                                                                .ellipsis,
                                                            style: const TextStyle(
                                                              fontSize: 13,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w400,
                                                              color: Color(
                                                                  0xFF0F172A),
                                                            ),
                                                          ),
                                                        );
                                                      },
                                                    ).whereType<
                                                        DropdownMenuItem<
                                                            String?>>(),
                                                  ],
                                                  onChanged: (String? v) {
                                                    setState(() {
                                                      _selectedPath = v;
                                                      _fileListPage = 1;
                                                    });
                                                    setLocal(() {});
                                                  },
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          const Text(
                                            '排序（创建时间）',
                                            style: TextStyle(
                                              fontSize: 13,
                                              height: 1.2,
                                              color: Color(0xFF64748B),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          LayoutBuilder(
                                            builder: (BuildContext __,
                                                BoxConstraints bc) {
                                              final double w = math.min(
                                                200,
                                                bc.maxWidth,
                                              );
                                              return SizedBox(
                                                width: w,
                                                child:
                                                    DropdownButtonFormField<
                                                        String>(
                                                  isDense: true,
                                                  isExpanded: false,
                                                  value:
                                                      _coerceFileAdvSortDropdownValue(),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w400,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                  decoration: InputDecoration(
                                                    hintText: '默认创建时间降序',
                                                    isDense: true,
                                                    contentPadding:
                                                        const EdgeInsets
                                                            .symmetric(
                                                      horizontal: 12,
                                                      vertical: 10,
                                                    ),
                                                    hintStyle: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w400,
                                                      height: 1.35,
                                                      color:
                                                          Color(0xFF94A3B8),
                                                    ),
                                                    border:
                                                        const OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.zero,
                                                      borderSide: BorderSide(
                                                        color:
                                                            Color(0xFFD6DEEB),
                                                      ),
                                                    ),
                                                    enabledBorder:
                                                        const OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.zero,
                                                      borderSide: BorderSide(
                                                        color:
                                                            Color(0xFFD6DEEB),
                                                      ),
                                                    ),
                                                    focusedBorder:
                                                        const OutlineInputBorder(
                                                      borderRadius:
                                                          BorderRadius.zero,
                                                      borderSide: BorderSide(
                                                        color:
                                                            Color(0xFF2563EB),
                                                      ),
                                                    ),
                                                  ),
                                                  items: <DropdownMenuItem<
                                                      String>>[
                                                    DropdownMenuItem<String>(
                                                      value: '',
                                                      child: Text(
                                                        '默认（创建时间降序）',
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w400,
                                                          color: Color(
                                                              0xFF0F172A),
                                                        ),
                                                      ),
                                                    ),
                                                    DropdownMenuItem<String>(
                                                      value: 'created_at DESC',
                                                      child: Text(
                                                        '创建时间降序',
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w400,
                                                          color: Color(
                                                              0xFF0F172A),
                                                        ),
                                                      ),
                                                    ),
                                                    DropdownMenuItem<String>(
                                                      value: 'created_at ASC',
                                                      child: Text(
                                                        '创建时间升序',
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w400,
                                                          color: Color(
                                                              0xFF0F172A),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                  onChanged: (String? value) {
                                                    _fileAdvSortController.text =
                                                        value ?? '';
                                                    setLocal(() {});
                                                  },
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(height: 1, thickness: 1),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                          child: Row(
                            children: <Widget>[
                              TextButton(
                                onPressed: () {
                                  _fileAdvNameController.clear();
                                  _fileAdvExtensionController.clear();
                                  _fileAdvLinkController.clear();
                                  _fileAdvPathController.clear();
                                  _fileAdvSizeController.clear();
                                  _fileAdvSortController.clear();
                                  setState(() {
                                    _selectedPath = null;
                                    _fileListPage = 1;
                                  });
                                  setLocal(() {});
                                },
                                child: const Text('清空条件'),
                              ),
                              const Spacer(),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: _kFilePrimary,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () {
                                  Navigator.of(dialogContext).pop();
                                  setState(() {});
                                  _load(silent: false);
                                },
                                child: const Text('应用'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      transitionBuilder: (BuildContext ctx, Animation<double> animation,
          Animation<double> secondary, Widget child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
          ),
          child: child,
        );
      },
    );
  }

  Future<void> _load({bool silent = false}) async {
    setState(() => _tableBusy = true);
    try {
      final rows = await context.read<RealModuleRepository>().fetchSiteFileList(
            _siteFileListRequestBody(),
          );
      final pathRaw = await context.read<ServerApi>().content.getSitePathList();
      if (!mounted) {
        return;
      }
      setState(() {
        _rows = rows;
        _paths = _extractRowsFromAny(pathRaw);
        _fileListPage = 1;
        if (_selectedPath != null &&
            !_paths.any(
              (Map<String, dynamic> r) =>
                  '${r['path'] ?? ''}' == _selectedPath,
            )) {
          _selectedPath = null;
        }
        _selectedFileIds.removeWhere(
          (int id) => !_rows.any((Map<String, dynamic> r) => r['id'] == id),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _tableBusy = false);
      }
    }
  }

  Future<void> _refreshPathsOnly() async {
    final pathRaw = await context.read<ServerApi>().content.getSitePathList();
    if (!mounted) {
      return;
    }
    setState(() {
      _paths = _extractRowsFromAny(pathRaw);
      if (_selectedPath != null &&
          !_paths.any(
            (Map<String, dynamic> r) =>
                '${r['path'] ?? ''}' == _selectedPath,
          )) {
        _selectedPath = null;
      }
    });
  }

  Future<void> _uploadFile() async {
    final List<SiteUploadOption> directoryOptions = <SiteUploadOption>[];
    final Set<String> seen = <String>{};
    for (final Map<String, dynamic> row in _paths) {
      final String path = '${row['path'] ?? ''}'.trim();
      if (path.isEmpty || !seen.add(path)) {
        continue;
      }
      final String name = '${row['name'] ?? ''}'.trim();
      directoryOptions.add(
        SiteUploadOption(
          label: name.isEmpty ? path : '$name ($path)',
          value: path,
        ),
      );
    }
    final uploadedPath = await SiteFileUploadHelper.pickAndUploadFile(
      context: context,
      api: context.read<ServerApi>(),
      initialPath: _selectedPath ??
          (_paths.isNotEmpty ? '${_paths.first['path'] ?? ''}' : '/'),
      dialogTitle: '上传文件',
      selectorHintText: '选择目录',
      selectorOptions: directoryOptions,
    );
    if (uploadedPath == null || uploadedPath.trim().isEmpty) {
      return;
    }
    await _load(silent: true);
  }

  String _normalizeDirectoryPath(String raw) {
    var value = raw.trim().replaceAll('\\', '/');
    while (value.startsWith('/')) {
      value = value.substring(1);
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }

  Future<void> _editPath({Map<String, dynamic>? row}) async {
    final bool isCreate = row == null;
    final nameController =
        TextEditingController(text: '${row?['name'] ?? ''}');
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isCreate ? '新增目录' : '编辑目录'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('目录名称'),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: nameController,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(
                  hintText: '目录名称',
                  hintStyle: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF94A3B8),
                  ),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _kFilePrimary,
              foregroundColor: Colors.white,
              minimumSize: const Size(
                0,
                AppConstants.workbenchFilledButtonHeight,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () async {
              try {
                final String name = nameController.text.trim();
                if (name.isEmpty) {
                  AppNotice.showAuto(dialogContext, '目录名称必填');
                  return;
                }
                if (isCreate) {
                  final String path = _normalizeDirectoryPath(name);
                  if (path.isEmpty) {
                    AppNotice.showAuto(dialogContext, '目录名称无效');
                    return;
                  }
                  final Map<String, dynamic> payload = <String, dynamic>{
                    'name': name,
                    'path': path,
                  };
                  await context
                      .read<ServerApi>()
                      .content
                      .createSitePath(payload);
                } else {
                  await context.read<ServerApi>().content.updateSitePath(
                    <String, dynamic>{
                      'id': row['id'],
                      'name': name,
                    },
                  );
                }
                if (!mounted) {
                  return;
                }
                Navigator.of(dialogContext).pop();
                await _refreshPathsOnly();
              } on ApiException catch (error) {
                if (!dialogContext.mounted) {
                  return;
                }
                AppNotice.error(dialogContext, error.message);
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  String _catalogLabelForFile(Map<String, dynamic> row) {
    final String fp = '${row['path'] ?? ''}';
    String bestName = '';
    int bestLen = -1;
    for (final Map<String, dynamic> p in _paths) {
      final String base = '${p['path'] ?? ''}'.trim();
      if (base.isEmpty) {
        continue;
      }
      if (fp.contains(base) && base.length > bestLen) {
        bestLen = base.length;
        bestName = '${p['name'] ?? base}'.trim();
      }
    }
    if (bestName.isNotEmpty) {
      return bestName;
    }
    return '—';
  }

  String _fileListCellText(Map<String, dynamic> row, String columnKey) {
    switch (columnKey) {
      case 'catalog':
        return _catalogLabelForFile(row);
      case 'extension':
        final String e = _extensionOf(row);
        return e.isEmpty ? '—' : '.$e';
      case 'updated_at':
      case 'updatedAt':
        return DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(
          row['updated_at'] ?? row['updatedAt'],
        );
      case 'created_at':
      case 'createdAt':
        return DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(
          row['created_at'] ?? row['createdAt'],
        );
      default:
        return '${row[columnKey] ?? ''}'.trim();
    }
  }

  List<DynamicColumnDef> _visibleOrderedFileListColumns() {
    final List<DynamicColumnDef> defs = _fileTableColumnDefs;
    final Map<String, DynamicColumnDef> byKey = <String, DynamicColumnDef>{
      for (final DynamicColumnDef c in defs) c.key: c,
    };
    final List<DynamicColumnDef> out = <DynamicColumnDef>[];
    for (final String k in _fileListColumnOrderKeys) {
      if (_fileListColumnVisible[k] == false) {
        continue;
      }
      final DynamicColumnDef? c = byKey[k];
      if (c != null) {
        out.add(c);
      }
    }
    return out;
  }

  Future<void> _openFileListColumnConfig() async {
    final List<DynamicColumnDef> defs = _fileTableColumnDefs;
    final List<String> orderInit = List<String>.from(_fileListColumnOrderKeys);
    orderInit.removeWhere(
        (String k) => !defs.any((DynamicColumnDef c) => c.key == k));
    for (final DynamicColumnDef c in defs) {
      if (!orderInit.contains(c.key)) {
        orderInit.add(c.key);
      }
    }
    final Map<String, bool> visInit = <String, bool>{
      for (final DynamicColumnDef c in defs)
        c.key: _fileListColumnVisible[c.key] != false,
    };
    final WorkbenchColumnConfigResult? r =
        await showDialog<WorkbenchColumnConfigResult>(
      context: context,
      builder: (BuildContext ctx) => WorkbenchColumnConfigDialog(
        columns: defs,
        initialOrder: orderInit,
        initialVisible: visInit,
      ),
    );
    if (r == null || !mounted) {
      return;
    }
    setState(() {
      _fileListColumnOrderKeys
        ..clear()
        ..addAll(r.order);
      for (final MapEntry<String, bool> e in r.visible.entries) {
        _fileListColumnVisible[e.key] = e.value;
      }
      _saveFileColumnSettings();
    });
  }

  int _fileSuffixMenuSelectedIndex(List<String> rawExts) {
    if (_selectedExtension == null) {
      return 0;
    }
    final int i = rawExts.indexOf(_selectedExtension!);
    return i < 0 ? 0 : i + 1;
  }

  bool _everyFileVisibleSelected(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    for (final Map<String, dynamic> r in rows) {
      if (!_selectedFileIds.contains(r['id'] as int)) {
        return false;
      }
    }
    return true;
  }

  bool _someFileVisibleSelected(List<Map<String, dynamic>> rows) {
    for (final Map<String, dynamic> r in rows) {
      if (_selectedFileIds.contains(r['id'] as int)) {
        return true;
      }
    }
    return false;
  }

  bool? _selectAllFilesCheckboxValue(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    if (_everyFileVisibleSelected(rows)) {
      return true;
    }
    if (_someFileVisibleSelected(rows)) {
      return null;
    }
    return false;
  }

  void _onSelectAllFilesChanged(
    List<Map<String, dynamic>> rows,
    bool? next,
  ) {
    if (rows.isEmpty) {
      return;
    }
    setState(() {
      if (next == true) {
        for (final Map<String, dynamic> r in rows) {
          _selectedFileIds.add(r['id'] as int);
        }
      } else {
        for (final Map<String, dynamic> r in rows) {
          _selectedFileIds.remove(r['id'] as int);
        }
      }
    });
  }

  Future<void> _batchDeleteSelectedFiles() async {
    if (_selectedFileIds.isEmpty) {
      return;
    }
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('批量删除'),
        content: Text('确定删除选中的 ${_selectedFileIds.length} 条站点文件记录？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _kFilePrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<ServerApi>().content.batchDeleteSiteFile(
            _selectedFileIds.toList(),
          );
      if (!mounted) {
        return;
      }
      setState(() => _selectedFileIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    }
  }

  Future<void> _clearAllSiteFiles() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('清空所有站点文件'),
        content: const Text(
          '将删除全部站点文件元数据记录，操作不可恢复。是否继续？',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<ServerApi>().content.deleteAllSiteFile();
      if (!mounted) {
        return;
      }
      setState(() => _selectedFileIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    }
  }

  Future<void> _managePaths() async {
    final List<Map<String, dynamic>> dialogPaths =
        List<Map<String, dynamic>>.from(_paths);
    final Set<int> dialogSelectedPathIds = <int>{};

    Future<void> refreshDialogPaths(StateSetter setDialogState) async {
      final dynamic raw =
          await context.read<ServerApi>().content.getSitePathList();
      final List<Map<String, dynamic>> parsed = _extractRowsFromAny(raw);
      if (!mounted) {
        return;
      }
      setState(() => _paths = parsed);
      setDialogState(() {
        dialogPaths
          ..clear()
          ..addAll(parsed);
        dialogSelectedPathIds.removeWhere(
          (int id) =>
              !dialogPaths.any((Map<String, dynamic> r) => r['id'] == id),
        );
      });
    }

    Future<bool> confirmPathDelete(
      BuildContext dialogContext,
      String title,
      String body,
    ) async {
      final bool? ok = await showDialog<bool>(
        context: dialogContext,
        builder: (BuildContext ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _kFilePrimary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('删除'),
            ),
          ],
        ),
      );
      return ok == true;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          bool? selectAllPathsValue() {
            if (dialogPaths.isEmpty) {
              return false;
            }
            final int n = dialogPaths.length;
            int c = 0;
            for (final Map<String, dynamic> r in dialogPaths) {
              if (dialogSelectedPathIds.contains(r['id'] as int)) {
                c++;
              }
            }
            if (c == 0) {
              return false;
            }
            if (c == n) {
              return true;
            }
            return null;
          }

          void onSelectAllPaths(bool? v) {
            if (dialogPaths.isEmpty) {
              return;
            }
            setDialogState(() {
              if (v == true) {
                for (final Map<String, dynamic> r in dialogPaths) {
                  dialogSelectedPathIds.add(r['id'] as int);
                }
              } else {
                for (final Map<String, dynamic> r in dialogPaths) {
                  dialogSelectedPathIds.remove(r['id'] as int);
                }
              }
            });
          }

          Future<void> batchDeletePaths() async {
            if (dialogSelectedPathIds.isEmpty) {
              return;
            }
            if (!await confirmPathDelete(
              dialogContext,
              '批量删除目录',
              '确定删除选中的 ${dialogSelectedPathIds.length} 条目录规则？',
            )) {
              return;
            }
            try {
              await context.read<ServerApi>().content.batchDeleteSitePath(
                    dialogSelectedPathIds.toList(),
                  );
              if (!dialogContext.mounted) {
                return;
              }
              AppNotice.showAuto(dialogContext, '已批量删除');
              await refreshDialogPaths(setDialogState);
              setDialogState(() => dialogSelectedPathIds.clear());
            } on ApiException catch (error) {
              if (!dialogContext.mounted) {
                return;
              }
              AppNotice.error(dialogContext, error.message);
            }
          }

          Future<void> clearAllPaths() async {
            final bool? ok = await showDialog<bool>(
              context: dialogContext,
              builder: (BuildContext ctx) => AlertDialog(
                title: const Text('清空站点目录'),
                content: const Text(
                  '将删除全部站点目录规则，操作不可恢复。是否继续？',
                ),
                actions: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: const Text('确认清空'),
                  ),
                ],
              ),
            );
            if (ok != true) {
              return;
            }
            try {
              await context.read<ServerApi>().content.deleteAllSitePath();
              if (!dialogContext.mounted) {
                return;
              }
              AppNotice.showAuto(dialogContext, '已清空目录');
              await refreshDialogPaths(setDialogState);
              setDialogState(() => dialogSelectedPathIds.clear());
            } on ApiException catch (error) {
              if (!dialogContext.mounted) {
                return;
              }
              AppNotice.error(dialogContext, error.message);
            }
          }

          return AlertDialog(
            titlePadding: const EdgeInsets.fromLTRB(24, 20, 16, 0),
            title: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                const Expanded(
                  child: Text(
                    '目录管理',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kFilePrimary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(
                      0,
                      AppConstants.workbenchFilledButtonHeight,
                    ),
                    maximumSize: const Size(
                      double.infinity,
                      AppConstants.workbenchFilledButtonHeight,
                    ),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    await _editPath();
                    await refreshDialogPaths(setDialogState);
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('新增'),
                ),
              ],
            ),
            content: SizedBox(
              width: 520,
              height: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: dialogPaths.isEmpty
                        ? const Center(
                            child: Text(
                              '暂无目录',
                              style: TextStyle(color: Color(0xFF64748B)),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (BuildContext context,
                                BoxConstraints constraints) {
                              return ScrollConfiguration(
                                behavior: _desktopDragScrollBehavior,
                                child: Scrollbar(
                                  thumbVisibility: true,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.vertical,
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minWidth: constraints.maxWidth,
                                        ),
                                        child: DataTable(
                                          headingRowHeight:
                                              LinkRouterTableStyle.headerHeight,
                                          headingRowColor:
                                              WidgetStateProperty.all<Color>(
                                            LinkRouterTableStyle
                                                .headingRowColor,
                                          ),
                                          headingTextStyle: LinkRouterTableStyle
                                              .headingTextStyle,
                                          dataRowMinHeight: LinkRouterTableStyle
                                              .dataRowHeight,
                                          dataRowMaxHeight: LinkRouterTableStyle
                                              .dataRowHeight,
                                          horizontalMargin: LinkRouterTableStyle
                                              .horizontalMargin,
                                          checkboxHorizontalMargin:
                                              LinkRouterTableStyle
                                                  .checkboxHorizontalMargin,
                                          columnSpacing: LinkRouterTableStyle
                                              .columnSpacing,
                                          dividerThickness: LinkRouterTableStyle
                                              .rowDividerThickness,
                                          border: null,
                                          columns: <DataColumn>[
                                            DataColumn(
                                              label: workbenchListCheckboxRail(
                                                context,
                                                height: LinkRouterTableStyle
                                                    .headerHeight,
                                                activeFillColor: _kFilePrimary,
                                                checkbox: Checkbox(
                                                  tristate: true,
                                                  value: selectAllPathsValue(),
                                                  onChanged: dialogPaths.isEmpty
                                                      ? null
                                                      : onSelectAllPaths,
                                                ),
                                              ),
                                            ),
                                            DataColumn(
                                              label: Text(
                                                '目录名称',
                                                style: LinkRouterTableStyle
                                                    .headingTextStyle,
                                              ),
                                            ),
                                            DataColumn(
                                              label: Text(
                                                '操作',
                                                style: LinkRouterTableStyle
                                                    .headingTextStyle,
                                              ),
                                            ),
                                          ],
                                          rows: dialogPaths
                                              .map((Map<String, dynamic> row) {
                                            final int id = row['id'] as int;
                                            return DataRow(
                                              cells: <DataCell>[
                                                DataCell(
                                                  workbenchListCheckboxRail(
                                                    context,
                                                    height: LinkRouterTableStyle
                                                        .dataRowHeight,
                                                    activeFillColor:
                                                        _kFilePrimary,
                                                    checkbox: Checkbox(
                                                      value:
                                                          dialogSelectedPathIds
                                                              .contains(id),
                                                      onChanged: (bool? v) {
                                                        setDialogState(() {
                                                          if (v == true) {
                                                            dialogSelectedPathIds
                                                                .add(id);
                                                          } else {
                                                            dialogSelectedPathIds
                                                                .remove(id);
                                                          }
                                                        });
                                                      },
                                                    ),
                                                  ),
                                                ),
                                                DataCell(
                                                  WorkbenchTapToCopy
                                                      .wrapPlainIfCopyable(
                                                    plain:
                                                        '${row['name'] ?? row['path'] ?? ''}',
                                                    child: Text(
                                                      '${row['name'] ?? row['path'] ?? ''}',
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                DataCell(
                                                  Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: <Widget>[
                                                      IconButton(
                                                        tooltip: '编辑',
                                                        icon: Icon(
                                                          Icons.edit_outlined,
                                                          size: 20,
                                                          color: _kFilePrimary,
                                                        ),
                                                        onPressed: () async {
                                                          await _editPath(
                                                              row: row);
                                                          await refreshDialogPaths(
                                                            setDialogState,
                                                          );
                                                        },
                                                      ),
                                                      IconButton(
                                                        tooltip: '删除',
                                                        icon: const Icon(
                                                          Icons.delete_outline,
                                                          size: 20,
                                                          color: Color(
                                                            0xFFDC2626,
                                                          ),
                                                        ),
                                                        onPressed: () async {
                                                          if (!await confirmPathDelete(
                                                            dialogContext,
                                                            '删除目录',
                                                            '确定删除目录「${row['name'] ?? row['path']}」？此操作不可恢复。',
                                                          )) {
                                                            return;
                                                          }
                                                          try {
                                                            await context
                                                                .read<
                                                                    ServerApi>()
                                                                .content
                                                                .batchDeleteSitePath(<int>[
                                                              id,
                                                            ]);
                                                            await refreshDialogPaths(
                                                              setDialogState,
                                                            );
                                                            setDialogState(
                                                              () =>
                                                                  dialogSelectedPathIds
                                                                      .remove(
                                                                id,
                                                              ),
                                                            );
                                                          } on ApiException catch (error) {
                                                            if (!dialogContext
                                                                .mounted) {
                                                              return;
                                                            }
                                                            AppNotice.error(
                                                              dialogContext,
                                                              error.message,
                                                            );
                                                          }
                                                        },
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(height: 1, thickness: 1),
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        workbenchListCheckboxRail(
                          dialogContext,
                          height: AppConstants.workbenchFilledButtonHeight,
                          activeFillColor: _kFilePrimary,
                          checkbox: Checkbox(
                            tristate: true,
                            value: selectAllPathsValue(),
                            onChanged:
                                dialogPaths.isEmpty ? null : onSelectAllPaths,
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          style: _kPathDialogBatchFilledOutlineStyle(
                            _kFilePrimary,
                          ),
                          onPressed: dialogSelectedPathIds.isEmpty
                              ? null
                              : batchDeletePaths,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('批量删除'),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          style: _kPathDialogBatchFilledOutlineStyle(
                            _kFilePrimary,
                          ),
                          onPressed: dialogPaths.isEmpty ? null : clearAllPaths,
                          icon:
                              const Icon(Icons.delete_sweep_outlined, size: 18),
                          label: const Text('清空所有数据'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _deleteFile(int id) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('删除文件'),
        content: const Text('确定删除该文件记录？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _kFilePrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<RealModuleRepository>().delete('file-library', id);
      _selectedFileIds.remove(id);
      await _load(silent: true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    }
  }

  Future<void> _renameFile(Map<String, dynamic> row) async {
    final ext = _extensionOf(row);
    final initialName = '${row['name'] ?? ''}'.trim();
    final name = await _showSingleFieldDialog(
      context,
      title: '文件改名',
      label: ext.isEmpty ? '文件名称（需含后缀）' : '文件名称（自动补后缀 .$ext）',
      initialValue: initialName,
      accentColor: _kFilePrimary,
    );
    if (name == null || name.trim().isEmpty) {
      return;
    }
    var nextName = name.trim();
    if (ext.isNotEmpty && !nextName.toLowerCase().endsWith('.$ext')) {
      nextName = '$nextName.$ext';
    }
    try {
      await context.read<RealModuleRepository>().update(
        'file-library',
        row['id'] as int,
        <String, dynamic>{
          'name': nextName,
        },
      );
      await _load(silent: true);
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    }
  }

  String _extensionOf(Map<String, dynamic> row) {
    final ext = '${row['extension'] ?? ''}'.trim().toLowerCase();
    if (ext.isNotEmpty) {
      return ext.startsWith('.') ? ext.substring(1) : ext;
    }
    final name = '${row['name'] ?? ''}'.toLowerCase();
    var idx = name.lastIndexOf('.');
    if (idx >= 0 && idx < name.length - 1) {
      return name.substring(idx + 1);
    }
    final link = '${row['link'] ?? ''}'.toLowerCase();
    idx = link.lastIndexOf('.');
    if (idx < 0 || idx == link.length - 1) {
      return '';
    }
    return link.substring(idx + 1);
  }

  DateTime _parseFileRowTime(Map<String, dynamic> row) {
    final String raw =
        '${row['created_at'] ?? row['createdAt'] ?? row['updated_at'] ?? row['updatedAt'] ?? ''}'
            .trim();
    if (raw.isEmpty) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  /// 列表模式下的表格；网格模式为卡片宫格（均为当前页 [pageRows]）。
  Widget _buildFileListBody(
    List<Map<String, dynamic>> pageRows, {
    required bool filteredEmpty,
  }) {
    if (_fileGridMode) {
      if (filteredEmpty) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              '暂无文件',
              style: TextStyle(color: Color(0xFF64748B)),
            ),
          ),
        );
      }
      return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) {
          int columns = 4;
          if (c.maxWidth < AppBreakpoints.shellLayoutCompactMaxWidth) {
            columns = (c.maxWidth / 160).floor().clamp(1, 4);
          }
          return GridView.builder(
            padding: EdgeInsets.zero,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 0.95,
            ),
            itemCount: pageRows.length,
            itemBuilder: (BuildContext context, int index) {
              final Map<String, dynamic> row = pageRows[index];
              final int id = row['id'] as int;
              return _FilePreviewCard(
                row: row,
                extension: _extensionOf(row),
                selected: _selectedFileIds.contains(id),
                onSelectionChanged: (bool? v) {
                  setState(() {
                    if (v == true) {
                      _selectedFileIds.add(id);
                    } else {
                      _selectedFileIds.remove(id);
                    }
                  });
                },
                onDelete: () => _deleteFile(id),
                onRename: () => _renameFile(row),
              );
            },
          );
        },
      );
    }
    final List<DynamicColumnDef> cols = _visibleOrderedFileListColumns();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return ScrollConfiguration(
          behavior: _desktopDragScrollBehavior,
          child: Stack(
            children: <Widget>[
              Scrollbar(
                thumbVisibility: true,
                child: SingleChildScrollView(
                  scrollDirection: Axis.vertical,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(minWidth: constraints.maxWidth),
                      child: DataTable(
                        headingRowHeight: LinkRouterTableStyle.headerHeight,
                        headingRowColor: WidgetStateProperty.all<Color>(
                          LinkRouterTableStyle.headingRowColor,
                        ),
                        headingTextStyle: LinkRouterTableStyle.headingTextStyle,
                        dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
                        dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
                        horizontalMargin: LinkRouterTableStyle.horizontalMargin,
                        checkboxHorizontalMargin:
                            LinkRouterTableStyle.checkboxHorizontalMargin,
                        columnSpacing: LinkRouterTableStyle.columnSpacing,
                        dividerThickness:
                            LinkRouterTableStyle.rowDividerThickness,
                        border: null,
                        columns: <DataColumn>[
                          DataColumn(
                            label: workbenchListCheckboxRail(
                              context,
                              height: LinkRouterTableStyle.headerHeight,
                              activeFillColor: _kFilePrimary,
                              checkbox: Checkbox(
                                tristate: true,
                                value: _selectAllFilesCheckboxValue(pageRows),
                                onChanged: pageRows.isEmpty
                                    ? null
                                    : (bool? v) => _onSelectAllFilesChanged(
                                          pageRows,
                                          v,
                                        ),
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '缩略图',
                              style: LinkRouterTableStyle.headingTextStyle,
                            ),
                          ),
                          ...cols.map(
                            (DynamicColumnDef c) => DataColumn(
                              label: Text(
                                c.label,
                                style: LinkRouterTableStyle.headingTextStyle,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: Text(
                              '操作',
                              style: LinkRouterTableStyle.headingTextStyle,
                            ),
                          ),
                        ],
                        rows: pageRows.map((Map<String, dynamic> row) {
                          final int id = row['id'] as int;
                          return DataRow(
                            cells: <DataCell>[
                              DataCell(
                                workbenchListCheckboxRail(
                                  context,
                                  height: LinkRouterTableStyle.dataRowHeight,
                                  activeFillColor: _kFilePrimary,
                                  checkbox: Checkbox(
                                    value: _selectedFileIds.contains(id),
                                    onChanged: (bool? v) {
                                      setState(() {
                                        if (v == true) {
                                          _selectedFileIds.add(id);
                                        } else {
                                          _selectedFileIds.remove(id);
                                        }
                                      });
                                    },
                                  ),
                                ),
                              ),
                              DataCell(
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: Center(
                                    child: _workbenchFileListThumbnail(
                                      row: row,
                                      extension: _extensionOf(row),
                                      size: 44,
                                    ),
                                  ),
                                ),
                              ),
                              ...cols.map(
                                (DynamicColumnDef c) => DataCell(
                                  WorkbenchTapToCopy.wrapForSchemaColumn(
                                    column: c,
                                    row: row,
                                    child: Text(
                                      _fileListCellText(row, c.key),
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                                ),
                              ),
                              DataCell(
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    IconButton(
                                      tooltip: '编辑',
                                      icon: Icon(
                                        Icons.edit_outlined,
                                        size: 20,
                                        color: _kFilePrimary,
                                      ),
                                      onPressed: () => _renameFile(row),
                                    ),
                                    IconButton(
                                      tooltip: '删除',
                                      icon: const Icon(Icons.delete_outline,
                                          size: 20, color: Color(0xFFDC2626)),
                                      onPressed: () => _deleteFile(id),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
              if (pageRows.isEmpty)
                Positioned(
                  top: LinkRouterTableStyle.headerHeight,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: const IgnorePointer(
                    child: Center(
                      child: Text(
                        '暂无文件',
                        style: TextStyle(color: Color(0xFF64748B)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<String> extensionFilters = _fileLibraryExtensionFilterCodes();
    final List<Map<String, dynamic>> visibleRows =
        List<Map<String, dynamic>>.from(
      _rows.where((row) {
        if (_selectedPath != null &&
            _selectedPath!.isNotEmpty &&
            !'${row['path'] ?? ''}'.contains(_selectedPath!)) {
          return false;
        }
        if (_selectedExtension != null &&
            _selectedExtension!.isNotEmpty &&
            _extensionOf(row) != _selectedExtension) {
          return false;
        }
        return true;
      }),
    )..sort((Map<String, dynamic> a, Map<String, dynamic> b) {
            final int c = _parseFileRowTime(a).compareTo(_parseFileRowTime(b));
            return _fileSortDesc ? -c : c;
          });
    final int fileTotalPages =
        _contentLibraryClientTotalPages(visibleRows.length, _fileListPageSize);
    final int fileSafePage = _fileListPage.clamp(1, fileTotalPages);
    if (fileSafePage != _fileListPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _fileListPage = fileSafePage);
        }
      });
    }
    final List<Map<String, dynamic>> pagedFileRows =
        _contentLibraryClientPageSlice(
      visibleRows,
      fileSafePage,
      _fileListPageSize,
    );
    final List<String> extMenuLabels =
        extensionFilters.map((String e) => '.$e').toList();
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints bc) {
                final bool narrow =
                    bc.maxWidth < AppBreakpoints.shellLayoutCompactMaxWidth;
                final List<Widget> titleLeading = <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '文件库',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                ];
                final List<Widget> actions = <Widget>[
                  workbenchHeaderRefreshButton(
                    context,
                    onPressed: () => _load(silent: false),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _kFilePrimary,
                        side: const BorderSide(color: _kFilePrimary),
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _managePaths,
                      icon: const Icon(Icons.folder_outlined, size: 18),
                      label: const Text('目录管理'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _kFilePrimary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _uploadFile,
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: const Text('上传文件'),
                    ),
                  ),
                ];
                return Padding(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
                  child: narrow
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: titleLeading,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: actions,
                            ),
                          ],
                        )
                      : Row(
                          children: <Widget>[
                            ...titleLeading,
                            const Spacer(),
                            ...actions,
                          ],
                        ),
                );
              },
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints bc) {
                        final bool narrow =
                            bc.maxWidth <
                                AppBreakpoints.shellLayoutCompactMaxWidth;
                        final Widget keywordBar = WorkbenchUnderlineKeywordBar(
                          controller: _keywordController,
                          label: '名称',
                          hintText: '请输入文件名称',
                          fieldHeight: kWorkbenchSearchFieldHeight,
                          onSearch: () => _load(silent: false),
                          onAdvancedSearch: _openFileLibraryAdvancedDrawer,
                          showInlineAdvancedSearch: false,
                          accentColor: _fileLibraryAdvConditionsActive()
                              ? const Color(0xFF1E40AF)
                              : _kFilePrimary,
                          expandInputWidth: narrow,
                          inputWidth: kWorkbenchKeywordFieldWidth,
                          searchTooltip: '查询',
                        );
                        final List<Widget> toolbarRest = <Widget>[
                          _fileLibraryDirectoryToolbarPopup(),
                          WorkbenchIndexOptionMenuButton(
                            tooltip: '按后缀筛选',
                            allLabel: '全部后缀',
                            optionLabels: extMenuLabels,
                            selectedIndex: _fileSuffixMenuSelectedIndex(
                              extensionFilters,
                            ),
                            onSelectedIndex: (int i) {
                              setState(() {
                                _selectedExtension =
                                    i == 0 ? null : extensionFilters[i - 1];
                                _fileListPage = 1;
                              });
                            },
                            accentColor: _kFilePrimary,
                            iconOutlineColor: _kFilePrimary,
                          ),
                          WorkbenchSortOrderMenuButton(
                            sortDesc: _fileSortDesc,
                            tooltip: '排序（创建时间）',
                            iconOutlineColor: _kFilePrimary,
                            onOrderSelected: (String v) {
                              final bool desc = v == 'DESC';
                              if (desc == _fileSortDesc) {
                                return;
                              }
                              setState(() {
                                _fileSortDesc = desc;
                                _fileListPage = 1;
                              });
                            },
                          ),
                          _fileLibraryAdvancedSearchTextLink(),
                          Tooltip(
                            message: _fileGridMode ? '切换为列表' : '切换为网格',
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: () => setState(() {
                                  _fileGridMode = !_fileGridMode;
                                  _fileListPage = 1;
                                  _saveFileGridMode(_fileGridMode);
                                }),
                                borderRadius: BorderRadius.circular(4),
                                child: WorkbenchToolbarIconShell(
                                  outlineColor: _kFilePrimary,
                                  child: Icon(
                                    _fileGridMode
                                        ? Icons.view_list_outlined
                                        : Icons.grid_view_outlined,
                                    size: 18,
                                    color: _kFilePrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (!_fileGridMode)
                            WorkbenchColumnConfigIconButton(
                              tooltip: '显示列',
                              iconOutlineColor: _kFilePrimary,
                              onPressed: _openFileListColumnConfig,
                            ),
                        ];
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
                          child: narrow
                              ? Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    keywordBar,
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: kWorkbenchToolbarIconSpacing,
                                      runSpacing: 8,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: toolbarRest,
                                    ),
                                  ],
                                )
                              : Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.center,
                                  children: <Widget>[
                                    keywordBar,
                                    const SizedBox(
                                      width: kWorkbenchToolbarIconSpacing,
                                    ),
                                    toolbarRest[0],
                                    const SizedBox(
                                      width: kWorkbenchToolbarIconSpacing,
                                    ),
                                    toolbarRest[1],
                                    const SizedBox(
                                      width: kWorkbenchToolbarIconSpacing,
                                    ),
                                    toolbarRest[2],
                                    const SizedBox(width: 6),
                                    toolbarRest[3],
                                    const Spacer(),
                                    toolbarRest[4],
                                    if (!_fileGridMode) ...<Widget>[
                                      const SizedBox(
                                        width: kWorkbenchToolbarIconSpacing,
                                      ),
                                      toolbarRest[5],
                                    ],
                                  ],
                                ),
                        );
                      },
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(
                          top: AppConstants.workbenchDividerToBodySpacing,
                          bottom: 10,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            _buildFileListBody(
                              pagedFileRows,
                              filteredEmpty: visibleRows.isEmpty,
                            ),
                            if (_tableBusy)
                              WorkbenchListTableBusyOverlay(
                                progressColor: _kFilePrimary,
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
                      child: LayoutBuilder(
                        builder: (BuildContext context, BoxConstraints bc) {
                          final bool narrow =
                              bc.maxWidth <
                                  AppBreakpoints.shellLayoutCompactMaxWidth;
                          final Widget pager = _LinkRouterPagerBar(
                            page: fileSafePage,
                            pageSize: _fileListPageSize,
                            total: visibleRows.length,
                            totalPages: fileTotalPages,
                            onPrev: fileSafePage <= 1
                                ? null
                                : () => setState(
                                      () => _fileListPage = fileSafePage - 1,
                                    ),
                            onNext: fileSafePage >= fileTotalPages
                                ? null
                                : () => setState(
                                      () => _fileListPage = fileSafePage + 1,
                                    ),
                            onPageSizeChanged: (int v) {
                              setState(() {
                                _fileListPageSize = v;
                                _fileListPage = 1;
                              });
                            },
                            onPageJump: (int v) {
                              final int target =
                                  v.clamp(1, fileTotalPages);
                              if (target == fileSafePage) {
                                return;
                              }
                              setState(() => _fileListPage = target);
                            },
                          );
                          final List<Widget> batchActions = <Widget>[
                            workbenchListCheckboxRail(
                              context,
                              height:
                                  AppConstants.workbenchFilledButtonHeight,
                              activeFillColor: _kFilePrimary,
                              checkbox: Checkbox(
                                tristate: true,
                                value: _selectAllFilesCheckboxValue(
                                  pagedFileRows,
                                ),
                                onChanged: pagedFileRows.isEmpty
                                    ? null
                                    : (bool? v) => _onSelectAllFilesChanged(
                                          pagedFileRows,
                                          v,
                                        ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height:
                                  AppConstants.workbenchFilledButtonHeight,
                              child: OutlinedButton.icon(
                                style: _kFileLibraryWorkbenchOutlinedStyle(
                                  _kFilePrimary,
                                ),
                                onPressed: _selectedFileIds.isEmpty
                                    ? null
                                    : _batchDeleteSelectedFiles,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                                label: const Text('批量删除'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              height:
                                  AppConstants.workbenchFilledButtonHeight,
                              child: OutlinedButton.icon(
                                style: _kFileLibraryWorkbenchOutlinedStyle(
                                  _kFilePrimary,
                                ),
                                onPressed: visibleRows.isEmpty
                                    ? null
                                    : _clearAllSiteFiles,
                                icon: const Icon(
                                  Icons.delete_sweep_outlined,
                                  size: 18,
                                ),
                                label: const Text('清空所有数据'),
                              ),
                            ),
                          ];
                          if (narrow) {
                            return Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment:
                                      WrapCrossAlignment.center,
                                  children: batchActions,
                                ),
                                const SizedBox(height: 8),
                                pager,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: <Widget>[
                              ...batchActions,
                              const Spacer(),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: pager,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 文本/模板/文件库卡片外阴影（与文本库网格卡片一致）。
const List<BoxShadow> _kWorkbenchLibraryCardShadows = <BoxShadow>[
  BoxShadow(
    color: Color(0x140F172A),
    blurRadius: 14,
    offset: Offset(0, 4),
  ),
  BoxShadow(
    color: Color(0x0A0F172A),
    blurRadius: 6,
    offset: Offset(0, 1),
  ),
];

// ============================================================================
// 页面模块（站点页面列表；与 /cms/content/get-site-page-list 的 title / label / type 筛选一致）
// ============================================================================

class PageModuleShowcasePage extends StatefulWidget {
  const PageModuleShowcasePage({super.key});

  @override
  State<PageModuleShowcasePage> createState() => _PageModuleShowcasePageState();
}

class _PageModuleShowcasePageState extends State<PageModuleShowcasePage> {
  static const Color _kPagePrimary = Color(0xFF2563EB);

  /// 页面类型：与接口 `type` 一致（support / policy / page）
  static const List<({String label, String value})> _pageTypes = <({String label, String value})>[
    (label: '支持页', value: 'support'),
    (label: '政策页', value: 'policy'),
    (label: '单页', value: 'page'),
  ];

  final TextEditingController _keywordController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  final Set<int> _selectedIds = <int>{};
  bool _tableBusy = true;
  bool _sortDesc = true;
  bool _gridMode = true;
  /// 与 `/cms/content/get-site-page-list` 请求体检索字段一致：title / label / type
  String _pageSearchField = 'title';

  int _listPage = 1;
  int _listPageSize = 20;

  List<DynamicColumnDef> _pageTableColumnDefs =
      List<DynamicColumnDef>.from(DynamicListFieldsParser.pageModuleFallback());

  String _pageSearchHintForField(String field) {
    switch (field) {
      case 'label':
        return '按标识搜索';
      case 'type':
        return '按类型搜索（如 support、policy、page）';
      case 'title':
      default:
        return '按标题搜索';
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadSettings();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPageTableFields();
    });
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _gridMode = prefs.getBool('page_grid_mode') ?? true;
    });
  }

  Future<void> _saveGridMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('page_grid_mode', _gridMode);
  }

  Future<void> _load({bool silent = false}) async {
    setState(() => _tableBusy = true);
    try {
      final rows = await context.read<RealModuleRepository>().list(
            'page-module',
            keyword: _keywordController.text.trim(),
            searchField: _pageSearchField,
          );
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _listPage = 1;
        _selectedIds.removeWhere(
          (int id) => !_rows.any((r) => r['id'] == id),
        );
      });
    } finally {
      if (mounted) setState(() => _tableBusy = false);
    }
  }

  Future<void> _openPageEditor({int? id}) async {
    final bool? changed = await context.push<bool>(
      id == null
          ? '/site-content/page-module/create'
          : '/site-content/page-module/$id/edit',
    );
    if (changed == true && mounted) {
      await _load(silent: true);
    }
  }

  Future<void> _deletePage(int id) async {
    try {
      await context.read<RealModuleRepository>().delete('page-module', id);
      _selectedIds.remove(id);
      await _load(silent: true);
    } on ApiException catch (_) {}
  }

  Future<void> _batchDeleteSelected() async {
    if (_selectedIds.isEmpty) return;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('批量删除'),
        content: Text('确定删除选中的 ${_selectedIds.length} 条页面？'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('删除')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<ServerApi>().content.batchDeleteSitePage(
            _selectedIds.toList(),
          );
      if (!mounted) return;
      setState(() => _selectedIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {}
  }

  Future<void> _clearAllPages() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空所有数据'),
        content: const Text('将删除全部页面记录，操作不可恢复。是否继续？'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认清空'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<ServerApi>().content.deleteAllSitePage();
      if (!mounted) return;
      setState(() => _selectedIds.clear());
      await _load(silent: true);
    } on ApiException catch (_) {}
  }

  DateTime _parseRowTime(Map<String, dynamic> row) {
    final raw = '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'.trim();
    if (raw.isEmpty) return DateTime.fromMillisecondsSinceEpoch(0);
    return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _formatTime(Map<String, dynamic> row) {
    final raw = '${row['updated_at'] ?? row['updatedAt'] ?? row['created_at'] ?? ''}'.trim();
    if (raw.isEmpty) {
      return '-';
    }
    final String formatted =
        DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(raw);
    return formatted == '—' ? '-' : formatted;
  }

  String _typeLabel(String? typeValue) {
    final String raw = '${typeValue ?? ''}'.trim();
    if (raw.isEmpty) {
      return '-';
    }
    final String canon = _normalizeSitePageModuleType(raw);
    for (final t in _pageTypes) {
      if (t.value == canon) {
        return t.label;
      }
    }
    return raw;
  }

  Future<void> _refreshPageTableFields() async {
    try {
      final dynamic raw =
          await context.read<ServerApi>().content.getSitePageListFields();
      final List<DynamicColumnDef> parsed = DynamicListFieldsParser.parse(raw);
      if (!mounted || parsed.isEmpty) {
        return;
      }
      setState(() {
        _pageTableColumnDefs = parsed
            .map(
              (DynamicColumnDef c) => DynamicColumnDef(
                key: c.key,
                label: _pageModuleColumnLabelZh(c.key, c.label),
                autoWidth: c.autoWidth,
              ),
            )
            .toList();
      });
    } catch (_) {
      // 保持 [pageModuleFallback]
    }
  }

  String _pageModuleColumnLabelZh(String key, String serverLabel) {
    final String k = key.trim().toLowerCase();
    const Map<String, String> zh = <String, String>{
      'id': 'ID',
      'title': '标题',
      'label': '标识',
      'type': '类型',
      'content': '内容',
      'thumbnail_path': '缩略图',
      'thumbnailpath': '缩略图',
      'updated_at': '更新时间',
      'updatedat': '更新时间',
      'created_at': '创建时间',
      'createdat': '创建时间',
    };
    return zh[k] ?? serverLabel;
  }

  String _pageListCellText(Map<String, dynamic> row, String columnKey) {
    switch (columnKey) {
      case 'type':
        return _typeLabel('${row['type'] ?? ''}');
      case 'thumbnail_path':
      case 'thumbnailPath':
        return '';
      case 'updated_at':
      case 'updatedAt':
        return _formatTime(row);
      case 'created_at':
      case 'createdAt':
        return DynamicSchemaTableCell.formatDynamicSchemaDateTimeCell(
          row['created_at'] ?? row['createdAt'],
        );
      default:
        return '${row[columnKey] ?? ''}'.trim();
    }
  }

  bool _everyVisibleSelected(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return false;
    for (final r in rows) {
      if (!_selectedIds.contains(r['id'] as int)) return false;
    }
    return true;
  }

  bool? _selectAllCheckboxValue(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return false;
    bool any = false, all = true;
    for (final r in rows) {
      if (_selectedIds.contains(r['id'] as int)) { any = true; } else { all = false; }
    }
    if (!any) return false;
    return all ? true : null;
  }

  void _onSelectAllChanged(List<Map<String, dynamic>> rows, bool? next) {
    if (rows.isEmpty) return;
    setState(() {
      if (next == true) {
        for (final r in rows) _selectedIds.add(r['id'] as int);
      } else {
        for (final r in rows) _selectedIds.remove(r['id'] as int);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);

    final visibleRows = List<Map<String, dynamic>>.from(_rows)
      ..sort((a, b) {
        final c = _parseRowTime(a).compareTo(_parseRowTime(b));
        return _sortDesc ? -c : c;
      });

    final totalPages = _contentLibraryClientTotalPages(visibleRows.length, _listPageSize);
    final safePage = _listPage.clamp(1, totalPages);
    final pagedRows = _contentLibraryClientPageSlice(visibleRows, safePage, _listPageSize);

    if (safePage != _listPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _listPage = safePage);
      });
    }

    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white, canvasColor: Colors.white, cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(style: _linkRouterWorkbenchPrimaryFilledStyle()),
      ),
      child: AdminPageFrame(
        title: '', titleFontSize: 18, actions: const <Widget>[], showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 顶栏
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null && adminLayout.secondaryMenuCollapsed)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24, height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter, end: Alignment.bottomCenter,
                              colors: <Color>[Color(0xFF8684F6), Color(0xFF7485F5), Color(0xFF5269F3)],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.chevron_right, size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  const Text('页面模块', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF334155))),
                  const Spacer(),
                  workbenchHeaderRefreshButton(
                    context,
                    onPressed: () => _load(),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _kPagePrimary, foregroundColor: Colors.white,
                        minimumSize: const Size(0, AppConstants.workbenchFilledButtonHeight),
                        maximumSize: Size(double.infinity, AppConstants.workbenchFilledButtonHeight),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _openPageEditor(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('新增页面'),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero, borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // 工具栏
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          WorkbenchKeywordFilterRow(
                            controller: _keywordController,
                            hintText: _pageSearchHintForField(_pageSearchField),
                            searchFields: const <WorkbenchSearchField>[
                              WorkbenchSearchField(key: 'title', label: '标题'),
                              WorkbenchSearchField(key: 'label', label: '标识'),
                              WorkbenchSearchField(key: 'type', label: '类型'),
                            ],
                            selectedField: _pageSearchField,
                            onFieldChanged: (String? value) {
                              if (value == null) {
                                return;
                              }
                              setState(() => _pageSearchField = value);
                            },
                            fieldWidth: kWorkbenchKeywordFieldWidth,
                            fieldHeight: kWorkbenchSearchFieldHeight,
                            onQuery: () {
                              setState(() => _listPage = 1);
                              _load();
                            },
                            inlineQuery: true,
                          ),
                          const SizedBox(width: kWorkbenchToolbarIconSpacing),
                          WorkbenchSortOrderMenuButton(
                            sortDesc: _sortDesc,
                            tooltip: '排序（更新时间）',
                            iconOutlineColor: _kPagePrimary,
                            onOrderSelected: (String v) {
                              final desc = v == 'DESC';
                              if (desc == _sortDesc) return;
                              setState(() { _sortDesc = desc; _listPage = 1; });
                            },
                          ),
                          const Spacer(),
                          Tooltip(
                            message: _gridMode ? '切换为列表' : '切换为卡片',
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(
                                onTap: () => setState(() { _gridMode = !_gridMode; _listPage = 1; _saveGridMode(); }),
                                borderRadius: BorderRadius.circular(4),
                                child: WorkbenchToolbarIconShell(
                                  outlineColor: _kPagePrimary,
                                  child: Icon(_gridMode ? Icons.view_list_outlined : Icons.grid_view_outlined, size: 18, color: _kPagePrimary),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    // 内容区
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(
                          top: AppConstants.workbenchDividerToBodySpacing,
                          bottom: 12,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            _gridMode
                                ? (visibleRows.isEmpty
                                    ? const Center(child: Text('暂无页面', style: TextStyle(color: Color(0xFF64748B))))
                                    : GridView.builder(
                                        gridDelegate:
                                            const SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent: 220,
                                          crossAxisSpacing: 14,
                                          mainAxisSpacing: 14,
                                          mainAxisExtent: 168,
                                          childAspectRatio: 1,
                                        ),
                                        itemCount: pagedRows.length,
                                        itemBuilder: (context, index) {
                                          final row = pagedRows[index];
                                          final id = row['id'] as int;
                                          return SizedBox.expand(
                                            child: _PageModuleCard(
                                              row: row,
                                              selected: _selectedIds.contains(id),
                                              typeLabel: _typeLabel('${row['type'] ?? ''}'),
                                              timeLabel: _formatTime(row),
                                              onSelectionChanged: (v) {
                                                setState(() => v == true ? _selectedIds.add(id) : _selectedIds.remove(id));
                                              },
                                              onEdit: () => _openPageEditor(id: id),
                                              onDelete: () => _deletePage(id),
                                            ),
                                          );
                                        },
                                      ))
                                : _buildPageModuleTable(pagedRows),
                            if (_tableBusy) WorkbenchListTableBusyOverlay(progressColor: _kPagePrimary),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    // 底栏
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          workbenchListCheckboxRail(
                            context,
                            height: AppConstants.workbenchFilledButtonHeight,
                            activeFillColor: _kPagePrimary,
                            checkbox: Checkbox(
                              tristate: true,
                              value: _selectAllCheckboxValue(pagedRows),
                              onChanged: pagedRows.isEmpty ? null : (v) => _onSelectAllChanged(pagedRows, v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: OutlinedButton.icon(
                              style: _kTextLibraryBatchOutlinedStyle(_kPagePrimary),
                              onPressed: _selectedIds.isEmpty ? null : _batchDeleteSelected,
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text('批量删除'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: OutlinedButton.icon(
                              style: _kTextLibraryBatchOutlinedStyle(_kPagePrimary),
                              onPressed: visibleRows.isEmpty ? null : _clearAllPages,
                              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                              label: const Text('清空所有数据'),
                            ),
                          ),
                          const Spacer(),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: _LinkRouterPagerBar(
                              page: safePage, pageSize: _listPageSize, total: visibleRows.length, totalPages: totalPages,
                              onPrev: safePage <= 1 ? null : () => setState(() => _listPage = safePage - 1),
                              onNext: safePage >= totalPages ? null : () => setState(() => _listPage = safePage + 1),
                              onPageSizeChanged: (v) { setState(() { _listPageSize = v; _listPage = 1; }); },
                              onPageJump: (v) {
                                final target = v.clamp(1, totalPages);
                                if (target == safePage) return;
                                setState(() => _listPage = target);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageModuleTable(List<Map<String, dynamic>> pageRows) {
    final List<DynamicColumnDef> cols =
        List<DynamicColumnDef>.from(_pageTableColumnDefs);
    return LayoutBuilder(
      builder: (context, constraints) => ScrollConfiguration(
        behavior: _desktopDragScrollBehavior,
        child: Stack(
          children: <Widget>[
            Scrollbar(
              thumbVisibility: true,
              child: SingleChildScrollView(
                scrollDirection: Axis.vertical,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      headingRowHeight: LinkRouterTableStyle.headerHeight,
                      headingRowColor: WidgetStateProperty.all(
                        LinkRouterTableStyle.headingRowColor,
                      ),
                      headingTextStyle: LinkRouterTableStyle.headingTextStyle,
                      dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
                      dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
                      horizontalMargin: LinkRouterTableStyle.horizontalMargin,
                      checkboxHorizontalMargin:
                          LinkRouterTableStyle.checkboxHorizontalMargin,
                      columnSpacing: LinkRouterTableStyle.columnSpacing,
                      dividerThickness:
                          LinkRouterTableStyle.rowDividerThickness,
                      border: null,
                      columns: <DataColumn>[
                        DataColumn(
                          label: workbenchListCheckboxRail(
                            context,
                            height: LinkRouterTableStyle.headerHeight,
                            activeFillColor: _kPagePrimary,
                            checkbox: Checkbox(
                              tristate: true,
                              value: _selectAllCheckboxValue(pageRows),
                              onChanged: pageRows.isEmpty
                                  ? null
                                  : (v) => _onSelectAllChanged(pageRows, v),
                            ),
                          ),
                        ),
                        ...cols.map(
                          (DynamicColumnDef c) => DataColumn(
                            label: Text(
                              c.label,
                              style: LinkRouterTableStyle.headingTextStyle,
                            ),
                          ),
                        ),
                        DataColumn(
                          label: Text(
                            '操作',
                            style: LinkRouterTableStyle.headingTextStyle,
                          ),
                        ),
                      ],
                      rows: pageRows.map((Map<String, dynamic> row) {
                        final int id = row['id'] as int;
                        return DataRow(
                          cells: <DataCell>[
                            DataCell(
                              workbenchListCheckboxRail(
                                context,
                                height: LinkRouterTableStyle.dataRowHeight,
                                activeFillColor: _kPagePrimary,
                                checkbox: Checkbox(
                                  value: _selectedIds.contains(id),
                                  onChanged: (bool? v) => setState(() {
                                    if (v == true) {
                                      _selectedIds.add(id);
                                    } else {
                                      _selectedIds.remove(id);
                                    }
                                  }),
                                ),
                              ),
                            ),
                            ...cols.map(
                              (DynamicColumnDef c) {
                                final bool isThumb =
                                    c.key == 'thumbnail_path' ||
                                        c.key == 'thumbnailPath';
                                if (isThumb) {
                                  return DataCell(
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: _PageModuleTableThumb(row: row),
                                    ),
                                  );
                                }
                                return DataCell(
                                  WorkbenchTapToCopy.wrapForSchemaColumn(
                                    column: c,
                                    row: row,
                                    child: Text(
                                      _pageListCellText(row, c.key),
                                      style: const TextStyle(fontSize: 13),
                                      maxLines: c.key == 'content' ? 2 : 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                );
                              },
                            ),
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  IconButton(
                                    tooltip: '编辑',
                                    constraints: const BoxConstraints.tightFor(
                                      width: 32,
                                      height: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: Icon(
                                      Icons.edit_outlined,
                                      size: 20,
                                      color: _kPagePrimary,
                                    ),
                                    onPressed: () => _openPageEditor(id: id),
                                  ),
                                  IconButton(
                                    tooltip: '删除',
                                    constraints: const BoxConstraints.tightFor(
                                      width: 32,
                                      height: 32,
                                    ),
                                    padding: EdgeInsets.zero,
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 20,
                                      color: Color(0xFFDC2626),
                                    ),
                                    onPressed: () => _deletePage(id),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
            ),
            if (pageRows.isEmpty)
              Positioned(
                top: LinkRouterTableStyle.headerHeight,
                left: 0,
                right: 0,
                bottom: 0,
                child: const IgnorePointer(
                  child: Center(
                    child: Text(
                      '暂无页面',
                      style: TextStyle(color: Color(0xFF64748B)),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 页面模块列表「缩略图」列：有路径则显示图片，否则占位。
class _PageModuleTableThumb extends StatelessWidget {
  const _PageModuleTableThumb({
    required this.row,
    this.edge = 48,
  });

  final Map<String, dynamic> row;
  final double edge;

  @override
  Widget build(BuildContext context) {
    final String raw =
        '${row['thumbnail_path'] ?? row['thumbnailPath'] ?? ''}'.trim();
    final String url = _buildAssetUrl(raw);
    final double s = edge;
    if (url.isEmpty) {
      return SizedBox(
        width: s,
        height: s,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Icon(
            Icons.web_asset_outlined,
            size: 24,
            color: Color(0xFF94A3B8),
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Image.network(
        url,
        width: s,
        height: s,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => SizedBox(
          width: s,
          height: s,
          child: const ColoredBox(
            color: Color(0xFFF1F5F9),
            child: Icon(
              Icons.broken_image_outlined,
              size: 24,
              color: Color(0xFF94A3B8),
            ),
          ),
        ),
      ),
    );
  }
}

/// 页面模块卡片：与文本库卡片同款上区图标/缩略图 + 底部标题（有缩略图则展示图）。
class _PageModuleCard extends StatelessWidget {
  const _PageModuleCard({
    required this.row,
    required this.selected,
    required this.typeLabel,
    required this.timeLabel,
    required this.onSelectionChanged,
    this.onEdit,
    this.onDelete,
  });

  final Map<String, dynamic> row;
  final bool selected;
  final String typeLabel;
  final String timeLabel;
  final ValueChanged<bool?> onSelectionChanged;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  static const Color _kAccent = Color(0xFF2563EB);
  static const Color _kPreviewBg = Color(0xFFF0F2F5);

  @override
  Widget build(BuildContext context) {
    const double kRadius = 10;
    final String title = '${row['title'] ?? ''}'.trim();
    final String thumbRaw =
        '${row['thumbnail_path'] ?? row['thumbnailPath'] ?? ''}'.trim();
    final String thumbUrl = _buildAssetUrl(thumbRaw);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRadius),
          color: Colors.white,
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: _kWorkbenchLibraryCardShadows,
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox.expand(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Material(
                  color: _kPreviewBg,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      if (thumbUrl.isNotEmpty)
                        Positioned.fill(
                          child: Image.network(
                            thumbUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Center(
                              child: Icon(
                                Icons.web_asset_outlined,
                                size: 40,
                                color: _kAccent.withOpacity(0.9),
                              ),
                            ),
                          ),
                        )
                      else
                        Center(
                          child: Icon(
                            Icons.web_asset_outlined,
                            size: 40,
                            color: _kAccent.withOpacity(0.9),
                          ),
                        ),
                      Positioned(
                        top: 4,
                        left: 4,
                        right: 4,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Checkbox(
                              value: selected,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              fillColor:
                                  WidgetStateProperty.resolveWith<Color?>((
                                Set<WidgetState> states,
                              ) {
                                if (states.contains(WidgetState.selected)) {
                                  return _kAccent;
                                }
                                return Colors.white;
                              }),
                              checkColor: Colors.white,
                              onChanged: onSelectionChanged,
                            ),
                            const Spacer(),
                            PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              tooltip: '更多操作',
                              icon: const Icon(
                                Icons.more_horiz,
                                size: 22,
                                color: Color(0xFF64748B),
                              ),
                              onSelected: (String v) {
                                if (v == 'edit') {
                                  onEdit?.call();
                                } else if (v == 'delete') {
                                  onDelete?.call();
                                }
                              },
                              itemBuilder: (BuildContext ctx) =>
                                  <PopupMenuEntry<String>>[
                                if (onEdit != null)
                                  const PopupMenuItem<String>(
                                    value: 'edit',
                                    child: Row(
                                      children: <Widget>[
                                        Icon(Icons.edit_outlined,
                                            size: 18,
                                            color: Color(0xFF2563EB)),
                                        SizedBox(width: 10),
                                        Text('编辑'),
                                      ],
                                    ),
                                  ),
                                if (onDelete != null)
                                  const PopupMenuItem<String>(
                                    value: 'delete',
                                    child: Row(
                                      children: <Widget>[
                                        Icon(Icons.delete_outline,
                                            size: 18,
                                            color: Color(0xFFDC2626)),
                                        SizedBox(width: 10),
                                        Text('删除',
                                            style: TextStyle(
                                                color: Color(0xFFDC2626))),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: _workbenchLibraryOverlayTagPill(
                          typeLabel,
                          background: const Color(0xFFDCEAFE),
                          foreground: const Color(0xFF1D4ED8),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title.isEmpty ? '未命名页面' : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.start,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          height: 1.2,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      if (timeLabel.isNotEmpty && timeLabel != '-') ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          timeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.2,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 文本库列表/卡片共用的正文抽取（接口可能用 content、text、body 等字段名）。
String _textLibraryRawContent(Map<String, dynamic> row) {
  const List<String> keys = <String>[
    'content',
    'text',
    'body',
    'desc',
    'description',
    'html',
    'summary',
    'preview',
    'value',
    'remark',
    'memo',
    'text_content',
    'message',
  ];
  for (final String k in keys) {
    final dynamic v = row[k];
    if (v == null) {
      continue;
    }
    final String s = '$v'.trim();
    if (s.isNotEmpty) {
      return s;
    }
  }
  return '';
}

/// 文本库 / 模板库卡片缩略图区底部「色块标签」（与模板类型标签同形）。
String _workbenchLibraryRowTagText(Map<String, dynamic> row) {
  return '${row['label'] ?? row['tag'] ?? ''}'.trim();
}

Widget _workbenchLibraryOverlayTagPill(
  String text, {
  required Color background,
  Color foreground = Colors.white,
  bool stretchToParent = false,
}) {
  final Text textWidget = Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: foreground,
      fontSize: 11,
      fontWeight: FontWeight.w600,
    ),
  );
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(3),
    ),
    child: stretchToParent
        ? SizedBox(width: double.infinity, child: textWidget)
        : textWidget,
  );
}

class _TextAssetCard extends StatelessWidget {
  const _TextAssetCard({
    required this.row,
    required this.selected,
    required this.onSelectionChanged,
    this.onEdit,
    this.onDelete,
  });

  /// 文本库卡片标签：浅底深字，比模板类型色块更淡。
  static const Color _kTagPillBg = Color(0xFFDCEAFE);
  static const Color _kTagPillFg = Color(0xFF1D4ED8);

  final Map<String, dynamic> row;
  final bool selected;
  final ValueChanged<bool?> onSelectionChanged;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    const double kRadius = 10;
    const Color accent = Color(0xFF2563EB);
    const Color kPreviewBg = Color(0xFFF0F2F5);
    final String title = '${row['title'] ?? ''}'.trim();
    final String tagText = _workbenchLibraryRowTagText(row);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRadius),
          color: Colors.white,
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: _kWorkbenchLibraryCardShadows,
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox.expand(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: Material(
                  color: kPreviewBg,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      Center(
                        child: Icon(
                          Icons.text_snippet_outlined,
                          size: 40,
                          color: accent.withOpacity(0.9),
                        ),
                      ),
                      Positioned(
                        top: 4,
                        left: 4,
                        right: 4,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Checkbox(
                              value: selected,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              side: const BorderSide(
                                color: Color(0xFFCBD5E1),
                              ),
                              fillColor:
                                  WidgetStateProperty.resolveWith<Color?>((
                                Set<WidgetState> states,
                              ) {
                                if (states.contains(WidgetState.selected)) {
                                  return accent;
                                }
                                return Colors.white;
                              }),
                              checkColor: Colors.white,
                              onChanged: onSelectionChanged,
                            ),
                            const Spacer(),
                            PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              tooltip: '更多操作',
                              icon: const Icon(
                                Icons.more_horiz,
                                size: 22,
                                color: Color(0xFF64748B),
                              ),
                              onSelected: (String v) {
                                if (v == 'edit') {
                                  onEdit?.call();
                                } else if (v == 'delete') {
                                  onDelete?.call();
                                }
                              },
                              itemBuilder: (BuildContext ctx) =>
                                  <PopupMenuEntry<String>>[
                                if (onEdit != null)
                                  const PopupMenuItem<String>(
                                    value: 'edit',
                                    child: Row(
                                      children: <Widget>[
                                        Icon(Icons.edit_outlined,
                                            size: 18,
                                            color: Color(0xFF2563EB)),
                                        SizedBox(width: 10),
                                        Text('编辑'),
                                      ],
                                    ),
                                  ),
                                if (onDelete != null)
                                  const PopupMenuItem<String>(
                                    value: 'delete',
                                    child: Row(
                                      children: <Widget>[
                                        Icon(Icons.delete_outline,
                                            size: 18,
                                            color: Color(0xFFDC2626)),
                                        SizedBox(width: 10),
                                        Text('删除',
                                            style: TextStyle(
                                                color: Color(0xFFDC2626))),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (tagText.isNotEmpty)
                        Positioned(
                          left: 8,
                          bottom: 8,
                          child: _workbenchLibraryOverlayTagPill(
                            tagText,
                            background: _kTagPillBg,
                            foreground: _kTagPillFg,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 15),
                  child: Text(
                    title.isEmpty ? '未命名文本' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      height: 1.2,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TemplatePreviewCard extends StatelessWidget {
  const _TemplatePreviewCard({
    required this.row,
    required this.selected,
    required this.onSelectionChanged,
    this.onEdit,
    this.onDelete,
  });

  final Map<String, dynamic> row;
  final bool selected;
  final ValueChanged<bool?> onSelectionChanged;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  List<PopupMenuEntry<String>> _menuItems() {
    return <PopupMenuEntry<String>>[
      PopupMenuItem<String>(
        value: 'edit',
        child: Row(
          children: <Widget>[
            Icon(Icons.edit_outlined, size: 18, color: Color(0xFF2563EB)),
            SizedBox(width: 10),
            Text('修改'),
          ],
        ),
      ),
      const PopupMenuItem<String>(
        value: 'delete',
        child: Row(
          children: <Widget>[
            Icon(Icons.delete_outline, size: 18, color: Color(0xFFDC2626)),
            SizedBox(width: 10),
            Text(
              '删除',
              style: TextStyle(color: Color(0xFFDC2626)),
            ),
          ],
        ),
      ),
    ];
  }

  void _handleMenuAction(String value) {
    if (value == 'edit') {
      onEdit?.call();
    } else if (value == 'delete') {
      onDelete?.call();
    }
  }

  Future<void> _showContextMenu(
      BuildContext context, Offset globalPosition) async {
    final Size overlaySize = MediaQuery.of(context).size;
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        overlaySize.width - globalPosition.dx,
        overlaySize.height - globalPosition.dy,
      ),
      elevation: 10,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      items: _menuItems(),
    );
    if (selected != null) {
      _handleMenuAction(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    const double kCardRadius = 8;
    const Color kPreviewBg = Color(0xFFF0F2F5);
    final String thumbPath = '${row['thumbnail_path'] ?? ''}'.trim();
    final String thumbUrl = _buildAssetUrl(thumbPath);
    final String title = '${row['title'] ?? ''}'.trim();
    final String typeLabel = _normalizeTemplateTypeLabel('${row['type'] ?? ''}');
    final String tagLabel = _workbenchLibraryRowTagText(row);

    return GestureDetector(
      onSecondaryTapDown: (details) =>
          _showContextMenu(context, details.globalPosition),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kCardRadius),
          color: Colors.white,
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: _kWorkbenchLibraryCardShadows,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // 缩略图区域：无图或加载失败时显示占位图标（与有图时同底）
            Stack(
              children: <Widget>[
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(kCardRadius),
                  ),
                  child: SizedBox(
                    height: 118,
                    width: double.infinity,
                    child: thumbUrl.isNotEmpty
                        ? Image.network(
                            thumbUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => ColoredBox(
                              color: kPreviewBg,
                              child: const Center(
                                child: Icon(
                                  Icons.image_outlined,
                                  size: 40,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          )
                        : ColoredBox(
                            color: kPreviewBg,
                            child: const Center(
                              child: Icon(
                                Icons.image_outlined,
                                size: 40,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                  ),
                ),
                // 类型标签（左下，浅蓝底）+ 标签（右下贴边，宽度随文案）
                if (typeLabel.isNotEmpty || tagLabel.isNotEmpty)
                  Positioned(
                    left: 6,
                    right: 4,
                    bottom: 6,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        if (typeLabel.isNotEmpty)
                          _workbenchLibraryOverlayTagPill(
                            typeLabel,
                            background: const Color(0xFFBFDBFE),
                            foreground: const Color(0xFF1E40AF),
                          )
                        else
                          const SizedBox.shrink(),
                        const Spacer(),
                        if (tagLabel.isNotEmpty)
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: _workbenchLibraryOverlayTagPill(
                                tagLabel,
                                background: const Color(0xFF334155)
                                    .withOpacity(0.88),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                // 勾选框
                Positioned(
                  top: 4,
                  left: 4,
                  child: CheckboxTheme(
                    data: CheckboxThemeData(
                      splashRadius: 0,
                      overlayColor: WidgetStateProperty.all(Colors.transparent),
                      fillColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.selected)) {
                          return const Color(0xFF2563EB);
                        }
                        return Colors.white.withOpacity(0.9);
                      }),
                      checkColor: WidgetStateProperty.all(Colors.white),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    child: Checkbox(
                      value: selected,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      onChanged: onSelectionChanged,
                    ),
                  ),
                ),
                // 三点菜单
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                      ),
                      child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        elevation: 10,
                        color: Colors.white,
                        tooltip: '更多操作',
                        icon: const Icon(
                          Icons.more_horiz,
                          size: 18,
                          color: Colors.white,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                        onSelected: _handleMenuAction,
                        itemBuilder: (context) => _menuItems(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            // 标题独占白底条，与上方灰底预览分离，底边距 15px
            Material(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 15),
                child: Text(
                  title.isEmpty ? '未命名模板' : title,
                  textAlign: TextAlign.start,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    height: 1.2,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilePreviewCard extends StatelessWidget {
  const _FilePreviewCard({
    required this.row,
    required this.extension,
    required this.selected,
    required this.onSelectionChanged,
    this.onRename,
    this.onDelete,
  });

  final Map<String, dynamic> row;
  final String extension;
  final bool selected;
  final ValueChanged<bool?> onSelectionChanged;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    const double kCardRadius = 4;
    final String imagePath = '${row['link'] ?? row['path'] ?? ''}';
    final String imageUrl = _buildAssetUrl(imagePath.trim());
    final bool showCoverImage = _workbenchFileExtensionIsImage(extension) &&
        imageUrl.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(kCardRadius),
        boxShadow: _kWorkbenchLibraryCardShadows,
      ),
      child: SectionCard(
        padding: EdgeInsets.zero,
        borderRadius: kCardRadius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(kCardRadius),
                      child: showCoverImage
                          ? Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                              errorBuilder: (_, __, ___) => ColoredBox(
                                color: const Color(0xFFF0F2F5),
                                child: Center(
                                  child: _workbenchFileListThumbnail(
                                    row: row,
                                    extension: extension,
                                    size: 72,
                                  ),
                                ),
                              ),
                            )
                          : ColoredBox(
                              color: const Color(0xFFF0F2F5),
                              child: Center(
                                child: _workbenchFileListThumbnail(
                                  row: row,
                                  extension: extension,
                                  size: 72,
                                ),
                              ),
                            ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    left: 4,
                    child: CheckboxTheme(
                      data: CheckboxThemeData(
                        splashRadius: 0,
                        overlayColor:
                            WidgetStateProperty.all<Color>(Colors.transparent),
                        fillColor: WidgetStateProperty.resolveWith((states) {
                          if (states.contains(WidgetState.selected)) {
                            return const Color(0xFF2563EB);
                          }
                          return Colors.white.withOpacity(0.9);
                        }),
                        checkColor: WidgetStateProperty.all(Colors.white),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      child: Checkbox(
                        value: selected,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        onChanged: onSelectionChanged,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          hoverColor: Colors.transparent,
                        ),
                        child: PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          tooltip: '更多操作',
                          elevation: 10,
                          color: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                          onSelected: (String value) {
                            if (value == 'rename') {
                              onRename?.call();
                            }
                            if (value == 'delete') {
                              onDelete?.call();
                            }
                          },
                          icon: const Icon(
                            Icons.more_horiz,
                            size: 18,
                            color: Colors.white,
                          ),
                          itemBuilder: (BuildContext context) =>
                              <PopupMenuEntry<String>>[
                            PopupMenuItem<String>(
                              value: 'rename',
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    Icons.drive_file_rename_outline,
                                    size: 18,
                                    color: Color(0xFF2563EB),
                                  ),
                                  const SizedBox(width: 10),
                                  const Text('改名'),
                                ],
                              ),
                            ),
                            const PopupMenuItem<String>(
                              value: 'delete',
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: Color(0xFFDC2626),
                                  ),
                                  SizedBox(width: 10),
                                  Text(
                                    '删除',
                                    style: TextStyle(color: Color(0xFFDC2626)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TokenConfigPage extends StatefulWidget {
  const TokenConfigPage({super.key});

  @override
  State<TokenConfigPage> createState() => _TokenConfigPageState();
}

class _TokenConfigPageState extends State<TokenConfigPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await context.read<RealModuleRepository>().list('tokens');
      if (!mounted) {
        return;
      }
      setState(() => _rows = rows);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _editToken({Map<String, dynamic>? row}) async {
    final titleController =
        TextEditingController(text: '${row?['title'] ?? ''}');
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(row == null ? '新增令牌' : '修改令牌'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              '令牌标题',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: titleController,
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF0F172A),
              ),
              decoration: const InputDecoration(
                hintText: '令牌标题',
                hintStyle: _kConfigFieldHintStyle,
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.primary,
              foregroundColor: Theme.of(dialogContext).colorScheme.onPrimary,
            ),
            onPressed: () async {
              try {
                if (row == null) {
                  await context
                      .read<RealModuleRepository>()
                      .create('tokens', <String, dynamic>{
                    'title': titleController.text.trim(),
                  });
                } else {
                  await context
                      .read<RealModuleRepository>()
                      .update('tokens', row['id'] as int, <String, dynamic>{
                    'title': titleController.text.trim(),
                  });
                }
                if (!mounted) {
                  return;
                }
                Navigator.of(dialogContext).pop();
                await _load();
              } on ApiException catch (error) {
                if (!context.mounted) {
                  return;
                }
                AppNotice.error(context, error.message);
              }
            },
            child: const Text('保存', style: TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteToken(int id) async {
    try {
      await context.read<RealModuleRepository>().delete('tokens', id);
      await _load();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '站群令牌',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _editToken(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('新增令牌'),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            if (!_loading)
                              GridView.builder(
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 360,
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 14,
                                  childAspectRatio: 1.08,
                                ),
                                itemCount: _rows.length,
                                itemBuilder: (BuildContext context, int index) {
                                  final Map<String, dynamic> row = _rows[index];
                                  final String title =
                                      '${row['title'] ?? ''}'.trim();
                                  final String token =
                                      '${row['token'] ?? ''}'.trim();
                                  return Align(
                                    alignment: Alignment.topCenter,
                                    child: Material(
                                      color: Colors.transparent,
                                      child: Container(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        12,
                                        12,
                                        25,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFAFBFC),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: const Color(0xFFD6DEEB),
                                        ),
                                        boxShadow: const <BoxShadow>[
                                          BoxShadow(
                                            color: Color(0x080F172A),
                                            blurRadius: 6,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: <Widget>[
                                          Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Text(
                                                  title.isEmpty
                                                      ? '未命名令牌'
                                                      : title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: '复制',
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints
                                                        .tightFor(
                                                  width: 36,
                                                  height: 36,
                                                ),
                                                onPressed: () async {
                                                  final bool ok =
                                                      await tryCopyPlainText(
                                                    token,
                                                  );
                                                  if (!context.mounted) {
                                                    return;
                                                  }
                                                  if (ok) {
                                                    AppNotice.showAuto(
                                                      context,
                                                      '已复制到剪贴板',
                                                    );
                                                  } else {
                                                    AppNotice.errorRoot(
                                                      '复制失败，请手动复制。Web 在 HTTP 下剪贴板受限，生产环境请使用 HTTPS',
                                                    );
                                                  }
                                                },
                                                icon: const Icon(
                                                  Icons.content_copy_outlined,
                                                  size: 20,
                                                  color: Color(0xFF2563EB),
                                                ),
                                              ),
                                              PopupMenuButton<String>(
                                                padding: EdgeInsets.zero,
                                                tooltip: '更多',
                                                onSelected: (String value) {
                                                  if (value == 'edit') {
                                                    _editToken(row: row);
                                                  } else if (value == 'delete') {
                                                    _deleteToken(
                                                        row['id'] as int);
                                                  }
                                                },
                                                itemBuilder:
                                                    (BuildContext context) =>
                                                        <PopupMenuEntry<String>>[
                                                  PopupMenuItem<String>(
                                                    value: 'edit',
                                                    child: Row(
                                                      children: <Widget>[
                                                        Icon(
                                                          Icons.edit_outlined,
                                                          size: 18,
                                                          color: Color(
                                                            0xFF2563EB,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 10,
                                                        ),
                                                        Text(
                                                          '修改',
                                                          style: TextStyle(
                                                            color: Color(
                                                              0xFF0F172A,
                                                            ),
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  PopupMenuItem<String>(
                                                    value: 'delete',
                                                    child: Row(
                                                      children: <Widget>[
                                                        Icon(
                                                          Icons
                                                              .delete_outline,
                                                          size: 18,
                                                          color: Color(
                                                            0xFFDC2626,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 10,
                                                        ),
                                                        Text(
                                                          '删除',
                                                          style: TextStyle(
                                                            color: Color(
                                                              0xFFDC2626,
                                                            ),
                                                            fontSize: 14,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxHeight: 220,
                                            ),
                                            child: ScrollConfiguration(
                                              behavior:
                                                  _desktopDragScrollBehavior,
                                              child: SingleChildScrollView(
                                                padding: const EdgeInsets.only(
                                                  right: 4,
                                                ),
                                                child: SelectableText(
                                                  token.isEmpty ? '—' : token,
                                                  style: const TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontSize: 14,
                                                    height: 1.45,
                                                    color: Color(0xFF1E293B),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  );
                                },
                              ),
                            if (_loading)
                              const WorkbenchListTableBusyOverlay(
                                progressColor: Color(0xFF5D72ED),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AiConfigWorkspacePage extends StatefulWidget {
  const AiConfigWorkspacePage({super.key});

  @override
  State<AiConfigWorkspacePage> createState() => _AiConfigWorkspacePageState();
}

class _AiConfigWorkspacePageState extends State<AiConfigWorkspacePage> {
  static const String _kModelHint =
      '模型名称，中转模型广场获取，示例：gpt-3.5-turbo';

  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _generateModelController =
      TextEditingController();
  final TextEditingController _titleModelController = TextEditingController();
  final TextEditingController _contentModelController = TextEditingController();
  final TextEditingController _commentModelController = TextEditingController();
  final TextEditingController _descriptionModelController =
      TextEditingController();
  final TextEditingController _generateRoleController = TextEditingController();
  final TextEditingController _titleRoleController = TextEditingController();
  final TextEditingController _contentRoleController = TextEditingController();
  final TextEditingController _commentRoleController = TextEditingController();
  final TextEditingController _descriptionRoleController =
      TextEditingController();
  final TextEditingController _concurrentController = TextEditingController();

  static const int _titleModeText = 1;
  static const int _titleModeAi = 2;

  int _titleModeChoice = _titleModeAi;
  final Set<String> _titleTextLabels = <String>{};
  List<Map<String, dynamic>> _textLibraryRows = <Map<String, dynamic>>[];

  bool _loading = true;
  bool _saving = false;

  List<String> get _distinctTextLabels {
    final Set<String> set = <String>{};
    for (final Map<String, dynamic> r in _textLibraryRows) {
      final String lb = '${r['label'] ?? ''}'.trim();
      if (lb.isNotEmpty) {
        set.add(lb);
      }
    }
    final List<String> out = set.toList();
    out.sort();
    return out;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _urlController,
      _keyController,
      _generateModelController,
      _titleModelController,
      _contentModelController,
      _commentModelController,
      _descriptionModelController,
      _generateRoleController,
      _titleRoleController,
      _contentRoleController,
      _commentRoleController,
      _descriptionRoleController,
      _concurrentController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      List<Map<String, dynamic>> textRows = <Map<String, dynamic>>[];
      try {
        textRows =
            await context.read<RealModuleRepository>().list('text-library');
      } catch (_) {}
      final List<Map<String, dynamic>> rows =
          await context.read<RealModuleRepository>().list('ai-config');
      final Map<String, dynamic> row =
          rows.isNotEmpty ? rows.first : <String, dynamic>{};
      if (!mounted) {
        return;
      }
      _textLibraryRows = textRows;
      _urlController.text = '${row['url'] ?? ''}';
      _keyController.text = '${row['key'] ?? ''}';
      _generateModelController.text = '${row['generate_model'] ?? ''}';
      _titleModelController.text = '${row['title_model'] ?? ''}';
      _contentModelController.text = '${row['content_model'] ?? ''}';
      _commentModelController.text = '${row['comment_model'] ?? ''}';
      _descriptionModelController.text = '${row['description_model'] ?? ''}';
      _generateRoleController.text =
          '${row['generate_role'] ?? row['prompt'] ?? ''}';
      _titleRoleController.text = '${row['title_role'] ?? ''}';
      _contentRoleController.text = '${row['content_role'] ?? ''}';
      _commentRoleController.text = '${row['comment_role'] ?? ''}';
      _descriptionRoleController.text = '${row['description_role'] ?? ''}';
      _concurrentController.text = '${row['concurrent'] ?? ''}';
      final int tm = row['title_mode'] is int
          ? row['title_mode'] as int
          : int.tryParse('${row['title_mode'] ?? _titleModeAi}') ??
              _titleModeAi;
      _titleModeChoice =
          tm == _titleModeText ? _titleModeText : _titleModeAi;
      _titleTextLabels.clear();
      final dynamic labelsRaw = row['title_text_labels'] ??
          row['text_labels'] ??
          row['title_labels'];
      if (labelsRaw is List<dynamic>) {
        for (final dynamic e in labelsRaw) {
          final String s = '$e'.trim();
          if (s.isNotEmpty) {
            _titleTextLabels.add(s);
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<ServerApi>().settings.updateAiConfig(<String, dynamic>{
        'url': _urlController.text.trim(),
        'key': _keyController.text.trim(),
        'generate_model': _generateModelController.text.trim(),
        'title_model': _titleModelController.text.trim(),
        'content_model': _contentModelController.text.trim(),
        'comment_model': _commentModelController.text.trim(),
        'description_model': _descriptionModelController.text.trim(),
        'generate_role': _generateRoleController.text.trim(),
        'title_role': _titleRoleController.text.trim(),
        'content_role': _contentRoleController.text.trim(),
        'comment_role': _commentRoleController.text.trim(),
        'description_role': _descriptionRoleController.text.trim(),
        'concurrent': int.tryParse(_concurrentController.text.trim()) ?? 0,
        'title_mode': _titleModeChoice,
        'title_text_labels': _titleTextLabels.toList(),
      });
      if (!mounted) {
        return;
      }
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Widget _buildAiDisclaimer() {
    const String url = 'https://api.aigcbest.top/';
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 0,
      runSpacing: 4,
      children: <Widget>[
        const Text('当前只适配钱多多（'),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => openUrlInNewTab(url),
            child: const Text(
              url,
              style: TextStyle(
                color: Color(0xFF2563EB),
                decoration: TextDecoration.underline,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const Text(
          '）中转平台，相关配置对应中转平台的参数设置，其它中转平台未测试。',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final List<String> labelOpts = _distinctTextLabels;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          ignoring: _loading,
          child: _loading
              ? const ColoredBox(
                  color: Colors.white,
                  child: SizedBox.expand(),
                )
              : _TwoPaneFormPage(
                  title: 'AI 提示词 / AI 接口',
                  belowTitleBar: _buildAiDisclaimer(),
                  actions: <Widget>[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 0),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _saving ? null : _save,
                      icon: Icon(Icons.save_outlined, color: cs.onPrimary),
                      label: Text(
                        _saving ? '保存中...' : '保存配置',
                        style: TextStyle(color: cs.onPrimary, fontSize: 14),
                      ),
                    ),
                  ],
                  left: SectionCard(
                    child: ListView(
                      children: <Widget>[
                        const SectionTitle(title: 'AI 服务配置'),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _urlController,
                          labelText: 'AI 中转接口',
                          hint:
                              'API 请求链接，示例：https://api2.aigcbest.top/v1/chat/completions',
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _keyController,
                          labelText: '请求密钥',
                          hint: '请求所需密钥',
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _generateModelController,
                          labelText: '段落生成模型名称',
                          hint: _kModelHint,
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _titleModelController,
                          labelText: '标题生成模型名称',
                          hint: _kModelHint,
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _contentModelController,
                          labelText: '内容模型',
                          hint: _kModelHint,
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _commentModelController,
                          labelText: '评论模型',
                          hint: _kModelHint,
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _descriptionModelController,
                          labelText: '描述模型',
                          hint: _kModelHint,
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _concurrentController,
                          labelText: '生成页面并发量',
                          hint: '控制生成页面信息的任务并发量，由中转平台接口限制。',
                        ),
                        const SizedBox(height: 16),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '标题模式',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<int>(
                          value: _titleModeChoice == _titleModeText
                              ? _titleModeText
                              : _titleModeAi,
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          items: const <DropdownMenuItem<int>>[
                            DropdownMenuItem<int>(
                              value: _titleModeAi,
                              child: Text('AI 生成'),
                            ),
                            DropdownMenuItem<int>(
                              value: _titleModeText,
                              child: Text('文本调用'),
                            ),
                          ],
                          onChanged: (int? v) {
                            if (v == null) {
                              return;
                            }
                            setState(() => _titleModeChoice = v);
                          },
                        ),
                        if (_titleModeChoice == _titleModeText) ...<Widget>[
                          const SizedBox(height: 14),
                          const Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '文本标签（多选，来自文本库）',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (labelOpts.isEmpty)
                            const Text(
                              '文本库中暂无带标签的条目，请先在文本库为文本填写标签。',
                              style: TextStyle(
                                fontSize: 13,
                                color: Color(0xFF94A3B8),
                              ),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: labelOpts.map((String lb) {
                                final bool sel = _titleTextLabels.contains(lb);
                                return FilterChip(
                                  label: Text(lb),
                                  selected: sel,
                                  onSelected: (_) {
                                    setState(() {
                                      if (sel) {
                                        _titleTextLabels.remove(lb);
                                      } else {
                                        _titleTextLabels.add(lb);
                                      }
                                    });
                                  },
                                  selectedColor:
                                      const Color(0xFF2563EB).withAlpha(40),
                                  checkmarkColor: const Color(0xFF2563EB),
                                );
                              }).toList(),
                            ),
                        ],
                      ],
                    ),
                  ),
                  right: SectionCard(
                    child: DefaultTabController(
                      length: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const SectionTitle(title: '提示词编辑器'),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TabBar(
                              isScrollable: true,
                              padding: EdgeInsets.zero,
                              // 左右对称，避免此前 left:0/right:16 导致文字在选中底衬内偏左。
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              tabAlignment: TabAlignment.start,
                              indicatorSize: TabBarIndicatorSize.tab,
                              labelColor: const Color(0xFF2563EB),
                              unselectedLabelColor: const Color(0xFF64748B),
                              indicatorColor: const Color(0xFF2563EB),
                              labelStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              unselectedLabelStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                              tabs: const <Tab>[
                                Tab(text: '段落生成'),
                                Tab(text: '标题'),
                                Tab(text: '内容'),
                                Tab(text: '评论'),
                                Tab(text: '描述'),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: TabBarView(
                              children: <Widget>[
                                CodeEditor(
                                  controller: _generateRoleController,
                                  minLines: 16,
                                ),
                                CodeEditor(
                                  controller: _titleRoleController,
                                  minLines: 16,
                                ),
                                CodeEditor(
                                  controller: _contentRoleController,
                                  minLines: 16,
                                ),
                                CodeEditor(
                                  controller: _commentRoleController,
                                  minLines: 16,
                                ),
                                CodeEditor(
                                  controller: _descriptionRoleController,
                                  minLines: 16,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
        if (_loading) const WorkbenchListTableBusyOverlay(),
      ],
    );
  }
}

class CloudflareConfigPage extends StatefulWidget {
  const CloudflareConfigPage({super.key});

  @override
  State<CloudflareConfigPage> createState() => _CloudflareConfigPageState();
}

class _CloudflareConfigPageState extends State<CloudflareConfigPage> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows =
          await context.read<RealModuleRepository>().list('cloudflare');
      final row = rows.isNotEmpty ? rows.first : <String, dynamic>{};
      _emailController.text = '${row['email'] ?? ''}';
      _apiKeyController.text = '${row['api_key'] ?? ''}';
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context
          .read<ServerApi>()
          .settings
          .updateCloudflareConfig(<String, dynamic>{
        'account': _emailController.text.trim(),
        'api_key': _apiKeyController.text.trim(),
      });
      if (!mounted) {
        return;
      }
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          ignoring: _loading,
          child: _loading
              ? const ColoredBox(
                  color: Colors.white,
                  child: SizedBox.expand(),
                )
              : _TwoPaneFormPage(
                  title: 'Cloudflare',
                  actions: <Widget>[
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(_saving ? '保存中...' : '保存配置'),
                    ),
                  ],
                  left: SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const Text('账号邮箱'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _emailController,
                          style: const TextStyle(
                              fontSize: 14, color: Color(0xFF0F172A)),
                          decoration: const InputDecoration(
                            hintText: '账号邮箱',
                            hintStyle: _kConfigFieldHintStyle,
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text('Global API Key'),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _apiKeyController,
                          style: const TextStyle(
                              fontSize: 14, color: Color(0xFF0F172A)),
                          decoration: const InputDecoration(
                            hintText: 'Global API Key',
                            hintStyle: _kConfigFieldHintStyle,
                            isDense: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                  right: const SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SectionTitle(title: '使用说明'),
                        SizedBox(height: 12),
                        Text(
                          '配置插件-域名管理所需的 Cloudflare 账号和全局密钥。访问：Cloudflare 右上角用户 → 配置文件 → API 令牌。',
                          style:
                              TextStyle(color: Color(0xFF475569), height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        if (_loading) const WorkbenchListTableBusyOverlay(),
      ],
    );
  }
}

class MetaDataApiConfigPage extends StatefulWidget {
  const MetaDataApiConfigPage({super.key});

  @override
  State<MetaDataApiConfigPage> createState() => _MetaDataApiConfigPageState();
}

class _MetaDataApiConfigPageState extends State<MetaDataApiConfigPage> {
  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _keyController = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _pickConfigRow(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final dynamic data = raw['data'];
      if (data is Map<String, dynamic>) {
        return Map<String, dynamic>.from(data);
      }
      return raw;
    }
    return <String, dynamic>{};
  }

  Future<void> _load() async {
    try {
      final raw =
          await context.read<ServerApi>().settings.getMetaDataApiConfig();
      final row = _pickConfigRow(raw);
      _urlController.text = '${row['url'] ?? ''}';
      _keyController.text = '${row['key'] ?? ''}';
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context
          .read<ServerApi>()
          .settings
          .updateMetaDataApiConfig(<String, dynamic>{
        'url': _urlController.text.trim(),
        'key': _keyController.text.trim(),
      });
      if (!mounted) {
        return;
      }
    } on ApiException catch (_) {
      if (!mounted) {
        return;
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          ignoring: _loading,
          child: _loading
              ? const ColoredBox(
                  color: Colors.white,
                  child: SizedBox.expand(),
                )
              : _TwoPaneFormPage(
                  title: '元数据 API 配置',
                  actions: <Widget>[
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(_saving ? '保存中...' : '保存配置'),
                    ),
                  ],
                  left: SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const SectionTitle(title: '配置参数'),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _urlController,
                          labelText: 'API URL',
                          hint: '用于对接外部系统的元数据接口地址。',
                        ),
                        const SizedBox(height: 12),
                        _HintedTextField(
                          controller: _keyController,
                          labelText: 'API Key',
                          hint: '外部系统授权密钥。',
                        ),
                      ],
                    ),
                  ),
                  right: const SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SectionTitle(title: '说明'),
                        SizedBox(height: 12),
                        Text(
                          '该配置用于链接其它电商系统、SaaS 系统平台的数据，完成页面信息的元数据生成。',
                          style:
                              TextStyle(color: Color(0xFF475569), height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        if (_loading) const WorkbenchListTableBusyOverlay(),
      ],
    );
  }
}

/// 域名列表底部分页（与链接路由列表同款：共 x 条、每页条数、翻页、前往）。
class _DomainListPagerBar extends StatelessWidget {
  const _DomainListPagerBar({
    required this.page,
    required this.pageSize,
    required this.total,
    required this.totalPages,
    required this.onPrev,
    required this.onNext,
    required this.onPageSizeChanged,
    required this.onPageJump,
  });

  final int page;
  final int pageSize;
  final int total;
  final int totalPages;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final ValueChanged<int> onPageSizeChanged;
  final ValueChanged<int> onPageJump;

  static const Color _kPrimary = Color(0xFF2563EB);

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(
          '共 $total 条',
          style: const TextStyle(color: Color(0xFF6B7280), fontSize: 13),
        ),
        DropdownButton<int>(
          value: pageSize,
          style: const TextStyle(fontSize: 13, color: Color(0xFF374151)),
          items: const <DropdownMenuItem<int>>[
            DropdownMenuItem<int>(value: 10, child: Text('10条/页')),
            DropdownMenuItem<int>(value: 20, child: Text('20条/页')),
            DropdownMenuItem<int>(value: 50, child: Text('50条/页')),
            DropdownMenuItem<int>(value: 100, child: Text('100条/页')),
          ],
          onChanged: (int? v) {
            if (v != null) {
              onPageSizeChanged(v);
            }
          },
        ),
        IconButton(
          tooltip: '上一页',
          onPressed: onPrev,
          icon: const Icon(Icons.chevron_left, size: 18),
        ),
        Text(
          '$page',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _kPrimary,
          ),
        ),
        IconButton(
          tooltip: '下一页',
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right, size: 18),
        ),
        SizedBox(
          height: 32,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              const Text(
                '前往',
                style: TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 13,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 48,
                height: 32,
                child: TextField(
                  textAlign: TextAlign.center,
                  textAlignVertical: TextAlignVertical.center,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 0,
                      vertical: 7,
                    ),
                    hintText: '$page',
                  ),
                  keyboardType: TextInputType.number,
                  onSubmitted: (String value) {
                    final int? v = int.tryParse(value.trim());
                    if (v != null) {
                      onPageJump(v);
                    }
                  },
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                '页',
                style: TextStyle(
                  color: Color(0xFF6B7280),
                  fontSize: 13,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 批量 [createDomain] 已由 [ApiClient] 抑制逐条顶栏报错，此处整批只弹一条。
void _domainBatchCreateErrorNoticeOnce(List<String> batchResults) {
  final List<String> failures =
      batchResults.where((String s) => s.startsWith('✗')).toList();
  if (failures.isEmpty) {
    return;
  }
  final bool internal = failures.any((String s) {
    final String low = s.toLowerCase();
    return low.contains('系统内部') ||
        low.contains('内部服务器') ||
        low.contains('服务器错误') ||
        low.contains('internal server') ||
        low.contains('(500') ||
        low.contains('500）');
  });
  final String message = internal
      ? '提示新增域名报错：内部服务器错误'
      : () {
          final String first = failures.first;
          final int i = first.indexOf('：');
          if (i >= 0 && i + 1 < first.length) {
            return first.substring(i + 1).trim();
          }
          return first.trim();
        }();
  final String trimmed = message.trim();
  AppNotice.errorRoot(trimmed.isEmpty ? '新增域名失败' : trimmed);
}

class DomainManagementPage extends StatefulWidget {
  const DomainManagementPage({super.key});

  @override
  State<DomainManagementPage> createState() => _DomainManagementPageState();
}

class _DomainManagementPageState extends State<DomainManagementPage> {
  static const Color _kDomainPrimary = Color(0xFF2563EB);

  final Set<String> _selectedZoneIds = <String>{};
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  int _page = 1;
  int _pageSize = 10;
  int _total = 0;
  bool _loading = true;

  /// 列表区静默刷新（不整页替换为加载圈，表头结构保持稳定）
  bool _tableBusy = false;
  bool _submitting = false;

  final GlobalKey<ScaffoldState> _domainScaffoldKey = GlobalKey<ScaffoldState>();

  void _onDomainBatchStore() {
    if (mounted) {
      setState(() {});
    }
  }

  void _reopenAddDomainDrawerIfNeeded() {
    if (!mounted) {
      return;
    }
    if (DomainBatchAddStore.instance.shouldAutoOpenDrawer) {
      _domainScaffoldKey.currentState?.openEndDrawer();
    }
  }

  @override
  void initState() {
    super.initState();
    DomainBatchAddStore.instance.addListener(_onDomainBatchStore);
    _load(fullScreenSpinner: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reopenAddDomainDrawerIfNeeded();
    });
  }

  @override
  void dispose() {
    DomainBatchAddStore.instance.removeListener(_onDomainBatchStore);
    super.dispose();
  }

  Future<void> _load({bool fullScreenSpinner = false}) async {
    if (fullScreenSpinner) {
      setState(() => _loading = true);
    } else {
      setState(() => _tableBusy = true);
    }
    try {
      final raw = await context.read<ServerApi>().dns.listDomain(
            page: _page,
            size: _pageSize,
          );
      final rows = _extractRowsFromAny(raw);
      final int total = raw is Map<String, dynamic>
          ? int.tryParse(
                  '${raw['total'] ?? raw['count'] ?? raw['pagination_total'] ?? rows.length}') ??
              rows.length
          : rows.length;
      if (!mounted) {
        return;
      }
      setState(() {
        _rows = rows;
        _total = total;
        final Set<String> currentIds =
            rows.map(_zoneIdOf).where((String id) => id.isNotEmpty).toSet();
        _selectedZoneIds.removeWhere((String id) => !currentIds.contains(id));
      });
    } finally {
      if (mounted) {
        setState(() {
          if (fullScreenSpinner) {
            _loading = false;
          } else {
            _tableBusy = false;
          }
        });
      }
    }
  }

  /// 仅解析，不在此创建域名。
  Future<void> _openBatchResolveDialog() async {
    if (_selectedZoneIds.isEmpty) {
      return;
    }
    final ServerApi api = context.read<ServerApi>();
    final TextEditingController ipCtrl = TextEditingController();
    bool proxied = true;
    bool busy = false;
    try {
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) {
          return StatefulBuilder(
            builder:
                (BuildContext ctx, void Function(void Function()) setLocal) {
              return AlertDialog(
                backgroundColor: Colors.white,
                title: const Text(
                  '批量解析',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF334155),
                  ),
                ),
                content: SizedBox(
                  width: 400,
                  child: busy
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: SizedBox(
                              width: 36,
                              height: 36,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            const Text(
                              '服务器 IP',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF334155),
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: ipCtrl,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF334155),
                              ),
                              decoration: const InputDecoration(
                                hintText: '请输入服务器 IP',
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF94A3B8),
                                ),
                                isDense: true,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                '开启小黄云（CDN 代理）',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF334155),
                                ),
                              ),
                              value: proxied,
                              onChanged: (bool v) =>
                                  setLocal(() => proxied = v),
                            ),
                          ],
                        ),
                ),
                actions: busy
                    ? null
                    : <Widget>[
                        TextButton(
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(),
                          child: const Text(
                            '取消',
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _kDomainPrimary,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            final String serverIp = ipCtrl.text.trim();
                            if (serverIp.isEmpty) {
                              AppNotice.showAuto(ctx, '请填写服务器 IP');
                              return;
                            }
                            setLocal(() => busy = true);
                            try {
                              for (final String zoneId in _selectedZoneIds) {
                                await api.dns.resolveDomain(
                                  id: zoneId,
                                  proxied: proxied,
                                  serverIp: serverIp,
                                );
                              }
                              if (dialogContext.mounted) {
                                Navigator.of(dialogContext).pop();
                              }
                              if (mounted) {
                                await _load();
                              }
                            } on ApiException catch (e) {
                              setLocal(() => busy = false);
                              if (ctx.mounted) {
                                AppNotice.error(ctx, e.message);
                              }
                            }
                          },
                          child: const Text(
                            '提交',
                            style: TextStyle(fontSize: 14),
                          ),
                        ),
                      ],
              );
            },
          );
        },
      );
    } finally {
      ipCtrl.dispose();
    }
  }

  Future<void> _deleteSelected() async {
    if (_selectedZoneIds.isEmpty) {
      return;
    }
    final int n = _selectedZoneIds.length;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('批量删除'),
        content: Text('确定删除选中的 $n 个域名吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _kDomainPrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确定删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    setState(() => _submitting = true);
    try {
      await context
          .read<ServerApi>()
          .dns
          .batchDeleteDomain(_selectedZoneIds.toList());
      _selectedZoneIds.clear();
      await _load();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  String _zoneIdOf(Map<String, dynamic> row) =>
      '${row['zone_id'] ?? row['id'] ?? ''}'.trim();

  List<String> get _visibleZoneIds => _rows
      .map(_zoneIdOf)
      .where((String id) => id.isNotEmpty)
      .toList(growable: false);

  bool get _allVisibleSelected {
    final ids = _visibleZoneIds;
    if (ids.isEmpty) {
      return false;
    }
    return ids.every(_selectedZoneIds.contains);
  }

  bool get _someVisibleZoneSelected {
    for (final String id in _visibleZoneIds) {
      if (_selectedZoneIds.contains(id)) {
        return true;
      }
    }
    return false;
  }

  void _toggleSelectAll(bool? selected) {
    final List<String> ids = _visibleZoneIds;
    setState(() {
      if (selected == true) {
        _selectedZoneIds.addAll(ids);
      } else {
        _selectedZoneIds.removeAll(ids);
      }
    });
  }

  static const TextStyle _kDomainDialogFieldStyle = TextStyle(fontSize: 14);

  void _openAddDomainDrawer() {
    if (_submitting) {
      return;
    }
    DomainBatchAddStore.instance.markUserOpenedAddDrawer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _domainScaffoldKey.currentState?.openEndDrawer();
    });
  }

  Future<void> _runAddDomainBatch() async {
    final DomainBatchAddStore store = DomainBatchAddStore.instance;
    final ServerApi api = context.read<ServerApi>();
    final List<String> lines = store.domainsController.text
        .split(RegExp(r'\r?\n'))
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      AppNotice.showAuto(context, '请至少输入一条域名');
      return;
    }
    final List<String> batchResults = <String>[];
    store.setRunning(true);
    store.setResultLines(<String>[]);
    try {
      for (final String name in lines) {
        try {
          await api.dns.createDomain(name);
          batchResults.add('✓ $name');
        } on ApiException catch (e) {
          batchResults.add('✗ $name：${e.message}');
        }
        store.setResultLines(batchResults);
      }
    } finally {
      store.setRunning(false);
      store.setResultLines(batchResults);
      final bool hadFailure =
          batchResults.any((String s) => s.startsWith('✗'));
      if (mounted) {
        await _load();
        if (hadFailure) {
          _domainBatchCreateErrorNoticeOnce(batchResults);
        }
      } else {
        final int ok =
            batchResults.where((String s) => s.startsWith('✓')).length;
        if (hadFailure) {
          _domainBatchCreateErrorNoticeOnce(batchResults);
        } else {
          AppNotice.successRoot(
            '域名新增已处理完毕：成功 $ok 条。',
          );
        }
      }
    }
  }

  Widget _buildAddDomainEndDrawer() {
    final DomainBatchAddStore batchStore = DomainBatchAddStore.instance;
    return Drawer(
      width: 440,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              child: Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      '新增域名',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip:
                        batchStore.running ? '执行中，请稍候' : '关闭',
                    onPressed: batchStore.running
                        ? null
                        : () {
                            // 先关抽屉再 notify，避免 setState 与抽屉动画交错导致关不掉（尤其 Web）。
                            _domainScaffoldKey.currentState?.closeEndDrawer();
                            batchStore.markUserClosedDrawerWhileIdle();
                          },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text.rich(
                    TextSpan(
                      style: _kDomainDialogFieldStyle.copyWith(
                        color: const Color(0xFFDC2626),
                        fontWeight: FontWeight.w600,
                        height: 1.45,
                      ),
                      children: const <TextSpan>[
                        TextSpan(
                          text:
                              '提示：Cloudflare 账号下通常最多允许约 30–50 条处于 pending 状态的域名，超出上限会导致添加失败。',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '域名（一行一条，仅创建不解析）',
                    style: _kDomainDialogFieldStyle.copyWith(
                      color: const Color(0xFF64748B),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: batchStore.domainsController,
                    readOnly: batchStore.running,
                    style: _kDomainDialogFieldStyle,
                    maxLines: 6,
                    minLines: 4,
                    decoration: InputDecoration(
                      hintText: '一行一条',
                      hintStyle: _kDomainDialogFieldStyle.copyWith(
                        color: const Color(0xFF94A3B8),
                      ),
                      isDense: true,
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _kDomainPrimary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: batchStore.running ? null : _runAddDomainBatch,
                      child: batchStore.running
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('提交'),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    '执行结果',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '可切换页面，程序会执行完毕之后会有通知',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  borderRadius: BorderRadius.zero,
                ),
                child: batchStore.resultLines.isEmpty && !batchStore.running
                    ? const Center(
                        child: Text(
                          '提交后在此显示逐条结果',
                          style: TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 13,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(8),
                        itemCount: batchStore.resultLines.length,
                        itemBuilder: (BuildContext _, int i) {
                          final String line = batchStore.resultLines[i];
                          final bool ok = line.startsWith('✓');
                          return Text(
                            line,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: ok
                                  ? const Color(0xFF059669)
                                  : const Color(0xFFDC2626),
                            ),
                          );
                        },
                      ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Color _domainStatusColor(String status) {
    final String s = status.toLowerCase();
    if (s.contains('active')) {
      return const Color(0xFF059669);
    }
    if (s.contains('pending') || s.contains('verifying')) {
      return const Color(0xFFD97706);
    }
    if (s.contains('error') || s.contains('failed')) {
      return const Color(0xFFDC2626);
    }
    return const Color(0xFF64748B);
  }

  /// 表体主文色（参考任务列表：深灰字，非高亮色）
  static const Color _kDomainTableBodyText = Color(0xFF334155);
  static const Color _kDomainTableSecondaryText = Color(0xFF64748B);

  /// 状态列：色点 + 深灰字（与任务列表图二一致）
  Widget _domainStatusTableCell(String status, Color dotColor) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              height: 1.35,
              color: _kDomainTableBodyText,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  /// 表头与底栏共用的全选框（站群域名管理）。
  Widget _domainSelectAllCheckboxWidget(
    BuildContext context, {
    double? railHeight,
  }) {
    return workbenchListCheckboxRail(
      context,
      height: railHeight,
      activeFillColor: _kDomainPrimary,
      checkbox: Checkbox(
        tristate: true,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        value: _allVisibleSelected
            ? true
            : (_someVisibleZoneSelected ? null : false),
        onChanged: _rows.isEmpty ? null : _toggleSelectAll,
      ),
    );
  }

  Widget _domainTableHeaderSelectAll(BuildContext context) {
    return _domainSelectAllCheckboxWidget(
      context,
      railHeight: LinkRouterTableStyle.headerHeight,
    );
  }

  Widget _buildDomainDataTable() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return Scrollbar(
          thumbVisibility: true,
          child: SingleChildScrollView(
            scrollDirection: Axis.vertical,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all<Color>(
                    LinkRouterTableStyle.headingRowColor,
                  ),
                  headingRowHeight: LinkRouterTableStyle.headerHeight,
                  headingTextStyle: LinkRouterTableStyle.headingTextStyle,
                  dataRowMinHeight: LinkRouterTableStyle.dataRowHeight,
                  dataRowMaxHeight: LinkRouterTableStyle.dataRowHeight,
                  horizontalMargin: LinkRouterTableStyle.horizontalMargin,
                  checkboxHorizontalMargin:
                      LinkRouterTableStyle.checkboxHorizontalMargin,
                  columnSpacing: LinkRouterTableStyle.columnSpacing,
                  dividerThickness: LinkRouterTableStyle.rowDividerThickness,
                  border: null,
                  columns: <DataColumn>[
                    DataColumn(
                      label: _domainTableHeaderSelectAll(context),
                    ),
                    DataColumn(
                      label: Text(
                        '域名',
                        style: LinkRouterTableStyle.headingTextStyle,
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        '状态',
                        style: LinkRouterTableStyle.headingTextStyle,
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        '解析 IP',
                        style: LinkRouterTableStyle.headingTextStyle,
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        'NS',
                        style: LinkRouterTableStyle.headingTextStyle,
                      ),
                    ),
                    DataColumn(
                      label: Text(
                        '操作',
                        style: LinkRouterTableStyle.headingTextStyle,
                      ),
                    ),
                  ],
                  rows: _rows.map((Map<String, dynamic> row) {
                    final String zoneId = _zoneIdOf(row);
                    final String ns1 =
                        '${row['name_server1'] ?? row['name_servers'] ?? ''}'
                            .trim();
                    final String ns2 = '${row['name_server2'] ?? ''}'.trim();
                    final String nsDisplay = <String>[
                      if (ns1.isNotEmpty) ns1,
                      if (ns2.isNotEmpty) ns2,
                    ].join('\n');
                    final String status = '${row['status'] ?? 'unknown'}';
                    final Color statusDotColor = _domainStatusColor(status);
                    final String serverIp = '${row['server_ip'] ?? '-'}';
                    return DataRow(
                      cells: <DataCell>[
                        DataCell(
                          workbenchListCheckboxRail(
                            context,
                            height: LinkRouterTableStyle.dataRowHeight,
                            activeFillColor: _kDomainPrimary,
                            checkbox: Checkbox(
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              value: _selectedZoneIds.contains(zoneId),
                              onChanged: zoneId.isEmpty
                                  ? null
                                  : (bool? value) {
                                      setState(() {
                                        if (value == true) {
                                          _selectedZoneIds.add(zoneId);
                                        } else {
                                          _selectedZoneIds.remove(zoneId);
                                        }
                                      });
                                    },
                            ),
                          ),
                        ),
                        DataCell(
                          WorkbenchTapToCopy.wrapPlainIfCopyable(
                            plain: '${row['name'] ?? ''}'.trim(),
                            child: Text(
                              '${row['name'] ?? ''}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 13,
                                height: 1.35,
                                color: _kDomainTableBodyText,
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          _domainStatusTableCell(status, statusDotColor),
                        ),
                        DataCell(
                          WorkbenchTapToCopy.wrapPlainIfCopyable(
                            plain: serverIp == '-' ? '' : serverIp,
                            child: Text(
                              serverIp,
                              style: const TextStyle(
                                color: _kDomainTableBodyText,
                                fontSize: 13,
                                height: 1.35,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          WorkbenchTapToCopy.wrapPlainIfCopyable(
                            plain: nsDisplay.trim(),
                            child: Text(
                              nsDisplay.isEmpty ? '-' : nsDisplay,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _kDomainTableSecondaryText,
                                fontSize: 13,
                                height: 1.35,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                        DataCell(
                          IconButton(
                            tooltip: '复制 NS',
                            constraints: const BoxConstraints.tightFor(
                                width: 32, height: 32),
                            padding: EdgeInsets.zero,
                            onPressed: () async {
                              final String text = nsDisplay.trim();
                              final bool ok = await tryCopyPlainText(text);
                              if (!context.mounted) {
                                return;
                              }
                              if (ok) {
                                AppNotice.showAuto(
                                  context,
                                  '名称服务器已复制',
                                );
                              } else {
                                AppNotice.errorRoot(
                                  '复制失败，请手动复制。Web 在 HTTP 下剪贴板受限，生产环境请使用 HTTPS',
                                );
                              }
                            },
                            icon: Icon(
                              Icons.content_copy_outlined,
                              size: 18,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    final int totalPages =
        _total <= 0 ? 1 : ((_total + _pageSize - 1) / _pageSize).floor();
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: Scaffold(
        key: _domainScaffoldKey,
        drawerBarrierDismissible: !DomainBatchAddStore.instance.running,
        endDrawerEnableOpenDragGesture: !DomainBatchAddStore.instance.running,
        onEndDrawerChanged: (bool isOpened) {
          if (!isOpened) {
            DomainBatchAddStore.instance.markUserClosedDrawerWhileIdle();
          }
        },
        endDrawer: _buildAddDomainEndDrawer(),
        body: AdminPageFrame(
          title: '',
          titleFontSize: 18,
          actions: const <Widget>[],
          showHeader: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
                child: Row(
                  children: <Widget>[
                    if (adminLayout != null &&
                        adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '域名管理',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const Spacer(),
                  workbenchHeaderRefreshButton(
                    context,
                    onPressed: (_loading || _tableBusy || _submitting)
                        ? null
                        : () => _load(),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppConstants.workbenchFilledButtonHeight,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _submitting ? null : _openAddDomainDrawer,
                      icon: const Icon(Icons.domain_add_outlined, size: 18),
                      label: const Text('新增域名'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  IgnorePointer(
                    ignoring: _loading,
                    child: _loading
                        ? const ColoredBox(
                            color: Colors.white,
                            child: SizedBox.expand(),
                          )
                        : SectionCard(
                            padding: EdgeInsets.zero,
                            borderRadius: 4,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Expanded(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: <Widget>[
                                      Positioned.fill(
                                        child: _rows.isEmpty
                                            ? const Center(
                                                child: Text(
                                                  '暂无域名数据',
                                                  style: TextStyle(
                                                    color: Color(0xFF94A3B8),
                                                    fontSize: 14,
                                                  ),
                                                ),
                                              )
                                            : _buildDomainDataTable(),
                                      ),
                                      if (_tableBusy || _submitting)
                                        Positioned.fill(
                                          child: ColoredBox(
                                            color: const Color(0xA6FFFFFF),
                                            child: Center(
                                              child: SizedBox(
                                                width: 32,
                                                height: 32,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.5,
                                                  color: _kDomainPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const Divider(
                                    height: 1, color: Color(0xFFEFF2F6)),
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(0, 10, 8, 12),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: <Widget>[
                                      Expanded(
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                _domainSelectAllCheckboxWidget(
                                                  context,
                                                  railHeight: AppConstants
                                                      .workbenchFilledButtonHeight,
                                                ),
                                                const SizedBox(width: 10),
                                                SizedBox(
                                                  height: AppConstants
                                                      .workbenchFilledButtonHeight,
                                                  child: OutlinedButton.icon(
                                                    style:
                                                        _kTextLibraryBatchOutlinedStyle(
                                                      _kDomainPrimary,
                                                    ),
                                                    onPressed: _submitting ||
                                                            _selectedZoneIds
                                                                .isEmpty
                                                        ? null
                                                        : _openBatchResolveDialog,
                                                    icon: const Icon(
                                                      Icons.dns_outlined,
                                                      size: 18,
                                                    ),
                                                    label: const Text('批量解析'),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                SizedBox(
                                                  height: AppConstants
                                                      .workbenchFilledButtonHeight,
                                                  child: OutlinedButton.icon(
                                                    style:
                                                        _kTextLibraryBatchOutlinedStyle(
                                                      _kDomainPrimary,
                                                    ),
                                                    onPressed: _submitting ||
                                                            _selectedZoneIds
                                                                .isEmpty
                                                        ? null
                                                        : _deleteSelected,
                                                    icon: const Icon(
                                                      Icons.delete_outline,
                                                      size: 18,
                                                    ),
                                                    label: const Text('批量删除'),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: Align(
                                          alignment: Alignment.centerRight,
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: _DomainListPagerBar(
                                              page: _page,
                                              pageSize: _pageSize,
                                              total: _total,
                                              totalPages: totalPages,
                                              onPrev: _page <= 1
                                                  ? null
                                                  : () {
                                                      setState(
                                                          () => _page -= 1);
                                                      _load();
                                                    },
                                              onNext: _page >= totalPages
                                                  ? null
                                                  : () {
                                                      setState(
                                                          () => _page += 1);
                                                      _load();
                                                    },
                                              onPageSizeChanged: (int v) {
                                                setState(() {
                                                  _pageSize = v;
                                                  _page = 1;
                                                });
                                                _load();
                                              },
                                              onPageJump: (int v) {
                                                final int t =
                                                    v.clamp(1, totalPages);
                                                if (t != _page) {
                                                  setState(() => _page = t);
                                                  _load();
                                                }
                                              },
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                  if (_loading)
                    const WorkbenchListTableBusyOverlay(
                      progressColor: _kDomainPrimary,
                    ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class LinkGeneratorPage extends StatefulWidget {
  const LinkGeneratorPage({super.key});

  @override
  State<LinkGeneratorPage> createState() => _LinkGeneratorPageState();
}

class _LinkGeneratorPageState extends State<LinkGeneratorPage>
    with SingleTickerProviderStateMixin {
  final _GeneratorFormData _subdomain = _GeneratorFormData();
  final _GeneratorFormData _firstPage = _GeneratorFormData();
  final _GeneratorFormData _secondPage = _GeneratorFormData();
  List<String> _templateOptions = <String>[];
  List<_NamedOption> _textOptions = <_NamedOption>[];
  bool _loading = true;
  bool _submitting = false;
  late final TabController _genTabController;

  @override
  void initState() {
    super.initState();
    _genTabController = TabController(length: 3, vsync: this);
    _genTabController.addListener(_onLinkGenTabChanged);
    _loadOptions();
  }

  void _onLinkGenTabChanged() {
    if (_genTabController.indexIsChanging) {
      return;
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _genTabController.removeListener(_onLinkGenTabChanged);
    _genTabController.dispose();
    _subdomain.dispose();
    _firstPage.dispose();
    _secondPage.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    setState(() => _loading = true);
    try {
      final tmplRows =
          await context.read<RealModuleRepository>().list('template-library');
      final textRows =
          await context.read<RealModuleRepository>().list('text-library');
      if (!mounted) {
        return;
      }
      setState(() {
        _templateOptions = tmplRows
            .map((row) => '${row['label'] ?? ''}'.trim())
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList();
        _textOptions = textRows
            .map(
              (row) => _NamedOption(
                id: row['id'] as int? ?? 0,
                title: '${row['title'] ?? row['label'] ?? ''}',
              ),
            )
            .where((item) => item.id > 0 && item.title.trim().isNotEmpty)
            .toList();
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  /// 以当前选中的标签页为「本次唯一生成目标」：该层用表单数据，其余两层提交空对象 `{}`；
  /// 若分类层开启「继承链接」，则一并提交主机层数据；若项目层开启「继承链接」，则一并提交分类层（且分类若也继承则再带上主机层）。
  Map<String, dynamic> _buildPayloadByRule() {
    Map<String, dynamic> emptyLayer() => <String, dynamic>{};
    final int primary = _genTabController.index.clamp(0, 2);
    Map<String, dynamic> host = emptyLayer();
    Map<String, dynamic> klass = emptyLayer();
    Map<String, dynamic> item = emptyLayer();
    switch (primary) {
      case 0:
        host = _subdomain.toGenlinkBlock();
        break;
      case 1:
        klass = _firstPage.toGenlinkBlock();
        if (_firstPage.inheritLinks) {
          host = _subdomain.toGenlinkBlock();
        }
        break;
      case 2:
        item = _secondPage.toGenlinkBlock();
        if (_secondPage.inheritLinks) {
          klass = _firstPage.toGenlinkBlock();
          if (_firstPage.inheritLinks) {
            host = _subdomain.toGenlinkBlock();
          }
        }
        break;
    }
    return <String, dynamic>{
      'generate_host_link': host,
      'generate_class_link': klass,
      'generate_item_link': item,
    };
  }

  bool _linkGenLinksNonEmpty(_GeneratorFormData f) =>
      _generatorLinksPayload(f.linksController.text).isNotEmpty;

  int _linkGenCount(_GeneratorFormData f) =>
      int.tryParse(f.countController.text.trim()) ?? 0;

  /// 提交前校验：继承规则下上层表单必填。
  String? _validateLinkGeneratorSubmit() {
    final int primary = _genTabController.index.clamp(0, 2);
    if (primary == 0) {
      if (!_linkGenLinksNonEmpty(_subdomain)) {
        return '当前为「生成主机层路由」：请填写根域名表。';
      }
      if (_linkGenCount(_subdomain) <= 0) {
        return '当前为「生成主机层路由」：总数须大于 0。';
      }
      return null;
    }
    if (primary == 1) {
      if (_firstPage.inheritLinks) {
        if (!_linkGenLinksNonEmpty(_subdomain)) {
          return '生成分类层已开启「继承链接」时，请到「生成主机层路由」标签填写根域名表（必填）。';
        }
        if (_linkGenCount(_subdomain) <= 0) {
          return '生成分类层已开启「继承链接」时，主机层总数须大于 0（请在「生成主机层路由」标签填写）。';
        }
      } else {
        if (!_linkGenLinksNonEmpty(_firstPage)) {
          return '当前为「生成分类层路由」：请填写上层链接表（主机链接）。';
        }
      }
      if (_linkGenCount(_firstPage) <= 0) {
        return '当前为「生成分类层路由」：分类层总数须大于 0。';
      }
      return null;
    }
    if (_secondPage.inheritLinks) {
      if (_firstPage.inheritLinks) {
        if (!_linkGenLinksNonEmpty(_subdomain)) {
          return '项目层与分类层均开启「继承链接」时，请到「生成主机层路由」标签填写根域名表（必填）。';
        }
        if (_linkGenCount(_subdomain) <= 0) {
          return '项目层与分类层均开启「继承链接」时，主机层总数须大于 0。';
        }
      } else {
        if (!_linkGenLinksNonEmpty(_firstPage)) {
          return '生成项目层已开启「继承链接」时，请到「生成分类层路由」标签填写上层链接表（分类链接，必填）。';
        }
      }
      if (_linkGenCount(_firstPage) <= 0) {
        return '生成项目层已开启「继承链接」时，分类层总数须大于 0。';
      }
    } else {
      if (!_linkGenLinksNonEmpty(_secondPage)) {
        return '当前为「生成项目层路由」：请填写上层链接表（分类链接）。';
      }
    }
    if (_linkGenCount(_secondPage) <= 0) {
      return '当前为「生成项目层路由」：项目层总数须大于 0。';
    }
    return null;
  }

  List<String> _linkGenInheritSubmitNotes() {
    final List<String> notes = <String>[];
    final int p = _genTabController.index.clamp(0, 2);
    if (p == 1 && _firstPage.inheritLinks) {
      notes.add('本次请求已附带主机层参数。');
    }
    if (p == 2 && _secondPage.inheritLinks) {
      notes.add('本次请求已附带分类层参数（若分类层也继承则含主机层）。');
    }
    return notes;
  }

  List<String> _activeRuleTips() {
    final List<String> tips = <String>[];
    final int p = _genTabController.index.clamp(0, 2);
    if (p == 1 && _firstPage.inheritLinks) {
      tips.add('分类层「继承链接」开启时，会附带提交主机层表单（请在「生成主机层路由」中填写根域名等）。');
    }
    if (p == 2 && _secondPage.inheritLinks) {
      tips.add('项目层「继承链接」开启时，会附带提交分类层表单；若分类层也继承链接，还会附带主机层。');
    }
    return tips;
  }

  static Widget _linkGenRuleRichText() {
    const TextStyle base = TextStyle(
      color: Color(0xFF334155),
      height: 1.55,
      fontSize: 14,
    );
    const TextStyle emphasis = TextStyle(
      color: Color(0xFF2563EB),
      fontWeight: FontWeight.w800,
      height: 1.55,
      fontSize: 14,
    );
    return Text.rich(
      TextSpan(
        style: base,
        children: <TextSpan>[
          const TextSpan(text: '按需要生成的路由层级在上方标签切换；各层通过「'),
          TextSpan(text: '本层参与生成', style: emphasis),
          const TextSpan(text: '」决定是否写入该层数据。需要'),
          TextSpan(text: '上一层级链接表', style: emphasis),
          const TextSpan(text: '时，可在'),
          TextSpan(text: '链接路由', style: emphasis),
          const TextSpan(text: '处导出获取。同时生成多个层级时，可通过'),
          TextSpan(text: '继承上一层级已生成的链接', style: emphasis),
          const TextSpan(text: '作为当前层级的链接表。\n'),
          const TextSpan(text: '所有链接与域名只需填写'),
          TextSpan(text: '本体', style: emphasis),
          const TextSpan(text: '：不要 '),
          TextSpan(text: 'http(s)://', style: emphasis),
          const TextSpan(text: ' 前缀；根域名不要 '),
          TextSpan(text: 'www.', style: emphasis),
          const TextSpan(text: ' 前缀；不要末尾 '),
          TextSpan(text: '/', style: emphasis),
          const TextSpan(text: '。\n'),
          const TextSpan(text: '涉及批量操作时，提交后将'),
          TextSpan(text: '在后台生成任务', style: emphasis),
          const TextSpan(text: '，进度与结果请在'),
          TextSpan(text: '任务管理', style: emphasis),
          const TextSpan(text: '模块查看。\n'),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final String? validationError = _validateLinkGeneratorSubmit();
    if (validationError != null) {
      AppNotice.showAuto(context, validationError);
      return;
    }
    setState(() => _submitting = true);
    try {
      await context.read<ServerApi>().plugin.genLink(_buildPayloadByRule());
      if (!mounted) {
        return;
      }
      final List<String> inheritNotes = _linkGenInheritSubmitNotes();
      final String genMsg = inheritNotes.isEmpty
          ? '链接生成任务已提交'
          : '链接生成任务已提交（${inheritNotes.join(' ')}）';
      AppNotice.success(context, genMsg);
      context.go('/link-management/link-router');
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> tips = _activeRuleTips();
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IgnorePointer(
          ignoring: _loading,
          child: _loading
              ? const ColoredBox(
                  color: Colors.white,
                  child: SizedBox.expand(),
                )
              : Theme(
                  data: baseTheme.copyWith(
                    scaffoldBackgroundColor: Colors.white,
                    canvasColor: Colors.white,
                    cardColor: Colors.white,
                    colorScheme:
                        AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
                    filledButtonTheme: FilledButtonThemeData(
                      style: _linkRouterWorkbenchPrimaryFilledStyle(),
                    ),
                    outlinedButtonTheme: OutlinedButtonThemeData(
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    textButtonTheme: TextButtonThemeData(
                      style: TextButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                        splashFactory: NoSplash.splashFactory,
                        overlayColor: Colors.transparent,
                      ),
                    ),
                  ),
                  child: AdminPageFrame(
                    title: '',
                    titleFontSize: 18,
                    actions: const <Widget>[],
                    showHeader: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
                          child: Row(
                            children: <Widget>[
                              if (adminLayout != null &&
                                  adminLayout
                                      .secondaryMenuCollapsed) ...<Widget>[
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: InkWell(
                                    onTap: adminLayout.onExpandSecondaryMenu,
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: <Color>[
                                            Color(0xFF8684F6),
                                            Color(0xFF7485F5),
                                            Color(0xFF5269F3),
                                          ],
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.chevron_right,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                              const Text(
                                '链接生成',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF334155),
                                ),
                              ),
                              const Spacer(),
                              SizedBox(
                                height:
                                    AppConstants.workbenchFilledButtonHeight,
                                child: FilledButton.icon(
                                  onPressed: _submitting ? null : _submit,
                                  icon: const Icon(Icons.play_arrow_outlined),
                                  label: Text(
                                    _submitting ? '提交中...' : '提交生成任务',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (BuildContext context,
                                BoxConstraints constraints) {
                              return Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Flexible(
                                    flex: 2,
                                    child: SingleChildScrollView(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: <Widget>[
                                          SectionCard(
                                            padding: const EdgeInsets.fromLTRB(
                                                0, 18, 0, 16),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                const SectionTitle(
                                                    title: '规则说明'),
                                                const SizedBox(height: 6),
                                                _linkGenRuleRichText(),
                                                if (tips.isNotEmpty) ...<Widget>[
                                                  const SizedBox(height: 10),
                                                  for (final String tip in tips)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              bottom: 0),
                                                      child: Text(
                                                        '• $tip',
                                                        style:
                                                            const TextStyle(
                                                          color: Color(
                                                              0xFFB45309),
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    flex: 5,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        Theme(
                                          data: Theme.of(context).copyWith(
                                            tabBarTheme: Theme.of(context)
                                                .tabBarTheme
                                                .copyWith(
                                              overlayColor:
                                                  const WidgetStatePropertyAll<
                                                      Color>(Colors.transparent),
                                            ),
                                          ),
                                          child: Material(
                                            color: Colors.white,
                                            child: TabBar(
                                              controller: _genTabController,
                                              labelColor:
                                                  const Color(0xFF1E40AF),
                                              unselectedLabelColor:
                                                  const Color(0xFF64748B),
                                              labelStyle: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              unselectedLabelStyle:
                                                  const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                              ),
                                              indicatorSize:
                                                  TabBarIndicatorSize.tab,
                                              indicatorPadding: EdgeInsets.zero,
                                              indicator: const BoxDecoration(
                                                color: Color(0xFFF5F7FB),
                                              ),
                                              dividerColor:
                                                  const Color(0xFFE2E8F0),
                                              tabs: const <Widget>[
                                                Tab(text: '生成主机层路由'),
                                                Tab(text: '生成分类层路由'),
                                                Tab(text: '生成项目层路由'),
                                              ],
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: TabBarView(
                                            controller: _genTabController,
                                            children: <Widget>[
                                              SingleChildScrollView(
                                                padding:
                                                    const EdgeInsets.only(
                                                        top: 0),
                                                child: _GeneratorStepCard(
                                                  intro:
                                                      '填入域名，按设定批量生成主机层级的路由，即首页链接路由，在设定的数量外额外生成根域名和 www 前缀的链接路由。',
                                                  layerKind:
                                                      _GeneratorLayerKind.host,
                                                  form: _subdomain,
                                                  templateOptions:
                                                      _templateOptions,
                                                  textOptions: _textOptions,
                                                  tabbedLayout: true,
                                                ),
                                              ),
                                              SingleChildScrollView(
                                                padding:
                                                    const EdgeInsets.only(
                                                        top: 0),
                                                child: _GeneratorStepCard(
                                                  intro:
                                                      '填入主机链接表，或继承当前任务下生成的主机链接，按设定批量生成分类层的路由，即一级页面链接路由。',
                                                  layerKind:
                                                      _GeneratorLayerKind
                                                          .category,
                                                  form: _firstPage,
                                                  templateOptions:
                                                      _templateOptions,
                                                  textOptions: _textOptions,
                                                  tabbedLayout: true,
                                                ),
                                              ),
                                              SingleChildScrollView(
                                                padding:
                                                    const EdgeInsets.only(
                                                        top: 0),
                                                child: _GeneratorStepCard(
                                                  intro:
                                                      '填入分类链接表，或继承当前任务生成的分类链接，按设定批量生成项目层的路由，即二级页面链接路由。',
                                                  layerKind:
                                                      _GeneratorLayerKind.item,
                                                  form: _secondPage,
                                                  templateOptions:
                                                      _templateOptions,
                                                  textOptions: _textOptions,
                                                  tabbedLayout: true,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        if (_loading)
          const WorkbenchListTableBusyOverlay(
            progressColor: Color(0xFF5269F3),
          ),
      ],
    );
  }
}

class _PageGeneratorAiTriggerPanel extends StatefulWidget {
  const _PageGeneratorAiTriggerPanel({required this.onSuccess});

  final VoidCallback onSuccess;

  @override
  State<_PageGeneratorAiTriggerPanel> createState() =>
      _PageGeneratorAiTriggerPanelState();
}

class _PageGeneratorAiTriggerPanelState extends State<_PageGeneratorAiTriggerPanel> {
  bool _submitting = false;

  Future<void> _runGenPage() async {
    setState(() => _submitting = true);
    try {
      await context.read<ServerApi>().plugin.genPage();
      if (!mounted) {
        return;
      }
      widget.onSuccess();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Icon(
              Icons.auto_awesome,
              size: 36,
              color: Color(0xFF4F46E5),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'AI自动生成所有链接页面数据',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: FilledButton.icon(
              style: _linkRouterWorkbenchPrimaryFilledStyle().copyWith(
                maximumSize: WidgetStateProperty.all(
                  const Size(
                    168,
                    AppConstants.workbenchFilledButtonHeight,
                  ),
                ),
              ),
              onPressed: _submitting ? null : _runGenPage,
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.flash_on, size: 18),
              label: Text(
                _submitting ? '提交中...' : '开启AI任务',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PageGeneratorPage extends StatelessWidget {
  const PageGeneratorPage({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '页面生成',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _PageGeneratorAiTriggerPanel(
                        onSuccess: () {
                          AppNotice.showAuto(
                            context,
                            '页面生成任务已提交',
                          );
                          context.go('/link-management/page-info');
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TaskManagementPage extends StatefulWidget {
  const TaskManagementPage({super.key});

  @override
  State<TaskManagementPage> createState() => _TaskManagementPageState();
}

class _TaskManagementPageState extends State<TaskManagementPage> {
  static const Color _kTaskPrimary = Color(0xFF2563EB);
  static const List<int> _kStatusMenuKeys = <int>[1, 2, 3, 4];

  final TextEditingController _keywordController = TextEditingController();
  List<DynamicColumnDef> _columns = DynamicListFieldsParser.taskFallback();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  final Set<int> _selectedIds = <int>{};
  int _statusFilter = 0;
  int _page = 1;
  int _pageSize = 10;
  int _total = 0;
  bool _taskTableBusy = true;
  String _searchField = 'title';

  /// 与接口 `sort` 一致：true 为 `created_at DESC`（新在前）。
  bool _taskSortDesc = true;

  /// 与 [WorkbenchColumnConfigDialog] 同步：列顺序、显隐（键为字段 key）。
  final List<String> _taskColumnOrderKeys = <String>[];
  final Map<String, bool> _taskColumnVisible = <String, bool>{};

  static const Map<int, String> _taskStatusMap = <int, String>{
    0: '全部',
    1: '运行中',
    2: '已完成',
    3: '失败',
    4: '已取消',
  };

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    await _reloadTaskRows(refreshColumns: true);
  }

  Map<String, dynamic> _taskListRequestBody() {
    final String keyword = _keywordController.text.trim();
    return <String, dynamic>{
      'page': _page,
      'size': _pageSize,
      'sort': _taskSortDesc ? 'created_at DESC' : 'created_at ASC',
      'status': _statusFilter,
      if (keyword.isNotEmpty && _searchField == 'title') 'title': keyword,
    };
  }

  void _pruneSelectedIdsToCurrentRows() {
    final Set<int> ids = _rows
        .map((Map<String, dynamic> r) => r['id'] as int?)
        .whereType<int>()
        .toSet();
    _selectedIds.removeWhere((int id) => !ids.contains(id));
  }

  void _syncTaskColumnPrefsFromDefs(List<DynamicColumnDef> defs) {
    final Set<String> keys = defs.map((DynamicColumnDef c) => c.key).toSet();
    _taskColumnOrderKeys.removeWhere((String k) => !keys.contains(k));
    for (final DynamicColumnDef c in defs) {
      if (!_taskColumnOrderKeys.contains(c.key)) {
        _taskColumnOrderKeys.add(c.key);
      }
      _taskColumnVisible.putIfAbsent(c.key, () => true);
    }
    for (final String k in List<String>.from(_taskColumnVisible.keys)) {
      if (!keys.contains(k)) {
        _taskColumnVisible.remove(k);
      }
    }
  }

  List<DynamicColumnDef> _visibleTaskColumns() {
    final Map<String, DynamicColumnDef> byKey = <String, DynamicColumnDef>{
      for (final DynamicColumnDef c in _columns) c.key: c,
    };
    final List<DynamicColumnDef> out = <DynamicColumnDef>[];
    for (final String k in _taskColumnOrderKeys) {
      if (_taskColumnVisible[k] == false) {
        continue;
      }
      final DynamicColumnDef? c = byKey[k];
      if (c != null) {
        out.add(c);
      }
    }
    if (out.isEmpty && _columns.isNotEmpty) {
      return List<DynamicColumnDef>.from(_columns);
    }
    return out;
  }

  Future<void> _openTaskColumnConfig() async {
    if (_columns.isEmpty) {
      return;
    }
    final List<String> orderInit = List<String>.from(_taskColumnOrderKeys);
    orderInit.removeWhere(
      (String k) => !_columns.any((DynamicColumnDef c) => c.key == k),
    );
    for (final DynamicColumnDef c in _columns) {
      if (!orderInit.contains(c.key)) {
        orderInit.add(c.key);
      }
    }
    final Map<String, bool> visInit = <String, bool>{
      for (final DynamicColumnDef c in _columns)
        c.key: _taskColumnVisible[c.key] != false,
    };
    final WorkbenchColumnConfigResult? r =
        await showDialog<WorkbenchColumnConfigResult>(
      context: context,
      builder: (BuildContext ctx) => WorkbenchColumnConfigDialog(
        columns: _columns,
        initialOrder: orderInit,
        initialVisible: visInit,
      ),
    );
    if (r == null || !mounted) {
      return;
    }
    setState(() {
      _taskColumnOrderKeys
        ..clear()
        ..addAll(r.order);
      for (final MapEntry<String, bool> e in r.visible.entries) {
        _taskColumnVisible[e.key] = e.value;
      }
    });
  }

  /// 刷新表格数据与列；表格区显示与链接路由一致的加载遮罩。
  Future<void> _reloadTaskRows({bool refreshColumns = false}) async {
    if (!mounted) {
      return;
    }
    setState(() => _taskTableBusy = true);
    List<DynamicColumnDef> columns = _columns;
    if (refreshColumns || _columns.isEmpty) {
      columns = DynamicListFieldsParser.taskFallback();
      try {
        final dynamic rawFields =
            await context.read<ServerApi>().task.getTaskListFields();
        final List<DynamicColumnDef> parsed =
            DynamicListFieldsParser.parse(rawFields);
        if (parsed.isNotEmpty) {
          columns = parsed;
        }
      } catch (_) {
        // 使用默认列
      }
    }
    try {
      final String keyword = _keywordController.text.trim();
      final dynamic raw = await context.read<ServerApi>().task.getTaskList(
            _taskListRequestBody(),
          );
      var rows = _extractRowsFromAny(raw)
          .map((row) => Map<String, dynamic>.from(row))
          .map((row) {
            final dynamic idRaw = row['id'];
            final int id =
                idRaw is int ? idRaw : int.tryParse('${idRaw ?? ''}') ?? 0;
            row['id'] = id;
            return row;
          })
          .where((Map<String, dynamic> row) => (row['id'] as int) > 0)
          .toList(growable: false);
      if (keyword.isNotEmpty && _searchField != 'title') {
        final String q = keyword.toLowerCase();
        rows = rows.where((Map<String, dynamic> row) {
          final String value = '${row[_searchField] ?? ''}'.toLowerCase();
          return value.contains(q);
        }).toList(growable: false);
      }
      final int total = raw is Map<String, dynamic>
          ? int.tryParse(
                '${raw['total'] ?? raw['count'] ?? raw['pagination_total'] ?? rows.length}',
              ) ??
              rows.length
          : rows.length;
      if (!mounted) {
        return;
      }
      setState(() {
        if (refreshColumns || _columns.isEmpty) {
          _columns = columns;
          _syncTaskColumnPrefsFromDefs(_columns);
        } else if (_taskColumnOrderKeys.isEmpty && _columns.isNotEmpty) {
          _syncTaskColumnPrefsFromDefs(_columns);
        }
        _rows = rows;
        _total = total;
        _pruneSelectedIdsToCurrentRows();
      });
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    } finally {
      if (mounted) {
        setState(() => _taskTableBusy = false);
      }
    }
  }

  int _statusMenuSelectedIndex() {
    if (_statusFilter == 0) {
      return 0;
    }
    final int i = _kStatusMenuKeys.indexOf(_statusFilter);
    return i < 0 ? 0 : i + 1;
  }

  List<String> _statusMenuOptionLabels() {
    return _kStatusMenuKeys
        .map((int k) => _taskStatusMap[k] ?? '')
        .toList(growable: false);
  }

  int _taskStatusOf(Map<String, dynamic> row) {
    final dynamic raw = row['status'];
    if (raw is num) {
      return raw.toInt();
    }
    final String s = '${raw ?? ''}'.trim();
    final int? n = int.tryParse(s);
    if (n != null) {
      return n;
    }
    if (s.contains('运行')) {
      return 1;
    }
    if (s.contains('完成')) {
      return 2;
    }
    if (s.contains('失败')) {
      return 3;
    }
    if (s.contains('取消')) {
      return 4;
    }
    return 0;
  }

  int get _totalPages {
    if (_total <= 0) {
      return 1;
    }
    return ((_total + _pageSize - 1) / _pageSize).floor();
  }

  String _taskStatusLabel(int status) {
    return _taskStatusMap[status] ?? '状态$status';
  }

  Color _taskStatusColor(int status) {
    switch (status) {
      case 1:
        return const Color(0xFF2563EB);
      case 2:
        return const Color(0xFF16A34A);
      case 3:
        return const Color(0xFFDC2626);
      case 4:
        return const Color(0xFF64748B);
      default:
        return const Color(0xFF94A3B8);
    }
  }

  Future<void> _cancelTask(int id) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('取消任务'),
        content: const Text('确定要取消该任务吗？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _kTaskPrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context
          .read<RealModuleRepository>()
          .update('tasks', id, <String, dynamic>{});
      await _reloadTaskRows();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    }
  }

  Future<void> _deleteTask(int id) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('删除任务'),
        content: const Text('确定删除该任务记录？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _kTaskPrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) {
      return;
    }
    try {
      await context.read<RealModuleRepository>().delete('tasks', id);
      _selectedIds.remove(id);
      await _reloadTaskRows();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    }
  }

  Future<void> _batchDeleteTasks() async {
    if (_selectedIds.isEmpty) {
      return;
    }
    final bool ok = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('批量删除'),
            content: Text('确定删除选中的 ${_selectedIds.length} 条任务记录吗？'),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('取消'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _kTaskPrimary,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('删除'),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok) {
      return;
    }
    try {
      await context
          .read<ServerApi>()
          .task
          .batchDeleteTask(_selectedIds.toList());
      if (_page > 1 && _selectedIds.length >= _rows.length) {
        setState(() => _page -= 1);
      }
      _selectedIds.clear();
      await _reloadTaskRows();
    } on ApiException catch (error) {
      if (!mounted) {
        return;
      }
      AppNotice.error(context, error.message);
    }
  }

  bool? _taskBatchSelectAllValue(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      return false;
    }
    bool any = false;
    bool all = true;
    for (final Map<String, dynamic> r in rows) {
      final int? id = r['id'] as int?;
      if (id == null) {
        continue;
      }
      if (_selectedIds.contains(id)) {
        any = true;
      } else {
        all = false;
      }
    }
    if (!any) {
      return false;
    }
    return all ? true : null;
  }

  void _taskApplySelectAll(List<Map<String, dynamic>> rows, bool? v) {
    setState(() {
      if (v == true) {
        for (final Map<String, dynamic> r in rows) {
          final int? id = r['id'] as int?;
          if (id != null) {
            _selectedIds.add(id);
          }
        }
      } else {
        _selectedIds.clear();
      }
    });
  }

  Map<String, dynamic> _taskDetailMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final dynamic data = raw['data'];
      if (data is Map<String, dynamic>) {
        return Map<String, dynamic>.from(data);
      }
      return Map<String, dynamic>.from(raw);
    }
    if (raw is List && raw.isNotEmpty && raw.first is Map<String, dynamic>) {
      return Map<String, dynamic>.from(raw.first as Map<String, dynamic>);
    }
    return <String, dynamic>{};
  }

  Future<void> _showTaskDetail(int id) async {
    await context.push('/plugins/tasks/$id');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    final List<Map<String, dynamic>> visibleRows = _rows;
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Text(
                    '任务管理',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const Spacer(),
                  workbenchHeaderRefreshButton(
                    context,
                    onPressed: () => _reloadTaskRows(refreshColumns: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 14, 0, 22),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          WorkbenchKeywordFilterRow(
                            controller: _keywordController,
                            hintText: '请输入搜索内容',
                            fieldWidth: kWorkbenchKeywordFieldWidth,
                            fieldHeight: 36, // kWorkbenchKeywordFieldHeight,
                            fieldSelectorWidth:
                                kWorkbenchSearchFieldDropdownWidth,
                            inlineQuery: true,
                            inlineQueryButtonMinWidth: 72,
                            searchFields: const <WorkbenchSearchField>[
                              WorkbenchSearchField(
                                  key: 'title', label: '任务标题'),
                              WorkbenchSearchField(key: 'id', label: '任务ID'),
                            ],
                            selectedField: _searchField,
                            onFieldChanged: (String? value) {
                              if (value == null) {
                                return;
                              }
                              setState(() => _searchField = value);
                            },
                            onQuery: () {
                              setState(() => _page = 1);
                              _reloadTaskRows();
                            },
                          ),
                          const SizedBox(
                            width: kWorkbenchToolbarIconSpacing,
                          ),
                          WorkbenchSortOrderMenuButton(
                            sortDesc: _taskSortDesc,
                            tooltip: '排序（创建时间）',
                            iconOutlineColor: _kTaskPrimary,
                            onOrderSelected: (String v) {
                              final bool desc = v == 'DESC';
                              if (desc == _taskSortDesc) {
                                return;
                              }
                              setState(() => _taskSortDesc = desc);
                              _reloadTaskRows();
                            },
                          ),
                          const SizedBox(
                            width: kWorkbenchToolbarIconSpacing,
                          ),
                          WorkbenchIndexOptionMenuButton(
                            tooltip: '按状态筛选',
                            allLabel: '全部',
                            optionLabels: _statusMenuOptionLabels(),
                            optionDotColors: _kStatusMenuKeys
                                .map((int k) => _taskStatusColor(k))
                                .toList(growable: false),
                            selectedIndex: _statusMenuSelectedIndex(),
                            onSelectedIndex: (int i) {
                              setState(() {
                                _statusFilter =
                                    i == 0 ? 0 : _kStatusMenuKeys[i - 1];
                                _page = 1;
                              });
                              _reloadTaskRows();
                            },
                            accentColor: _kTaskPrimary,
                            iconOutlineColor: _kTaskPrimary,
                          ),
                          const Spacer(),
                          WorkbenchColumnConfigIconButton(
                            iconOutlineColor: _kTaskPrimary,
                            onPressed: _openTaskColumnConfig,
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFEFF2F6)),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical:
                              AppConstants.workbenchDividerToBodySpacing,
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            SectionCard(
                              padding: EdgeInsets.zero,
                              borderRadius: 0,
                              child: visibleRows.isEmpty
                                  ? const Center(
                                      child: Padding(
                                        padding: EdgeInsets.all(24),
                                        child: Text(
                                          '暂无任务',
                                          style: TextStyle(
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                    )
                                  : Padding(
                                      padding:
                                          const EdgeInsets.fromLTRB(0, 4, 0, 8),
                                      child: FrozenDynamicSchemaTable(
                                        columns: _visibleTaskColumns(),
                                        rows: visibleRows,
                                        showCheckboxColumn: true,
                                        showHeaderSelectAllCheckbox: true,
                                        showOuterBorder: false,
                                        outerBorderRadius: 0,
                                        flatTableBackground: true,
                                        checkboxActiveFillColor: _kTaskPrimary,
                                        selectedIds: _selectedIds,
                                        onSelectAll: (bool? selected) =>
                                            _taskApplySelectAll(
                                          visibleRows,
                                          selected,
                                        ),
                                        onRowSelectionChanged:
                                            (int id, bool? value) {
                                          setState(() {
                                            if (value == true) {
                                              _selectedIds.add(id);
                                            } else {
                                              _selectedIds.remove(id);
                                            }
                                          });
                                        },
                                        actionsColumnLabel: '操作',
                                        rightColumnWidth: 132,
                                        cellBuilder: (DynamicColumnDef column,
                                            Map<String, dynamic> row) {
                                          final String key =
                                              column.key.toLowerCase();
                                          final bool isStatusColumn =
                                              key == 'status' ||
                                                  column.label.contains('状态');
                                          if (!isStatusColumn) {
                                            return DynamicSchemaTableCell(
                                              column: column,
                                              row: row,
                                            );
                                          }
                                          final int status = _taskStatusOf(row);
                                          return Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 4,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: _taskStatusColor(
                                                        status),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    _taskStatusLabel(status),
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      color: Color(0xFF334155),
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                        actionsBuilder: (BuildContext context,
                                            int index,
                                            Map<String, dynamic> row) {
                                          final int id = row['id'] as int? ?? 0;
                                          final int status = _taskStatusOf(row);
                                          return Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: <Widget>[
                                              IconButton(
                                                tooltip: '查看详情',
                                                constraints:
                                                    const BoxConstraints
                                                        .tightFor(
                                                  width: 32,
                                                  height: 32,
                                                ),
                                                padding: EdgeInsets.zero,
                                                icon: Icon(
                                                  Icons.visibility_outlined,
                                                  size: 20,
                                                  color: _kTaskPrimary,
                                                ),
                                                onPressed: () =>
                                                    _showTaskDetail(id),
                                              ),
                                              IconButton(
                                                tooltip: '取消任务',
                                                constraints:
                                                    const BoxConstraints
                                                        .tightFor(
                                                  width: 32,
                                                  height: 32,
                                                ),
                                                padding: EdgeInsets.zero,
                                                icon: Icon(
                                                  Icons.stop_circle_outlined,
                                                  size: 20,
                                                  color: status == 1
                                                      ? const Color(0xFFF59E0B)
                                                      : const Color(0xFFCBD5E1),
                                                ),
                                                onPressed: status == 1
                                                    ? () => _cancelTask(id)
                                                    : null,
                                              ),
                                              IconButton(
                                                tooltip: '删除记录',
                                                constraints:
                                                    const BoxConstraints
                                                        .tightFor(
                                                  width: 32,
                                                  height: 32,
                                                ),
                                                padding: EdgeInsets.zero,
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  size: 20,
                                                  color: Color(0xFFDC2626),
                                                ),
                                                onPressed: () =>
                                                    _deleteTask(id),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                            ),
                            if (_taskTableBusy)
                              WorkbenchListTableBusyOverlay(
                                progressColor: _kTaskPrimary,
                              ),
                          ],
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const Divider(
                          height: 1,
                          thickness: 1,
                          color: Color(0xFFEFF2F6),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: <Widget>[
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        workbenchListCheckboxRail(
                                          context,
                                          height: AppConstants
                                              .workbenchFilledButtonHeight,
                                          activeFillColor: _kTaskPrimary,
                                          checkbox: Checkbox(
                                            tristate: true,
                                            value: _taskBatchSelectAllValue(
                                              visibleRows,
                                            ),
                                            onChanged: visibleRows.isEmpty
                                                ? null
                                                : (bool? v) =>
                                                    _taskApplySelectAll(
                                                      visibleRows,
                                                      v,
                                                    ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        SizedBox(
                                          height: AppConstants
                                              .workbenchFilledButtonHeight,
                                          child: OutlinedButton.icon(
                                            style:
                                                _kTextLibraryBatchOutlinedStyle(
                                              _kTaskPrimary,
                                            ),
                                            onPressed: _selectedIds.isEmpty
                                                ? null
                                                : _batchDeleteTasks,
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 18,
                                            ),
                                            label: const Text('批量删除'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Flexible(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: _LinkRouterPagerBar(
                                      page: _page,
                                      pageSize: _pageSize,
                                      total: _total,
                                      totalPages: _totalPages,
                                      onPrev: _page <= 1
                                          ? null
                                          : () {
                                              setState(() => _page -= 1);
                                              _reloadTaskRows();
                                            },
                                      onNext: _page >= _totalPages
                                          ? null
                                          : () {
                                              setState(() => _page += 1);
                                              _reloadTaskRows();
                                            },
                                      onPageSizeChanged: (int v) {
                                        setState(() {
                                          _pageSize = v;
                                          _page = 1;
                                        });
                                        _reloadTaskRows();
                                      },
                                      onPageJump: (int v) {
                                        final int target =
                                            v.clamp(1, _totalPages);
                                        if (target == _page) {
                                          return;
                                        }
                                        setState(() => _page = target);
                                        _reloadTaskRows();
                                      },
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TwoPaneFormPage extends StatelessWidget {
  const _TwoPaneFormPage({
    required this.title,
    this.titleFontSize = 16,
    required this.left,
    required this.right,
    this.actions = const <Widget>[],
    this.belowTitleBar,
  });

  final String title;

  /// 保留参数以兼容旧调用；顶栏标题固定为工作台样式（16 / w700 / #334155）。
  final double titleFontSize;
  final Widget left;
  final Widget right;
  final List<Widget> actions;

  /// 插在标题行与下方双栏表单之间（如 AI 配置页的适配说明）。
  final Widget? belowTitleBar;

  @override
  Widget build(BuildContext context) {
    final ThemeData baseTheme = Theme.of(context);
    final AdminLayoutScope? adminLayout = AdminLayoutScope.maybeOf(context);
    return Theme(
      data: baseTheme.copyWith(
        scaffoldBackgroundColor: Colors.white,
        canvasColor: Colors.white,
        cardColor: Colors.white,
        colorScheme: AppTheme.opaqueChromeColorScheme(baseTheme.colorScheme),
        filledButtonTheme: FilledButtonThemeData(
          style: _linkRouterWorkbenchPrimaryFilledStyle(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            splashFactory: NoSplash.splashFactory,
            overlayColor: Colors.transparent,
          ),
        ),
      ),
      child: AdminPageFrame(
        title: '',
        titleFontSize: 18,
        actions: const <Widget>[],
        showHeader: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
              child: Row(
                children: <Widget>[
                  if (adminLayout != null &&
                      adminLayout.secondaryMenuCollapsed) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: adminLayout.onExpandSecondaryMenu,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Color(0xFF8684F6),
                                Color(0xFF7485F5),
                                Color(0xFF5269F3),
                              ],
                            ),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF334155),
                    ),
                  ),
                  const Spacer(),
                  if (actions.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (int i = 0; i < actions.length; i++) ...<Widget>[
                          if (i > 0) const SizedBox(width: 8),
                          SizedBox(
                            height: AppConstants.workbenchFilledButtonHeight,
                            child: actions[i],
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
            if (belowTitleBar != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: DefaultTextStyle(
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: Color(0xFF64748B),
                    ),
                    child: belowTitleBar!,
                  ),
                ),
              ),
            Expanded(
              child: SectionCard(
                padding: EdgeInsets.zero,
                borderRadius: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Expanded(flex: 2, child: left),
                            const SizedBox(width: 16),
                            Expanded(flex: 3, child: right),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _GeneratorLayerKind { host, category, item }

class _GeneratorStepCard extends StatefulWidget {
  const _GeneratorStepCard({
    this.title = '',
    required this.intro,
    required this.layerKind,
    required this.form,
    required this.templateOptions,
    required this.textOptions,
    this.tabbedLayout = false,
  });

  final String title;
  final String intro;
  final _GeneratorLayerKind layerKind;
  final _GeneratorFormData form;
  final List<String> templateOptions;
  final List<_NamedOption> textOptions;

  /// 为 true 时用于链接生成页 [TabBarView]：无标题旁开关；各层 [form.enabled] 默认参与生成。
  final bool tabbedLayout;

  @override
  State<_GeneratorStepCard> createState() => _GeneratorStepCardState();
}

class _GeneratorStepCardState extends State<_GeneratorStepCard> {
  _GeneratorFormData get form => widget.form;

  bool get _showInherit => widget.layerKind != _GeneratorLayerKind.host;

  String get _linksFieldLabel {
    switch (widget.layerKind) {
      case _GeneratorLayerKind.host:
        return '根域名表（一行一条，任意现有和新增的根域名）';
      case _GeneratorLayerKind.category:
      case _GeneratorLayerKind.item:
        return '上层链接表（一行一条，可在链接路由处导出上层链接表）';
    }
  }

  String get _prefixOrSuffix =>
      widget.layerKind == _GeneratorLayerKind.host ? '前缀' : '后缀';

  bool get _showLinksEditor =>
      widget.layerKind == _GeneratorLayerKind.host || !form.inheritLinks;

  @override
  Widget build(BuildContext context) {
    final Color primary = Theme.of(context).colorScheme.primary;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (!widget.tabbedLayout) ...<Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Switch(
                  activeTrackColor: primary,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  value: form.enabled,
                  onChanged: (bool v) => setState(() => form.toggleEnabled(v)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              widget.intro,
              style: const TextStyle(
                color: Color(0xFF64748B),
                height: 1.5,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 10),
          ] else ...<Widget>[
            Text(
              widget.intro,
              style: const TextStyle(
                color: Color(0xFF64748B),
                height: 1.5,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (form.enabled) ...<Widget>[
            if (_showInherit) ...<Widget>[
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  FilterChip(
                    selected: form.inheritLinks,
                    label: Text(
                      form.inheritLinks ? '继承链接：开' : '继承链接：关',
                      style: TextStyle(
                        color: form.inheritLinks
                            ? Colors.white
                            : const Color(0xFF334155),
                      ),
                    ),
                    selectedColor: const Color(0xFF16A34A),
                    checkmarkColor: Colors.white,
                    onSelected: (bool v) =>
                        setState(() => form.toggleInheritLinks(v)),
                  ),
                ],
              ),
            ],
            if (_showLinksEditor) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _linksFieldLabel,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: TextField(
                  controller: form.linksController,
                  decoration: const InputDecoration(
                    hintText: '一行一条',
                    hintStyle:
                        TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
                    isDense: true,
                  ),
                  minLines: 9,
                  maxLines: 18,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 14,
              children: <Widget>[
                _GeneratorInputField(
                  width: 220,
                  controller: form.countController,
                  labelText: '总数',
                  hint: '本步骤要生成的路由条数。',
                ),
                SizedBox(
                  width: 220,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        '$_prefixOrSuffix模式',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<int>(
                        value: form.stringModeValue.clamp(1, 3),
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                        items: const <DropdownMenuItem<int>>[
                          DropdownMenuItem<int>(
                            value: 1,
                            child: Text('1 - 纯数字'),
                          ),
                          DropdownMenuItem<int>(
                            value: 2,
                            child: Text('2 - 纯字母'),
                          ),
                          DropdownMenuItem<int>(
                            value: 3,
                            child: Text('3 - 混合'),
                          ),
                        ],
                        onChanged: (int? v) => setState(() {
                          form.stringModeValue = (v ?? 1).clamp(1, 3);
                        }),
                      ),
                    ],
                  ),
                ),
                _GeneratorInputField(
                  width: 220,
                  controller: form.stringCountController,
                  labelText: '$_prefixOrSuffix数量',
                  hint: '字符串长度或拼接次数。',
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              '元信息表（一行一条，生成路由时随机调用）',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: form.textContentController,
              decoration: const InputDecoration(
                hintText: '一行一条',
                hintStyle: TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
              minLines: 9,
              maxLines: 18,
            ),
            const SizedBox(height: 14),
            const Text(
              '使用模板（可多选，生成时随机调用）',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.templateOptions.map(
                (String label) {
                  final bool selected =
                      form.selectedTemplateLabels.contains(label);
                  return FilterChip(
                    selected: selected,
                    label: Text(
                      label,
                      style: TextStyle(
                        color:
                            selected ? Colors.white : const Color(0xFF334155),
                      ),
                    ),
                    selectedColor: const Color(0xFF16A34A),
                    checkmarkColor: Colors.white,
                    onSelected: (_) =>
                        setState(() => form.toggleTemplateLabel(label)),
                  );
                },
              ).toList(),
            ),
            const SizedBox(height: 12),
            const Text(
              '元信息文本（可多选，生成时随机选择一行作为路由元信息）',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.textOptions.map(
                (_NamedOption item) {
                  final bool selected = form.selectedTextIds.contains(item.id);
                  return FilterChip(
                    selected: selected,
                    label: Text(
                      '${item.title}',
                      style: TextStyle(
                        color:
                            selected ? Colors.white : const Color(0xFF334155),
                      ),
                    ),
                    selectedColor: const Color(0xFF16A34A),
                    checkmarkColor: Colors.white,
                    onSelected: (_) =>
                        setState(() => form.toggleTextId(item.id)),
                  );
                },
              ).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _GeneratorInputField extends StatelessWidget {
  const _GeneratorInputField({
    required this.width,
    required this.controller,
    required this.labelText,
    required this.hint,
  });

  final double width;
  final TextEditingController controller;
  final String labelText;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            labelText,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 6),
          Tooltip(
            message: hint,
            child: TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: labelText,
                hintStyle:
                    const TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 站群配置类表单：占位符灰色 14px（与正文区分）。
const TextStyle _kConfigFieldHintStyle = TextStyle(
  fontSize: 14,
  height: 1.35,
  color: Color(0xFF94A3B8),
);

class _HintedTextField extends StatelessWidget {
  const _HintedTextField({
    required this.controller,
    required this.labelText,
    required this.hint,
  });

  final TextEditingController controller;
  final String labelText;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          labelText,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Color(0xFF64748B),
          ),
        ),
        const SizedBox(height: 6),
        Tooltip(
          message: hint,
          child: TextField(
            controller: controller,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF0F172A),
            ),
            decoration: InputDecoration(
              hintText: labelText,
              hintStyle: _kConfigFieldHintStyle,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
        ),
      ],
    );
  }
}

/// 与 [text_content] 一致：多行输入合并为 `\n` 分隔传给接口（不再使用逗号）。
String _generatorLinksPayload(String raw) {
  return raw
      .split(RegExp(r'\r?\n'))
      .map((String s) => s.trim())
      .where((String s) => s.isNotEmpty)
      .join('\n');
}

class _GeneratorFormData {
  bool enabled = true;
  bool inheritLinks = false;
  final TextEditingController countController = TextEditingController();
  int stringModeValue = 1;
  final TextEditingController stringCountController = TextEditingController();
  final TextEditingController linksController = TextEditingController();
  final TextEditingController textContentController = TextEditingController();
  final Set<int> selectedTextIds = <int>{};
  final Set<String> selectedTemplateLabels = <String>{};

  /// POST `/cms/plugin/genlink`：未参与生成的层级提交空对象 `{}`（由调用方决定）。
  void toggleEnabled(bool value) => enabled = value;
  void toggleInheritLinks(bool value) => inheritLinks = value;
  void toggleTextId(int id) {
    if (selectedTextIds.contains(id)) {
      selectedTextIds.remove(id);
    } else {
      selectedTextIds.add(id);
    }
  }

  void toggleTemplateLabel(String label) {
    if (selectedTemplateLabels.contains(label)) {
      selectedTemplateLabels.remove(label);
    } else {
      selectedTemplateLabels.add(label);
    }
  }

  /// POST `/cms/plugin/genlink` 各层级对象字段（不含 `inherit_links` / `text_id`）。
  Map<String, dynamic> toGenlinkBlock() {
    return <String, dynamic>{
      'count': int.tryParse(countController.text.trim()) ?? 0,
      'links': inheritLinks ? '' : _generatorLinksPayload(linksController.text),
      'string_count': int.tryParse(stringCountController.text.trim()) ?? 0,
      'string_mode': stringModeValue.clamp(1, 3),
      'text_content': textContentController.text.trim(),
      'text_label': selectedTextIds.map((int id) => '$id').toList(),
      'tmpl_label': selectedTemplateLabels.toList(),
    };
  }

  void dispose() {
    countController.dispose();
    stringCountController.dispose();
    linksController.dispose();
    textContentController.dispose();
  }
}

List<Map<String, dynamic>> _extractRowsFromAny(dynamic raw) {
  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }
  if (raw is Map<String, dynamic>) {
    final direct = raw['list'] ?? raw['items'] ?? raw['data'];
    if (direct is List) {
      return direct
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
  }
  return <Map<String, dynamic>>[];
}

/// 从详情接口返回中提取单行数据（data 字段或直接返回）。
Map<String, dynamic> _extractDetailRow(dynamic raw) {
  if (raw is Map<String, dynamic>) {
    final data = raw['data'];
    if (data is Map<String, dynamic>) {
      return Map<String, dynamic>.from(data);
    }
    return Map<String, dynamic>.from(raw);
  }
  return <String, dynamic>{};
}

Future<String?> _showSingleFieldDialog(
  BuildContext context, {
  required String title,
  required String label,
  String initialValue = '',
  Color? accentColor,
}) async {
  final controller = TextEditingController(text: initialValue);
  final Color primary = accentColor ?? Theme.of(context).colorScheme.primary;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        style: const TextStyle(
          fontSize: 14,
          height: 1.35,
          color: Color(0xFF334155),
        ),
        decoration: InputDecoration(
          hintText: label,
          hintStyle: const TextStyle(
            fontSize: 14,
            height: 1.35,
            color: Color(0xFF94A3B8),
          ),
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
      actions: <Widget>[
        TextButton(
          style: TextButton.styleFrom(foregroundColor: primary),
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: primary,
            foregroundColor: Colors.white,
          ),
          onPressed: () =>
              Navigator.of(dialogContext).pop(controller.text.trim()),
          child: const Text('确定'),
        ),
      ],
    ),
  );
}
