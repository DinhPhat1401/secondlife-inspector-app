import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../models/inspection_order.dart';
import '../providers/inspection_provider.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  final InspectionOrder? order;
  final String? orderId;
  const OrderDetailScreen({super.key, this.order, this.orderId});

  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen> {
  late InspectionOrder _currentOrder;

  @override
  void initState() {
    super.initState();
    final orders = ref.read(inspectionProvider).orders;
    if (widget.order != null) {
      _currentOrder = widget.order!;
    } else if (widget.orderId != null) {
      _currentOrder =
          orders.where((o) => o.id == widget.orderId).firstOrNull ??
          ref.read(inspectionProvider).selectedOrder ??
          orders.first;
    } else {
      _currentOrder =
          ref.read(inspectionProvider).selectedOrder ?? orders.first;
    }

    Future.microtask(() async {
      final fresh = await ref
          .read(inspectionProvider.notifier)
          .fetchOrderDetail(_currentOrder.id);
      if (fresh != null && mounted) {
        setState(() => _currentOrder = fresh);
      }
    });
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

  Future<void> _openDirections(String? address) async {
    final clean = address?.trim() ?? '';
    final String query;
    if (clean.isNotEmpty) {
      query = Uri.encodeComponent(clean);
    } else if (_currentOrder.latitude != 0.0 && _currentOrder.longitude != 0.0) {
      query = '${_currentOrder.latitude},${_currentOrder.longitude}';
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đơn chưa có địa chỉ hoặc tọa độ chỉ đường.')),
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

  Future<void> _confirmTask() async {
    final updated = await ref
        .read(inspectionProvider.notifier)
        .confirmTask(_currentOrder.id);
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

  void _startInspection() async {
    if (_currentOrder.isAtHome) {
      final appointment = _currentOrder.appointmentScheduledAt;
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(unavailable)));
        return;
      }
      final codeCtrl = TextEditingController();
      final enteredCode = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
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
                controller: codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Mã check-in',
                  hintText: 'Nhập mã check-in từ người bán...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
              onPressed: () => Navigator.pop(ctx, codeCtrl.text.trim()),
              child: const Text(
                'Xác nhận',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      );

      if (enteredCode == null || enteredCode.isEmpty) return;

      final updated = await ref
          .read(inspectionProvider.notifier)
          .startInspection(_currentOrder.id, checkInCode: enteredCode);
      if (!mounted) return;
      if (updated != null) {
        setState(() {
          _currentOrder = updated;
        });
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
      final updated = await ref
          .read(inspectionProvider.notifier)
          .startInspection(_currentOrder.id);
      if (!mounted) return;
      if (updated != null) {
        setState(() {
          _currentOrder = updated;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Đã bắt đầu kiểm định tại trung tâm! Trạng thái: INSPECTING',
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

  @override
  Widget build(BuildContext context) {
    final inspectionState = ref.watch(inspectionProvider);
    final currencyFormatter = NumberFormat.currency(
      locale: 'vi_VN',
      symbol: 'đ',
    );
    final dateFormatter = DateFormat('HH:mm - dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Đơn kiểm định #${_currentOrder.id.length > 8 ? _currentOrder.id.substring(0, 8).toUpperCase() : _currentOrder.id}',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: () async {
              final fresh = await ref
                  .read(inspectionProvider.notifier)
                  .fetchOrderDetail(_currentOrder.id);
              if (fresh != null && mounted) {
                setState(() => _currentOrder = fresh);
              }
            },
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
                                _currentOrder.statusLabel,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _currentOrder.isAtHome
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
                    if (_currentOrder.isPreListing) ...[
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
                    if (_currentOrder.inspectorConfirmed) ...[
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
                              _currentOrder.inspectorConfirmedAt != null
                                  ? 'Đã xác nhận tiếp nhận đơn lúc ${dateFormatter.format(_currentOrder.inspectorConfirmedAt!)}'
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
                  ],
                ),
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
                      'Sản phẩm kiểm định',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child:
                              _currentOrder.postImageUrls.isNotEmpty &&
                                  _currentOrder.postImageUrls.first
                                      .trim()
                                      .isNotEmpty
                              ? Image.network(
                                  _currentOrder.postImageUrls.first,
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
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _currentOrder.postTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                currencyFormatter.format(
                                  _currentOrder.postPrice,
                                ),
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
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _currentOrder.hasBuyer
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
                                'Người bán: ${_currentOrder.sellerName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                (_currentOrder.sellerAddress?.trim().isNotEmpty ??
                                        false)
                                    ? _currentOrder.sellerAddress!
                                    : 'Chưa có địa chỉ cụ thể',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.slate600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'SĐT: ${_currentOrder.sellerPhone ?? "N/A"}',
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
                                  if (_currentOrder.sellerPhone != null &&
                                      _currentOrder.sellerPhone!
                                          .trim()
                                          .isNotEmpty)
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          _callPhone(_currentOrder.sellerPhone),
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
                                  if ((_currentOrder.sellerAddress
                                              ?.trim()
                                              .isNotEmpty ??
                                          false) ||
                                      (_currentOrder.latitude != 0.0 &&
                                          _currentOrder.longitude != 0.0))
                                    ElevatedButton.icon(
                                      onPressed: () => _openDirections(
                                        _currentOrder.sellerAddress,
                                      ),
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
                    if (_currentOrder.hasBuyer) ...[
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
                                  'Người mua: ${_currentOrder.buyerName}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  'SĐT: ${_currentOrder.buyerPhone ?? "N/A"}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.slate600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_currentOrder.buyerPhone != null &&
                              _currentOrder.buyerPhone!.trim().isNotEmpty)
                            IconButton(
                              onPressed: () =>
                                  _callPhone(_currentOrder.buyerPhone),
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

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Phí kiểm định & Phụ cấp di chuyển',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Phí dịch vụ kỹ thuật:',
                          style: TextStyle(
                            color: AppColors.slate600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          currencyFormatter.format(_currentOrder.inspectionFee),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Quãng đường di chuyển (${_currentOrder.travelDistanceKm} km):',
                          style: const TextStyle(
                            color: AppColors.slate600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          currencyFormatter.format(_currentOrder.travelFee),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.mapBlue,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Phụ cấp KTV nhận được:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppColors.slate900,
                          ),
                        ),
                        Text(
                          currencyFormatter.format(
                            _currentOrder.inspectionFee * 0.7 +
                                _currentOrder.travelFee,
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: AppColors.passGreen,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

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
                                _currentOrder.appointmentScheduledAt != null
                                    ? dateFormatter.format(
                                        _currentOrder.appointmentScheduledAt!,
                                      )
                                    : 'Chưa xếp lịch',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: AppColors.slate900,
                                ),
                              ),
                              if (_currentOrder
                                  .appointmentShiftLabel
                                  .isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  _currentOrder.appointmentShiftLabel,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              if (_currentOrder.appointmentStatus != null &&
                                  _currentOrder.appointmentStatus!
                                      .trim()
                                      .isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Trạng thái lịch: ${_appointmentStatusLabel(_currentOrder.appointmentStatus!)}',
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
                    if (_currentOrder.appointmentNote != null &&
                        _currentOrder.appointmentNote!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Ghi chú lịch hẹn: ${_currentOrder.appointmentNote}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.slate600,
                        ),
                      ),
                    ],
                    if (_currentOrder.appointmentRejectionReason != null &&
                        _currentOrder.appointmentRejectionReason!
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
                          'Lý do từ chối lịch hẹn: ${_currentOrder.appointmentRejectionReason}',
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
            const SizedBox(height: 20),

            if (_currentOrder.counterScheduledAt != null) ...[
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
                      'Khung giờ mới: ${dateFormatter.format(_currentOrder.counterScheduledAt!)}${_currentOrder.counterShift != null ? " (${_shiftLabel(_currentOrder.counterShift!)})" : ""}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.slate800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_currentOrder.counterNote != null &&
                        _currentOrder.counterNote!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Ghi chú: "${_currentOrder.counterNote}"',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.slate600,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Đang chờ Người bán xác nhận khung giờ này trên Seller App.',
                      style: TextStyle(fontSize: 12, color: AppColors.slate600),
                    ),
                  ],
                ),
              ),
            ],

            if (_currentOrder.canConfirmTask) ...[
              ElevatedButton.icon(
                onPressed: inspectionState.isSubmitting ? null : _confirmTask,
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

            if (_currentOrder.canStartInspection)
              ElevatedButton.icon(
                onPressed: inspectionState.isSubmitting
                    ? null
                    : _startInspection,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  _currentOrder.isAtHome
                      ? 'BẮT ĐẦU KIỂM ĐỊNH (CHECK-IN TẠI NHÀ)'
                      : 'BẮT ĐẦU KIỂM ĐỊNH TẠI TRUNG TÂM',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              )
            else if (_currentOrder.status == 'INSPECTING')
              ElevatedButton.icon(
                onPressed: () {
                  ref
                      .read(inspectionProvider.notifier)
                      .selectOrder(_currentOrder);
                  context.push('/checklist-execution', extra: _currentOrder);
                },
                icon: const Icon(Icons.fact_check),
                label: const Text('TIẾP TỤC CHẤM CHECKLIST & CẤP TEM'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              )
            else
              OutlinedButton.icon(
                onPressed: () {
                  ref
                      .read(inspectionProvider.notifier)
                      .selectOrder(_currentOrder);
                  context.push('/checklist-execution', extra: _currentOrder);
                },
                icon: const Icon(Icons.assessment_outlined),
                label: const Text('XEM BIÊN BẢN KIỂM ĐỊNH'),
              ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  String _shiftLabel(String shift) {
    switch (shift.toUpperCase()) {
      case 'MORNING':
        return 'Ca sáng 08:30 - 12:00';
      case 'AFTERNOON':
        return 'Ca chiều 13:30 - 17:30';
      default:
        return shift;
    }
  }

  String _appointmentStatusLabel(String status) {
    switch (status.toUpperCase()) {
      case 'PENDING':
      case 'PENDING_CENTER_CONFIRMATION':
        return 'Chờ trung tâm xác nhận';
      case 'COUNTERED_BY_CENTER':
        return 'Trung tâm đề xuất lịch mới (Chờ Seller duyệt)';
      case 'CONFIRMED':
        return 'Đã xác nhận lịch hẹn';
      case 'REJECTED':
        return 'Đã từ chối lịch hẹn';
      default:
        return status;
    }
  }
}
