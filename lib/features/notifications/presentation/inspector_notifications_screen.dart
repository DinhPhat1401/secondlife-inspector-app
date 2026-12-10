import 'dart:async';
import '../../../core/network/realtime_inbox.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/error_handler.dart';
import '../../../core/theme/app_colors.dart';

class InspectorNotificationsScreen extends StatefulWidget {
  const InspectorNotificationsScreen({super.key});

  @override
  State<InspectorNotificationsScreen> createState() => _InspectorNotificationsScreenState();
}

class _InspectorNotificationsScreenState extends State<InspectorNotificationsScreen> {
  final ApiClient _api = ApiClient();
  String _selectedFilter = 'all';
  List<Map<String, dynamic>> _notifications = [];
  bool _isLoading = true;
  String? _errorMessage;

  late final StreamSubscription<void> _updates;

  @override
  void initState() {
    super.initState();
    _updates = inboxChanges.stream.listen((_) => _fetchNotifications());
    _fetchNotifications();
  }

  @override
  void dispose() { _updates.cancel(); super.dispose(); }

  Future<void> _fetchNotifications() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await _api.dio.get(ApiEndpoints.notifications);
      final raw = response.data;
      List<dynamic> list = [];
      if (raw is List) {
        list = raw;
      } else if (raw is Map<String, dynamic>) {
        final inner = raw['data'] ?? raw['items'] ?? raw['content'];
        if (inner is List) {
          list = inner;
        }
      }
      if (mounted) {
        setState(() {
          _notifications = list
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _notifications = [];
          _isLoading = false;
          _errorMessage = 'Không thể tải danh sách thông báo';
        });
      }
    }
  }

  Future<void> _markAllAsRead() async {
    try {
      await _api.dio.patch(ApiEndpoints.markAllNotificationsRead);
      setState(() {
        for (final n in _notifications) {
          n['isRead'] = true;
          n['read'] = true;
        }
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã đánh dấu đọc tất cả thông báo')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppException.messageFromError(
                e,
                fallback: 'Không thể cập nhật trạng thái thông báo lúc này.',
              ),
            ),
            backgroundColor: AppColors.failRed,
          ),
        );
      }
    }
  }

  Future<void> _markOneAsRead(Map<String, dynamic> item) async {
    final id = (item['id'] ?? '').toString();
    if (id.isEmpty) return;
    try {
      await _api.dio.patch(ApiEndpoints.markNotificationRead(id));
      if (mounted) {
        setState(() {
          item['isRead'] = true;
          item['read'] = true;
        });
      }
    } catch (_) {}
  }

  String? _resolveNotificationRoute(Map<String, dynamic> item) {
    final rawUrl =
        (item['actionUrl'] ?? item['targetUrl'] ?? item['deepLink'])
            ?.toString()
            .trim();
    final orderId = (item['orderId'] ?? item['referenceId'])?.toString().trim();

    if (rawUrl != null && rawUrl.isNotEmpty) {
      final parsed = Uri.tryParse(rawUrl);
      var path = (parsed?.path ?? rawUrl).trim();
      if (path.length > 1 && path.endsWith('/')) {
        path = path.substring(0, path.length - 1);
      }

      final inspectorOrderMatch = RegExp(
        r'^/(?:inspector/)?(?:orders|inspections)/([^/]+)$',
      ).firstMatch(path);
      if (inspectorOrderMatch != null) {
        final id = Uri.encodeComponent(inspectorOrderMatch.group(1)!);
        return '/inspector/orders/$id';
      }

      final resultMatch = RegExp(
        r'^/inspections/([^/]+)/result$',
      ).firstMatch(path);
      if (resultMatch != null) {
        final id = Uri.encodeComponent(resultMatch.group(1)!);
        return '/inspections/$id/result';
      }

      if (path == '/chats' ||
          path == '/dashboard' ||
          path == '/seal-scanner') {
        return path;
      }
    }

    if (orderId != null && orderId.isNotEmpty && _resolveType(item) == 'order') {
      return '/inspector/orders/${Uri.encodeComponent(orderId)}';
    }
    return null;
  }

  void _handleNotificationTap(Map<String, dynamic> item) {
    _markOneAsRead(item);
    final route = _resolveNotificationRoute(item);
    if (route != null && route.isNotEmpty) {
      context.push(route);
    }
  }

  String _resolveType(Map<String, dynamic> item) {
    final rawType = (item['type'] ?? item['category'] ?? '').toString().toLowerCase();
    if (rawType.contains('order') || rawType.contains('inspect') || rawType.contains('dispatch')) {
      return 'order';
    }
    if (rawType.contains('wallet') || rawType.contains('payout') || rawType.contains('fee')) {
      return 'payout';
    }
    if (rawType.contains('hub') || rawType.contains('system')) {
      return 'hub';
    }
    return 'other';
  }

  String _formatTime(dynamic rawTime) {
    if (rawTime == null) return '';
    final parsed = DateTime.tryParse(rawTime.toString());
    if (parsed == null) return rawTime.toString();
    return DateFormat('dd/MM/yyyy HH:mm').format(parsed.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedFilter == 'all'
        ? _notifications
        : _notifications.where((n) => _resolveType(n) == _selectedFilter).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Thông Báo Kỹ Thuật Viên', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        elevation: 0.5,
        backgroundColor: Colors.white,
        actions: [
          if (_notifications.isNotEmpty)
            TextButton(
              onPressed: _markAllAsRead,
              child: const Text('Đọc tất cả', style: TextStyle(color: AppColors.primary, fontSize: 13, fontWeight: FontWeight.bold)),
            ),
          IconButton(
            onPressed: _fetchNotifications,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            tooltip: 'Làm mới',
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('Tất cả', 'all'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Phân công đơn', 'order'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Thù lao', 'payout'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Trạm điều phối', 'hub'),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.cardBorder),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _fetchNotifications,
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.error_outline_rounded, size: 48, color: AppColors.slate400),
                              const SizedBox(height: 12),
                              Text(_errorMessage!, style: const TextStyle(color: AppColors.slate600, fontSize: 14)),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _fetchNotifications,
                                icon: const Icon(Icons.refresh_rounded, size: 16),
                                label: const Text('Thử lại'),
                              ),
                            ],
                          ),
                        )
                      : filtered.isEmpty
                          ? ListView(
                              children: const [
                                SizedBox(height: 140),
                                Icon(Icons.notifications_off_outlined, size: 54, color: AppColors.slate400),
                                SizedBox(height: 12),
                                Center(
                                  child: Text('Không có thông báo nào', style: TextStyle(color: AppColors.slate600, fontSize: 14)),
                                ),
                              ],
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final item = filtered[index];
                                final isRead = (item['isRead'] as bool?) ?? (item['read'] as bool?) ?? false;
                                final type = _resolveType(item);
                                final title = formatVndAmountsInText(
                                  (item['title'] ?? 'Thông báo hệ thống').toString(),
                                );
                                final message = formatVndAmountsInText(
                                  (item['message'] ?? item['content'] ?? '').toString(),
                                );
                                final timeText = _formatTime(item['createdAt'] ?? item['time']);
                                final orderId = (item['orderId'] ?? item['referenceId'])?.toString();

                                IconData icon;
                                Color iconColor;
                                Color iconBg;

                                switch (type) {
                                  case 'order':
                                    icon = Icons.assignment_turned_in_outlined;
                                    iconColor = AppColors.primary;
                                    iconBg = AppColors.primaryContainer;
                                    break;
                                  case 'payout':
                                    icon = Icons.account_balance_wallet_outlined;
                                    iconColor = AppColors.passGreen;
                                    iconBg = const Color(0xFFDCFCE7);
                                    break;
                                  case 'hub':
                                    icon = Icons.hub_outlined;
                                    iconColor = AppColors.mapBlue;
                                    iconBg = const Color(0xFFDBEAFE);
                                    break;
                                  default:
                                    icon = Icons.notifications_outlined;
                                    iconColor = Colors.amber.shade800;
                                    iconBg = Colors.amber.shade50;
                                }

                                return InkWell(
                                  onTap: () => _handleNotificationTap(item),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: isRead ? Colors.white : const Color(0xFFFFFBEB),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isRead ? AppColors.cardBorder : Colors.amber.shade200,
                                        width: isRead ? 1 : 1.5,
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: iconBg,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Icon(icon, color: iconColor, size: 22),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      title,
                                                      style: TextStyle(
                                                        fontWeight: isRead ? FontWeight.w600 : FontWeight.bold,
                                                        fontSize: 14,
                                                        color: AppColors.slate900,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    timeText,
                                                    style: const TextStyle(fontSize: 11, color: AppColors.slate400),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                message,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isRead ? AppColors.slate600 : AppColors.slate800,
                                                  height: 1.4,
                                                ),
                                              ),
                                                if (_resolveType(item) == 'order' &&
                                                    orderId != null &&
                                                    orderId.isNotEmpty) ...[
                                                  const SizedBox(height: 10),
                                                  OutlinedButton.icon(
                                                    onPressed: () {
                                                      _markOneAsRead(item);
                                                      context.push(
                                                        '/inspector/orders/${Uri.encodeComponent(orderId)}',
                                                      );
                                                    },
                                                    icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                                                    label: const Text('Xem chi tiết đơn', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                                    style: OutlinedButton.styleFrom(
                                                      foregroundColor: AppColors.primary,
                                                      side: const BorderSide(color: AppColors.primary),
                                                      minimumSize: const Size(0, 32),
                                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                    ),
                                                  ),
                                                ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: AppColors.primary,
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppColors.slate700,
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
      ),
      side: BorderSide(color: isSelected ? AppColors.primary : AppColors.slate200),
      onSelected: (_) => setState(() => _selectedFilter = value),
    );
  }
}

final RegExp _vndAmountInTextPattern = RegExp(
  r'([+-]?)(\d[\d,.]*)(?=\s*(?:VND|VNĐ|vnd|vnđ|đ(?![a-zA-ZÀ-ỹ])))',
);
final RegExp _viFormattedIntPattern = RegExp(r'^\d{1,3}(?:\.\d{3})+$');
final RegExp _viFormattedDecPattern = RegExp(r'^\d{1,3}(?:\.\d{3})+,\d+$');
final RegExp _rawOrUsNumberPattern = RegExp(r'^\d+(?:,\d{3})*(?:\.\d+)?$');
final RegExp _thousandsGroupPattern = RegExp(r'\B(?=(\d{3})+(?!\d))');

String formatVndAmountsInText(String text) {
  if (text.isEmpty) return text;
  return text.replaceAllMapped(_vndAmountInTextPattern, (match) {
    final sign = match.group(1) ?? '';
    final rawNum = match.group(2) ?? '';
    if (rawNum.isEmpty) return match.group(0) ?? '';

    if (_viFormattedIntPattern.hasMatch(rawNum)) {
      return '$sign$rawNum';
    }
    if (_viFormattedDecPattern.hasMatch(rawNum)) {
      final parts = rawNum.split(',');
      final trimmedDec = parts[1].replaceFirst(RegExp(r'0+$'), '');
      return trimmedDec.isNotEmpty
          ? '$sign${parts[0]},$trimmedDec'
          : '$sign${parts[0]}';
    }
    if (_rawOrUsNumberPattern.hasMatch(rawNum)) {
      final cleaned = rawNum.replaceAll(',', '');
      final parts = cleaned.split('.');
      final intPart = parts[0];
      final decPart = parts.length > 1 ? parts[1] : '';
      final formattedInt = intPart.replaceAll(_thousandsGroupPattern, '.');
      final trimmedDec = decPart.replaceFirst(RegExp(r'0+$'), '');
      return trimmedDec.isNotEmpty
          ? '$sign$formattedInt,$trimmedDec'
          : '$sign$formattedInt';
    }
    return match.group(0) ?? '';
  });
}
