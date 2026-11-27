import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:secondlife_app_inspector/core/config/app_config.dart';
import 'package:secondlife_app_inspector/core/network/api_client.dart';
import 'package:secondlife_app_inspector/core/storage/secure_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // These tests use a local HTTP fixture rather than the widget HTTP stub.
  HttpOverrides.global = null;
  late HttpServer server;
  late SecureStorageService storage;
  late ApiClient client;
  var refreshStatus = 503;
  var profileStatus = 401;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    await AppConfig.setCustomBaseUrl(
      'http://127.0.0.1:' + server.port.toString(),
    );
    storage = SecureStorageService();
    await storage.saveTokens(
      accessToken: 'old-token',
      refreshToken: 'refresh-token',
    );
    await storage.saveUser({
      'id': 'user-1',
      'email': 'user@example.com',
      'fullName': 'Saved user',
      'roles': ['INSPECTOR'],
    });
    client = ApiClient(storageService: storage);
    refreshStatus = 503;
    profileStatus = 401;
    server.listen((request) async {
      request.response.statusCode = request.uri.path == '/api/auth/refresh'
          ? refreshStatus
          : profileStatus;
      request.response.headers.contentType = ContentType.json;
      request.response.write('{"message":"Unavailable"}');
      await request.response.close();
    });
  });
  tearDown(() async {
    client.dispose();
    await server.close(force: true);
  });
  test('temporary refresh failure preserves tokens and cached user', () async {
    await expectLater(
      client.dio.get('/api/users/me'),
      throwsA(isA<DioException>()),
    );
    expect(await storage.getAccessToken(), 'old-token');
    expect(await storage.getRefreshToken(), 'refresh-token');
    expect((await storage.getUser())?['id'], 'user-1');
  });
  test('rejected refresh clears the persisted session', () async {
    refreshStatus = 401;
    await expectLater(
      client.dio.get('/api/users/me'),
      throwsA(isA<DioException>()),
    );
    expect(await storage.getAccessToken(), isNull);
    expect(await storage.getRefreshToken(), isNull);
    expect(await storage.getUser(), isNull);
  });
}
