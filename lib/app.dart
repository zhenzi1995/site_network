import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/api/server_api.dart';
import 'core/network/api_client.dart';
import 'core/routing/app_router.dart';
import 'core/storage/session_storage.dart';
import 'core/presentation/root_scaffold_messenger.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/domain/auth_repository.dart';
import 'features/auth/presentation/login_controller.dart';
import 'features/shared/domain/real_module_repository.dart';

class AdminApp extends StatelessWidget {
  const AdminApp({
    required this.sessionStorage,
    super.key,
  });

  final SessionStorage sessionStorage;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<SessionStorage>.value(value: sessionStorage),
        Provider<ApiClient>(
          create: (context) {
            final client = ApiClient(
              storage: context.read<SessionStorage>(),
            );
            client.init();
            return client;
          },
        ),
        Provider<ServerApi>(
          create: (context) => ServerApi(context.read<ApiClient>()),
        ),
        ChangeNotifierProvider<AuthRepository>(
          create: (context) {
            final repo = AuthRepository(
              storage: context.read<SessionStorage>(),
              api: context.read<ServerApi>(),
            );
            context.read<ApiClient>().bindSessionExpiredHandler(
                  repo.clearSessionLocally,
                );
            return repo;
          },
        ),
        Provider<RealModuleRepository>(
          create: (context) => RealModuleRepository(context.read<ApiClient>()),
        ),
        ChangeNotifierProvider<LoginController>(
          create: (context) => LoginController(
            context.read<AuthRepository>(),
          ),
        ),
      ],
      child: Builder(
        builder: (context) {
          final router = AppRouter.create(context.read<AuthRepository>());
          return MaterialApp.router(
            debugShowCheckedModeBanner: false,
            title: '站群商业后台',
            theme: AppTheme.light,
            scaffoldMessengerKey: kRootScaffoldMessengerKey,
            routerConfig: router,
            // Web/桌面下 Navigator 与引擎之间若有透明缝，会透出浏览器或 M3 默认灰底。
            builder: (BuildContext context, Widget? child) {
              return ColoredBox(
                color: Colors.white,
                child: child ?? const SizedBox.shrink(),
              );
            },
          );
        },
      ),
    );
  }
}
