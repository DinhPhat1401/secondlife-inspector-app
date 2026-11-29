import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../../features/dashboard/inspector_shell_screen.dart';
import '../../features/inspection/models/inspection_order.dart';
import '../../features/inspection/presentation/checklist_execution_screen.dart';
import '../../features/inspection/presentation/checklist_route_screen.dart';
import '../../features/inspection/presentation/order_detail_screen.dart';
import '../../features/inspection/presentation/seal_scanner_screen.dart';
import '../../features/inspection/presentation/seal_verification_screen.dart';
import '../../features/notifications/presentation/inspector_notifications_screen.dart';
import '../../features/policy/domain/policy_models.dart';
import '../../features/policy/presentation/terms_of_service_screen.dart';
import '../../features/chat/presentation/inspector_chat_center_screen.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  RouterNotifier(this._ref) {
    _ref.listen<AuthState>(authProvider, (_, _) => notifyListeners());
  }

  String? redirect(BuildContext context, GoRouterState state) {
    if (state.matchedLocation == '/splash' ||
        state.matchedLocation == '/terms-of-service') {
      return null;
    }

    final authState = _ref.read(authProvider);
    final isLoggedIn = authState.isAuthenticated;
    final isLoggingIn = state.matchedLocation == '/login';

    if (authState.isLoading) {
      return null;
    }

    if (!isLoggedIn && !isLoggingIn) {
      return '/login';
    }
    if (isLoggedIn && isLoggingIn) {
      return '/dashboard';
    }
    return null;
  }
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  return RouterNotifier(ref);
});

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: notifier,
    redirect: notifier.redirect,
    errorBuilder: (context, state) => _RouteErrorScreen(uri: state.uri),
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/terms-of-service',
        builder: (context, state) {
          final policy = state.extra is PolicyVersionModel
              ? state.extra as PolicyVersionModel
              : null;
          return TermsOfServiceScreen(initialPolicy: policy);
        },
      ),
      GoRoute(
        path: '/',
        redirect: (_, _) => '/dashboard',
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const InspectorShellScreen(),
      ),
      GoRoute(
        path: '/order-detail',
        builder: (context, state) {
          if (state.extra is InspectionOrder) {
            return OrderDetailScreen(order: state.extra as InspectionOrder);
          } else if (state.extra is String) {
            return OrderDetailScreen(orderId: state.extra as String);
          }
          final queryOrderId = state.uri.queryParameters['orderId'];
          if (queryOrderId != null && queryOrderId.isNotEmpty) {
            return OrderDetailScreen(orderId: queryOrderId);
          }
          return const OrderDetailScreen();
        },
      ),
      GoRoute(
        path: '/inspector/orders/:orderId',
        builder: (context, state) => OrderDetailScreen(
          orderId: state.pathParameters['orderId'],
        ),
      ),
      GoRoute(
        path: '/inspector/inspections/:orderId',
        builder: (context, state) => OrderDetailScreen(
          orderId: state.pathParameters['orderId'],
        ),
      ),
      GoRoute(
        path: '/orders/:orderId',
        builder: (context, state) => OrderDetailScreen(
          orderId: state.pathParameters['orderId'],
        ),
      ),
      GoRoute(
        path: '/checklist-execution',
        builder: (context, state) {
          if (state.extra is InspectionOrder) {
            return ChecklistExecutionScreen(
              order: state.extra as InspectionOrder,
            );
          }
          if (state.extra is String) {
            return ChecklistRouteScreen(orderId: state.extra as String);
          }
          return const _MissingInspectionRouteScreen();
        },
      ),
      GoRoute(
        path: '/inspections/:inspectionId/result',
        builder: (context, state) => ChecklistRouteScreen(
          orderId: state.pathParameters['inspectionId']!,
        ),
      ),
      GoRoute(
        path: '/seal-scanner',
        builder: (context, state) => const SealScannerScreen(),
      ),
      GoRoute(
        path: '/seal-verification',
        builder: (context, state) {
          final extraId = state.extra is String ? state.extra as String : null;
          final queryId = state.uri.queryParameters['sealId'];
          final resolvedSealId =
              (extraId != null && extraId.trim().isNotEmpty)
                  ? extraId.trim()
                  : (queryId != null && queryId.trim().isNotEmpty
                      ? queryId.trim()
                      : null);
          return SealVerificationScreen(tamperSealId: resolvedSealId);
        },
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const InspectorNotificationsScreen(),
      ),
      GoRoute(
        path: '/chats',
        builder: (context, state) => const InspectorChatCenterScreen(),
      ),
    ],
  );
});

class _MissingInspectionRouteScreen extends StatelessWidget {
  const _MissingInspectionRouteScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Checklist kiểm định')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Thiếu mã đơn kiểm định. Hãy mở checklist từ một đơn được phân công.',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}

class _RouteErrorScreen extends StatelessWidget {
  const _RouteErrorScreen({required this.uri});

  final Uri uri;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Không tìm thấy trang')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.explore_off_outlined, size: 52),
            const SizedBox(height: 12),
            const Text(
              'Đường dẫn không tồn tại hoặc không thuộc quyền truy cập của kỹ thuật viên.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              uri.toString(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => context.go('/dashboard'),
              icon: const Icon(Icons.home_outlined),
              label: const Text('Về màn hình chính'),
            ),
          ],
        ),
      ),
    ),
  );
}
