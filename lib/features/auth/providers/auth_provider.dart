import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/error_handler.dart';
import '../../../core/storage/secure_storage_service.dart';
import '../../../core/auth/role_codes.dart';
import '../../inspection/providers/inspection_provider.dart';
import '../../inspection/providers/inspector_stats_provider.dart';
import '../../policy/data/policy_repository.dart';

class AuthState {
  final bool isAuthenticated;
  final bool isLoading;
  final String? errorMessage;
  final String inspectorId;
  final String inspectorName;
  final String email;
  final String badgeTitle;
  final String? badgeCode;
  final String? stationHubId;
  final String? stationHubName;
  final String? certificationTitle;
  final String? phone;
  final String? avatarUrl;
  final double rating;
  final int completedJobs;
  final double monthlyEarnings;
  final List<String> roles;

  const AuthState({
    this.isAuthenticated = false,
    this.isLoading = false,
    this.errorMessage,
    this.inspectorId = '',
    this.inspectorName = '',
    this.email = '',
    this.badgeTitle = 'Kỹ Thuật Viên Kiểm Định',
    this.badgeCode,
    this.stationHubId,
    this.stationHubName,
    this.certificationTitle,
    this.phone,
    this.avatarUrl,
    this.rating = 0.0,
    this.completedJobs = 0,
    this.monthlyEarnings = 0.0,
    this.roles = const [],
  });

  bool get hasInspectorRole => roles.contains('INSPECTOR');

  AuthState copyWith({
    bool? isAuthenticated,
    bool? isLoading,
    String? errorMessage,
    String? inspectorId,
    String? inspectorName,
    String? email,
    String? badgeTitle,
    String? badgeCode,
    String? stationHubId,
    String? stationHubName,
    String? certificationTitle,
    String? phone,
    String? avatarUrl,
    double? rating,
    int? completedJobs,
    double? monthlyEarnings,
    List<String>? roles,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      inspectorId: inspectorId ?? this.inspectorId,
      inspectorName: inspectorName ?? this.inspectorName,
      email: email ?? this.email,
      badgeTitle: badgeTitle ?? this.badgeTitle,
      badgeCode: badgeCode ?? this.badgeCode,
      stationHubId: stationHubId ?? this.stationHubId,
      stationHubName: stationHubName ?? this.stationHubName,
      certificationTitle: certificationTitle ?? this.certificationTitle,
      phone: phone ?? this.phone,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      rating: rating ?? this.rating,
      completedJobs: completedJobs ?? this.completedJobs,
      monthlyEarnings: monthlyEarnings ?? this.monthlyEarnings,
      roles: roles ?? this.roles,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  final SecureStorageService _storage = SecureStorageService();
  final ApiClient _apiClient = ApiClient();
  StreamSubscription<void>? _sessionSub;

  @override
  AuthState build() {
    _sessionSub?.cancel();
    _sessionSub = _apiClient.onSessionExpired.listen((_) {
      _handleSessionExpired();
    });
    ref.onDispose(() {
      _sessionSub?.cancel();
    });

    Future.microtask(() => _loadStoredSession());
    return const AuthState(isLoading: true);
  }

  void _clearSessionScopedProviders() {
    if (!ref.mounted) return;
    ref.invalidate(inspectionProvider);
    ref.invalidate(inspectorStatsProvider);
    ref.read(policyConsentNotifierProvider.notifier).reset();
    ref.read(policyRepositoryProvider).clearCache();
  }

  void _handleSessionExpired() {
    state = const AuthState(
      isAuthenticated: false,
      isLoading: false,
      errorMessage: 'Phiên làm việc đã hết hạn. Vui lòng đăng nhập lại.',
    );
    _clearSessionScopedProviders();
  }

  Future<void> checkAuth() async {
    await _loadStoredSession();
  }

  Future<void> _loadStoredSession() async {
    state = state.copyWith(isLoading: true);
    var token = await _storage.getAccessToken();
    final user = await _storage.getUser();

    if (token == null || token.trim().isEmpty) {
      final refreshToken = await _storage.getRefreshToken();
      if (refreshToken == null || refreshToken.trim().isEmpty) {
        state = state.copyWith(isAuthenticated: false, isLoading: false);
        return;
      }
      try {
        token = await _apiClient.refreshAccessToken();
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        final temporaryFailure =
            code == null || code == 408 || code == 429 || code >= 500;
        if (temporaryFailure &&
            await _storage.getRefreshToken() != null &&
            user != null &&
            canAccessInspectorApp(user['roles'])) {
          state = state.copyWith(
            isAuthenticated: true,
            isLoading: false,
            roles: normalizeRoleCodes(user['roles']),
            email: user['email'] ?? state.email,
            inspectorId: user['id']?.toString() ?? state.inspectorId,
            inspectorName:
                user['fullName'] ?? user['name'] ?? state.inspectorName,
            badgeCode: user['badgeCode']?.toString(),
            stationHubId: user['stationHubId']?.toString(),
            stationHubName: user['stationHubName']?.toString(),
            certificationTitle: user['certificationTitle']?.toString(),
            phone: user['phone']?.toString(),
            avatarUrl: user['avatarUrl']?.toString(),
          );
          return;
        }
        state = const AuthState(isAuthenticated: false, isLoading: false);
        return;
      } catch (_) {
        state = const AuthState(isAuthenticated: false, isLoading: false);
        return;
      }
      if (token == null || token.trim().isEmpty) {
        state = const AuthState(isAuthenticated: false, isLoading: false);
        return;
      }
    }

    try {
      final response = await _apiClient.dio.get(ApiEndpoints.me);
      final raw = response.data;
      final data = (raw is Map && raw.containsKey('data')) ? raw['data'] : raw;
      if (data is Map<String, dynamic>) {
        final roles = normalizeRoleCodes(data['roles']);
        if (!canAccessInspectorApp(roles)) {
          await _storage.clearAuth();
          state = const AuthState(
            isAuthenticated: false,
            isLoading: false,
            errorMessage:
                'Tài khoản này không có quyền truy cập ứng dụng kiểm định.',
          );
          return;
        }
        state = state.copyWith(
          isAuthenticated: true,
          isLoading: false,
          roles: roles,
          inspectorId: data['id']?.toString() ?? state.inspectorId,
          inspectorName:
              data['fullName'] ?? data['name'] ?? state.inspectorName,
          email: data['email'] ?? state.email,
          badgeCode: data['badgeCode']?.toString() ?? state.badgeCode,
          stationHubId: data['stationHubId']?.toString() ?? state.stationHubId,
          stationHubName:
              data['stationHubName']?.toString() ?? state.stationHubName,
          certificationTitle:
              data['certificationTitle']?.toString() ??
              state.certificationTitle,
          phone: data['phone']?.toString() ?? state.phone,
          avatarUrl: data['avatarUrl']?.toString() ?? state.avatarUrl,
        );
        await _storage.saveUser(Map<String, dynamic>.from(data));
        return;
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 ||
          await _storage.getAccessToken() == null) {
        await _storage.clearAuth();
        state = const AuthState(isAuthenticated: false, isLoading: false);
        return;
      }
      // Only trust a cached session after a previous API response stored the
      // actual backend roles. Older builds wrote a hard-coded role field.
      if (user != null && canAccessInspectorApp(user['roles'])) {
        state = state.copyWith(
          isAuthenticated: true,
          isLoading: false,
          roles: normalizeRoleCodes(user['roles']),
          email: user['email'] ?? state.email,
          inspectorId: user['id']?.toString() ?? state.inspectorId,
          inspectorName:
              user['fullName'] ?? user['name'] ?? state.inspectorName,
          badgeCode: user['badgeCode']?.toString(),
          stationHubId: user['stationHubId']?.toString(),
          stationHubName: user['stationHubName']?.toString(),
          certificationTitle: user['certificationTitle']?.toString(),
          phone: user['phone']?.toString(),
          avatarUrl: user['avatarUrl']?.toString(),
        );
        return;
      }
    } catch (_) {
      if (user != null && canAccessInspectorApp(user['roles'])) {
        state = state.copyWith(
          isAuthenticated: true,
          isLoading: false,
          roles: normalizeRoleCodes(user['roles']),
          email: user['email'] ?? state.email,
          inspectorId: user['id']?.toString() ?? state.inspectorId,
          inspectorName:
              user['fullName'] ?? user['name'] ?? state.inspectorName,
          badgeCode: user['badgeCode']?.toString() ?? state.badgeCode,
          stationHubId: user['stationHubId']?.toString() ?? state.stationHubId,
          stationHubName:
              user['stationHubName']?.toString() ?? state.stationHubName,
          certificationTitle:
              user['certificationTitle']?.toString() ??
              state.certificationTitle,
          phone: user['phone']?.toString() ?? state.phone,
          avatarUrl: user['avatarUrl']?.toString() ?? state.avatarUrl,
        );
        return;
      }
    }

    await _storage.clearAuth();
    state = const AuthState(isAuthenticated: false, isLoading: false);
  }

  Future<bool> fetchProfile() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.me);
      final raw = response.data;
      final data = (raw is Map && raw.containsKey('data')) ? raw['data'] : raw;
      if (data is Map<String, dynamic>) {
        final roles = normalizeRoleCodes(data['roles']);
        if (!canAccessInspectorApp(roles)) {
          await _storage.clearAuth();
          state = const AuthState(
            isAuthenticated: false,
            isLoading: false,
            errorMessage:
                'Tài khoản này không có quyền truy cập ứng dụng kiểm định.',
          );
          return false;
        }
        state = state.copyWith(
          isAuthenticated: true,
          roles: roles,
          inspectorId: data['id']?.toString() ?? state.inspectorId,
          inspectorName:
              data['fullName'] ?? data['name'] ?? state.inspectorName,
          email: data['email'] ?? state.email,
          badgeCode: data['badgeCode']?.toString() ?? state.badgeCode,
          stationHubId: data['stationHubId']?.toString() ?? state.stationHubId,
          stationHubName:
              data['stationHubName']?.toString() ?? state.stationHubName,
          certificationTitle:
              data['certificationTitle']?.toString() ??
              state.certificationTitle,
          phone: data['phone']?.toString() ?? state.phone,
          avatarUrl: data['avatarUrl']?.toString() ?? state.avatarUrl,
        );
        await _storage.saveUser(Map<String, dynamic>.from(data));
        return true;
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        await logout();
        return false;
      }
    } catch (_) {}
    return canAccessInspectorApp(state.roles);
  }

  Future<bool> login(
    String email,
    String password, {
    required bool acceptTerms,
    required String acceptedPolicyVersionId,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final response = await _apiClient.dio.post(
        ApiEndpoints.login,
        data: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'acceptTerms': acceptTerms,
          'acceptedPolicyVersionId': acceptedPolicyVersionId,
          'acceptanceSource': 'MOBILE_INSPECTOR',
        },
      );

      final raw = response.data;
      final data = (raw is Map && raw.containsKey('data')) ? raw['data'] : raw;

      String? token;
      String? refreshToken;
      Map<String, dynamic> userMap = {};

      if (data is Map<String, dynamic>) {
        token = data['accessToken'] ?? data['token'];
        refreshToken = data['refreshToken'];
        if (data['user'] is Map<String, dynamic>) {
          userMap = data['user'] as Map<String, dynamic>;
        } else {
          userMap = data;
        }
      }

      if (token == null || token.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Phản hồi từ máy chủ không hợp lệ: thiếu mã truy cập',
        );
        return false;
      }

      final actualRoles = normalizeRoleCodes(
        data is Map<String, dynamic>
            ? data['roles'] ?? userMap['roles']
            : userMap['roles'],
      );
      if (!canAccessInspectorApp(actualRoles)) {
        await _storage.clearAuth();
        state = state.copyWith(
          isAuthenticated: false,
          isLoading: false,
          errorMessage:
              'Tài khoản này không có quyền truy cập ứng dụng kiểm định.',
        );
        return false;
      }

      await _storage.saveTokens(accessToken: token, refreshToken: refreshToken);

      final resolvedName = userMap['fullName'] ?? userMap['name'] ?? email;
      final resolvedId = userMap['id']?.toString() ?? '';

      await _storage.saveUser({
        'id': resolvedId,
        'email': email,
        'fullName': resolvedName,
        'roles': actualRoles,
      });

      state = state.copyWith(
        isAuthenticated: true,
        isLoading: false,
        roles: actualRoles,
        email: email,
        inspectorId: resolvedId,
        inspectorName: resolvedName,
      );

      return await fetchProfile();
    } on DioException catch (e) {
      final err = AppException.fromDio(e);
      state = state.copyWith(
        isLoading: false,
        errorMessage: err.statusCode == 401
            ? (e.response?.data is Map &&
                    (e.response?.data['message']?.toString().trim().isNotEmpty ??
                        false)
                ? err.message
                : 'Email hoặc mật khẩu không chính xác.')
            : err.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: AppException.messageFromError(
          e,
          fallback:
              'Email hoặc mật khẩu không chính xác hoặc lỗi kết nối máy chủ.',
        ),
      );
      return false;
    }
  }

  Future<void> updateProfile({
    required String fullName,
    String? phone,
  }) async {
    try {
      final response = await _apiClient.dio.patch(
        ApiEndpoints.me,
        data: {
          'fullName': fullName.trim(),
          if (phone != null) 'phone': phone.trim(),
        },
      );
      final raw = response.data;
      final data = (raw is Map && raw.containsKey('data')) ? raw['data'] : raw;
      if (data is Map<String, dynamic>) {
        final nextName =
            (data['fullName'] ?? data['name'] ?? fullName).toString().trim();
        final nextPhone = (data['phone'] ?? phone)?.toString().trim();
        state = state.copyWith(
          inspectorName: nextName.isNotEmpty ? nextName : state.inspectorName,
          phone: nextPhone ?? state.phone,
          errorMessage: null,
        );
        final cached = await _storage.getUser();
        await _storage.saveUser({
          ...?cached,
          ...data,
        });
      }
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    try {
      await _apiClient.dio.post(
        ApiEndpoints.changePassword,
        data: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
          'confirmPassword': confirmPassword,
        },
      );
    } on DioException catch (e) {
      throw AppException.fromDio(e);
    }
  }

  Future<void> logout() async {
    try {
      final refreshToken = await _storage.getRefreshToken();
      if (refreshToken != null) {
        await _apiClient.dio.post(
          ApiEndpoints.logout,
          data: {'refreshToken': refreshToken},
        );
      }
    } catch (_) {}
    await _storage.clearAuth();
    state = const AuthState(isAuthenticated: false, isLoading: false);
    _clearSessionScopedProviders();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(() {
  return AuthNotifier();
});
