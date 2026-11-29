import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/core/network/api_client.dart';
import 'package:secondlife_app_inspector/core/network/error_handler.dart';
import 'package:secondlife_app_inspector/core/storage/secure_storage_service.dart';
import 'package:secondlife_app_inspector/features/auth/providers/auth_provider.dart';
import 'package:secondlife_app_inspector/features/policy/data/policy_repository.dart';
import 'package:secondlife_app_inspector/features/policy/domain/policy_models.dart';
import 'package:secondlife_app_inspector/features/policy/presentation/policy_reacceptance_dialog.dart';
import 'package:secondlife_app_inspector/features/policy/presentation/terms_of_service_screen.dart';

class _Stub428Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode({
        'success': false,
        'code': 'POLICY_ACCEPTANCE_REQUIRED',
        'message': 'Cần đồng ý điều khoản mới',
      }),
      428,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _StubAuthenticatedInspectorAuth extends AuthNotifier {
  @override
  AuthState build() {
    return const AuthState(
      isAuthenticated: true,
      inspectorId: 'ins-101',
      inspectorName: 'KTV Minh',
      email: 'inspector@secondlife.com',
      roles: ['INSPECTOR'],
    );
  }
}

class _FakePolicyRepository extends PolicyRepository {
  PendingPoliciesModel pendingResponse;
  final Map<String, PolicyVersionModel> versionDocuments;
  List<PolicyVersionModel> applicablePolicies;
  List<PolicyVersionModel> publishedVersions;
  Map<String, PolicyAcceptanceStatusModel> acceptanceByType;

  bool failPendingWithNetworkError = false;
  bool failDocumentFetchWithNetworkError = false;
  bool failAcceptWith409 = false;
  final List<Map<String, String>> acceptedCalls = [];

  _FakePolicyRepository({
    required this.pendingResponse,
    required this.versionDocuments,
    this.applicablePolicies = const [],
    this.publishedVersions = const [],
    this.acceptanceByType = const {},
  }) : super(client: ApiClient());

  @override
  Future<PolicyVersionModel> getCurrentPolicy({
    String type = 'TERMS_OF_SERVICE',
    String? audience,
    String language = 'vi',
    bool forceRefresh = false,
  }) async {
    return versionDocuments.values.firstWhere(
      (v) => v.policyType == type,
      orElse: () => versionDocuments.values.first,
    );
  }

  @override
  Future<PolicyVersionModel> getPolicyVersion(String versionId) async {
    if (failDocumentFetchWithNetworkError) {
      throw DioException(
        requestOptions: RequestOptions(path: '/api/v1/policies/versions/$versionId'),
        type: DioExceptionType.connectionError,
      );
    }
    final doc = versionDocuments[versionId];
    if (doc == null) {
      throw const AppException(
        message: 'Không tìm thấy phiên bản điều khoản.',
        statusCode: 404,
      );
    }
    return doc;
  }

  @override
  Future<List<PolicyVersionModel>> listPublishedVersions({
    String type = 'TERMS_OF_SERVICE',
    String? audience,
    String language = 'vi',
  }) async {
    return publishedVersions.where((v) => v.policyType == type).toList();
  }

  @override
  Future<List<PolicyVersionModel>> getApplicablePolicies({
    String language = 'vi',
  }) async {
    return applicablePolicies;
  }

  @override
  Future<PolicyAcceptanceStatusModel> getAcceptanceStatus({
    String type = 'TERMS_OF_SERVICE',
    String? audience,
    String language = 'vi',
  }) async {
    return acceptanceByType[type] ??
        const PolicyAcceptanceStatusModel(
          policyType: 'TERMS_OF_SERVICE',
          audience: 'ALL_USERS',
          activePolicyVersionId: 'ver-tos-2',
          activeVersion: '2.0.0',
          activeTitle: 'Điều khoản sử dụng chung',
          requiresAcceptance: false,
          acceptedCurrentVersion: true,
        );
  }

  @override
  Future<PendingPoliciesModel> getPendingPolicies({String? language}) async {
    if (failPendingWithNetworkError) {
      throw DioException(
        requestOptions: RequestOptions(path: '/api/v1/policies/acceptance/pending'),
        type: DioExceptionType.connectionError,
      );
    }
    return pendingResponse;
  }

  @override
  Future<PolicyAcceptanceStatusModel> acceptPolicy({
    required String policyVersionId,
    String source = 'MOBILE_INSPECTOR',
    String context = 'POLICY_UPDATE',
    String locale = 'vi',
  }) async {
    if (failAcceptWith409) {
      failAcceptWith409 = false;
      throw const AppException(
        message: 'Phiên bản điều khoản đã thay đổi.',
        statusCode: 409,
        errorCode: 'POLICY_VERSION_SUPERSEDED',
      );
    }
    acceptedCalls.add({
      'policyVersionId': policyVersionId,
      'source': source,
      'context': context,
      'locale': locale,
    });
    final remaining = pendingResponse.pendingPolicies
        .where((p) => p.activePolicyVersionId != policyVersionId)
        .toList();
    pendingResponse = PendingPoliciesModel(
      hasPendingPolicies: remaining.isNotEmpty,
      pendingPolicies: remaining,
    );
    return PolicyAcceptanceStatusModel(
      policyType: 'TERMS_OF_SERVICE',
      activePolicyVersionId: policyVersionId,
      activeVersion: '2.0.0',
      activeTitle: 'Đã xác nhận',
      requiresAcceptance: false,
      acceptedCurrentVersion: true,
      acceptedAt: DateTime(2026, 11, 28, 10, 30),
    );
  }
}

PendingPoliciesModel _sampleMultiPolicyPending() {
  return PendingPoliciesModel.fromJson({
    'hasPendingPolicies': true,
    'pendingPolicies': [
      {
        'policyType': 'TERMS_OF_SERVICE',
        'audience': 'ALL_USERS',
        'language': 'vi',
        'activePolicyVersionId': 'ver-tos-2',
        'activeVersion': '2.0.0',
        'activeTitle': 'Điều khoản sử dụng và Quy chế hoạt động SecondLife',
        'changeSummary': 'Cập nhật quy trình bảo vệ người dùng và giải quyết tranh chấp.',
        'requiresAcceptance': true,
        'acceptedCurrentVersion': false,
        'lastAcceptedVersion': '1.0.0',
        'effectiveAt': '2026-11-28T00:00:00Z',
      },
      {
        'policyType': 'INSPECTOR_TERMS',
        'audience': 'INSPECTOR',
        'language': 'vi',
        'activePolicyVersionId': 'ver-ins-1',
        'activeVersion': '1.0.0',
        'activeTitle': 'Quy chế hoạt động Nhân viên kiểm định hiện trường',
        'changeSummary': 'Bổ sung quy chuẩn dán tem niêm phong số và chụp minh chứng.',
        'requiresAcceptance': true,
        'acceptedCurrentVersion': false,
        'effectiveAt': '2026-11-28T00:00:00Z',
      },
    ],
  });
}

Map<String, PolicyVersionModel> _sampleDocuments() {
  return {
    'ver-tos-1': PolicyVersionModel(
      id: 'ver-tos-1',
      policyType: 'TERMS_OF_SERVICE',
      audience: 'ALL_USERS',
      language: 'vi',
      title: 'Điều khoản sử dụng và Quy chế hoạt động SecondLife',
      version: '1.0.0',
      contentMarkdown: '# Điều khoản chung v1.0.0\n\n## Điều 1. Phạm vi áp dụng\nNội dung bản 1.0.0.',
      contentHash: 'hash-tos-1',
      status: 'SUPERSEDED',
      requiresReacceptance: true,
      publishedAt: DateTime(2026, 1, 10),
      effectiveAt: DateTime(2026, 1, 10),
    ),
    'ver-tos-2': PolicyVersionModel(
      id: 'ver-tos-2',
      policyType: 'TERMS_OF_SERVICE',
      audience: 'ALL_USERS',
      language: 'vi',
      title: 'Điều khoản sử dụng và Quy chế hoạt động SecondLife',
      version: '2.0.0',
      contentMarkdown:
          '# Điều khoản chung v2.0.0\n\n## Điều 1. Quy định chung\nNội dung điều khoản chung đã cập nhật.\n\n## Điều 2. Nghĩa vụ tuân thủ\n- Đọc kỹ trước khi xác nhận.\n- Không chia sẻ tài khoản.',
      contentHash: 'hash-tos-2',
      changeSummary: 'Cập nhật quy trình bảo vệ người dùng và giải quyết tranh chấp.',
      status: 'ACTIVE',
      requiresReacceptance: true,
      publishedAt: DateTime(2026, 11, 20),
      effectiveAt: DateTime(2026, 11, 28),
    ),
    'ver-ins-1': PolicyVersionModel(
      id: 'ver-ins-1',
      policyType: 'INSPECTOR_TERMS',
      audience: 'INSPECTOR',
      language: 'vi',
      title: 'Quy chế hoạt động Nhân viên kiểm định hiện trường',
      version: '1.0.0',
      contentMarkdown:
          '# Quy chế Nhân viên kiểm định\n\n## Điều 1. Độc lập với Trung tâm kiểm định\nNhân viên kiểm định hiện trường chịu trách nhiệm trực tiếp trên từng biên bản kiểm định.',
      contentHash: 'hash-ins-1',
      changeSummary: 'Bổ sung quy chuẩn dán tem niêm phong số và chụp minh chứng.',
      status: 'ACTIVE',
      requiresReacceptance: true,
      publishedAt: DateTime(2026, 11, 22),
      effectiveAt: DateTime(2026, 11, 28),
    ),
  };
}

void main() {
  group('PendingPoliciesModel & Inspector Audience Separation', () {
    test('parses TERMS_OF_SERVICE + INSPECTOR_TERMS with distinct audience labels', () {
      final pending = _sampleMultiPolicyPending();

      expect(pending.hasPendingPolicies, isTrue);
      expect(pending.requiresBlockingConsent, isTrue);
      expect(pending.pendingCount, 2);
      expect(pending.pendingPolicies[0].policyType, 'TERMS_OF_SERVICE');
      expect(pending.pendingPolicies[0].audience, 'ALL_USERS');
      expect(pending.pendingPolicies[0].audienceDisplayLabel, 'Toàn bộ người dùng');
      expect(pending.pendingPolicies[0].isReacceptance, isTrue);

      expect(pending.pendingPolicies[1].policyType, 'INSPECTOR_TERMS');
      expect(pending.pendingPolicies[1].audience, 'INSPECTOR');
      expect(pending.pendingPolicies[1].audienceDisplayLabel, 'Nhân viên kiểm định');
      expect(
        PolicyVersionModel.audienceLabel('INSPECTOR'),
        isNot(equals(PolicyVersionModel.audienceLabel('INSPECTION_CENTER'))),
      );
      expect(
        PolicyVersionModel.audienceLabel('INSPECTION_CENTER'),
        'Trung tâm kiểm định',
      );
    });
  });

  group('428 POLICY_ACCEPTANCE_REQUIRED Error & Stream Enforcement', () {
    test('AppException.fromDio maps HTTP 428 with POLICY_ACCEPTANCE_REQUIRED', () {
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/api/v1/inspector/orders/1/result'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/inspector/orders/1/result'),
          statusCode: 428,
          data: {
            'success': false,
            'code': 'POLICY_ACCEPTANCE_REQUIRED',
            'message': 'Cần xác nhận điều khoản mới trước khi nộp biên bản.',
          },
        ),
      );

      final appEx = AppException.fromDio(dioErr);
      expect(appEx.statusCode, 428);
      expect(appEx.errorCode, 'POLICY_ACCEPTANCE_REQUIRED');
      expect(appEx.message, contains('điều khoản mới'));
      expect(ApiClient.isPolicyAcceptanceRequiredError(dioErr), isTrue);
    });

    test('ApiClient emits onPolicyAcceptanceRequired when interceptor sees 428', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});
      final client = ApiClient(storageService: SecureStorageService());
      addTearDown(client.dispose);
      client.dio.httpClientAdapter = _Stub428Adapter();

      var emitted = 0;
      final sub = client.onPolicyAcceptanceRequired.listen((_) => emitted++);
      addTearDown(sub.cancel);

      await expectLater(
        client.dio.post('/api/v1/inspector/orders/1/start'),
        throwsA(isA<DioException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(emitted, greaterThanOrEqualTo(1));
    });
  });

  group('PolicyConsentNotifier State Machine', () {
    test('handles multi-policy sequential acceptance, 409 reload, offline block, and reset', () async {
      final repo = _FakePolicyRepository(
        pendingResponse: _sampleMultiPolicyPending(),
        versionDocuments: _sampleDocuments(),
      );
      final container = ProviderContainer(
        overrides: [
          policyRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(policyConsentNotifierProvider.notifier);

      // 1. Check pending -> 2 policies
      await notifier.checkPendingConsent();
      var state = container.read(policyConsentNotifierProvider);
      expect(state.requiresBlockingConsent, isTrue);
      expect(state.offlineBlocked, isFalse);
      expect(state.pending.pendingCount, 2);
      expect(state.currentPendingPolicy?.activePolicyVersionId, 'ver-tos-2');

      // 2. 409 Conflict reloads pending and returns false
      repo.failAcceptWith409 = true;
      final conflictOk = await notifier.acceptPendingPolicy(
        policyVersionId: 'ver-tos-2',
      );
      expect(conflictOk, isFalse);
      state = container.read(policyConsentNotifierProvider);
      expect(state.errorMessage, contains('cập nhật mới hơn'));
      expect(state.requiresBlockingConsent, isTrue);

      // 3. Accept policy #1 (TERMS_OF_SERVICE) -> advances to INSPECTOR_TERMS
      final firstOk = await notifier.acceptPendingPolicy(
        policyVersionId: 'ver-tos-2',
      );
      expect(firstOk, isTrue);
      expect(repo.acceptedCalls.last['source'], 'MOBILE_INSPECTOR');
      expect(repo.acceptedCalls.last['locale'], 'vi');
      state = container.read(policyConsentNotifierProvider);
      expect(state.pending.pendingCount, 1);
      expect(state.currentPendingPolicy?.policyType, 'INSPECTOR_TERMS');
      expect(state.requiresBlockingConsent, isTrue);

      // 4. Accept policy #2 (INSPECTOR_TERMS) -> clears blocking state
      final secondOk = await notifier.acceptPendingPolicy(
        policyVersionId: 'ver-ins-1',
      );
      expect(secondOk, isTrue);
      state = container.read(policyConsentNotifierProvider);
      expect(state.pending.pendingCount, 0);
      expect(state.requiresBlockingConsent, isFalse);

      // 5. Offline failure blocks consent without bypass
      repo.failPendingWithNetworkError = true;
      await notifier.checkPendingConsent(force: true);
      state = container.read(policyConsentNotifierProvider);
      expect(state.offlineBlocked, isTrue);
      expect(state.requiresBlockingConsent, isTrue);

      // 6. Reset clears everything (on logout)
      notifier.reset();
      state = container.read(policyConsentNotifierProvider);
      expect(state.offlineBlocked, isFalse);
      expect(state.requiresBlockingConsent, isFalse);
      expect(state.hasChecked, isFalse);
    });
  });

  group('PolicyReacceptanceDialog Widget Tests (360x800)', () {
    testWidgets('sequentially requires explicit unchecked consent with zero overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePolicyRepository(
        pendingResponse: _sampleMultiPolicyPending(),
        versionDocuments: _sampleDocuments(),
      );

      final container = ProviderContainer(
        overrides: [
          policyRepositoryProvider.overrideWithValue(repo),
          authProvider.overrideWith(_StubAuthenticatedInspectorAuth.new),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(policyConsentNotifierProvider.notifier)
          .checkPendingConsent();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: PolicyReacceptanceDialog(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify zero layout overflow and Policy #1 metadata
      expect(tester.takeException(), isNull);
      expect(find.text('Phiên bản 2.0.0'), findsOneWidget);
      expect(find.text('Toàn bộ người dùng'), findsOneWidget);
      expect(find.text('Điều khoản 1/2'), findsOneWidget);
      expect(
        find.textContaining('Cập nhật quy trình bảo vệ người dùng'),
        findsOneWidget,
      );

      // Checkbox MUST default to false (unchecked)
      final checkbox1 = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox1.value, isFalse);

      // Confirm button MUST be disabled until checked
      final confirmFinder = find.widgetWithText(ElevatedButton, 'Đồng ý & tiếp tục');
      expect(confirmFinder, findsOneWidget);
      expect(tester.widget<ElevatedButton>(confirmFinder).onPressed, isNull);

      // PopScope MUST block back navigation
      final popScope = tester.widget<PopScope>(find.byType(PopScope));
      expect(popScope.canPop, isFalse);

      // Check the box and confirm Policy #1 -> moves to INSPECTOR_TERMS
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(tester.widget<ElevatedButton>(confirmFinder).onPressed, isNotNull);

      await tester.tap(confirmFinder);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Nhân viên kiểm định'), findsOneWidget);
      expect(find.text('Phiên bản 1.0.0'), findsOneWidget);
      expect(find.text('Điều khoản 2/2'), findsOneWidget);

      // Checkbox MUST reset to unchecked for Policy #2
      final checkbox2 = tester.widget<Checkbox>(find.byType(Checkbox));
      expect(checkbox2.value, isFalse);
      final finalConfirm = find.widgetWithText(ElevatedButton, 'Xác nhận đồng ý');
      expect(finalConfirm, findsOneWidget);
      expect(tester.widget<ElevatedButton>(finalConfirm).onPressed, isNull);

      // Accept Policy #2
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(finalConfirm);
      await tester.pumpAndSettle();

      expect(repo.acceptedCalls.length, 2);
      expect(repo.acceptedCalls[0]['policyVersionId'], 'ver-tos-2');
      expect(repo.acceptedCalls[1]['policyVersionId'], 'ver-ins-1');
    });

    testWidgets('offline blocked state shows Retry and Logout with zero bypass at 360x800', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePolicyRepository(
        pendingResponse: const PendingPoliciesModel.empty(),
        versionDocuments: _sampleDocuments(),
      )..failPendingWithNetworkError = true;

      final container = ProviderContainer(
        overrides: [
          policyRepositoryProvider.overrideWithValue(repo),
          authProvider.overrideWith(_StubAuthenticatedInspectorAuth.new),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(policyConsentNotifierProvider.notifier)
          .checkPendingConsent();

      var loggedOut = false;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: PolicyReacceptanceDialog(
                onLogout: () async {
                  loggedOut = true;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Không thể xác minh điều khoản bắt buộc'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Đăng xuất'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Xác nhận đồng ý'), findsNothing);

      await tester.tap(find.text('Đăng xuất'));
      await tester.pumpAndSettle();
      expect(loggedOut, isTrue);
    });
  });

  group('TermsOfServiceScreen Enhanced Inspector View (360x800)', () {
    testWidgets('displays acceptance badge, applicable policy switcher, and version history', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final docs = _sampleDocuments();
      final repo = _FakePolicyRepository(
        pendingResponse: const PendingPoliciesModel.empty(),
        versionDocuments: docs,
        applicablePolicies: [docs['ver-tos-2']!, docs['ver-ins-1']!],
        publishedVersions: [docs['ver-tos-2']!, docs['ver-tos-1']!],
        acceptanceByType: {
          'TERMS_OF_SERVICE': PolicyAcceptanceStatusModel(
            policyType: 'TERMS_OF_SERVICE',
            audience: 'ALL_USERS',
            activePolicyVersionId: 'ver-tos-2',
            activeVersion: '2.0.0',
            activeTitle: docs['ver-tos-2']!.title,
            requiresAcceptance: false,
            acceptedCurrentVersion: true,
            acceptedAt: DateTime(2026, 11, 28, 9, 15),
          ),
          'INSPECTOR_TERMS': PolicyAcceptanceStatusModel(
            policyType: 'INSPECTOR_TERMS',
            audience: 'INSPECTOR',
            activePolicyVersionId: 'ver-ins-1',
            activeVersion: '1.0.0',
            activeTitle: docs['ver-ins-1']!.title,
            requiresAcceptance: false,
            acceptedCurrentVersion: true,
            acceptedAt: DateTime(2026, 11, 28, 9, 20),
          ),
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            policyRepositoryProvider.overrideWithValue(repo),
            authProvider.overrideWith(_StubAuthenticatedInspectorAuth.new),
          ],
          child: const MaterialApp(
            home: TermsOfServiceScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Phiên bản 2.0.0'), findsOneWidget);
      expect(
        find.textContaining('Đã đồng ý phiên bản 2.0.0 lúc 28/11/2026 09:15'),
        findsOneWidget,
      );
      expect(find.text('Điều khoản sử dụng chung'), findsOneWidget);
      expect(find.text('Điều khoản Nhân viên kiểm định'), findsOneWidget);

      // Switch to Inspector-specific policy
      await tester.tap(find.text('Điều khoản Nhân viên kiểm định'));
      await tester.pumpAndSettle();
      expect(find.text('Nhân viên kiểm định'), findsOneWidget);
      expect(
        find.textContaining('Đã đồng ý phiên bản 1.0.0 lúc 28/11/2026 09:20'),
        findsOneWidget,
      );

      // Switch back to TERMS_OF_SERVICE and open version history
      await tester.tap(find.text('Điều khoản sử dụng chung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem lịch sử phiên bản'));
      await tester.pumpAndSettle();

      expect(find.text('Phiên bản 1.0.0'), findsOneWidget);
      expect(find.text('Đã thay thế'), findsOneWidget);

      // Inspect historical version 1.0.0
      await tester.tap(find.text('Phiên bản 1.0.0'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Bạn đang xem phiên bản lịch sử 1.0.0'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
