import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/realtime_inbox.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/inspection_order.dart';
import '../providers/inspection_provider.dart';
import '../providers/inspector_stats_provider.dart';

class OrdersListScreen extends ConsumerStatefulWidget {
  const OrdersListScreen({super.key});

  @override
  ConsumerState<OrdersListScreen> createState() => _OrdersListScreenState();
}

class _OrdersListScreenState extends ConsumerState<OrdersListScreen> {
  final currencyFormatter = NumberFormat.currency(locale: 'vi_VN', symbol: '₫');
  final dateFormatter = DateFormat('HH:mm - dd/MM/yyyy');
  final TextEditingController _searchController = TextEditingController();
  bool _isStatsExpanded = true;
  int _unreadNotifications = 0;
  int _unreadChats = 0;
  StreamSubscription<void>? _notifSub;
  StreamSubscription<void>? _chatSub;

  @override
  void initState() {
    super.initState();
    _notifSub = inboxChanges.stream.listen((_) => _refreshBadgeCounts());
    _chatSub = chatChanges.stream.listen((_) => _refreshBadgeCounts());
    Future.microtask(_refreshBadgeCounts);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _notifSub?.cancel();
    _chatSub?.cancel();
    super.dispose();
  }

  Future<void> _refreshBadgeCounts() async {
    if (!mounted) return;
    if (!ref.read(authProvider).isAuthenticated) return;
    final api = ApiClient();
    int unreadNotifs = _unreadNotifications;
    int unreadChatCount = _unreadChats;
    try {
      final res = await api.dio.get(ApiEndpoints.notifications);
      final raw = res.data;
      final list = raw is List
          ? raw
          : (raw is Map<String, dynamic>
                ? (raw['data'] ?? raw['items'] ?? raw['content'])
                : null);
      if (list is List) {
        unreadNotifs = list
            .whereType<Map>()
            .where((m) => m['read'] != true && m['isRead'] != true)
            .length;
      }
    } catch (_) {}

    try {
      final res = await api.dio.get(ApiEndpoints.chats);
      final raw = res.data;
      final list = raw is List
          ? raw
          : (raw is Map<String, dynamic>
                ? (raw['data'] ?? raw['items'] ?? raw['content'])
                : null);
      if (list is List) {
        unreadChatCount = list.whereType<Map>().fold<int>(
          0,
          (sum, m) =>
              sum +
              ((m['unreadCount'] as num?)?.toInt() ??
                  (m['unread'] as num?)?.toInt() ??
                  0),
        );
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        _unreadNotifications = unreadNotifs;
        _unreadChats = unreadChatCount;
      });
    }
  }

  Widget _buildIconWithBadge({
    required IconData icon,
    required double size,
    required int count,
  }) {
    if (count <= 0) return Icon(icon, size: size);
    return Badge(
      label: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold),
      ),
      backgroundColor: AppColors.failRed,
      textColor: Colors.white,
      child: Icon(icon, size: size),
    );
  }

  String _shortOrderId(String id) {
    final clean = id.trim();
    if (clean.length <= 8) return clean.toUpperCase();
    return clean.substring(0, 8).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final inspectionState = ref.watch(inspectionProvider);
    final statsState = ref.watch(inspectorStatsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.search_rounded),
        label: const Text(
          'Tra cứu nhanh mã đơn / tem',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
        ),
        onPressed: () => _showQuickLookupDialog(context),
      ),
      appBar: AppBar(
        titleSpacing: 16,
        elevation: 0.5,
        backgroundColor: Colors.white,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo.png',
                height: 36,
                width: 36,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    const CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primaryContainer,
                      child: Icon(
                        Icons.engineering,
                        color: AppColors.primaryDark,
                        size: 20,
                      ),
                    ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          auth.inspectorName.isNotEmpty
                              ? auth.inspectorName
                              : 'Kỹ Thuật Viên',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppColors.slate900,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Trực Ca',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    auth.stationHubName ?? 'Trung tâm kiểm định',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.slate500,
                      fontWeight: FontWeight.normal,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: _buildIconWithBadge(
              icon: Icons.chat_bubble_outline_rounded,
              size: 23,
              count: _unreadChats,
            ),
            tooltip: 'Tin nhắn điều phối',
            onPressed: () async {
              await context.push('/chats');
              if (mounted) _refreshBadgeCounts();
            },
          ),
          IconButton(
            icon: _buildIconWithBadge(
              icon: Icons.notifications_none_rounded,
              size: 26,
              count: _unreadNotifications,
            ),
            tooltip: 'Thông báo nhiệm vụ',
            onPressed: () async {
              await context.push('/notifications');
              if (mounted) _refreshBadgeCounts();
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ResponsiveContent(
        maxWidth: 1440,
        mobilePadding: 0,
        widePadding: 0,
        child: RefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              ref.read(inspectionProvider.notifier).fetchOrders(),
              ref.read(inspectorStatsProvider.notifier).refreshAll(),
            ]);
          },
          child: CustomScrollView(
            slivers: [
              // Dashboard KPI Summary Section (derived from real assigned orders)
              SliverToBoxAdapter(
                child: _buildDashboardSection(
                  auth,
                  statsState.stats?.badgeCode,
                  statsState.stats?.skillLevel,
                  inspectionState.orders,
                ),
              ),

              // Search Box and Filter Chips
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Danh Sách Nhiệm Vụ',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.slate900,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${inspectionState.filteredOrders.length} đơn',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.slate500,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _searchController,
                        onChanged: (val) {
                          setState(() {});
                          ref
                              .read(inspectionProvider.notifier)
                              .setSearchQuery(val);
                        },
                        decoration: InputDecoration(
                          hintText:
                              'Tìm thiết bị, người bán/mua, SĐT, mã đơn, tem...',
                          prefixIcon: const Icon(
                            Icons.search,
                            size: 20,
                            color: AppColors.slate400,
                          ),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.clear,
                                    size: 18,
                                    color: AppColors.slate400,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                    ref
                                        .read(inspectionProvider.notifier)
                                        .setSearchQuery('');
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          fillColor: AppColors.slate50,
                          filled: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: AppColors.cardBorder,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildStatusFilterChip(
                              ref,
                              'ALL',
                              'Tất cả (${inspectionState.orders.length})',
                              inspectionState.activeFilter,
                            ),
                            const SizedBox(width: 8),
                            _buildStatusFilterChip(
                              ref,
                              'SCHEDULED',
                              'Cần đi kiểm định',
                              inspectionState.activeFilter,
                            ),
                            const SizedBox(width: 8),
                            _buildStatusFilterChip(
                              ref,
                              'INSPECTING',
                              'Đang thực hiện',
                              inspectionState.activeFilter,
                            ),
                            const SizedBox(width: 8),
                            _buildStatusFilterChip(
                              ref,
                              'COMPLETED',
                              'Đã hoàn tất',
                              inspectionState.activeFilter,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildOrderTypeChip(
                              ref,
                              'ALL',
                              'Tất cả loại',
                              inspectionState.orderTypeFilter,
                            ),
                            const SizedBox(width: 8),
                            _buildOrderTypeChip(
                              ref,
                              'AT_HOME',
                              'Tại nhà',
                              inspectionState.orderTypeFilter,
                            ),
                            const SizedBox(width: 8),
                            _buildOrderTypeChip(
                              ref,
                              'AT_CENTER',
                              'Tại trạm',
                              inspectionState.orderTypeFilter,
                            ),
                            const SizedBox(width: 8),
                            _buildOrderTypeChip(
                              ref,
                              'PRE_LISTING',
                              'Trước đăng bán',
                              inspectionState.orderTypeFilter,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (inspectionState.errorMessage != null &&
                  inspectionState.orders.isNotEmpty)
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.failRedLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.failRed.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.failRed,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            inspectionState.errorMessage!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.failRed,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => ref
                              .read(inspectionProvider.notifier)
                              .fetchOrders(),
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 8)),

              // Loading / Error / Empty / Orders List
              if (inspectionState.isLoading && inspectionState.orders.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text(
                            'Đang tải danh sách nhiệm vụ...',
                            style: TextStyle(
                              color: AppColors.slate600,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (inspectionState.errorMessage != null &&
                  inspectionState.orders.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.cloud_off_outlined,
                            size: 56,
                            color: AppColors.failRed,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            inspectionState.errorMessage!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.slate700,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () => ref
                                .read(inspectionProvider.notifier)
                                .fetchOrders(),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (inspectionState.filteredOrders.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.inbox_outlined,
                            size: 60,
                            color: AppColors.slate400,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Không có đơn kiểm định phù hợp',
                            style: TextStyle(
                              color: AppColors.slate600,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final order = inspectionState.filteredOrders[index];
                      return _buildOrderCard(context, ref, order);
                    }, childCount: inspectionState.filteredOrders.length),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardSection(
    AuthState auth,
    String? statsBadgeCode,
    String? statsSkillLevel,
    List<InspectionOrder> orders,
  ) {
    final defaultBadge = auth.inspectorId.isNotEmpty
        ? 'INS-${_shortOrderId(auth.inspectorId)}'
        : 'Kỹ thuật viên';

    final badgeCode = (statsBadgeCode != null && statsBadgeCode.isNotEmpty)
        ? statsBadgeCode
        : (auth.badgeCode ?? defaultBadge);

    final skillLevel = (statsSkillLevel != null && statsSkillLevel.isNotEmpty)
        ? statsSkillLevel
        : (auth.certificationTitle ?? auth.badgeTitle);

    final scheduledCount = orders
        .where((o) => InspectionState.isScheduledStatus(o.status))
        .length;
    final inspectingCount = orders
        .where((o) => o.status == 'INSPECTING')
        .length;
    final atHomeCount = orders
        .where(
          (o) =>
              o.isAtHome &&
              !o.isCompleted &&
              o.status != 'CANCELLED' &&
              o.status != 'PAYMENT_EXPIRED',
        )
        .length;
    final completedCount = orders.where((o) => o.isCompleted).length;
    final passedCount = orders
        .where((o) => o.status == 'PASSED' || o.status == 'COMPLETED')
        .length;
    final failedCount = orders.where((o) => o.status == 'FAILED').length;
    final passRate = completedCount > 0
        ? ((passedCount / completedCount) * 100).round()
        : 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.amber, width: 2),
                ),
                child: const CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.primaryContainer,
                  child: Icon(
                    Icons.engineering,
                    size: 22,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      auth.inspectorName.isNotEmpty
                          ? auth.inspectorName
                          : 'Kỹ Thuật Viên',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.slate900,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      skillLevel,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.slate500,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.passGreen.withValues(alpha: 0.12),
                      border: Border.all(color: AppColors.passGreen, width: 0.8),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badgeCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppColors.passGreen,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.slate50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.assignment_outlined,
                  size: 14,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tổng quan nhiệm vụ được giao (${orders.length} đơn)',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.slate700,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                InkWell(
                  onTap: () =>
                      setState(() => _isStatsExpanded = !_isStatsExpanded),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _isStatsExpanded ? 'Thu gọn' : 'Chi tiết',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.slate600,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _isStatsExpanded
                              ? Icons.keyboard_arrow_up
                              : Icons.keyboard_arrow_down,
                          size: 16,
                          color: AppColors.slate600,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_isStatsExpanded) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildKpiTile(
                    icon: Icons.schedule_rounded,
                    iconColor: AppColors.mapBlue,
                    label: 'Chờ tiếp nhận',
                    value: '$scheduledCount',
                    sublabel: 'Đã phân công',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildKpiTile(
                    icon: Icons.build_circle_outlined,
                    iconColor: AppColors.secondary,
                    label: 'Đang đo kiểm',
                    value: '$inspectingCount',
                    sublabel: 'Đang thực hiện',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildKpiTile(
                    icon: Icons.home_work_outlined,
                    iconColor: const Color(0xFF7C3AED),
                    label: 'Khảo sát tận nơi',
                    value: '$atHomeCount',
                    sublabel: 'Đơn tại nhà',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildKpiTile(
                    icon: Icons.check_circle_outline,
                    iconColor: AppColors.passGreen,
                    label: 'Tỷ lệ đạt',
                    value: completedCount > 0 ? '$passRate%' : '—',
                    unit: '',
                    sublabel: completedCount > 0
                        ? '$passedCount Đạt • $failedCount Lỗi'
                        : 'Chưa có kết quả',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildKpiTile({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required String sublabel,
    String unit = 'đơn',
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.slate600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            unit.isEmpty ? value : '$value $unit',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sublabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10, color: AppColors.slate500),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusFilterChip(
    WidgetRef ref,
    String key,
    String label,
    String currentFilter,
  ) {
    final isSelected = currentFilter == key;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => ref.read(inspectionProvider.notifier).setFilter(key),
      selectedColor: AppColors.primary,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppColors.slate700,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        fontSize: 13,
      ),
      backgroundColor: AppColors.slate50,
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.cardBorder,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  Widget _buildOrderTypeChip(
    WidgetRef ref,
    String key,
    String label,
    String currentTypeFilter,
  ) {
    final isSelected = currentTypeFilter == key;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      showCheckmark: false,
      onSelected: (_) =>
          ref.read(inspectionProvider.notifier).setOrderTypeFilter(key),
      selectedColor: AppColors.primaryContainer,
      labelStyle: TextStyle(
        color: isSelected ? AppColors.primaryDark : AppColors.slate600,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12,
      ),
      backgroundColor: Colors.white,
      side: BorderSide(
        color: isSelected ? AppColors.primary : AppColors.cardBorder,
      ),
      visualDensity: VisualDensity.compact,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    );
  }

  Widget _buildOrderCard(
    BuildContext context,
    WidgetRef ref,
    InspectionOrder order,
  ) {
    Color statusBg;
    Color statusText;
    switch (order.status) {
      case 'INSPECTING':
        statusBg = AppColors.amberLight;
        statusText = AppColors.secondary;
        break;
      case 'PASSED':
      case 'COMPLETED':
        statusBg = AppColors.passGreenLight;
        statusText = AppColors.passGreen;
        break;
      case 'FAILED':
      case 'CANCELLED':
      case 'PAYMENT_EXPIRED':
        statusBg = AppColors.failRedLight;
        statusText = AppColors.failRed;
        break;
      default:
        statusBg = AppColors.primaryContainer;
        statusText = AppColors.primaryDark;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.cardBorder, width: 1),
      ),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          ref.read(inspectionProvider.notifier).selectOrder(order);
          context.push('/order-detail', extra: order);
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '#${_shortOrderId(order.id)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: AppColors.slate900,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: order.isAtHome
                          ? Colors.blue.shade50
                          : Colors.purple.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: order.isAtHome
                            ? Colors.blue.shade200
                            : Colors.purple.shade200,
                      ),
                    ),
                    child: Text(
                      order.isAtHome ? 'TẠI NHÀ' : 'TẠI TRUNG TÂM',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: order.isAtHome
                            ? Colors.blue.shade800
                            : Colors.purple.shade800,
                      ),
                    ),
                  ),
                  if (order.isPreListing)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Text(
                        'TRƯỚC ĐĂNG BÁN',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.amber.shade900,
                        ),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      order.statusLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: statusText,
                      ),
                    ),
                  ),
                ],
              ),
              if (order.canConfirmTask) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.amberLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.amber),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.assignment_late_outlined,
                        size: 16,
                        color: AppColors.secondary,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Chờ bạn xác nhận tiếp nhận đơn để khóa phân công',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.slate900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (order.isAtHomeCheckInExpired) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.failRedLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.failRed.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.event_busy_outlined,
                        size: 16,
                        color: AppColors.failRed,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Quá hạn check-in · Chờ trung tâm hẹn lại',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.failRed,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (order.isAtHomeCheckInTooEarly) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.amberLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.amber.withValues(alpha: 0.6),
                    ),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: AppColors.secondary,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Chưa đến giờ check-in · Mở trước giờ hẹn 30 phút',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.slate900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (order.isWaitingHubReceipt) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.local_shipping_outlined,
                        size: 16,
                        color: AppColors.mapBlue,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Chờ hàng đến Trung tâm kiểm định • Nút kiểm định mở sau khi trạm nhận kiện',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Divider(height: 20, color: AppColors.slate200),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child:
                        order.postImageUrls.isNotEmpty &&
                            order.postImageUrls.first.trim().isNotEmpty
                        ? Image.network(
                            order.postImageUrls.first,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                            errorBuilder: (context, url, error) => Container(
                              width: 72,
                              height: 72,
                              color: AppColors.slate100,
                              child: const Icon(
                                Icons.devices,
                                color: AppColors.slate400,
                              ),
                            ),
                          )
                        : Container(
                            width: 72,
                            height: 72,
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
                          order.postTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppColors.slate900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          currencyFormatter.format(order.postPrice),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.slate50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.person_pin,
                          size: 16,
                          color: AppColors.slate600,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Người bán: ${order.sellerName}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: AppColors.slate800,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (order.sellerPhone != null &&
                            order.sellerPhone!.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            order.sellerPhone!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 16,
                          color: AppColors.slate500,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            order.isAtCenter &&
                                    (order.inspectionCenterName?.isNotEmpty ??
                                        false)
                                ? 'Trạm: ${order.inspectionCenterName}'
                                : (order.sellerAddress ??
                                      'Địa chỉ chưa cập nhật'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.slate600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 16,
                        color: AppColors.amber,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          order.appointmentScheduledAt != null
                              ? '${dateFormatter.format(order.appointmentScheduledAt!.toLocal())}${order.appointmentShiftLabel.isNotEmpty ? " • ${order.appointmentShiftLabel}" : ""}'
                              : 'Chưa xếp lịch',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.slate800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (order.isAtHome)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.directions_bike_rounded,
                          size: 16,
                          color: AppColors.mapBlue,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${order.travelDistanceKm} km (+${currencyFormatter.format(order.travelFee)})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.mapBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),

              const SizedBox(height: 14),

              if (order.status == 'INSPECTING')
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref
                              .read(inspectionProvider.notifier)
                              .selectOrder(order);
                          context.push('/order-detail', extra: order);
                        },
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const Text('Chi Tiết'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          ref
                              .read(inspectionProvider.notifier)
                              .selectOrder(order);
                          context.push('/checklist-execution', extra: order);
                        },
                        icon: const Icon(Icons.fact_check_outlined, size: 16),
                        label: const Text(
                          'Chấm kiểm định',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          backgroundColor: AppColors.secondary,
                        ),
                      ),
                    ),
                  ],
                )
              else if (order.isCompleted)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref
                              .read(inspectionProvider.notifier)
                              .selectOrder(order);
                          context.push('/order-detail', extra: order);
                        },
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const Text('Chi Tiết'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          ref
                              .read(inspectionProvider.notifier)
                              .selectOrder(order);
                          context.push('/checklist-execution', extra: order);
                        },
                        icon: const Icon(Icons.assessment_outlined, size: 16),
                        label: const Text('Xem biên bản'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          backgroundColor: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                )
              else if (order.canConfirmTask)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref
                              .read(inspectionProvider.notifier)
                              .selectOrder(order);
                          context.push('/order-detail', extra: order);
                        },
                        icon: const Icon(Icons.visibility_outlined, size: 16),
                        label: const Text('Chi Tiết'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: ref.watch(inspectionProvider).isSubmitting
                            ? null
                            : () async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    scrollable: true,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    title: const Text(
                                      'Xác nhận tiếp nhận đơn?',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    content: Text(
                                      'Bạn xác nhận tiếp nhận kiểm định "${order.postTitle}" (#${_shortOrderId(order.id)}) và khóa phân công cho tài khoản của mình?',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppColors.slate700,
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Hủy'),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.passGreen,
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Xác nhận'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed != true || !context.mounted) {
                                  return;
                                }
                                final updated = await ref
                                    .read(inspectionProvider.notifier)
                                    .confirmTask(order.id);
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      updated != null
                                          ? 'Đã xác nhận tiếp nhận đơn và khóa phân công!'
                                          : (ref
                                                    .read(inspectionProvider)
                                                    .errorMessage ??
                                                'Không thể xác nhận đơn lúc này.'),
                                    ),
                                    backgroundColor: updated != null
                                        ? AppColors.passGreen
                                        : AppColors.failRed,
                                  ),
                                );
                              },
                        icon: const Icon(Icons.task_alt_rounded, size: 16),
                        label: const Text('Xác nhận đơn'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          backgroundColor: AppColors.passGreen,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      ref.read(inspectionProvider.notifier).selectOrder(order);
                      context.push('/order-detail', extra: order);
                    },
                    icon: Icon(
                      order.isAtHomeCheckInTooEarly
                          ? Icons.event_note_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                    ),
                    label: Text(
                      order.isAtHomeCheckInTooEarly
                          ? 'Chi tiết lịch hẹn'
                          : 'Xem chi tiết',
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      backgroundColor: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showQuickLookupDialog(BuildContext context) async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _QuickOrderLookupDialog(),
    );
    if (code == null || code.trim().isEmpty || !context.mounted) return;

    final trimmed = code.trim();
    final upper = trimmed.toUpperCase();
    final normalizedCode = normalizeInspectionLookupCode(trimmed);
    final orders = ref.read(inspectionProvider).orders;
    final matched = orders
        .where((o) => matchesInspectionOrderLookup(o, trimmed))
        .firstOrNull;

    if (matched != null) {
      ref.read(inspectionProvider.notifier).selectOrder(matched);
      context.push('/order-detail', extra: matched);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            matched.isAtHomeCheckInExpired
                ? 'Đơn #${_shortOrderId(matched.id)} đã quá hạn check-in · Chờ trung tâm hẹn lại'
                : 'Đã tìm thấy đơn #${_shortOrderId(matched.id)} tương ứng mã $trimmed',
          ),
          backgroundColor: matched.isAtHomeCheckInExpired
              ? AppColors.secondary
              : AppColors.passGreen,
        ),
      );
      return;
    }

    if (upper.startsWith('SL-SEAL') || upper.startsWith('SEAL-')) {
      context.push('/seal-verification', extra: trimmed);
      return;
    }

    // Fallback: query backend directly by normalized UUID/order ID (parity with Web FE searchInspectionOrder)
    final lookupId = normalizedCode.isNotEmpty ? normalizedCode : trimmed;
    final remoteOrder = await ref
        .read(inspectionProvider.notifier)
        .fetchOrderDetail(lookupId);
    if (!context.mounted) return;
    if (remoteOrder != null) {
      context.push('/order-detail', extra: remoteOrder);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            remoteOrder.isAtHomeCheckInExpired
                ? 'Đơn #${_shortOrderId(remoteOrder.id)} đã quá hạn check-in · Chờ trung tâm hẹn lại'
                : 'Đã tải đơn #${_shortOrderId(remoteOrder.id)} từ hệ thống',
          ),
          backgroundColor: remoteOrder.isAtHomeCheckInExpired
              ? AppColors.secondary
              : AppColors.passGreen,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không tìm thấy đơn kiểm định nào khớp mã $trimmed'),
          backgroundColor: AppColors.failRed,
        ),
      );
    }
  }
}

class _QuickOrderLookupDialog extends StatefulWidget {
  const _QuickOrderLookupDialog();

  @override
  State<_QuickOrderLookupDialog> createState() =>
      _QuickOrderLookupDialogState();
}

class _QuickOrderLookupDialogState extends State<_QuickOrderLookupDialog> {
  final TextEditingController _barcodeCtrl = TextEditingController();

  @override
  void dispose() {
    _barcodeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.search_rounded, color: AppColors.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Tra cứu nhanh mã đơn / tem',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nhập mã đơn kiểm định, mã vạch hoặc mã tem niêm phong để mở nhanh đơn trong danh sách được phân công:',
            style: TextStyle(fontSize: 12, color: AppColors.slate600),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _barcodeCtrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Mã đơn / Barcode / Mã tem',
              hintText: 'VD: INSP-2026-..., SL-SEAL-...',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.barcode_reader),
              suffixIcon: IconButton(
                tooltip: 'Quét QR / mã vạch bằng camera',
                icon: const Icon(
                  Icons.qr_code_scanner_rounded,
                  color: AppColors.primary,
                ),
                onPressed: () async {
                  final scanned = await context.push<String>('/seal-scanner');
                  if (scanned != null && scanned.isNotEmpty && context.mounted) {
                    _barcodeCtrl.text = scanned;
                    Navigator.pop(context, scanned);
                  }
                },
              ),
            ),
            onSubmitted: (val) {
              if (val.trim().isNotEmpty) {
                Navigator.pop(context, val.trim());
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Đóng'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
          onPressed: () {
            final code = _barcodeCtrl.text.trim();
            if (code.isEmpty) return;
            Navigator.pop(context, code);
          },
          child: const Text(
            'Tra Cứu',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
