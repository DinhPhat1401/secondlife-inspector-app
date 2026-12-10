import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/network/error_handler.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/inspection_report_validation.dart';
import '../models/checklist_item.dart';
import '../models/inspection_order.dart';
import '../providers/inspection_provider.dart';
import 'widgets/digital_inspection_certificate_sheet.dart';

class ChecklistExecutionScreen extends ConsumerStatefulWidget {
  final InspectionOrder? order;
  const ChecklistExecutionScreen({super.key, this.order});

  @override
  ConsumerState<ChecklistExecutionScreen> createState() =>
      _ChecklistExecutionScreenState();
}

class _ChecklistExecutionScreenState
    extends ConsumerState<ChecklistExecutionScreen> {
  static const int _maxPhotoBytes =
      InspectionReportValidation.maximumEvidencePhotoBytes;
  static const Set<String> _allowedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  InspectionOrder? _order;
  String _conditionGrade = 'Like New';
  String _packagingStatus = 'INTACT';
  final _accessoriesController = TextEditingController();
  final _exteriorNoteController = TextEditingController();
  final _sealIdController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _videoUrlController = TextEditingController();
  final _unboxingVideoUrlController = TextEditingController();
  final _overallNoteController = TextEditingController();
  final Map<String, TextEditingController> _itemNoteControllers = {};
  final List<String> _extraEvidencePhotos = [];
  final List<String> _failedEvidencePaths = [];
  List<String> _validationErrors = [];
  List<String> _evidenceFileErrors = [];
  bool _isGeneratingSeal = false;
  bool _isUploadingEvidence = false;
  bool _signatureConfirmed = false;

  @override
  void initState() {
    super.initState();
    final state = ref.read(inspectionProvider);
    _order = widget.order ?? state.selectedOrder ?? state.orders.firstOrNull;

    final order = _order;
    if (order != null) {
      if (order.tamperSealId != null && order.tamperSealId!.isNotEmpty) {
        _sealIdController.text = order.tamperSealId!;
      }
      if (order.barcode != null && order.barcode!.isNotEmpty) {
        _barcodeController.text = order.barcode!;
      }
      if (order.videoProofUrl != null && order.videoProofUrl!.isNotEmpty) {
        _videoUrlController.text = order.videoProofUrl!;
      }
      if (order.unboxingVideoUrl != null &&
          order.unboxingVideoUrl!.isNotEmpty) {
        _unboxingVideoUrlController.text = order.unboxingVideoUrl!;
      }
      _packagingStatus = order.parsedPackagingCode;
      if (order.parsedAccessoriesNote != null &&
          order.parsedAccessoriesNote!.isNotEmpty) {
        _accessoriesController.text = order.parsedAccessoriesNote!;
      }
      if (order.parsedExteriorNote != null &&
          order.parsedExteriorNote!.isNotEmpty) {
        _exteriorNoteController.text = order.parsedExteriorNote!;
      }
      if (order.cleanConclusionNote.isNotEmpty) {
        _overallNoteController.text = order.cleanConclusionNote;
      } else if (order.note != null && order.note!.isNotEmpty) {
        _overallNoteController.text = order.note!;
      }
      if (order.conditionGrade != null && order.conditionGrade!.isNotEmpty) {
        _conditionGrade = order.conditionGrade!;
      }
      if (order.evidencePhotoUrls.isNotEmpty) {
        _extraEvidencePhotos.addAll(
          order.evidencePhotoUrls.where((u) => u.trim().isNotEmpty),
        );
      }

      if (!order.isCompleted) {
        Future.microtask(() {
          if (mounted) {
            ref
                .read(inspectionProvider.notifier)
                .fetchChecklistForOrder(order.id);
          }
        });
      }
    }
  }

  TextEditingController _noteControllerFor(ChecklistItem item) {
    final existing = _itemNoteControllers[item.id];
    if (existing != null) {
      return existing;
    }
    final ctrl = TextEditingController(text: item.inspectorNote);
    _itemNoteControllers[item.id] = ctrl;
    return ctrl;
  }

  String _shortOrderId(String id) {
    final clean = id.trim();
    if (clean.length <= 8) return clean.toUpperCase();
    return clean.substring(0, 8).toUpperCase();
  }

  Future<ImageSource?> _chooseImageSource() async {
    return showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'Chọn nguồn ảnh minh chứng',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('Chụp ảnh mới bằng Camera'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_outlined,
                  color: AppColors.mapBlue,
                ),
                title: const Text('Chọn ảnh từ Thư viện'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _generateSeal(InspectionOrder order) async {
    setState(() => _isGeneratingSeal = true);
    final sealCode = await ref
        .read(inspectionProvider.notifier)
        .generateSeal(order.id);
    if (!mounted) return;
    setState(() => _isGeneratingSeal = false);

    if (sealCode == null || sealCode.trim().isEmpty) {
      final err =
          ref.read(inspectionProvider).errorMessage ??
          'Không thể sinh mã tem niêm phong từ máy chủ.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.failRed),
      );
      return;
    }

    setState(() {
      _sealIdController.text = sealCode;
      if (_barcodeController.text.isEmpty ||
          _barcodeController.text.startsWith('SL')) {
        _barcodeController.text = sealCode.replaceAll('-', '');
      }
    });

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.qr_code_2_rounded, color: AppColors.primary, size: 28),
            SizedBox(width: 8),
            Expanded(child: Text('Mã Tem Niêm Phong')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primaryLight, width: 2),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.qr_code_scanner,
                    size: 100,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    sealCode,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: AppColors.slate900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Mã tem đã mã hóa HMAC SHA-256 Checksum chống làm giả',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.slate500),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Kỹ thuật viên in tem hoặc dán nhãn vật lý có mã QR tương ứng lên thiết bị trước khi đóng gói.',
              style: TextStyle(fontSize: 12, color: AppColors.slate700),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ĐÃ HIỂU'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Đã gán mã tem niêm phong vào biên bản thẩm định!',
                  ),
                  backgroundColor: AppColors.passGreen,
                ),
              );
            },
            icon: const Icon(Icons.check, size: 16),
            label: const Text('XÁC NHẬN DÁN TEM'),
          ),
        ],
      ),
    );
  }

  Future<String?> _validateEvidenceFile(String path) async {
    final lower = path.toLowerCase();
    final dotIdx = lower.lastIndexOf('.');
    final ext = dotIdx >= 0 ? lower.substring(dotIdx + 1) : '';
    if (ext.isNotEmpty && !_allowedExtensions.contains(ext)) {
      return 'Chỉ hỗ trợ ảnh định dạng JPG, PNG hoặc WebP.';
    }
    try {
      final file = File(path);
      final size = await file.length();
      if (size <= 0) return 'Tệp ảnh rỗng, vui lòng chọn ảnh khác.';
      if (size >= _maxPhotoBytes) {
        return 'Ảnh phải nhỏ hơn 5MB (5.000.000 bytes). Vui lòng chọn ảnh nhẹ hơn.';
      }
    } catch (_) {}
    return null;
  }

  Future<void> _captureChecklistEvidence(ChecklistItem item) async {
    final source = await _chooseImageSource();
    if (source == null || !mounted) return;

    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
      );
      if (image == null || !mounted) return;

      final fileErr = await _validateEvidenceFile(image.path);
      if (fileErr != null) {
        if (!mounted) return;
        setState(() {
          _evidenceFileErrors = [fileErr];
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(fileErr), backgroundColor: AppColors.failRed),
        );
        return;
      }

      setState(() {
        _isUploadingEvidence = true;
        _evidenceFileErrors = [];
      });
      final url = await ref
          .read(inspectionProvider.notifier)
          .uploadEvidencePhoto(image.path);
      if (!mounted) return;

      if (url == null) {
        final message =
            ref.read(inspectionProvider).errorMessage ??
            'Không thể tải ảnh minh chứng lên hệ thống.';
        setState(() {
          _evidenceFileErrors = [message];
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: AppColors.failRed),
        );
        return;
      }

      setState(() {
        _validationErrors = [];
        _evidenceFileErrors = [];
      });

      // Preserve item.passed (keep null if unevaluated — NEVER flip to false!).
      final latestItem = ref
          .read(inspectionProvider)
          .currentChecklist
          .where((c) => c.id == item.id)
          .firstOrNull;
      ref
          .read(inspectionProvider.notifier)
          .updateChecklistItem(
            item.id,
            latestItem?.passed ?? item.passed,
            latestItem?.inspectorNote ?? item.inspectorNote,
            url,
          );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã tải ảnh minh chứng cho hạng mục.'),
          backgroundColor: AppColors.passGreen,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppException.messageFromError(
              error,
              fallback: 'Không thể chọn hoặc chụp ảnh minh chứng lúc này.',
            ),
          ),
          backgroundColor: AppColors.failRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUploadingEvidence = false);
    }
  }

  Future<void> _uploadBatchPaths(List<String> candidatePaths) async {
    final state = ref.read(inspectionProvider);
    final existingCount = <String>{
      ..._extraEvidencePhotos.map((u) => u.trim()),
      ...state.currentChecklist.map((item) => item.photoProofUrl?.trim() ?? ''),
    }.where((u) => u.isNotEmpty).length;
    final remaining =
        InspectionReportValidation.maximumEvidencePhotos - existingCount;
    if (remaining <= 0) {
      if (!mounted) return;
      const maxMsg = 'Đã đạt tối đa 10 ảnh minh chứng cho biên bản.';
      setState(() {
        _evidenceFileErrors = [maxMsg];
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(maxMsg),
          backgroundColor: AppColors.failRed,
        ),
      );
      return;
    }

    final validPaths = <String>[];
    final fileErrors = <String>[];
    for (final path in candidatePaths.take(remaining)) {
      final err = await _validateEvidenceFile(path);
      if (err != null) {
        if (!fileErrors.contains(err)) {
          fileErrors.add(err);
        }
      } else {
        validPaths.add(path);
      }
    }

    if (fileErrors.isNotEmpty && mounted) {
      setState(() {
        _evidenceFileErrors = fileErrors;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(fileErrors.first),
          backgroundColor: AppColors.failRed,
        ),
      );
    }
    if (validPaths.isEmpty || !mounted) return;

    setState(() {
      _isUploadingEvidence = true;
      if (fileErrors.isEmpty) {
        _evidenceFileErrors = [];
      }
    });
    try {
      final uploaded = validPaths.length == 1
          ? [
              if ((await ref
                      .read(inspectionProvider.notifier)
                      .uploadEvidencePhoto(validPaths.first))
                  case final String singleUrl)
                singleUrl,
            ]
          : await ref
                .read(inspectionProvider.notifier)
                .uploadMultipleEvidencePhotos(validPaths);

      if (!mounted) return;
      if (uploaded.isEmpty) {
        final message =
            ref.read(inspectionProvider).errorMessage ??
            'Không thể tải ảnh minh chứng lên hệ thống. Bạn có thể bấm Thử tải lại.';
        setState(() {
          for (final p in validPaths) {
            if (!_failedEvidencePaths.contains(p)) {
              _failedEvidencePaths.add(p);
            }
          }
          _evidenceFileErrors = [message];
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: AppColors.failRed),
        );
        return;
      }

      setState(() {
        for (final url in uploaded) {
          if (!_extraEvidencePhotos.contains(url)) {
            _extraEvidencePhotos.add(url);
          }
        }
        _validationErrors = [];
        if (fileErrors.isEmpty) {
          _evidenceFileErrors = [];
        }
        for (final p in validPaths) {
          _failedEvidencePaths.remove(p);
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            uploaded.length == 1
                ? 'Đã thêm ảnh minh chứng vào biên bản.'
                : 'Đã tải lên ${uploaded.length} ảnh minh chứng vào biên bản.',
          ),
          backgroundColor: AppColors.passGreen,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        for (final p in validPaths) {
          if (!_failedEvidencePaths.contains(p)) {
            _failedEvidencePaths.add(p);
          }
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể tải ảnh minh chứng: $error'),
          backgroundColor: AppColors.failRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUploadingEvidence = false);
    }
  }

  Future<void> _addExtraEvidencePhoto() async {
    final source = await _chooseImageSource();
    if (source == null || !mounted) return;

    try {
      if (source == ImageSource.gallery) {
        final images = await ImagePicker().pickMultiImage(imageQuality: 85);
        if (images.isEmpty || !mounted) return;
        await _uploadBatchPaths(images.map((e) => e.path).toList());
      } else {
        final image = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
        );
        if (image == null || !mounted) return;
        await _uploadBatchPaths([image.path]);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppException.messageFromError(
              error,
              fallback: 'Không thể chọn hoặc chụp ảnh minh chứng lúc này.',
            ),
          ),
          backgroundColor: AppColors.failRed,
        ),
      );
    }
  }

  Future<void> _retryFailedUploads() async {
    if (_failedEvidencePaths.isEmpty || _isUploadingEvidence) return;
    final paths = List<String>.from(_failedEvidencePaths);
    await _uploadBatchPaths(paths);
  }

  String _composeStructuredNote() {
    return InspectionOrder.buildStructuredNote(
      packagingCode: _packagingStatus,
      accessoriesNote: _accessoriesController.text,
      exteriorNote: _exteriorNoteController.text,
      conclusionNote: _overallNoteController.text,
    );
  }

  void _openCertificatePreview(
    InspectionOrder order,
    List<ChecklistItem> checklist,
    List<String> evidencePhotos,
  ) {
    final scoreSummary = InspectionReportValidation.calculateScoreSummary(
      checklist,
    );
    final previewScore = order.isCompleted
        ? (order.conditionScore ?? scoreSummary.suggestedScore)
        : scoreSummary.suggestedScore;
    final previewStatus = order.isCompleted
        ? order.status
        : scoreSummary.recommendedOutcome;
    final previewOrder = InspectionOrder(
      id: order.id,
      postId: order.postId,
      preListingQuoteId: order.preListingQuoteId,
      inspectionScope: order.inspectionScope,
      postTitle: order.postTitle,
      postImageUrls: order.postImageUrls,
      postPrice: order.postPrice,
      sellerId: order.sellerId,
      sellerName: order.sellerName,
      sellerPhone: order.sellerPhone,
      sellerAddress: order.sellerAddress,
      buyerId: order.buyerId,
      buyerName: order.buyerName,
      buyerPhone: order.buyerPhone,
      buyerAddress: order.buyerAddress,
      inspectorId: order.inspectorId,
      inspectorName: order.inspectorName,
      inspectionCenterId: order.inspectionCenterId,
      inspectionCenterName: order.inspectionCenterName,
      orderType: order.orderType,
      feePayer: order.feePayer,
      status: previewStatus,
      note: _composeStructuredNote(),
      tamperSealId: order.isAtHome && _sealIdController.text.trim().isNotEmpty
          ? _sealIdController.text.trim()
          : order.tamperSealId,
      evidencePhotoUrls: evidencePhotos,
      conditionScore: previewScore,
      conditionGrade: _conditionGrade,
    );

    DigitalInspectionCertificateSheet.show(
      context,
      order: previewOrder,
      checklist: checklist,
      isPreview: true,
    );
  }

  @override
  void dispose() {
    _accessoriesController.dispose();
    _exteriorNoteController.dispose();
    _sealIdController.dispose();
    _barcodeController.dispose();
    _videoUrlController.dispose();
    _unboxingVideoUrlController.dispose();
    _overallNoteController.dispose();
    for (final ctrl in _itemNoteControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Future<void> _submit(InspectionOrder order, String outcome) async {
    final state = ref.read(inspectionProvider);
    final checklist = state.currentChecklist;
    if (state.isChecklistLoading ||
        state.checklistError != null ||
        checklist.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Chưa tải xong danh mục tiêu chí kiểm định. Vui lòng thử lại.',
          ),
          backgroundColor: AppColors.failRed,
        ),
      );
      return;
    }

    final combinedEvidencePhotos = <String>{
      ..._extraEvidencePhotos.map((u) => u.trim()),
      ...checklist.map((item) => item.photoProofUrl?.trim() ?? ''),
    }.where((url) => url.isNotEmpty).toList();

    final scoreSummary = InspectionReportValidation.calculateScoreSummary(
      checklist,
    );
    final computedScore = scoreSummary.suggestedScore;

    final validationErrors = InspectionReportValidation.validateAll(
      outcome: outcome,
      conditionScore: computedScore.toDouble(),
      conditionGrade: _conditionGrade,
      checklist: checklist,
      evidencePhotoCount: combinedEvidencePhotos.length,
      evidenceUploading: _isUploadingEvidence,
      signatureConfirmed: _signatureConfirmed,
      intakeNote: _accessoriesController.text,
      exteriorNote: _exteriorNoteController.text,
      inspectorNote: _overallNoteController.text,
    );

    if (validationErrors.isNotEmpty) {
      setState(() {
        _validationErrors = validationErrors;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            validationErrors.length == 1
                ? validationErrors.first
                : 'Còn ${validationErrors.length} mục cần hoàn thiện trước khi nộp biên bản.',
          ),
          backgroundColor: AppColors.failRed,
        ),
      );
      return;
    }

    if (_validationErrors.isNotEmpty || _evidenceFileErrors.isNotEmpty) {
      setState(() {
        _validationErrors = [];
        _evidenceFileErrors = [];
      });
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              outcome == 'PASSED'
                  ? Icons.verified_outlined
                  : Icons.warning_amber_rounded,
              color: outcome == 'PASSED'
                  ? AppColors.passGreen
                  : AppColors.failRed,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Xác nhận nộp biên bản?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kết luận: ${outcome == 'PASSED' ? 'ĐẠT CHUẨN' : 'KHÔNG ĐẠT'}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: outcome == 'PASSED'
                    ? AppColors.passGreen
                    : AppColors.failRed,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Điểm đánh giá: $computedScore/100 (${InspectionOrder.formatConditionGrade(_conditionGrade)})',
            ),
            Text('Ảnh minh chứng đính kèm: ${combinedEvidencePhotos.length} ảnh'),
            if (_sealIdController.text.trim().isNotEmpty && order.isAtHome)
              Text('Mã tem niêm phong: ${_sealIdController.text.trim()}'),
            const SizedBox(height: 8),
            const Text(
              'Sau khi nộp, biên bản kiểm định không thể chỉnh sửa. Bạn có chắc chắn muốn tiếp tục?',
              style: TextStyle(fontSize: 12.5, color: AppColors.slate600),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: outcome == 'PASSED'
                  ? AppColors.passGreen
                  : AppColors.failRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xác nhận nộp'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final success = await ref
        .read(inspectionProvider.notifier)
        .submitInspectionResult(
          orderId: order.id,
          status: outcome,
          conditionScore: computedScore,
          conditionGrade: _conditionGrade,
          tamperSealId: order.isAtHome ? _sealIdController.text.trim() : null,
          barcode: order.isAtHome ? _barcodeController.text.trim() : null,
          videoProofUrl: order.isAtHome
              ? _videoUrlController.text.trim()
              : null,
          unboxingVideoUrl: _unboxingVideoUrlController.text.trim(),
          evidencePhotoUrls: combinedEvidencePhotos,
          note: _composeStructuredNote(),
          isAtCenter: order.isAtCenter,
        );

    if (!mounted) return;

    if (success) {
      final latestState = ref.read(inspectionProvider);
      final updatedOrder = latestState.selectedOrder?.id == order.id
          ? latestState.selectedOrder
          : latestState.orders.where((o) => o.id == order.id).firstOrNull;
      final finalSealId =
          (updatedOrder?.tamperSealId?.trim().isNotEmpty ?? false)
          ? updatedOrder!.tamperSealId!.trim()
          : (order.isAtHome ? _sealIdController.text.trim() : '');

      if (updatedOrder != null && mounted) {
        setState(() {
          _order = updatedOrder;
        });
      }

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(
                outcome == 'PASSED'
                    ? Icons.verified
                    : Icons.warning_amber_rounded,
                color: outcome == 'PASSED'
                    ? AppColors.passGreen
                    : AppColors.failRed,
                size: 28,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  outcome == 'PASSED'
                      ? 'Kiểm Định ĐẠT CHUẨN'
                      : 'Kiểm Định KHÔNG ĐẠT',
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Biên bản kỹ thuật và kết quả checklist đã được nộp thành công lên hệ thống SecondLife.',
                style: TextStyle(fontSize: 14, color: AppColors.slate700),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.slate100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (finalSealId.isNotEmpty) ...[
                      Text(
                        'Mã tem niêm phong: $finalSealId',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      'Điểm đánh giá: $computedScore/100 (${InspectionOrder.formatConditionGrade(_conditionGrade)})',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.slate700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.go('/dashboard');
              },
              child: const Text('VỀ DANH SÁCH'),
            ),
            if (finalSealId.isNotEmpty)
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  context.push('/seal-verification', extra: finalSealId);
                },
                child: const Text('XEM CHỨNG THƯ TEM'),
              ),
          ],
        ),
      );
    } else {
      final err =
          ref.read(inspectionProvider).errorMessage ??
          'Không thể nộp biên bản kiểm định. Vui lòng thử lại.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.failRed),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Biên Bản Kỹ Thuật')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Không tìm thấy đơn kiểm định. Vui lòng mở từ danh sách nhiệm vụ.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final state = ref.watch(inspectionProvider);
    final isReadOnly = order.isCompleted;
    final storedChecklist = isReadOnly
        ? ChecklistItem.parseStoredResults(order.checklistResultJson)
        : const <ChecklistItem>[];
    final checklist = isReadOnly
        ? (storedChecklist.isNotEmpty
              ? storedChecklist
              : state.currentChecklist)
        : state.currentChecklist;

    final hasChecklist = checklist.isNotEmpty;
    final mandatoryItems = checklist.where((item) => item.mandatory);
    final hasPendingMandatory =
        !hasChecklist || mandatoryItems.any((item) => item.passed == null);
    final allMandatoryPassed =
        hasChecklist && mandatoryItems.every((item) => item.passed == true);
    final scoreSummary = InspectionReportValidation.calculateScoreSummary(
      checklist,
    );
    final displayScore = isReadOnly
        ? (order.conditionScore ?? scoreSummary.suggestedScore)
        : scoreSummary.suggestedScore;

    final allEvidencePhotos = <String>{
      ..._extraEvidencePhotos.map((u) => u.trim()),
      ...checklist.map((item) => item.photoProofUrl?.trim() ?? ''),
    }.where((url) => url.isNotEmpty).toList();
    final evidencePhotoCount = allEvidencePhotos.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isReadOnly
              ? 'Biên Bản Kiểm Định (Chỉ Xem)'
              : 'Biên Bản Kỹ Thuật & Cấp Tem',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: AppColors.slate100,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.settings_suggest,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Đơn kiểm định #${_shortOrderId(order.id)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.slate500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            order.postTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (isReadOnly) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: order.status == 'FAILED'
                      ? AppColors.failRedLight
                      : AppColors.passGreenLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: order.status == 'FAILED'
                        ? AppColors.failRed.withValues(alpha: 0.4)
                        : AppColors.passGreen.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          order.status == 'FAILED'
                              ? Icons.cancel_outlined
                              : Icons.verified_outlined,
                          color: order.status == 'FAILED'
                              ? AppColors.failRed
                              : AppColors.passGreen,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Biên bản đã hoàn tất: ${order.statusLabel}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: order.status == 'FAILED'
                                  ? AppColors.failRed
                                  : AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Điểm: $displayScore/100 • Hạng: ${InspectionOrder.formatConditionGrade(order.conditionGrade ?? _conditionGrade)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate800,
                      ),
                    ),
                    if (order.tamperSealId != null &&
                        order.tamperSealId!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Mã tem niêm phong: ${order.tamperSealId}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.slate900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        onPressed: () => context.push(
                          '/seal-verification',
                          extra: order.tamperSealId!.trim(),
                        ),
                        icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                        label: const Text('XEM CHỨNG THƯ TEM NIÊM PHONG'),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Section 1: Checklist Items
            const Text(
              '1. Danh Mục Tiêu Chuẩn Kiểm Định',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.slate900,
              ),
            ),
            const SizedBox(height: 6),

            if (!isReadOnly && state.isChecklistLoading)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text(
                        'Đang tải danh mục tiêu chí kiểm định...',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.slate600,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (!isReadOnly && state.checklistError != null)
              Card(
                color: AppColors.failRedLight,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.failRed,
                        size: 36,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        state.checklistError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.failRed,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () => ref
                            .read(inspectionProvider.notifier)
                            .fetchChecklistForOrder(order.id),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              )
            else if (!hasChecklist)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.playlist_remove_outlined,
                        size: 36,
                        color: AppColors.slate400,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isReadOnly
                            ? 'Không có chi tiết checklist được lưu kèm biên bản này.'
                            : 'Chưa có danh mục tiêu chí kiểm định cho đơn này.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.slate600,
                        ),
                      ),
                      if (!isReadOnly) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () => ref
                              .read(inspectionProvider.notifier)
                              .fetchChecklistForOrder(order.id),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Tải lại checklist'),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            else ...[
              if (!isReadOnly) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasPendingMandatory
                            ? 'Còn tiêu chí bắt buộc chưa được đánh giá.'
                            : allMandatoryPassed
                            ? 'Tất cả tiêu chí bắt buộc đã ĐẠT CHUẨN'
                            : 'Đã đánh giá tiêu chí bắt buộc; có mục không đạt.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              allMandatoryPassed && !hasPendingMandatory
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: allMandatoryPassed && !hasPendingMandatory
                              ? AppColors.passGreen
                              : AppColors.slate500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              ...checklist.map((item) => _buildChecklistCard(item, isReadOnly)),
            ],

            const SizedBox(height: 16),

            // Section 2: Score & Condition Grade
            const Text(
              '2. Điểm Số Đánh Giá & Phân Hạng Máy',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.slate900,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Điểm chất lượng (tự động tính):',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '$displayScore / 100',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: displayScore > 75 && !scoreSummary.hasFailedMandatory
                                ? AppColors.passGreen
                                : AppColors.failRed,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (displayScore / 100).clamp(0.0, 1.0),
                        minHeight: 10,
                        backgroundColor: AppColors.slate200,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          displayScore > 75 && !scoreSummary.hasFailedMandatory
                              ? AppColors.passGreen
                              : AppColors.failRed,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        scoreSummary.evaluatedCount == 0
                            ? 'Chưa chấm hạng mục nào. Điểm sẽ tự tính theo tỷ lệ hạng mục Đạt.'
                            : scoreSummary.hasFailedMandatory
                            ? 'Đạt ${scoreSummary.passedCount}/${scoreSummary.evaluatedCount} hạng mục · Giới hạn tối đa 75 điểm vì có tiêu chí bắt buộc không đạt.'
                            : 'Đạt ${scoreSummary.passedCount}/${scoreSummary.evaluatedCount} hạng mục · Ngưỡng đạt chuẩn: > 75 điểm và không lỗi tiêu chí bắt buộc.',
                        style: TextStyle(
                          fontSize: 12,
                          color: scoreSummary.hasFailedMandatory
                              ? AppColors.failRed
                              : AppColors.slate600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Text(
                          'Phân hạng máy: ',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.slate600,
                          ),
                        ),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              InspectionOrder.formatConditionGrade(_conditionGrade),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Phân hạng ngoại quan',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    IgnorePointer(
                      ignoring: isReadOnly,
                      child: Opacity(
                        opacity: isReadOnly ? 0.75 : 1.0,
                        child: RadioGroup<String>(
                          groupValue:
                              InspectionReportValidation.conditionGrades
                                  .contains(_conditionGrade)
                              ? _conditionGrade
                              : null,
                          onChanged: (value) {
                            if (!isReadOnly && value != null) {
                              setState(() {
                                _conditionGrade = value;
                                _validationErrors = [];
                              });
                            }
                          },
                          child: Column(
                            children:
                                [
                                      (
                                        value: 'Like New',
                                        title: 'Hạng S / A+ · Như mới',
                                        detail: 'Như mới, không tì vết',
                                      ),
                                      (
                                        value: 'Good',
                                        title: 'Hạng A / B · Rất đẹp',
                                        detail: 'Trầy xước dăm siêu nhẹ',
                                      ),
                                      (
                                        value: 'Fair',
                                        title: 'Hạng C · Đã qua sử dụng',
                                        detail:
                                            'Cấn móp hoặc trầy xước nhìn thấy rõ',
                                      ),
                                    ]
                                    .map(
                                      (grade) => RadioListTile<String>(
                                        value: grade.value,
                                        title: Text(grade.title),
                                        subtitle: Text(grade.detail),
                                        contentPadding: EdgeInsets.zero,
                                        dense: true,
                                        activeColor: AppColors.primary,
                                      ),
                                    )
                                    .toList(),
                          ),
                        ),
                      ),
                    ),
                    if (!isReadOnly &&
                        !InspectionReportValidation.conditionGrades.contains(
                          _conditionGrade,
                        ))
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Hạng đang lưu: ${InspectionOrder.formatConditionGrade(_conditionGrade)}. Vui lòng chọn một phân hạng được hỗ trợ.',
                          style: const TextStyle(
                            color: AppColors.failRed,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _packagingStatus,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Tình trạng bao bì tiếp nhận',
                        prefixIcon: Icon(
                          Icons.inventory_2_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'INTACT',
                          child: Text(
                            'Nguyên vẹn - Đóng gói mút xốp / bọc chuẩn',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'SLIGHT_DAMAGE',
                          child: Text(
                            'Bao bì / hộp hơi trầy xước nhưng máy an toàn',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'HEAVY_DAMAGE',
                          child: Text(
                            'Bao bì rách nặng / Thùng móp méo nguy cơ va đập',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: isReadOnly
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() => _packagingStatus = val);
                              }
                            },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _accessoriesController,
                      readOnly: isReadOnly,
                      maxLength: isReadOnly
                          ? null
                          : InspectionReportValidation.intakeNoteMax,
                      onChanged: isReadOnly
                          ? null
                          : (_) => setState(() {
                              if (_validationErrors.isNotEmpty) {
                                _validationErrors = [];
                              }
                            }),
                      decoration: InputDecoration(
                        labelText: 'Phụ kiện đi kèm & ghi chú tiếp nhận (tùy chọn)',
                        hintText: 'VD: Đầy đủ dây nguồn, chân đế, phiếu bảo hành...',
                        prefixIcon: const Icon(
                          Icons.cable_outlined,
                          color: AppColors.slate600,
                        ),
                        counterText: isReadOnly
                            ? null
                            : '${_accessoriesController.text.length}/${InspectionReportValidation.intakeNoteMax}',
                        errorText:
                            !isReadOnly &&
                                _accessoriesController.text.trim().length >
                                    InspectionReportValidation.intakeNoteMax
                            ? 'Tối đa ${InspectionReportValidation.intakeNoteMax} ký tự.'
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _exteriorNoteController,
                      readOnly: isReadOnly,
                      maxLines: 2,
                      maxLength: isReadOnly
                          ? null
                          : InspectionReportValidation.exteriorNoteMax,
                      onChanged: isReadOnly
                          ? null
                          : (_) => setState(() {
                              if (_validationErrors.isNotEmpty) {
                                _validationErrors = [];
                              }
                            }),
                      decoration: InputDecoration(
                        labelText: 'Mô tả ngoại quan chi tiết (tùy chọn)',
                        hintText: 'Ghi nhận vết xước, cấn móp thực tế nếu có...',
                        prefixIcon: const Icon(
                          Icons.visibility_outlined,
                          color: AppColors.slate600,
                        ),
                        counterText: isReadOnly
                            ? null
                            : '${_exteriorNoteController.text.length}/${InspectionReportValidation.exteriorNoteMax}',
                        errorText:
                            !isReadOnly &&
                                _exteriorNoteController.text.trim().length >
                                    InspectionReportValidation.exteriorNoteMax
                            ? 'Tối đa ${InspectionReportValidation.exteriorNoteMax} ký tự.'
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Section 3: Tamper Seal, Video & Notes
            Text(
              order.isAtHome
                  ? '3. Tem Niêm Phong Chống Tráo & Bằng Chứng Video'
                  : '3. Video Khui Kiện & Ghi Chú Kiểm Định',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.slate900,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (order.isAtHome) ...[
                      TextField(
                        controller: _sealIdController,
                        readOnly: isReadOnly,
                        decoration: InputDecoration(
                          labelText: 'Mã Tem Niêm Phong',
                          prefixIcon: const Icon(
                            Icons.qr_code,
                            color: AppColors.secondary,
                          ),
                          suffixIcon: isReadOnly
                              ? null
                              : IconButton(
                                  icon: const Icon(
                                    Icons.qr_code_scanner,
                                    color: AppColors.primary,
                                  ),
                                  tooltip: 'Quét camera mã tem',
                                  onPressed: () async {
                                    final scanned = await context.push<String>(
                                      '/seal-scanner',
                                    );
                                    if (scanned != null &&
                                        scanned.isNotEmpty &&
                                        mounted) {
                                      setState(
                                        () => _sealIdController.text = scanned,
                                      );
                                    }
                                  },
                                ),
                        ),
                      ),
                      if (!isReadOnly) ...[
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _isGeneratingSeal
                                ? null
                                : () => _generateSeal(order),
                            icon: _isGeneratingSeal
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.auto_awesome,
                                    color: AppColors.primary,
                                    size: 18,
                                  ),
                            label: Text(
                              _isGeneratingSeal
                                  ? 'Đang sinh mã bảo mật...'
                                  : 'Sinh mã tem QR niêm phong (SHA-256)',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(color: AppColors.primary),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _barcodeController,
                        readOnly: isReadOnly,
                        decoration: const InputDecoration(
                          labelText: 'Mã Vạch Thân Máy',
                          prefixIcon: Icon(
                            Icons.barcode_reader,
                            color: AppColors.slate600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _videoUrlController,
                        readOnly: isReadOnly,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText:
                              'Đường dẫn Video kiểm tra máy (Cloudinary / S3)',
                          helperText:
                              'Lưu trữ bằng chứng video kiểm định có hiệu lực trong vòng 14 ngày',
                          prefixIcon: Icon(
                            Icons.videocam_outlined,
                            color: AppColors.mapBlue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: _unboxingVideoUrlController,
                      readOnly: isReadOnly,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText:
                            'Đường dẫn video khui kiện (không bắt buộc)',
                        helperText:
                            'Được gửi kèm biên bản nếu có video khui kiện.',
                        prefixIcon: Icon(
                          Icons.inventory_2_outlined,
                          color: AppColors.mapBlue,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _overallNoteController,
                      readOnly: isReadOnly,
                      maxLength: isReadOnly
                          ? null
                          : InspectionReportValidation.inspectorNoteMax,
                      onChanged: isReadOnly
                          ? null
                          : (_) => setState(() {
                              if (_validationErrors.isNotEmpty) {
                                _validationErrors = [];
                              }
                            }),
                      decoration: InputDecoration(
                        labelText: 'Kết luận chuyên môn của Kỹ thuật viên',
                        prefixIcon: const Icon(
                          Icons.edit_note,
                          color: AppColors.slate600,
                        ),
                        counterText: isReadOnly
                            ? null
                            : '${_overallNoteController.text.length}/${InspectionReportValidation.inspectorNoteMax}',
                        errorText:
                            !isReadOnly &&
                                _overallNoteController.text.trim().length >
                                    InspectionReportValidation.inspectorNoteMax
                            ? 'Tối đa ${InspectionReportValidation.inspectorNoteMax} ký tự.'
                            : null,
                      ),
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Section 4: Evidence Photos Gallery & Summary
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: evidencePhotoCount == 0
                    ? AppColors.failRedLight
                    : AppColors.passGreenLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        evidencePhotoCount == 0
                            ? Icons.photo_camera_back_outlined
                            : Icons.check_circle_outline,
                        size: 18,
                        color: evidencePhotoCount == 0
                            ? AppColors.failRed
                            : AppColors.passGreen,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Ảnh minh chứng: $evidencePhotoCount/${InspectionReportValidation.maximumEvidencePhotos}${isReadOnly ? "" : " (cần ít nhất 1 ảnh)"}',
                          style: TextStyle(
                            fontSize: 12,
                            color: evidencePhotoCount == 0
                                ? AppColors.failRed
                                : AppColors.slate700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (allEvidencePhotos.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: allEvidencePhotos.map((url) {
                        final isRemovableExtra =
                            !isReadOnly && _extraEvidencePhotos.contains(url);
                        return Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                url,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 64,
                                  height: 64,
                                  color: AppColors.slate100,
                                  child: const Icon(
                                    Icons.image_outlined,
                                    color: AppColors.slate400,
                                  ),
                                ),
                              ),
                            ),
                            if (isRemovableExtra)
                              Positioned(
                                top: -6,
                                right: -6,
                                child: InkWell(
                                  onTap: () => setState(
                                    () => _extraEvidencePhotos.remove(url),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: const BoxDecoration(
                                      color: AppColors.failRed,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      }).toList(),
                    ),
                  ],
                  if (!isReadOnly) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed:
                              _isUploadingEvidence ||
                                  evidencePhotoCount >=
                                      InspectionReportValidation
                                          .maximumEvidencePhotos
                              ? null
                              : _addExtraEvidencePhoto,
                          icon: _isUploadingEvidence
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.add_a_photo_outlined,
                                  size: 16,
                                ),
                          label: const Text('Thêm ảnh minh chứng chung'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        if (_failedEvidencePaths.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: _isUploadingEvidence
                                ? null
                                : _retryFailedUploads,
                            icon: const Icon(
                              Icons.refresh_rounded,
                              size: 16,
                              color: AppColors.failRed,
                            ),
                            label: Text(
                              'Thử tải lại (${_failedEvidencePaths.length} ảnh lỗi)',
                              style: const TextStyle(color: AppColors.failRed),
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: AppColors.failRed),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            if (!isReadOnly) ...[
              const SizedBox(height: 12),
              CheckboxListTile(
                value: _signatureConfirmed,
                onChanged: state.isSubmitting
                    ? null
                    : (confirmed) => setState(() {
                        _signatureConfirmed = confirmed ?? false;
                        if (_signatureConfirmed && _validationErrors.isNotEmpty) {
                          _validationErrors = [];
                        }
                      }),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text(
                  'Đính kèm chữ ký',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Bắt buộc xác nhận trước khi nộp biên bản kiểm định.',
                ),
              ),

              OutlinedButton.icon(
                onPressed: () => _openCertificatePreview(
                  order,
                  checklist,
                  allEvidencePhotos,
                ),
                icon: const Icon(Icons.preview_outlined),
                label: const Text(
                  'XEM TRƯỚC CHỨNG NHẬN KIỂM ĐỊNH',
                  textAlign: TextAlign.center,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  padding: const EdgeInsets.symmetric(
                    vertical: 13,
                    horizontal: 12,
                  ),
                ),
              ),
              const SizedBox(height: 10),

              if (_validationErrors.isNotEmpty ||
                  _evidenceFileErrors.isNotEmpty) ...[
                _buildValidationSummaryCard(),
                const SizedBox(height: 12),
              ],

              // Submit Buttons: PASS or FAIL (auto-gated to match Web FE threshold)
              ElevatedButton.icon(
                onPressed:
                    state.isSubmitting ||
                        state.isChecklistLoading ||
                        state.checklistError != null ||
                        !hasChecklist ||
                        hasPendingMandatory ||
                        !allMandatoryPassed ||
                        !scoreSummary.canPass
                    ? null
                    : () => _submit(order, 'PASSED'),
                icon: const Icon(Icons.verified_outlined),
                label: const Text(
                  'KÝ DUYỆT & CẤP CHỨNG NHẬN ĐẠT CHUẨN',
                  textAlign: TextAlign.center,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.passGreen,
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 12,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed:
                    state.isSubmitting ||
                        state.isChecklistLoading ||
                        state.checklistError != null ||
                        !hasChecklist ||
                        hasPendingMandatory ||
                        scoreSummary.canPass
                    ? null
                    : () => _submit(order, 'FAILED'),
                icon: const Icon(Icons.cancel_outlined),
                label: const Text(
                  'KÝ TỪ CHỐI - KHÔNG ĐẠT YÊU CẦU',
                  textAlign: TextAlign.center,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.failRed,
                  side: const BorderSide(color: AppColors.failRed),
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildChecklistCard(ChecklistItem item, bool isReadOnly) {
    final noteCtrl = _noteControllerFor(item);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: AppColors.primaryContainer,
                  child: Text(
                    '${item.orderIndex}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.itemTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (item.mandatory)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'Bắt buộc',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                  ),
              ],
            ),
            if (item.criteriaDescription.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                item.criteriaDescription,
                style: const TextStyle(fontSize: 12, color: AppColors.slate600),
              ),
            ],
            const SizedBox(height: 10),

            if (isReadOnly) ...[
              Row(
                children: [
                  Icon(
                    item.passed == true
                        ? Icons.check_circle
                        : (item.passed == false
                              ? Icons.cancel
                              : Icons.help_outline),
                    size: 18,
                    color: item.passed == true
                        ? AppColors.passGreen
                        : (item.passed == false
                              ? AppColors.failRed
                              : AppColors.slate400),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item.passed == true
                          ? 'ĐẠT'
                          : (item.passed == false
                                ? 'KHÔNG ĐẠT'
                                : 'Chưa đánh giá'),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: item.passed == true
                            ? AppColors.passGreen
                            : (item.passed == false
                                  ? AppColors.failRed
                                  : AppColors.slate500),
                      ),
                    ),
                  ),
                ],
              ),
              if (item.inspectorNote.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Ghi chú kỹ thuật viên: ${item.inspectorNote}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.slate700,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              if (item.photoProofUrl != null &&
                  item.photoProofUrl!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    item.photoProofUrl!,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 72,
                      height: 72,
                      color: AppColors.slate100,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.slate400,
                      ),
                    ),
                  ),
                ),
              ],
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isUploadingEvidence
                          ? null
                          : () => _captureChecklistEvidence(item),
                      icon: const Icon(Icons.camera_alt_outlined, size: 16),
                      label: Text(
                        item.photoProofUrl == null
                            ? 'Ảnh minh chứng (Camera/Thư viện)'
                            : 'Đổi ảnh minh chứng',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              if (item.photoProofUrl != null &&
                  item.photoProofUrl!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            item.photoProofUrl!,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 56,
                              height: 56,
                              color: AppColors.slate100,
                              child: const Icon(
                                Icons.image_outlined,
                                color: AppColors.slate400,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: -6,
                          right: -6,
                          child: InkWell(
                            onTap: () {
                              ref
                                  .read(inspectionProvider.notifier)
                                  .updateChecklistItem(
                                    item.id,
                                    item.passed,
                                    item.inspectorNote,
                                    null,
                                    clearPhotoProofUrl: true,
                                  );
                            },
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: AppColors.failRed,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle,
                            size: 15,
                            color: AppColors.passGreen,
                          ),
                          SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Đã tải ảnh minh chứng',
                              style: TextStyle(fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLength: InspectionReportValidation.checklistNoteMax,
                decoration: InputDecoration(
                  labelText: item.passed == false
                      ? 'Ghi chú lỗi (bắt buộc, tối thiểu ${InspectionReportValidation.checklistNoteMinOnFail} ký tự)'
                      : 'Ghi chú tiêu chí (tối thiểu ${InspectionReportValidation.checklistNoteMinOnPass} ký tự nếu nhập)',
                  hintText: item.passed == false
                      ? 'Mô tả chi tiết lỗi phát hiện (tối thiểu 10 ký tự)...'
                      : 'Nhập nhận xét kỹ thuật cho hạng mục này...',
                  isDense: true,
                  counterText:
                      '${noteCtrl.text.length}/${InspectionReportValidation.checklistNoteMax}',
                  errorText:
                      InspectionReportValidation.validateChecklistItemNote(
                        item,
                      ),
                  errorMaxLines: 2,
                ),
                style: const TextStyle(fontSize: 12.5),
                onChanged: (val) {
                  if (_validationErrors.isNotEmpty) {
                    setState(() => _validationErrors = []);
                  }
                  ref
                      .read(inspectionProvider.notifier)
                      .updateChecklistItem(
                        item.id,
                        item.passed,
                        val,
                        item.photoProofUrl,
                      );
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        ref
                            .read(inspectionProvider.notifier)
                            .updateChecklistItem(
                              item.id,
                              true,
                              noteCtrl.text,
                              item.photoProofUrl,
                            );
                      },
                      icon: const Icon(Icons.check_circle_outline, size: 16),
                      label: const Text(
                        'ĐẠT',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: item.passed == true
                            ? AppColors.passGreenLight
                            : null,
                        foregroundColor: item.passed == true
                            ? AppColors.passGreen
                            : AppColors.slate600,
                        side: BorderSide(
                          color: item.passed == true
                              ? AppColors.passGreen
                              : AppColors.cardBorder,
                          width: item.passed == true ? 2 : 1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        if (_validationErrors.isNotEmpty) {
                          setState(() => _validationErrors = []);
                        }
                        ref
                            .read(inspectionProvider.notifier)
                            .updateChecklistItem(
                              item.id,
                              false,
                              noteCtrl.text,
                              item.photoProofUrl,
                            );
                      },
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: const Text(
                        'KHÔNG ĐẠT',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: item.passed == false
                            ? AppColors.failRedLight
                            : null,
                        foregroundColor: item.passed == false
                            ? AppColors.failRed
                            : AppColors.slate600,
                        side: BorderSide(
                          color: item.passed == false
                              ? AppColors.failRed
                              : AppColors.cardBorder,
                          width: item.passed == false ? 2 : 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildValidationSummaryCard() {
    final allErrors = <String>[
      ..._evidenceFileErrors,
      ..._validationErrors,
    ];
    if (allErrors.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.error_outline_rounded,
                size: 18,
                color: Color(0xFFE11D48),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cần hoàn thiện ${allErrors.length} mục trước khi nộp',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF9F1239),
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  setState(() {
                    _validationErrors = [];
                    _evidenceFileErrors = [];
                  });
                },
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: Color(0xFFBE123C),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...allErrors.map(
            (err) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Icon(
                      Icons.circle,
                      size: 5,
                      color: Color(0xFFBE123C),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      err,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF881337),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
