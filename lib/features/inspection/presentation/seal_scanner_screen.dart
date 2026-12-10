import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../core/theme/app_colors.dart';

class SealScannerScreen extends ConsumerStatefulWidget {
  final bool isActive;
  const SealScannerScreen({super.key, this.isActive = true});

  @override
  ConsumerState<SealScannerScreen> createState() => _SealScannerScreenState();
}

class _SealScannerScreenState extends ConsumerState<SealScannerScreen> {
  late final MobileScannerController _scannerController;
  bool _isTorchOn = false;
  bool _isScanned = false;
  final TextEditingController _manualInputController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
      autoStart: widget.isActive,
    );
  }

  @override
  void didUpdateWidget(covariant SealScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        _isScanned = false;
        _scannerController.start();
      } else {
        _scannerController.stop();
      }
    }
  }

  @override
  void dispose() {
    _scannerController.dispose();
    _manualInputController.dispose();
    super.dispose();
  }

  void _handleBarcode(BarcodeCapture capture) {
    if (_isScanned) return;
    final List<Barcode> barcodes = capture.barcodes;
    for (final barcode in barcodes) {
      final code = barcode.rawValue;
      if (code != null && code.isNotEmpty) {
        _isScanned = true;
        _processSealCode(code);
        break;
      }
    }
  }

  Future<void> _processSealCode(String rawCode) async {
    String cleanCode = rawCode.trim();
    if (cleanCode.contains('/seal/')) {
      cleanCode = cleanCode.split('/seal/').last;
    }
    cleanCode = cleanCode
        .split('?')
        .first
        .split('#')
        .first
        .replaceAll(RegExp(r'/+$'), '')
        .trim();

    if (cleanCode.isEmpty) {
      if (mounted) {
        setState(() => _isScanned = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vui lòng nhập hoặc quét mã tem niêm phong hợp lệ.'),
          ),
        );
      }
      return;
    }

    if (Navigator.canPop(context)) {
      Navigator.pop(context, cleanCode);
    } else {
      await context.push('/seal-verification', extra: cleanCode);
      if (mounted) {
        setState(() => _isScanned = false);
      }
    }
  }

  void _showManualInputDialog() {
    _manualInputController.clear();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Row(
          children: [
            Icon(Icons.keyboard_outlined, color: AppColors.primary),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Nhập Mã Tem Thủ Công',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhập số Serial / Mã tem in trên nhãn niêm phong bảo mật SecondLife:',
              style: TextStyle(fontSize: 13, color: AppColors.slate600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _manualInputController,
              decoration: const InputDecoration(
                labelText: 'Mã Tem (VD: SL-SEAL-8924-A1)',
                prefixIcon: Icon(Icons.qr_code, color: AppColors.secondary),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('HỦY'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _processSealCode(_manualInputController.text);
            },
            child: const Text('TRA CỨU TEM'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'Quét Tem Niêm Phong SecondLife',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: Icon(
              _isTorchOn ? Icons.flash_on : Icons.flash_off,
              color: _isTorchOn ? Colors.amber : Colors.white,
            ),
            onPressed: () {
              _scannerController.toggleTorch();
              setState(() => _isTorchOn = !_isTorchOn);
            },
          ),
          IconButton(
            icon: const Icon(Icons.cameraswitch, color: Colors.white),
            onPressed: () => _scannerController.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _scannerController,
            onDetect: _handleBarcode,
            errorBuilder: (context, error) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.camera_alt_outlined, color: Colors.white54, size: 64),
                      const SizedBox(height: 16),
                      const Text(
                        'Không thể mở camera trên thiết bị',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Vui lòng cấp quyền truy cập camera hoặc nhập trực tiếp mã tem niêm phong để kiểm tra xác thực.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: _showManualInputDialog,
                        icon: const Icon(Icons.keyboard),
                        label: const Text('Nhập Mã Tem Thủ Công'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.primaryLight, width: 2.5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.center,
                    child: Container(
                      height: 2,
                      width: 240,
                      color: AppColors.amber.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),

          Positioned(
            bottom: 30,
            left: 20,
            right: 20,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Căn chỉnh mã QR hoặc Barcode trên tem niêm phong vào khung hình',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _showManualInputDialog,
                  icon: const Icon(Icons.edit_note, size: 18),
                  label: const Text('Nhập mã tem thủ công'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.slate800,
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.slate600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
