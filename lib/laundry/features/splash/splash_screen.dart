import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/brand.dart';
import '../../core/widgets/kasirpro_logo.dart';

/// Ukuran & warna ikon splash — sama persis dengan splash sistem Android
/// (`drawable/launch_background.xml` + `splash_logo.png`), sehingga
/// perpindahan dari splash sistem ke splash animasi mulus tanpa kedipan.
const double kSplashIconSize = 104;
const Color kSplashIconColor = Color(0xFF4A7FEF);

/// Splash animasi KasirPro (±1,4 detik): logo memantul, koin berkilau,
/// lalu nama muncul. Titik terus berdenyut bila penyiapan data lebih lama
/// (pembukaan pertama mengisi data contoh).
class BrandSplash extends StatefulWidget {
  const BrandSplash({super.key, this.slow = false});

  /// true = penyiapan data memakan waktu; tampilkan keterangan.
  final bool slow;

  @override
  State<BrandSplash> createState() => _BrandSplashState();
}

class _BrandSplashState extends State<BrandSplash> with TickerProviderStateMixin {
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  late final _dots = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  // Logo sudah tampil sejak frame pertama (melanjutkan splash sistem), lalu
  // memantul kecil — bukan muncul dari kosong.
  late final _logo = CurvedAnimation(parent: _intro, curve: const Interval(0, 0.45, curve: Curves.elasticOut));
  late final _shine = CurvedAnimation(parent: _intro, curve: const Interval(0.35, 0.7, curve: Curves.easeInOut));
  late final _name = CurvedAnimation(parent: _intro, curve: const Interval(0.4, 0.8, curve: Curves.easeOutCubic));

  @override
  void dispose() {
    _intro.dispose();
    _dots.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.16),
          radius: 0.9,
          colors: [Brand.color, Brand.colorDeep],
        ),
      ),
      // Splash tampil sebelum MaterialApp ada: tetapkan gaya teks dasar agar
      // tidak memakai gaya "error" (garis bawah kuning) bawaan Flutter.
      child: DefaultTextStyle(
        style: const TextStyle(fontFamily: 'Poppins', color: Colors.white, decoration: TextDecoration.none),
        child: LayoutBuilder(
          builder: (context, box) {
            final centerY = box.maxHeight / 2;
            return Stack(
              children: [
                // Ikon tepat di tengah layar, seperti splash sistem.
                Positioned(
                  left: 0,
                  right: 0,
                  top: centerY - kSplashIconSize / 2,
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _intro,
                      builder: (_, __) => Transform.scale(
                        scale: 0.9 + 0.1 * _logo.value,
                        child: KasirProIcon(
                          size: kSplashIconSize,
                          color: kSplashIconColor,
                          coinShine: _shine.value,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: centerY + kSplashIconSize / 2 + 22,
                  child: Column(
                    children: [
                      AnimatedBuilder(
                        animation: _name,
                        builder: (_, child) => Opacity(
                          opacity: _name.value,
                          child: Transform.translate(offset: Offset(0, 12 * (1 - _name.value)), child: child),
                        ),
                        child: const KasirProWordmark(
                          fontSize: 30,
                          color: Colors.white,
                          variantColor: Color(0xFFDCE7FD),
                          spacedVariant: true,
                          crossAxisAlignment: CrossAxisAlignment.center,
                        ),
                      ),
                      const SizedBox(height: 34),
                      AnimatedBuilder(
                        animation: _dots,
                        builder: (_, __) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < 3; i++)
                              Transform.translate(
                                offset: Offset(0, -6 * math.max(0, math.sin((_dots.value - i * 0.18) * 2 * math.pi))),
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.symmetric(horizontal: 4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    // Titik tengah = koin amber.
                                    color: i == 1 ? Brand.coin : Colors.white.withValues(alpha: 0.85),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      AnimatedOpacity(
                        opacity: widget.slow ? 1 : 0,
                        duration: const Duration(milliseconds: 300),
                        child: const Padding(
                          padding: EdgeInsets.only(top: 18),
                          child: Text('Menyiapkan data…', style: TextStyle(color: Color(0xFFDCE7FD), fontSize: 13)),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 22 + MediaQuery.paddingOf(context).bottom,
                  child: const Text(
                    'by ${Brand.maker}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFDCE7FD), fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
