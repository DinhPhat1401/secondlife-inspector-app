import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/core/network/error_handler.dart';
import 'package:secondlife_app_inspector/features/inspection/models/checklist_item.dart';
import 'package:secondlife_app_inspector/features/inspection/models/inspection_order.dart';
import 'package:secondlife_app_inspector/features/inspection/models/tamper_seal.dart';
import 'package:secondlife_app_inspector/features/inspection/presentation/checklist_execution_screen.dart';
import 'package:secondlife_app_inspector/features/inspection/presentation/order_detail_screen.dart';
import 'package:secondlife_app_inspector/features/inspection/presentation/orders_list_screen.dart';
import 'package:secondlife_app_inspector/features/inspection/presentation/seal_verification_screen.dart';
import 'package:secondlife_app_inspector/features/inspection/providers/inspection_provider.dart';

class _TestInspectionNotifier extends InspectionNotifier {
  _TestInspectionNotifier(this._initial);
  final InspectionState _initial;

  @override
  InspectionState build() => _initial;

  @override
  Future<void> fetchOrders() async {}

  @override
  Future<InspectionOrder?> fetchOrderDetail(String orderId) async =>
      _initial.selectedOrder;

  @override
  Future<void> fetchChecklistForOrder(String orderId) async {}

  @override
  Future<InspectionSealVerification?> verifySeal(String tamperSealId) async =>
      _initial.verifiedSeal;
}

void main() {
  group('Inspector Parity Unit Tests (TXN-11 & TXN-12)', () {
    test('InspectionOrder.fromJson does NOT fall back to buyerDeliveryAddress for AT_HOME', () {
      final order = InspectionOrder.fromJson({
        'id': 'ins-home-01',
        'postTitle': 'Máy rửa bát Bosch',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'latitude': 0.0,
        'longitude': 0.0,
        'buyerDeliveryAddress': {
          'latitude': 10.77,
          'longitude': 106.70,
        },
      });
      expect(order.latitude, 0.0);
      expect(order.longitude, 0.0);
    });

    test('AppException.fromDio maps 403, 413, 422, 429, 503 cleanly without hardcoded seal-only 429', () {
      DioException makeErr(int status, dynamic data) => DioException(
        requestOptions: RequestOptions(path: '/api/v1/inspector/orders'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/inspector/orders'),
          statusCode: status,
          data: data,
        ),
        type: DioExceptionType.badResponse,
      );

      final e403 = AppException.fromDio(
        makeErr(403, {'message': 'Không thuộc trạm được phân công'}),
      );
      expect(e403.statusCode, 403);
      expect(e403.message, 'Không thuộc trạm được phân công');

      final e413 = AppException.fromDio(makeErr(413, null));
      expect(e413.statusCode, 413);

      final e422 = AppException.fromDio(makeErr(422, {'code': 42201}));
      expect(e422.statusCode, 422);
      expect(e422.errorCode, '42201');

      final e429 = AppException.fromDio(makeErr(429, null));
      expect(e429.statusCode, 429);
      expect(e429.message.toLowerCase().contains('tem niêm phong'), isFalse);

      final e503 = AppException.fromDio(makeErr(503, null));
      expect(e503.statusCode, 503);
    });

    test('ChecklistItem keeps passed nullable when photo attached before evaluation', () {
      final item = ChecklistItem(
        id: 'item-1',
        itemTitle: 'Kiểm tra nguồn điện',
        criteriaDescription: 'Lên nguồn ổn định',
      );
      final withPhoto = item.copyWith(photoProofUrl: 'https://cdn.test/p1.jpg');
      expect(withPhoto.passed, isNull);
      expect(withPhoto.photoProofUrl, 'https://cdn.test/p1.jpg');
    });

    test('InspectionOrder builds and parses Web FE structured note tags and check-in/Hub gating', () {
      final structured = InspectionOrder.buildStructuredNote(
        packagingCode: 'SLIGHT_DAMAGE',
        accessoriesNote: 'Đủ dây nguồn, hộp gốc',
        exteriorNote: 'Xước nhẹ góc dưới',
        conclusionNote: 'Máy chạy êm ổn định',
      );
      expect(structured, contains('[Bao bì: Trầy xước nhẹ]'));
      expect(structured, contains('[Phụ kiện: Đủ dây nguồn, hộp gốc]'));
      expect(structured, contains('[Ngoại quan: Xước nhẹ góc dưới]'));

      final parsed = InspectionOrder.fromJson({
        'id': 'ins-structured-1',
        'postTitle': 'Tủ lạnh Inverter',
        'orderType': 'AT_CENTER',
        'status': 'SHIPPING_TO_CENTER',
        'note': structured,
      });
      expect(parsed.parsedPackagingCode, 'SLIGHT_DAMAGE');
      expect(parsed.parsedPackagingLabel, 'Trầy xước nhẹ');
      expect(parsed.parsedAccessoriesNote, 'Đủ dây nguồn, hộp gốc');
      expect(parsed.parsedExteriorNote, 'Xước nhẹ góc dưới');
      expect(parsed.cleanConclusionNote, 'Máy chạy êm ổn định');
      expect(parsed.isWaitingHubReceipt, isTrue);
      expect(parsed.canStartInspection, isFalse);

      final expiredHome = InspectionOrder.fromJson({
        'id': 'ins-expired-1',
        'postTitle': 'Máy giặt LG',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'appointmentStatus': 'CONFIRMED',
        'appointmentScheduledAt': DateTime.now()
            .subtract(const Duration(minutes: 45))
            .toIso8601String(),
      });
      expect(expiredHome.isAtHomeCheckInExpired, isTrue);
      expect(expiredHome.canStartInspection, isFalse);
    });
  });

  group('Inspector Parity Widget & Responsive Tests (360x800 & 390x844)', () {
    testWidgets('OrderDetailScreen deep-link with empty orders list never throws StateError', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inspectionProvider.overrideWith(
              () => _TestInspectionNotifier(
                const InspectionState(
                  orders: [],
                  errorMessage: 'Không tìm thấy đơn kiểm định',
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: OrderDetailScreen(orderId: 'missing-order-id'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.takeException(), isNull);
    });

    testWidgets('SealVerificationScreen respects isOfficialSecondLifeSeal=false without fake official badge', (
      tester,
    ) async {
      final unverifiedSeal = InspectionSealVerification(
        tamperSealId: 'FAKE-SEAL-001',
        inspectionOrderId: 'ord-1',
        productTitle: 'Máy ép chậm',
        conditionScore: 80,
        conditionGrade: 'Good',
        inspectionStatus: 'PASSED',
        currentSealStatus: 'INTACT',
        isOfficialSecondLifeSeal: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            inspectionProvider.overrideWith(
              () => _TestInspectionNotifier(
                InspectionState(verifiedSeal: unverifiedSeal),
              ),
            ),
          ],
          child: const MaterialApp(
            home: SealVerificationScreen(tamperSealId: 'FAKE-SEAL-001'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('SECONDLIFE OFFICIAL SEAL'), findsNothing);
      expect(find.text('TEM NIÊM PHONG CHÍNH THỨC SECONDLIFE'), findsNothing);
      expect(find.text('TEM CHƯA XÁC THỰC CHÍNH THỨC'), findsOneWidget);
      expect(find.text('Đạt chuẩn'), findsOneWidget);
      expect(find.text('Rất đẹp'), findsOneWidget);
      expect(find.text('PASSED'), findsNothing);
      expect(find.text('Good'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('All display getters localize raw enums and never return raw enum fallbacks', () {
      expect(InspectionOrder.formatStatus('PASSED'), 'Đạt chuẩn');
      expect(InspectionOrder.formatStatus('FAILED'), 'Không đạt');
      expect(InspectionOrder.formatStatus('IN_PROGRESS'), 'Đang thực hiện');
      expect(InspectionOrder.formatStatus('UNKNOWN_RAW_ENUM'), 'Đang xử lý');

      expect(InspectionOrder.formatConditionGrade('Like New'), 'Như mới');
      expect(InspectionOrder.formatConditionGrade('Good'), 'Rất đẹp');
      expect(InspectionOrder.formatConditionGrade('Fair'), 'Đã qua sử dụng');
      expect(InspectionOrder.formatConditionGrade('GRADE_A'), 'Hạng A');
      expect(InspectionOrder.formatConditionGrade('UNKNOWN_GRADE'), 'Chưa phân hạng');

      final unknownLog = InspectionSealLog(
        id: 'log-x',
        tamperSealId: 'SL-SEAL-X',
        scanStage: 'CUSTOM_UNKNOWN_STAGE',
        sealCondition: 'INTACT',
        scannedAt: DateTime.now(),
      );
      expect(unknownLog.scanStageLabel, 'Cập nhật trạng thái tem');

      final cert = InspectionSealVerification(
        tamperSealId: 'SL-SEAL-9999999999999999',
        productTitle: 'Máy lạnh',
        conditionScore: 95,
        conditionGrade: 'LIKE_NEW',
        inspectionStatus: 'PASSED',
        currentSealStatus: 'INTACT',
        isOfficialSecondLifeSeal: true,
      );
      expect(cert.conditionGradeLabel, 'Như mới');
      expect(cert.inspectionStatusLabel, 'Đạt chuẩn');
    });

    testWidgets('OrdersListScreen and read-only ChecklistExecutionScreen render with zero overflow at 360x800 and 390x844', (
      tester,
    ) async {
      const sizes = [Size(360, 800), Size(390, 844)];
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final completedOrder = InspectionOrder.fromJson({
        'id': 'ins-completed-01',
        'postTitle': 'Máy lọc không khí Sharp FP-J40E-W 2024',
        'orderType': 'AT_CENTER',
        'status': 'PASSED',
        'conditionScore': 92,
        'conditionGrade': 'Like New',
        'inspectionFee': 150000,
        'note': 'Thiết bị hoạt động tốt, lọc mới.',
      });

      for (final size in sizes) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inspectionProvider.overrideWith(
                () => _TestInspectionNotifier(
                  InspectionState(orders: [completedOrder]),
                ),
              ),
            ],
            child: const MaterialApp(home: OrdersListScreen()),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull, reason: 'OrdersList @ $size');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              inspectionProvider.overrideWith(
                () => _TestInspectionNotifier(
                  InspectionState(
                    orders: [completedOrder],
                    selectedOrder: completedOrder,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              home: ChecklistExecutionScreen(order: completedOrder),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull, reason: 'Checklist @ $size');

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  });
}
