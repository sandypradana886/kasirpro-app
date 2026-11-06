import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/business_switch.dart';
import '../../core/brand/brand.dart';
import '../../core/brand/brand_mark.dart';
import '../../core/business/business.dart';
import '../../core/sync/google_drive.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import 'cloud_restore.dart';

/// Layar pilih jenis usaha. Muncul saat aplikasi pertama kali dibuka, dan
/// dari Lainnya → Ganti jenis usaha ([current] terisi).
class BusinessPickerScreen extends StatefulWidget {
  const BusinessPickerScreen({super.key, this.current});

  /// Jenis usaha yang sedang dipakai; null = pemasangan baru.
  final BusinessType? current;

  @override
  State<BusinessPickerScreen> createState() => _BusinessPickerScreenState();
}

class _BusinessPickerScreenState extends State<BusinessPickerScreen> {
  late BusinessType? _selected = widget.current;
  bool _busy = false;

  bool get _switching => widget.current != null;

  Future<void> _go() async {
    final t = _selected;
    if (t == null || _busy) return;
    if (t == widget.current) {
      Navigator.pop(context);
      return;
    }
    setState(() => _busy = true);
    HapticFeedback.mediumImpact();
    await BusinessSwitch.choose(t);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected == null ? null : Businesses.of(_selected!);
    final accent = selected?.brand.primary ?? BrandConfig.master.primary;
    final palette = context.palette;

    return Scaffold(
      appBar: _switching ? AppBar(title: const Text('Ganti jenis usaha')) : null,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            if (!_switching)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.xl, Space.page, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const BrandLockup(brand: BrandConfig.master, height: 44),
                      const SizedBox(height: Space.xl),
                      Text('Usaha Anda apa?', style: context.text.headlineSmall),
                      const SizedBox(height: Space.xs),
                      Text(
                        'Fitur, istilah, dan warna aplikasi menyesuaikan. Bisa diganti kapan saja.',
                        style: TextStyle(color: palette.muted),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 0),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    'Data setiap jenis usaha tersimpan terpisah — beralih bolak-balik tidak menghapus apa pun.',
                    style: TextStyle(color: palette.muted),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Space.page, Space.l, Space.page, Space.l),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 260,
                  mainAxisExtent: 196,
                  mainAxisSpacing: Space.m,
                  crossAxisSpacing: Space.m,
                ),
                delegate: SliverChildBuilderDelegate(
                  childCount: Businesses.all.length,
                  (_, i) {
                    final b = Businesses.all[i];
                    return _BusinessCard(
                      profile: b,
                      selected: _selected == b.type,
                      current: widget.current == b.type,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _selected = b.type);
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.m),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_switching && selected != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.s),
                  child: Text('Data contoh akan diisi agar bisa langsung dicoba.',
                      style: TextStyle(color: palette.muted, fontSize: 12.5)),
                ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    minimumSize: const Size(0, TouchSize.hero),
                  ),
                  onPressed: selected == null || _busy ? null : _go,
                  icon: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : Icon(selected?.icon ?? Icons.arrow_forward_rounded),
                  label: Text(selected == null
                      ? 'Pilih salah satu'
                      : _switching && selected.type == widget.current
                          ? 'Tetap ${selected.title}'
                          : _switching
                              ? 'Beralih ke ${selected.title}'
                              : 'Mulai sebagai ${selected.title}'),
                ),
              ),
              if (!_switching && GoogleAccount.configured)
                TextButton.icon(
                  onPressed: _busy ? null : () => CloudRestoreFlow.run(context),
                  icon: const Icon(Icons.cloud_download_outlined, size: 20),
                  label: const Text('Sudah pernah pakai? Pulihkan dari Google Drive'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusinessCard extends StatelessWidget {
  const _BusinessCard({required this.profile, required this.selected, required this.current, required this.onTap});

  final BusinessProfile profile;
  final bool selected;
  final bool current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = profile.brand.primary;
    final palette = context.palette;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selected ? Color.alphaBlend(c.withValues(alpha: 0.08), context.colors.surface) : context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: selected ? c : palette.line, width: selected ? 2 : 1),
        boxShadow: selected
            ? [BoxShadow(color: c.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))]
            : const [],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [c, profile.brand.primaryDark],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(profile.icon, color: Colors.white, size: 24),
                    ),
                    const Spacer(),
                    AnimatedScale(
                      scale: selected ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutBack,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: c,
                        child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.m),
                Text(profile.title, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Expanded(
                  child: Text(
                    profile.pitch,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.muted, fontSize: 12.5, height: 1.35),
                  ),
                ),
                if (current)
                  Text('Sedang dipakai', style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
