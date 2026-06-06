import 'clipboard_copy_stub.dart'
    if (dart.library.html) 'clipboard_copy_web.dart' as impl;

/// 将 [text] 写入剪贴板；成功返回 `true`。
///
/// Web 上在 **HTTP** 等非安全上下文中 [Clipboard.setData] 会失败，实现会在 Web 侧
/// 自动尝试 `document.execCommand('copy')` 降级（仍须在用户手势内调用）。
Future<bool> tryCopyPlainText(String text) => impl.tryCopyPlainText(text);
