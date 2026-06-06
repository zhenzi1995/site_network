import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../presentation/app_dialogs.dart';
import 'open_plain_text_export_stub.dart'
    if (dart.library.html) 'open_plain_text_export_web.dart' as export_impl;

/// Web：新标签页打开纯文本；桌面/移动：弹窗展示可复制内容。
Future<void> openPlainTextExport(
  BuildContext context,
  String text, {
  String dialogTitle = '导出内容',
}) async {
  final content = text.trim().isEmpty ? '（无内容）' : text;
  if (kIsWeb) {
    export_impl.openPlainTextInNewTab(content);
    return;
  }
  if (!context.mounted) {
    return;
  }
  await showAppDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(dialogTitle),
      content: SizedBox(
        width: 640,
        height: 420,
        child: SingleChildScrollView(
          child: SelectableText(
            content,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4),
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
}
