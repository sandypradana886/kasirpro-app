import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/print/printer_settings_screen.dart';

import '../../../app/business_switch.dart';
import '../../../core/ads/ad_free_tile.dart';
import '../../../core/ads/ads.dart';
import '../../../core/legal.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/brand.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/kasirpro_logo.dart';
import '../../data/repositories/order_repository.dart';

const appVersion = '1.0.0';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(settingsProvider);
    final palette = context.palette;

    Widget group(String title, List<Widget> tiles) => Padding(
          padding: const EdgeInsets.only(bottom: Space.l),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(left: Space.xs, bottom: Space.s),
              child: Text(title, style: context.text.titleSmall?.copyWith(color: palette.muted)),
            ),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const Divider(indent: 56),
                  tiles[i],
                ],
              ]),
            ),
          ]),
        );

    ListTile tile(IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );

    void openOrders(OrderFilter f) {
      ref.read(ordersFilterProvider.notifier).set(f);
      context.go(Routes.orders);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Lainnya')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xxl),
        children: [
          AppCard(
            onTap: () => context.push(Routes.settings),
            child: Row(children: [
              const KasirProIcon(size: 52),
              const SizedBox(width: Space.l),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(store.storeName, style: context.text.titleMedium),
                  Text(store.address.isEmpty ? 'Lengkapi alamat & nomor WhatsApp' : store.address,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: palette.muted)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
          const SizedBox(height: Space.xl),
          group('Usaha', [
            tile(Icons.price_change_outlined, 'Layanan & harga', 'Kiloan, satuan, karpet, durasi, minimal kg',
                () => context.push(Routes.services)),
            tile(Icons.receipt_long_outlined, 'Pengeluaran', 'Deterjen, listrik, gaji, sewa',
                () => context.push(Routes.expenses)),
            tile(Icons.history_rounded, 'Riwayat semua nota', 'Termasuk yang sudah diambil & dibatalkan',
                () => openOrders(OrderFilter.all)),
            tile(Icons.account_balance_wallet_outlined, 'Nota belum lunas', 'Daftar piutang pelanggan',
                () => openOrders(OrderFilter.unpaid)),
          ]),
          group('Pengaturan', [
            tile(Icons.settings_outlined, 'Pengaturan', 'Profil, nota, kilat/express, parfum, tema',
                () => context.push(Routes.settings)),
            tile(Icons.print_outlined, 'Printer struk', 'Printer thermal Bluetooth 58/80 mm, cetak otomatis',
                () => PrinterSettingsScreen.open(context)),
            tile(Icons.cloud_sync_outlined, 'Akun & data', 'Masuk akun, sinkron antar-HP, file backup, hapus data',
                () => context.push(Routes.backup)),
            tile(Icons.swap_horiz_rounded, 'Ganti jenis usaha', 'Mode Laundry · data tiap usaha tersimpan terpisah',
                () => BusinessSwitch.open(context)),
            const AdFreeTile(),
            ValueListenableBuilder<bool>(
              valueListenable: Ads.privacyOptionsRequired,
              builder: (_, required, __) => required
                  ? tile(Icons.privacy_tip_outlined, 'Privasi iklan', 'Atur persetujuan iklan', Ads.showPrivacyOptions)
                  : const SizedBox.shrink(),
            ),
            tile(Icons.policy_outlined, 'Kebijakan privasi', 'Data tersimpan di HP; iklan dari Google AdMob',
                () => openPrivacyPolicy(context)),
          ]),
          AppCard(
            onTap: () => showAboutDialog(
              context: context,
              applicationName: Brand.appName,
              applicationVersion: appVersion,
              applicationIcon: const KasirProIcon(size: 48),
              applicationLegalese: 'Aplikasi kasir offline untuk usaha laundry kiloan & satuan.\n'
                  'Bagian dari keluarga ${Brand.family} · ${Brand.maker}.',
            ),
            child: Column(children: [
              const KasirProLockup(iconSize: 56, fontSize: 26),
              const SizedBox(height: Space.m),
              Text('Versi $appVersion · data tersimpan di HP ini',
                  style: TextStyle(color: palette.muted, fontSize: 13)),
              Text('by ${Brand.maker}', style: TextStyle(color: palette.muted, fontSize: 12)),
            ]),
          ),
        ],
      ),
    );
  }
}
