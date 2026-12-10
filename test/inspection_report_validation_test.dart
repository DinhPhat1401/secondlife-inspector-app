import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/features/inspection/domain/inspection_report_validation.dart';
import 'package:secondlife_app_inspector/features/inspection/models/checklist_item.dart';
import 'package:secondlife_app_inspector/features/inspection/models/inspection_order.dart';

void main() {
  ChecklistItem criterion({
    bool? passed,
    bool mandatory = true,
    String inspectorNote = '',
  }) => ChecklistItem(
    id: 'criterion-1',
    itemTitle: 'Nguồn điện',
    criteriaDescription: 'Kiểm tra nguồn điện',
    mandatory: mandatory,
    passed: passed,
    inspectorNote: inspectorNote,
  );

  String? validate({
    required String outcome,
    required double score,
    String grade = 'Like New',
    List<ChecklistItem> checklist = const [],
    int photoCount = 1,
    bool uploading = false,
    bool signatureConfirmed = true,
  }) => InspectionReportValidation.validate(
    outcome: outcome,
    conditionScore: score,
    conditionGrade: grade,
    checklist: checklist,
    evidencePhotoCount: photoCount,
    evidenceUploading: uploading,
    signatureConfirmed: signatureConfirmed,
  );

  group('InspectionReportValidation', () {
    test('requires all mandatory checklist items to be evaluated', () {
      expect(
        validate(outcome: 'FAILED', score: 75, checklist: [criterion()]),
        contains('đánh giá tất cả tiêu chí bắt buộc'),
      );
    });

    test('requires mandatory items to pass for PASSED', () {
      expect(
        validate(
          outcome: 'PASSED',
          score: 76,
          checklist: [
            criterion(
              passed: false,
              inspectorNote: 'Nguồn điện không ổn định, tự ngắt',
            ),
          ],
        ),
        contains('có tiêu chí bắt buộc không đạt'),
      );
    });

    test('accepts PASS only above 75 and FAIL at 75 or below', () {
      expect(validate(outcome: 'PASSED', score: 75), contains('lớn hơn 75'));
      expect(
        validate(outcome: 'FAILED', score: 76),
        contains('không lớn hơn 75'),
      );
      expect(validate(outcome: 'PASSED', score: 76), isNull);
      expect(validate(outcome: 'FAILED', score: 75), isNull);
      expect(validate(outcome: 'FAILED', score: 0), isNull);
    });

    test('accepts only the condition-grade values used by Web', () {
      expect(validate(outcome: 'PASSED', score: 76, grade: 'Like New'), isNull);
      expect(validate(outcome: 'FAILED', score: 50, grade: 'Fair'), isNull);
      expect(
        validate(outcome: 'FAILED', score: 50, grade: 'B - Tốt (Ổn Định)'),
        contains('Như mới, Rất đẹp hoặc Đã qua sử dụng'),
      );
    });

    test('requires uploaded evidence and waits for active uploads', () {
      expect(
        validate(outcome: 'FAILED', score: 70, photoCount: 0),
        contains('ít nhất 1 ảnh minh chứng'),
      );
      expect(
        validate(outcome: 'FAILED', score: 70, photoCount: 1, uploading: true),
        contains('đang tải lên'),
      );
    });

    test('enforces backend evidence limit of ten photos', () {
      expect(
        validate(outcome: 'FAILED', score: 70, photoCount: 11),
        contains('tối đa 10'),
      );
    });

    test('requires the web report signature acknowledgement', () {
      expect(
        validate(outcome: 'FAILED', score: 70, signatureConfirmed: false),
        contains('xác nhận đính kèm chữ ký'),
      );
    });

    test('does not require a failed mandatory item to pass for FAILED', () {
      expect(
        validate(
          outcome: 'FAILED',
          score: 50,
          checklist: [
            criterion(
              passed: false,
              inspectorNote: 'Nguồn điện chập chờn không lên nguồn',
            ),
          ],
        ),
        isNull,
      );
    });

    test('validateAll returns all simultaneous validation errors', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'PASSED',
        conditionScore: 60,
        conditionGrade: 'InvalidGrade',
        checklist: [
          criterion(passed: null),
          ChecklistItem(
            id: 'criterion-2',
            itemTitle: 'An toàn điện',
            criteriaDescription: 'Không rò điện',
            mandatory: true,
            passed: false,
            inspectorNote: 'Phát hiện rò điện ở vỏ máy khi đo',
          ),
        ],
        evidencePhotoCount: 0,
        evidenceUploading: true,
        signatureConfirmed: false,
      );

      expect(errors.length, 7);
      expect(
        errors,
        containsAll([
          contains('đánh giá tất cả tiêu chí bắt buộc'),
          contains('có tiêu chí bắt buộc không đạt'),
          contains('lớn hơn 75'),
          contains('Như mới, Rất đẹp hoặc Đã qua sử dụng'),
          contains('đang tải lên'),
          contains('ít nhất 1 ảnh minh chứng'),
          contains('xác nhận đính kèm chữ ký'),
        ]),
      );
    });

    test('validateAll returns empty list when all gates pass', () {
      final errors = InspectionReportValidation.validateAll(
        outcome: 'PASSED',
        conditionScore: 88,
        conditionGrade: 'Good',
        checklist: [criterion(passed: true)],
        evidencePhotoCount: 3,
        evidenceUploading: false,
        signatureConfirmed: true,
      );
      expect(errors, isEmpty);
    });
  });

  group('InspectionOrder At-Home Check-In Window', () {
    test('isAtHomeCheckInTooEarly blocks canStartInspection before -30m window', () {
      final tooEarlyOrder = InspectionOrder.fromJson({
        'id': 'ins-early-1',
        'postTitle': 'Tủ lạnh Panasonic',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'appointmentStatus': 'CONFIRMED',
        'appointmentScheduledAt': DateTime.now()
            .add(const Duration(minutes: 60))
            .toIso8601String(),
      });

      expect(tooEarlyOrder.isAtHomeCheckInTooEarly, isTrue);
      expect(tooEarlyOrder.isAtHomeCheckInExpired, isFalse);
      expect(tooEarlyOrder.canStartInspection, isFalse);
    });

    test('canStartInspection requires inspectorConfirmed for SCHEDULED within +-30m window', () {
      final unconfirmedOrder = InspectionOrder.fromJson({
        'id': 'ins-window-unconfirmed',
        'postTitle': 'Máy giặt Electrolux',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'inspectorConfirmed': false,
        'appointmentStatus': 'CONFIRMED',
        'appointmentScheduledAt': DateTime.now()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
      });

      expect(unconfirmedOrder.canStartInspection, isFalse);

      final inWindowOrder = InspectionOrder.fromJson({
        'id': 'ins-window-1',
        'postTitle': 'Máy giặt Electrolux',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'inspectorConfirmed': true,
        'appointmentStatus': 'CONFIRMED',
        'appointmentScheduledAt': DateTime.now()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
      });

      expect(inWindowOrder.isAtHomeCheckInTooEarly, isFalse);
      expect(inWindowOrder.isAtHomeCheckInExpired, isFalse);
      expect(inWindowOrder.canStartInspection, isTrue);
    });

    test('isAtHomeCheckInTooEarly is false for CANCELLED and PAYMENT_EXPIRED orders', () {
      final futureTime = DateTime.now()
          .add(const Duration(hours: 3))
          .toIso8601String();
      final cancelledOrder = InspectionOrder.fromJson({
        'id': 'ins-cancelled-1',
        'postTitle': 'Tủ lạnh Panasonic',
        'orderType': 'AT_HOME',
        'status': 'CANCELLED',
        'appointmentStatus': 'CONFIRMED',
        'appointmentScheduledAt': futureTime,
      });
      final expiredPaymentOrder = InspectionOrder.fromJson({
        'id': 'ins-pay-expired-1',
        'postTitle': 'Tủ lạnh Panasonic',
        'orderType': 'AT_HOME',
        'status': 'PAYMENT_EXPIRED',
        'appointmentStatus': 'CONFIRMED',
        'appointmentScheduledAt': futureTime,
      });

      expect(cancelledOrder.isAtHomeCheckInTooEarly, isFalse);
      expect(expiredPaymentOrder.isAtHomeCheckInTooEarly, isFalse);
    });

    test('appointmentShiftLabel and lookup normalization match Web FE', () {
      final morningOrder = InspectionOrder.fromJson({
        'id': 'ins-shift-1',
        'postTitle': 'Máy lọc không khí',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'appointmentShift': 'MORNING',
      });
      final afternoonOrder = InspectionOrder.fromJson({
        'id': 'ins-shift-2',
        'postTitle': 'Máy lọc không khí',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'appointmentShift': 'AFTERNOON',
      });

      expect(morningOrder.appointmentShiftLabel, 'Ca sáng (08:00 - 11:59)');
      expect(afternoonOrder.appointmentShiftLabel, 'Ca chiều (13:00 - 16:59)');
      expect(normalizeInspectionLookupCode('INSP-2026-AB12'), '2026-ab12');
    });
  });

  group('InspectionReportValidation Auto Score & Evidence Parity', () {
    test('calculateScoreSummary computes ratio and caps at 75 on mandatory fail', () {
      final allPass = InspectionReportValidation.calculateScoreSummary([
        ChecklistItem(
          id: '1',
          itemTitle: 'Nguồn điện',
          criteriaDescription: '',
          mandatory: true,
          passed: true,
        ),
        ChecklistItem(
          id: '2',
          itemTitle: 'Ngoại quan',
          criteriaDescription: '',
          mandatory: false,
          passed: true,
        ),
      ]);
      expect(allPass.suggestedScore, 100);
      expect(allPass.canPass, isTrue);
      expect(allPass.recommendedOutcome, 'PASSED');

      final mandatoryFail = InspectionReportValidation.calculateScoreSummary([
        ChecklistItem(
          id: '1',
          itemTitle: 'Nguồn điện',
          criteriaDescription: '',
          mandatory: true,
          passed: false,
        ),
        ChecklistItem(
          id: '2',
          itemTitle: 'Mục 2',
          criteriaDescription: '',
          mandatory: false,
          passed: true,
        ),
        ChecklistItem(
          id: '3',
          itemTitle: 'Mục 3',
          criteriaDescription: '',
          mandatory: false,
          passed: true,
        ),
        ChecklistItem(
          id: '4',
          itemTitle: 'Mục 4',
          criteriaDescription: '',
          mandatory: false,
          passed: true,
        ),
        ChecklistItem(
          id: '5',
          itemTitle: 'Mục 5',
          criteriaDescription: '',
          mandatory: false,
          passed: true,
        ),
      ]);
      expect(mandatoryFail.rawPercent, 80);
      expect(mandatoryFail.hasFailedMandatory, isTrue);
      expect(mandatoryFail.suggestedScore, 75);
      expect(mandatoryFail.canPass, isFalse);
      expect(mandatoryFail.recommendedOutcome, 'FAILED');
    });

    test('evidence photo size limit matches BE 5,000,000 bytes and parses stored checklist JSON', () {
      expect(InspectionReportValidation.maximumEvidencePhotoBytes, 5000000);
      final parsed = ChecklistItem.parseStoredResults(
        '[{"itemId":"c1","itemTitle":"An toàn điện","passed":true,"inspectorNote":"Ổn định"}]',
      );
      expect(parsed.length, 1);
      expect(parsed.first.itemTitle, 'An toàn điện');
      expect(parsed.first.passed, isTrue);
      expect(parsed.first.inspectorNote, 'Ổn định');
    });
  });
}
