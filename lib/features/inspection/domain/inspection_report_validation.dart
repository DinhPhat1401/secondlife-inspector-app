import '../models/checklist_item.dart';

class ChecklistScoreSummary {
  final int passedCount;
  final int failedCount;
  final int evaluatedCount;
  final bool hasFailedMandatory;
  final int rawPercent;
  final int suggestedScore;

  const ChecklistScoreSummary({
    required this.passedCount,
    required this.failedCount,
    required this.evaluatedCount,
    required this.hasFailedMandatory,
    required this.rawPercent,
    required this.suggestedScore,
  });

  bool get canPass =>
      evaluatedCount > 0 && !hasFailedMandatory && suggestedScore > 75;

  String get recommendedOutcome => canPass ? 'PASSED' : 'FAILED';
}

/// Client-side report gates mirrored from the current Inspector Web flow.
/// Backend DTO and service validation remain authoritative.
class InspectionReportValidation {
  static const int maximumEvidencePhotos = 10;
  static const int maximumEvidencePhotoBytes = 5000000;
  static const int intakeNoteMax = 100;
  static const int exteriorNoteMax = 300;
  static const int inspectorNoteMax = 300;
  static const int checklistNoteMinOnFail = 10;
  static const int checklistNoteMinOnPass = 3;
  static const int checklistNoteMax = 300;
  static const List<String> conditionGrades = ['Like New', 'Good', 'Fair'];

  static ChecklistScoreSummary calculateScoreSummary(
    List<ChecklistItem> checklist,
  ) {
    final passedCount = checklist.where((item) => item.passed == true).length;
    final failedCount = checklist.where((item) => item.passed == false).length;
    final evaluatedCount = passedCount + failedCount;
    final hasFailedMandatory = checklist.any(
      (item) => item.mandatory && item.passed == false,
    );
    final rawPercent = evaluatedCount > 0
        ? ((passedCount / evaluatedCount) * 100).round()
        : 0;
    final suggestedScore = hasFailedMandatory
        ? (rawPercent > 75 ? 75 : rawPercent)
        : rawPercent;

    return ChecklistScoreSummary(
      passedCount: passedCount,
      failedCount: failedCount,
      evaluatedCount: evaluatedCount,
      hasFailedMandatory: hasFailedMandatory,
      rawPercent: rawPercent,
      suggestedScore: suggestedScore,
    );
  }

  static String? validateChecklistItemNote(ChecklistItem item) {
    final label = item.itemTitle.trim().isNotEmpty
        ? item.itemTitle.trim()
        : 'Tiêu chí #${item.orderIndex}';
    final trimmedNote = item.inspectorNote.trim();

    if (item.passed == null && trimmedNote.isNotEmpty) {
      return 'Hạng mục "$label": Vui lòng chọn Đạt hoặc Lỗi khi đã nhập ghi chú.';
    }
    if (item.passed == false && trimmedNote.length < checklistNoteMinOnFail) {
      return 'Hạng mục "$label": Ghi chú lỗi cần tối thiểu $checklistNoteMinOnFail ký tự.';
    }
    if (item.passed == true &&
        trimmedNote.isNotEmpty &&
        trimmedNote.length < checklistNoteMinOnPass) {
      return 'Hạng mục "$label": Ghi chú cần tối thiểu $checklistNoteMinOnPass ký tự (hoặc để trống).';
    }
    if (trimmedNote.length > checklistNoteMax) {
      return 'Hạng mục "$label": Ghi chú tối đa $checklistNoteMax ký tự.';
    }
    return null;
  }

  static List<String> validateAll({
    required String outcome,
    required double conditionScore,
    required String conditionGrade,
    required List<ChecklistItem> checklist,
    required int evidencePhotoCount,
    required bool evidenceUploading,
    required bool signatureConfirmed,
    String intakeNote = '',
    String exteriorNote = '',
    String inspectorNote = '',
  }) {
    final errors = <String>[];
    final mandatoryItems = checklist.where((item) => item.mandatory);
    if (mandatoryItems.any((item) => item.passed == null)) {
      errors.add(
        'Vui lòng đánh giá tất cả tiêu chí bắt buộc trước khi nộp biên bản.',
      );
    }

    if (checklist.isNotEmpty &&
        !checklist.any((item) => item.passed != null)) {
      errors.add(
        'Vui lòng chấm ít nhất 1 hạng mục kiểm định (Đạt hoặc Lỗi).',
      );
    }

    for (final item in checklist) {
      final itemError = validateChecklistItemNote(item);
      if (itemError != null) {
        errors.add(itemError);
      }
    }

    if (intakeNote.trim().length > intakeNoteMax) {
      errors.add(
        'Ghi chú phụ kiện & tiếp nhận tối đa $intakeNoteMax ký tự.',
      );
    }
    if (exteriorNote.trim().length > exteriorNoteMax) {
      errors.add(
        'Mô tả ngoại quan chi tiết tối đa $exteriorNoteMax ký tự.',
      );
    }
    if (inspectorNote.trim().length > inspectorNoteMax) {
      errors.add(
        'Kết luận chuyên môn của Kỹ thuật viên tối đa $inspectorNoteMax ký tự.',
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
    String intakeNote = '',
    String exteriorNote = '',
    String inspectorNote = '',
  }) {
    final errors = validateAll(
      outcome: outcome,
      conditionScore: conditionScore,
      conditionGrade: conditionGrade,
      checklist: checklist,
      evidencePhotoCount: evidencePhotoCount,
      evidenceUploading: evidenceUploading,
      signatureConfirmed: signatureConfirmed,
      intakeNote: intakeNote,
      exteriorNote: exteriorNote,
      inspectorNote: inspectorNote,
    );
    return errors.isEmpty ? null : errors.first;
  }
}
