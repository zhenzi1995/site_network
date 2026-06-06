import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../domain/dynamic_list_fields.dart';
import 'admin_table_surface.dart';
import 'dynamic_schema_table.dart';
import 'link_router_table_style.dart';

final ScrollBehavior _workbenchDesktopDragScrollBehavior =
    const MaterialScrollBehavior().copyWith(
  dragDevices: <PointerDeviceKind>{
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.unknown,
  },
);

class WorkbenchSearchField {
  const WorkbenchSearchField({
    required this.key,
    required this.label,
  });

  final String key;
  final String label;
}

/// 圆角浅底搜索条：标签 + 固定宽高输入 + 渐变「查询」与「高级搜索」；[alignTrailing] 时整组靠父级 [Row] 右侧。
class WorkbenchUnderlineKeywordBar extends StatefulWidget {
  const WorkbenchUnderlineKeywordBar({
    super.key,
    required this.controller,
    required this.onSearch,
    this.label = '根域名',
    this.hintText = '请输入根域名',
    this.accentColor = const Color(0xFF3F51B5),
    this.searchTooltip = '查询',
    this.onAdvancedSearch,
    this.fieldHeight = kWorkbenchSearchFieldHeight,
    this.inputWidth = kWorkbenchSearchInputWidth,

    /// 为 true 时输入区在父级 [Row]/[Flex] 内占满剩余宽度（须置于 [Expanded] 等约束下）。
    this.expandInputWidth = false,
    this.alignTrailing = false,
    this.gapAfterLabel = 8,
    this.gapBeforeQuery = 6,
    this.showInlineAdvancedSearch = true,
  });

  final TextEditingController controller;
  final VoidCallback onSearch;
  final String label;
  final String hintText;
  final Color accentColor;
  final String searchTooltip;

  /// 为 null 时不显示「高级搜索」。
  final VoidCallback? onAdvancedSearch;

  /// 为 false 时不在本行渲染「高级搜索」（由父级放在排序等按钮旁）。
  final bool showInlineAdvancedSearch;
  final double fieldHeight;
  final double inputWidth;
  final bool expandInputWidth;
  final bool alignTrailing;
  final double gapAfterLabel;
  final double gapBeforeQuery;

  @override
  State<WorkbenchUnderlineKeywordBar> createState() =>
      _WorkbenchUnderlineKeywordBarState();
}

class _WorkbenchUnderlineKeywordBarState
    extends State<WorkbenchUnderlineKeywordBar> {
  final FocusNode _fieldFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
    _fieldFocusNode.addListener(_onFieldFocus);
  }

  @override
  void didUpdateWidget(WorkbenchUnderlineKeywordBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _fieldFocusNode.removeListener(_onFieldFocus);
    _fieldFocusNode.dispose();
    super.dispose();
  }

  void _onText() {
    setState(() {});
  }

  void _onFieldFocus() {
    setState(() {});
  }

  Widget _buildQueryInk(double h) {
    return WorkbenchGradientQueryButton(
      height: h,
      onTap: widget.onSearch,
      tooltip: widget.searchTooltip,
    );
  }

  /// 圆角描边关键词输入（不含外层定宽或 [Expanded]）。
  Widget _keywordFilledSurface(double h, bool showClear) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: kWorkbenchSearchFieldFillColor,
          border: Border.all(
            width: 1,
            color: _fieldFocusNode.hasFocus
                ? Theme.of(context).colorScheme.primary
                : kWorkbenchSearchFieldBorderColor,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Expanded(
              child: SizedBox(
                height: h,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding:
                        EdgeInsets.only(left: 14, right: showClear ? 2 : 14),
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        inputDecorationTheme: const InputDecorationTheme(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      child: TextField(
                        controller: widget.controller,
                        focusNode: _fieldFocusNode,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: Color(0xFF0F172A),
                        ),
                        cursorColor: widget.accentColor,
                        maxLines: 1,
                        decoration: InputDecoration(
                          isCollapsed: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          errorBorder: InputBorder.none,
                          focusedErrorBorder: InputBorder.none,
                          hintText: widget.hintText,
                          hintStyle: const TextStyle(
                            fontSize: 14,
                            height: 1.35,
                            color: kWorkbenchSearchFieldHintColor,
                          ),
                          contentPadding:
                              const EdgeInsets.symmetric(vertical: 8),
                          isDense: true,
                        ),
                        onSubmitted: (_) => widget.onSearch(),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (showClear)
              SizedBox(
                width: 30,
                height: h,
                child: Tooltip(
                  message: '清空',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        widget.controller.clear();
                        setState(() {});
                      },
                      child: const Center(
                        child: Icon(Icons.close,
                            size: 16, color: Color(0xFF64748B)),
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

  @override
  Widget build(BuildContext context) {
    final double h = widget.fieldHeight;
    final bool showClear = widget.controller.text.isNotEmpty;

    return Row(
      mainAxisAlignment: widget.alignTrailing
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      mainAxisSize: widget.alignTrailing ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        SizedBox(
          height: h,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${widget.label}：',
              style: const TextStyle(
                fontSize: 14,
                height: 1.35,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
        ),
        SizedBox(width: widget.gapAfterLabel),
        if (widget.expandInputWidth)
          Expanded(
            child: SizedBox(
              height: h,
              child: _keywordFilledSurface(h, showClear),
            ),
          )
        else
          Align(
            alignment: Alignment.center,
            child: SizedBox(
              width: widget.inputWidth,
              height: h,
              child: _keywordFilledSurface(h, showClear),
            ),
          ),
        SizedBox(width: widget.gapBeforeQuery),
        Align(
          alignment: Alignment.center,
          child: _buildQueryInk(h),
        ),
        if (widget.onAdvancedSearch != null &&
            widget.showInlineAdvancedSearch) ...<Widget>[
          const SizedBox(width: 4),
          SizedBox(
            height: h,
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onAdvancedSearch,
                  borderRadius: BorderRadius.circular(4),
                  splashFactory: NoSplash.splashFactory,
                  overlayColor: const WidgetStatePropertyAll<Color>(
                    Colors.transparent,
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.tune, size: 16, color: widget.accentColor),
                        const SizedBox(width: 2),
                        Text(
                          '高级搜索',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.1,
                            color: widget.accentColor,
                            fontWeight: FontWeight.w500,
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
      ],
    );
  }
}

class WorkbenchColumnConfigResult {
  const WorkbenchColumnConfigResult(this.order, this.visible);

  final List<String> order;
  final Map<String, bool> visible;
}

class WorkbenchListConfigGlyphPainter extends CustomPainter {
  const WorkbenchListConfigGlyphPainter({
    this.color = const Color(0xFF2563EB),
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

/// 工作台的方形图标按钮边长（排序、自定义列等）；须 ≤ [kWorkbenchSearchFieldHeight] 以免搜索行竖向溢出。
const double kWorkbenchToolbarIconExtent = 30;

/// 相邻工具栏图标方壳之间的水平间距（与视觉稿图二一致）。
const double kWorkbenchToolbarIconSpacing = 8;

/// 次级控件灰描边备选色（各组件默认使用主题主色 [ColorScheme.primary]）。
const Color kWorkbenchChromeSecondaryColor = Color(0xFF64748B);

/// 文件库、链接路由、页面信息、关键词筛选行等单行关键词输入统一宽度（逻辑像素）。
const double kWorkbenchKeywordFieldWidth = 220;

/// 与 [kWorkbenchKeywordFieldWidth] 相同，历史名称保留。
const double kWorkbenchLinkRouterKeywordFieldWidth =
    kWorkbenchKeywordFieldWidth;

/// 表头 / 数据行 / 底栏「全选」勾选列统一宽度，与 [DataTable] 首列对齐。
const double kWorkbenchCheckboxRailWidth = 48;

/// 列表勾选框统一主题：4px 圆角、浅灰边、悬停 overlay 不「吃角」。
CheckboxThemeData workbenchListCheckboxThemeData(
  BuildContext context, {
  Color? activeFillColor,
}) {
  final Color active = activeFillColor ?? Theme.of(context).colorScheme.primary;
  return CheckboxThemeData(
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    splashRadius: 20,

    /// 统一 1px 灰边；勿再在 [shape] 上叠 [BorderSide]，否则表头三态勾选会显得框线加粗。
    side: const BorderSide(color: Color(0xFFCBD5E1), width: 1),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(4)),
    ),
    fillColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      if (states.contains(WidgetState.disabled)) {
        return const Color(0xFFE2E8F0);
      }
      if (states.contains(WidgetState.selected)) {
        return active;
      }
      return Colors.white;
    }),
    checkColor: const WidgetStatePropertyAll<Color>(Colors.white),
    overlayColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
      if (states.contains(WidgetState.hovered)) {
        return active.withValues(alpha: 0.10);
      }
      if (states.contains(WidgetState.pressed)) {
        return active.withValues(alpha: 0.16);
      }
      return null;
    }),
  );
}

/// 将 [Checkbox] 置于统一宽度轨道并居中，与冻结表 / 底栏对齐。
Widget workbenchListCheckboxRail(
  BuildContext context, {
  required Widget checkbox,
  Color? activeFillColor,
  double? height,
}) {
  return SizedBox(
    width: kWorkbenchCheckboxRailWidth,
    height: height,
    child: Center(
      child: CheckboxTheme(
        data: workbenchListCheckboxThemeData(
          context,
          activeFillColor: activeFillColor,
        ),
        child: checkbox,
      ),
    ),
  );
}

/// 工作台搜索条、关键词行与「查询」等主按钮统一行高。
/// 须大于 [kWorkbenchToolbarIconExtent]，排序/列配置图标外包 [SizedBox] 可垂直居中。
/// 与 [AppConstants.workbenchFilledButtonHeight] 一致。
const double kWorkbenchSearchFieldHeight = 36;

/// 与 [kWorkbenchSearchFieldHeight]、配置区字号 14 / line height 1.35 配套。
const EdgeInsets kWorkbenchSearchFieldContentPadding =
    EdgeInsets.symmetric(horizontal: 14, vertical: 12);

/// 与 [kWorkbenchSearchFieldContentPadding] 同水平边距；垂直各减 1px，抵消
/// [DropdownButtonFormField] 相对 [TextField] 多出的约 2px 视觉高度。
const EdgeInsets kWorkbenchDropdownFieldContentPadding =
    EdgeInsets.symmetric(horizontal: 14, vertical: 11);

/// 工作台搜索区输入底色（与全站白底一致，描边仍用 [kWorkbenchSearchFieldBorderColor]）。
const Color kWorkbenchSearchFieldFillColor = Colors.white;

/// 默认描边（浅灰蓝，与链接路由/页面信息搜索区一致）。
const Color kWorkbenchSearchFieldBorderColor = Color(0xFFD6DEEB);

/// 聚焦描边（与链接路由搜索区一致）。
const Color kWorkbenchSearchFieldFocusedBorderColor = Color(0xFF2563EB);

/// 占位/提示文字（浅灰蓝，与链接路由搜索区一致）。
const Color kWorkbenchSearchFieldHintColor = Color(0xFF94A3B8);

/// 搜索框 [suffixIcon] 清空：去掉 M3 默认灰圆叠层，固定小号点击区。
Widget workbenchSearchClearIconButton({
  required VoidCallback onPressed,
  String tooltip = '清空',
}) {
  return IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: const Icon(Icons.close,
        size: 15, color: kWorkbenchSearchFieldHintColor),
    style: IconButton.styleFrom(
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const Size(22, 22),
      fixedSize: const Size(22, 22),
      visualDensity: VisualDensity.compact,
      splashFactory: NoSplash.splashFactory,
      overlayColor: Colors.transparent,
    ),
  );
}

/// 与 [WorkbenchUnderlineKeywordBar.inputWidth]、[kWorkbenchKeywordFieldWidth] 一致。
const double kWorkbenchSearchInputWidth = kWorkbenchKeywordFieldWidth;

/// 与 [WorkbenchUnderlineKeywordBar.gapBeforeQuery] 一致（输入与「查询」按钮间距）。
const double kWorkbenchSearchGapBeforeQuery = 6;

/// 文本库 / 模板库 / 页面信息 / 任务管理等「按字段」下拉统一宽度（含「分类关键词」等较长文案）。
const double kWorkbenchSearchFieldDropdownWidth = 120;

/// 与 [WorkbenchUnderlineKeywordBar] 内「查询」一致的渐变按钮，给定 [height] 铺满竖向。
class WorkbenchGradientQueryButton extends StatelessWidget {
  const WorkbenchGradientQueryButton({
    super.key,
    required this.height,
    required this.onTap,
    this.tooltip = '查询',
  });

  final double height;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final BorderRadius r = BorderRadius.circular(4);
    final double h = height;
    return SizedBox(
      height: h,
      child: ClipRRect(
        borderRadius: r,
        child: Tooltip(
          message: tooltip,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: r,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFF8684F6),
                      Color(0xFF7485F5),
                      Color(0xFF5269F3),
                    ],
                  ),
                ),
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: h >= 30 ? 10 : 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.search,
                          size: h >= 40
                              ? 17
                              : (h >= 31 ? 16 : (h >= 28 ? 15 : 14)),
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '查询',
                          style: TextStyle(
                            fontSize: h >= 40 ? 13 : (h >= 30 ? 12 : 11),
                            height: 1.05,
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 与链接路由表格区一致：半透明白遮罩 + 居中进度圈（列表异步操作时使用）。
class WorkbenchListTableBusyOverlay extends StatelessWidget {
  const WorkbenchListTableBusyOverlay({
    super.key,
    this.progressColor,
  });

  /// 为 null 时用 [ColorScheme.primary]。
  final Color? progressColor;

  @override
  Widget build(BuildContext context) {
    final Color spin = progressColor ?? Theme.of(context).colorScheme.primary;
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0xA6FFFFFF),
        child: Center(
          child: SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: spin,
            ),
          ),
        ),
      ),
    );
  }
}

class WorkbenchToolbarIconShell extends StatelessWidget {
  const WorkbenchToolbarIconShell({
    super.key,
    this.extent = kWorkbenchToolbarIconExtent,
    required this.child,

    /// 为 null 时使用主题主色 [ColorScheme.primary] 描边。
    this.outlineColor,
  });

  /// 宽高均为 [extent] 的圆角方壳。
  final double extent;

  final Widget child;
  final Color? outlineColor;

  @override
  Widget build(BuildContext context) {
    final Color borderColor =
        outlineColor ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: extent,
      height: extent,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Center(child: child),
    );
  }
}

class WorkbenchColumnConfigIconButton extends StatelessWidget {
  const WorkbenchColumnConfigIconButton({
    super.key,
    required this.onPressed,
    this.tooltip = '自定义显示列',

    /// 图标壳与字形颜色；为 null 时用主题主色 [ColorScheme.primary]。
    this.iconOutlineColor,
  });

  final VoidCallback onPressed;
  final String tooltip;
  final Color? iconOutlineColor;

  @override
  Widget build(BuildContext context) {
    final Color outline =
        iconOutlineColor ?? Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: tooltip,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(4),
          splashFactory: NoSplash.splashFactory,
          overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
          child: WorkbenchToolbarIconShell(
            outlineColor: outline,
            child: CustomPaint(
              size: const Size.square(kWorkbenchToolbarIconExtent * 0.5),
              painter: WorkbenchListConfigGlyphPainter(color: outline),
            ),
          ),
        ),
      ),
    );
  }
}

class WorkbenchSortOrderMenuButton extends StatelessWidget {
  const WorkbenchSortOrderMenuButton({
    super.key,
    required this.sortDesc,
    required this.onOrderSelected,
    this.tooltip = '排序（创建时间）',

    /// 图标壳描边与图标颜色；为 null 时用主题主色 [ColorScheme.primary]。
    this.iconOutlineColor,
  });

  final bool sortDesc;
  final ValueChanged<String> onOrderSelected;
  final String tooltip;
  final Color? iconOutlineColor;

  @override
  Widget build(BuildContext context) {
    final Color outline =
        iconOutlineColor ?? Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: tooltip,
      child: Theme(
        data: Theme.of(context).copyWith(
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            offset: const Offset(0, kWorkbenchToolbarIconExtent + 4),
            color: Colors.white,
            surfaceTintColor: Colors.white,
            tooltip: '',
            onSelected: onOrderSelected,
            itemBuilder: (BuildContext context) {
              return <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'ASC',
                  child: Row(
                    children: <Widget>[
                      if (!sortDesc)
                        Icon(
                          Icons.check,
                          size: 18,
                          color: outline,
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
                        Icon(
                          Icons.check,
                          size: 18,
                          color: outline,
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
            child: WorkbenchToolbarIconShell(
              outlineColor: outline,
              child: Icon(
                sortDesc ? Icons.south : Icons.north,
                size: 18,
                color: outline,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 与 [WorkbenchSortOrderMenuButton] 同壳尺寸：图标 + 下拉，用于「全部类型」等索引选项（0 表示全部）。
class WorkbenchIndexOptionMenuButton extends StatelessWidget {
  const WorkbenchIndexOptionMenuButton({
    super.key,
    required this.tooltip,
    required this.allLabel,
    required this.optionLabels,
    required this.selectedIndex,
    required this.onSelectedIndex,
    this.icon = Icons.filter_list,
    this.accentColor = const Color(0xFF2563EB),

    /// 图标壳描边；为 null 时用 [ColorScheme.primary]。
    this.iconOutlineColor,

    /// 与 [optionLabels] 等长；每项左侧色点；为 null 时不显示。
    this.optionDotColors,
  }) : assert(
          optionDotColors == null ||
              optionDotColors.length == optionLabels.length,
          'optionDotColors 须与 optionLabels 等长',
        );

  final String tooltip;
  final String allLabel;
  final List<String> optionLabels;
  final int selectedIndex;
  final ValueChanged<int> onSelectedIndex;
  final IconData icon;
  final Color accentColor;
  final Color? iconOutlineColor;
  final List<Color>? optionDotColors;

  @override
  Widget build(BuildContext context) {
    final Color outline =
        iconOutlineColor ?? Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: tooltip,
      child: Theme(
        data: Theme.of(context).copyWith(
          splashFactory: NoSplash.splashFactory,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          hoverColor: Colors.transparent,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: PopupMenuButton<int>(
            padding: EdgeInsets.zero,
            offset: const Offset(0, kWorkbenchToolbarIconExtent + 4),
            color: Colors.white,
            surfaceTintColor: Colors.white,
            tooltip: '',
            onSelected: onSelectedIndex,
            itemBuilder: (BuildContext context) {
              return <PopupMenuEntry<int>>[
                PopupMenuItem<int>(
                  value: 0,
                  child: Row(
                    children: <Widget>[
                      if (selectedIndex == 0)
                        Icon(Icons.check, size: 18, color: accentColor)
                      else
                        const SizedBox(width: 18),
                      const SizedBox(width: 8),
                      Text(allLabel),
                    ],
                  ),
                ),
                for (int i = 0; i < optionLabels.length; i++)
                  PopupMenuItem<int>(
                    value: i + 1,
                    child: Row(
                      children: <Widget>[
                        if (selectedIndex == i + 1)
                          Icon(Icons.check, size: 18, color: accentColor)
                        else
                          const SizedBox(width: 18),
                        const SizedBox(width: 8),
                        if (optionDotColors != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: optionDotColors![i],
                              ),
                            ),
                          ),
                        Text(optionLabels[i]),
                      ],
                    ),
                  ),
              ];
            },
            child: WorkbenchToolbarIconShell(
              outlineColor: outline,
              child: Icon(icon, size: 18, color: accentColor),
            ),
          ),
        ),
      ),
    );
  }
}

class WorkbenchColumnConfigDialog extends StatefulWidget {
  const WorkbenchColumnConfigDialog({
    super.key,
    required this.columns,
    required this.initialOrder,
    required this.initialVisible,
  });

  final List<DynamicColumnDef> columns;
  final List<String> initialOrder;
  final Map<String, bool> initialVisible;

  @override
  State<WorkbenchColumnConfigDialog> createState() =>
      _WorkbenchColumnConfigDialogState();
}

class _WorkbenchColumnConfigDialogState
    extends State<WorkbenchColumnConfigDialog> {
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
                    final Color primary = Theme.of(context).colorScheme.primary;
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
                              activeColor: primary,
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
                      style: FilledButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        minimumSize: const Size(
                          0,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        maximumSize: Size(
                          double.infinity,
                          AppConstants.workbenchFilledButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 0,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () {
                        Navigator.of(context).pop(
                          WorkbenchColumnConfigResult(_order, _vis),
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

/// 与链接路由查询区一致：关键词 + 清空 + 查询。
class WorkbenchKeywordFilterRow extends StatefulWidget {
  const WorkbenchKeywordFilterRow({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onQuery,
    this.fieldWidth = kWorkbenchSearchInputWidth,
    this.searchFields = const <WorkbenchSearchField>[],
    this.selectedField,
    this.onFieldChanged,
    this.onClear,
    this.fieldSelectorWidth = kWorkbenchSearchFieldDropdownWidth,
    this.fieldHeight = kWorkbenchSearchFieldHeight,

    /// 为 true 时：关键词、清空、查询同一行，查询为普通 [FilledButton] 紧邻输入框（不占满行宽）。
    this.inlineQuery = false,

    /// [inlineQuery] 为 true 时查询按钮最小宽度，默认 88；任务管理等页可改小。
    this.inlineQueryButtonMinWidth = 88,
  });

  final TextEditingController controller;
  final String hintText;
  final VoidCallback onQuery;
  final double fieldWidth;
  final List<WorkbenchSearchField> searchFields;
  final String? selectedField;
  final ValueChanged<String?>? onFieldChanged;
  final VoidCallback? onClear;
  final double fieldSelectorWidth;

  /// 与 [WorkbenchUnderlineKeywordBar.fieldHeight]、[kWorkbenchSearchFieldHeight] 对齐。
  final double fieldHeight;

  /// 查询按钮与输入框同一行（见 [TextLibraryShowcasePage]）。
  final bool inlineQuery;

  /// [inlineQuery] 为 true 时查询按钮 [FilledButton] 的 `minimumSize.width`。
  final double inlineQueryButtonMinWidth;

  @override
  State<WorkbenchKeywordFilterRow> createState() =>
      _WorkbenchKeywordFilterRowState();
}

class _WorkbenchKeywordFilterRowState extends State<WorkbenchKeywordFilterRow> {
  final FocusNode _fieldSelectorFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
    _fieldSelectorFocus.addListener(_onText);
  }

  @override
  void didUpdateWidget(WorkbenchKeywordFilterRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    _fieldSelectorFocus.removeListener(_onText);
    _fieldSelectorFocus.dispose();
    super.dispose();
  }

  void _onText() {
    setState(() {});
  }

  InputDecoration _keywordInputDecoration(
    double h, {
    bool showSuffixClear = true,
  }) {
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: kWorkbenchSearchFieldFillColor,
      hintText: widget.hintText,
      hintStyle: const TextStyle(
        fontSize: 14,
        height: 1.35,
        color: kWorkbenchSearchFieldHintColor,
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 12,
      ),
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: kWorkbenchSearchFieldBorderColor),
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: kWorkbenchSearchFieldBorderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
      ),
      suffixIcon: !showSuffixClear || widget.controller.text.isEmpty
          ? null
          : workbenchSearchClearIconButton(
              tooltip: '清空',
              onPressed: () {
                widget.controller.clear();
                setState(() {});
              },
            ),
    );
  }

  Widget _buildInlineQueryRow(
    BuildContext context, {
    required bool hasFieldSelector,
    required String? fieldValue,
    required double h,
  }) {
    // 行内模式：不展示输入框内右侧清空图标，也不展示「清空」按钮。
    final InputDecoration textFieldDecoration =
        _keywordInputDecoration(h, showSuffixClear: false);
    // 与 AppTheme.light 主色一致，避免局部 Theme 未继承完整 ColorScheme 时查询钮偏灰。
    final Color kQueryPrimary = Theme.of(context).colorScheme.primary;

    final Widget queryBtn = SizedBox(
      height: h,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: kQueryPrimary,
          foregroundColor: Colors.white,
          minimumSize: Size(widget.inlineQueryButtonMinWidth, h),
          maximumSize: Size(math.max(widget.inlineQueryButtonMinWidth, 120), h),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        onPressed: widget.onQuery,
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.search, size: 18),
            SizedBox(width: 6),
            Text('查询', style: TextStyle(fontSize: 14)),
          ],
        ),
      ),
    );

    final Widget dropdownField = SizedBox(
      width: widget.fieldSelectorWidth,
      height: h,
      child: DropdownButtonFormField<String>(
        focusNode: _fieldSelectorFocus,
        isExpanded: true,
        initialValue: fieldValue,
        style: const TextStyle(
          fontSize: 14,
          height: 1.35,
          color: Color(0xFF0F172A),
        ),
        decoration: InputDecoration(
          hintText: '字段',
          isDense: true,
          filled: true,
          fillColor: kWorkbenchSearchFieldFillColor,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 9,
          ),
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(4)),
            borderSide: BorderSide(color: kWorkbenchSearchFieldBorderColor),
          ),
          enabledBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(4)),
            borderSide: BorderSide(color: kWorkbenchSearchFieldBorderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(Radius.circular(4)),
            borderSide:
                BorderSide(color: Theme.of(context).colorScheme.primary),
          ),
        ),
        items: widget.searchFields
            .map(
              (WorkbenchSearchField item) => DropdownMenuItem<String>(
                value: item.key,
                child: Text(item.label),
              ),
            )
            .toList(),
        onChanged: widget.onFieldChanged,
      ),
    );

    final Widget keywordField = SizedBox(
      width: widget.fieldWidth,
      height: h,
      child: TextField(
        controller: widget.controller,
        style: const TextStyle(fontSize: 14, height: 1.35),
        textAlignVertical: TextAlignVertical.center,
        decoration: textFieldDecoration,
        onSubmitted: (_) => widget.onQuery(),
        onChanged: (_) => setState(() {}),
      ),
    );

    final Widget keywordFields = hasFieldSelector
        ? Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              dropdownField,
              const SizedBox(width: 12),
              keywordField,
            ],
          )
        : keywordField;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        keywordFields,
        const SizedBox(width: 10),
        queryBtn,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasFieldSelector = widget.searchFields.isNotEmpty;
    final String? fieldValue = widget.selectedField;
    final double h = widget.fieldHeight;

    if (widget.inlineQuery) {
      return _buildInlineQueryRow(
        context,
        hasFieldSelector: hasFieldSelector,
        fieldValue: fieldValue,
        h: h,
      );
    }

    final InputDecoration textFieldDecoration = _keywordInputDecoration(h);

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (hasFieldSelector)
          SizedBox(
            height: h,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: widget.fieldSelectorWidth,
                  height: h,
                  child: DropdownButtonFormField<String>(
                    focusNode: _fieldSelectorFocus,
                    isExpanded: true,
                    initialValue: fieldValue,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      color: Color(0xFF0F172A),
                    ),
                    decoration: InputDecoration(
                      hintText: '字段',
                      isDense: true,
                      filled: true,
                      fillColor: kWorkbenchSearchFieldFillColor,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 0,
                      ),
                      border: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                        borderSide:
                            BorderSide(color: kWorkbenchSearchFieldBorderColor),
                      ),
                      enabledBorder: const OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(4)),
                        borderSide:
                            BorderSide(color: kWorkbenchSearchFieldBorderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius:
                            const BorderRadius.all(Radius.circular(4)),
                        borderSide: BorderSide(
                            color: Theme.of(context).colorScheme.primary),
                      ),
                    ),
                    items: widget.searchFields
                        .map(
                          (item) => DropdownMenuItem<String>(
                            value: item.key,
                            child: Text(item.label),
                          ),
                        )
                        .toList(),
                    onChanged: widget.onFieldChanged,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: widget.fieldWidth,
                  height: h,
                  child: TextField(
                    controller: widget.controller,
                    style: const TextStyle(fontSize: 14, height: 1.35),
                    textAlignVertical: TextAlignVertical.center,
                    decoration: textFieldDecoration,
                    onSubmitted: (_) => widget.onQuery(),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          )
        else
          SizedBox(
            width: widget.fieldWidth,
            height: h,
            child: TextField(
              controller: widget.controller,
              style: const TextStyle(fontSize: 14, height: 1.35),
              textAlignVertical: TextAlignVertical.center,
              decoration: textFieldDecoration,
              onSubmitted: (_) => widget.onQuery(),
              onChanged: (_) => setState(() {}),
            ),
          ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: Size(0, h),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () {
            if (widget.onClear != null) {
              widget.onClear!();
            } else {
              widget.controller.clear();
            }
            setState(() {});
            widget.onQuery();
          },
          child: const Text('清空'),
        ),
        WorkbenchGradientQueryButton(
          height: h,
          onTap: widget.onQuery,
        ),
      ],
    );
  }
}

/// 动态列宽（与链接路由表格策略一致）。
double workbenchDynamicColumnWidth(DynamicColumnDef c) {
  final k = c.key.toLowerCase();
  if (k == 'id') {
    return 72;
  }
  if (k == 'link' || c.label.contains('链接')) {
    return 320;
  }
  if (k == 'root' || c.label.contains('根域名') || c.label.contains('根路径')) {
    return 160;
  }
  if (k == 'domain' || c.label.contains('域名')) {
    return 180;
  }
  if (k == 'status' || c.label.contains('状态')) {
    return 120;
  }
  if (k.contains('updated_at') || c.label.contains('更新时间')) {
    return 178;
  }
  return 160;
}

/// 与数据行斑马纹衔接的底部延伸填充色（最后一行下方空白区）。
Color _frozenTableBodyTrailingFillColor() => Colors.white;

/// 左侧可选勾选、中间横向滚动、右侧固定操作列（与链接路由表格布局一致）。
class FrozenDynamicSchemaTable extends StatefulWidget {
  const FrozenDynamicSchemaTable({
    super.key,
    required this.columns,
    required this.rows,
    this.showCheckboxColumn = false,
    this.selectedIds = const <int>{},
    this.onSelectAll,
    this.onRowSelectionChanged,
    required this.actionsColumnLabel,
    required this.actionsBuilder,
    this.rightColumnWidth = 112,
    this.horizontalScrollController,
    this.cellBuilder,
    this.showOuterBorder = true,
    this.headerHeight = LinkRouterTableStyle.headerHeight,
    this.rowHeight = LinkRouterTableStyle.dataRowHeight,
    this.cellHorizontalPadding = 8,
    this.columnWidthResolver,
    this.outerBorderRadius = 16,
    this.pinCheckboxColumn = true,

    /// 为 false 时左侧表头不显示「全选」勾选框（全选改由页脚等区域承载）。
    this.showHeaderSelectAllCheckbox = true,

    /// `false`：与链接路由主表一致——仅浅灰横线、无列间竖线；`true`：冻结表完整网格（含竖线）。
    this.showCellBorders = false,
    this.expandBodyToViewport = false,
    this.flatTableBackground = false,

    /// 勾选为选中态时的填充色；为 null 时用 [ThemeData.colorScheme.primary]。
    this.checkboxActiveFillColor,

    /// 若与 [bodyRowsGetter]、[bodySelectedIdsGetter] 同时提供，则仅数据区随 [notifyListeners] 重建，
    /// 列标题等表头仍由外层 [State] 仅在列配置等变更时重建（不可与 [expandBodyToViewport] 同用）。
    this.bodyListenable,
    this.bodyRowsGetter,
    this.bodySelectedIdsGetter,
  })  : assert(
          (bodyListenable == null &&
                  bodyRowsGetter == null &&
                  bodySelectedIdsGetter == null) ||
              (bodyListenable != null &&
                  bodyRowsGetter != null &&
                  bodySelectedIdsGetter != null),
          'bodyListenable / bodyRowsGetter / bodySelectedIdsGetter 须同时提供或同时省略',
        ),
        assert(
          bodyListenable == null || !expandBodyToViewport,
          'bodyListenable 与 expandBodyToViewport 不可同时为 true',
        );

  final List<DynamicColumnDef> columns;
  final List<Map<String, dynamic>> rows;
  final bool showCheckboxColumn;
  final Set<int> selectedIds;
  final void Function(bool? selected)? onSelectAll;
  final void Function(int id, bool? selected)? onRowSelectionChanged;
  final String actionsColumnLabel;
  final Widget Function(
      BuildContext context, int index, Map<String, dynamic> row) actionsBuilder;
  final double rightColumnWidth;
  final ScrollController? horizontalScrollController;
  final Widget Function(DynamicColumnDef column, Map<String, dynamic> row)?
      cellBuilder;
  final bool showOuterBorder;
  final double headerHeight;
  final double rowHeight;
  final double cellHorizontalPadding;
  final double Function(DynamicColumnDef column)? columnWidthResolver;
  final double outerBorderRadius;
  final bool pinCheckboxColumn;
  final bool showHeaderSelectAllCheckbox;

  /// `false`：仅横向浅线（与链接路由主表）；`true`：冻结列与中间区之间的竖线 + 行间线。
  final bool showCellBorders;

  /// 为 true 时表格主体在父级有高度上限时纵向至少撑满视口（少行时底部留白与末行斑马纹衔接）。
  final bool expandBodyToViewport;

  /// 为 true 时数据行与底部延伸区为白底、无斑马纹；表头为 [LinkRouterTableStyle.headingRowColor]。
  final bool flatTableBackground;
  final Color? checkboxActiveFillColor;

  /// 见构造函数说明。
  final Listenable? bodyListenable;
  final List<Map<String, dynamic>> Function()? bodyRowsGetter;
  final Set<int> Function()? bodySelectedIdsGetter;

  @override
  State<FrozenDynamicSchemaTable> createState() =>
      _FrozenDynamicSchemaTableState();
}

class _FrozenDynamicSchemaTableState extends State<FrozenDynamicSchemaTable> {
  late final ScrollController _hScroll =
      widget.horizontalScrollController ?? ScrollController();
  final ScrollController _vScroll = ScrollController();
  bool _ownScroll = false;

  @override
  void initState() {
    super.initState();
    _ownScroll = widget.horizontalScrollController == null;
  }

  @override
  void dispose() {
    if (_ownScroll) {
      _hScroll.dispose();
    }
    _vScroll.dispose();
    super.dispose();
  }

  Widget _defaultCell(DynamicColumnDef c, Map<String, dynamic> row) {
    return DynamicSchemaTableCell(column: c, row: row);
  }

  double _colWidth(DynamicColumnDef c) {
    final resolver = widget.columnWidthResolver;
    if (resolver != null) {
      return resolver(c);
    }
    return workbenchDynamicColumnWidth(c);
  }

  Widget _checkboxRail(
    BuildContext context, {
    double? height,
    required Widget checkbox,
  }) {
    return workbenchListCheckboxRail(
      context,
      height: height,
      activeFillColor: widget.checkboxActiveFillColor,
      checkbox: checkbox,
    );
  }

  /// 数据随 [bodyListenable] 局部重建；列标题等保持在父级 [build] 中不随数据 notify 重建。
  Widget _isolatedScrollContents(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final double leftWidth = kWorkbenchCheckboxRailWidth;
    final double rightW = widget.rightColumnWidth;
    final double headerHeight = widget.headerHeight;
    final double rowHeight = widget.rowHeight;
    final bool fullGrid = widget.showCellBorders;
    const BorderSide hRule = BorderSide(
      color: LinkRouterTableStyle.cellDividerColor,
      width: LinkRouterTableStyle.rowDividerThickness,
    );
    const Color dividerColor = LinkRouterTableStyle.cellDividerColor;
    const Color headBg = LinkRouterTableStyle.headingRowColor;
    const Color rowEven = Colors.white;
    const Color rowOdd = Colors.white;
    final bool pinCheckbox =
        widget.showCheckboxColumn && widget.pinCheckboxColumn;
    final bool showInlineCheckbox =
        widget.showCheckboxColumn && !widget.pinCheckboxColumn;
    final double middleViewportWidth = math.max(
      0,
      constraints.maxWidth - (pinCheckbox ? leftWidth : 0) - rightW,
    );
    final double middleNaturalWidth = widget.columns.fold<double>(
      0,
      (double sum, DynamicColumnDef col) => sum + _colWidth(col),
    );
    final double middleContentWidth = math.max(
      middleNaturalWidth + (showInlineCheckbox ? leftWidth : 0),
      middleViewportWidth,
    );
    final Listenable listenable = widget.bodyListenable!;

    Widget headerTriCheckbox(
      BuildContext ctx,
      List<Map<String, dynamic>> rows,
      Set<int> ids,
    ) {
      final bool allSel = widget.showCheckboxColumn &&
          rows.isNotEmpty &&
          rows.every((Map<String, dynamic> row) {
            final int? id = row['id'] as int?;
            return id != null && ids.contains(id);
          });
      final bool partSel =
          widget.showCheckboxColumn && ids.isNotEmpty && !allSel;
      return _checkboxRail(
        ctx,
        height: headerHeight,
        checkbox: Checkbox(
          tristate: true,
          value: allSel ? true : (partSel ? null : false),
          onChanged: widget.onSelectAll,
        ),
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (pinCheckbox)
            SizedBox(
              width: leftWidth,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    height: headerHeight,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: headBg,
                      border: fullGrid
                          ? Border(
                              right: BorderSide(color: dividerColor),
                              bottom: BorderSide(color: dividerColor),
                            )
                          : Border(bottom: hRule),
                    ),
                    child: widget.showHeaderSelectAllCheckbox
                        ? ListenableBuilder(
                            listenable: listenable,
                            builder: (BuildContext c, Widget? _) {
                              return headerTriCheckbox(
                                c,
                                widget.bodyRowsGetter!(),
                                widget.bodySelectedIdsGetter!(),
                              );
                            },
                          )
                        : const SizedBox.shrink(),
                  ),
                  ListenableBuilder(
                    listenable: listenable,
                    builder: (BuildContext c, Widget? _) {
                      final List<Map<String, dynamic>> rows =
                          widget.bodyRowsGetter!();
                      final Set<int> ids = widget.bodySelectedIdsGetter!();
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (var i = 0; i < rows.length; i++)
                            Container(
                              height: rowHeight,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: i.isEven ? rowEven : rowOdd,
                                border: fullGrid
                                    ? Border(
                                        right: BorderSide(color: dividerColor),
                                        bottom: BorderSide(color: dividerColor),
                                      )
                                    : Border(bottom: hRule),
                              ),
                              child: _checkboxRail(
                                context,
                                height: rowHeight,
                                checkbox: Checkbox(
                                  value: ids.contains(rows[i]['id'] as int?),
                                  onChanged: (bool? value) {
                                    final int? id = rows[i]['id'] as int?;
                                    if (id == null ||
                                        widget.onRowSelectionChanged == null) {
                                      return;
                                    }
                                    widget.onRowSelectionChanged!(id, value);
                                  },
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          SizedBox(
            width: middleViewportWidth,
            child: ScrollConfiguration(
              behavior: _workbenchDesktopDragScrollBehavior,
              child: Scrollbar(
                controller: _hScroll,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _hScroll,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: middleContentWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          height: headerHeight,
                          decoration: BoxDecoration(
                            color: headBg,
                            border: fullGrid ? null : Border(bottom: hRule),
                          ),
                          child: Row(
                            children: <Widget>[
                              if (showInlineCheckbox)
                                SizedBox(
                                  width: leftWidth,
                                  child: Align(
                                    alignment: Alignment.center,
                                    child: ListenableBuilder(
                                      listenable: listenable,
                                      builder: (BuildContext c, Widget? _) {
                                        return headerTriCheckbox(
                                          c,
                                          widget.bodyRowsGetter!(),
                                          widget.bodySelectedIdsGetter!(),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                              for (final DynamicColumnDef c in widget.columns)
                                SizedBox(
                                  width: _colWidth(c),
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: widget.cellHorizontalPadding,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        c.label,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: LinkRouterTableStyle
                                            .headingTextStyle,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        ListenableBuilder(
                          listenable: listenable,
                          builder: (BuildContext c, Widget? _) {
                            final List<Map<String, dynamic>> rows =
                                widget.bodyRowsGetter!();
                            final Set<int> ids =
                                widget.bodySelectedIdsGetter!();
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                for (var i = 0; i < rows.length; i++)
                                  Container(
                                    height: rowHeight,
                                    decoration: BoxDecoration(
                                      color: i.isEven ? rowEven : rowOdd,
                                      border: fullGrid
                                          ? Border(
                                              top: BorderSide(
                                                color: dividerColor,
                                              ),
                                            )
                                          : Border(bottom: hRule),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        if (showInlineCheckbox)
                                          SizedBox(
                                            width: leftWidth,
                                            child: Align(
                                              alignment: Alignment.center,
                                              child: _checkboxRail(
                                                c,
                                                height: rowHeight,
                                                checkbox: Checkbox(
                                                  value: ids.contains(
                                                    rows[i]['id'] as int?,
                                                  ),
                                                  onChanged: (bool? value) {
                                                    final int? id =
                                                        rows[i]['id'] as int?;
                                                    if (id == null ||
                                                        widget.onRowSelectionChanged ==
                                                            null) {
                                                      return;
                                                    }
                                                    widget
                                                        .onRowSelectionChanged!(
                                                      id,
                                                      value,
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                          ),
                                        for (final DynamicColumnDef c
                                            in widget.columns)
                                          SizedBox(
                                            width: _colWidth(c),
                                            child: Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: widget
                                                    .cellHorizontalPadding,
                                              ),
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: (widget.cellBuilder ??
                                                    _defaultCell)(c, rows[i]),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: rightW,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  height: headerHeight,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: headBg,
                    border: fullGrid
                        ? Border(
                            left: BorderSide(color: dividerColor),
                            bottom: BorderSide(color: dividerColor),
                          )
                        : Border(bottom: hRule),
                  ),
                  child: Text(
                    widget.actionsColumnLabel,
                    style: LinkRouterTableStyle.headingTextStyle,
                  ),
                ),
                ListenableBuilder(
                  listenable: listenable,
                  builder: (BuildContext c, Widget? _) {
                    final List<Map<String, dynamic>> rows =
                        widget.bodyRowsGetter!();
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (var i = 0; i < rows.length; i++)
                          Container(
                            height: rowHeight,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: i.isEven ? rowEven : rowOdd,
                              border: fullGrid
                                  ? Border(
                                      left: BorderSide(color: dividerColor),
                                      bottom: BorderSide(color: dividerColor),
                                    )
                                  : Border(bottom: hRule),
                            ),
                            child: widget.actionsBuilder(c, i, rows[i]),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double leftWidth = kWorkbenchCheckboxRailWidth;
    final double rightW = widget.rightColumnWidth;
    final double headerHeight = widget.headerHeight;
    final double rowHeight = widget.rowHeight;
    final bool fullGrid = widget.showCellBorders;
    const BorderSide hRule = BorderSide(
      color: LinkRouterTableStyle.cellDividerColor,
      width: LinkRouterTableStyle.rowDividerThickness,
    );
    const Color dividerColor = LinkRouterTableStyle.cellDividerColor;
    const Color headBg = LinkRouterTableStyle.headingRowColor;
    const Color rowEven = Colors.white;
    const Color rowOdd = Colors.white;
    final Color trailingFill = widget.flatTableBackground
        ? Colors.white
        : _frozenTableBodyTrailingFillColor();

    final bool pinCheckbox =
        widget.showCheckboxColumn && widget.pinCheckboxColumn;
    final bool showInlineCheckbox =
        widget.showCheckboxColumn && !widget.pinCheckboxColumn;
    final bool bodyIsolate = widget.bodyListenable != null;
    final bool allSelected = !bodyIsolate &&
        widget.showCheckboxColumn &&
        widget.rows.isNotEmpty &&
        widget.rows.every((Map<String, dynamic> row) {
          final id = row['id'] as int?;
          return id != null && widget.selectedIds.contains(id);
        });
    final bool partiallySelected = !bodyIsolate &&
        widget.showCheckboxColumn &&
        widget.selectedIds.isNotEmpty &&
        !allSelected;

    final double middleNaturalWidth = widget.columns.fold<double>(
        0, (double sum, DynamicColumnDef col) => sum + _colWidth(col));

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double middleViewportWidth = math.max(
          0,
          constraints.maxWidth - (pinCheckbox ? leftWidth : 0) - rightW,
        );
        final double middleContentWidth = math.max(
          middleNaturalWidth + (showInlineCheckbox ? leftWidth : 0),
          middleViewportWidth,
        );

        final double tableBodyContentHeight =
            headerHeight + rowHeight * widget.rows.length;
        final bool stretch = widget.expandBodyToViewport &&
            constraints.hasBoundedHeight &&
            constraints.maxHeight > 0;
        // 仅用 minHeight 时纵向 max 为无限，Row 子级 Column 里的 [Expanded] 会按无限高度展开，导致外层 Column 溢出。
        // 用确定高度包住 Row，使「少行撑满视口 / 多行可滚动」且布局有界。
        final double outerRowHeight = stretch
            ? math.max(tableBodyContentHeight, constraints.maxHeight)
            : tableBodyContentHeight;

        return AdminTableSurface(
          showBorder: widget.showOuterBorder,
          borderRadius: widget.outerBorderRadius,
          child: ScrollConfiguration(
            behavior: _workbenchDesktopDragScrollBehavior,
            child: Scrollbar(
              controller: _vScroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _vScroll,
                child: bodyIsolate
                    ? _isolatedScrollContents(context, constraints)
                    : SizedBox(
                        height: outerRowHeight,
                        child: Row(
                          crossAxisAlignment: stretch
                              ? CrossAxisAlignment.stretch
                              : CrossAxisAlignment.start,
                          children: <Widget>[
                            if (pinCheckbox)
                              SizedBox(
                                width: leftWidth,
                                child: Column(
                                  children: <Widget>[
                                    Container(
                                      height: headerHeight,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: headBg,
                                        border: fullGrid
                                            ? Border(
                                                right: BorderSide(
                                                    color: dividerColor),
                                                bottom: BorderSide(
                                                    color: dividerColor),
                                              )
                                            : Border(bottom: hRule),
                                      ),
                                      child: widget.showHeaderSelectAllCheckbox
                                          ? _checkboxRail(
                                              context,
                                              height: headerHeight,
                                              checkbox: Checkbox(
                                                tristate: true,
                                                value: allSelected
                                                    ? true
                                                    : (partiallySelected
                                                        ? null
                                                        : false),
                                                onChanged: widget.onSelectAll,
                                              ),
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                    for (var i = 0; i < widget.rows.length; i++)
                                      Container(
                                        height: rowHeight,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: i.isEven ? rowEven : rowOdd,
                                          border: fullGrid
                                              ? Border(
                                                  right: BorderSide(
                                                      color: dividerColor),
                                                  bottom: BorderSide(
                                                      color: dividerColor),
                                                )
                                              : Border(bottom: hRule),
                                        ),
                                        child: _checkboxRail(
                                          context,
                                          height: rowHeight,
                                          checkbox: Checkbox(
                                            value: widget.selectedIds.contains(
                                                widget.rows[i]['id'] as int?),
                                            onChanged: (bool? value) {
                                              final id =
                                                  widget.rows[i]['id'] as int?;
                                              if (id == null ||
                                                  widget.onRowSelectionChanged ==
                                                      null) {
                                                return;
                                              }
                                              widget.onRowSelectionChanged!(
                                                  id, value);
                                            },
                                          ),
                                        ),
                                      ),
                                    if (stretch)
                                      Expanded(
                                        child: ColoredBox(
                                          color: trailingFill,
                                          child: const SizedBox.expand(),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            SizedBox(
                              width: middleViewportWidth,
                              child: ScrollConfiguration(
                                behavior: _workbenchDesktopDragScrollBehavior,
                                child: Scrollbar(
                                  controller: _hScroll,
                                  thumbVisibility: true,
                                  child: SingleChildScrollView(
                                    controller: _hScroll,
                                    scrollDirection: Axis.horizontal,
                                    child: SizedBox(
                                      width: middleContentWidth,
                                      child: Column(
                                        children: <Widget>[
                                          Container(
                                            height: headerHeight,
                                            decoration: BoxDecoration(
                                              color: headBg,
                                              border: fullGrid
                                                  ? null
                                                  : Border(bottom: hRule),
                                            ),
                                            child: Row(
                                              children: <Widget>[
                                                if (showInlineCheckbox)
                                                  SizedBox(
                                                    width: leftWidth,
                                                    child: Align(
                                                      alignment:
                                                          Alignment.center,
                                                      child: _checkboxRail(
                                                        context,
                                                        height: headerHeight,
                                                        checkbox: Checkbox(
                                                          tristate: true,
                                                          value: allSelected
                                                              ? true
                                                              : (partiallySelected
                                                                  ? null
                                                                  : false),
                                                          onChanged: widget
                                                              .onSelectAll,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                for (final DynamicColumnDef c
                                                    in widget.columns)
                                                  SizedBox(
                                                    width: _colWidth(c),
                                                    child: Padding(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                        horizontal: widget
                                                            .cellHorizontalPadding,
                                                      ),
                                                      child: Align(
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Text(
                                                          c.label,
                                                          maxLines: 2,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: LinkRouterTableStyle
                                                              .headingTextStyle,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          for (var i = 0;
                                              i < widget.rows.length;
                                              i++)
                                            Container(
                                              height: rowHeight,
                                              decoration: BoxDecoration(
                                                color:
                                                    i.isEven ? rowEven : rowOdd,
                                                border: fullGrid
                                                    ? Border(
                                                        top: BorderSide(
                                                          color: dividerColor,
                                                        ),
                                                      )
                                                    : Border(bottom: hRule),
                                              ),
                                              child: Row(
                                                children: <Widget>[
                                                  if (showInlineCheckbox)
                                                    SizedBox(
                                                      width: leftWidth,
                                                      child: Align(
                                                        alignment:
                                                            Alignment.center,
                                                        child: _checkboxRail(
                                                          context,
                                                          height: rowHeight,
                                                          checkbox: Checkbox(
                                                            value: widget
                                                                .selectedIds
                                                                .contains(
                                                              widget.rows[i]
                                                                      ['id']
                                                                  as int?,
                                                            ),
                                                            onChanged:
                                                                (bool? value) {
                                                              final id =
                                                                  widget.rows[i]
                                                                          ['id']
                                                                      as int?;
                                                              if (id == null ||
                                                                  widget.onRowSelectionChanged ==
                                                                      null) {
                                                                return;
                                                              }
                                                              widget
                                                                  .onRowSelectionChanged!(
                                                                id,
                                                                value,
                                                              );
                                                            },
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  for (final DynamicColumnDef c
                                                      in widget.columns)
                                                    SizedBox(
                                                      width: _colWidth(c),
                                                      child: Padding(
                                                        padding: EdgeInsets
                                                            .symmetric(
                                                          horizontal: widget
                                                              .cellHorizontalPadding,
                                                        ),
                                                        child: Align(
                                                          alignment: Alignment
                                                              .centerLeft,
                                                          child: (widget
                                                                      .cellBuilder ??
                                                                  _defaultCell)(
                                                              c,
                                                              widget.rows[i]),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          if (stretch)
                                            Expanded(
                                              child: ColoredBox(
                                                color: trailingFill,
                                                child: const SizedBox.expand(),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: rightW,
                              child: Column(
                                children: <Widget>[
                                  Container(
                                    height: headerHeight,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: headBg,
                                      border: fullGrid
                                          ? Border(
                                              left: BorderSide(
                                                  color: dividerColor),
                                              bottom: BorderSide(
                                                  color: dividerColor),
                                            )
                                          : Border(bottom: hRule),
                                    ),
                                    child: Text(
                                      widget.actionsColumnLabel,
                                      style:
                                          LinkRouterTableStyle.headingTextStyle,
                                    ),
                                  ),
                                  for (var i = 0; i < widget.rows.length; i++)
                                    Container(
                                      height: rowHeight,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: i.isEven ? rowEven : rowOdd,
                                        border: fullGrid
                                            ? Border(
                                                left: BorderSide(
                                                    color: dividerColor),
                                                bottom: BorderSide(
                                                    color: dividerColor),
                                              )
                                            : Border(bottom: hRule),
                                      ),
                                      child: widget.actionsBuilder(
                                          context, i, widget.rows[i]),
                                    ),
                                  if (stretch)
                                    Expanded(
                                      child: ColoredBox(
                                        color: trailingFill,
                                        child: const SizedBox.expand(),
                                      ),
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
        );
      },
    );
  }
}
