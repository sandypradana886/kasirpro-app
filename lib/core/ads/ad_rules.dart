import 'package:shared_preferences/shared_preferences.dart';

/// Aturan kapan iklan boleh tampil. Tidak menyentuh SDK iklan, jadi bisa diuji.
abstract final class AdRules {
  static const _kOpens = 'ads.opens';
  static const _kFirstSeen = 'ads.firstSeen';
  static const _kNextAppOpen = 'ads.nextAppOpen';
  static const _kAdFreeUntil = 'ads.adFreeUntil';

  /// Iklan pembuka baru muncul setelah pengguna mengenal aplikasi.
  static const minOpens = 4;
  static const minAge = Duration(days: 1);

  /// Jarak minimal antar iklan pembuka.
  static const appOpenEvery = Duration(hours: 4);

  /// Bila iklan gagal/terlambat dimuat, jangan membuat pengguna menunggu lagi
  /// di setiap pembukaan berikutnya.
  static const appOpenRetry = Duration(minutes: 30);

  /// Hadiah menonton satu video.
  static const reward = Duration(hours: 24);

  static DateTime? _time(SharedPreferences p, String key) {
    final ms = p.getInt(key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  static Future<void> _setTime(SharedPreferences p, String key, DateTime t) =>
      p.setInt(key, t.millisecondsSinceEpoch);

  /// Dicatat sekali setiap aplikasi dibuka dari keadaan tertutup.
  static Future<void> recordOpen(SharedPreferences p, DateTime now) async {
    if (!p.containsKey(_kFirstSeen)) await _setTime(p, _kFirstSeen, now);
    await p.setInt(_kOpens, (p.getInt(_kOpens) ?? 0) + 1);
  }

  static bool appOpenAllowed(SharedPreferences p, DateTime now) {
    if (adFreeUntil(p, now) != null) return false;
    if ((p.getInt(_kOpens) ?? 0) < minOpens) return false;
    final first = _time(p, _kFirstSeen);
    if (first == null || now.difference(first) < minAge) return false;
    final next = _time(p, _kNextAppOpen);
    // Bila jam HP dimundurkan, jeda tidak boleh jadi lebih lama dari aturan.
    return next == null || !now.isBefore(next) || next.difference(now) > appOpenEvery;
  }

  static Future<void> appOpenShown(SharedPreferences p, DateTime now) => _setTime(p, _kNextAppOpen, now.add(appOpenEvery));

  static Future<void> appOpenMissed(SharedPreferences p, DateTime now) =>
      _setTime(p, _kNextAppOpen, now.add(appOpenRetry));

  /// Akhir masa bebas iklan, atau null bila tidak aktif.
  static DateTime? adFreeUntil(SharedPreferences p, DateTime now) {
    final until = _time(p, _kAdFreeUntil);
    if (until == null || !now.isBefore(until) || until.difference(now) > reward) return null;
    return until;
  }

  static Future<DateTime> grantAdFree(SharedPreferences p, DateTime now) async {
    final until = now.add(reward);
    await _setTime(p, _kAdFreeUntil, until);
    return until;
  }

  /// Kata yang menandai iklan pinjaman online. Dipakai penyaring iklan native
  /// di MainActivity.kt (sintaks harus sah di Dart maupun Java).
  ///
  /// Pemblokiran kategori AdMob tidak mendukung bahasa Indonesia, jadi iklan
  /// native disaring lagi di sini. Iklan pembuka & video tidak bisa dibaca
  /// isinya oleh aplikasi; itu diatur lewat AdMob (store/ADMOB-BLOKIR-PINJOL.md).
  static const loanPattern = r'pinjol|pinjam|\bpindar\b|pay ?later|\bloans?\b|lending|\bkta\b|gestun'
      r'|dana (cepat|kilat|tunai|darurat|instan)|uang (cepat|kilat|tunai|instan)|(cepat|langsung) cair'
      r'|kredit ?(pintar|kilat|cepat|online|instan|tunai|dana|uang|tanpa)'
      r'|ada ?kami|ada ?pundi|ada ?modal|easy ?cash|rupiah ?cepat|kredivo|akulaku|indodana|\bjulo\b|uang ?me\b'
      r'|kredi ?one|\bkredito\b|kredinesia|kredi ?fazz|\buatas\b|bantu ?saku|indo ?saku|\basetku\b|dana ?bijak'
      r'|\bcairin\b|\bfinplus\b|tunaiku|\bsingafin|cash ?cepat|maucash';

  static final _loan = RegExp(loanPattern, caseSensitive: false);

  static bool isLoanAd(String text) => _loan.hasMatch(text);
}
