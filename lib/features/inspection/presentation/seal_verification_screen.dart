import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/inspection_provider.dart';

class SealVerificationScreen extends ConsumerStatefulWidget {
  final String? tamperSealId;
  const SealVerificationScreen({super.key, this.tamperSealId});

  @override
  ConsumerState<SealVerificationScreen> createState() =>
      _SealVerificationScreenState();
}

class _SealVerificationScreenState
    extends ConsumerState<SealVerificationScreen> {
  late String _sealId;

  @override
  void initState() {
    super.initState();
    _sealId = widget.tamperSealId ?? '';
    if (_sealId.isNotEmpty) {
      Future.microtask(() {
        ref.read(inspectionProvider.notifier).verifySeal(_sealId);
      });
    }
  }

  void _showRecordScanModal() {
    String selectedStage = 'CARRIER_HANDOVER';
    String selectedCondition = 'INTACT';
    final locationController = TextEditingController();
    final noteController = TextEditingController();
    double? detectedLat;
    double? detectedLng;
    bool modalActive = true;

    // Tự động lấy tọa độ GPS
    Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 3),
          ),
        )
        .then((pos) {
          if (!modalActive) return;
          detectedLat = pos.latitude;
          detectedLng = pos.longitude;
          if (locationController.text.trim().isEmpty) {
            locationController.text =
                'Tọa độ GPS: ${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}';
          }
        })
        .catchError((_) {});

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.add_task, color: AppColors.primary),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ghi Nhận Lần Quét Tem Mới',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppColors.slate900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: selectedStage,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Giai đoạn quét tem',
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'INITIAL_SEAL',
                    child: Text(
                      'Kỹ thuật viên dán tem niêm phong ban đầu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'SELLER_TO_CENTER',
                    child: Text(
                      'Chuyển hàng từ Người bán đến Trung tâm kiểm định',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'CENTER_RECEIVE',
                    child: Text(
                      'Tiếp nhận kiện hàng tại Trung tâm',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'CARRIER_HANDOVER',
                    child: Text(
                      'Bàn giao tài xế vận chuyển',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'DELIVERED_BUYER',
                    child: Text(
                      'Đã giao tận tay người mua',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'RETURN_TO_SELLER',
                    child: Text(
                      'Hoàn trả kiện hàng về Người bán',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: (val) => setModalState(() => selectedStage = val!),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedCondition,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Tình trạng tem vật lý',
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'INTACT',
                    child: Text(
                      'Còn nguyên vẹn (Đạt)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'TAMPERED',
                    child: Text(
                      'Bị rách / Bong tróc (Cảnh báo)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                onChanged: (val) =>
                    setModalState(() => selectedCondition = val!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: locationController,
                decoration: const InputDecoration(
                  labelText: 'Địa điểm quét (GPS / Địa chỉ)',
                  suffixIcon: Icon(
                    Icons.my_location,
                    size: 20,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú kiểm tra',
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () async {
                  if (selectedCondition == 'TAMPERED') {
                    final confirmed = await showDialog<bool>(
                      context: ctx,
                      builder: (dCtx) => AlertDialog(
                        scrollable: true,
                        title: const Text('Xác nhận cảnh báo rách tem?'),
                        content: const Text(
                          'Ghi nhận trạng thái rách/bong tróc tem sẽ gửi cảnh báo trực tiếp tới người mua và lưu vào lịch sử niêm phong không thể hoàn tác.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: const Text('HỦY'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.failRed,
                            ),
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('XÁC NHẬN'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true) return;
                  }
                  final trimmedLocation = locationController.text.trim();
                  final trimmedNote = noteController.text.trim();
                  if (ctx.mounted) Navigator.pop(ctx);
                  final ok = await ref
                      .read(inspectionProvider.notifier)
                      .recordSealScan(
                        tamperSealId: _sealId,
                        scanStage: selectedStage,
                        sealCondition: selectedCondition,
                        locationText:
                            trimmedLocation.isEmpty ? null : trimmedLocation,
                        latitude: detectedLat,
                        longitude: detectedLng,
                        note: trimmedNote.isEmpty ? null : trimmedNote,
                      );
                  if (!mounted) return;
                  if (ok) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Đã ghi nhận mốc quét tem kèm tọa độ GPS thành công!',
                        ),
                        backgroundColor: AppColors.passGreen,
                      ),
                    );
                  } else {
                    final err = ref.read(inspectionProvider).errorMessage ??
                        'Không thể ghi nhận mốc quét tem lúc này.';
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(err),
                        backgroundColor: AppColors.failRed,
                      ),
                    );
                  }
                },
                child: const Text('LƯU VẾT QUÉT TEM'),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      modalActive = false;
      locationController.dispose();
      noteController.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inspectionProvider);
    final cert = state.verifiedSeal;
    final dateFormatter = DateFormat('HH:mm - dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chứng Thư Tem Niêm Phong'),
        actions: [
          if (_sealId.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Tải lại',
              onPressed: () =>
                  ref.read(inspectionProvider.notifier).verifySeal(_sealId),
            ),
        ],
      ),
      body: state.isLoading
          ? const Center(child: CircularProgressIndicator())
          : cert == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 48,
                      color: AppColors.slate400,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      state.errorMessage ??
                          'Không tìm thấy thông tin tem niêm phong',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.slate700),
                    ),
                    if (_sealId.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => ref
                            .read(inspectionProvider.notifier)
                            .verifySeal(_sealId),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Thử lại'),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: (cert.isIntact && cert.isOfficialSecondLifeSeal)
                            ? [const Color(0xFF065F46), const Color(0xFF0F766E)]
                            : [
                                const Color(0xFF991B1B),
                                const Color(0xFFDC2626),
                              ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color:
                              ((cert.isIntact && cert.isOfficialSecondLifeSeal)
                                      ? AppColors.passGreen
                                      : AppColors.failRed)
                                  .withValues(alpha: 0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  cert.isOfficialSecondLifeSeal
                                      ? Icons.security
                                      : Icons.warning_amber_rounded,
                                  color: Colors.amber,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    cert.isOfficialSecondLifeSeal
                                        ? 'TEM NIÊM PHONG CHÍNH THỨC SECONDLIFE'
                                        : 'TEM CHƯA XÁC THỰC CHÍNH THỨC',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                cert.isIntact
                                    ? 'NGUYÊN VẸN'
                                    : 'CÓ DẤU HIỆU CẠY',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (cert.productImageUrl != null &&
                            cert.productImageUrl!.isNotEmpty) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: CachedNetworkImage(
                              imageUrl: cert.productImageUrl!,
                              width: 80,
                              height: 80,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => Container(
                                width: 80,
                                height: 80,
                                color: Colors.white24,
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (_, _, _) => const Icon(
                                Icons.devices,
                                color: Colors.white70,
                                size: 40,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            cert.tamperSealId,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          cert.productTitle,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            Expanded(
                              child: _buildBadgeColumn(
                                'Điểm Đánh Giá',
                                '${cert.conditionScore}/100',
                              ),
                            ),
                            Container(
                              height: 28,
                              width: 1,
                              color: Colors.white30,
                            ),
                            Expanded(
                              child: _buildBadgeColumn(
                                'Phân Hạng',
                                cert.conditionGradeLabel,
                              ),
                            ),
                            Container(
                              height: 28,
                              width: 1,
                              color: Colors.white30,
                            ),
                            Expanded(
                              child: _buildBadgeColumn(
                                'Kết Quả',
                                cert.inspectionStatusLabel,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Thông tin Kỹ thuật viên & Trạm kiểm định',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.engineering_outlined,
                                size: 20,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    text: 'Kỹ thuật viên chịu trách nhiệm: ',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.slate600,
                                    ),
                                    children: [
                                      TextSpan(
                                        text:
                                            cert.inspectorName != null &&
                                                cert.inspectorName!.isNotEmpty
                                            ? cert.inspectorName!
                                            : 'Chưa cập nhật kỹ thuật viên',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.slate900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.corporate_fare,
                                size: 20,
                                color: AppColors.slate600,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    text: 'Đơn vị cấp: ',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.slate600,
                                    ),
                                    children: [
                                      TextSpan(
                                        text:
                                            cert.inspectionCenterName != null &&
                                                cert.inspectionCenterName!
                                                    .isNotEmpty
                                            ? cert.inspectionCenterName!
                                            : 'Trung tâm Kỹ thuật SecondLife',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.slate900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (cert.inspectedAt != null) ...[
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.access_time,
                                  size: 20,
                                  color: AppColors.amber,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      text: 'Thời điểm kiểm định: ',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppColors.slate600,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: dateFormatter.format(
                                            cert.inspectedAt!.toLocal(),
                                          ),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.slate900,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Lịch Sử Quét & Lưu Vết',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.slate900,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _showRecordScanModal,
                        icon: const Icon(Icons.add_circle_outline, size: 16),
                        label: const Text('Ghi nhận quét'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  if (cert.scanHistory.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Chưa có lịch sử quét tem bổ sung.',
                          style: TextStyle(
                            color: AppColors.slate500,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    )
                  else
                    ...cert.scanHistory.map((log) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    log.isIntact
                                        ? Icons.check_circle
                                        : Icons.warning,
                                    size: 18,
                                    color: log.isIntact
                                        ? AppColors.passGreen
                                        : AppColors.failRed,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      log.scanStageLabel,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    dateFormatter.format(
                                      log.scannedAt.toLocal(),
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.slate500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (log.locationText != null)
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.place_outlined,
                                      size: 14,
                                      color: AppColors.slate400,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        log.locationText!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.slate600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              if (log.hasCoordinates) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.gps_fixed,
                                      size: 12,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        'GPS: ${log.latitude!.toStringAsFixed(5)}, ${log.longitude!.toStringAsFixed(5)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.primaryDark,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (log.note != null && log.note!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Ghi chú: ${log.note}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                    color: AppColors.slate700,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),

                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _showRecordScanModal,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('GHI NHẬN LẦN QUÉT MỚI'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
    );
  }

  Widget _buildBadgeColumn(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
