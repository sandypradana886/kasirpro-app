import 'package:flutter/material.dart';

import 'brand.dart';
import 'brand_mark.dart';

/// Splash animasi KasirPro. Warna latar sama dengan splash native Android,
/// sehingga perpindahan dari splash sistem ke splash ini tidak berkedip.
class BrandSplash extends StatefulWidget {
  const BrandSplash({super.key, required this.brand, this.errorMessage, this.onRetry});

  final BrandConfig brand;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  State<BrandSplash> createState() => _BrandSplashState();
}

class _BrandSplashState extends State<BrandSplash> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward();

  late final Animation<double> _mark =
      CurvedAnimation(parent: _c, curve: const Interval(0, 0.6, curve: Curves.elasticOut));
  late final Animation<double> _coin =
      CurvedAnimation(parent: _c, curve: const Interval(0.35, 0.75, curve: Curves.easeOutBack));
  late final Animation<double> _text =
      CurvedAnimation(parent: _c, curve: const Interval(0.4, 1, curve: Curves.easeOutCubic));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.brand;
    final size = MediaQuery.sizeOf(context);
    final markSize = (size.shortestSide * 0.3).clamp(96.0, 150.0);

    return ColoredBox(
      color: b.primary,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 1.1,
            colors: [b.primary, b.primaryDark],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _c,
                      builder: (_, __) => Transform.scale(
                        scale: 0.6 + 0.4 * _mark.value,
                        child: Opacity(
                          opacity: _mark.value.clamp(0.0, 1.0),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              BrandMark(
                                size: markSize,
                                color: b.primary,
                                tileColor: Color.alphaBlend(Colors.white.withValues(alpha: 0.14), b.primary),
                              ),
                              // Kilau koin kecil saat muncul
                              Positioned(
                                right: markSize * 0.135,
                                top: markSize * 0.095,
                                child: Transform.scale(
                                  scale: 1 + 0.6 * (1 - _coin.value),
                                  child: Opacity(
                                    opacity: (1 - _coin.value) * 0.6,
                                    child: Container(
                                      width: markSize * 0.22,
                                      height: markSize * 0.22,
                                      decoration: const BoxDecoration(
                                        color: BrandConfig.coin,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    FadeTransition(
                      opacity: _text,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(_text),
                        child: Column(
                          children: [
                            const Text.rich(
                              TextSpan(children: [
                                TextSpan(text: 'Kasir', style: TextStyle(fontWeight: FontWeight.w800)),
                                TextSpan(text: 'Pro', style: TextStyle(fontWeight: FontWeight.w400)),
                              ]),
                              style: TextStyle(color: Colors.white, fontSize: 34, letterSpacing: -0.8, height: 1.1),
                            ),
                            if (b.variant.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                b.variant.toUpperCase(),
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.82),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 3,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                    SizedBox(
                      height: 56,
                      child: widget.errorMessage == null
                          ? FadeTransition(opacity: _text, child: const _Dots())
                          : Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 32),
                              child: Column(children: [
                                Text(widget.errorMessage!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white, fontSize: 13)),
                              ]),
                            ),
                    ),
                    if (widget.errorMessage != null && widget.onRetry != null)
                      Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: widget.onRetry,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                            child: Text('Coba lagi',
                                style: TextStyle(color: b.primaryDark, fontWeight: FontWeight.w700, fontSize: 15)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: FadeTransition(
                  opacity: _text,
                  child: Text(
                    'by ${BrandConfig.maker}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6), fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tiga titik memantul — penanda sedang memuat.
class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 3; i++)
            Builder(builder: (_) {
              final t = ((_c.value - i * 0.18) % 1.0);
              final lift = t < 0.5 ? (t * 2) : (2 - t * 2);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Transform.translate(
                  offset: Offset(0, -6 * lift),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == 1 ? BrandConfig.coin : Colors.white.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
