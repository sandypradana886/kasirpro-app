import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ad_rules.dart';

/// ID unit iklan AdMob (akun pub-3845435069956123, aplikasi "KasirPro").
///
/// Build rilis memakai ID asli; mode debug selalu memakai ID uji Google
/// supaya klik saat pengembangan tidak dianggap klik tidak valid.
abstract final class AdIds {
  static const _releaseNative =
      String.fromEnvironment('ADMOB_NATIVE', defaultValue: 'ca-app-pub-3845435069956123/7317787540');

  static const _releaseAppOpen =
      String.fromEnvironment('ADMOB_APP_OPEN', defaultValue: 'ca-app-pub-3845435069956123/3022860836');
  static const _releaseRewarded =
      String.fromEnvironment('ADMOB_REWARDED', defaultValue: 'ca-app-pub-3845435069956123/8269795570');

  // ID uji resmi Google.
  static const _testNative = 'ca-app-pub-3940256099942544/2247696110';

  static const _testAppOpen = 'ca-app-pub-3940256099942544/9257395921';
  static const _testRewarded = 'ca-app-pub-3940256099942544/5224354917';

  static bool get usingTestIds => !kReleaseMode;

  static String get native => usingTestIds ? _testNative : _releaseNative;
  static String get appOpen => usingTestIds ? _testAppOpen : _releaseAppOpen;
  static String get rewarded => usingTestIds ? _testRewarded : _releaseRewarded;
}

/// Inisialisasi iklan + persetujuan pengguna (UMP, wajib untuk pengguna
/// EEA/UK dan disarankan Google untuk semua). Iklan hanya dimuat bila
/// [ready] bernilai true. Aplikasi tetap berfungsi penuh tanpa internet —
/// iklan sekadar tidak tampil.
abstract final class Ads {
  /// true setelah SDK siap & pengguna boleh ditampilkan iklan.
  static final ready = ValueNotifier<bool>(false);

  /// true bila pengguna perlu akses "Privasi iklan" di menu Lainnya.
  static final privacyOptionsRequired = ValueNotifier<bool>(false);

  /// Akhir masa bebas iklan (hadiah menonton video), null bila tidak aktif.
  static final adFreeUntil = ValueNotifier<DateTime?>(null);

  static SharedPreferences? _prefs;
  static Future<void>? _running;
  static Timer? _expiry;

  /// Iklan native ditahan sebentar setelah iklan pembuka supaya dua iklan
  /// tidak muncul berurutan.
  static DateTime? _nativeAfter;

  /// Boleh dipanggil ulang, mis. bila aplikasi tadi dibuka tanpa internet.
  static Future<void> init(SharedPreferences prefs) {
    _prefs = prefs;
    _setAdFree(AdRules.adFreeUntil(prefs, DateTime.now()));
    if (ready.value) return Future.value();
    return _running ??= _init().whenComplete(() => _running = null);
  }

  static Future<void> _init() async {
    try {
      final consent = Completer<void>();
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () async {
          await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
          if (!consent.isCompleted) consent.complete();
        },
        (_) {
          if (!consent.isCompleted) consent.complete();
        },
      );
      // Jangan menahan aplikasi bila jaringan lambat.
      await consent.future.timeout(const Duration(seconds: 8), onTimeout: () {});
      await _refreshPrivacyStatus();
      if (await ConsentInformation.instance.canRequestAds()) {
        await MobileAds.instance.initialize();
        ready.value = true;
      }
    } catch (e) {
      debugPrint('Iklan tidak siap: $e');
    }
  }

  static void _setAdFree(DateTime? until) {
    _expiry?.cancel();
    _expiry = null;
    adFreeUntil.value = until;
    if (until != null) {
      _expiry = Timer(until.difference(DateTime.now()), () => adFreeUntil.value = null);
    }
  }

  static Future<void> _grantReward() async {
    final prefs = _prefs;
    if (prefs != null) _setAdFree(await AdRules.grantAdFree(prefs, DateTime.now()));
  }

  static Future<void> _refreshPrivacyStatus() async {
    try {
      privacyOptionsRequired.value = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {}
  }

  /// Membuka formulir privasi iklan (Lainnya → Privasi iklan).
  static Future<void> showPrivacyOptions() async {
    await ConsentForm.showPrivacyOptionsForm((_) {});
    await _refreshPrivacyStatus();
    if (!ready.value && await ConsentInformation.instance.canRequestAds()) {
      await MobileAds.instance.initialize();
      ready.value = true;
    }
  }
}

/// Iklan native kecil yang serasi dengan kartu aplikasi, diberi label "Iklan".
/// Hanya ditaruh di ujung layar yang tenang (akhir Beranda & Laporan, sela
/// Riwayat) — tidak pernah di layar Kasir/pembayaran. Tidak memakan tempat
/// sampai iklan berhasil dimuat.
class AdNativeCard extends StatefulWidget {
  const AdNativeCard({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  State<AdNativeCard> createState() => _AdNativeCardState();
}

class _AdNativeCardState extends State<AdNativeCard> {
  NativeAd? _ad;
  bool _loaded = false;
  Brightness? _brightness;
  Timer? _delay;
  int _loanHits = 0;
  static const _maxLoanHits = 3;

  @override
  void initState() {
    super.initState();
    Ads.ready.addListener(_maybeLoad);
    Ads.adFreeUntil.addListener(_onAdFree);
    _LoanFilter.ensureListening();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = Theme.of(context).brightness;
    if (b != _brightness) {
      _brightness = b;
      _ad?.dispose();
      _ad = null;
      _loaded = false;
      _maybeLoad();
    }
  }

  void _onAdFree() {
    if (Ads.adFreeUntil.value == null) return _maybeLoad();
    _ad?.dispose();
    if (mounted) {
      setState(() {
        _ad = null;
        _loaded = false;
      });
    }
  }

  void _maybeLoad() {
    if (!Ads.ready.value || Ads.adFreeUntil.value != null || _ad != null || !mounted) return;
    final wait = Ads._nativeAfter?.difference(DateTime.now()) ?? Duration.zero;
    if (wait > Duration.zero) {
      _delay?.cancel();
      _delay = Timer(wait, _maybeLoad);
      return;
    }
    final scheme = Theme.of(context).colorScheme;
    final key = _LoanFilter.nextKey();
    final android = defaultTargetPlatform == TargetPlatform.android;
    int argb(Color c) => c.toARGB32();
    final ad = NativeAd(
      adUnitId: AdIds.native,
      request: const AdRequest(),
      factoryId: android ? _LoanFilter.factoryId : null,
      customOptions: android
          ? {
              'key': key,
              'pattern': AdRules.loanPattern,
              'surface': argb(scheme.surface),
              'onSurface': argb(scheme.onSurface),
              'muted': argb(scheme.onSurfaceVariant),
              'primary': argb(scheme.primary),
              'onPrimary': argb(scheme.onPrimary),
            }
          : null,
      nativeTemplateStyle: android
          ? null
          : NativeTemplateStyle(
        templateType: TemplateType.small,
        mainBackgroundColor: scheme.surface,
        cornerRadius: 16,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: scheme.onPrimary,
          backgroundColor: scheme.primary,
          style: NativeTemplateFontStyle.bold,
          size: 14,
        ),
        primaryTextStyle: NativeTemplateTextStyle(textColor: scheme.onSurface, size: 15),
        secondaryTextStyle: NativeTemplateTextStyle(textColor: scheme.onSurfaceVariant, size: 13),
        tertiaryTextStyle: NativeTemplateTextStyle(textColor: scheme.onSurfaceVariant, size: 12),
      ),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          if (!mounted || !identical(ad, _ad)) return;
          if (_LoanFilter.blocked.remove(key)) {
            // Iklan pinjaman: buang tanpa ditampilkan, coba iklan lain.
            ad.dispose();
            _ad = null;
            if (++_loanHits < _maxLoanHits) _maybeLoad();
            return;
          }
          setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted && identical(ad, _ad)) setState(() => _ad = null);
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  @override
  void dispose() {
    Ads.ready.removeListener(_maybeLoad);
    Ads.adFreeUntil.removeListener(_onAdFree);
    _delay?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (ad == null || !_loaded) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: widget.padding,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 10, bottom: 2),
                child: Text('Iklan',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 90, maxHeight: 120),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AdWidget(ad: ad)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Penghubung ke penyaring iklan pinjaman di MainActivity.kt. Android memberi
/// tahu lewat channel ini sebelum onAdLoaded bila isi iklan termasuk pinjol.
abstract final class _LoanFilter {
  static const factoryId = 'kasirproSmall';
  static const _channel = MethodChannel('kasirpro/ads');
  static final blocked = <int>{};
  static int _key = 0;
  static bool _listening = false;

  static int nextKey() => ++_key;

  static void ensureListening() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'loanAdBlocked') blocked.add(call.arguments as int);
    });
  }
}

/// Iklan pembuka. Hanya di splash saat aplikasi dibuka dari keadaan tertutup;
/// tidak pernah saat kembali dari WhatsApp, kamera, atau printer, sehingga
/// transaksi yang sedang berjalan tidak terpotong.
abstract final class AppOpenAds {
  /// Batas total menunggu iklan sejak aplikasi dibuka. Memuat iklan dari
  /// keadaan tertutup butuh beberapa detik; 3 detik terbukti terlalu singkat.
  /// Bisa dilonggarkan untuk uji: --dart-define=APP_OPEN_WAIT=20
  static const _budget = Duration(seconds: int.fromEnvironment('APP_OPEN_WAIT', defaultValue: 5));

  static Completer<AppOpenAd?>? _pending;
  static DateTime? _deadline;

  /// Mulai memuat iklan bila [AdRules.appOpenAllowed]. Tidak menahan apa pun.
  static void prepare(SharedPreferences prefs) {
    final now = DateTime.now();
    if (!AdRules.appOpenAllowed(prefs, now)) return;
    _deadline = now.add(_budget);
    final c = _pending = Completer<AppOpenAd?>();
    unawaited(_load(prefs, c));
  }

  static Future<void> _load(SharedPreferences prefs, Completer<AppOpenAd?> c) async {
    void finish(AppOpenAd? ad) {
      if (c.isCompleted) {
        ad?.dispose(); // terlambat; aplikasi sudah terbuka
      } else {
        c.complete(ad);
      }
    }

    try {
      await Ads.init(prefs);
      if (!Ads.ready.value || c.isCompleted) return finish(null);
      await AppOpenAd.load(
        adUnitId: AdIds.appOpen,
        request: const AdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(onAdLoaded: finish, onAdFailedToLoad: (_) => finish(null)),
      );
    } catch (_) {
      finish(null);
    }
  }

  /// Dipanggil tepat sebelum splash berganti ke aplikasi. Selesai setelah iklan
  /// ditutup, atau langsung bila tidak ada iklan.
  static Future<void> showIfReady(SharedPreferences prefs) async {
    final c = _pending;
    if (c == null) return;
    _pending = null;
    final left = _deadline!.difference(DateTime.now());
    final timer = Timer(left.isNegative ? Duration.zero : left, () {
      if (!c.isCompleted) c.complete(null);
    });
    final ad = await c.future;
    timer.cancel();
    // Jangan tampil di atas aplikasi lain bila pengguna sudah berpindah.
    final visible = WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.hidden;
    if (ad == null || !visible) {
      ad?.dispose();
      await AdRules.appOpenMissed(prefs, DateTime.now());
      return;
    }
    final started = Completer<bool>();
    final closed = Completer<void>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        if (!started.isCompleted) started.complete(true);
      },
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (!closed.isCompleted) closed.complete();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        if (!started.isCompleted) started.complete(false);
      },
    );
    await AdRules.appOpenShown(prefs, DateTime.now());
    await ad.show();
    final shown = await started.future.timeout(const Duration(seconds: 3), onTimeout: () => false);
    if (!shown) return;
    await closed.future;
    Ads._nativeAfter = DateTime.now().add(const Duration(minutes: 1));
  }
}

enum RewardResult { earned, skipped, unavailable }

/// Video berhadiah: pengguna sendiri yang memilih menonton.
abstract final class RewardedAds {
  static Future<RewardedAd?> load() async {
    final prefs = Ads._prefs;
    if (prefs == null) return null;
    final c = Completer<RewardedAd?>();
    void finish(RewardedAd? ad) => c.isCompleted ? ad?.dispose() : c.complete(ad);
    final timer = Timer(const Duration(seconds: 30), () => finish(null));
    try {
      await Ads.init(prefs);
      if (Ads.ready.value) {
        await RewardedAd.load(
          adUnitId: AdIds.rewarded,
          request: const AdRequest(),
          rewardedAdLoadCallback:
              RewardedAdLoadCallback(onAdLoaded: finish, onAdFailedToLoad: (_) => finish(null)),
        );
      } else {
        finish(null);
      }
    } catch (_) {
      finish(null);
    }
    final ad = await c.future;
    timer.cancel();
    return ad;
  }

  static Future<RewardResult> show(RewardedAd ad) async {
    final done = Completer<RewardResult>();
    Future<void>? grant;
    void finish(RewardResult r) {
      if (!done.isCompleted) done.complete(r);
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) async {
        ad.dispose();
        await grant;
        finish(grant == null ? RewardResult.skipped : RewardResult.earned);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        finish(RewardResult.unavailable);
      },
    );
    await ad.show(onUserEarnedReward: (_, __) => grant ??= Ads._grantReward());
    return done.future;
  }
}
