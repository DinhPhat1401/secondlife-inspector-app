import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/core/auth/role_codes.dart';
import 'package:secondlife_app_inspector/core/router/app_router.dart';
import 'package:secondlife_app_inspector/features/auth/providers/auth_provider.dart';

class _FieldInspectorAuthNotifier extends AuthNotifier {
  @override
  AuthState build() {
    return const AuthState(
      isAuthenticated: true,
      inspectorId: 'ins-1',
      inspectorName: 'KTV Nam',
      roles: ['INSPECTOR'],
    );
  }
}

void main() {
  group('Inspector role normalization', () {
    test('accepts backend and Web role spellings', () {
      expect(hasInspectorRole(['INSPECTOR']), isTrue);
      expect(hasInspectorRole(['ROLE_INSPECTOR']), isTrue);
      expect(hasInspectorRole(['HUB_INSPECTOR']), isTrue);
    });

    test('does not promote other roles to inspector', () {
      expect(hasInspectorRole(['BUYER', 'SELLER']), isFalse);
      expect(hasInspectorRole(['STAFF']), isFalse);
      expect(hasInspectorRole(null), isFalse);
    });

    test('allows inspection roles to access the inspection app', () {
      expect(canAccessInspectorApp(['INSPECTOR']), isTrue);
      expect(canAccessInspectorApp(['ROLE_INSPECTION_CENTER']), isTrue);
    });

    testWidgets('mobile router has no wallet routes', (tester) async {
      final container = ProviderContainer(
        overrides: [authProvider.overrideWith(_FieldInspectorAuthNotifier.new)],
      );
      addTearDown(container.dispose);
      final router = container.read(routerProvider);
      addTearDown(router.dispose);

      expect(
        router.configuration.findMatch(Uri.parse('/wallet')).isError,
        isTrue,
      );
      expect(
        router.configuration.findMatch(Uri.parse('/inspector/wallet')).isError,
        isTrue,
      );
      expect(
        router.configuration.findMatch(Uri.parse('/dashboard')).isError,
        isFalse,
      );
    });
  });
}
