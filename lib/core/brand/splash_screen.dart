import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'brand.dart';
import 'brand_mark.dart';

/// Ukuran kotak logo. Sama dengan `drawable/splash_mark.xml` di Android, jadi
/// splash sistem menyambung ke splash ini tanpa melompat.
const double kSplashMarkSize = 120;

/// Splash KasirPro (±1,3 detik): mulai dari logo utuh, koin terlempar selagi struk
/// baru tercetak, huruf K digoreskan, koin mendarat, lalu nama muncul. Mengetuk layar melempar koinnya lagi.
///
/// Dipakai semua jenis usaha. Bila splash digambar ulang di tengah jalan
/// (warna usaha baru diketahui, pindah ke modul Laundry), animasinya berlanjut,
/// tidak mengulang dari awal.
class BrandSplash extends StatefulWidget {
  const BrandSplash({super.key, required this.brand, this.message, this.errorMessage, this.onRetry});

  final BrandConfig brand;

  /// Keterangan kecil bila penyiapan data lama.
  final String? message;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  State<BrandSplash> createState() => _BrandSplashState();
}

class _BrandSplashState extends State<BrandSplash> with TickerProviderStateMixin {
  static const _length = Duration(milliseconds: 1300);
  static final _clock = Stopwatch();
  static int _alive = 0;

  late final _intro = AnimationController(vsync: this, duration: _length);
  late final _toss = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  late final _letter = CurvedAnimation(parent: _intro, curve: const Interval(0.42, 0.66, curve: Curves.easeInOut));
  late final _flight = CurvedAnimation(parent: _intro, curve: const Interval(0.06, 0.8));
  late final _text = CurvedAnimation(parent: _intro, curve: const Interval(0.6, 1, curve: Curves.easeOutCubic));

  bool _started = false;

  @override
  void initState() {
    super.initState();
    if (_alive++ == 0) {
      _clock
        ..reset()
        ..start();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _intro.value = 1;
    } else {
      _intro.forward(from: (_clock.elapsedMilliseconds / _length.inMilliseconds).clamp(0.0, 1.0));
    }
  }

  @override
  void dispose() {
    _alive--;
    _letter.dispose();
    _flight.dispose();
    _text.dispose();
    _intro.dispose();
    _toss.dispose();
    super.dispose();
  }

  void _tap() {
    if (_flight.value < 1 || _toss.isAnimating) return;
    HapticFeedback.lightImpact();
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _toss.forward(from: 0);
  }

  /// Splash Android berada di tengah seluruh layar, sedangkan tampilan ini bisa
  /// lebih pendek setinggi bilah navigasi. Samakan supaya logonya tidak bergeser.
  static double _systemCenter(BuildContext context, double height) {
    final view = View.maybeOf(context);
    if (view == null) return height / 2;
    final hidden = view.display.size.height / view.devicePixelRatio - height;
    return (hidden > 0 && hidden <= 64 ? height + hidden : height) / 2;
  }

  /// Kertas maju per baris seperti printer struk: lima sentakan pendek.
  double get _paper {
    const lines = 5;
    final t = ((_intro.value - 0.06) / 0.4).clamp(0.0, 1.0) * lines;
    final line = t.floor();
    return line >= lines ? 1 : (line + Curves.easeOutCubic.transform(math.min(1, (t - line) * 1.5))) / lines;
  }

  MarkStage get _stage => MarkStage(
        paper: _paper,
        letter: _letter.value,
        coinTurn: (_flight.value + Curves.easeOut.transform(_toss.value)) * 2,
        coinLift: 13 * (math.sin(math.pi * _flight.value) + math.sin(math.pi * _toss.value)),
      );

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: widget.brand.primary),
        duration: const Duration(milliseconds: 300),
        builder: (context, primary, _) => TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: widget.brand.primaryDark),
          duration: const Duration(milliseconds: 300),
          builder: (context, dark, _) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            child: AnimatedBuilder(
              animation: Listenable.merge([_intro, _toss]),
              builder: (context, _) => _frame(context, primary!, dark!),
            ),
          ),
        ),
      );

  Widget _frame(BuildContext context, Color primary, Color dark) {
    final b = widget.brand;
    final padding = MediaQuery.paddingOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 1.1,
          // Mulai dari warna rata, sama dengan splash sistem.
          colors: [primary, Color.lerp(primary, dark, _intro.value)!],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Logo tepat di tengah; naik hanya bila layarnya terlalu pendek.
          final below = widget.errorMessage == null ? 220.0 : 310.0;
          final center = math.min(_systemCenter(context, box.maxHeight), box.maxHeight - below - kSplashMarkSize / 2);
          return Stack(children: [
            Positioned(
              left: (box.maxWidth - kSplashMarkSize) / 2,
              top: math.max(0, center - kSplashMarkSize / 2),
              child: BrandMark(
                size: kSplashMarkSize,
                color: primary,
                tileColor: Color.alphaBlend(Colors.white.withValues(alpha: 0.14), primary),
                stage: _stage,
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              top: math.max(0, center - kSplashMarkSize / 2) + kSplashMarkSize + 24,
              child: Opacity(
                opacity: _text.value,
                child: Transform.translate(offset: Offset(0, 14 * (1 - _text.value)), child: _below(b)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 24 + padding.bottom,
              child: Opacity(
                opacity: _text.value,
                child: Text(
                  'by ${BrandConfig.maker}',
                  textAlign: TextAlign.center,
                  style:
                      TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }

  Widget _below(BrandConfig b) => Column(
        mainAxisSize: MainAxisSize.min,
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
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 3,
              ),
            ),
          ],
          const SizedBox(height: 32),
          if (widget.errorMessage == null) ...[
            const _Dots(),
            if (widget.message != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(widget.message!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13)),
              ),
          ] else ...[
            Text(widget.errorMessage!,
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
            if (widget.onRetry != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: widget.onRetry,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      child: Text('Coba lagi',
                          style: TextStyle(color: b.primaryDark, fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                  ),
                ),
              ),
          ],
        ],
      );
}

/// Tiga titik memantul — penanda sedang memuat.
class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ? _c.stop() : _c.repeat();
  }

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
