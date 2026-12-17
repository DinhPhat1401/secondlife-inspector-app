import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/error_handler.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../../inspection/providers/inspection_provider.dart';
import '../../inspection/providers/inspector_stats_provider.dart';

class InspectorProfileScreen extends ConsumerWidget {
  const InspectorProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: AppColors.failRed),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Xác nhận đăng xuất',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: const Text(
          'Bạn có chắc chắn muốn kết thúc ca trực và đăng xuất khỏi tài khoản kỹ thuật viên?',
          style: TextStyle(fontSize: 14, color: AppColors.slate700),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.failRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authProvider.notifier).logout();
    if (context.mounted) {
      context.go('/login');
    }
  }

  Future<void> _callHotline(BuildContext context) async {
    final uri = Uri(scheme: 'tel', path: '19008821');
    if (!await launchUrl(uri)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể mở trình gọi điện. Hotline: 1900 8821'),
          ),
        );
      }
    }
  }

  Future<void> _showEditProfileSheet(
    BuildContext context,
    WidgetRef ref,
    AuthState auth,
  ) async {
    final nameCtrl = TextEditingController(text: auth.inspectorName);
    final phoneCtrl = TextEditingController(text: auth.phone ?? '');
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            top: 18,
            left: 20,
            right: 20,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Chỉnh sửa thông tin kỹ thuật viên',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: auth.email,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Email tài khoản',
                      prefixIcon: const Icon(Icons.email_outlined),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'Họ và tên',
                      prefixIcon: const Icon(Icons.person_outline),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (val) => (val == null || val.trim().length < 2)
                        ? 'Họ và tên phải có ít nhất 2 ký tự'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Số điện thoại liên hệ',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (val) {
                      final trimmed = val?.trim() ?? '';
                      if (trimmed.isNotEmpty &&
                          !RegExp(r'^[0-9+\-\s]{9,15}$').hasMatch(trimmed)) {
                        return 'Số điện thoại không hợp lệ';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: saving
                        ? null
                        : () async {
                            if (!formKey.currentState!.validate()) return;
                            setSheetState(() => saving = true);
                            try {
                              await ref
                                  .read(authProvider.notifier)
                                  .updateProfile(
                                    fullName: nameCtrl.text.trim(),
                                    phone: phoneCtrl.text.trim(),
                                  );
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            } catch (e) {
                              setSheetState(() => saving = false);
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      e is AppException
                                          ? e.message
                                          : 'Không thể cập nhật hồ sơ.',
                                    ),
                                    backgroundColor: AppColors.failRed,
                                  ),
                                );
                              }
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: saving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Lưu thay đổi'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    phoneCtrl.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã cập nhật thông tin kỹ thuật viên.')),
      );
    }
  }

  Future<void> _showChangePasswordDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    final changed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.lock_outline_rounded, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Đổi mật khẩu',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: currentCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Mật khẩu hiện tại',
                    ),
                    validator: (val) => (val == null || val.isEmpty)
                        ? 'Vui lòng nhập mật khẩu hiện tại'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: newCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Mật khẩu mới (tối thiểu 8 ký tự)',
                    ),
                    validator: (val) => (val == null || val.length < 8)
                        ? 'Mật khẩu mới cần ít nhất 8 ký tự'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: confirmCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Xác nhận mật khẩu mới',
                    ),
                    validator: (val) => val != newCtrl.text
                        ? 'Mật khẩu xác nhận không khớp'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => saving = true);
                      try {
                        await ref.read(authProvider.notifier).changePassword(
                              currentPassword: currentCtrl.text,
                              newPassword: newCtrl.text,
                              confirmPassword: confirmCtrl.text,
                            );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                e is AppException
                                    ? e.message
                                    : 'Không thể đổi mật khẩu.',
                              ),
                              backgroundColor: AppColors.failRed,
                            ),
                          );
                        }
                      }
                    },
              child: saving
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Cập nhật'),
            ),
          ],
        ),
      ),
    );
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đổi mật khẩu thành công.')),
      );
    }
  }

  void _showStandardsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.9,
        minChildSize: 0.45,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: const [
            Row(
              children: [
                Icon(Icons.menu_book_outlined, color: AppColors.primary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Sổ Tay Quy Chuẩn Kiểm Định (ISO/IEC 17025)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            Divider(height: 22),
            Text(
              '1. Phân hạng ngoại quan & Thang điểm kiểm định',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            SizedBox(height: 6),
            Text(
              '• Hạng S / A+ (Như mới): Như mới, không tì vết, vận hành hoàn hảo.\n'
              '• Hạng A / B (Rất đẹp): Rất đẹp, có thể trầy xước dăm siêu nhẹ, hoạt động ổn định.\n'
              '• Hạng C (Đã qua sử dụng): Đã qua sử dụng, cấn móp hoặc trầy xước nhìn thấy rõ nhưng đạt tiêu chuẩn vận hành.\n'
              '• Quy tắc kết luận: ĐẠT CHUẨN yêu cầu điểm > 75/100 và toàn bộ tiêu chí bắt buộc đều ĐẠT. Điểm ≤ 75/100 hoặc có tiêu chí bắt buộc không đạt phải đánh dấu KHÔNG ĐẠT.',
              style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.slate700),
            ),
            SizedBox(height: 14),
            Text(
              '2. Các hạng mục đo kiểm kỹ thuật chuẩn Trung tâm kiểm định',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            SizedBox(height: 6),
            Text(
              '• MODULE-01: An toàn điện & tiếp địa (kiểm tra rò điện vỏ máy, dây nguồn).\n'
              '• MODULE-02: Máy nén / động cơ & hệ thống làm lạnh / gia nhiệt.\n'
              '• MODULE-03: Cảm biến nhiệt, rơ-le bảo vệ và ổn định công suất.\n'
              '• MODULE-04: Bo mạch IC / Inverter, phím bấm và màn hình hiển thị.\n'
              '• MODULE-05: Đánh giá bao bì, phụ kiện, ngoại quan và niêm phong an toàn.',
              style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.slate700),
            ),
            SizedBox(height: 14),
            Text(
              '3. Quy trình Check-in, Bằng chứng & Tem niêm phong',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            SizedBox(height: 6),
            Text(
              '• Đơn tại nhà: Cửa sổ check-in mở trong vòng ±30 phút quanh giờ hẹn; bắt buộc nhập mã check-in từ Người bán. Hỗ trợ sinh/quét mã tem niêm phong QR (SHA-256) và đính kèm video.\n'
              '• Đơn tại Trung tâm: Chỉ bắt đầu kiểm định sau khi Trung tâm kiểm định tiếp nhận kiện hàng; quản lý vận đơn và niêm phong giao khách do Trung tâm điều phối.\n'
              '• Ảnh bằng chứng: Tối thiểu 1 ảnh và tối đa 10 ảnh (JPG/PNG/WebP, < 5MB/ảnh).\n'
              '• Bắt buộc xác nhận ký biên bản trước khi nộp. Sau khi nộp, biên bản được khóa bất biến để phục vụ giải ngân.',
              style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.slate700),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final statsState = ref.watch(inspectorStatsProvider);
    final inspectionState = ref.watch(inspectionProvider);
    final stats = statsState.stats;

    final orders = inspectionState.orders;
    final completedOrders = orders.where((o) => o.isCompleted).toList();
    final passedCount = completedOrders
        .where((o) => o.status == 'PASSED' || o.status == 'COMPLETED')
        .length;
    final activeCount = orders
        .where(
          (o) =>
              !o.isCompleted &&
              o.status != 'CANCELLED' &&
              o.status != 'PAYMENT_EXPIRED',
        )
        .length;
    final liveCompletedJobs = stats != null && stats.completedJobs > 0
        ? stats.completedJobs
        : (completedOrders.isNotEmpty
              ? completedOrders.length
              : auth.completedJobs);
    final passRateText = completedOrders.isNotEmpty
        ? '${((passedCount / completedOrders.length) * 100).round()}%'
        : '--';

    final defaultBadge = auth.inspectorId.isNotEmpty
        ? 'INS-${auth.inspectorId.substring(0, auth.inspectorId.length > 8 ? 8 : auth.inspectorId.length).toUpperCase()}'
        : 'Kỹ thuật viên';

    final badgeCode = stats?.badgeCode.isNotEmpty == true
        ? stats!.badgeCode
        : (auth.badgeCode ?? defaultBadge);

    final certTitle =
        auth.certificationTitle ?? stats?.skillLevel ?? auth.badgeTitle;

    final stationHub = auth.stationHubName ?? 'Trung Tâm Kiểm Định SecondLife';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Hồ sơ kỹ thuật viên'),
        actions: [

          IconButton(
            icon: const Icon(Icons.logout, color: AppColors.failRed),
            tooltip: 'Đăng xuất',
            onPressed: () => _confirmLogout(context, ref),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            ref.read(authProvider.notifier).fetchProfile(),
            ref.read(inspectionProvider.notifier).fetchOrders(),
          ]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Professional Inspector ID Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primaryDark, AppColors.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.amber, width: 2.5),
                          ),
                          child: CircleAvatar(
                            radius: 32,
                            backgroundColor: Colors.white,
                            child: auth.avatarUrl != null &&
                                    auth.avatarUrl!.trim().isNotEmpty
                                ? ClipOval(
                                    child: CachedNetworkImage(
                                      imageUrl: auth.avatarUrl!.trim(),
                                      width: 64,
                                      height: 64,
                                      fit: BoxFit.cover,
                                      errorWidget: (_, _, _) => const Icon(
                                        Icons.engineering,
                                        size: 36,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  )
                                : const Icon(
                                    Icons.engineering,
                                    size: 36,
                                    color: AppColors.primary,
                                  ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      auth.inspectorName.isNotEmpty
                                          ? auth.inspectorName
                                          : 'Kỹ Thuật Viên',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 18,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.verified,
                                    color: Colors.amber,
                                    size: 20,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                auth.email.isNotEmpty
                                    ? auth.email
                                    : 'inspector@secondlife.com',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.3,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: Colors.amber.withValues(
                                            alpha: 0.6,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.badge_outlined,
                                            size: 12,
                                            color: Colors.amber,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              badgeCode,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.amber,
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 30, color: Colors.white24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Expanded(
                          child: _buildProfileStat(
                            'Đơn Đã Xử Lý',
                            '$liveCompletedJobs',
                          ),
                        ),
                        Container(height: 32, width: 1, color: Colors.white24),
                        Expanded(
                          child: _buildProfileStat(
                            'Tỷ Lệ Đạt',
                            passRateText,
                          ),
                        ),
                        Container(height: 32, width: 1, color: Colors.white24),
                        Expanded(
                          child: _buildProfileStat(
                            'Đang Xử Lý',
                            '$activeCount',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Station & Certification Information Card
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: AppColors.cardBorder),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.hub_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text(
                        'Trạm kỹ thuật điều phối',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        stationHub,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.slate700,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.verified_outlined,
                        color: Colors.amber,
                      ),
                      title: const Text(
                        'Chứng chỉ chuyên môn',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        certTitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.slate700,
                        ),
                      ),
                    ),
                    if (auth.phone != null && auth.phone!.isNotEmpty) ...[
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.phone_iphone_outlined,
                          color: AppColors.primary,
                        ),
                        title: const Text(
                          'Số điện thoại kỹ thuật viên',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          auth.phone!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.slate700,
                          ),
                        ),
                      ),
                    ],
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.edit_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text(
                        'Chỉnh sửa hồ sơ cá nhân',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Cập nhật họ tên và số điện thoại liên hệ kỹ thuật viên',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () => _showEditProfileSheet(context, ref, auth),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.lock_outline_rounded,
                        color: AppColors.primary,
                      ),
                      title: const Text(
                        'Đổi mật khẩu',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Cập nhật mật khẩu đăng nhập tài khoản kỹ thuật viên',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () => _showChangePasswordDialog(context, ref),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.menu_book_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text(
                        'Sổ tay quy chuẩn kiểm định',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Quy trình kiểm tra & chuẩn dán tem niêm phong số',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () => _showStandardsSheet(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.gavel_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text(
                        'Điều khoản sử dụng & Quy chế hoạt động',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Thông tin pháp lý và quy định vận hành nền tảng SecondLife',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                      onTap: () => context.push('/terms-of-service'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.support_agent_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text(
                        'Tổng đài hỗ trợ điều phối trạm 24/7',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Hotline điều phối: 1900 8821',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(
                        Icons.call,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      onTap: () => _callHotline(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // End shift / Logout
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context, ref),
                  icon: const Icon(Icons.exit_to_app, color: AppColors.failRed),
                  label: const Text(
                    'KẾT THÚC CA TRỰC (ĐĂNG XUẤT)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.failRed,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.failRed),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileStat(String label, String value, {Widget? icon}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              if (icon != null) ...[const SizedBox(width: 4), icon],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
