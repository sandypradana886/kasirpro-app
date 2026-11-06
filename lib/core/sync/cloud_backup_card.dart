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
    return e.unauthorized ? 'Izin Google Drive ditolak.' : 'Google Drive sedang bermasalah (${e.status}).';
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

Future<void> confirmCloudRestore(BuildContext context) async {
  final ok = await _confirm(
    context,
    'Pulihkan dari Google Drive?',
    'Data usaha ini di HP ini akan diganti dengan backup terbaru di Google Drive. '
        'Perubahan di HP ini yang belum sempat dibackup akan hilang.',
    'Pulihkan',
  );
  if (!ok || !context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
          SizedBox(width: 20),
          Expanded(child: Text('Mengunduh & memulihkan data…')),
        ]),
      ),
    ),
  );
  try {
    await CloudSync.instance.restoreLatest(); // aplikasi dimuat ulang setelah ini
  } catch (e) {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    messenger?.showSnackBar(SnackBar(content: Text(cloudErrorText(e))));
  }
}

/// Kartu "Backup otomatis Google Drive" di layar Backup & data.
class CloudBackupCard extends StatefulWidget {
  const CloudBackupCard({super.key});

  @override
  State<CloudBackupCard> createState() => _CloudBackupCardState();
}

class _CloudBackupCardState extends State<CloudBackupCard> {
  bool _busy = false;
  final sync = CloudSync.instance;

  Future<void> _do(Future<void> Function() task) async {
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      final msg = cloudErrorText(e);
      if (mounted && msg.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() => _do(() async {
        await GoogleAccount.signIn();
        await sync.enable();
        await sync.sync(interactive: true);
      });

  Future<void> _signOut() async {
    final ok = await _confirm(context, 'Keluar dari akun Google?',
        'Backup otomatis berhenti. Backup yang sudah ada di Google Drive tetap tersimpan.', 'Keluar');
    if (!ok) return;
    await _do(() async {
      await sync.disable();
      await GoogleAccount.signOut();
    });
  }

  Future<void> _overwrite() async {
    final ok = await _confirm(
      context,
      'Pakai data HP ini?',
      'Backup dari HP lain di Google Drive akan diganti dengan data di HP ini.',
      'Ganti backup',
    );
    if (ok) await _do(sync.overwriteRemote);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final muted = scheme.onSurfaceVariant;
    return ValueListenableBuilder<String?>(
      valueListenable: GoogleAccount.email,
      builder: (context, email, _) => ValueListenableBuilder<SyncStatus>(
        valueListenable: sync.status,
        builder: (context, st, _) {
          final on = email != null && sync.enabled;
          final running = st.state == SyncState.running;
          return Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16), side: BorderSide(color: scheme.outlineVariant)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.cloud_sync_rounded, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Backup otomatis Google Drive', style: text.titleMedium)),
                  if (on)
                    PopupMenuButton<String>(
                      tooltip: 'Lainnya',
                      onSelected: (v) => v == 'out' ? _signOut() : null,
                      itemBuilder: (_) => const [PopupMenuItem(value: 'out', child: Text('Keluar akun Google'))],
                    ),
                ]),
                const SizedBox(height: 8),
                if (!GoogleAccount.configured)
                  Text('Belum tersedia di versi aplikasi ini.', style: TextStyle(color: muted))
                else if (!on) ...[
                  Text(
                    'Masuk dengan akun Google agar data otomatis dicadangkan ke Google Drive Anda: '
                    'saat aplikasi ditutup dan setiap 15 menit. Hanya data yang berubah yang dikirim, '
                    'jadi cepat dan hemat kuota. Ganti HP? Cukup masuk lagi dan pulihkan.',
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _signIn,
                      icon: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.login_rounded),
                      label: const Text('Masuk dengan Google'),
                    ),
                  ),
                ] else ...[
                  Text(email, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Row(children: [
                    if (running)
                      const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                      ),
                    Expanded(
                      child: Text(
                        running
                            ? 'Mencadangkan…'
                            : st.lastBackup == null
                                ? 'Belum pernah dicadangkan'
                                : 'Terakhir dicadangkan ${_when(st.lastBackup!)}'
                                    '${st.pending > 0 ? ' · ${st.pending} perubahan menunggu' : ''}',
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    ),
                  ]),
                  if (st.message != null && (st.state == SyncState.error || st.state == SyncState.needsAuth)) ...[
                    const SizedBox(height: 6),
                    Text(st.message!, style: TextStyle(color: scheme.error, fontSize: 13)),
                  ],
                  if (st.state == SyncState.remoteNewer) ...[
                    const SizedBox(height: 12),
                    _RemoteNewerBox(time: st.remoteTime, onUseMine: _busy ? null : _overwrite),
                  ],
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: _busy || running ? null : () => _do(() => sync.sync(interactive: true)),
                        child: const Text('Backup sekarang'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy || running ? null : () => confirmCloudRestore(context),
                        child: const Text('Pulihkan'),
                      ),
                    ),
                  ]),
                ],
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _RemoteNewerBox extends StatelessWidget {
  const _RemoteNewerBox({required this.time, this.onUseMine});
  final DateTime? time;
  final VoidCallback? onUseMine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'Ada backup lebih baru dari HP lain${time == null ? '' : ' (${_when(time!)})'}. '
          'Backup otomatis dijeda agar data tidak saling menimpa.',
          style: TextStyle(color: scheme.onTertiaryContainer, fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          FilledButton(onPressed: () => confirmCloudRestore(context), child: const Text('Pulihkan data itu')),
          TextButton(onPressed: onUseMine, child: const Text('Pakai data HP ini')),
        ]),
      ]),
    );
  }
}

/// Pemberitahuan kecil di beranda bila ada backup lebih baru dari HP lain,
/// atau izin Google Drive perlu disetujui lagi. Tidak tampil dalam keadaan normal.
class CloudSyncBanner extends StatelessWidget {
  const CloudSyncBanner({super.key, this.padding = EdgeInsets.zero});
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: CloudSync.instance.status,
      builder: (context, st, _) {
        if (st.state != SyncState.remoteNewer && st.state != SyncState.needsAuth) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final newer = st.state == SyncState.remoteNewer;
        return Padding(
          padding: padding,
          child: Material(
            color: scheme.tertiaryContainer,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: newer
                  ? () => confirmCloudRestore(context)
                  : () => CloudSync.instance.sync(interactive: true),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(children: [
                  Icon(newer ? Icons.cloud_download_rounded : Icons.cloud_off_rounded,
                      color: scheme.onTertiaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      newer
                          ? 'Ada data lebih baru di Google Drive${st.remoteTime == null ? '' : ' (${_when(st.remoteTime!)})'}. Ketuk untuk memulihkan.'
                          : 'Backup Google Drive berhenti. Ketuk untuk menyetujui izin lagi.',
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
