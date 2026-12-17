import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import '../config/app_config.dart';
import '../storage/secure_storage_service.dart';
import 'api_endpoints.dart';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal(
    storageService: SecureStorageService(),
    isSingleton: true,
  );

  factory ApiClient({SecureStorageService? storageService}) {
    if (storageService == null) {
      return _instance;
    }
    return ApiClient._internal(
      storageService: storageService,
      isSingleton: false,
    );
  }

  late final Dio dio;
  late final SecureStorageService storage;
  final bool _isSingleton;

  final _sessionExpiredController = StreamController<void>.broadcast();
  Stream<void> get onSessionExpired => _sessionExpiredController.stream;

  final _policyAcceptanceRequiredController =
      StreamController<void>.broadcast();
  Stream<void> get onPolicyAcceptanceRequired =>
      _policyAcceptanceRequiredController.stream;

  ApiClient._internal({
    required SecureStorageService storageService,
    required this._isSingleton,
  }) {
    storage = storageService;
    dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.baseUrl,
        connectTimeout: AppConfig.connectTimeout,
        sendTimeout: AppConfig.sendTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'ngrok-skip-browser-warning': 'true',
        },
      ),
    );

    dio.interceptors.add(_createAuthInterceptor());
  }

  void updateBaseUrl(String baseUrl) {
    dio.options.baseUrl = baseUrl;
  }

  Dio _createBareDio() {
    return Dio(
      BaseOptions(
        baseUrl: AppConfig.baseUrl,
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        sendTimeout: AppConfig.sendTimeout,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'ngrok-skip-browser-warning': 'true',
        },
      ),
    );
  }

  void _emitSessionExpired() {
    if (!_sessionExpiredController.isClosed) {
      _sessionExpiredController.add(null);
    }
  }

  void _emitPolicyAcceptanceRequired() {
    if (!_policyAcceptanceRequiredController.isClosed) {
      _policyAcceptanceRequiredController.add(null);
    }
  }

  static bool isPolicyAcceptanceRequiredError(DioException error) {
    if (error.response?.statusCode == 428) return true;
    final data = error.response?.data;
    if (data is Map) {
      final code = (data['code'] ?? data['errorCode'])?.toString().trim();
      if (code == 'POLICY_ACCEPTANCE_REQUIRED') return true;
    }
    return false;
  }

  static bool isJwtExpiringSoon(
    String token, {
    Duration leeway = const Duration(seconds: 30),
  }) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is! Map || payload['exp'] is! num) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        (payload['exp'] as num).toInt() * 1000,
        isUtc: true,
      );
      return DateTime.now().toUtc().add(leeway).isAfter(expiry);
    } catch (_) {
      return false;
    }
  }

  Future<String?> refreshAccessToken() async {
    final refreshToken = await storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await storage.clearAuth();
      _emitSessionExpired();
      return null;
    }

    final refreshDio = _createBareDio();
    try {
      final refreshResponse = await refreshDio.post(
        ApiEndpoints.refresh,
        data: {'refreshToken': refreshToken},
      );
      final data = refreshResponse.data;
      final payload = data is Map ? (data['data'] ?? data) : null;
      final newAccessToken = payload is Map ? payload['accessToken'] : null;
      final newRefreshToken = payload is Map
          ? (payload['refreshToken'] ?? refreshToken)
          : refreshToken;
      if (newAccessToken == null || newAccessToken.toString().isEmpty) {
        throw StateError('Refresh response did not include an access token');
      }

      await storage.saveTokens(
        accessToken: newAccessToken.toString(),
        refreshToken: newRefreshToken.toString(),
      );
      return newAccessToken.toString();
    } on DioException catch (refreshError) {
      final status = refreshError.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) {
        await storage.clearAuth();
        _emitSessionExpired();
      }
      rethrow;
    } finally {
      refreshDio.close(force: true);
    }
  }

  QueuedInterceptor _createAuthInterceptor() {
    return QueuedInterceptorsWrapper(
      onRequest: (options, handler) async {
        options.baseUrl = AppConfig.baseUrl;
        options.headers['ngrok-skip-browser-warning'] = 'true';

        final path = options.path;
        if (!path.startsWith('/api/auth/login') &&
            !path.startsWith('/api/auth/register') &&
            !path.startsWith('/api/auth/refresh') &&
            !path.startsWith('/api/auth/forgot-password') &&
            !path.startsWith('/api/auth/reset-password')) {
          var token = await storage.getAccessToken();
          if (token != null &&
              token.isNotEmpty &&
              isJwtExpiringSoon(token)) {
            try {
              final refreshed = await refreshAccessToken();
              if (refreshed != null && refreshed.isNotEmpty) {
                token = refreshed;
              }
            } catch (_) {
              token = await storage.getAccessToken();
            }
          }
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          } else {
            options.headers.remove('Authorization');
          }
        }
        return handler.next(options);
      },
      onError: (DioException error, handler) async {
        if (error.response?.statusCode == 401 &&
            !error.requestOptions.path.contains('/api/auth/')) {
          if (error.requestOptions.extra['authRetry'] == true) {
            await storage.clearAuth();
            _emitSessionExpired();
            return handler.next(error);
          }

          final failedAuthHeader =
              error.requestOptions.headers['Authorization']?.toString();
          final currentAccessToken = await storage.getAccessToken();
          if (currentAccessToken != null &&
              currentAccessToken.isNotEmpty &&
              failedAuthHeader != null &&
              failedAuthHeader != 'Bearer $currentAccessToken') {
            return _retryWithBareDio(error, currentAccessToken, handler);
          }

          final refreshToken = await storage.getRefreshToken();
          if (refreshToken == null || refreshToken.isEmpty) {
            await storage.clearAuth();
            _emitSessionExpired();
            return handler.next(error);
          }

          try {
            final newAccessToken = await refreshAccessToken();
            if (newAccessToken == null || newAccessToken.isEmpty) {
              return handler.next(error);
            }
            return _retryWithBareDio(error, newAccessToken, handler);
          } on DioException catch (refreshError) {
            return handler.next(refreshError);
          } catch (_) {
            return handler.next(error);
          }
        }
        if (isPolicyAcceptanceRequiredError(error)) {
          _emitPolicyAcceptanceRequired();
        }
        return handler.next(error);
      },
    );
  }

  Future<void> _retryWithBareDio(
    DioException originalError,
    String accessToken,
    ErrorInterceptorHandler handler,
  ) async {
    final retryDio = _createBareDio();
    try {
      final retryOptions = originalError.requestOptions.copyWith(
        baseUrl: AppConfig.baseUrl,
        headers: {
          ...originalError.requestOptions.headers,
          'Authorization': 'Bearer $accessToken',
          'ngrok-skip-browser-warning': 'true',
        },
        extra: {...originalError.requestOptions.extra, 'authRetry': true},
      );
      return handler.resolve(await retryDio.fetch(retryOptions));
    } on DioException catch (retryError) {
      if (retryError.response?.statusCode == 401) {
        await storage.clearAuth();
        _emitSessionExpired();
      } else if (isPolicyAcceptanceRequiredError(retryError)) {
        _emitPolicyAcceptanceRequired();
      }
      return handler.next(retryError);
    } catch (_) {
      return handler.next(originalError);
    } finally {
      retryDio.close(force: true);
    }
  }

  void dispose() {
    if (!_isSingleton) {
      if (!_sessionExpiredController.isClosed) {
        _sessionExpiredController.close();
      }
      if (!_policyAcceptanceRequiredController.isClosed) {
        _policyAcceptanceRequiredController.close();
      }
      dio.close(force: true);
    }
  }
}
