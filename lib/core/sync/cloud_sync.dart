import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../utils/number_code.dart';
import 'google_drive.dart';
import 'sync_engine.dart';
import 'sync_session.dart';

export 'sync_engine.dart' show SyncJoin, SyncSpec, SyncSpecs;

enum SyncState { off, idle, running, needsJoin, needsAuth, error }

class SyncStatus {
  const SyncStatus(this.state, {this.lastSync, this.message, this.pending = 0, this.others = const []});
  final SyncState state;
  final DateTime? lastSync;
  final String? message;
  final int pending;

  /// Nama HP lain di akun yang sama.
  final List<String> others;
}

/// Keadaan sebelum HP ini disambungkan ke akun.
class JoinInfo {
  const JoinInfo({required this.remote, required this.local, required this.demo});

  /// Akun sudah berisi data usaha ini.
  final bool remote;

  /// HP ini sudah punya data usaha.
  final bool local;

  /// Data di HP ini adalah data contoh.
  final bool demo;
}

/// Menyamakan data semua HP yang masuk dengan akun Google yang sama.
///
/// Tidak ada server: tiap HP menaruh catatan perubahannya di folder aplikasi
/// tersembunyi di Google Drive milik pengguna, lalu mengambil catatan HP lain
/// dan menggabungkannya. Kasir tetap jalan tanpa internet; perubahan menyusul.
class CloudSync with WidgetsBindingObserver {
  CloudSync._();
  static final instance = CloudSync._();

  static const _tick = Duration(seconds: 15);
  static const _pollTogether = Duration(seconds: 45);
  static const _pollAlone = Duration(minutes: 5);

  final status = ValueNotifier<SyncStatus>(const SyncStatus(SyncState.off));

  /// Naik setiap kali data dari HP lain masuk; layar memuat ulang isinya.
  final incoming = ValueNotifier<int>(0);

  Database? _db;
  SyncSpec? _spec;
  SharedPreferences? _prefs;
  String _device = '';
  String _deviceName = '';
  VoidCallback? _reloadApp;
  Timer? _timer;
  Future<void>? _running;
  bool _observing = false;
  bool _linked = false;
  bool _foreground = true;
  DateTime _lastTry = DateTime.fromMillisecondsSinceEpoch(0);
  int _failures = 0;

  bool get enabled => _prefs?.getBool('cloud_backup_on') ?? false;
  bool get _signedIn => enabled && GoogleAccount.signedIn && GoogleAccount.configured && _db != null;

  /// Usaha yang sedang dibuka sudah tersambung ke akun.
  bool get linked => _linked;

  /// Dipanggil setiap kali database usaha dibuka.
  Future<void> attach(Database db, SyncSpec spec, SharedPreferences prefs, {required VoidCallback onRestored}) async {
    detach();
    _device = await deviceId();
    _deviceName = await _readDeviceName();
    await ChangeTracker.ensure(db, spec, device: _device);
    _db = db;
    _spec = spec;
    _prefs = prefs;
    _reloadApp = onRestored;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    await GoogleAccount.load();
    await _readLink(db);
    await _idle();
    _timer = Timer.periodic(_tick, (_) => _onTick());
    // Beri waktu layar pertama tampil dulu.
    Future.delayed(const Duration(seconds: 3), () {
      if (identical(_db, db)) sync();
    });
  }

  void detach() {
    _timer?.cancel();
    _timer = null;
    _db = null;
    _spec = null;
    _linked = false;
    NumberCode.device = null;
  }

  Future<void> _readLink(Database db) async {
    final account = await ChangeTracker.info(db, 'acct');
    // Database hasil salinan dari HP lain (backup Android) harus disambungkan ulang.
    final owner = await ChangeTracker.info(db, 'owner');
    _linked = account != null && owner == _device && (!GoogleAccount.signedIn || account == GoogleAccount.email.value);
    NumberCode.device = _linked ? NumberCode.of(_device) : null;
  }

  static Future<void> _writeLink(DatabaseExecutor db, String device) async {
    await ChangeTracker.setInfo(db, 'acct', GoogleAccount.email.value);
    await ChangeTracker.setInfo(db, 'owner', device);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      sync();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (_foreground) sync(onlyIfPending: true);
      _foreground = false;
    }
  }

  void _onTick() {
    if (!_foreground || !_signedIn || !_linked) return;
    final since = DateTime.now().difference(_lastTry);
    if (_failures > 0) {
      // Internet putus: jarak percobaan makin panjang, paling lama 5 menit.
      if (since < _tick * min(20, 1 << _failures)) return;
      sync();
      return;
    }
    sync(onlyIfPending: since < (status.value.others.isEmpty ? _pollAlone : _pollTogether));
  }

  SyncSession _session(SyncStore store) => _makeSession(_db!, _spec!, _prefs!, store, _device, _deviceName);

  static SyncSession _makeSession(
          Database db, SyncSpec spec, SharedPreferences prefs, SyncStore store, String device, String name) =>
      SyncSession(
        db: db,
        spec: spec,
        store: store,
        device: device,
        deviceName: name,
        readSettings: () => prefs.getString(spec.settingsPrefKey),
        writeSettings: (s) => prefs.setString(spec.settingsPrefKey, s),
      );

  Future<void> _idle() async {
    final db = _db;
    if (db == null) return;
    final last = int.tryParse(await ChangeTracker.info(db, 'last_ok') ?? '');
    status.value = SyncStatus(
      !_signedIn ? SyncState.off : (_linked ? SyncState.idle : SyncState.needsJoin),
      lastSync: last == null || !_linked ? null : DateTime.fromMillisecondsSinceEpoch(last),
      pending: _linked ? await ChangeTracker.pendingCount(db) : 0,
      others: _linked ? await _others(db) : const [],
    );
  }

  Future<List<String>> _others(Database db) async => [
        for (final r in await db.query('sync_info', where: "k LIKE 'name:%'", orderBy: 'v'))
          if (r['k'] != 'name:$_device') r['v'] as String,
      ];

  /// Satu putaran sinkron. Aman dipanggil kapan saja.
  Future<void> sync({bool interactive = false, bool onlyIfPending = false}) {
    if (!_signedIn) return Future.value();
    return _running ??=
        _sync(interactive: interactive, onlyIfPending: onlyIfPending).whenComplete(() => _running = null);
  }

  Future<void> _sync({required bool interactive, required bool onlyIfPending}) async {
    final db = _db!;
    try {
      if (!_linked) {
        // Akun masih kosong & HP ini berisi data asli: langsung sambungkan.
        // Selain itu pengguna memilih dulu lewat layar Akun.
        final info = await joinInfo(interactive: interactive);
        if (identical(db, _db) && !info.remote && !info.demo) await _join(SyncJoin.merge);
        if (identical(db, _db)) await _idle();
        return;
      }
      if (onlyIfPending && await ChangeTracker.pendingCount(db) == 0 && !await _settingsDirty(db)) return;
      _lastTry = DateTime.now();
      final prev = status.value;
      status.value =
          SyncStatus(SyncState.running, lastSync: prev.lastSync, pending: prev.pending, others: prev.others);
      final r = await _withDrive(interactive, (d) => _session(d).run());
      if (!identical(db, _db)) return;
      _failures = 0;
      await ChangeTracker.setInfo(db, 'last_ok', '${DateTime.now().millisecondsSinceEpoch}');
      if (r.received) incoming.value++;
      await _idle();
    } catch (e) {
      debugPrint('Sinkron: $e');
      _failures = min(_failures + 1, 5);
      if (!identical(db, _db)) return;
      final prev = status.value;
      status.value = SyncStatus(
        e is DriveException && e.unauthorized ? SyncState.needsAuth : SyncState.error,
        lastSync: prev.lastSync,
        pending: _linked ? await ChangeTracker.pendingCount(db) : 0,
        others: prev.others,
        message: switch (e) {
          DriveException(unauthorized: true) => 'Izin Google Drive perlu disetujui lagi.',
          DriveException(full: true) => 'Google Drive Anda penuh. Kosongkan sebagian agar sinkron berjalan lagi.',
          StateError(:final message) => message,
          _ => 'Belum tersambung. Data aman di HP ini dan dikirim begitu ada internet.',
        },
      );
    }
  }

  Future<bool> _settingsDirty(Database db) async {
    final now = SyncSession.sharedSettings(_prefs!.getString(_spec!.settingsPrefKey));
    return now != null && now != await ChangeTracker.info(db, 'set:last');
  }

  static Future<T> _withDrive<T>(bool interactive, Future<T> Function(DriveClient d) task) async {
    final headers = await GoogleAccount.headers(interactive: interactive);
    if (headers == null) throw DriveException(401, 'no auth');
    final drive = DriveClient(headers);
    try {
      return await task(drive);
    } finally {
      drive.close();
    }
  }

  // ------------------------------------------------------------- akun

  Future<void> enable() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await prefs.setBool('cloud_backup_on', true);
    if (_db != null) await _readLink(_db!);
    await _idle();
  }

  Future<void> disable() async {
    await _running;
    await _prefs?.setBool('cloud_backup_on', false);
    await _idle();
  }

  Future<JoinInfo> joinInfo({bool interactive = false}) async {
    final db = _db!, spec = _spec!;
    final remote = await _withDrive(interactive, (d) => _session(d).hasRemoteData());
    var local = false;
    for (final t in spec.contentTables) {
      local = local || (await db.query(t, columns: ['id'], limit: 1)).isNotEmpty;
    }
    return JoinInfo(remote: remote, local: local, demo: _prefs!.getBool(spec.demoPrefKey) ?? false);
  }

  /// Menyambungkan HP ini, lalu memuat ulang aplikasi.
  Future<void> join(SyncJoin mode, {bool clearDemo = false}) async {
    await _running;
    final task = _join(mode, clearDemo: clearDemo, interactive: true);
    _running = task;
    try {
      await task;
    } finally {
      _running = null;
    }
    _reloadApp?.call();
  }

  Future<void> _join(SyncJoin mode, {bool clearDemo = false, bool interactive = false}) async {
    final db = _db!, spec = _spec!, prefs = _prefs!;
    await _withDrive(interactive, (d) async {
      if (clearDemo) {
        await db.transaction((txn) async {
          for (final t in spec.tables.reversed) {
            if (t.name != 'services') await txn.delete(t.name);
          }
        });
        await prefs.setBool(spec.demoPrefKey, false);
      }
      await _session(d).join(mode);
    });
    await _writeLink(db, _device);
    await ChangeTracker.setInfo(db, 'last_ok', '${DateTime.now().millisecondsSinceEpoch}');
    if (mode == SyncJoin.replace) await prefs.setBool(spec.demoPrefKey, false);
    await _readLink(db);
  }

  /// Jenis usaha yang punya data di akun ini, beserta waktu terakhirnya.
  static Future<Map<String, DateTime>> remoteBusinesses() => _withDrive(true, (d) async {
        final out = <String, DateTime>{};
        for (final f in (await d.list('ks2_')).map(SyncFile.parse).whereType<SyncFile>()) {
          final t = DateTime.fromMillisecondsSinceEpoch(f.time);
          if (out[f.business] == null || out[f.business]!.isBefore(t)) out[f.business] = t;
        }
        return out;
      });

  /// Mengisi [db] dari akun sebelum aplikasi utama dimuat (onboarding).
  static Future<void> joinInto(Database db, SyncSpec spec, SharedPreferences prefs) async {
    final device = await deviceId();
    await ChangeTracker.ensure(db, spec, device: device);
    final name = await _readDeviceName();
    await _withDrive(true, (d) => _makeSession(db, spec, prefs, d, device, name).join(SyncJoin.replace));
    await _writeLink(db, device);
    await ChangeTracker.setInfo(db, 'last_ok', '${DateTime.now().millisecondsSinceEpoch}');
  }

  // --------------------------------------------------------- identitas HP

  static String? _id;

  /// Disimpan sebagai file yang dikecualikan dari backup Android, supaya dua
  /// HP tidak pernah memakai identitas yang sama.
  static Future<String> deviceId() async {
    if (_id != null) return _id!;
    final file = File('${(await getApplicationSupportDirectory()).path}/sync_device');
    if (await file.exists()) {
      final saved = (await file.readAsString()).trim();
      if (RegExp(r'^[a-z0-9]{8}$').hasMatch(saved)) return _id = saved;
    }
    final r = Random.secure();
    final id = List.generate(8, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[r.nextInt(32)]).join();
    await file.writeAsString(id, flush: true);
    return _id = id;
  }

  static Future<String> _readDeviceName() async {
    try {
      return await const MethodChannel('kasirpro/share').invokeMethod<String>('deviceName') ?? 'HP Android';
    } catch (_) {
      return 'HP Android';
    }
  }
}
