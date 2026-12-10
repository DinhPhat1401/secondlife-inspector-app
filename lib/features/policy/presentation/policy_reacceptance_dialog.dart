import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/network/error_handler.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/policy_repository.dart';
import '../domain/policy_models.dart';
import 'policy_markdown_view.dart';

/// Non-dismissible blocking consent modal supporting multi-policy sequential
/// re-acceptance (e.g. TERMS_OF_SERVICE followed by INSPECTOR_TERMS), 409
/// Conflict reload, and offline blocking with Retry/Logout (zero bypass).
class PolicyReacceptanceDialog extends ConsumerStatefulWidget {
  final Future<void> Function()? onLogout;

  const PolicyReacceptanceDialog({super.key, this.onLogout});

  static Future<void> show(
    BuildContext context, {
    Future<void> Function()? onLogout,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => PolicyReacceptanceDialog(onLogout: onLogout),
    );
  }

  @override
  ConsumerState<PolicyReacceptanceDialog> createState() =>
      _PolicyReacceptanceDialogState();
}

class _PolicyReacceptanceDialogState
    extends ConsumerState<PolicyReacceptanceDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _accepted = false;
  bool _loadingDocument = false;
  bool _loggingOut = false;
  bool _didAutoClose = false;
  String? _loadedVersionId;
  String? _documentError;
  PolicyVersionModel? _policyDocument;
  int _initialPendingTotal = 0;
  int _completedCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final consent = ref.read(policyConsentNotifierProvider);
      _initialPendingTotal = consent.pending.pendingCount;
      _syncCurrentPolicyDocument(consent);
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _syncCurrentPolicyDocument(PolicyConsentState consent) {
    if (!mounted) return;

    if (!consent.requiresBlockingConsent &&
        consent.hasChecked &&
        !consent.isChecking &&
        !consent.isSubmitting) {
      if (!_didAutoClose) {
        _didAutoClose = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && Navigator.of(context, rootNavigator: true).canPop()) {
            Navigator.of(context, rootNavigator: true).pop();
          }
        });
      }
      return;
    }

    if (consent.offlineBlocked) {
      if (_accepted) {
        setState(() => _accepted = false);
      }
      return;
    }

    final current = consent.currentPendingPolicy;
    if (current == null) return;

    if (_initialPendingTotal < consent.pending.pendingCount) {
      _initialPendingTotal = consent.pending.pendingCount;
    }

    if (current.activePolicyVersionId != _loadedVersionId) {
      _loadPolicyDocument(current.activePolicyVersionId);
    }
  }

  Future<void> _loadPolicyDocument(String versionId) async {
    setState(() {
      _loadedVersionId = versionId;
      _loadingDocument = true;
      _documentError = null;
      _policyDocument = null;
      _accepted = false;
    });

    try {
      final doc = await ref
          .read(policyRepositoryProvider)
          .getPolicyVersion(versionId);
      if (!mounted || _loadedVersionId != versionId) return;
      setState(() {
        _policyDocument = doc;
        _loadingDocument = false;
        _documentError = null;
      });
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } catch (e) {
      if (!mounted || _loadedVersionId != versionId) return;
      setState(() {
        _policyDocument = null;
        _loadingDocument = false;
        _documentError = AppException.messageFromError(
          e,
          fallback:
              'Không thể tải nội dung điều khoản từ máy chủ. Vui lòng kiểm tra kết nối mạng và thử lại.',
        );
      });
    }
  }

  Future<void> _handleConfirm(PolicyAcceptanceStatusModel pendingPolicy) async {
    if (!_accepted || _policyDocument == null || _documentError != null) return;
    final success = await ref
        .read(policyConsentNotifierProvider.notifier)
        .acceptPendingPolicy(
          policyVersionId: pendingPolicy.activePolicyVersionId,
          context: 'POLICY_UPDATE',
          locale: _policyDocument?.language ?? pendingPolicy.language,
        );
    if (!mounted) return;
    if (success) {
      setState(() {
        _completedCount += 1;
        _accepted = false;
      });
    } else {
      // Uncheck on any failure (including 409 Conflict reload) so user must
      // explicitly review and re-confirm.
      setState(() => _accepted = false);
    }
  }

  Future<void> _handleRetry() async {
    final consent = ref.read(policyConsentNotifierProvider);
    if (consent.offlineBlocked || consent.currentPendingPolicy == null) {
      await ref
          .read(policyConsentNotifierProvider.notifier)
          .checkPendingConsent(force: true);
      if (!mounted) return;
      final refreshed = ref.read(policyConsentNotifierProvider);
      if (!refreshed.offlineBlocked && refreshed.currentPendingPolicy != null) {
        await _loadPolicyDocument(
          refreshed.currentPendingPolicy!.activePolicyVersionId,
        );
      }
      return;
    }
    await _loadPolicyDocument(
      consent.currentPendingPolicy!.activePolicyVersionId,
    );
  }

  Future<void> _handleLogout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      if (widget.onLogout != null) {
        await widget.onLogout!();
      } else {
        await ref.read(authProvider.notifier).logout();
      }
    } finally {
      if (mounted) {
        _didAutoClose = true;
        if (Navigator.of(context, rootNavigator: true).canPop()) {
          Navigator.of(context, rootNavigator: true).pop();
        }
      }
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'Theo hiệu lực hiện hành';
    return DateFormat('dd/MM/yyyy').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(policyConsentNotifierProvider);
    ref.listen<PolicyConsentState>(policyConsentNotifierProvider, (prev, next) {
      _syncCurrentPolicyDocument(next);
    });

    final media = MediaQuery.of(context);
    final dialogHeight = (media.size.height * 0.84).clamp(420.0, 680.0);
    final dialogWidth = (media.size.width - 24).clamp(280.0, 520.0);

    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: consent.offlineBlocked
              ? _buildOfflineBlockedView(context, consent)
              : _buildPolicyConsentView(context, consent),
        ),
      ),
    );
  }

  Widget _buildOfflineBlockedView(
    BuildContext context,
    PolicyConsentState consent,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          color: AppColors.failRedLight,
          child: Row(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: AppColors.failRed,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Không thể xác minh điều khoản bắt buộc',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate900,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.failRedLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.wifi_off_rounded,
                      size: 36,
                      color: AppColors.failRed,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    consent.errorMessage ??
                        'Ứng dụng cần kết nối mạng để tải và xác nhận phiên bản điều khoản bắt buộc mới nhất trước khi tiếp tục ca trực.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.slate700,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Không thể bỏ qua bước xác nhận điều khoản khi đang ngoại tuyến.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.slate500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                onPressed: consent.isChecking ? null : _handleRetry,
                icon: consent.isChecking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text(consent.isChecking ? 'Đang kết nối...' : 'Thử lại'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _loggingOut ? null : _handleLogout,
                icon: const Icon(
                  Icons.logout_rounded,
                  size: 18,
                  color: AppColors.failRed,
                ),
                label: const Text(
                  'Đăng xuất',
                  style: TextStyle(color: AppColors.failRed),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.failRed),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPolicyConsentView(
    BuildContext context,
    PolicyConsentState consent,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor =
        isDark ? theme.colorScheme.outlineVariant : AppColors.cardBorder;
    final pending = consent.currentPendingPolicy;
    final remainingCount = consent.pending.pendingCount;
    final totalSteps = _initialPendingTotal > (_completedCount + remainingCount)
        ? _initialPendingTotal
        : (_completedCount + remainingCount);
    final currentStep = (_completedCount + 1).clamp(1, totalSteps > 0 ? totalSteps : 1);

    final title = _policyDocument?.title ??
        (pending?.activeTitle.isNotEmpty == true
            ? pending!.activeTitle
            : 'Điều khoản sử dụng bắt buộc');
    final version = _policyDocument?.version ?? pending?.activeVersion ?? '';
    final audience = _policyDocument?.audience ?? pending?.audience ?? 'ALL_USERS';
    final audienceLabel = PolicyVersionModel.audienceLabel(audience);
    final changeSummary =
        _policyDocument?.changeSummary ?? pending?.changeSummary;
    final isInspectorScope = audience.trim().toUpperCase() == 'INSPECTOR';

    final canConfirm = _accepted &&
        pending != null &&
        _policyDocument != null &&
        !_loadingDocument &&
        _documentError == null &&
        !consent.isSubmitting &&
        !consent.isChecking;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.slate50,
            border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isInspectorScope
                          ? Icons.engineering_outlined
                          : Icons.gavel_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.slate900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (version.isNotEmpty)
                              _Badge(
                                icon: Icons.verified_outlined,
                                label: 'Phiên bản $version',
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                              ),
                            _Badge(
                              icon: isInspectorScope
                                  ? Icons.engineering_outlined
                                  : Icons.public_rounded,
                              label: audienceLabel,
                              backgroundColor: isInspectorScope
                                  ? AppColors.amberLight
                                  : AppColors.primaryContainer,
                              foregroundColor: isInspectorScope
                                  ? AppColors.secondary
                                  : AppColors.primaryDark,
                            ),
                            if (totalSteps > 1)
                              _Badge(
                                icon: Icons.layers_outlined,
                                label: 'Điều khoản $currentStep/$totalSteps',
                                backgroundColor: AppColors.slate200,
                                foregroundColor: AppColors.slate800,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (pending != null) ...[
                const SizedBox(height: 8),
                Text(
                  pending.lastAcceptedVersion != null
                      ? 'Cập nhật từ phiên bản ${pending.lastAcceptedVersion} • Hiệu lực: ${_formatDate(_policyDocument?.effectiveAt ?? pending.effectiveAt)}'
                      : 'Hiệu lực: ${_formatDate(_policyDocument?.effectiveAt ?? pending.effectiveAt)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.slate600,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
        ),

        // Change summary callout
        if (changeSummary != null && changeSummary.isNotEmpty)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.amberLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.amber.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tóm tắt thay đổi: $changeSummary',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.slate800,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Document body
        Expanded(
          child: _buildDocumentBody(context, consent, borderColor, isDark),
        ),

        // Footer with checkbox & buttons
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppColors.cardBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (consent.errorMessage != null &&
                  consent.errorMessage!.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.failRedLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.failRed.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 16,
                        color: AppColors.failRed,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          consent.errorMessage!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.failRed,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_documentError == null) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: (_policyDocument == null ||
                          _loadingDocument ||
                          consent.isSubmitting)
                      ? null
                      : () => setState(() => _accepted = !_accepted),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _accepted,
                            activeColor: AppColors.primary,
                            onChanged: (_policyDocument == null ||
                                    _loadingDocument ||
                                    consent.isSubmitting)
                                ? null
                                : (v) => setState(() => _accepted = v ?? false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            version.isNotEmpty
                                ? 'Tôi đã đọc kỹ và đồng ý với $title (Phiên bản $version).'
                                : 'Tôi đã đọc kỹ và đồng ý với điều khoản này.',
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: AppColors.slate800,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Flexible(
                      child: OutlinedButton.icon(
                        onPressed:
                            (_loggingOut || consent.isSubmitting) ? null : _handleLogout,
                        icon: const Icon(
                          Icons.logout_rounded,
                          size: 16,
                          color: AppColors.failRed,
                        ),
                        label: const Text(
                          'Đăng xuất',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.failRed,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.failRed),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 11,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: canConfirm
                            ? () => _handleConfirm(pending)
                            : null,
                        icon: consent.isSubmitting
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline, size: 17),
                        label: Text(
                          remainingCount > 1
                              ? 'Đồng ý & tiếp tục'
                              : 'Xác nhận đồng ý',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _loggingOut ? null : _handleLogout,
                        icon: const Icon(
                          Icons.logout_rounded,
                          size: 16,
                          color: AppColors.failRed,
                        ),
                        label: const Text(
                          'Đăng xuất',
                          style: TextStyle(color: AppColors.failRed),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.failRed),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _loadingDocument ? null : _handleRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 17),
                        label: const Text('Thử lại'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDocumentBody(
    BuildContext context,
    PolicyConsentState consent,
    Color borderColor,
    bool isDark,
  ) {
    if (_loadingDocument || (consent.isChecking && _policyDocument == null)) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text(
                'Đang tải nội dung điều khoản từ máy chủ...',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: AppColors.slate600),
              ),
            ],
          ),
        ),
      );
    }

    if (_documentError != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                size: 40,
                color: AppColors.failRed,
              ),
              const SizedBox(height: 10),
              Text(
                _documentError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.slate700,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Vui lòng thử tải lại hoặc đăng xuất để đảm bảo tuân thủ điều khoản.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.slate500),
              ),
            ],
          ),
        ),
      );
    }

    final doc = _policyDocument;
    if (doc == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final parsed = ParsedPolicyMarkdown.parse(doc.contentMarkdown);
    return Scrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        child: PolicyMarkdownView(
          parsed: parsed,
          borderColor: borderColor,
          isDark: isDark,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const _Badge({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foregroundColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foregroundColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
