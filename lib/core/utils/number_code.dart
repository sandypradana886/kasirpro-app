/// Kode dua huruf milik HP ini di dalam nomor transaksi (TRX-261223-KT-0001),
/// supaya dua HP dalam satu akun tidak membuat nomor yang sama. Kosong selama
/// HP belum masuk akun, jadi nomornya tetap pendek.
abstract final class NumberCode {
  static String? device;

  static String get prefix => device == null ? '' : '$device-';

  static String of(String deviceId) {
    const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    var h = 7;
    for (final c in deviceId.codeUnits) {
      h = (h * 31 + c) & 0x3fffffff;
    }
    return letters[h % 24] + letters[(h ~/ 24) % 24];
  }
}
