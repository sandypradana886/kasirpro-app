import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'sync_engine.dart';

/// Tempat berbagi file antar-HP. Aslinya Google Drive; di tes berupa memori.
abstract interface class SyncStore {
  Future<List<({String id, String name})>> list(String prefix);
  Future<List<int>> download(String id);
  Future<void> upload(String name, List<int> bytes);
  Future<void> delete(String id);
}

/// `ks2_<usaha>_<waktu 13 digit>_<d|s>_<hp>_<nomor urut>.json.gz`
/// d = perubahan, s = salinan lengkap.
class SyncFile {
  SyncFile(this.id, this.name, this.business, this.time, this.snapshot, this.device, this.seq);
  final String id, name, business, device;
  final int time, seq;
  final bool snapshot;

  static String prefix(String business) => 'ks2_${business}_';

  static String nameFor(String business, int time, bool snapshot, String device, int seq) =>
      '${prefix(business)}${time.toString().padLeft(13, '0')}_${snapshot ? 's' : 'd'}_${device}_$seq.json.gz';

  static SyncFile? parse(({String id, String name}) f) {
    final m = RegExp(r'^ks2_([a-z]+)_(\d{13})_([ds])_([a-z0-9]+)_(\d+)\.json\.gz$').firstMatch(f.name);
    return m == null
        ? null
        : SyncFile(f.id, f.name, m[1]!, int.parse(m[2]!), m[3] == 's', m[4]!, int.parse(m[5]!));
  }
}

class SyncResult {
  const SyncResult({required this.received, required this.sent, required this.latestForeign});
  final bool received;
  final bool sent;

  /// Waktu file terbaru dari HP lain (0 = belum ada HP lain).
  final int latestForeign;
}

List<int> _encode(Map<String, Object?> j) => gzip.encode(utf8.encode(jsonEncode(j)));
Map<String, Object?> _decode(List<int> b) => jsonDecode(utf8.decode(gzip.decode(b))) as Map<String, Object?>;

/// Satu putaran sinkron: ambil perubahan HP lain, gabungkan, lalu kirim
/// perubahan HP ini.
class SyncSession {
  SyncSession({
    required this.db,
    required this.spec,
    required this.store,
    required this.device,
    required this.deviceName,
    required this.readSettings,
    required this.writeSettings,
    this.compactAfter = 40,
    this.gapPatience = const Duration(minutes: 30),
  }) : engine = SyncEngine(db, spec, device);

  final Database db;
  final SyncSpec spec;
  final SyncStore store;
  final String device;
  final String deviceName;
  final String? Function() readSettings;
  final Future<void> Function(String json) writeSettings;
  final int compactAfter;
  final Duration gapPatience;
  final SyncEngine engine;

  Future<List<SyncFile>> _files() async =>
      (await store.list(SyncFile.prefix(spec.key))).map(SyncFile.parse).whereType<SyncFile>().toList()
        ..sort((a, b) => a.time != b.time ? a.time.compareTo(b.time) : a.name.compareTo(b.name));

  Future<bool> hasRemoteData() async => (await _files()).isNotEmpty;

  Future<Map<String, int>> _cursors() async => {
        for (final r in await db.query('sync_info', where: "k LIKE 'cur:%'"))
          (r['k'] as String).substring(4): int.parse(r['v'] as String),
      };

  /// Menyambungkan HP ini ke akun untuk pertama kali.
  Future<SyncResult> join(SyncJoin mode) async {
    final files = await _files();
    if (files.isEmpty) {
      await engine.baseline();
      return run();
    }
    await _pull(files, mode);
    return run();
  }

  Future<SyncResult> run() async {
    final files = await _files();
    final received = await _pull(files, SyncJoin.linked);
    final cursors = await _cursors();
    final settings = sharedSettings(readSettings());
    final settingsDirty = settings != null && settings != await ChangeTracker.info(db, 'set:last');
    final pending = await ChangeTracker.pendingCount(db);

    // Terlalu banyak file kecil → satukan jadi salinan lengkap.
    final applied = files.where((f) => f.seq <= (cursors[f.device] ?? 0)).toList();
    final snapshot = !files.any((f) => f.snapshot) || applied.length >= compactAfter;
    var sent = false;
    if (snapshot || settingsDirty || pending > 0) {
      await _push(files, applied, cursors, snapshot: snapshot, settings: settings, settingsDirty: settingsDirty);
      sent = true;
    }
    final foreign = files.where((f) => f.device != device);
    return SyncResult(
        received: received, sent: sent, latestForeign: foreign.isEmpty ? 0 : foreign.map((f) => f.time).reduce(max));
  }

  Future<bool> _pull(List<SyncFile> files, SyncJoin mode) async {
    final cur = mode == SyncJoin.linked ? await _cursors() : <String, int>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    final payloads = <SyncPayload>[];
    final names = <String, String>{};
    final gaps = <String, String?>{};

    Future<SyncPayload> fetch(SyncFile f) async {
      final p = SyncPayload.fromJson(await compute(_decode, await store.download(f.id)));
      if (p.deviceName.isNotEmpty) names[p.device] = p.deviceName;
      return p;
    }

    for (final f in files.where((f) => f.snapshot && f.seq > (cur[f.device] ?? 0))) {
      final p = await fetch(f);
      if (p.covers.entries.any((e) => e.value > (cur[e.key] ?? 0))) payloads.add(p);
      for (final e in p.covers.entries) {
        cur[e.key] = max(cur[e.key] ?? 0, e.value);
      }
    }
    final stuck = <String>{};
    for (final f in files.where((f) => !f.snapshot)) {
      final have = cur[f.device] ?? 0;
      if (f.seq <= have || stuck.contains(f.device)) continue;
      final p = await fetch(f);
      if (p.prev > have) {
        // Ada file yang belum terlihat (daftar Google Drive bisa terlambat).
        // Tunggu dulu; bila tetap tidak ada, lanjutkan.
        final key = 'cur-gap:${f.device}';
        final since = int.tryParse(await ChangeTracker.info(db, key) ?? '');
        if (since == null || now - since < gapPatience.inMilliseconds) {
          if (since == null) await ChangeTracker.setInfo(db, key, '$now');
          stuck.add(f.device);
          continue;
        }
      }
      gaps['cur-gap:${f.device}'] = null;
      payloads.add(p);
      cur[f.device] = f.seq;
    }

    if (payloads.isEmpty && mode == SyncJoin.linked) return false;

    String? newSettings;
    await engine.apply(payloads, mode: mode, also: (txn) async {
      for (final e in cur.entries) {
        await ChangeTracker.setInfo(txn, 'cur:${e.key}', '${e.value}');
      }
      for (final e in names.entries) {
        await ChangeTracker.setInfo(txn, 'name:${e.key}', e.value);
      }
      for (final k in gaps.keys) {
        await ChangeTracker.setInfo(txn, k, null);
      }
      // Pengaturan toko: versi terbaru menang; editan lokal yang belum
      // terkirim dianggap paling baru.
      var ver = int.parse(await ChangeTracker.info(txn, 'set:ver') ?? '0');
      final mine = sharedSettings(readSettings());
      final last = await ChangeTracker.info(txn, 'set:last');
      final dirty = mode == SyncJoin.linked && mine != null && mine != last;
      for (final p in payloads) {
        if (p.settings == null || p.settingsVer <= ver) continue;
        ver = p.settingsVer;
        if (!dirty) newSettings = p.settings;
      }
      await ChangeTracker.setInfo(txn, 'set:ver', '$ver');
      if (newSettings != null) await ChangeTracker.setInfo(txn, 'set:last', newSettings);
    });
    final s = newSettings;
    if (s != null) await writeSettings(_withLocal(s, readSettings()));
    return payloads.isNotEmpty;
  }

  Future<void> _push(List<SyncFile> files, List<SyncFile> applied, Map<String, int> cursors,
      {required bool snapshot, required String? settings, required bool settingsDirty}) async {
    // Nomor urut dinaikkan sebelum mengirim: bila koneksi putus di tengah,
    // nomor itu tidak dipakai lagi untuk isi yang berbeda.
    final mine = files.where((f) => f.device == device).map((f) => f.seq);
    final reserved = int.parse(await ChangeTracker.info(db, 'next') ?? '0');
    final seq = [cursors[device] ?? 0, reserved, ...mine].reduce(max) + 1;
    await ChangeTracker.setInfo(db, 'next', '$seq');

    final now = DateTime.now().millisecondsSinceEpoch;
    final time = files.isEmpty ? now : max(now, files.last.time + 1);
    var ver = int.parse(await ChangeTracker.info(db, 'set:ver') ?? '0');
    if (settingsDirty) ver = max(now, ver + 1);

    final e = await engine.export(all: snapshot);
    final payload = SyncPayload(
      device: device,
      deviceName: deviceName,
      rows: e.rows,
      dead: e.dead,
      stock: e.stock,
      settings: snapshot || settingsDirty ? settings : null,
      settingsVer: ver,
      covers: snapshot ? {...cursors, device: seq} : const {},
      prev: cursors[device] ?? 0,
    );
    await store.upload(
        SyncFile.nameFor(spec.key, time, snapshot, device, seq), await compute(_encode, payload.toJson()));
    await engine.markSent(e);
    await ChangeTracker.setInfo(db, 'cur:$device', '$seq');
    if (settingsDirty) {
      await ChangeTracker.setInfo(db, 'set:ver', '$ver');
      await ChangeTracker.setInfo(db, 'set:last', settings);
    }
    if (!snapshot) return;
    // Hanya file yang isinya sudah termuat di salinan ini yang dibuang.
    for (final f in applied) {
      try {
        await store.delete(f.id);
      } catch (e) {
        debugPrint('Sinkron: file lama belum terhapus: $e');
      }
    }
  }

  /// Nama HP lain yang memakai akun ini.
  Future<List<String>> otherDevices() async => [
        for (final r in await db.query('sync_info', where: "k LIKE 'name:%'", orderBy: 'v'))
          if (r['k'] != 'name:$device') r['v'] as String,
      ];

  // Tema terang/gelap adalah selera per HP, jadi tidak ikut disinkronkan.
  static const _localSettings = ['themePref'];

  static String? sharedSettings(String? raw) {
    if (raw == null) return null;
    final j = jsonDecode(raw) as Map<String, Object?>;
    _localSettings.forEach(j.remove);
    return jsonEncode(j);
  }

  static String _withLocal(String remote, String? local) {
    final j = jsonDecode(remote) as Map<String, Object?>;
    final l = local == null ? const <String, Object?>{} : jsonDecode(local) as Map<String, Object?>;
    for (final k in _localSettings) {
      if (l[k] != null) j[k] = l[k];
    }
    return jsonEncode(j);
  }
}
