import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/features/inspection/domain/inspection_report_validation.dart';
import 'package:secondlife_app_inspector/features/inspection/models/checklist_item.dart';
import 'package:secondlife_app_inspector/features/inspection/models/inspection_order.dart';

void main() {
  ChecklistItem criterion({bool? passed, bool mandatory = true}) =>
      ChecklistItem(
        id: 'criterion-1',
        itemTitle: 'Nguồn điện',
        criteriaDescription: 'Kiểm tra nguồn điện',
        mandatory: mandatory,
        passed: passed,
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
          checklist: [criterion(passed: false)],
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
          checklist: [criterion(passed: false)],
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

    test('canStartInspection is allowed within +-30m at-home check-in window', () {
      final inWindowOrder = InspectionOrder.fromJson({
        'id': 'ins-window-1',
        'postTitle': 'Máy giặt Electrolux',
        'orderType': 'AT_HOME',
        'status': 'SCHEDULED',
        'appointmentStatus': 'CONFIRMED',
        'appointmentScheduledAt': DateTime.now()
            .add(const Duration(minutes: 10))
            .toIso8601String(),
      });

      expect(inWindowOrder.isAtHomeCheckInTooEarly, isFalse);
      expect(inWindowOrder.isAtHomeCheckInExpired, isFalse);
      expect(inWindowOrder.canStartInspection, isTrue);
    });
  });
}
