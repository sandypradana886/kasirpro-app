import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/repositories/report_repository.dart';
import '../theme/app_palette.dart';
import '../theme/tokens.dart';
import '../utils/formatters.dart';

/// Grafik batang ringan tanpa dependency tambahan.
/// Ketuk batang untuk melihat nilai persisnya.
class SalesBarChart extends StatefulWidget {
  const SalesBarChart({
    super.key,
    required this.points,
    this.height = 170,
    this.highlightLast = true,
    this.emptyLabel = 'Belum ada data pada periode ini',
  });

  final String emptyLabel;

  final List<SeriesPoint> points;
  final double height;

  /// Sorot batang terakhir (mis. "hari ini") dengan warna penuh.
  final bool highlightLast;

  @override
  State<SalesBarChart> createState() => _SalesBarChartState();
}

class _SalesBarChartState extends State<SalesBarChart> {
  int? _selected;

  @override
  void didUpdateWidget(covariant SalesBarChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.points.length != widget.points.length) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final maxValue = points.fold<int>(0, (a, p) => math.max(a, p.value));
    final palette = context.palette;
    final primary = context.colors.primary;
    final selectedIndex = _selected;
    final showEvery = points.length <= 8 ? 1 : (points.length <= 16 ? 2 : (points.length / 7).ceil());

    final info = selectedIndex == null
        ? (maxValue == 0 ? widget.emptyLabel : 'Ketuk batang untuk melihat detail')
        : '${points[selectedIndex].detail} · ${rupiah(points[selectedIndex].value)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            info,
            key: ValueKey(info),
            style: context.text.bodySmall?.copyWith(
              color: selectedIndex == null ? palette.muted : context.colors.onSurface,
              fontWeight: selectedIndex == null ? FontWeight.w400 : FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: Space.m),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(builder: (context, c) {
            final gap = points.length > 20 ? 3.0 : 6.0;
            final barWidth = math.max(4.0, (c.maxWidth - gap * (points.length - 1)) / points.length);
            const labelH = 20.0;
            final chartH = c.maxHeight - labelH;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < points.length; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  SizedBox(
                    width: barWidth,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selected = _selected == i ? null : i);
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: maxValue == 0 ? 0 : points[i].value / maxValue),
                            duration: Duration(milliseconds: 380 + i * 18),
                            curve: Curves.easeOutCubic,
                            builder: (_, f, __) {
                              final isSel = selectedIndex == i;
                              final isLast = widget.highlightLast && i == points.length - 1;
                              final color = isSel || (selectedIndex == null && isLast)
                                  ? primary
                                  : primary.withValues(alpha: selectedIndex == null ? 0.32 : 0.18);
                              return Container(
                                height: math.max(3, f * (chartH - 4)),
                                decoration: BoxDecoration(
                                  color: points[i].value == 0 ? palette.line : color,
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(math.min(6, barWidth / 2))),
                                ),
                              );
                            },
                          ),
                          SizedBox(
                            height: labelH,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: (i % showEvery == 0 || i == points.length - 1)
                                  ? Text(
                                      points[i].label,
                                      maxLines: 1,
                                      overflow: TextOverflow.visible,
                                      softWrap: false,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: selectedIndex == i ? context.colors.onSurface : palette.muted,
                                        fontWeight: selectedIndex == i ? FontWeight.w700 : FontWeight.w500,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            );
          }),
        ),
      ],
    );
  }
}
