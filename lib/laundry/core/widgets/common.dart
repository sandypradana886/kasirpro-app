import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_palette.dart';
import '../theme/tokens.dart';

// ---------------------------------------------------------------------------
// Feedback
// ---------------------------------------------------------------------------

void showSnack(BuildContext context, String message, {bool error = false, SnackBarAction? action}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Row(
      children: [
        Icon(error ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: error ? const Color(0xFFFCA5A5) : const Color(0xFF93C5FD), size: 20),
        const SizedBox(width: Space.m),
        Expanded(child: Text(message)),
      ],
    ),
    action: action,
    duration: Duration(milliseconds: error ? 3500 : 2200),
  ));
}

/// Dialog konfirmasi untuk tindakan berisiko.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Ya, lanjutkan',
  String cancelLabel = 'Batal',
  bool destructive = false,
  IconData? icon,
}) async {
  final palette = context.palette;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: icon == null
          ? null
          : CircleAvatar(
              radius: 26,
              backgroundColor: destructive ? palette.dangerSoft : palette.warningSoft,
              child: Icon(icon, color: destructive ? palette.danger : palette.warning, size: 28),
            ),
      title: Text(title, textAlign: icon == null ? TextAlign.start : TextAlign.center),
      content: Text(message, textAlign: icon == null ? TextAlign.start : TextAlign.center),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
      actionsPadding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.l),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(cancelLabel)),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: palette.danger) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Dialog input teks (mis. alasan pembatalan). null = dibatalkan.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? message,
  String hint = '',
  String initial = '',
  String confirmLabel = 'Simpan',
  bool destructive = false,
  List<String> suggestions = const [],
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(title),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) ...[Text(message), const SizedBox(height: Space.m)],
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: hint),
              onChanged: (_) => setState(() {}),
            ),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: Space.m),
              Wrap(
                spacing: Space.s,
                runSpacing: Space.s,
                children: [
                  for (final s in suggestions)
                    ActionChip(
                      label: Text(s),
                      onPressed: () => setState(() => controller.text = s),
                    ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            style: destructive ? FilledButton.styleFrom(backgroundColor: ctx.palette.danger) : null,
            onPressed: controller.text.trim().isEmpty ? null : () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// States
// ---------------------------------------------------------------------------

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? Space.l : Space.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 56 : 80,
              height: compact ? 56 : 80,
              decoration: BoxDecoration(
                color: context.colors.primaryContainer,
                borderRadius: BorderRadius.circular(Radii.xl),
              ),
              child: Icon(icon, size: compact ? 28 : 40, color: context.colors.onPrimaryContainer),
            ),
            SizedBox(height: compact ? Space.m : Space.l),
            Text(title, style: context.text.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: Space.xs),
            Text(message,
                style: context.text.bodyMedium?.copyWith(color: context.palette.muted), textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Space.l),
              FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_rounded,
      title: 'Data gagal dimuat',
      message: 'Coba muat ulang. Bila masih gagal, tutup lalu buka kembali aplikasi.\n($error)',
      actionLabel: onRetry == null ? null : 'Coba lagi',
      onAction: onRetry,
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label});
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 3)),
          if (label != null) ...[
            const SizedBox(height: Space.m),
            Text(label!, style: TextStyle(color: context.palette.muted)),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Building blocks
// ---------------------------------------------------------------------------

/// Kartu datar bergaris tepi tipis — gaya kartu sistem logo KasirPro
/// (putih, garis #E6E3DC, sudut 20).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(Space.l), this.onTap, this.color});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        side: BorderSide(color: context.palette.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction, this.trailing});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s),
      child: Row(
        children: [
          Expanded(
              child: Text(title,
                  style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2))),
          if (trailing != null) trailing!,
          if (actionLabel != null) TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

enum Tone { success, warning, danger, info, neutral }

/// Label status kecil (Selesai, Dibatalkan, Stok menipis, QRIS, ...).
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, this.tone = Tone.neutral, this.icon});

  final String label;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg) = switch (tone) {
      Tone.success => (p.successSoft, p.success),
      Tone.warning => (p.warningSoft, p.warning),
      Tone.danger => (p.dangerSoft, p.danger),
      Tone.info => (p.infoSoft, p.info),
      Tone.neutral => (context.colors.surfaceContainerHigh, p.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
          Text(label, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Avatar inisial berwarna — untuk pelanggan dan layanan.
class InitialAvatar extends StatelessWidget {
  const InitialAvatar({super.key, required this.name, this.color, this.size = 44, this.icon});

  final String name;
  final int? color;
  final double size;

  /// Bila diisi, ikon ditampilkan sebagai ganti inisial.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final base = Color(color ?? 0xFF2563EB);
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && RegExp(r'[A-Za-z]').hasMatch(w[0]))
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: base.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(size * 0.3)),
      child: icon != null
          ? Icon(icon, color: base, size: size * 0.5)
          : Text(
              initials.isEmpty ? '?' : initials,
              style: TextStyle(color: base, fontWeight: FontWeight.w800, fontSize: size * 0.34),
            ),
    );
  }
}

/// Warna avatar yang stabil untuk sebuah nama.
int colorForName(String name) {
  var h = 0;
  for (final c in name.toLowerCase().codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return kCategoryColors[h % kCategoryColors.length];
}

/// Tombol +/− dengan area sentuh 44dp dan getaran ringan.
class QtyStepper extends StatelessWidget {
  const QtyStepper({super.key, required this.label, required this.onMinus, required this.onPlus, this.onTapLabel});

  final String label;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback? onTapLabel;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, VoidCallback onTap, String tooltip) => SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            tooltip: tooltip,
            onPressed: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            icon: Icon(icon, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: context.colors.surfaceContainer,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.sm + 2)),
            ),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(Icons.remove_rounded, onMinus, 'Kurangi'),
        InkWell(
          onTap: onTapLabel,
          borderRadius: BorderRadius.circular(Radii.sm),
          child: Container(
            constraints: const BoxConstraints(minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            alignment: Alignment.center,
            child: Text(label, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
        ),
        btn(Icons.add_rounded, onPlus, 'Tambah'),
      ],
    );
  }
}

/// Animasi angka berubah (total, omzet) — micro-interaction ringan.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount({super.key, required this.value, required this.format, this.style});

  final int value;
  final String Function(int) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(format(v.round()), style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

/// Baris label–nilai untuk ringkasan (subtotal, diskon, total).
class AmountRow extends StatelessWidget {
  const AmountRow({super.key, required this.label, required this.value, this.emphasize = false, this.valueColor});

  final String label;
  final String value;
  final bool emphasize;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final style = emphasize ? context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800) : context.text.bodyLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: emphasize ? context.text.titleMedium : style?.copyWith(color: context.palette.muted)),
          ),
          Text(value,
              style: style?.copyWith(color: valueColor, fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Segmented pilihan sederhana berbasis chip (lebih mudah disentuh daripada dropdown).
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips(
      {super.key,
      required this.options,
      required this.selected,
      required this.labelOf,
      required this.onSelected,
      this.iconOf});

  final List<T> options;
  final T selected;
  final String Function(T) labelOf;
  final IconData Function(T)? iconOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.s,
      runSpacing: Space.s,
      children: [
        for (final o in options)
          ChoiceChip(
            avatar: iconOf == null ? null : Icon(iconOf!(o), size: 18),
            label: Text(labelOf(o)),
            selected: o == selected,
            onSelected: (_) => onSelected(o),
          ),
      ],
    );
  }
}
