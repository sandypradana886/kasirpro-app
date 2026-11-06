import 'package:flutter/material.dart';

import '../theme/brand.dart';

/// Simbol KasirPro, digambar dari geometri yang sama dengan sistem logo
/// (viewBox 108×108): struk dengan sobekan zig-zag, huruf K dari ruang
/// kosong, dan koin amber di pojok kanan atas.
class KasirProIcon extends StatelessWidget {
  const KasirProIcon({super.key, this.size = 48, this.color = Brand.color, this.tile = true, this.coinShine = 0});

  final double size;

  /// Warna varian (latar ubin & potongan huruf K).
  final Color color;

  /// true = ikon aplikasi (ubin bulat berwarna); false = simbol saja.
  final bool tile;

  /// 0–1: kilau koin untuk animasi splash.
  final double coinShine;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: KasirProPainter(color: color, tile: tile, coinShine: coinShine)),
      );
}

class KasirProPainter extends CustomPainter {
  KasirProPainter({required this.color, this.tile = true, this.coinShine = 0});

  final Color color;
  final bool tile;
  final double coinShine;

  static Path receiptPath() {
    final p = Path()
      ..moveTo(33, 32)
      ..quadraticBezierTo(33, 25, 40, 25)
      ..lineTo(68, 25)
      ..quadraticBezierTo(75, 25, 75, 32)
      ..lineTo(75, 80);
    // Sobekan zig-zag di bawah struk.
    const xs = [70.8, 66.6, 62.4, 58.2, 54.0, 49.8, 45.6, 41.4, 37.2, 33.0];
    for (var i = 0; i < xs.length; i++) {
      p.lineTo(xs[i], i.isEven ? 85 : 80);
    }
    return p..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 108;
    canvas.save();
    canvas.scale(s);
    final brand = Paint()..color = color;
    if (tile) {
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 108, 108), const Radius.circular(26)), brand);
      // Simbol diperbesar di dalam ubin, sama seperti transform di sistem logo.
      canvas.translate(-13.4, -12.6);
      canvas.scale(1.24);
    }
    canvas.drawPath(receiptPath(), Paint()..color = Colors.white);
    // Huruf K dipotong dari struk.
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(42, 36, 7.5, 34), const Radius.circular(3.75)), brand);
    final stroke = Paint()
      ..color = color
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
    // Koin amber.
    const c = Offset(76.5, 28);
    canvas.drawCircle(c, 10.5, brand);
    canvas.drawCircle(c, 8, Paint()..color = Brand.coin);
    canvas.drawCircle(
      c,
      4.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Brand.coinRing.withValues(alpha: 0.55),
    );
    if (coinShine > 0) {
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: 8)));
      final x = c.dx - 12 + 24 * coinShine;
      canvas.drawPath(
        Path()
          ..moveTo(x - 3, c.dy - 9)
          ..lineTo(x + 1, c.dy - 9)
          ..lineTo(x - 3, c.dy + 9)
          ..lineTo(x - 7, c.dy + 9)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: 0.75),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(KasirProPainter old) => old.color != color || old.tile != tile || old.coinShine != coinShine;
}

/// Wordmark "KasirPro": "Kasir" tebal + "Pro" regular, dengan nama varian
/// di bawahnya.
class KasirProWordmark extends StatelessWidget {
  const KasirProWordmark({
    super.key,
    this.fontSize = 24,
    this.color,
    this.variantColor,
    this.variant = Brand.variant,
    this.spacedVariant = false,
    this.crossAxisAlignment = CrossAxisAlignment.start,
  });

  final double fontSize;
  final Color? color;
  final Color? variantColor;
  final String? variant;

  /// true = "LAUNDRY" huruf kapital renggang (gaya splash).
  final bool spacedVariant;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: crossAxisAlignment,
      children: [
        Text.rich(
          const TextSpan(children: [
            TextSpan(text: 'Kasir', style: TextStyle(fontWeight: FontWeight.w800)),
            TextSpan(text: 'Pro', style: TextStyle(fontWeight: FontWeight.w400)),
          ]),
          style: TextStyle(
              fontFamily: 'Poppins', fontSize: fontSize, height: 1.05, letterSpacing: -fontSize * 0.02, color: ink),
        ),
        if (variant != null)
          Text(
            spacedVariant ? variant!.toUpperCase() : variant!,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: spacedVariant ? fontSize * 0.43 : fontSize * 0.54,
              fontWeight: FontWeight.w700,
              letterSpacing: spacedVariant ? fontSize * 0.1 : 0,
              height: 1.25,
              color: variantColor ?? Brand.colorDeep,
            ),
          ),
      ],
    );
  }
}

/// Logo horizontal: ikon + wordmark + varian.
class KasirProLockup extends StatelessWidget {
  const KasirProLockup({super.key, this.iconSize = 44, this.fontSize = 20, this.onDark = false});

  final double iconSize;
  final double fontSize;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KasirProIcon(size: iconSize),
          SizedBox(width: iconSize * 0.26),
          KasirProWordmark(
            fontSize: fontSize,
            color: onDark ? Colors.white : null,
            variantColor: onDark ? const Color(0xFFDBEAFE) : null,
          ),
        ],
      );
}
