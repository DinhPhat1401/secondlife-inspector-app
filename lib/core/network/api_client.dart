import 'dart:async';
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

  ApiClient._internal({
    required SecureStorageService storageService,
    required bool isSingleton,
  }) : _isSingleton = isSingleton {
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

  QueuedInterceptor _createAuthInterceptor() {
    return QueuedInterceptorsWrapper(
      onRequest: (options, handler) async {
        options.baseUrl = AppConfig.baseUrl;
        options.headers['ngrok-skip-browser-warning'] = 'true';

        final path = options.path;
        if (!path.startsWith('/api/auth/')) {
          final token = await storage.getAccessToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
        }
        return handler.next(options);
      },
      onError: (DioException error, handler) async {
        if (error.response?.statusCode == 401 &&
            !error.requestOptions.path.contains('/api/auth/')) {
          if (error.requestOptions.extra['authRetry'] == true) {
            await storage.clearAuth();
            if (!_sessionExpiredController.isClosed) {
              _sessionExpiredController.add(null);
            }
            return handler.next(error);
          }

          // Prevent duplicate concurrent refresh calls when another queued
          // request already refreshed and stored a new access token.
          final failedAuthHeader = error.requestOptions.headers['Authorization']
              ?.toString();
          final currentAccessToken = await storage.getAccessToken();
          if (currentAccessToken != null &&
              currentAccessToken.isNotEmpty &&
              failedAuthHeader != null &&
              failedAuthHeader != 'Bearer $currentAccessToken') {
            try {
              final retryOptions = error.requestOptions.copyWith(
                headers: {
                  ...error.requestOptions.headers,
                  'Authorization': 'Bearer $currentAccessToken',
                },
                extra: {...error.requestOptions.extra, 'authRetry': true},
              );
              return handler.resolve(await dio.fetch(retryOptions));
            } on DioException catch (retryError) {
              return handler.next(retryError);
            } catch (_) {
              return handler.next(error);
            }
          }

          final refreshToken = await storage.getRefreshToken();
          if (refreshToken == null || refreshToken.isEmpty) {
            await storage.clearAuth();
            if (!_sessionExpiredController.isClosed) {
              _sessionExpiredController.add(null);
            }
            return handler.next(error);
          }

          try {
            final refreshDio = Dio(
              BaseOptions(
                baseUrl: AppConfig.baseUrl,
                connectTimeout: AppConfig.connectTimeout,
                receiveTimeout: AppConfig.receiveTimeout,
                sendTimeout: AppConfig.sendTimeout,
                headers: {'ngrok-skip-browser-warning': 'true'},
              ),
            );
            final refreshResponse = await refreshDio.post(
              ApiEndpoints.refresh,
              data: {'refreshToken': refreshToken},
            );
            final data = refreshResponse.data;
            final payload = data is Map ? (data['data'] ?? data) : null;
            final newAccessToken = payload is Map
                ? payload['accessToken']
                : null;
            final newRefreshToken = payload is Map
                ? (payload['refreshToken'] ?? refreshToken)
                : refreshToken;
            if (newAccessToken == null || newAccessToken.toString().isEmpty) {
              throw StateError(
                'Refresh response did not include an access token',
              );
            }

            await storage.saveTokens(
              accessToken: newAccessToken.toString(),
              refreshToken: newRefreshToken.toString(),
            );
            final retryOptions = error.requestOptions.copyWith(
              headers: {
                ...error.requestOptions.headers,
                'Authorization': 'Bearer $newAccessToken',
              },
              extra: {...error.requestOptions.extra, 'authRetry': true},
            );
            return handler.resolve(await dio.fetch(retryOptions));
          } on DioException catch (refreshError) {
            // A temporary outage must not erase the persisted session.
            if (refreshError.response?.statusCode == 400 ||
                refreshError.response?.statusCode == 401 ||
                refreshError.response?.statusCode == 403) {
              await storage.clearAuth();
              if (!_sessionExpiredController.isClosed) {
                _sessionExpiredController.add(null);
              }
            }
            return handler.next(refreshError);
          } catch (_) {
            return handler.next(error);
          }
        }
        return handler.next(error);
      },
    );
  }

  void dispose() {
    if (!_isSingleton) {
      if (!_sessionExpiredController.isClosed) {
        _sessionExpiredController.close();
      }
      dio.close(force: true);
    }
  }
}
