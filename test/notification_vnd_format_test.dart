import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/features/notifications/presentation/inspector_notifications_screen.dart';

void main() {
  group('Inspector notification VND formatter', () {
    test('formats raw VND amounts cleanly without breaking Vietnamese text', () {
      expect(
        formatVndAmountsInText('Thù lao kiểm định +940000.00 VND đã cộng ví'),
        'Thù lao kiểm định +940.000 VND đã cộng ví',
      );
      expect(
        formatVndAmountsInText('Tổng giá trị 11550000 VND và 940,000.00 VNĐ'),
        'Tổng giá trị 11.550.000 VND và 940.000 VNĐ',
      );
      expect(
        formatVndAmountsInText('Đã hoàn tất 5000 đơn kiểm định (200.000 đ)'),
        'Đã hoàn tất 5000 đơn kiểm định (200.000 đ)',
      );
    });
  });
}
