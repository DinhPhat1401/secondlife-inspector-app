import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/network/error_handler.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/policy_repository.dart';
import '../domain/policy_models.dart';
import 'policy_markdown_view.dart';

class TermsOfServiceScreen extends ConsumerStatefulWidget {
  final PolicyVersionModel? initialPolicy;

  const TermsOfServiceScreen({super.key, this.initialPolicy});

  @override
  ConsumerState<TermsOfServiceScreen> createState() =>
      _TermsOfServiceScreenState();
}

class _TermsOfServiceScreenState extends ConsumerState<TermsOfServiceScreen> {
  PolicyVersionModel? _policy;
  PolicyVersionModel? _activePolicyForSelectedScope;
  List<PolicyVersionModel> _applicablePolicies = const [];
  PolicyAcceptanceStatusModel? _acceptanceStatus;
  bool _loading = true;
  bool _loadingHistory = false;
  String? _error;
  bool _tocExpanded = false;
  final Map<String, GlobalKey> _sectionKeys = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialPolicy != null) {
      _policy = widget.initialPolicy;
      _activePolicyForSelectedScope = widget.initialPolicy;
      _loading = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadSupplementaryMetadata();
      });
    } else {
      _loadInitialData();
    }
  }

  Future<void> _loadInitialData({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final repo = ref.read(policyRepositoryProvider);
    final isAuthenticated = ref.read(authProvider).isAuthenticated;

    try {
      PolicyVersionModel? selected;
      List<PolicyVersionModel> applicable = const [];

      if (isAuthenticated) {
        try {
          applicable = await repo.getApplicablePolicies();
        } catch (_) {
          applicable = const [];
        }
      }

      if (applicable.isNotEmpty) {
        selected = applicable.first;
      } else {
        selected = await repo.getCurrentPolicy(forceRefresh: forceRefresh);
        applicable = [selected];
      }

      PolicyAcceptanceStatusModel? status;
      if (isAuthenticated) {
        try {
          status = await repo.getAcceptanceStatus(
            type: selected.policyType,
            audience: selected.audience,
            language: selected.language,
          );
        } catch (_) {
          status = null;
        }
      }

      if (!mounted) return;
      setState(() {
        _applicablePolicies = applicable;
        _policy = selected;
        _activePolicyForSelectedScope = selected;
        _acceptanceStatus = status;
        _sectionKeys.clear();
        _tocExpanded = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppException.messageFromError(
          e,
          fallback: 'Không thể tải Điều khoản sử dụng hiện hành.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _loadSupplementaryMetadata() async {
    final isAuthenticated = ref.read(authProvider).isAuthenticated;
    if (!isAuthenticated || _policy == null) return;
    final repo = ref.read(policyRepositoryProvider);

    try {
      final applicable = await repo.getApplicablePolicies();
      final status = await repo.getAcceptanceStatus(
        type: _policy!.policyType,
        audience: _policy!.audience,
        language: _policy!.language,
      );
      if (!mounted) return;
      setState(() {
        if (applicable.isNotEmpty) {
          _applicablePolicies = applicable;
        }
        _acceptanceStatus = status;
      });
    } catch (_) {
      // Supplementary metadata should not block viewing an already loaded policy.
    }
  }

  Future<void> _selectApplicablePolicy(PolicyVersionModel target) async {
    setState(() {
      _policy = target;
      _activePolicyForSelectedScope = target;
      _sectionKeys.clear();
      _tocExpanded = false;
      _acceptanceStatus = null;
    });

    final repo = ref.read(policyRepositoryProvider);
    final isAuthenticated = ref.read(authProvider).isAuthenticated;

    // Fetch full document if applicable summary omitted markdown content.
    if (target.contentMarkdown.trim().isEmpty && target.id.isNotEmpty) {
      setState(() => _loading = true);
      try {
        final full = await repo.getPolicyVersion(target.id);
        if (!mounted) return;
        setState(() {
          _policy = full;
          _activePolicyForSelectedScope = full;
          _loading = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _error = AppException.messageFromError(e);
          _loading = false;
        });
        return;
      }
    }

    if (isAuthenticated) {
      try {
        final status = await repo.getAcceptanceStatus(
          type: target.policyType,
          audience: target.audience,
          language: target.language,
        );
        if (!mounted) return;
        setState(() => _acceptanceStatus = status);
      } catch (_) {}
    }
  }

  Future<void> _openVersionHistory() async {
    final current = _policy;
    if (current == null || _loadingHistory) return;

    setState(() => _loadingHistory = true);
    List<PolicyVersionModel> versions;
    try {
      versions = await ref.read(policyRepositoryProvider).listPublishedVersions(
            type: current.policyType,
            audience: current.audience,
            language: current.language,
          );
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingHistory = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppException.messageFromError(
              e,
              fallback: 'Không thể tải lịch sử phiên bản điều khoản.',
            ),
          ),
          backgroundColor: AppColors.failRed,
        ),
      );
      return;
    }

    if (!mounted) return;
    setState(() => _loadingHistory = false);

    final selectedVersion = await showModalBottomSheet<PolicyVersionModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Lịch sử phiên bản (${current.typeLabel})',
                      style: Theme.of(ctx).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: versions.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Chưa có lịch sử phiên bản nào được công bố.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: versions.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, index) {
                        final item = versions[index];
                        final isViewing = item.id == current.id;
                        return ListTile(
                          leading: Icon(
                            item.isActive
                                ? Icons.verified_rounded
                                : Icons.description_outlined,
                            color: item.isActive
                                ? AppColors.passGreen
                                : AppColors.slate500,
                          ),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Phiên bản ${item.version}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: item.isActive
                                      ? AppColors.passGreenLight
                                      : AppColors.slate100,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  item.statusDisplayLabel,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: item.isActive
                                        ? AppColors.passGreen
                                        : AppColors.slate600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            'Hiệu lực: ${_formatDate(item.effectiveAt ?? item.publishedAt)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: isViewing
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.primary,
                                  size: 20,
                                )
                              : const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                ),
                          onTap: () => Navigator.pop(ctx, item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );

    if (selectedVersion == null || !mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final full = await ref
          .read(policyRepositoryProvider)
          .getPolicyVersion(selectedVersion.id);
      if (!mounted) return;
      setState(() {
        _policy = full;
        _sectionKeys.clear();
        _tocExpanded = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppException.messageFromError(
          e,
          fallback: 'Không thể tải nội dung phiên bản đã chọn.',
        );
        _loading = false;
      });
    }
  }

  void _scrollToSection(String id) {
    setState(() => _tocExpanded = false);
    final key = _sectionKeys[id];
    final targetContext = key?.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'Chờ công bố ngày hiệu lực chính thức';
    return DateFormat('dd/MM/yyyy').format(dt);
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '';
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = isDark ? colorScheme.surface : Colors.white;
    final borderColor =
        isDark ? colorScheme.outlineVariant : AppColors.cardBorder;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Điều khoản & Quy chế'),
        actions: [
          if (_policy != null)
            IconButton(
              tooltip: 'Lịch sử phiên bản',
              icon: _loadingHistory
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.history_rounded),
              onPressed: _loadingHistory ? null : _openVersionHistory,
            ),
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadInitialData(forceRefresh: true),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null || _policy == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 48,
                            color: colorScheme.error,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error ??
                                'Không thể tải Điều khoản sử dụng hiện hành.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () =>
                                _loadInitialData(forceRefresh: true),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _buildContent(
                    context,
                    _policy!,
                    surfaceColor: surfaceColor,
                    borderColor: borderColor,
                    isDark: isDark,
                  ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    PolicyVersionModel policy, {
    required Color surfaceColor,
    required Color borderColor,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final parsed = ParsedPolicyMarkdown.parse(policy.contentMarkdown);
    for (final item in parsed.toc) {
      _sectionKeys.putIfAbsent(item.id, () => GlobalKey());
    }

    final isViewingHistorical = _activePolicyForSelectedScope != null &&
        _activePolicyForSelectedScope!.id.isNotEmpty &&
        policy.id != _activePolicyForSelectedScope!.id;
    final isInspectorScope =
        policy.audience.trim().toUpperCase() == 'INSPECTOR';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Applicable Policies Switcher (e.g. TERMS_OF_SERVICE + INSPECTOR_TERMS)
          if (_applicablePolicies.length > 1) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _applicablePolicies.map((item) {
                final selected = item.policyType == policy.policyType &&
                    item.audience == policy.audience;
                return ChoiceChip(
                  selected: selected,
                  selectedColor: AppColors.primaryContainer,
                  label: Text(
                    item.typeLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? AppColors.primaryDark
                          : AppColors.slate700,
                    ),
                  ),
                  avatar: Icon(
                    item.audience.trim().toUpperCase() == 'INSPECTOR'
                        ? Icons.engineering_outlined
                        : Icons.gavel_rounded,
                    size: 15,
                    color: selected
                        ? AppColors.primaryDark
                        : AppColors.slate500,
                  ),
                  onSelected: (_) => _selectApplicablePolicy(item),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
          ],

          // Historical Version Banner
          if (isViewingHistorical) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.amberLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.amber.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    size: 18,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bạn đang xem phiên bản lịch sử ${policy.version} (${policy.statusDisplayLabel}).',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate800,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      final active = _activePolicyForSelectedScope;
                      if (active != null) {
                        _selectApplicablePolicy(active);
                      }
                    },
                    child: const Text('Bản hiện hành'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Metadata Header Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isInspectorScope
                            ? Icons.engineering_outlined
                            : Icons.gavel_rounded,
                        color: AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            policy.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Phiên bản ${policy.version}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isInspectorScope
                                      ? AppColors.amberLight
                                      : AppColors.primaryContainer,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  policy.audienceDisplayLabel,
                                  style: TextStyle(
                                    color: isInspectorScope
                                        ? AppColors.secondary
                                        : AppColors.primaryDark,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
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

                // User's acceptance badge (when authenticated)
                if (_acceptanceStatus != null) ...[
                  const SizedBox(height: 12),
                  _AcceptanceStatusBanner(
                    status: _acceptanceStatus!,
                    formattedAcceptedAt: _formatDateTime(
                      _acceptanceStatus!.acceptedAt ??
                          _acceptanceStatus!.lastAcceptedAt,
                    ),
                  ),
                ],

                if (policy.changeSummary != null &&
                    policy.changeSummary!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.slate50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 15,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tóm tắt thay đổi: ${policy.changeSummary!}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                Divider(height: 1, color: borderColor),
                const SizedBox(height: 10),
                _MetaRow(
                  icon: Icons.schedule_rounded,
                  label: 'Ngày công bố:',
                  value: _formatDate(policy.publishedAt ?? policy.updatedAt),
                ),
                const SizedBox(height: 6),
                _MetaRow(
                  icon: Icons.event_available_rounded,
                  label: 'Ngày hiệu lực:',
                  value: _formatDate(policy.effectiveAt),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: _loadingHistory ? null : _openVersionHistory,
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: const Text(
                      'Xem lịch sử phiên bản',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Collapsible Table of Contents
          if (parsed.toc.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => setState(() => _tocExpanded = !_tocExpanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.toc_rounded,
                            size: 20,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Mục lục (${parsed.toc.length} điều khoản)',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(
                            _tocExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_tocExpanded) ...[
                    Divider(height: 1, color: borderColor),
                    for (final item in parsed.toc)
                      InkWell(
                        onTap: () => _scrollToSection(item.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],

          // Document Body
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: PolicyMarkdownView(
              parsed: parsed,
              sectionKeys: _sectionKeys,
              borderColor: borderColor,
              isDark: isDark,
            ),
          ),
        ],
      ),
    );
  }
}

class _AcceptanceStatusBanner extends StatelessWidget {
  final PolicyAcceptanceStatusModel status;
  final String formattedAcceptedAt;

  const _AcceptanceStatusBanner({
    required this.status,
    required this.formattedAcceptedAt,
  });

  @override
  Widget build(BuildContext context) {
    final accepted = status.acceptedCurrentVersion;
    final bgColor = accepted ? AppColors.passGreenLight : AppColors.amberLight;
    final accentColor = accepted ? AppColors.passGreen : AppColors.secondary;
    final label = accepted
        ? (formattedAcceptedAt.isNotEmpty
            ? 'Đã đồng ý phiên bản ${status.activeVersion} lúc $formattedAcceptedAt'
            : 'Đã đồng ý phiên bản ${status.activeVersion}')
        : (status.lastAcceptedVersion != null
            ? 'Cần đồng ý lại phiên bản ${status.activeVersion} (bạn đã đồng ý v${status.lastAcceptedVersion})'
            : 'Chưa đồng ý phiên bản ${status.activeVersion}');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            accepted ? Icons.verified_rounded : Icons.warning_amber_rounded,
            size: 16,
            color: accentColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.slate800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _MetaRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppColors.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: style,
              children: [
                TextSpan(
                  text: '$label ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: value),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class PolicyConsentCheckbox extends StatefulWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpenPolicy;
  final String prefixText;
  final String linkText;
  final String suffixText;
  final String? errorText;

  const PolicyConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onOpenPolicy,
    required this.prefixText,
    required this.linkText,
    required this.suffixText,
    this.errorText,
  });

  @override
  State<PolicyConsentCheckbox> createState() => _PolicyConsentCheckboxState();
}

class _PolicyConsentCheckboxState extends State<PolicyConsentCheckbox> {
  late final TapGestureRecognizer _linkRecognizer;

  @override
  void initState() {
    super.initState();
    _linkRecognizer = TapGestureRecognizer()..onTap = widget.onOpenPolicy;
  }

  @override
  void dispose() {
    _linkRecognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor =
        theme.textTheme.bodyMedium?.color ?? AppColors.slate900;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: widget.value,
                activeColor: AppColors.primary,
                onChanged: (v) => widget.onChanged(v ?? false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: textColor,
                  ),
                  children: [
                    TextSpan(text: widget.prefixText),
                    TextSpan(
                      text: widget.linkText,
                      recognizer: _linkRecognizer,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.underline,
                        decorationColor: AppColors.primary,
                      ),
                    ),
                    TextSpan(text: widget.suffixText),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (widget.errorText != null && widget.errorText!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 34, top: 6),
            child: Text(
              widget.errorText!,
              style: TextStyle(
                color: theme.colorScheme.error,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
      ],
    );
  }
}
