import 'package:flutter/material.dart';

import 'brand.dart';

/// Simbol KasirPro digambar langsung dengan Canvas (tajam di semua ukuran,
/// tanpa file gambar/paket SVG). Geometri sama persis dengan brand/gen.py.
///
/// [color] = warna latar/brand (dipakai juga untuk "memotong" huruf K).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size, this.color, this.tile = true, this.tileColor});

  final double size;
  final Color? color;

  /// true = dengan kotak membulat (seperti ikon aplikasi).
  final bool tile;

  /// Warna kotak; default = [color].
  final Color? tileColor;

  @override
  Widget build(BuildContext context) {
    final c = color ?? BrandConfig.current.primary;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _MarkPainter(cut: c, tile: tile ? (tileColor ?? c) : null)),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.cut, this.tile});

  final Color cut;
  final Color? tile;

  @override
  void paint(Canvas canvas, Size size) {
    // Kanvas desain 108x108
    final s = size.width / 108;
    canvas.scale(s);

    if (tile != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 108, 108), const Radius.circular(26)),
        Paint()..color = tile!,
      );
      // Simbol sedikit diperbesar di dalam kotak (sama dengan ikon launcher)
      canvas.translate(-13.4, -12.6);
      canvas.scale(1.24);
    }

    // Struk dengan sobekan zig-zag
    const left = 33.0, right = 75.0, top = 25.0, bottom = 80.0, r = 7.0;
    const teeth = 5;
    const w = (right - left) / teeth;
    final receipt = Path()
      ..moveTo(left, top + r)
      ..quadraticBezierTo(left, top, left + r, top)
      ..lineTo(right - r, top)
      ..quadraticBezierTo(right, top, right, top + r)
      ..lineTo(right, bottom);
    for (var i = teeth; i > 0; i--) {
      final xEnd = left + (i - 1) * w;
      receipt
        ..lineTo(xEnd + w / 2, bottom + 5)
        ..lineTo(xEnd, bottom);
    }
    receipt.close();
    canvas.drawPath(receipt, Paint()..color = Colors.white);

    // Huruf K
    final cutPaint = Paint()..color = cut;
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(42, 36, 7.5, 34), const Radius.circular(3.75)),
      cutPaint,
    );
    final stroke = Paint()
      ..color = cut
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(50.5, 53)
        ..lineTo(61.5, 39.5)
        ..moveTo(50.5, 53)
        ..lineTo(63.5, 69.5),
      stroke,
    );

    // Koin
    const coinCenter = Offset(76.5, 28);
    canvas.drawCircle(coinCenter, 10.5, Paint()..color = tile ?? cut);
    canvas.drawCircle(coinCenter, 8, Paint()..color = BrandConfig.coin);
    canvas.drawCircle(
      coinCenter,
      4.6,
      Paint()
        ..color = BrandConfig.coinDark.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.cut != cut || old.tile != tile;
}

/// Logo horizontal: simbol + "KasirPro" + nama varian.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, BrandConfig? brand, this.height = 48, this.onDark = false}) : _brand = brand;

  final BrandConfig? _brand;
  BrandConfig get brand => _brand ?? BrandConfig.current;
  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final text = onDark ? Colors.white : const Color(0xFF0F2B26);
    final sub = onDark ? Colors.white.withValues(alpha: 0.8) : brand.primaryDark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandMark(size: height, color: brand.primary),
        SizedBox(width: height * 0.28),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              const TextSpan(children: [
                TextSpan(text: 'Kasir', style: TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: 'Pro', style: TextStyle(fontWeight: FontWeight.w400)),
              ]),
              style: TextStyle(fontSize: height * 0.46, height: 1.05, color: text, letterSpacing: -0.5),
            ),
            if (brand.variant.isNotEmpty)
              Text(brand.variant,
                  style: TextStyle(fontSize: height * 0.27, fontWeight: FontWeight.w700, color: sub, height: 1.1)),
          ],
        ),
      ],
    );
  }
}
