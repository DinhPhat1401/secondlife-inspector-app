import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../models/checklist_item.dart';
import '../../models/inspection_order.dart';

class DigitalInspectionCertificateSheet extends StatelessWidget {
  final InspectionOrder order;
  final List<ChecklistItem> checklist;
  final bool isPreview;

  const DigitalInspectionCertificateSheet({
    super.key,
    required this.order,
    this.checklist = const [],
    this.isPreview = false,
  });

  static Future<void> show(
    BuildContext context, {
    required InspectionOrder order,
    List<ChecklistItem> checklist = const [],
    bool isPreview = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DigitalInspectionCertificateSheet(
        order: order,
        checklist: checklist,
        isPreview: isPreview,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isFailed = order.status.toUpperCase() == 'FAILED';
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final certCode =
        'REP-${order.id.length > 8 ? order.id.substring(0, 8).toUpperCase() : order.id.toUpperCase()}';
    final sourceChecklist = checklist.isNotEmpty
        ? checklist
        : ChecklistItem.parseStoredResults(order.checklistResultJson);
    final evaluatedChecklist = sourceChecklist
        .where((item) => item.passed != null)
        .toList();

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
            child: Row(
              children: [
                Icon(
                  Icons.verified_outlined,
                  color: isFailed ? AppColors.failRed : AppColors.passGreen,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isPreview
                        ? 'Xem Trước Chứng Nhận Số'
                        : 'Chứng Nhận Kiểm Định Số',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppColors.slate600),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isFailed
                          ? const Color(0xFFFEF2F2)
                          : const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isFailed
                            ? const Color(0xFFFECACA)
                            : const Color(0xFFBBF7D0),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                order.postTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: isFailed
                                    ? AppColors.failRed
                                    : AppColors.passGreen,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                isFailed ? 'KHÔNG ĐẠT' : 'ĐẠT KIỂM ĐỊNH',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            if (order.conditionScore != null)
                              _chip(
                                Icons.speed_outlined,
                                'Điểm: ${order.conditionScore!.toStringAsFixed(0)}/100',
                              ),
                            if (order.conditionGrade != null &&
                                order.conditionGrade!.isNotEmpty)
                              _chip(
                                Icons.workspace_premium_outlined,
                                'Hạng: ${order.conditionGradeLabel}',
                              ),
                            _chip(
                              order.isAtHome
                                  ? Icons.home_outlined
                                  : Icons.hub_outlined,
                              order.isAtHome
                                  ? 'Kiểm định tại nhà'
                                  : 'Kiểm định tại Trung tâm',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _infoRow('Mã chứng nhận', certCode),
                  if (order.inspectorName != null &&
                      order.inspectorName!.isNotEmpty)
                    _infoRow('Kỹ thuật viên', order.inspectorName!),
                  if (order.sellerName.isNotEmpty)
                    _infoRow('Người bán', order.sellerName),
                  if (order.tamperSealId != null &&
                      order.tamperSealId!.isNotEmpty)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: _infoRow('Tem niêm phong', order.tamperSealId!),
                        ),
                        IconButton(
                          tooltip: 'Sao chép mã tem',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(Icons.copy, size: 16),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: order.tamperSealId!),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Đã sao chép mã tem niêm phong.'),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  if (order.parsedPackagingLabel != null)
                    _infoRow('Tình trạng bao bì', order.parsedPackagingLabel!),
                  if (order.parsedAccessoriesNote != null &&
                      order.parsedAccessoriesNote!.isNotEmpty)
                    _infoRow('Phụ kiện đi kèm', order.parsedAccessoriesNote!),
                  if (order.parsedExteriorNote != null &&
                      order.parsedExteriorNote!.isNotEmpty)
                    _infoRow('Ghi chú ngoại quan', order.parsedExteriorNote!),
                  if (order.cleanConclusionNote.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Kết luận kỹ thuật',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        order.cleanConclusionNote,
                        style: const TextStyle(fontSize: 13, height: 1.4),
                      ),
                    ),
                  ],
                  if (evaluatedChecklist.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Tiêu chí đã kiểm tra (${evaluatedChecklist.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...evaluatedChecklist.map((item) {
                      final isOk = item.passed == true;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              isOk
                                  ? Icons.check_circle_outline
                                  : Icons.cancel_outlined,
                              size: 18,
                              color: isOk
                                  ? AppColors.passGreen
                                  : AppColors.failRed,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.itemTitle,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (item.inspectorNote.trim().isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Text(
                                        item.inspectorNote.trim(),
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.slate600,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                  if (order.evidencePhotoUrls.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Ảnh bằng chứng (${order.evidencePhotoUrls.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 88,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: order.evidencePhotoUrls.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) => ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            order.evidencePhotoUrls[idx],
                            width: 88,
                            height: 88,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 88,
                              height: 88,
                              color: const Color(0xFFF1F5F9),
                              child: const Icon(
                                Icons.broken_image_outlined,
                                color: AppColors.slate600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.slate700),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.slate700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.slate600),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
