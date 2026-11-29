import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/error_handler.dart';
import '../domain/policy_models.dart';

class _CachedPolicyEntry {
  final PolicyVersionModel policy;
  final DateTime cachedAt;

  const _CachedPolicyEntry({
    required this.policy,
    required this.cachedAt,
  });
}

class PolicyRepository {
  final ApiClient client;
  final Map<String, _CachedPolicyEntry> _currentCache = {};

  PolicyRepository({required this.client});

  Map<String, dynamic>? _unwrapMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      if (raw['data'] is Map<String, dynamic>) {
        return raw['data'] as Map<String, dynamic>;
      }
      if (raw['data'] is Map) {
        return Map<String, dynamic>.from(raw['data'] as Map);
      }
      return raw;
    }
    if (raw is Map) {
      final mapped = Map<String, dynamic>.from(raw);
      if (mapped['data'] is Map) {
        return Map<String, dynamic>.from(mapped['data'] as Map);
      }
      return mapped;
    }
    return null;
  }

  List<dynamic>? _unwrapList(dynamic raw) {
    if (raw is List) return raw;
    if (raw is Map) {
      final data = raw['data'];
      if (data is List) return data;
      if (data is Map && data['content'] is List) {
        return data['content'] as List;
      }
    }
    return null;
  }

  Map<String, dynamic> _buildScopeQuery({
    String type = 'TERMS_OF_SERVICE',
    String? audience,
    String language = 'vi',
  }) {
    return {
      'type': type,
      if (audience != null && audience.trim().isNotEmpty)
        'audience': audience.trim(),
      'language': language,
    };
  }

  String _cacheKey(String type, String? audience, String language) =>
      '$type|${audience ?? ''}|$language';

  Future<PolicyVersionModel> getCurrentPolicy({
    String type = 'TERMS_OF_SERVICE',
    String? audience,
    String language = 'vi',
    bool forceRefresh = false,
  }) async {
    final key = _cacheKey(type, audience, language);
    final cached = _currentCache[key];
    if (!forceRefresh &&
        cached != null &&
        DateTime.now().difference(cached.cachedAt) <
            const Duration(minutes: 1)) {
      return cached.policy;
    }

    final response = await client.dio.get(
      ApiEndpoints.policyCurrent,
      queryParameters: _buildScopeQuery(
        type: type,
        audience: audience,
        language: language,
      ),
    );
    final data = _unwrapMap(response.data);
    if (data == null) {
      throw const AppException(
        message: 'Không thể tải nội dung Điều khoản sử dụng hiện hành.',
      );
    }
    final model = PolicyVersionModel.fromJson(data);
    _currentCache[key] = _CachedPolicyEntry(
      policy: model,
      cachedAt: DateTime.now(),
    );
    return model;
  }

  Future<PolicyVersionModel> getPolicyVersion(String versionId) async {
    final response = await client.dio.get(
      ApiEndpoints.policyVersionById(versionId),
    );
    final data = _unwrapMap(response.data);
    if (data == null) {
      throw const AppException(
        message: 'Không thể tải chi tiết phiên bản điều khoản.',
      );
    }
    return PolicyVersionModel.fromJson(data);
  }

  Future<List<PolicyVersionModel>> listPublishedVersions({
    String type = 'TERMS_OF_SERVICE',
    String? audience,
    String language = 'vi',
  }) async {
    final response = await client.dio.get(
      ApiEndpoints.policyVersions,
      queryParameters: _buildScopeQuery(
        type: type,
        audience: audience,
        language: language,
      ),
    );
    final list = _unwrapList(response.data);
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map(
          (entry) => PolicyVersionModel.fromJson(
            Map<String, dynamic>.from(entry),
          ),
        )
        .toList();
  }

  /// Fetches all ACTIVE policies strictly matched by Backend against the
  /// authenticated account's exact roles (e.g. ALL_USERS + INSPECTOR, never
  /// conflated with INSPECTION_CENTER).
  Future<List<PolicyVersionModel>> getApplicablePolicies({
    String language = 'vi',
  }) async {
    final response = await client.dio.get(
      ApiEndpoints.policyApplicable,
      queryParameters: {'language': language},
    );
    final list = _unwrapList(response.data);
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map(
          (entry) => PolicyVersionModel.fromJson(
            Map<String, dynamic>.from(entry),
          ),
        )
        .toList();
  }

  Future<PolicyAcceptanceStatusModel> getAcceptanceStatus({
    String type = 'TERMS_OF_SERVICE',
    String? audience,
    String language = 'vi',
  }) async {
    final response = await client.dio.get(
      ApiEndpoints.policyAcceptanceStatus,
      queryParameters: _buildScopeQuery(
        type: type,
        audience: audience,
        language: language,
      ),
    );
    final data = _unwrapMap(response.data);
    if (data == null) {
      throw const AppException(
        message: 'Không thể kiểm tra trạng thái chấp thuận chính sách.',
      );
    }
    return PolicyAcceptanceStatusModel.fromJson(data);
  }

  /// Fetches all mandatory policies pending consent for the authenticated
  /// inspector account directly from Backend.
  Future<PendingPoliciesModel> getPendingPolicies({String? language}) async {
    final response = await client.dio.get(
      ApiEndpoints.policyAcceptancePending,
      queryParameters: (language != null && language.trim().isNotEmpty)
          ? {'language': language.trim()}
          : null,
    );
    final map = _unwrapMap(response.data);
    if (map != null) {
      return PendingPoliciesModel.fromJson(map);
    }
    final list = _unwrapList(response.data);
    if (list != null) {
      return PendingPoliciesModel.fromJson({'pendingPolicies': list});
    }
    throw const AppException(
      message: 'Không thể kiểm tra danh sách điều khoản bắt buộc.',
    );
  }

  Future<PolicyAcceptanceStatusModel> acceptPolicy({
    required String policyVersionId,
    String source = 'MOBILE_INSPECTOR',
    String context = 'POLICY_UPDATE',
    String locale = 'vi',
  }) async {
    final response = await client.dio.post(
      ApiEndpoints.policyAcceptance,
      data: {
        'policyVersionId': policyVersionId,
        'accepted': true,
        'source': source,
        'context': context,
        'locale': locale,
      },
    );
    final data = _unwrapMap(response.data);
    if (data == null) {
      throw const AppException(
        message: 'Không thể ghi nhận xác nhận chính sách.',
      );
    }
    clearCache();
    return PolicyAcceptanceStatusModel.fromJson(data);
  }

  void clearCache() {
    _currentCache.clear();
  }
}

class PolicyConsentState {
  final bool isChecking;
  final bool isSubmitting;
  final bool hasChecked;
  final bool offlineBlocked;
  final PendingPoliciesModel pending;
  final String? errorMessage;

  const PolicyConsentState({
    this.isChecking = false,
    this.isSubmitting = false,
    this.hasChecked = false,
    this.offlineBlocked = false,
    this.pending = const PendingPoliciesModel.empty(),
    this.errorMessage,
  });

  bool get requiresBlockingConsent =>
      pending.requiresBlockingConsent || offlineBlocked;

  PolicyAcceptanceStatusModel? get currentPendingPolicy =>
      pending.pendingPolicies.isNotEmpty ? pending.pendingPolicies.first : null;

  PolicyConsentState copyWith({
    bool? isChecking,
    bool? isSubmitting,
    bool? hasChecked,
    bool? offlineBlocked,
    PendingPoliciesModel? pending,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PolicyConsentState(
      isChecking: isChecking ?? this.isChecking,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      hasChecked: hasChecked ?? this.hasChecked,
      offlineBlocked: offlineBlocked ?? this.offlineBlocked,
      pending: pending ?? this.pending,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PolicyConsentNotifier extends Notifier<PolicyConsentState> {
  @override
  PolicyConsentState build() => const PolicyConsentState();

  int? _extractStatusCode(Object error) {
    if (error is AppException) return error.statusCode;
    if (error is DioException) return error.response?.statusCode;
    return null;
  }

  Future<void> checkPendingConsent({bool force = false}) async {
    if (state.isChecking && !force) return;
    state = state.copyWith(isChecking: true, clearError: true);

    try {
      final result = await ref
          .read(policyRepositoryProvider)
          .getPendingPolicies();
      if (!ref.mounted) return;
      state = PolicyConsentState(
        isChecking: false,
        isSubmitting: false,
        hasChecked: true,
        offlineBlocked: false,
        pending: result,
        errorMessage: null,
      );
    } catch (e) {
      if (!ref.mounted) return;
      final statusCode = _extractStatusCode(e);
      if (statusCode == 401) {
        state = state.copyWith(isChecking: false, clearError: true);
        return;
      }
      // Never allow bypassing consent when offline or when verification fails.
      state = state.copyWith(
        isChecking: false,
        isSubmitting: false,
        hasChecked: true,
        offlineBlocked: true,
        errorMessage: AppException.messageFromError(
          e,
          fallback:
              'Không thể kết nối máy chủ để xác minh điều khoản bắt buộc. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
      );
    }
  }

  Future<bool> acceptPendingPolicy({
    required String policyVersionId,
    String context = 'POLICY_UPDATE',
    String locale = 'vi',
  }) async {
    if (state.isSubmitting) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      await ref.read(policyRepositoryProvider).acceptPolicy(
            policyVersionId: policyVersionId,
            source: 'MOBILE_INSPECTOR',
            context: context,
            locale: locale,
          );
      if (!ref.mounted) return false;

      // Re-query backend to confirm remaining mandatory policies sequentially.
      final nextPending = await ref
          .read(policyRepositoryProvider)
          .getPendingPolicies();
      if (!ref.mounted) return false;
      state = PolicyConsentState(
        isChecking: false,
        isSubmitting: false,
        hasChecked: true,
        offlineBlocked: false,
        pending: nextPending,
        errorMessage: null,
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      final statusCode = _extractStatusCode(e);
      if (statusCode == 409) {
        // Active policy version changed while the user was reading: reload.
        await checkPendingConsent(force: true);
        if (!ref.mounted) return false;
        state = state.copyWith(
          isSubmitting: false,
          errorMessage:
              'Phiên bản điều khoản vừa được cập nhật mới hơn. Vui lòng đọc kỹ và xác nhận lại phiên bản hiện hành.',
        );
        return false;
      }
      if (statusCode == 401) {
        state = state.copyWith(isSubmitting: false, clearError: true);
        return false;
      }
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: AppException.messageFromError(
          e,
          fallback:
              'Không thể ghi nhận xác nhận điều khoản. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
      );
      return false;
    }
  }

  void reset() {
    state = const PolicyConsentState();
  }
}

final policyRepositoryProvider = Provider<PolicyRepository>((ref) {
  return PolicyRepository(client: ApiClient());
});

final policyConsentNotifierProvider =
    NotifierProvider<PolicyConsentNotifier, PolicyConsentState>(
  PolicyConsentNotifier.new,
);

final currentTermsPolicyProvider = FutureProvider<PolicyVersionModel>((ref) {
  return ref.watch(policyRepositoryProvider).getCurrentPolicy();
});
