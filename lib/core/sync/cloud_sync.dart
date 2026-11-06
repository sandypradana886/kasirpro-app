import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'google_drive.dart';
import 'sync_engine.dart';

/// Tabel yang dibackup per modul.
abstract final class SyncSpecs {
  static SyncSpec pos(String business) => SyncSpec(
        key: business,
        tablesParentFirst: const [
          'categories',
          'products',
          'staff',
          'sales',
          'sale_items',
          'stock_movements',
          'open_orders',
        ],
        settingsPrefKey: 'store_settings_v1_$business',
      );

  static const laundry = SyncSpec(
    key: 'laundry',
    tablesParentFirst: ['services', 'customers', 'orders', 'order_items', 'payments', 'expenses'],
    settingsPrefKey: 'laundry_settings_v1',
  );
}

enum SyncState { off, idle, running, remoteNewer, needsAuth, error }

class SyncStatus {
  const SyncStatus(this.state, {this.lastBackup, this.remoteTime, this.message, this.pending = 0});
  final SyncState state;
  final DateTime? lastBackup;

  /// Waktu backup terbaru dari perangkat lain (bila [SyncState.remoteNewer]).
  final DateTime? remoteTime;
  final String? message;
  final int pending;
}

/// Nama file: `kp_<usaha>_<waktu 13 digit>_<snap|delta>_<perangkat>.json.gz`.
/// Urutan nama = urutan waktu, jadi daftar file cukup diurutkan.
class _RemoteFile {
  _RemoteFile(this.file, this.time, this.kind, this.device);
  final DriveFile file;
  final int time;
  final String kind;
  final String device;

  static _RemoteFile? parse(DriveFile f) {
    final m = RegExp(r'^kp_([a-z]+)_(\d{13})_(snap|delta)_([a-z0-9]+)\.json\.gz$').firstMatch(f.name);
    if (m == null) return null;
    return _RemoteFile(f, int.parse(m.group(2)!), m.group(3)!, m.group(4)!);
  }
}

class _Chain {
  _Chain(this.snapshot, this.deltas, this.all);
  final _RemoteFile? snapshot;
  final List<_RemoteFile> deltas;
  final List<_RemoteFile> all;
  int get latest => all.isEmpty ? 0 : all.last.time;
}

/// Backup otomatis ke Google Drive.
///
/// - Hanya baris yang berubah (dicatat trigger) yang dikirim sebagai "delta";
///   sesekali dibuat "snapshot" lengkap lalu file lama dihapus.
/// - Berjalan saat aplikasi dibuka, tiap 15 menit selama dibuka, dan saat
///   aplikasi ditutup/ditinggal.
/// - Saat dibuka, mengecek apakah ada backup lebih baru dari HP lain; bila ada,
///   pengguna ditawari memulihkannya (tidak menimpa otomatis).
class CloudSync with WidgetsBindingObserver {
  CloudSync._();
  static final instance = CloudSync._();

  static const interval = Duration(minutes: 15);
  static const _snapshotEvery = 30;
  static const _bigChange = 800;

  final status = ValueNotifier<SyncStatus>(const SyncStatus(SyncState.off));

  Database? _db;
  SyncSpec? _spec;
  SharedPreferences? _prefs;
  VoidCallback? _onRestored;
  Timer? _timer;
  Future<void>? _running;
  bool _observing = false;

  String _k(String name) => 'sync_${name}_${_spec!.key}';

  bool get enabled => _prefs?.getBool('cloud_backup_on') ?? false;

  /// Dipanggil setiap kali database usaha dibuka.
  Future<void> attach(Database db, SyncSpec spec, SharedPreferences prefs, {required VoidCallback onRestored}) async {
    detach();
    await ChangeTracker.ensure(db, spec.tablesParentFirst);
    _db = db;
    _spec = spec;
    _prefs = prefs;
    _onRestored = onRestored;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    await GoogleAccount.load();
    await _refreshIdle();
    if (!_active) return;
    _timer = Timer.periodic(interval, (_) => sync());
    // Beri waktu layar pertama tampil dulu.
    Future.delayed(const Duration(seconds: 4), () {
      if (identical(_db, db)) sync();
    });
  }

  void detach() {
    _timer?.cancel();
    _timer = null;
    _db = null;
    _spec = null;
  }

  bool get _active => enabled && GoogleAccount.signedIn && GoogleAccount.configured && _db != null;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      sync(onClose: true);
    } else if (state == AppLifecycleState.resumed) {
      final last = _prefs?.getInt('sync_checked_${_spec?.key}') ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - last > interval.inMilliseconds) sync();
    }
  }

  Future<void> _refreshIdle({String? message}) async {
    final db = _db;
    if (db == null) return;
    final pending = await ChangeTracker.pendingCount(db);
    final last = _prefs!.getInt(_k('last_ok'));
    status.value = SyncStatus(
      _active ? SyncState.idle : SyncState.off,
      lastBackup: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last),
      pending: pending,
      message: message,
    );
  }

  /// Aktifkan setelah login (dari layar Backup / onboarding).
  Future<void> enable() async {
    await _prefs?.setBool('cloud_backup_on', true);
    final db = _db;
    if (db != null) {
      _timer?.cancel();
      _timer = Timer.periodic(interval, (_) => sync());
    }
    await _refreshIdle();
  }

  Future<void> disable() async {
    _timer?.cancel();
    await _prefs?.setBool('cloud_backup_on', false);
    await _refreshIdle();
  }

  /// Cek backup terbaru lalu kirim perubahan lokal. Aman dipanggil berkali-kali.
  Future<void> sync({bool onClose = false, bool interactive = false, bool overwriteRemote = false}) {
    if (!_active) return Future.value();
    return _running ??= _sync(onClose: onClose, interactive: interactive, overwriteRemote: overwriteRemote)
        .whenComplete(() => _running = null);
  }

  Future<void> _sync({required bool onClose, required bool interactive, required bool overwriteRemote}) async {
    final db = _db!;
    final spec = _spec!;
    final prefs = _prefs!;
    final settings = prefs.getString(spec.settingsPrefKey);
    final pending = await ChangeTracker.pendingCount(db);
    final settingsChanged = settings != null && settings.hashCode != prefs.getInt(_k('settings_hash'));
    // Saat ditutup & tidak ada perubahan: tidak perlu internet sama sekali.
    if (onClose && pending == 0 && !settingsChanged) return;

    final prev = status.value;
    status.value = SyncStatus(SyncState.running, lastBackup: prev.lastBackup, pending: pending);
    DriveClient? drive;
    try {
      final headers = await GoogleAccount.headers(interactive: interactive);
      if (headers == null) {
        status.value = SyncStatus(SyncState.needsAuth,
            lastBackup: prev.lastBackup, pending: pending, message: 'Izin Google Drive perlu disetujui lagi.');
        return;
      }
      drive = DriveClient(headers);
      final chain = await _chain(drive, spec.key);
      await prefs.setInt(_k('checked'), DateTime.now().millisecondsSinceEpoch);
      final known = prefs.getInt(_k('known')) ?? 0;
      final me = deviceId(prefs);
      final foreign = chain.all.where((f) => f.time > known && f.device != me).toList();
      if (foreign.isNotEmpty && !overwriteRemote) {
        status.value = SyncStatus(SyncState.remoteNewer,
            lastBackup: prev.lastBackup,
            pending: pending,
            remoteTime: DateTime.fromMillisecondsSinceEpoch(foreign.last.time));
        return;
      }

      final engine = SyncEngine(db, spec);
      final snapshot = overwriteRemote ||
          chain.snapshot == null ||
          chain.deltas.length >= _snapshotEvery ||
          pending >= _bigChange ||
          (prefs.getBool(_k('need_snap')) ?? false);
      if (!snapshot && pending == 0 && !settingsChanged) {
        await _done(chain.latest > known ? chain.latest : known);
        return;
      }
      final now = max(DateTime.now().millisecondsSinceEpoch, chain.latest + 1);
      final SyncPayload payload;
      int maxSeq;
      if (snapshot) {
        final r = await db.rawQuery('SELECT COALESCE(MAX(seq), 0) AS m FROM change_log');
        maxSeq = (r.first['m'] as num).toInt();
        payload = SyncPayload(
            kind: 'snap', business: spec.key, device: me, createdAt: DateTime.now(),
            tables: await engine.readAll(), settings: settings);
      } else {
        final (up, del, seq) = await engine.readChanges();
        maxSeq = seq;
        payload = SyncPayload(
            kind: 'delta', business: spec.key, device: me, createdAt: DateTime.now(),
            tables: up, deletes: del, settings: settingsChanged ? settings : null);
      }
      final name = 'kp_${spec.key}_${now.toString().padLeft(13, '0')}_${payload.kind}_$me.json.gz';
      await drive.upload(name, payload.encode());
      if (maxSeq > 0) await engine.clearChanges(maxSeq);
      if (settings != null) await prefs.setInt(_k('settings_hash'), settings.hashCode);
      await prefs.remove(_k('need_snap'));
      if (snapshot) {
        // Snapshot baru sudah memuat semuanya: file lama tidak diperlukan lagi.
        for (final f in chain.all) {
          try {
            await drive.delete(f.file.id);
          } catch (e) {
            debugPrint('CloudSync: gagal hapus ${f.file.name}: $e');
          }
        }
      }
      await _done(now);
    } on DriveException catch (e) {
      status.value = SyncStatus(e.unauthorized ? SyncState.needsAuth : SyncState.error,
          lastBackup: prev.lastBackup, pending: pending, message: e.unauthorized ? 'Izin Google Drive perlu disetujui lagi.' : 'Backup gagal (${e.status}). Dicoba lagi nanti.');
    } catch (e) {
      debugPrint('CloudSync: $e');
      status.value = SyncStatus(SyncState.error,
          lastBackup: prev.lastBackup, pending: pending, message: 'Backup tertunda — periksa internet. Dicoba lagi nanti.');
    } finally {
      drive?.close();
    }
  }

  Future<void> _done(int known) async {
    final prefs = _prefs!;
    await prefs.setInt(_k('known'), known);
    await prefs.setInt(_k('last_ok'), DateTime.now().millisecondsSinceEpoch);
    await _refreshIdle();
  }

  /// Memulihkan backup terbaru dari Google Drive ke database yang sedang dibuka,
  /// lalu memuat ulang aplikasi.
  Future<void> restoreLatest() async {
    final db = _db;
    final spec = _spec;
    if (db == null || spec == null) return;
    await _running;
    final known = await restoreInto(db, spec, _prefs!, interactive: true);
    await _prefs!.setInt(_k('known'), known);
    await _prefs!.setInt(_k('last_ok'), DateTime.now().millisecondsSinceEpoch);
    _onRestored?.call();
  }

  /// Menggantikan backup di Drive dengan data HP ini (snapshot baru).
  Future<void> overwriteRemote() => sync(interactive: true, overwriteRemote: true);

  // ---------------------------------------------------------------------------
  // Fungsi statis (juga dipakai onboarding sebelum aplikasi utama dimuat).

  static String deviceId(SharedPreferences prefs) {
    var id = prefs.getString('sync_device_id');
    if (id == null) {
      final r = Random.secure();
      id = List.generate(8, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[r.nextInt(32)]).join();
      prefs.setString('sync_device_id', id);
    }
    return id;
  }

  static Future<_Chain> _chain(DriveClient drive, String business) async {
    final files = (await drive.list('kp_${business}_')).map(_RemoteFile.parse).whereType<_RemoteFile>().toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    final snapIndex = files.lastIndexWhere((f) => f.kind == 'snap');
    final snap = snapIndex < 0 ? null : files[snapIndex];
    final deltas = snapIndex < 0 ? <_RemoteFile>[] : files.sublist(snapIndex + 1).where((f) => f.kind == 'delta').toList();
    return _Chain(snap, deltas, files);
  }

  /// Jenis usaha yang punya backup di akun ini, beserta waktu backup terakhir.
  static Future<Map<String, DateTime>> remoteBusinesses() async {
    final headers = await GoogleAccount.headers(interactive: true);
    if (headers == null) throw DriveException(401, 'no auth');
    final drive = DriveClient(headers);
    try {
      final out = <String, DateTime>{};
      for (final f in await drive.list('kp_')) {
        final r = _RemoteFile.parse(f);
        if (r == null) continue;
        final biz = f.name.split('_')[1];
        final t = DateTime.fromMillisecondsSinceEpoch(r.time);
        if (out[biz] == null || out[biz]!.isBefore(t)) out[biz] = t;
      }
      return out;
    } finally {
      drive.close();
    }
  }

  /// Unduh snapshot terbaru + delta sesudahnya lalu terapkan ke [db].
  /// Mengembalikan waktu file terbaru yang diterapkan.
  static Future<int> restoreInto(Database db, SyncSpec spec, SharedPreferences prefs,
      {bool interactive = false}) async {
    await ChangeTracker.ensure(db, spec.tablesParentFirst);
    final headers = await GoogleAccount.headers(interactive: interactive);
    if (headers == null) throw DriveException(401, 'no auth');
    final drive = DriveClient(headers);
    try {
      final chain = await _chain(drive, spec.key);
      final snapFile = chain.snapshot;
      if (snapFile == null) throw StateError('Belum ada backup untuk usaha ini di Google Drive.');
      final snap = SyncPayload.decode(await drive.download(snapFile.file.id));
      final deltas = [for (final d in chain.deltas) SyncPayload.decode(await drive.download(d.file.id))];
      await SyncEngine(db, spec).restore(snap, deltas);
      final settings = [snap, ...deltas].map((p) => p.settings).whereType<String>().lastOrNull;
      if (settings != null) {
        await prefs.setString(spec.settingsPrefKey, settings);
        await prefs.setInt('sync_settings_hash_${spec.key}', settings.hashCode);
      }
      final latest = chain.latest;
      await prefs.setInt('sync_known_${spec.key}', latest);
      return latest;
    } finally {
      drive.close();
    }
  }
}
