import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/business_switch.dart';
import '../../core/business/business.dart';
import '../../core/sync/cloud_backup_card.dart';
import '../../core/sync/cloud_sync.dart';
import '../../core/sync/google_drive.dart';
import '../../data/db/app_database.dart';
import '../../data/db/demo_seeder.dart';
import '../../laundry/data/db/app_database.dart' as laundry;
import 'setup.dart';

/// Pemasangan baru: masuk Google → pilih usaha yang ada di akun → data diambil
/// → buka aplikasi. Wizard & data contoh dilewati.
abstract final class CloudRestoreFlow {
  static Future<void> run(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String m) {
      if (m.isNotEmpty) messenger.showSnackBar(SnackBar(content: Text(m)));
    }

    _progress(context, 'Menghubungkan ke Google…');
    Map<String, DateTime> found;
    try {
      await GoogleAccount.signIn();
      found = await CloudSync.remoteBusinesses();
    } catch (e) {
      if (context.mounted) Navigator.of(context).pop();
      say(cloudErrorText(e));
      return;
    }
    if (!context.mounted) return;
    Navigator.of(context).pop();
    final options = [
      for (final t in BusinessType.values)
        if (found[t.name] != null) (t, found[t.name]!),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (options.isEmpty) {
      // Akun baru: usaha yang dipilih setelah ini langsung tersambung.
      await (await SharedPreferences.getInstance()).setBool('cloud_backup_on', true);
      say('Sudah masuk sebagai ${GoogleAccount.email.value ?? ''}. Akun ini masih kosong, silakan pilih jenis usaha.');
      return;
    }
    final type = await showModalBottomSheet<BusinessType>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Pilih usaha yang dibuka', style: Theme.of(c).textTheme.titleLarge),
          ),
          for (final (t, time) in options)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: Businesses.of(t).brand.primary,
                child: Icon(Businesses.of(t).icon, color: Colors.white, size: 20),
              ),
              title: Text(Businesses.of(t).title),
              subtitle: Text('Terakhir disinkronkan ${DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(time)}'),
              onTap: () => Navigator.pop(c, t),
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
    if (type == null || !context.mounted) return;
    _progress(context, 'Mengambil data dari akun…');
    try {
      await _restore(type);
    } catch (e) {
      if (context.mounted) Navigator.of(context).pop();
      say(cloudErrorText(e));
      return;
    }
    // BusinessSwitch.choose memuat ulang aplikasi; dialog ikut hilang.
    await BusinessSwitch.choose(type);
  }

  static Future<void> _restore(BusinessType type) async {
    final prefs = await SharedPreferences.getInstance();
    Biz.current = Businesses.of(type);
    if (type == BusinessType.laundry) {
      final db = await laundry.AppDatabase.open();
      try {
        await CloudSync.joinInto(db.db, SyncSpecs.laundry, prefs);
      } finally {
        await db.db.close();
      }
      await prefs.setBool('laundry_seeded_v1', true);
      await prefs.setBool(Setup.laundrySkipDemoKey, true);
      await prefs.setBool('laundry_demo_active', false);
    } else {
      final db = await AppDatabase.open();
      try {
        await CloudSync.joinInto(db.db, SyncSpecs.pos(type.name), prefs);
      } finally {
        await db.db.close();
      }
      await prefs.setBool(DemoSeeder.seededKey, true);
      await prefs.setBool(DemoSeeder.demoActiveKey, false);
    }
    await Setup.markDone(prefs, type);
    await prefs.setBool('cloud_backup_on', true);
  }

  static void _progress(BuildContext context, String label) => showDialog<void>(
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
      );
}
