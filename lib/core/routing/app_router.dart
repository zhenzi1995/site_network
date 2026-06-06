import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/auth_repository.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/business/presentation/business_pages.dart';
import '../../features/dashboard/presentation/admin_shell_page.dart';
import '../constants/app_constants.dart';

class AppRouter {
  const AppRouter._();

  /// 供后台任务在非当前页完成时弹出 [showDialog] 等全局 UI。
  static final GlobalKey<NavigatorState> rootNavigatorKey =
      GlobalKey<NavigatorState>();

  static GoRouter create(AuthRepository authRepository) {
    return GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: AppConstants.defaultRoute,
      refreshListenable: authRepository,
      redirect: (context, state) {
        final isLoginPage = state.matchedLocation == AppConstants.loginRoute;
        if (!authRepository.isLoggedIn && !isLoginPage) {
          return AppConstants.loginRoute;
        }
        if (authRepository.isLoggedIn && isLoginPage) {
          return AppConstants.defaultRoute;
        }
        return null;
      },
      routes: <RouteBase>[
        GoRoute(
          path: AppConstants.loginRoute,
          builder: (context, state) => const LoginPage(),
        ),
        ShellRoute(
          builder: (context, state, child) => AdminShellPage(child: child),
          routes: <RouteBase>[
            ..._adminPageRoutes(),
          ],
        ),
      ],
    );
  }

  static List<RouteBase> _adminPageRoutes() {
    return <RouteBase>[
      GoRoute(
        path: '/link-management/link-router',
        builder: (context, state) => const LinkRouterWorkbenchPage(),
      ),
      GoRoute(
        path: '/link-management/link-router/create',
        builder: (context, state) => const LinkRouterCreatePage(),
      ),
      GoRoute(
        path: '/link-management/page-info',
        builder: (context, state) => const PageInfoListPage(),
      ),
      GoRoute(
        path: '/link-management/page-info/:id',
        builder: (context, state) => PageInfoDetailDesignerPage(
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/site-content/text-library',
        builder: (context, state) => const TextLibraryShowcasePage(),
      ),
      GoRoute(
        path: '/site-content/text-library/create',
        builder: (context, state) => const TextLibraryEditorPage(),
      ),
      GoRoute(
        path: '/site-content/text-library/:id/edit',
        builder: (context, state) => TextLibraryEditorPage(
          id: int.tryParse(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/site-content/template-library',
        builder: (context, state) => const TemplateLibraryShowcasePage(),
      ),
      GoRoute(
        path: '/site-content/template-library/create',
        builder: (context, state) => const TemplateLibraryEditorPage(),
      ),
      GoRoute(
        path: '/site-content/template-library/:id/edit',
        builder: (context, state) => TemplateLibraryEditorPage(
          id: int.tryParse(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/site-content/page-module',
        builder: (context, state) => const PageModuleShowcasePage(),
      ),
      GoRoute(
        path: '/site-content/page-module/create',
        builder: (context, state) => const PageModuleEditorPage(),
      ),
      GoRoute(
        path: '/site-content/page-module/:id/edit',
        builder: (context, state) => PageModuleEditorPage(
          id: int.tryParse(state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/site-content/file-library',
        builder: (context, state) => const FileLibraryShowcasePage(),
      ),
      GoRoute(
        path: '/site-config/tokens',
        builder: (context, state) => const TokenConfigPage(),
      ),
      GoRoute(
        path: '/site-config/ai-config',
        builder: (context, state) => const AiConfigWorkspacePage(),
      ),
      GoRoute(
        path: '/site-config/meta-data-api',
        builder: (context, state) => const MetaDataApiConfigPage(),
      ),
      GoRoute(
        path: '/site-config/cloudflare',
        builder: (context, state) => const CloudflareConfigPage(),
      ),
      GoRoute(
        path: '/plugins/domains',
        builder: (context, state) => const DomainManagementPage(),
      ),
      GoRoute(
        path: '/plugins/link-generator',
        builder: (context, state) => const LinkGeneratorPage(),
      ),
      GoRoute(
        path: '/plugins/page-generator',
        builder: (context, state) => const PageGeneratorPage(),
      ),
      GoRoute(
        path: '/plugins/tasks',
        builder: (context, state) => const TaskManagementPage(),
      ),
      GoRoute(
        path: '/plugins/tasks/:id',
        builder: (context, state) => TaskDetailPage(
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
        ),
      ),
      GoRoute(
        path: '/account/profile',
        builder: (context, state) => const AccountProfilePage(),
      ),
    ];
  }
}
