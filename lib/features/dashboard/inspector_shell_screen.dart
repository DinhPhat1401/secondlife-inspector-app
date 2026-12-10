import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/responsive/responsive.dart';
import '../../core/theme/app_colors.dart';
import '../auth/providers/auth_provider.dart';
import '../inspection/presentation/map_route_screen.dart';
import '../inspection/presentation/orders_list_screen.dart';
import '../inspection/presentation/seal_scanner_screen.dart';
import '../policy/data/policy_repository.dart';
import '../policy/presentation/policy_reacceptance_dialog.dart';
import '../profile/presentation/inspector_profile_screen.dart';

class InspectorShellScreen extends ConsumerStatefulWidget {
  const InspectorShellScreen({super.key});

  @override
  ConsumerState<InspectorShellScreen> createState() =>
      _InspectorShellScreenState();
}

class _InspectorShellScreenState extends ConsumerState<InspectorShellScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  StreamSubscription<void>? _policyRequiredSub;
  bool _consentDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _policyRequiredSub = ApiClient().onPolicyAcceptanceRequired.listen((_) {
      _checkPendingConsent(force: true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _checkPendingConsent();
      }
    });
  }

  @override
  void dispose() {
    _policyRequiredSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _checkPendingConsent();
    }
  }

  Future<void> _checkPendingConsent({bool force = false}) async {
    if (!mounted) return;
    if (!ref.read(authProvider).isAuthenticated) return;
    await ref
        .read(policyConsentNotifierProvider.notifier)
        .checkPendingConsent(force: force);
    if (!mounted) return;
    _openConsentDialogIfNeeded(ref.read(policyConsentNotifierProvider));
  }

  void _openConsentDialogIfNeeded(PolicyConsentState consent) {
    if (!mounted || _consentDialogOpen) return;
    if (!ref.read(authProvider).isAuthenticated) return;
    if (!consent.requiresBlockingConsent) return;

    _consentDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _consentDialogOpen = false;
        return;
      }
      try {
        await PolicyReacceptanceDialog.show(context);
      } finally {
        _consentDialogOpen = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PolicyConsentState>(policyConsentNotifierProvider, (prev, next) {
      if (next.requiresBlockingConsent) {
        _openConsentDialogIfNeeded(next);
      }
    });

    return ResponsiveNavigationScaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          const OrdersListScreen(),
          const MapRouteScreen(),
          SealScannerScreen(isActive: _currentIndex == 2),
          const InspectorProfileScreen(),
        ],
      ),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.assignment_outlined),
          selectedIcon: Icon(Icons.assignment, color: AppColors.primaryDark),
          label: 'Nhiệm vụ',
        ),
        NavigationDestination(
          icon: Icon(Icons.map_outlined),
          selectedIcon: Icon(Icons.map, color: AppColors.primaryDark),
          label: 'Bản đồ',
        ),
        NavigationDestination(
          icon: Icon(Icons.qr_code_scanner_outlined),
          selectedIcon: Icon(
            Icons.qr_code_scanner,
            color: AppColors.primaryDark,
          ),
          label: 'Quét Tem',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          selectedIcon: Icon(
            Icons.person_rounded,
            color: AppColors.primaryDark,
          ),
          label: 'Tài khoản',
        ),
      ],
      selectedIndex: _currentIndex,
      onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
      backgroundColor: Colors.white,
      indicatorColor: AppColors.primaryContainer,
      mobileNavigationBar: (context, selected, onSelected) => Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.cardBorder, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selected,
          onDestinationSelected: onSelected,
          backgroundColor: Colors.white,
          indicatorColor: AppColors.primaryContainer,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              selectedIcon: Icon(
                Icons.assignment,
                color: AppColors.primaryDark,
              ),
              label: 'Nhiệm vụ',
            ),
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map, color: AppColors.primaryDark),
              label: 'Bản đồ',
            ),
            NavigationDestination(
              icon: Icon(Icons.qr_code_scanner_outlined),
              selectedIcon: Icon(
                Icons.qr_code_scanner,
                color: AppColors.primaryDark,
              ),
              label: 'Quét Tem',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(
                Icons.person_rounded,
                color: AppColors.primaryDark,
              ),
              label: 'Tài khoản',
            ),
          ],
        ),
      ),
    );
  }
}
