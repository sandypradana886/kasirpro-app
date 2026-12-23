import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'brand.dart';

/// Tahap logo saat splash. Nilai awal (semua 1) = logo utuh seperti ikon.
class MarkStage {
  const MarkStage({this.paper = 1, this.letter = 1, this.coin = 1, this.coinTurn = 0, this.coinLift = 0});

  /// Kertas berjalan: 0 = struk lama masih utuh, 1 = struk baru sudah di tempatnya.
  final double paper;

  /// Goresan huruf K.
  final double letter;

  /// Koin muncul (boleh sedikit di atas 1 agar memantul).
  final double coin;

  /// Putaran koin: 1 = satu putaran penuh.
  final double coinTurn;

  /// Tinggi lompatan koin, satuan kanvas 108.
  final double coinLift;
}

/// Simbol KasirPro digambar langsung dengan Canvas (tajam di semua ukuran,
/// tanpa file gambar/paket SVG). Geometri sama persis dengan brand/gen.py.
///
/// [color] = warna latar/brand (dipakai juga untuk "memotong" huruf K).
class BrandMark extends StatelessWidget {
  const BrandMark(
      {super.key, required this.size, this.color, this.tile = true, this.tileColor, this.stage = const MarkStage()});

  final double size;
  final Color? color;

  /// true = dengan kotak membulat (seperti ikon aplikasi).
  final bool tile;

  /// Warna kotak; default = [color].
  final Color? tileColor;

  final MarkStage stage;

  @override
  Widget build(BuildContext context) {
    final c = color ?? BrandConfig.current.primary;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _MarkPainter(cut: c, tile: tile ? (tileColor ?? c) : null, stage: stage)),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.cut, this.tile, required this.stage});

  final Color cut;
  final Color? tile;
  final MarkStage stage;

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
    // Selama kertas berjalan, struk lama keluar ke bawah dan yang baru menyusul.
    const travel = bottom + 6 - top;
    void sheet(double offset, double letter) {
      canvas
        ..save()
        ..translate(0, offset)
        ..drawPath(receipt, Paint()..color = Colors.white);
      _letter(canvas, letter);
      canvas.restore();
    }

    if (stage.paper < 1) {
      canvas
        ..save()
        ..clipRect(const Rect.fromLTRB(left, top, right, _slotBottom));
      sheet(travel * stage.paper, 1);
      sheet(travel * (stage.paper - 1), stage.letter);
      canvas.restore();
    } else {
      sheet(0, stage.letter);
    }

    // Koin
    if (stage.coin <= 0) return;
    canvas.translate(76.5, 28);
    canvas.drawCircle(Offset.zero, 10.5 * stage.coin, Paint()..color = tile ?? cut);
    canvas.translate(0, -stage.coinLift);
    // Koin berputar pada sumbu tegaknya; tidak pernah setipis garis.
    final turn = math.cos(stage.coinTurn * 2 * math.pi).abs();
    canvas.scale(stage.coin * math.max(0.12, turn), stage.coin);
    const coinCenter = Offset.zero;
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

  /// Tepi bawah kotak, tempat struk lama menghilang.
  static const _slotBottom = 97.0;

  void _letter(Canvas canvas, double progress) {
    final cutPaint = Paint()..color = cut;
    final stem = (progress / 0.5).clamp(0.0, 1.0);
    if (stem > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(42, 36, 7.5, 7.5 + 26.5 * stem), const Radius.circular(3.75)),
        cutPaint,
      );
    }
    final stroke = Paint()
      ..color = cut
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final arms = ((progress - 0.5) / 0.5).clamp(0.0, 1.0);
    if (arms > 0) {
      canvas.drawPath(
        Path()
          ..moveTo(50.5, 53)
          ..lineTo(50.5 + 11 * arms, 53 - 13.5 * arms)
          ..moveTo(50.5, 53)
          ..lineTo(50.5 + 13 * arms, 53 + 16.5 * arms),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.cut != cut || old.tile != tile || old.stage != stage;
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
