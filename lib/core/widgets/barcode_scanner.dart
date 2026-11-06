import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Hasil satu kali pindai dalam mode beruntun: pesan untuk kasir dan
/// apakah kode berhasil diproses.
class ScanFeedback {
  const ScanFeedback(this.message, {this.ok = true});
  final String message;
  final bool ok;
}

/// Membuka kamera dan mengembalikan satu kode barcode, atau null bila batal.
Future<String?> scanBarcode(BuildContext context, {String title = 'Pindai barcode'}) {
  return Navigator.of(context, rootNavigator: true).push<String>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BarcodeScannerScreen(title: title),
  ));
}

/// Membuka kamera dalam mode beruntun: setiap kode diteruskan ke [onCode]
/// dan kamera tetap terbuka sampai kasir menekan Selesai.
Future<void> scanBarcodesContinuous(
  BuildContext context, {
  required Future<ScanFeedback> Function(String code) onCode,
  String title = 'Pindai ke keranjang',
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => BarcodeScannerScreen(title: title, onCode: onCode),
  ));
}

class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key, required this.title, this.onCode});

  final String title;

  /// Null → layar ditutup dan mengembalikan kode pertama yang terbaca.
  final Future<ScanFeedback> Function(String code)? onCode;

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.code93,
      BarcodeFormat.itf2of5,
      BarcodeFormat.codabar,
      BarcodeFormat.qrCode,
    ],
  );

  /// Kode yang sama tidak diproses ulang selama jeda ini, supaya satu barang
  /// yang masih di depan kamera tidak masuk keranjang berkali-kali.
  static const _repeatGap = Duration(milliseconds: 1500);

  String? _lastCode;
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  bool _done = false;
  ScanFeedback? _feedback;
  int _count = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy || _done) return;
    final code = capture.barcodes
        .map((b) => b.rawValue?.trim())
        .firstWhere((v) => v != null && v.isNotEmpty, orElse: () => null);
    if (code == null) return;

    final now = DateTime.now();
    if (code == _lastCode && now.difference(_lastAt) < _repeatGap) return;
    _lastCode = code;
    _lastAt = now;

    final onCode = widget.onCode;
    if (onCode == null) {
      _done = true;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(code);
      return;
    }

    _busy = true;
    try {
      final result = await onCode(code);
      if (!mounted) return;
      if (result.ok) {
        HapticFeedback.lightImpact();
        SystemSound.play(SystemSoundType.click);
        _count++;
      } else {
        HapticFeedback.heavyImpact();
      }
      setState(() => _feedback = result);
    } finally {
      _lastAt = DateTime.now();
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final continuous = widget.onCode != null;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (context, state, _) {
              if (state.torchState == TorchState.unavailable) return const SizedBox.shrink();
              final on = state.torchState == TorchState.on;
              return IconButton(
                tooltip: on ? 'Matikan senter' : 'Nyalakan senter',
                onPressed: () => _controller.toggleTorch(),
                icon: Icon(on ? Icons.flash_on_rounded : Icons.flash_off_rounded),
              );
            },
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth * 0.8;
        final h = w * 0.55;
        final window = Rect.fromCenter(
          center: Offset(box.maxWidth / 2, box.maxHeight * 0.42),
          width: w,
          height: h,
        );
        return Stack(
          children: [
            MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              scanWindow: window,
              errorBuilder: (context, error) => _ScannerError(error: error),
            ),
            CustomPaint(size: Size.infinite, painter: _WindowPainter(window)),
            Positioned(
              left: 24,
              right: 24,
              top: window.bottom + 20,
              child: const Text(
                'Arahkan garis barcode ke dalam kotak',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ),
            if (continuous)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16 + MediaQuery.paddingOf(context).bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: _feedback == null
                          ? const SizedBox(height: 0)
                          : Container(
                              key: ValueKey('${_feedback!.message}$_count${_feedback!.ok}'),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: _feedback!.ok ? const Color(0xFF047857) : const Color(0xFFD9432F),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(children: [
                                Icon(
                                  _feedback!.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _feedback!.message,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ]),
                            ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: scheme.primary),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.check_rounded),
                        label: Text(_count == 0 ? 'Selesai' : 'Selesai · $_count barang dipindai'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }
}

class _WindowPainter extends CustomPainter {
  _WindowPainter(this.window);
  final Rect window;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(window, const Radius.circular(16));
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(shade, Paint()..color = Colors.black54);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
    final y = window.center.dy;
    canvas.drawLine(
      Offset(window.left + 16, y),
      Offset(window.right - 16, y),
      Paint()
        ..strokeWidth = 2
        ..color = const Color(0xFFEF4444),
    );
  }

  @override
  bool shouldRepaint(_WindowPainter old) => old.window != window;
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error});
  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, color: Colors.white70, size: 48),
              const SizedBox(height: 16),
              Text(
                denied ? 'Izin kamera ditolak' : 'Kamera tidak dapat dibuka',
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                denied
                    ? 'Izinkan akses kamera untuk KasirPro di Pengaturan HP, lalu coba lagi.'
                    : 'Tutup aplikasi lain yang memakai kamera, lalu coba lagi.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
