import 'package:flutter/services.dart';

/// 将纯文本写入系统剪贴板（非 Web 或回退路径）。
Future<bool> tryCopyPlainText(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    return false;
  }
}
