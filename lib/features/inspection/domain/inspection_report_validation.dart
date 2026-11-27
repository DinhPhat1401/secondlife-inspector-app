import '../models/checklist_item.dart';

/// Client-side report gates mirrored from the current Inspector Web flow.
/// Backend DTO and service validation remain authoritative.
class InspectionReportValidation {
  static const int maximumEvidencePhotos = 10;
  static const List<String> conditionGrades = ['Like New', 'Good', 'Fair'];

  static String? validate({
    required String outcome,
    required double conditionScore,
    required String conditionGrade,
    required List<ChecklistItem> checklist,
    required int evidencePhotoCount,
    required bool evidenceUploading,
    required bool signatureConfirmed,
  }) {
    final mandatoryItems = checklist.where((item) => item.mandatory);
    if (mandatoryItems.any((item) => item.passed == null)) {
      return 'Vui lòng đánh giá tất cả tiêu chí bắt buộc trước khi nộp biên bản.';
    }

    if (outcome == 'PASSED' &&
        mandatoryItems.any((item) => item.passed != true)) {
      return 'Không thể kết luận ĐẠT khi có tiêu chí bắt buộc không đạt.';
    }

    if (outcome == 'PASSED' && conditionScore <= 75) {
      return 'Kết quả ĐẠT yêu cầu điểm chất lượng lớn hơn 75.';
    }
    if (outcome == 'FAILED' && conditionScore > 75) {
      return 'Kết quả KHÔNG ĐẠT yêu cầu điểm chất lượng không lớn hơn 75.';
    }
    if (!conditionGrades.contains(conditionGrade)) {
      return 'Vui lòng chọn phân hạng tình trạng hợp lệ: Like New, Good hoặc Fair.';
    }

    if (evidenceUploading) {
      return 'Ảnh minh chứng đang tải lên. Vui lòng đợi hoàn tất trước khi nộp.';
    }
    if (evidencePhotoCount == 0) {
      return 'Cần ít nhất 1 ảnh minh chứng đã tải lên thành công để nộp biên bản.';
    }
    if (evidencePhotoCount > maximumEvidencePhotos) {
      return 'Chỉ được nộp tối đa $maximumEvidencePhotos ảnh minh chứng.';
    }
    if (!signatureConfirmed) {
      return 'Vui lòng xác nhận đính kèm chữ ký trước khi nộp biên bản.';
    }

    return null;
  }
}
