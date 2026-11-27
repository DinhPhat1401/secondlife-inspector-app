import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/features/auth/providers/auth_provider.dart';
import 'package:secondlife_app_inspector/features/inspection/models/checklist_item.dart';
import 'package:secondlife_app_inspector/features/inspection/models/inspection_order.dart';
import 'package:secondlife_app_inspector/features/inspection/presentation/widgets/digital_inspection_certificate_sheet.dart';
import 'package:secondlife_app_inspector/features/inspection/providers/inspector_stats_provider.dart';
import 'package:secondlife_app_inspector/features/profile/presentation/inspector_profile_screen.dart';

class _StubInspectorAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
    isAuthenticated: true,
    isLoading: false,
    inspectorId: 'insp-u-1',
    inspectorName: 'KTV Lê Hoàng Nam',
    email: 'nam.ktv@secondlife.vn',
    phone: '0909123456',
    stationHubName: 'Hub Quận 7 TP.HCM',
    certificationTitle: 'KTV Điện Lạnh Bậc 2',
    roles: ['INSPECTOR'],
  );
}

class _StubInspectorStats extends InspectorStatsNotifier {
  @override
  InspectorStatsState build() =>
      const InspectorStatsState(selectedMonth: 11, selectedYear: 2026);
}

void main() {
  testWidgets('InspectorProfileScreen exposes Edit Profile, Change Password and Standards without wallet/center leaks', (
    tester,
  ) async {
    const sizes = [Size(360, 800), Size(390, 844)];
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in sizes) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_StubInspectorAuth.new),
            inspectorStatsProvider.overrideWith(_StubInspectorStats.new),
          ],
          child: const MaterialApp(home: InspectorProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chỉnh sửa hồ sơ cá nhân'), findsOneWidget);
      expect(find.text('Đổi mật khẩu'), findsOneWidget);
      expect(find.text('Sổ tay quy chuẩn kiểm định'), findsOneWidget);
      // Strict separation: NO wallet or center manager text
      expect(find.textContaining('Rút tiền'), findsNothing);
      expect(find.textContaining('Quản lý nhân sự'), findsNothing);
      expect(tester.takeException(), isNull, reason: 'InspectorProfile @ $size');
    }
  });

  testWidgets('Inspector DigitalInspectionCertificateSheet renders cleanly at 360x800 & 390x844', (
    tester,
  ) async {
    final order = InspectionOrder.fromJson({
      'id': 'insp-99887766',
      'postTitle': 'Máy giặt LG Inverter 9kg',
      'sellerName': 'Shop Gia Dụng Minh Anh',
      'buyerName': 'Phạm Đình Phát',
      'orderType': 'AT_CENTER',
      'status': 'PASSED',
      'conditionScore': 88,
      'conditionGrade': 'B',
      'tamperSealId': 'SL-SEAL-2026-01',
      'inspectorName': 'KTV Lê Hoàng Nam',
      'note': 'Động cơ êm, lồng giặt sạch.',
    });
    final checklist = [
      ChecklistItem(
        id: 'c-1',
        itemTitle: 'Kiểm tra cấp xả nước',
        criteriaDescription: 'Van cấp xả hoạt động ổn định',
        passed: true,
        inspectorNote: 'Tốt',
      ),
    ];

    const sizes = [Size(360, 800), Size(390, 844)];
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in sizes) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DigitalInspectionCertificateSheet(
              order: order,
              checklist: checklist,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chứng Nhận Kiểm Định Số'), findsOneWidget);
      expect(find.text('ĐẠT KIỂM ĐỊNH'), findsOneWidget);
      expect(find.text('Kiểm tra cấp xả nước'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'InspectorCert @ $size');
    }
  });
}
