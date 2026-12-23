import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'ads.dart';

/// Baris "Bebas iklan 24 jam" di menu Lainnya. Hadiah dan syaratnya dijelaskan
/// dulu, dan video hanya diputar setelah pengguna memilihnya (syarat AdMob).
class AdFreeTile extends StatelessWidget {
  const AdFreeTile({super.key});

  static String _until(DateTime t) => DateFormat('EEEE, HH.mm', 'id_ID').format(t);

  static Future<void> _offer(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.smart_display_outlined),
        title: const Text('Bebas iklan 24 jam'),
        content: const Text('Tonton 1 video iklan sampai selesai. Setelah itu, iklan di KasirPro hilang selama 24 jam.\n\n'
            'Kalau video ditutup sebelum selesai, iklan tetap tampil seperti biasa.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Nanti saja')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Tonton video')),
        ],
      ),
    );
    if (agreed != true || !context.mounted) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    var cancelled = false;
    final loading = showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: const Row(children: [
          SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3)),
          SizedBox(width: 16),
          Expanded(child: Text('Menyiapkan video…')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batalkan'))],
      ),
    ).then((_) => cancelled = true);
    final ad = await RewardedAds.load();
    if (cancelled) {
      ad?.dispose();
      return;
    }
    navigator.pop();
    await loading;

    final result = ad == null ? RewardResult.unavailable : await RewardedAds.show(ad);
    final until = Ads.adFreeUntil.value;
    messenger.showSnackBar(SnackBar(
      content: Text(switch (result) {
        RewardResult.earned when until != null => 'Bebas iklan aktif sampai ${_until(until)}.',
        RewardResult.earned || RewardResult.skipped => 'Video belum selesai, jadi bebas iklan belum aktif.',
        RewardResult.unavailable => 'Video belum tersedia. Periksa internet, lalu coba lagi.',
      }),
    ));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DateTime?>(
        valueListenable: Ads.adFreeUntil,
        builder: (context, until, _) => ListTile(
          leading: Icon(until == null ? Icons.smart_display_outlined : Icons.verified_outlined),
          title: const Text('Bebas iklan 24 jam', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(until == null ? 'Tonton 1 video iklan sampai selesai' : 'Aktif sampai ${_until(until)}'),
          trailing: until == null ? const Icon(Icons.chevron_right_rounded) : null,
          onTap: until == null ? () => _offer(context) : null,
        ),
      );
}
