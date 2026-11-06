import 'package:flutter/material.dart';

import '../theme/brand.dart';
import '../theme/tokens.dart';

/// Permukaan "hero" berwarna varian dengan gradien radial yang sama seperti
/// splash KasirPro — dipakai kartu ringkasan Beranda & Laporan.
class HeroSurface extends StatelessWidget {
  const HeroSurface({super.key, required this.child, this.padding = const EdgeInsets.all(Space.xl - 2)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.lg),
        gradient: RadialGradient(
          center: const Alignment(-0.4, -0.6),
          radius: 1.3,
          colors: dark ? const [Color(0xFF1E3A8A), Color(0xFF172554)] : const [Brand.color, Brand.colorDeep],
        ),
      ),
      child: child,
    );
  }
}
