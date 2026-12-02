import '../models/checklist_item.dart';

/// Client-side report gates mirrored from the current Inspector Web flow.
/// Backend DTO and service validation remain authoritative.
class InspectionReportValidation {
  static const int maximumEvidencePhotos = 10;
  static const List<String> conditionGrades = ['Like New', 'Good', 'Fair'];

  static List<String> validateAll({
    required String outcome,
    required double conditionScore,
    required String conditionGrade,
    required List<ChecklistItem> checklist,
    required int evidencePhotoCount,
    required bool evidenceUploading,
    required bool signatureConfirmed,
  }) {
    final errors = <String>[];
    final mandatoryItems = checklist.where((item) => item.mandatory);
    if (mandatoryItems.any((item) => item.passed == null)) {
      errors.add(
        'Vui lòng đánh giá tất cả tiêu chí bắt buộc trước khi nộp biên bản.',
      );
    }

    if (outcome == 'PASSED' &&
        mandatoryItems.any((item) => item.passed == false)) {
      errors.add(
        'Không thể kết luận ĐẠT khi có tiêu chí bắt buộc không đạt.',
      );
    }

    if (outcome == 'PASSED' && conditionScore <= 75) {
      errors.add('Kết quả ĐẠT yêu cầu điểm chất lượng lớn hơn 75.');
    }
    if (outcome == 'FAILED' && conditionScore > 75) {
      errors.add(
        'Kết quả KHÔNG ĐẠT yêu cầu điểm chất lượng không lớn hơn 75.',
      );
    }
    if (!conditionGrades.contains(conditionGrade)) {
      errors.add(
        'Vui lòng chọn phân hạng tình trạng hợp lệ: Như mới, Rất đẹp hoặc Đã qua sử dụng.',
      );
    }

    if (evidenceUploading) {
      errors.add(
        'Ảnh minh chứng đang tải lên. Vui lòng đợi hoàn tất trước khi nộp.',
      );
    }
    if (evidencePhotoCount == 0) {
      errors.add(
        'Cần ít nhất 1 ảnh minh chứng đã tải lên thành công để nộp biên bản.',
      );
    }
    if (evidencePhotoCount > maximumEvidencePhotos) {
      errors.add(
        'Chỉ được nộp tối đa $maximumEvidencePhotos ảnh minh chứng.',
      );
    }
    if (!signatureConfirmed) {
      errors.add(
        'Vui lòng xác nhận đính kèm chữ ký trước khi nộp biên bản.',
      );
    }

    return errors;
  }

  static String? validate({
    required String outcome,
    required double conditionScore,
    required String conditionGrade,
    required List<ChecklistItem> checklist,
    required int evidencePhotoCount,
    required bool evidenceUploading,
    required bool signatureConfirmed,
  }) {
    final errors = validateAll(
      outcome: outcome,
      conditionScore: conditionScore,
      conditionGrade: conditionGrade,
      checklist: checklist,
      evidencePhotoCount: evidencePhotoCount,
      evidenceUploading: evidenceUploading,
      signatureConfirmed: signatureConfirmed,
    );
    return errors.isEmpty ? null : errors.first;
  }
}
