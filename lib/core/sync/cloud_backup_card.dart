import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart';

import 'cloud_sync.dart';
import 'google_drive.dart';

String _when(DateTime t) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final hm = DateFormat('HH:mm').format(t);
  if (day == today) return 'hari ini $hm';
  if (day == today.subtract(const Duration(days: 1))) return 'kemarin $hm';
  return DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(t);
}

String cloudErrorText(Object e) {
  if (e is GoogleSignInException) {
    return switch (e.code) {
      GoogleSignInExceptionCode.canceled => '',
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Login Google belum dikonfigurasi untuk aplikasi ini.',
      _ => 'Login Google gagal. Periksa internet lalu coba lagi.',
    };
  }
  if (e is DriveException) {
    if (e.full) return 'Google Drive Anda penuh. Kosongkan sebagian lalu coba lagi.';
    return e.unauthorized
        ? 'Izin Google Drive belum diberikan. Coba lagi dan centang izin Google Drive.'
        : 'Google Drive sedang bermasalah (${e.status}).';
  }
  if (e is StateError) return e.message;
  return 'Tidak dapat terhubung. Periksa internet lalu coba lagi.';
}

Future<bool> _confirm(BuildContext context, String title, String message, String ok) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
        ],
      ),
    ) ??
    false;

void _say(BuildContext context, String message) {
  if (message.isNotEmpty) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
}

/// Menampilkan [label] sampai [task] selesai. Kesalahan ditampilkan sebagai pesan.
Future<bool> _withProgress(BuildContext context, String label, Future<void> Function() task) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  var open = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(width: 20),
          Expanded(child: Text(label)),
        ]),
      ),
    ),
  ).whenComplete(() => open = false);
  Object? error;
  try {
    await task();
  } catch (e) {
    debugPrint('Akun: $e');
    error = e;
  }
  // Bila aplikasi dimuat ulang, dialognya sudah ikut hilang.
  if (open && navigator.mounted) navigator.pop();
  if (error != null && context.mounted) _say(context, cloudErrorText(error));
  return error == null;
}

/// Masuk akun Google lalu menyambungkan usaha yang sedang dibuka.
Future<void> signInAndConnect(BuildContext context) async {
  final ok = await _withProgress(context, 'Menghubungkan ke Google…', () async {
    await GoogleAccount.signIn();
    await CloudSync.instance.enable();
  });
  if (ok && context.mounted) await connectBusiness(context);
}

/// Menentukan nasib data di HP ini, lalu menyambungkannya ke akun.
Future<void> connectBusiness(BuildContext context) async {
  final sync = CloudSync.instance;
  if (sync.linked) {
    await sync.sync(interactive: true);
    return;
  }
  JoinInfo? info;
  final ok = await _withProgress(context, 'Memeriksa data di akun…', () async {
    info = await sync.joinInfo(interactive: true);
  });
  if (!ok || !context.mounted) return;
  final i = info!;

  var mode = SyncJoin.merge;
  var clearDemo = false;
  if (i.remote && (i.demo || !i.local)) {
    if (i.demo) {
      final go = await _confirm(context, 'Ambil data dari akun?',
          'Data contoh di HP ini akan diganti dengan data usaha di akun Anda.', 'Ambil data');
      if (!go) return;
    }
    mode = SyncJoin.replace;
  } else if (i.remote) {
    final picked = await _choose(
      context,
      'Akun ini sudah punya data',
      const [
        (
          'merge',
          Icons.merge_rounded,
          'Gabungkan',
          'Data HP ini dan data akun disatukan. Untuk barang yang sama, harga dan stok mengikuti data akun.'
        ),
        ('replace', Icons.cloud_download_outlined, 'Pakai data akun saja', 'Data di HP ini diganti dan tidak bisa dikembalikan.'),
      ],
    );
    if (picked == null) return;
    if (picked == 'replace') mode = SyncJoin.replace;
  } else if (i.demo) {
    final picked = await _choose(
      context,
      'HP ini masih berisi data contoh',
      const [
        ('clear', Icons.cleaning_services_outlined, 'Hapus data contoh', 'Mulai dari kosong, lalu sinkron. Semua transaksi percobaan ikut terhapus.'),
        ('keep', Icons.inventory_2_outlined, 'Tetap pakai', 'Data contoh ikut tampil di semua HP Anda.'),
      ],
    );
    if (picked == null) return;
    clearDemo = picked == 'clear';
  }
  if (!context.mounted) return;
  // Setelah berhasil, aplikasi dimuat ulang dengan data gabungan.
  await _withProgress(context, 'Menyamakan data…', () => sync.join(mode, clearDemo: clearDemo));
}

Future<String?> _choose(BuildContext context, String title, List<(String, IconData, String, String)> options) =>
    showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(title, style: Theme.of(c).textTheme.titleLarge),
          ),
          for (final (value, icon, label, detail) in options)
            ListTile(
              leading: Icon(icon),
              title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(detail),
              onTap: () => Navigator.pop(c, value),
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );

/// Kartu akun & sinkron di layar Akun & data.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key});

  Future<void> _signOut(BuildContext context) async {
    final sync = CloudSync.instance;
    final waiting = sync.status.value.pending;
    final ok = await _confirm(
      context,
      'Keluar dari akun?',
      'Data tetap ada di HP ini, tetapi tidak lagi disamakan dengan HP lain.'
          '${waiting > 0 ? ' $waiting perubahan belum terkirim dan baru dikirim setelah Anda masuk lagi.' : ''}',
      'Keluar',
    );
    if (!ok || !context.mounted) return;
    await _withProgress(context, 'Keluar…', () async {
      await sync.disable();
      await GoogleAccount.signOut();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sync = CloudSync.instance;
    return ValueListenableBuilder<String?>(
      valueListenable: GoogleAccount.email,
      builder: (context, email, _) => ValueListenableBuilder<SyncStatus>(
        valueListenable: sync.status,
        builder: (context, st, _) => AccountPanel(
          available: GoogleAccount.configured,
          email: sync.enabled ? email : null,
          status: st,
          onSignIn: () => signInAndConnect(context),
          onSync: () => connectBusiness(context),
          onSignOut: () => _signOut(context),
        ),
      ),
    );
  }
}

/// Tampilan murni dari [AccountCard], tanpa ketergantungan ke Google.
class AccountPanel extends StatelessWidget {
  const AccountPanel({
    super.key,
    required this.available,
    required this.email,
    required this.status,
    required this.onSignIn,
    required this.onSync,
    required this.onSignOut,
  });

  final bool available;
  final String? email;
  final SyncStatus status;
  final VoidCallback onSignIn, onSync, onSignOut;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final st = status;
    final running = st.state == SyncState.running;
    final problem = st.state == SyncState.error || st.state == SyncState.needsAuth;

    final (IconData icon, Color color, String line) = switch (st.state) {
      SyncState.running => (Icons.sync_rounded, scheme.primary, 'Menyamakan data…'),
      SyncState.needsJoin => (Icons.link_rounded, scheme.tertiary, 'Usaha ini belum tersambung ke akun'),
      SyncState.error || SyncState.needsAuth => (Icons.cloud_off_rounded, scheme.error, st.message ?? 'Sinkron tertunda'),
      _ when st.pending > 0 => (Icons.cloud_upload_outlined, scheme.primary, '${st.pending} perubahan menunggu dikirim'),
      _ => (
          Icons.cloud_done_rounded,
          scheme.primary,
          st.lastSync == null ? 'Tersambung' : 'Terakhir disinkronkan ${_when(st.lastSync!)}'
        ),
    };

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.cloud_sync_rounded, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(child: Text('Akun & sinkron', style: text.titleMedium)),
            if (email != null) TextButton(onPressed: running ? null : onSignOut, child: const Text('Keluar')),
          ]),
          const SizedBox(height: 8),
          if (!available)
            Text('Login belum tersedia di versi aplikasi ini.', style: muted)
          else if (email == null) ...[
            Text(
              'Masuk dengan akun Google yang sama di beberapa HP, maka produk, stok, dan transaksinya '
              'disamakan otomatis. Tetap bisa jualan tanpa internet. Data disimpan di Google Drive Anda sendiri.',
              style: muted,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                  onPressed: onSignIn, icon: const Icon(Icons.login_rounded), label: const Text('Masuk dengan Google')),
            ),
          ] else ...[
            Text(email!, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text(line, style: problem ? TextStyle(color: scheme.error) : muted)),
            ]),
            if (st.others.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.devices_rounded, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(child: Text('HP lain: ${st.others.join(', ')}', style: muted)),
              ]),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonal(
                onPressed: running ? null : onSync,
                child: Text(switch (st.state) {
                  SyncState.needsJoin => 'Sambungkan usaha ini',
                  SyncState.needsAuth => 'Setujui izin lagi',
                  _ => 'Sinkronkan sekarang',
                }),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Pemberitahuan di beranda, hanya bila pengguna perlu melakukan sesuatu.
class CloudSyncBanner extends StatelessWidget {
  const CloudSyncBanner({super.key, this.padding = EdgeInsets.zero});
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: CloudSync.instance.status,
      builder: (context, st, _) {
        final join = st.state == SyncState.needsJoin;
        if (!join && st.state != SyncState.needsAuth) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        return Padding(
          padding: padding,
          child: Material(
            color: scheme.tertiaryContainer,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => connectBusiness(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(children: [
                  Icon(join ? Icons.link_rounded : Icons.cloud_off_rounded, color: scheme.onTertiaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      join
                          ? 'Usaha ini belum disinkronkan dengan akun Anda. Ketuk untuk menyambungkan.'
                          : 'Sinkron berhenti. Ketuk untuk menyetujui izin Google Drive lagi.',
                      style: TextStyle(color: scheme.onTertiaryContainer, fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: scheme.onTertiaryContainer),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
