import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../models/checklist_item.dart';
import '../models/inspection_order.dart';
import '../providers/inspection_provider.dart';
import 'widgets/digital_inspection_certificate_sheet.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  final InspectionOrder? order;
  final String? orderId;
  const OrderDetailScreen({super.key, this.order, this.orderId});

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  InspectionOrder? _currentOrder;
  bool _isLoadingOrder = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    final state = ref.read(inspectionProvider);
    if (widget.order != null) {
      _currentOrder = widget.order;
    } else if (widget.orderId != null && widget.orderId!.trim().isNotEmpty) {
      final targetId = widget.orderId!.trim();
      final matched = state.orders.where((o) => o.id == targetId).firstOrNull;
      if (matched != null) {
        _currentOrder = matched;
      } else if (state.selectedOrder?.id == targetId) {
        _currentOrder = state.selectedOrder;
      } else {
        _isLoadingOrder = true;
      }
    } else {
      _currentOrder = state.selectedOrder ?? state.orders.firstOrNull;
    }

    Future.microtask(_loadOrderDetail);
  }

  Future<void> _loadOrderDetail() async {
    final targetId = (widget.orderId?.trim().isNotEmpty ?? false)
        ? widget.orderId!.trim()
        : _currentOrder?.id;
    if (targetId == null || targetId.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingOrder = false;
          _loadError = 'Thiếu mã đơn kiểm định.';
        });
      }
      return;
    }

    if (_currentOrder == null && mounted) {
      setState(() {
        _isLoadingOrder = true;
        _loadError = null;
      });
    }

    final fresh = await ref
        .read(inspectionProvider.notifier)
        .fetchOrderDetail(targetId);
    if (!mounted) return;

    if (fresh != null) {
      setState(() {
        _currentOrder = fresh;
        _isLoadingOrder = false;
        _loadError = null;
      });
    } else if (_currentOrder == null) {
      final err = ref.read(inspectionProvider).errorMessage;
      setState(() {
        _isLoadingOrder = false;
        _loadError = err ?? 'Không thể tải thông tin chi tiết đơn kiểm định.';
      });
    }
  }

  String _shortOrderId(String id) {
    final clean = id.trim();
    if (clean.length <= 8) return clean.toUpperCase();
    return clean.substring(0, 8).toUpperCase();
  }

  Future<void> _callPhone(String? phone) async {
    final clean = phone?.trim() ?? '';
    if (clean.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không có số điện thoại để gọi.')),
        );
      }
      return;
    }
    final uri = Uri(scheme: 'tel', path: clean);
    if (!await launchUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể mở trình gọi điện cho $clean')),
        );
      }
    }
  }

  Future<void> _openDirections(InspectionOrder order) async {
    final clean = order.sellerAddress?.trim() ?? '';
    final String query;
    if (clean.isNotEmpty) {
      query = Uri.encodeComponent(clean);
    } else if (order.latitude != 0.0 && order.longitude != 0.0) {
      query = '${order.latitude},${order.longitude}';
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đơn chưa có địa chỉ hoặc tọa độ chỉ đường.'),
          ),
        );
      }
      return;
    }
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể mở ứng dụng Bản đồ.')),
        );
      }
    }
  }

  Future<void> _confirmTask(InspectionOrder order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.task_alt_rounded, color: AppColors.passGreen),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Xác nhận tiếp nhận đơn?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: const Text(
          'Sau khi xác nhận, đơn kiểm định này sẽ được khóa phân công cho bạn thực hiện. Bạn có chắc chắn muốn tiếp nhận?',
          style: TextStyle(fontSize: 13.5, color: AppColors.slate700),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.passGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final updated = await ref
        .read(inspectionProvider.notifier)
        .confirmTask(order.id);
    if (!mounted) return;
    if (updated != null) {
      setState(() => _currentOrder = updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã xác nhận tiếp nhận đơn và khóa phân công!'),
          backgroundColor: AppColors.passGreen,
        ),
      );
    } else {
      final err = ref.read(inspectionProvider).errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? 'Không thể xác nhận tiếp nhận đơn.'),
          backgroundColor: AppColors.failRed,
        ),
      );
    }
  }

  Future<void> _startInspection(InspectionOrder order) async {
    if (order.isAtHome) {
      final appointment = order.appointmentScheduledAt?.toLocal();
      final now = DateTime.now();
      const window = Duration(minutes: 30);
      String? unavailable;
      if (appointment == null) {
        unavailable = 'Đơn chưa có giờ hẹn kiểm định.';
      } else if (now.isBefore(appointment.subtract(window))) {
        unavailable = 'Check-in mở từ 30 phút trước giờ hẹn.';
      } else if (now.isAfter(appointment.add(window))) {
        unavailable = 'Đã quá 30 phút sau giờ hẹn. Trung tâm cần hẹn lại.';
      }
      if (unavailable != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(unavailable)));
        return;
      }

      final enteredCode = await showDialog<String>(
        context: context,
        builder: (_) => const _HomeCheckInDialog(),
      );
      if (enteredCode == null || enteredCode.isEmpty || !mounted) return;

      final updated = await ref
          .read(inspectionProvider.notifier)
          .startInspection(order.id, checkInCode: enteredCode);
      if (!mounted) return;
      if (updated != null) {
        setState(() => _currentOrder = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Check-in tại nhà thành công! Bắt đầu kiểm định.'),
            backgroundColor: AppColors.primary,
          ),
        );
      } else {
        final err = ref.read(inspectionProvider).errorMessage;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err ?? 'Không thể bắt đầu kiểm định tại nhà.'),
            backgroundColor: AppColors.failRed,
          ),
        );
      }
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.play_circle_outline, color: AppColors.secondary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bắt đầu kiểm định tại trạm?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: const Text(
            'Xác nhận thiết bị đã có mặt tại bàn kỹ thuật và chuyển trạng thái đơn sang Đang kiểm định?',
            style: TextStyle(fontSize: 13.5, color: AppColors.slate700),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Bắt đầu'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      final updated = await ref
          .read(inspectionProvider.notifier)
          .startInspection(order.id);
      if (!mounted) return;
      if (updated != null) {
        setState(() => _currentOrder = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Đã bắt đầu kiểm định tại trung tâm!',
            ),
            backgroundColor: AppColors.primary,
          ),
        );
      } else {
        final err = ref.read(inspectionProvider).errorMessage;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(err ?? 'Không thể bắt đầu kiểm định tại trung tâm.'),
            backgroundColor: AppColors.failRed,
          ),
        );
      }
    }
  }

  void _showImageLightbox(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(14),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 220,
                  child: Center(
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white70,
                      size: 48,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                style: IconButton.styleFrom(backgroundColor: Colors.black54),
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openChecklist(InspectionOrder order) async {
    ref.read(inspectionProvider.notifier).selectOrder(order);
    await context.push('/checklist-execution', extra: order);
    if (mounted) {
      await _loadOrderDetail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inspectionState = ref.watch(inspectionProvider);
    final baseOrder = _currentOrder;
    final order = baseOrder == null
        ? null
        : (inspectionState.orders
                  .where((o) => o.id == baseOrder.id)
                  .firstOrNull ??
              (inspectionState.selectedOrder?.id == baseOrder.id
                  ? inspectionState.selectedOrder
                  : null) ??
              baseOrder);

    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chi tiết đơn kiểm định')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _isLoadingOrder
                ? const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text(
                        'Đang tải chi tiết đơn kiểm định...',
                        style: TextStyle(color: AppColors.slate600),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 52,
                        color: AppColors.failRed,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _loadError ?? 'Không tìm thấy đơn kiểm định.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.slate700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _loadOrderDetail,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Thử lại'),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    final currencyFormatter = NumberFormat.currency(
      locale: 'vi_VN',
      symbol: 'đ',
    );
    final dateFormatter = DateFormat('HH:mm - dd/MM/yyyy');

    final hasInspectionSummary =
        (order.tamperSealId?.trim().isNotEmpty ?? false) ||
        order.conditionScore != null ||
        (order.conditionGrade?.trim().isNotEmpty ?? false) ||
        order.evidencePhotoUrls.isNotEmpty ||
        (order.note?.trim().isNotEmpty ?? false);

    return Scaffold(
      appBar: AppBar(
        title: Text('Đơn kiểm định #${_shortOrderId(order.id)}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: _loadOrderDetail,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: AppColors.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          color: AppColors.primaryDark,
                          size: 36,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.statusLabel,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                order.isAtHome
                                    ? 'Gói kiểm định TẠI NHÀ NGƯỜI BÁN'
                                    : 'Gói kiểm định TẠI TRUNG TÂM SECONDLIFE',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (order.inspectionCenterName != null &&
                        order.inspectionCenterName!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.hub_outlined,
                            size: 15,
                            color: AppColors.primaryDark,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Trung tâm: ${order.inspectionCenterName}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (order.isPreListing) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              size: 16,
                              color: Colors.amber.shade900,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'KIỂM ĐỊNH TRƯỚC KHI ĐĂNG • HÀNG GIÁ TRỊ CAO (Khi đạt chuẩn bài đăng sẽ tự động xuất bản lên sàn)',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (order.inspectorConfirmed) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.lock_clock_outlined,
                            size: 15,
                            color: AppColors.passGreen,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              order.inspectorConfirmedAt != null
                                  ? 'Đã xác nhận tiếp nhận đơn lúc ${dateFormatter.format(order.inspectorConfirmedAt!.toLocal())}'
                                  : 'Bạn đã xác nhận tiếp nhận đơn này',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.passGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (order.homeCheckedInAt != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            Icons.how_to_reg_outlined,
                            size: 15,
                            color: AppColors.primaryDark,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Đã check-in tại nhà lúc ${dateFormatter.format(order.homeCheckedInAt!.toLocal())}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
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

            // Product Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Sản phẩm kiểm định',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        GestureDetector(
                          onTap: order.postImageUrls.isNotEmpty &&
                                  order.postImageUrls.first.trim().isNotEmpty
                              ? () => _showImageLightbox(
                                  order.postImageUrls.first,
                                )
                              : null,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child:
                                order.postImageUrls.isNotEmpty &&
                                    order.postImageUrls.first.trim().isNotEmpty
                                ? Image.network(
                                    order.postImageUrls.first,
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 80,
                                      height: 80,
                                      color: AppColors.slate100,
                                      child: const Icon(
                                        Icons.devices,
                                        color: AppColors.slate400,
                                      ),
                                    ),
                                  )
                                : Container(
                                    width: 80,
                                    height: 80,
                                    color: AppColors.slate100,
                                    child: const Icon(
                                      Icons.devices,
                                      color: AppColors.slate400,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.postTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                currencyFormatter.format(order.postPrice),
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (order.postImageUrls.length > 1) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Ảnh sản phẩm tin đăng (${order.postImageUrls.length} ảnh — chạm để phóng to)',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.slate500,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 64,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: order.postImageUrls.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final url = order.postImageUrls[idx];
                            return GestureDetector(
                              onTap: () => _showImageLightbox(url),
                              child: ClipRRect(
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
                                      Icons.broken_image_outlined,
                                      size: 20,
                                      color: AppColors.slate400,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Parties Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.hasBuyer
                          ? 'Thông tin các bên'
                          : 'Thông tin Người bán (Chủ thiết bị)',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const CircleAvatar(
                          radius: 16,
                          backgroundColor: AppColors.slate100,
                          child: Icon(
                            Icons.store,
                            size: 16,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Người bán: ${order.sellerName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (order.sellerAddress?.trim().isNotEmpty ??
                                        false)
                                    ? order.sellerAddress!
                                    : 'Chưa có địa chỉ cụ thể',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.slate600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'SĐT: ${order.sellerPhone ?? "Chưa cập nhật"}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (order.sellerPhone != null &&
                                      order.sellerPhone!.trim().isNotEmpty)
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _callPhone(order.sellerPhone),
                                      icon: const Icon(
                                        Icons.phone_outlined,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Gọi điện',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
                                  if (order.isAtHome &&
                                      ((order.sellerAddress
                                                  ?.trim()
                                                  .isNotEmpty ??
                                              false) ||
                                          (order.latitude != 0.0 &&
                                              order.longitude != 0.0)))
                                    ElevatedButton.icon(
                                      onPressed: () => _openDirections(order),
                                      icon: const Icon(
                                        Icons.directions_outlined,
                                        size: 16,
                                      ),
                                      label: const Text(
                                        'Chỉ đường Maps',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.mapBlue,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (order.hasBuyer) ...[
                      const Divider(height: 24),
                      Row(
                        children: [
                          const CircleAvatar(
                            radius: 16,
                            backgroundColor: AppColors.slate100,
                            child: Icon(
                              Icons.person,
                              size: 16,
                              color: AppColors.slate600,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Người mua: ${order.buyerName}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  'SĐT: ${order.buyerPhone ?? "Chưa cập nhật"}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.slate600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (order.buyerPhone != null &&
                              order.buyerPhone!.trim().isNotEmpty)
                            IconButton(
                              onPressed: () => _callPhone(order.buyerPhone),
                              icon: const Icon(
                                Icons.phone_outlined,
                                color: AppColors.primary,
                                size: 20,
                              ),
                              tooltip: 'Gọi người mua',
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Verified Backend Fee Info (NO fabricated 70% payout formula)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.isAtHome
                          ? 'Chi phí kiểm định & Di chuyển'
                          : 'Chi phí kiểm định tại trạm',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildFinancialRow(
                      'Phí dịch vụ kiểm định:',
                      currencyFormatter.format(order.inspectionFee),
                    ),
                    if (order.isAtHome) ...[
                      const SizedBox(height: 8),
                      _buildFinancialRow(
                        'Quãng đường di chuyển (${order.travelDistanceKm} km):',
                        currencyFormatter.format(order.travelFee),
                        valueColor: AppColors.mapBlue,
                      ),
                    ],
                    if (order.shippingFee > 0) ...[
                      const SizedBox(height: 8),
                      _buildFinancialRow(
                        'Phí vận chuyển:',
                        currencyFormatter.format(order.shippingFee),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Schedule Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time_filled,
                          color: AppColors.amber,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Thời gian lịch hẹn',
                                style: TextStyle(
                                  color: AppColors.slate500,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                order.appointmentScheduledAt != null
                                    ? dateFormatter.format(
                                        order.appointmentScheduledAt!.toLocal(),
                                      )
                                    : 'Chưa xếp lịch',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppColors.slate900,
                                ),
                              ),
                              if (order.appointmentShiftLabel.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  order.appointmentShiftLabel,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              if (order.appointmentStatus != null &&
                                  order.appointmentStatus!
                                      .trim()
                                      .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Trạng thái lịch: ${_appointmentStatusLabel(order.appointmentStatus!)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.slate600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (order.appointmentNote != null &&
                        order.appointmentNote!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Ghi chú lịch hẹn: ${order.appointmentNote}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.slate600,
                        ),
                      ),
                    ],
                    if (order.appointmentRejectionReason != null &&
                        order.appointmentRejectionReason!
                            .trim()
                            .isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.failRedLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Lý do từ chối lịch hẹn: ${order.appointmentRejectionReason}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.failRed,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Inspection Results / Evidence Summary Card when available
            if (hasInspectionSummary) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Thông tin biên bản & Tem niêm phong',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (order.conditionScore != null ||
                          (order.conditionGrade?.trim().isNotEmpty ?? false))
                        _buildFinancialRow(
                          'Đánh giá chất lượng:',
                          '${order.conditionScore != null ? "${order.conditionScore}/100" : "--"}'
                              '${(order.conditionGrade?.trim().isNotEmpty ?? false) ? " (${order.conditionGradeLabel})" : ""}',
                          valueColor: AppColors.primary,
                        ),
                      if (order.tamperSealId != null &&
                          order.tamperSealId!.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _buildFinancialRow(
                          'Mã tem niêm phong:',
                          order.tamperSealId!,
                          valueColor: AppColors.secondary,
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => context.push(
                            '/seal-verification',
                            extra: order.tamperSealId!.trim(),
                          ),
                          icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                          label: const Text('Xem chứng thư tem niêm phong'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ],
                      if (order.parsedPackagingLabel != null) ...[
                        const SizedBox(height: 8),
                        _buildFinancialRow(
                          'Tình trạng bao bì:',
                          order.parsedPackagingLabel!,
                        ),
                      ],
                      if (order.parsedAccessoriesNote != null &&
                          order.parsedAccessoriesNote!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _buildFinancialRow(
                          'Phụ kiện đi kèm:',
                          order.parsedAccessoriesNote!,
                        ),
                      ],
                      if (order.parsedExteriorNote != null &&
                          order.parsedExteriorNote!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _buildFinancialRow(
                          'Ghi chú ngoại quan:',
                          order.parsedExteriorNote!,
                        ),
                      ],
                      if (order.cleanConclusionNote.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        const Text(
                          'Kết luận kỹ thuật viên:',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.slate500,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          order.cleanConclusionNote,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.slate800,
                          ),
                        ),
                      ],
                      if (order.evidencePhotoUrls.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Ảnh minh chứng (${order.evidencePhotoUrls.length}):',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.slate500,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: order.evidencePhotoUrls
                              .map(
                                (url) => GestureDetector(
                                  onTap: () => _showImageLightbox(url),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      url,
                                      width: 68,
                                      height: 68,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => Container(
                                        width: 68,
                                        height: 68,
                                        color: AppColors.slate100,
                                        child: const Icon(
                                          Icons.broken_image_outlined,
                                          color: AppColors.slate400,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),

            if (order.counterScheduledAt != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.amberLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.amber),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.event_repeat_rounded,
                          color: AppColors.secondary,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Trung Tâm Đã Đề Xuất Lịch Hẹn Mới',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: AppColors.slate900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Khung giờ mới: ${dateFormatter.format(order.counterScheduledAt!.toLocal())}${order.counterShift != null ? " (${_shiftLabel(order.counterShift!)})" : ""}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (order.counterNote != null &&
                        order.counterNote!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Ghi chú: "${order.counterNote}"',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.slate600,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Đang chờ Người bán xác nhận khung giờ này trên ứng dụng Người bán.',
                      style: TextStyle(fontSize: 12, color: AppColors.slate600),
                    ),
                  ],
                ),
              ),
            ],

            if (order.isAtHomeCheckInExpired) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.failRedLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.failRed.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.event_busy_outlined,
                      size: 18,
                      color: AppColors.failRed,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Đã quá 30 phút sau giờ hẹn kiểm định tại nhà. Trung tâm kiểm định cần hẹn lại khung giờ mới với Người bán.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.failRed,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (order.isAtHomeCheckInTooEarly) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.amberLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.amber),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 18,
                      color: AppColors.secondary,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Chưa đến giờ tiếp nhận đơn. Cửa sổ check-in tại nhà mở từ 30 phút trước giờ hẹn.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.slate900,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (order.isWaitingHubReceipt) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.local_shipping_outlined,
                      size: 18,
                      color: AppColors.mapBlue,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Kiện hàng đang trên đường vận chuyển đến Trung tâm kiểm định. Nút bắt đầu kiểm định sẽ mở sau khi Trung tâm xác nhận tiếp nhận thiết bị.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E3A8A),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (order.canConfirmTask) ...[
              ElevatedButton.icon(
                onPressed: inspectionState.isSubmitting
                    ? null
                    : () => _confirmTask(order),
                icon: inspectionState.isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.task_alt_rounded),
                label: const Text('XÁC NHẬN TIẾP NHẬN ĐƠN'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.passGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
              const SizedBox(height: 12),
            ],

            if (order.canStartInspection)
              ElevatedButton.icon(
                onPressed: inspectionState.isSubmitting
                    ? null
                    : () => _startInspection(order),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  order.isAtHome
                      ? 'BẮT ĐẦU KIỂM ĐỊNH (CHECK-IN TẠI NHÀ)'
                      : 'BẮT ĐẦU KIỂM ĐỊNH TẠI TRUNG TÂM',
                  textAlign: TextAlign.center,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 12,
                  ),
                ),
              )
            else if (order.isAtHomeCheckInTooEarly)
              ElevatedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.schedule_rounded),
                label: const Text(
                  'Chưa đến giờ check-in',
                  textAlign: TextAlign.center,
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 12,
                  ),
                ),
              )
            else if (order.isAtHomeCheckInExpired)
              ElevatedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.event_busy_outlined),
                label: const Text(
                  'Quá hạn check-in · Chờ trung tâm hẹn lại',
                  textAlign: TextAlign.center,
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 12,
                  ),
                ),
              )
            else if (order.status == 'INSPECTING')
              ElevatedButton.icon(
                onPressed: () => _openChecklist(order),
                icon: const Icon(Icons.fact_check),
                label: const Text(
                  'TIẾP TỤC CHẤM CHECKLIST & CẤP TEM',
                  textAlign: TextAlign.center,
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 12,
                  ),
                ),
              )
            else if (order.isCompleted) ...[
              ElevatedButton.icon(
                onPressed: () {
                  final storedChecklist = ChecklistItem.parseStoredResults(
                    order.checklistResultJson,
                  );
                  DigitalInspectionCertificateSheet.show(
                    context,
                    order: order,
                    checklist: storedChecklist,
                  );
                },
                icon: const Icon(Icons.verified_outlined),
                label: const Text('XEM CHỨNG NHẬN KIỂM ĐỊNH SỐ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.passGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => _openChecklist(order),
                icon: const Icon(Icons.assessment_outlined),
                label: const Text('XEM CHI TIẾT CHECKLIST ĐÃ NỘP'),
              ),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildFinancialRow(
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.slate600, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: valueColor ?? AppColors.slate900,
            ),
          ),
        ),
      ],
    );
  }

  String _shiftLabel(String shift) {
    final trimmed = shift.trim();
    switch (trimmed.toUpperCase()) {
      case 'MORNING':
        return 'Ca sáng 08:00 - 11:59';
      case 'AFTERNOON':
        return 'Ca chiều 13:00 - 16:59';
      case 'EVENING':
        return 'Ca tối 18:00 - 21:00';
      case 'FULL_DAY':
        return 'Cả ngày';
      default:
        return RegExp(r'^[A-Z0-9_]+$').hasMatch(trimmed)
            ? 'Linh hoạt'
            : trimmed;
    }
  }

  String _appointmentStatusLabel(String status) {
    switch (status.trim().toUpperCase()) {
      case 'PENDING':
      case 'PENDING_CENTER_CONFIRMATION':
        return 'Chờ trung tâm xác nhận';
      case 'COUNTERED_BY_CENTER':
        return 'Trung tâm đề xuất lịch mới (Chờ Người bán duyệt)';
      case 'CONFIRMED':
        return 'Đã xác nhận lịch hẹn';
      case 'REJECTED':
        return 'Đã từ chối lịch hẹn';
      case 'CANCELLED':
        return 'Đã hủy lịch hẹn';
      case 'EXPIRED':
        return 'Lịch hẹn đã hết hạn';
      case 'RESCHEDULED':
        return 'Đã dời lịch hẹn';
      default:
        return 'Đang cập nhật';
    }
  }
}

class _HomeCheckInDialog extends StatefulWidget {
  const _HomeCheckInDialog();

  @override
  State<_HomeCheckInDialog> createState() => _HomeCheckInDialogState();
}

class _HomeCheckInDialogState extends State<_HomeCheckInDialog> {
  final TextEditingController _codeCtrl = TextEditingController();

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'Nhập Mã Check-In Tại Nhà',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Yêu cầu người bán cung cấp mã check-in trên ứng dụng Người bán để bắt đầu kiểm định tại nhà:',
            style: TextStyle(fontSize: 13, color: AppColors.slate600),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _codeCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Mã check-in',
              hintText: 'Nhập mã check-in từ người bán...',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (val) => Navigator.pop(context, val.trim()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          onPressed: () => Navigator.pop(context, _codeCtrl.text.trim()),
          child: const Text('Xác nhận', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
