import 'package:secondlife_realtime/secondlife_realtime.dart';
import 'core/storage/secure_storage_service.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/inspection/providers/inspection_provider.dart';
import 'features/inspection/providers/inspector_stats_provider.dart';
import 'core/network/realtime_inbox.dart';
import 'core/network/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  await AppConfig.init();
  runApp(
    const ProviderScope(
      child: SecondLifeInspectorApp(),
    ),
  );
}

class SecondLifeInspectorApp extends ConsumerWidget {
  const SecondLifeInspectorApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    final account = ref.watch(authProvider.select((s) => s.isAuthenticated ? s.inspectorId : null));
    final container = ProviderScope.containerOf(context, listen: false);
    return RealtimeSession(account: account, origin: AppConfig.baseUrl,
      revalidate: () async { await ApiClient().dio.get('/api/v1/users/me'); },
      readToken: SecureStorageService().getAccessToken,
      refresh: (changes) async {
        bool needs(String kind) => changes.contains('RESUME') || changes.contains(kind);
        final jobs = <Future<void>>[];
        if (needs('INSPECTION') || needs('SHIPMENT')) {
          if (container.exists(inspectionProvider)) {
            final selected = ref.read(inspectionProvider).selectedOrder?.id;
            if (selected != null) jobs.add(ref.read(inspectionProvider.notifier).fetchOrderDetail(selected).then((_) {}));
          }
          if (container.exists(inspectionProvider)) jobs.add(ref.read(inspectionProvider.notifier).fetchOrders());
          if (container.exists(inspectorStatsProvider)) jobs.add(ref.read(inspectorStatsProvider.notifier).refreshAll());
        }
        if (needs('WALLET') && !needs('INSPECTION') && container.exists(inspectorStatsProvider)) jobs.add(ref.read(inspectorStatsProvider.notifier).refreshAll());
        if (needs('NOTIFICATIONS')) inboxChanges.add(null);
        if (needs('CHAT')) chatChanges.add(null);
        await Future.wait(jobs);
      },
      child: MaterialApp.router(
      title: 'SecondLife Inspector',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
    ));
  }
}
