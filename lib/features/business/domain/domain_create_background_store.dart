import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/server_api.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/presentation/app_notice.dart';
import '../../../core/routing/app_router.dart';

/// 域名「后台新增」进度与完成提示：跨 [DomainManagementPage] 重建保留，供顶栏进度与列表刷新信号使用。
final class DomainCreateBackgroundStore {
  DomainCreateBackgroundStore._();
  static final DomainCreateBackgroundStore instance = DomainCreateBackgroundStore._();

  static const String _domainPath = '/plugins/domains';

  /// 0–100，任务结束后保持 100 直至下一次任务开始
  final ValueNotifier<int> progressPercent = ValueNotifier<int>(0);
  final ValueNotifier<bool> running = ValueNotifier<bool>(false);

  /// 域名页监听：后台任务在仍停留于本路由完成时递增以触发 `_load`
  final ValueNotifier<int> listReloadSignal = ValueNotifier<int>(0);

  String _buildBatchDomainName(String base, int index) {
    final int sequence = index + 1;
    if (index == 0) {
      return base;
    }
    if (base.contains('{n}')) {
      return base.replaceAll('{n}', '$sequence');
    }
    final int dot = base.lastIndexOf('.');
    if (dot > 0) {
      return '${base.substring(0, dot)}-$sequence${base.substring(dot)}';
    }
    return '$base-$sequence';
  }

  static bool _isOnDomainRoute(BuildContext? ctx) {
    if (ctx == null) {
      return false;
    }
    try {
      return GoRouterState.of(ctx).uri.path == _domainPath;
    } catch (_) {
      return false;
    }
  }

  Future<void> _showNsDialog(BuildContext ctx, List<String> ns) async {
    if (ns.isEmpty || !ctx.mounted) {
      return;
    }
    await showDialog<void>(
      context: ctx,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('域名已创建'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('请将以下名称服务器配置到域名注册商：'),
            const SizedBox(height: 10),
            SelectableText(ns.join('\n')),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _showCompletedAwayDialog(BuildContext ctx, int count) async {
    if (!ctx.mounted) {
      return;
    }
    await showDialog<void>(
      context: ctx,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('新增已完成'),
        content: Text('后台新增已完成，共 $count 个域名。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  /// 若已有后台任务在执行则忽略。
  Future<void> runCreateInBackground({
    required ServerApi api,
    required String baseName,
    required int count,
  }) async {
    if (running.value) {
      final BuildContext? ctx = AppRouter.rootNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        AppNotice.showAuto(ctx, '已有新增任务在执行中');
      }
      return;
    }
    running.value = true;
    progressPercent.value = 0;
    dynamic lastRaw;
    try {
      for (int i = 0; i < count; i++) {
        final String currentName = _buildBatchDomainName(baseName, i);
        lastRaw = await api.dns.createDomain(currentName);
        progressPercent.value = (((i + 1) * 100) ~/ count).clamp(0, 100);
      }
      progressPercent.value = 100;
      Map<String, dynamic> map = <String, dynamic>{};
      if (lastRaw is Map) {
        map = Map<String, dynamic>.from(lastRaw);
      }
      final List<String> ns = <String>[
        '${map['name_server1'] ?? map['nameServer1'] ?? ''}',
        '${map['name_server2'] ?? map['nameServer2'] ?? ''}',
      ].where((String s) => s.trim().isNotEmpty).toList();

      if (_isOnDomainRoute(AppRouter.rootNavigatorKey.currentContext)) {
        listReloadSignal.value++;
        final BuildContext? forNs = AppRouter.rootNavigatorKey.currentContext;
        if (forNs != null && forNs.mounted && ns.isNotEmpty) {
          await _showNsDialog(forNs, ns);
        }
      } else {
        final BuildContext? forAway = AppRouter.rootNavigatorKey.currentContext;
        if (forAway != null && forAway.mounted) {
          await _showCompletedAwayDialog(forAway, count);
        }
      }
    } on ApiException catch (e) {
      progressPercent.value = 0;
      final BuildContext? ctx = AppRouter.rootNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        AppNotice.error(ctx, e.message);
      }
    } finally {
      running.value = false;
    }
  }
}
