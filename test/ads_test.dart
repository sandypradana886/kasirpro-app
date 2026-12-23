import 'package:flutter_test/flutter_test.dart';
import 'package:kasirpro/core/ads/ad_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final t0 = DateTime(2026, 12, 1, 8);
  late SharedPreferences p;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    p = await SharedPreferences.getInstance();
  });

  Future<void> opens(int n) async {
    for (var i = 0; i < n; i++) {
      await AdRules.recordOpen(p, t0);
    }
  }

  test('iklan pembuka tidak muncul untuk pengguna baru', () async {
    final later = t0.add(const Duration(days: 2));
    expect(AdRules.appOpenAllowed(p, later), isFalse);
    await opens(3);
    expect(AdRules.appOpenAllowed(p, later), isFalse, reason: 'baru 3 kali dibuka');
    await opens(1);
    expect(AdRules.appOpenAllowed(p, t0.add(const Duration(hours: 5))), isFalse, reason: 'belum 1 hari');
    expect(AdRules.appOpenAllowed(p, later), isTrue);
  });

  test('iklan pembuka paling sering sekali per 4 jam, gagal dimuat menunggu 30 menit', () async {
    await opens(4);
    final now = t0.add(const Duration(days: 2));
    await AdRules.appOpenShown(p, now);
    expect(AdRules.appOpenAllowed(p, now.add(const Duration(hours: 3, minutes: 59))), isFalse);
    expect(AdRules.appOpenAllowed(p, now.add(const Duration(hours: 4))), isTrue);
    await AdRules.appOpenMissed(p, now);
    expect(AdRules.appOpenAllowed(p, now.add(const Duration(minutes: 29))), isFalse);
    expect(AdRules.appOpenAllowed(p, now.add(const Duration(minutes: 30))), isTrue);
  });

  test('hadiah video: bebas iklan tepat 24 jam, termasuk iklan pembuka', () async {
    await opens(4);
    final now = t0.add(const Duration(days: 2));
    expect(AdRules.adFreeUntil(p, now), isNull);
    final until = await AdRules.grantAdFree(p, now);
    expect(until, now.add(const Duration(hours: 24)));
    final almost = now.add(const Duration(hours: 23, minutes: 59));
    expect(AdRules.adFreeUntil(p, almost), until);
    expect(AdRules.appOpenAllowed(p, almost), isFalse);
    expect(AdRules.adFreeUntil(p, until), isNull);
    expect(AdRules.appOpenAllowed(p, until), isTrue);
    expect(AdRules.adFreeUntil(p, now.subtract(const Duration(days: 3))), isNull, reason: 'jam HP dimundurkan');
  });

  test('penyaring mengenali iklan pinjol dan tidak salah blokir iklan lain', () {
    for (final ad in [
      'Pinjaman Online Cair 5 Menit',
      'Butuh dana cepat? Cukup KTP',
      'AdaKami - Pinjaman Dana',
      'Kredit Pintar',
      'RupiahCepat: langsung cair',
      'Instant cash loan app',
      'Kredivo PayLater',
      'KTA tanpa agunan',
    ]) {
      expect(AdRules.isLoanAd(ad), isTrue, reason: ad);
    }
    for (final ad in [
      'Belanja grosir murah gratis ongkir',
      'Printer thermal Bluetooth 58mm',
      'DANA - Dompet Digital Indonesia',
      'Diskon kartu kredit 20%',
      'Mesin kasir untuk UMKM',
      'Mobile Legends: Bang Bang',
      'Kelola uang usaha lebih rapi',
      'Download now',
    ]) {
      expect(AdRules.isLoanAd(ad), isFalse, reason: ad);
    }
  });
}
