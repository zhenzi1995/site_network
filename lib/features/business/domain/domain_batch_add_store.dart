import 'package:flutter/material.dart';

/// 域名管理页「右侧新增域名」抽屉：跨路由保留输入与执行结果，执行中切走再回来仍可自动打开。
final class DomainBatchAddStore extends ChangeNotifier {
  DomainBatchAddStore._();
  static final DomainBatchAddStore instance = DomainBatchAddStore._();

  final TextEditingController domainsController = TextEditingController();

  bool _running = false;
  bool get running => _running;

  List<String> _resultLines = <String>[];
  List<String> get resultLines => List<String>.unmodifiable(_resultLines);

  /// 用户在「非执行中」时点了抽屉关闭后，回到域名页不再自动弹出抽屉。
  bool _userDismissedWhileIdle = true;

  bool get shouldAutoOpenDrawer =>
      !_userDismissedWhileIdle && (_running || _resultLines.isNotEmpty);

  void markUserOpenedAddDrawer({bool clearForNewSession = true}) {
    _userDismissedWhileIdle = false;
    if (clearForNewSession && !_running) {
      domainsController.clear();
      _resultLines = <String>[];
    }
    notifyListeners();
  }

  void markUserClosedDrawerWhileIdle() {
    if (!_running) {
      _userDismissedWhileIdle = true;
      notifyListeners();
    }
  }

  void setRunning(bool value) {
    if (_running == value) {
      return;
    }
    _running = value;
    notifyListeners();
  }

  void setResultLines(List<String> next) {
    _resultLines = List<String>.from(next);
    notifyListeners();
  }
}
