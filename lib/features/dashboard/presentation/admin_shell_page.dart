import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/layout/app_breakpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../shared/presentation/link_router_table_style.dart';
import '../../business/domain/domain_create_background_store.dart';
import '../../auth/domain/auth_repository.dart';
import '../domain/admin_menu_group.dart';
import '../domain/admin_menu_item.dart';
import '../domain/admin_menus.dart';
import 'admin_layout_scope.dart';

/// 左侧二级菜单（白底分组与子项）宽度；略窄以多让给主内容区。
const double _kSecondaryMenuWidth = 200;

enum _AdminUserAction {
  profile,
  logout,
}

/// 主工作台区域主题：由 [Theme.of] 与壳层色板合并一次后缓存，避免每次 [AdminShellPage.build] 全量 [copyWith]。
ThemeData _mergedShellWorkbenchTheme(ThemeData base) {
  final ColorScheme shellMainColorScheme = AppTheme.opaqueChromeColorScheme(
    ColorScheme.fromSeed(
      seedColor: const Color(0xFFB0C3FA),
      brightness: Brightness.light,
    ),
  );
  return base.copyWith(
    scaffoldBackgroundColor: Colors.white,
    canvasColor: Colors.white,
    cardColor: Colors.white,
    colorScheme: shellMainColorScheme,
    dividerTheme: const DividerThemeData(
      color: LinkRouterTableStyle.cellDividerColor,
      thickness: LinkRouterTableStyle.rowDividerThickness,
      space: 1,
    ),
    dataTableTheme: base.dataTableTheme.copyWith(
      dividerThickness: LinkRouterTableStyle.rowDividerThickness,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.all(Colors.white),
        backgroundColor: WidgetStateProperty.all(Colors.transparent),
        shadowColor: WidgetStateProperty.all(Colors.transparent),
        elevation: WidgetStateProperty.all(0),
        minimumSize: WidgetStateProperty.all(
          Size(0, AppConstants.workbenchFilledButtonHeight),
        ),
        maximumSize: WidgetStateProperty.all(
          Size(
            double.infinity,
            AppConstants.workbenchFilledButtonHeight,
          ),
        ),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        backgroundBuilder: (BuildContext context, Set<WidgetState> states,
            Widget? child) {
          return Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0xFFB0C3FA),
                  Color(0xFF7B99F3),
                ],
              ),
            ),
            child: child,
          );
        },
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFFB0C3FA),
        side: const BorderSide(color: Color(0xFF7B99F3)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: const Color(0xFF5A72CC),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: Color(0xFFE0E7FF)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: const BorderSide(color: Color(0xFF8FA1EE)),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(6),
      thumbColor: WidgetStateProperty.all(
        const Color(0xFFCBD5E1),
      ),
      trackColor: WidgetStateProperty.all(Colors.transparent),
      trackBorderColor: WidgetStateProperty.all(
        Colors.transparent,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.selected)) {
          return const Color(0xFF6E87EA);
        }
        return Colors.white;
      }),
      side: const BorderSide(color: Color(0xFF2563EB)),
    ),
  );
}

class AdminShellPage extends StatefulWidget {
  const AdminShellPage({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  State<AdminShellPage> createState() => _AdminShellPageState();
}

class _AdminShellPageState extends State<AdminShellPage> {
  String? _selectedGroupLabel;
  final GlobalKey<ScaffoldState> _shellScaffoldKey = GlobalKey<ScaffoldState>();
  ThemeData? _cachedWorkbenchTheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cachedWorkbenchTheme ??= _mergedShellWorkbenchTheme(Theme.of(context));
  }

  @override
  Widget build(BuildContext context) {
    final currentPath = _shellCurrentPath(context);
    final bool isPageInfoDetail =
        currentPath.startsWith('/link-management/page-info/') &&
            currentPath != '/link-management/page-info';

    final activeGroup = _groupForPath(currentPath);
    final selectedGroup = AdminMenus.groups.firstWhere(
      (group) => group.label == _selectedGroupLabel,
      orElse: () => activeGroup,
    );

    final double viewWidth = MediaQuery.sizeOf(context).width;
    final bool compact =
        viewWidth < AppBreakpoints.shellLayoutCompactMaxWidth;

    final double pageHorizontalInset =
        AppBreakpoints.pageHorizontalInsetForWidth(viewWidth);
    /// 水平间距由 [_AdminPageFrame] 内统一 20px；此处不再叠加左右 padding，避免双倍留白。
    final EdgeInsets mainPadding = isPageInfoDetail
        ? EdgeInsets.fromLTRB(
            0,
            AppConstants.shellContentTopPadding,
            0,
            12,
          )
        : EdgeInsets.fromLTRB(
            0,
            AppConstants.shellContentTopPadding,
            0,
            compact ? 12.0 : 20.0,
          );

    void closeDrawerIfOpen() {
      _shellScaffoldKey.currentState?.closeDrawer();
    }

    final ThemeData shellWorkbenchTheme =
        _cachedWorkbenchTheme ?? _mergedShellWorkbenchTheme(Theme.of(context));

    final Widget themedMain = Container(
      color: Colors.white,
      padding: mainPadding,
      child: Theme(
        data: shellWorkbenchTheme,
        child: _DomainBackgroundProgressStrip(
          child: Material(
            color: Colors.white,
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            child: ColoredBox(
              color: Colors.white,
              child: RepaintBoundary(
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );

    return AdminLayoutScope(
      secondaryMenuCollapsed: compact,
      layoutWidth: viewWidth,
      pageHorizontalInset: pageHorizontalInset,
      onExpandSecondaryMenu:
          compact ? () => _shellScaffoldKey.currentState?.openDrawer() : () {},
      child: Scaffold(
        key: _shellScaffoldKey,
        backgroundColor: Colors.white,
        appBar: compact
            ? AppBar(
                elevation: 0,
                scrolledUnderElevation: 0,
                surfaceTintColor: Colors.transparent,
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF0F172A),
                leading: IconButton(
                  icon: const Icon(Icons.menu_rounded),
                  tooltip: '打开菜单',
                  onPressed: () => _shellScaffoldKey.currentState?.openDrawer(),
                ),
                title: Text(
                  selectedGroup.label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              )
            : null,
        drawer: compact
            ? Drawer(
                backgroundColor: Colors.white,
                child: SafeArea(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _PrimaryRail(
                        currentPath: currentPath,
                        selectedGroupLabel: selectedGroup.label,
                        onGroupTap: (AdminMenuGroup group) {
                          final firstVisible = group.items.firstWhere(
                            (item) => !item.hidden,
                            orElse: () => group.items.first,
                          );
                          setState(() {
                            _selectedGroupLabel = group.label;
                          });
                          context.go(firstVisible.path);
                          closeDrawerIfOpen();
                        },
                      ),
                      Expanded(
                        child: _SecondaryPanel(
                          group: selectedGroup,
                          currentPath: currentPath,
                          fullWidth: true,
                          onSecondaryItemTap: closeDrawerIfOpen,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : null,
        body: ColoredBox(
          color: Colors.white,
          child: compact
              ? themedMain
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _PrimaryRail(
                      currentPath: currentPath,
                      selectedGroupLabel: selectedGroup.label,
                      onGroupTap: (AdminMenuGroup group) {
                        final firstVisible = group.items.firstWhere(
                          (item) => !item.hidden,
                          orElse: () => group.items.first,
                        );
                        setState(() {
                          _selectedGroupLabel = group.label;
                        });
                        context.go(firstVisible.path);
                      },
                    ),
                    SizedBox(
                      width: _kSecondaryMenuWidth,
                      child: _SecondaryPanel(
                        group: selectedGroup,
                        currentPath: currentPath,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: themedMain),
                  ],
                ),
        ),
      ),
    );
  }

  AdminMenuGroup _groupForPath(String path) {
    for (final group in AdminMenus.groups) {
      if (group.items.any((item) => path.startsWith(item.path))) {
        return group;
      }
    }
    return AdminMenus.groups.first;
  }
}

/// 域名后台新增进度：占主区顶部一条「空位」，任意子路由可见（与 [DomainCreateBackgroundStore] 同步）。
class _DomainBackgroundProgressStrip extends StatelessWidget {
  const _DomainBackgroundProgressStrip({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[
            DomainCreateBackgroundStore.instance.progressPercent,
            DomainCreateBackgroundStore.instance.running,
          ]),
          builder: (BuildContext _, Widget? __) {
            final DomainCreateBackgroundStore s =
                DomainCreateBackgroundStore.instance;
            if (!s.running.value && s.progressPercent.value == 0) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.hourglass_top_outlined,
                          size: 18,
                          color: Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '新增进度 ${s.progressPercent.value}%',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1D4ED8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        Expanded(
          child: ColoredBox(
            color: Colors.white,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _PrimaryRail extends StatelessWidget {
  const _PrimaryRail({
    required this.currentPath,
    required this.selectedGroupLabel,
    required this.onGroupTap,
  });

  final String currentPath;
  final String selectedGroupLabel;
  final ValueChanged<AdminMenuGroup> onGroupTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFF8684F6),
            Color(0xFF7485F5),
            Color(0xFF5269F3),
          ],
        ),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 18),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: AdminMenus.groups.map((group) {
                final active = selectedGroupLabel == group.label ||
                    group.items
                        .any((item) => currentPath.startsWith(item.path));
                return _PrimaryRailItem(
                  label: _groupLabel(group.label),
                  icon: _groupIcon(group.label),
                  active: active,
                  onTap: () => onGroupTap(group),
                );
              }).toList(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 14),
            child: Consumer<AuthRepository>(
              builder: (context, auth, _) {
                final initial = (auth.username.isEmpty
                        ? '我'
                        : auth.username.characters.first)
                    .toUpperCase();
                return PopupMenuButton<_AdminUserAction>(
                  tooltip: '我的',
                  onSelected: (_AdminUserAction action) async {
                    if (action == _AdminUserAction.profile) {
                      context.go('/account/profile');
                      return;
                    }
                    await auth.logout();
                    if (!context.mounted) {
                      return;
                    }
                    context.go(AppConstants.loginRoute);
                  },
                  itemBuilder: (context) =>
                      const <PopupMenuEntry<_AdminUserAction>>[
                    PopupMenuItem<_AdminUserAction>(
                      value: _AdminUserAction.profile,
                      child: Text('用户中心'),
                    ),
                    PopupMenuItem<_AdminUserAction>(
                      value: _AdminUserAction.logout,
                      child: Text('退出登录'),
                    ),
                  ],
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: const Color(0xFF6A7CE8),
                          child: Text(
                            initial,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          '我的',
                          style: TextStyle(
                            color: Color(0xFFEAF0FF),
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryRailItem extends StatelessWidget {
  const _PrimaryRailItem({
    required this.label,
    required this.active,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final bool active;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        width: double.infinity,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(4),
            splashFactory: NoSplash.splashFactory,
            splashColor: Colors.transparent,
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
            focusColor: Colors.transparent,
            overlayColor:
                const WidgetStatePropertyAll<Color>(Colors.transparent),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
              child: Column(
                children: <Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: _primaryIconBgColor(label, active),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      icon,
                      size: 20,
                      color: _primaryIconColor(label),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFEAF0FF),
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 与 [GoRouterState.matchedLocation] 一致；壳层内子路由在部分环境下需回退 [uri.path]。
String _shellCurrentPath(BuildContext context) {
  final GoRouterState s = GoRouterState.of(context);
  String p = s.matchedLocation;
  if (p.isEmpty) {
    p = s.uri.path;
  }
  if (p.isNotEmpty && !p.startsWith('/')) {
    p = '/$p';
  }
  while (p.length > 1 && p.endsWith('/')) {
    p = p.substring(0, p.length - 1);
  }
  return p;
}

/// 二级菜单项是否高亮：除路径前缀匹配外，「链接生成」挂在插件路由下，仍归属链接管理时高亮「链接路由」。
bool _secondaryMenuItemActive(String currentPath, AdminMenuItem item) {
  if (currentPath.startsWith(item.path)) {
    return true;
  }
  if (item.path == '/link-management/link-router' &&
      currentPath.startsWith('/plugins/link-generator')) {
    return true;
  }
  return false;
}

class _SecondaryPanel extends StatelessWidget {
  const _SecondaryPanel({
    required this.group,
    required this.currentPath,
    this.fullWidth = false,
    this.onSecondaryItemTap,
  });

  final AdminMenuGroup group;
  final String currentPath;

  /// Drawer 内占满剩余宽度；桌面侧栏固定 [_kSecondaryMenuWidth]。
  final bool fullWidth;

  /// 点击二级菜单项后回调（如关闭 Drawer）。
  final VoidCallback? onSecondaryItemTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      child: Container(
        width: fullWidth ? double.infinity : _kSecondaryMenuWidth,
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(right: BorderSide(color: Color(0xFFE7ECF4))),
        ),
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 8),
              child: Row(
                children: <Widget>[
                  Icon(_groupIcon(group.label),
                      size: 18, color: const Color(0xFF8592AD)),
                  const SizedBox(width: 10),
                  Text(
                    group.label,
                    style: const TextStyle(
                      color: Color(0xFF334155),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Theme(
                data: Theme.of(context).copyWith(
                  splashFactory: NoSplash.splashFactory,
                  splashColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  focusColor: Colors.transparent,
                ),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
                  children: group.items
                      .where((item) => !item.hidden)
                      .map(
                        (item) => _SecondaryItem(
                          label: item.label,
                          icon: _menuIcon(item.icon),
                          active: _secondaryMenuItemActive(currentPath, item),
                          onTap: () {
                            context.go(item.path);
                            onSecondaryItemTap?.call();
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecondaryItem extends StatelessWidget {
  const _SecondaryItem({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  static const Color _kActiveFill = Color(0xFFD9E2FF);
  static const Color _kActiveForeground = Color(0xFF1A237E);
  static const Color _kInactiveForeground = Color(0xFF5F6368);

  static const double _kSelectionHorizontalInset = 10;
  static const double _kSelectionRadius = 9;

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final EdgeInsets contentPadding = active
        ? const EdgeInsets.fromLTRB(6, 12, 6, 12)
        : const EdgeInsets.fromLTRB(16, 12, 14, 12);

    final Widget row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Icon(
          icon,
          size: 24,
          color: active ? _kActiveForeground : _kInactiveForeground,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? _kActiveForeground : _kInactiveForeground,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              fontSize: 14,
              height: 1.2,
            ),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: active
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: _kSelectionHorizontalInset,
                  ),
                  child: ClipRRect(
                    borderRadius:
                        BorderRadius.circular(_kSelectionRadius),
                    child: ColoredBox(
                      color: _kActiveFill,
                      child: Padding(
                        padding: contentPadding,
                        child: row,
                      ),
                    ),
                  ),
                )
              : Padding(
                  padding: contentPadding,
                  child: row,
                ),
        ),
      ),
    );
  }
}

String _groupLabel(String value) {
  switch (value) {
    case '链接管理':
      return '链接';
    case '站群内容':
      return '内容';
    case '站群配置':
      return '配置';
    case '站群插件':
      return '插件';
    default:
      return value;
  }
}

IconData _groupIcon(String value) {
  switch (value) {
    case '链接管理':
      return Icons.home_filled;
    case '站群内容':
      return Icons.folder;
    case '站群配置':
      return Icons.settings;
    case '站群插件':
      return Icons.extension;
    default:
      return Icons.grid_view_rounded;
  }
}

Color _primaryIconColor(String label) {
  switch (label) {
    case '链接':
      return const Color(0xFFFACC15);
    case '内容':
      return const Color(0xFF84CC16);
    case '配置':
      return const Color(0xFFD9CCFF);
    case '插件':
      return const Color(0xFFFB923C);
    default:
      return Colors.white;
  }
}

Color _primaryIconBgColor(String label, bool active) {
  if (!active) {
    return Colors.transparent;
  }
  switch (label) {
    case '链接':
      return const Color(0x33FACC15);
    case '内容':
      return const Color(0x3384CC16);
    case '配置':
      return const Color(0x40FFFFFF);
    case '插件':
      return const Color(0x33FB923C);
    default:
      return const Color(0x1FFFFFFF);
  }
}

IconData _menuIcon(String icon) {
  const icons = <String, IconData>{
    'link': Icons.alt_route,
    'page': Icons.article_outlined,
    'json': Icons.data_object,
    'text': Icons.text_snippet_outlined,
    'template': Icons.dashboard_customize_outlined,
    'file': Icons.perm_media_outlined,
    'token': Icons.key_outlined,
    'ai': Icons.auto_awesome_outlined,
    'cloud': Icons.cloud_outlined,
    'domain': Icons.language_outlined,
    'generate': Icons.auto_fix_high_outlined,
    'spark': Icons.flash_on_outlined,
    'task': Icons.pending_actions_outlined,
  };
  return icons[icon] ?? Icons.circle_outlined;
}
