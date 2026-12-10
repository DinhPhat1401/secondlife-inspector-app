import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/features/inspection/domain/inspection_report_validation.dart';
import 'package:secondlife_app_inspector/features/inspection/models/checklist_item.dart';
import 'package:secondlife_app_inspector/features/inspection/models/inspection_order.dart';
import 'package:secondlife_app_inspector/features/inspection/presentation/widgets/digital_inspection_certificate_sheet.dart';

void main() {
  group('Phase 3 — Strict InspectionReportValidation', () {
    ChecklistItem item({
      String id = 'c1',
      String title = 'Kiểm tra bo mạch',
      bool mandatory = false,
      bool? passed,
      String note = '',
    }) => ChecklistItem(
      id: id,
      itemTitle: title,
      criteriaDescription: 'Mô tả',
      mandatory: mandatory,
      orderIndex: 1,
      passed: passed,
      inspectorNote: note,
    );

    test('exposes exact validation length constants', () {
      expect(InspectionReportValidation.intakeNoteMax, 100);
      expect(InspectionReportValidation.exteriorNoteMax, 300);
      expect(InspectionReportValidation.inspectorNoteMax, 300);
      expect(InspectionReportValidation.checklistNoteMinOnFail, 10);
      expect(InspectionReportValidation.checklistNoteMinOnPass, 3);
      expect(InspectionReportValidation.checklistNoteMax, 300);
    });

    test('requires at least 1 evaluated checklist item when checklist exists', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'PASSED',
        conditionScore: 85,
        conditionGrade: 'Good',
        checklist: [item(passed: null)],
        evidencePhotoCount: 1,
        evidenceUploading: false,
        signatureConfirmed: true,
      );

      expect(
        errors,
        contains(
          'Vui lòng chấm ít nhất 1 hạng mục kiểm định (Đạt hoặc Lỗi).',
        ),
      );
    });

    test('rejects pending item with non-empty note', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'PASSED',
        conditionScore: 85,
        conditionGrade: 'Good',
        checklist: [
          item(id: 'c1', title: 'Nguồn điện', passed: true),
          item(
            id: 'c2',
            title: 'Cảm biến nhiệt',
            passed: null,
            note: 'Cần kiểm tra lại',
          ),
        ],
        evidencePhotoCount: 1,
        evidenceUploading: false,
        signatureConfirmed: true,
      );

      expect(
        errors,
        contains(
          'Hạng mục "Cảm biến nhiệt": Vui lòng chọn Đạt hoặc Lỗi khi đã nhập ghi chú.',
        ),
      );
    });

    test('requires >= 10 trimmed chars when item is FAIL', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'FAILED',
        conditionScore: 60,
        conditionGrade: 'Fair',
        checklist: [
          item(id: 'c1', title: 'Động cơ', passed: false, note: '   lỗi nhẹ   '),
        ],
        evidencePhotoCount: 1,
        evidenceUploading: false,
        signatureConfirmed: true,
      );

      expect(
        errors,
        contains('Hạng mục "Động cơ": Ghi chú lỗi cần tối thiểu 10 ký tự.'),
      );
    });

    test('requires >= 3 trimmed chars when PASS note is non-empty', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'PASSED',
        conditionScore: 90,
        conditionGrade: 'Like New',
        checklist: [
          item(id: 'c1', title: 'Màn hình', passed: true, note: 'OK'),
        ],
        evidencePhotoCount: 1,
        evidenceUploading: false,
        signatureConfirmed: true,
      );

      expect(
        errors,
        contains(
          'Hạng mục "Màn hình": Ghi chú cần tối thiểu 3 ký tự (hoặc để trống).',
        ),
      );
    });

    test('rejects checklist item note exceeding 300 chars', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'PASSED',
        conditionScore: 90,
        conditionGrade: 'Like New',
        checklist: [
          item(
            id: 'c1',
            title: 'Vỏ ngoài',
            passed: true,
            note: 'a' * 301,
          ),
        ],
        evidencePhotoCount: 1,
        evidenceUploading: false,
        signatureConfirmed: true,
      );

      expect(
        errors,
        contains('Hạng mục "Vỏ ngoài": Ghi chú tối đa 300 ký tự.'),
      );
    });

    test('validates intakeNote > 100, exteriorNote > 300, inspectorNote > 300', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'PASSED',
        conditionScore: 92,
        conditionGrade: 'Like New',
        checklist: [
          item(id: 'c1', title: 'Nguồn điện', mandatory: true, passed: true),
        ],
        evidencePhotoCount: 2,
        evidenceUploading: false,
        signatureConfirmed: true,
        intakeNote: 'x' * 101,
        exteriorNote: 'y' * 301,
        inspectorNote: 'z' * 301,
      );

      expect(errors.length, 3);
      expect(
        errors,
        containsAll([
          contains('tối đa 100 ký tự'),
          contains('ngoại quan'),
          contains('Kết luận chuyên môn'),
        ]),
      );
    });

    test('passes with valid evaluated items, optional empty PASS note, and >= 10 FAIL note', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'FAILED',
        conditionScore: 65,
        conditionGrade: 'Fair',
        checklist: [
          item(id: 'c1', title: 'Nguồn điện', mandatory: true, passed: true, note: ''),
          item(id: 'c2', title: 'Màn hình', passed: true, note: 'Đẹp'),
          item(
            id: 'c3',
            title: 'Loa ngoài',
            passed: false,
            note: 'Loa bị rè mạnh khi mở âm lượng trên 50%',
          ),
          item(id: 'c4', title: 'Phụ kiện phụ', passed: null, note: ''),
        ],
        evidencePhotoCount: 2,
        evidenceUploading: false,
        signatureConfirmed: true,
        intakeNote: 'a' * 100,
        exteriorNote: 'b' * 300,
        inspectorNote: 'c' * 300,
      );

      expect(errors, isEmpty);
    });
  });

  group('Phase 3 — QR / Barcode Multi-Prefix & SL-ATHOME Lookup', () {
    final sampleOrder = InspectionOrder.fromJson({
      'id': 'a1b2c3d4-e5f6-7890-abcd-1234567890ef',
      'postId': 'post-99887766',
      'postTitle': 'Tủ lạnh Inverter',
      'sellerName': 'Nguyễn Văn A',
      'buyerName': 'Trần Thị B',
      'orderType': 'AT_HOME',
      'status': 'SCHEDULED',
      'barcode': 'BC-2026-8899',
      'tamperSealId': 'SL-SEAL-2026-ABCD',
      'shippingLegs': [
        {
          'trackingNumber': 'GHN-TRACK-778899',
          'orderCode': 'ORD-LEG-4455',
          'legType': 'TO_CENTER',
        },
      ],
    });

    test('normalizeInspectionLookupCode strips multiple leading prefixes', () {
      expect(normalizeInspectionLookupCode('  sl-insp-A1B2C3D4  '), 'a1b2c3d4');
      expect(normalizeInspectionLookupCode('SL-ATHOME-A1B2C3D4'), 'a1b2c3d4');
      expect(normalizeInspectionLookupCode('#ORDER-A1B2C3D4'), 'a1b2c3d4');
      expect(normalizeInspectionLookupCode('inspection-a1b2c3d4'), 'a1b2c3d4');
      expect(normalizeInspectionLookupCode('athome-a1b2c3d4'), 'a1b2c3d4');
      expect(normalizeInspectionLookupCode('#sl-insp-order-a1b2c3d4'), 'a1b2c3d4');
    });

    test('matchesInspectionOrderLookup matches prefixes, SL-ATHOME, postId, barcode, seal, and shippingLegs', () {
      expect(matchesInspectionOrderLookup(sampleOrder, 'sl-insp-a1b2c3d4'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'SL-ATHOME-a1b2c3d4'), isTrue);
      expect(
        matchesInspectionOrderLookup(
          sampleOrder,
          'SL-ATHOME-a1b2c3d4-e5f6-7890-abcd-1234567890ef',
        ),
        isTrue,
      );
      expect(matchesInspectionOrderLookup(sampleOrder, '#a1b2c3d4'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'order-a1b2c3d4'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'inspection-a1b2c3d4'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'post-99887766'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'GHN-TRACK-778899'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'ORD-LEG-4455'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'BC-2026-8899'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'SL-SEAL-2026-ABCD'), isTrue);
      expect(matchesInspectionOrderLookup(sampleOrder, 'UNRELATED-999'), isFalse);
      expect(matchesInspectionOrderLookup(sampleOrder, '   '), isFalse);
    });
  });

  group('Phase 3 — InspectionOrder returnTopUpCollected parsing', () {
    test('parses numeric and string returnTopUpCollected and handles null', () {
      final numericOrder = InspectionOrder.fromJson({
        'id': 'ord-1',
        'postTitle': 'Máy lọc không khí',
        'orderType': 'AT_CENTER',
        'status': 'FAILED',
        'returnTopUpCollected': 45000,
      });
      expect(numericOrder.returnTopUpCollected, 45000.0);

      final stringOrder = InspectionOrder.fromJson({
        'id': 'ord-2',
        'postTitle': 'Máy hút bụi',
        'orderType': 'AT_CENTER',
        'status': 'FAILED',
        'returnTopUpCollected': '32500.5',
      });
      expect(stringOrder.returnTopUpCollected, 32500.5);

      final nullOrder = InspectionOrder.fromJson({
        'id': 'ord-3',
        'postTitle': 'Quạt điều hòa',
        'orderType': 'AT_CENTER',
        'status': 'PASSED',
      });
      expect(nullOrder.returnTopUpCollected, isNull);
    });
  });

  group('Phase 3 — DigitalInspectionCertificateSheet filters unevaluated items', () {
    testWidgets('hides pending checklist items and shows only evaluated items', (
      tester,
    ) async {
      final order = InspectionOrder.fromJson({
        'id': 'insp-cert-01',
        'postTitle': 'Loa Bluetooth JBL',
        'sellerName': 'Shop Âm Thanh',
        'orderType': 'AT_CENTER',
        'status': 'PASSED',
        'conditionScore': 90,
        'conditionGrade': 'Like New',
      });
      final checklist = [
        ChecklistItem(
          id: 'c1',
          itemTitle: 'Âm thanh đạt chuẩn',
          criteriaDescription: '',
          passed: true,
          inspectorNote: 'Âm rõ nét',
        ),
        ChecklistItem(
          id: 'c2',
          itemTitle: 'Hạng mục chưa chấm',
          criteriaDescription: '',
          passed: null,
        ),
      ];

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

      expect(find.text('Tiêu chí đã kiểm tra (1)'), findsOneWidget);
      expect(find.text('Âm thanh đạt chuẩn'), findsOneWidget);
      expect(find.text('Hạng mục chưa chấm'), findsNothing);
      expect(find.byIcon(Icons.help_outline), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
