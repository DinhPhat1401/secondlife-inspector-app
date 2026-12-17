import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../policy/data/policy_repository.dart';
import '../../policy/domain/policy_models.dart';
import '../../policy/presentation/terms_of_service_screen.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController(
    text: kDebugMode ? 'inspector@secondlife.com' : '',
  );
  final _passwordController = TextEditingController(
    text: kDebugMode ? '123456' : '',
  );
  bool _obscurePassword = true;
  bool _acceptedTerms = false;
  bool _showTermsError = false;
  PolicyVersionModel? _activePolicy;

  @override
  void initState() {
    super.initState();
    _prefetchPolicy();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final error = ref.read(authProvider).errorMessage;
      if (error != null && error.contains('hết hạn')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showServerUrlDialog() {
    final controller = TextEditingController(text: AppConfig.baseUrl);
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          scrollable: true,
          title: const Text('Cấu hình URL Máy chủ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Nhập địa chỉ máy chủ backend hoặc chọn nhanh:',
                style: TextStyle(fontSize: 13, color: AppColors.slate600),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Địa chỉ máy chủ (URL)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.cloud_done_outlined, size: 14, color: AppColors.primary),
                    label: const Text('Render Deploy (Mặc định)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    onPressed: () => controller.text = AppConfig.defaultProductionUrl,
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.flash_on, size: 14, color: AppColors.slate600),
                    label: const Text('Ngrok (Dự phòng)', style: TextStyle(fontSize: 12)),
                    onPressed: () => controller.text = AppConfig.fallbackNgrokUrl,
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.usb, size: 14, color: AppColors.slate600),
                    label: const Text('ADB USB (127.0.0.1)', style: TextStyle(fontSize: 12)),
                    onPressed: () => controller.text = 'http://127.0.0.1:8080',
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.phone_android, size: 14, color: AppColors.slate600),
                    label: const Text('Emulator (10.0.2.2)', style: TextStyle(fontSize: 12)),
                    onPressed: () => controller.text = 'http://10.0.2.2:8080',
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () async {
                final url = controller.text.trim();
                if (url.isNotEmpty) {
                  await AppConfig.setCustomBaseUrl(url);
                  ApiClient().updateBaseUrl(AppConfig.baseUrl);
                  ref.read(policyRepositoryProvider).clearCache();
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }
                  if (mounted) {
                    setState(() {
                      _activePolicy = null;
                      _acceptedTerms = false;
                      _showTermsError = false;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Đã cập nhật máy chủ: ${AppConfig.baseUrl}'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    await _prefetchPolicy(forceRefresh: true);
                  }
                }
              },
              child: const Text('Lưu'),
            ),
          ],
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(
        const Duration(milliseconds: 300),
        controller.dispose,
      );
    });
  }

  Future<PolicyVersionModel?> _prefetchPolicy({bool forceRefresh = false}) async {
    try {
      final policy = await ref
          .read(policyRepositoryProvider)
          .getCurrentPolicy(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() => _activePolicy = policy);
      }
      return policy;
    } catch (_) {
      return null;
    }
  }

  void _submit() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    if (!_acceptedTerms) {
      setState(() => _showTermsError = true);
    }
    if (!formValid || !_acceptedTerms) return;

    final policy = _activePolicy ?? await _prefetchPolicy(forceRefresh: true);
    if (policy == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Không thể tải phiên bản Điều khoản sử dụng hiện hành. Vui lòng thử lại.',
            ),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final success = await ref.read(authProvider.notifier).login(
          _emailController.text,
          _passwordController.text,
          acceptTerms: true,
          acceptedPolicyVersionId: policy.id,
        );
    if (success && mounted) {
      setState(() {
        _acceptedTerms = false;
        _showTermsError = false;
      });
      context.go('/dashboard');
    } else if (mounted) {
      final err = ref.read(authProvider).errorMessage;
      if (err != null && err.toLowerCase().contains('chính sách')) {
        await _prefetchPolicy(forceRefresh: true);
        if (mounted) {
          setState(() => _acceptedTerms = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: GestureDetector(
                      onLongPress: _showServerUrlDialog,
                      child: Container(
                        width: 96,
                        height: 96,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFAF8F5),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: AppColors.slate200,
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Image.asset(
                            'assets/images/logo.png',
                            width: 76,
                            height: 76,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Container(
                              color: AppColors.primary,
                              child: const Icon(
                                Icons.verified_user_rounded,
                                color: Colors.white,
                                size: 44,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_outlined,
                            size: 14,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'ĐÃ XÁC THỰC',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                              color: AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'SecondLife Kỹ Thuật Viên',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                      color: AppColors.slate900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Hệ thống kiểm định kỹ thuật & cấp tem niêm phong',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppColors.slate500,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Container(
                      width: 48,
                      height: 3,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        gradient: const LinearGradient(
                          colors: [AppColors.primary, AppColors.secondary],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  if (auth.errorMessage != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: AppColors.failRedLight,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.failRed.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.failRed, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              auth.errorMessage!,
                              style: const TextStyle(color: AppColors.failRed, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Email
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Tài khoản Kỹ thuật viên (Email)',
                      prefixIcon: Icon(Icons.badge_outlined, color: AppColors.primary),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Vui lòng nhập email kỹ thuật viên';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Password
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Mật khẩu',
                      prefixIcon: const Icon(Icons.lock_outline, color: AppColors.primary),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility_off : Icons.visibility,
                          color: AppColors.slate400,
                        ),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'Vui lòng nhập mật khẩu';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Policy Acceptance Checkbox (default unchecked)
                  PolicyConsentCheckbox(
                    value: _acceptedTerms,
                    onChanged: (v) => setState(() {
                      _acceptedTerms = v;
                      if (v) _showTermsError = false;
                    }),
                    onOpenPolicy: () => context.push(
                      '/terms-of-service',
                      extra: _activePolicy,
                    ),
                    prefixText: 'Tôi xác nhận đã đọc và đồng ý với ',
                    linkText: 'Điều khoản sử dụng và Quy chế hoạt động',
                    suffixText: _activePolicy != null
                        ? ' hiện hành của SecondLife (Phiên bản ${_activePolicy!.version}).'
                        : ' hiện hành của SecondLife.',
                    errorText: _showTermsError && !_acceptedTerms
                        ? 'Bạn cần xác nhận đồng ý với Điều khoản sử dụng và Quy chế hoạt động hiện hành của SecondLife.'
                        : null,
                  ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: auth.isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: auth.isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.login_rounded, size: 20),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'ĐĂNG NHẬP VÀO CA TRỰC',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                  ),

                  if (kDebugMode) ...[
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: () {
                        _emailController.text = 'inspector@secondlife.com';
                        _passwordController.text = '123456';
                      },
                      icon: const Icon(Icons.touch_app, size: 18),
                      label: const Text(
                        'Điền mẫu tài khoản kỹ thuật viên thử nghiệm',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.slate700,
                        side: const BorderSide(color: AppColors.slate200),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                  ],

                  if (kDebugMode) ...[
                    const SizedBox(height: 16),
                    // Backend URL config button (debug only; long-press logo in release)
                    Center(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: _showServerUrlDialog,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.slate100,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.slate200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.dns_outlined, size: 14, color: AppColors.slate600),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 210),
                                child: Text(
                                  'Máy chủ: ${AppConfig.baseUrl}',
                                  style: const TextStyle(fontSize: 11, color: AppColors.slate600, fontWeight: FontWeight.w500),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.edit_outlined, size: 12, color: AppColors.slate400),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.slate100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.security, size: 16, color: AppColors.primary),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Bảo mật theo tiêu chuẩn Trung tâm kiểm định SecondLife',
                            style: TextStyle(fontSize: 12, color: AppColors.slate600, fontWeight: FontWeight.w500),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
