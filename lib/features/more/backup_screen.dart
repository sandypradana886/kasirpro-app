import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/business/business.dart';
import '../../core/sync/cloud_backup_card.dart';
import '../../core/sync/cloud_sync.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/db/app_database.dart';
import '../pos/cart_controller.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() task) async {
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backup() => _run(() async {
        final file = await ref.read(backupRepositoryProvider).export(ref.read(settingsProvider));
        await Share.shareXFiles([XFile(file.path, mimeType: 'application/json')],
            subject: 'Backup KasirPro ${biz.title}', text: 'Simpan file ini di Google Drive atau kirim ke WhatsApp sendiri.');
      });

  Future<void> _restore() => _run(() async {
        final picked = await FilePicker.platform.pickFiles(type: FileType.any);
        final path = picked?.files.single.path;
        if (path == null) return;
        final repo = ref.read(backupRepositoryProvider);
        final preview = await repo.inspect(File(path));
        if (!mounted) return;
        final ok = await confirmAction(
          context,
          title: 'Pulihkan dari backup?',
          message: 'Backup ${preview.exportedAt == null ? '' : 'tanggal ${dateTimeText(preview.exportedAt!)} '}'
              'berisi ${preview.productCount} ${biz.itemNoun} dan ${preview.saleCount} transaksi.\n\n'
              'SEMUA data di HP ini akan diganti dengan isi backup.${CloudSync.instance.linked ? ' Semua HP lain di akun ini ikut berubah.' : ''}',
          confirmLabel: 'Pulihkan',
          destructive: true,
          icon: Icons.settings_backup_restore_rounded,
        );
        if (!ok) return;
        final settings = await repo.restore(preview);
        await ref.read(settingsProvider.notifier).save(settings);
        await ref.read(demoActiveProvider.notifier).set(false);
        ref.read(cartProvider.notifier).clear();
        ref.read(dataVersionProvider.notifier).bump();
        if (mounted) showSnack(context, 'Data berhasil dipulihkan');
      });

  Future<void> _wipe() async {
    final ok = await confirmAction(
      context,
      title: 'Hapus semua data?',
      message: 'Semua ${biz.itemNoun}, kategori, transaksi, dan riwayat stok ${biz.title} akan dihapus permanen. '
          'Buat backup dulu bila masih diperlukan. Pengaturan ${biz.storeNoun} tidak ikut terhapus.${CloudSync.instance.linked ? '\n\nData di SEMUA HP yang masuk akun ini ikut terhapus.' : ''}',
      confirmLabel: 'Hapus semua',
      destructive: true,
      icon: Icons.delete_forever_rounded,
    );
    if (!ok || !mounted) return;
    final typed = await promptText(
      context,
      title: 'Konfirmasi sekali lagi',
      message: 'Ketik HAPUS untuk melanjutkan.',
      hint: 'HAPUS',
      confirmLabel: 'Hapus permanen',
      destructive: true,
    );
    if (typed?.toUpperCase() != 'HAPUS') return;
    await _run(() async {
      final db = ref.read(databaseProvider).db;
      await db.transaction((txn) => AppDatabase.wipe(txn));
      await ref.read(demoActiveProvider.notifier).set(false);
      ref.read(cartProvider.notifier).clear();
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) showSnack(context, 'Semua data dihapus. ${biz.storeTitle} siap dipakai dari nol.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final demo = ref.watch(demoActiveProvider);

    Widget action({
      required IconData icon,
      required String title,
      required String body,
      required String button,
      required VoidCallback onPressed,
      bool danger = false,
    }) =>
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, color: danger ? palette.danger : context.colors.primary),
                const SizedBox(width: Space.m),
                Text(title, style: context.text.titleMedium),
              ]),
              const SizedBox(height: Space.s),
              Text(body, style: TextStyle(color: palette.muted)),
              const SizedBox(height: Space.m),
              SizedBox(
                width: double.infinity,
                child: danger
                    ? OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: palette.danger, side: BorderSide(color: palette.danger)),
                        onPressed: _busy ? null : onPressed,
                        child: Text(button),
                      )
                    : FilledButton.tonal(onPressed: _busy ? null : onPressed, child: Text(button)),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Akun & data')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(Space.page),
            children: [
              Container(
                padding: const EdgeInsets.all(Space.m),
                decoration: BoxDecoration(color: palette.warningSoft, borderRadius: BorderRadius.circular(Radii.md)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.phone_android_rounded, color: palette.warning),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: Text(
                      'Data tersimpan di HP ini. Agar tidak hilang saat HP rusak, hilang, atau ganti HP, '
                      'masuk dengan akun Google atau buat file backup rutin.',
                      style: TextStyle(color: palette.warning, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: Space.l),
              const AccountCard(),
              const SizedBox(height: Space.m),
              action(
                icon: Icons.cloud_upload_outlined,
                title: 'Backup ke file',
                body: 'Simpan seluruh data ke satu file .json, lalu kirim ke Google Drive, email, atau WhatsApp. '
                    'Foto ${biz.itemNoun} tidak ikut tersimpan.',
                button: 'Buat & bagikan backup',
                onPressed: _backup,
              ),
              const SizedBox(height: Space.m),
              action(
                icon: Icons.settings_backup_restore_rounded,
                title: 'Pulihkan backup',
                body: 'Pilih file backup KasirPro ${biz.title}. Data ${biz.title} di HP ini akan diganti seluruhnya.',
                button: 'Pilih file backup',
                onPressed: _restore,
              ),
              const SizedBox(height: Space.m),
              action(
                icon: Icons.delete_forever_outlined,
                title: demo ? 'Hapus data contoh' : 'Hapus semua data',
                body: demo
                    ? 'Saat ini aplikasi berisi data contoh. Hapus untuk mulai mencatat ${biz.storeNoun} Anda sendiri.'
                    : 'Mengosongkan ${biz.itemNoun}, kategori, transaksi, dan riwayat stok.',
                button: demo ? 'Hapus data contoh' : 'Hapus semua data',
                onPressed: _wipe,
                danger: true,
              ),
            ],
          ),
          if (_busy) const ColoredBox(color: Color(0x33000000), child: LoadingState(label: 'Memproses data…')),
        ],
      ),
    );
  }
}
