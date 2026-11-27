import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/core/auth/role_codes.dart';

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
  });
}
