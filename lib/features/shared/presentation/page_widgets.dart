import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../dashboard/presentation/admin_layout_scope.dart';

// ---------------------------------------------------------------------------
// 页面脚手架
// ---------------------------------------------------------------------------

/// 全后台统一页面外壳：顶栏（标题 + 操作按钮区）+ 主内容区。
///
/// 直接替换原 [business_pages.dart] 中的私有 `_AdminPageFrame`，
/// 提取为公共组件后可在任意模块复用。
class AdminPageFrame extends StatelessWidget {
  const AdminPageFrame({
    super.key,
    required this.title,
    required this.child,
    this.actions = const <Widget>[],
    this.titleFontSize,
    this.titleLeading,
    this.showHeader = true,
    this.headerBottomSpacing = AppConstants.titleToToolbarSpacing,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double? titleFontSize;

  /// 标题文字左侧可选区域（如返回按钮）。
  final Widget? titleLeading;
  final bool showHeader;
  final double headerBottomSpacing;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (showHeader) ...<Widget>[
            Padding(
              padding: EdgeInsets.only(
                left: AdminLayoutScope.pageHorizontalInsetOf(context),
                right: AdminLayoutScope.pageHorizontalInsetOf(context),
                top: 14,
                bottom: 0,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        if (titleLeading != null) titleLeading!,
                        if (titleLeading != null) const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.titleLarge?.copyWith(
                                      fontSize: titleFontSize,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.2,
                                      color: const Color(0xFF0F172A),
                                    ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (actions.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ),
            ),
            SizedBox(height: headerBottomSpacing),
          ],
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: AdminLayoutScope.pageHorizontalInsetOf(context),
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 卡片 / 标题
// ---------------------------------------------------------------------------

/// 工作台白底圆角卡片容器。
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(0, 18, 0, 18),
    this.borderRadius = 22,
  });

  final Widget child;
  final EdgeInsets padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: child,
    );
  }
}

/// 工作台分区标题行（粗体标题 + 可选尾部操作区）。
class SectionTitle extends StatelessWidget {
  const SectionTitle({
    super.key,
    required this.title,
    this.titleFontSize = 16,
    this.trailing,
  });

  final String title;
  final double titleFontSize;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: titleFontSize,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 状态标签 / 按钮
// ---------------------------------------------------------------------------

/// 语义色圆角状态标签（如「已完成」「失败」）。
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.text,
    required this.color,
  });

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 表单辅助
// ---------------------------------------------------------------------------

/// 带标题标签 + 可选 AI 生成按钮的字段容器。
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.aiAction,
  });

  final String label;
  final Widget child;
  final VoidCallback? aiAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            if (aiAction != null)
              FilledButton.tonalIcon(
                onPressed: aiAction,
                style: FilledButton.styleFrom(
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('AI 生成'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 代码编辑器 / 只读面板
// ---------------------------------------------------------------------------

/// 暗底或浅底多行内容编辑器（支持双向滚动；[darkSurface] 为 false 时用于表单内富文本/HTML）。
class CodeEditor extends StatefulWidget {
  const CodeEditor({
    super.key,
    required this.controller,
    this.minLines = 8,
    this.darkSurface = true,
  });

  final TextEditingController controller;
  final int minLines;

  /// true：深蓝底白字（提示词等）；false：浅底深字，横向占满容器（内容编辑区）。
  final bool darkSurface;

  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  late final ScrollController _horizontalScroll;
  late final ScrollController _verticalScroll;

  @override
  void initState() {
    super.initState();
    _horizontalScroll = ScrollController();
    _verticalScroll = ScrollController();
  }

  @override
  void dispose() {
    _horizontalScroll.dispose();
    _verticalScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double fallbackHeight = widget.minLines * 22.0 + 40;
        final double editorHeight =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
                ? constraints.maxHeight
                : fallbackHeight;
        final bool light = !widget.darkSurface;
        final double minContentWidth = light
            ? math.max(constraints.maxWidth, 200)
            : math.max(constraints.maxWidth * 2, 960);
        return ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: light ? const Color(0xFFFAFAFA) : const Color(0xFF0F172A),
              border: light
                  ? Border.all(color: const Color(0xFFE2E8F0))
                  : null,
            ),
            child: Scrollbar(
              controller: _horizontalScroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _horizontalScroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: minContentWidth,
                  height: editorHeight,
                  child: Scrollbar(
                    controller: _verticalScroll,
                    thumbVisibility: true,
                    child: TextField(
                      controller: widget.controller,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      scrollController: _verticalScroll,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(
                        fontFamily: light ? null : 'monospace',
                        color: light
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFE2E8F0),
                        fontSize: light ? 14 : 13,
                        height: 1.45,
                      ),
                      decoration: const InputDecoration(
                        filled: false,
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.fromLTRB(12, 12, 12, 12),
                      ),
                    ),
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

/// 暗底等宽字体只读代码展示面板（可选中复制）。
class ReadOnlyCodePanel extends StatelessWidget {
  const ReadOnlyCodePanel({
    super.key,
    required this.content,
    this.minHeight = 160,
  });

  final String content;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(4),
      ),
      child: SelectableText(
        content.trim().isEmpty ? '{}' : content,
        style: const TextStyle(
          color: Color(0xFFE2E8F0),
          fontFamily: 'monospace',
          fontSize: 12,
          height: 1.45,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 列表行
// ---------------------------------------------------------------------------

/// 只读字段行：标题 + 可选中文本。
class ReadOnlyListRow extends StatelessWidget {
  const ReadOnlyListRow({
    super.key,
    required this.title,
    required this.content,
  });

  final String title;
  final String content;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          SelectableText(content.trim().isEmpty ? '-' : content),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 错误提示卡片
// ---------------------------------------------------------------------------

/// 行内错误提示卡片（红色图标 + 错误文本）。
class ErrorCard extends StatelessWidget {
  const ErrorCard({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Row(
        children: <Widget>[
          const Icon(Icons.error_outline, color: Color(0xFFDC2626)),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 工具栏按钮
// ---------------------------------------------------------------------------

/// 工作台顶栏统一「刷新」描边按钮。
Widget workbenchHeaderRefreshButton(
  BuildContext context, {
  VoidCallback? onPressed,
}) {
  final Color primary = Theme.of(context).colorScheme.primary;
  return SizedBox(
    height: AppConstants.workbenchFilledButtonHeight,
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        disabledForegroundColor: const Color(0xFF94A3B8),
        side: BorderSide(color: primary, width: 1),
        backgroundColor: Colors.white,
        disabledBackgroundColor: Colors.white,
        minimumSize:
            const Size(0, AppConstants.workbenchFilledButtonHeight),
        maximumSize: const Size(
          double.infinity,
          AppConstants.workbenchFilledButtonHeight,
        ),
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      onPressed: onPressed,
      icon: Icon(Icons.refresh, size: 18, color: primary),
      label: Text(
        '刷新',
        style: TextStyle(
          color: primary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
