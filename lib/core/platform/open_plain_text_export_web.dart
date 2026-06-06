// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// 浏览器新标签页展示纯文本（下载/预览由浏览器决定）。
void openPlainTextInNewTab(String text) {
  final blob = html.Blob(<String>[text], 'text/plain;charset=utf-8');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
  Future<void>.delayed(const Duration(seconds: 3), () {
    html.Url.revokeObjectUrl(url);
  });
}
