import 'package:code_text_field/code_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/atom-one-light.dart';
import 'package:highlight/languages/xml.dart' as hl;

/// 浅色、XML/HTML 语法高亮的大段内容编辑区（站点内容、模板、页面 HTML 等）。
class HighlightHtmlCodeField extends StatelessWidget {
  const HighlightHtmlCodeField({
    super.key,
    required this.controller,
    this.readOnly = false,
    this.onChanged,
  });

  final CodeController controller;
  final bool readOnly;
  final void Function(String)? onChanged;

  static const TextStyle _baseTextStyle = TextStyle(
    fontSize: 14,
    height: 1.45,
    fontFamily: 'monospace',
  );

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFFFAFAFA),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: CodeTheme(
          data: CodeThemeData(
            styles: Map<String, TextStyle>.from(atomOneLightTheme),
          ),
          child: CodeField(
            controller: controller,
            expands: true,
            wrap: true,
            lineNumbers: true,
            readOnly: readOnly,
            onChanged: onChanged,
            textStyle: _baseTextStyle,
            padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
            background: const Color(0xFFFAFAFA),
          ),
        ),
      ),
    );
  }
}

/// 与 [HighlightHtmlCodeField] 配套的 [CodeController] 工厂（XML 高亮模式）。
CodeController createHighlightXmlCodeController({String text = ''}) {
  return CodeController(
    text: text,
    language: hl.xml,
  );
}
