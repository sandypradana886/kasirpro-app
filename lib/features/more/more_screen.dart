import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/print/printer_settings_screen.dart';

import '../../app/business_switch.dart';
import '../../core/ads/ad_free_tile.dart';
import '../../core/ads/ads.dart';
import '../../core/legal.dart';
import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/brand/brand.dart';
import '../../core/brand/brand_mark.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';

const appVersion = '1.0.0';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.watch(settingsProvider);
    final palette = context.palette;

    Widget group(String title, List<Widget> tiles) => Padding(
          padding: const EdgeInsets.only(bottom: Space.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
            ],
          ),
        );

    ListTile tile(IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Lainnya')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xxl),
        children: [
          AppCard(
            onTap: () => context.push(Routes.settings),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: palette.hero, borderRadius: BorderRadius.circular(Radii.md)),
                  child: Icon(biz.icon, color: palette.onHero, size: 28),
                ),
                const SizedBox(width: Space.l),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(store.storeName, style: context.text.titleMedium),
                      Text(store.address.isEmpty ? 'Lengkapi alamat & nomor telepon' : store.address,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: palette.muted)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
          const SizedBox(height: Space.m),
          _BusinessSwitchCard(),
          const SizedBox(height: Space.xl),
          group('Transaksi & stok', [
            tile(Icons.receipt_long_outlined, 'Riwayat transaksi', 'Cari, lihat struk, batalkan',
                () => context.push(Routes.sales)),
            tile(Icons.swap_vert_rounded, 'Riwayat stok', 'Stok masuk, keluar, opname',
                () => context.push(Routes.stock)),
            tile(Icons.category_outlined, 'Kategori ${biz.itemNoun}', 'Tambah, ubah, hapus kategori',
                () => context.push(Routes.categories)),
          ]),
          group(biz.storeTitle, [
            if (biz.hasStaff)
              tile(Icons.groups_outlined, '${biz.staffTitle} & komisi', 'Daftar ${biz.staffLower}, persen komisi jasa',
                  () => context.push(Routes.staff)),
            tile(Icons.settings_outlined, 'Pengaturan', 'Profil ${biz.storeNoun}, pajak, struk, tema',
                () => context.push(Routes.settings)),
            tile(Icons.print_outlined, 'Printer struk', 'Printer thermal Bluetooth 58/80 mm, cetak otomatis',
                () => PrinterSettingsScreen.open(context)),
            tile(Icons.cloud_sync_outlined, 'Akun & data', 'Masuk akun, sinkron antar-HP, file backup, hapus data',
                () => context.push(Routes.backup)),
          ]),
          group('Tentang', [
            const AdFreeTile(),
            ValueListenableBuilder<bool>(
              valueListenable: Ads.privacyOptionsRequired,
              builder: (_, required, __) => required
                  ? tile(Icons.privacy_tip_outlined, 'Privasi iklan', 'Atur persetujuan iklan yang dipersonalisasi',
                      Ads.showPrivacyOptions)
                  : const SizedBox.shrink(),
            ),
            tile(Icons.policy_outlined, 'Kebijakan privasi', 'Data tersimpan di HP; iklan dari Google AdMob',
                () => openPrivacyPolicy(context)),
            ListTile(
              leading: const BrandMark(size: 32),
              title: const Text('KasirPro', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('Versi $appVersion · mode ${biz.title}'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'KasirPro',
                applicationVersion: appVersion,
                applicationIcon: const BrandMark(size: 56),
                applicationLegalese: 'Aplikasi kasir offline untuk UMKM.\n© ${BrandConfig.maker}',
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Kartu jenis usaha aktif + tombol ganti.
class _BusinessSwitchCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = biz.brand.primary;
    return AppCard(
      onTap: () => BusinessSwitch.open(context),
      color: Color.alphaBlend(c.withValues(alpha: 0.07), context.colors.surface),
      child: Row(
        children: [
          Icon(Icons.swap_horiz_rounded, color: c),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mode ${biz.title}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('Ganti jenis usaha — data tiap usaha tersimpan terpisah',
                    style: TextStyle(color: context.palette.muted, fontSize: 12.5)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: c),
        ],
      ),
    );
  }
}
