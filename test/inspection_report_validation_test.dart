import 'package:flutter_test/flutter_test.dart';
import 'package:secondlife_app_inspector/features/inspection/domain/inspection_report_validation.dart';
import 'package:secondlife_app_inspector/features/inspection/models/checklist_item.dart';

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
        contains('Like New, Good hoặc Fair'),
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
  });
}
