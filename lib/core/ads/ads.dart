import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// ID unit iklan AdMob (akun pub-3845435069956123, aplikasi "KasirPro").
///
/// Build rilis memakai ID asli; mode debug selalu memakai ID uji Google
/// supaya klik saat pengembangan tidak dianggap klik tidak valid.
abstract final class AdIds {
  static const _releaseNative =
      String.fromEnvironment('ADMOB_NATIVE', defaultValue: 'ca-app-pub-3845435069956123/7317787540');

  // ID uji resmi Google.
  static const _testNative = 'ca-app-pub-3940256099942544/2247696110';

  static bool get usingTestIds => !kReleaseMode;

  static String get native => usingTestIds ? _testNative : _releaseNative;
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

  static bool _started = false;

  static Future<void> init() async {
    if (_started) return;
    _started = true;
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

  @override
  void initState() {
    super.initState();
    Ads.ready.addListener(_maybeLoad);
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

  void _maybeLoad() {
    if (!Ads.ready.value || _ad != null || !mounted) return;
    final scheme = Theme.of(context).colorScheme;
    final ad = NativeAd(
      adUnitId: AdIds.native,
      request: const AdRequest(),
      nativeTemplateStyle: NativeTemplateStyle(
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
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted) setState(() => _ad = null);
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  @override
  void dispose() {
    Ads.ready.removeListener(_maybeLoad);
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
