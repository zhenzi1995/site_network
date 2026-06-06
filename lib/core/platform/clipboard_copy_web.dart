// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;

import 'package:flutter/services.dart';

/// Web：先走 Flutter 剪贴板（HTTPS / localhost 下可用），失败时用 `execCommand` 降级
///（HTTP 等非安全上下文下 `navigator.clipboard` 不可用）。
Future<bool> tryCopyPlainText(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    return _copyViaExecCommand(text);
  }
}

bool _copyViaExecCommand(String text) {
  try {
    final html.TextAreaElement ta = html.TextAreaElement()
      ..value = text
      ..style.position = 'fixed'
      ..style.opacity = '0'
      ..style.pointerEvents = 'none'
      ..style.left = '0'
      ..style.top = '0'
      ..style.width = '1px'
      ..style.height = '1px'
      ..setAttribute('readonly', '');
    html.document.body?.append(ta);
    ta.focus();
    ta.select();
    ta.setSelectionRange(0, text.length);
    final bool ok = html.document.execCommand('copy');
    ta.remove();
    return ok;
  } catch (_) {
    return false;
  }
}
