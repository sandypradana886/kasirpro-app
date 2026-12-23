package com.sandika.kasirpro

import android.content.Context
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.os.Handler
import android.os.Looper
import android.view.LayoutInflater
import android.view.ViewGroup
import com.google.android.ads.nativetemplates.NativeTemplateStyle
import com.google.android.ads.nativetemplates.TemplateView
import com.google.android.gms.ads.nativead.NativeAd
import com.google.android.gms.ads.nativead.NativeAdView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.googlemobileads.GoogleMobileAdsPlugin
import io.flutter.plugins.googlemobileads.NativeAdFactory

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kasirpro/ads")
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kasirpro/share")
            .setMethodCallHandler(ReceiptShare(this))
        GoogleMobileAdsPlugin.registerNativeAdFactory(flutterEngine, FACTORY, SmallAdFactory(this, channel))
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        GoogleMobileAdsPlugin.unregisterNativeAdFactory(flutterEngine, FACTORY)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private companion object {
        const val FACTORY = "kasirproSmall"
    }
}

/**
 * Iklan native kecil memakai template bawaan Google, dengan satu tambahan: isi
 * iklan diperiksa dulu. Iklan pinjaman online dilaporkan ke Dart lewat channel
 * dan tidak pernah ditampilkan. Pola katanya ada di lib/core/ads/ad_rules.dart.
 */
private class SmallAdFactory(private val context: Context, private val channel: MethodChannel) : NativeAdFactory {
    override fun createNativeAd(ad: NativeAd, options: MutableMap<String, Any>?): NativeAdView {
        val o = options.orEmpty()
        val text = listOfNotNull(ad.headline, ad.body, ad.advertiser, ad.store, ad.callToAction).joinToString("\n")
        val pattern = o["pattern"] as? String
        if (pattern != null && Regex(pattern, RegexOption.IGNORE_CASE).containsMatchIn(text)) {
            channel.invokeMethod("loanAdBlocked", o["key"])
            // Plugin masih membaca iklan ini setelah fungsi selesai.
            Handler(Looper.getMainLooper()).post { ad.destroy() }
            return NativeAdView(context)
        }

        fun color(key: String, fallback: Int) = (o[key] as? Number)?.toInt() ?: fallback
        val surface = ColorDrawable(color("surface", 0xFFFFFFFF.toInt()))
        val muted = color("muted", 0xFF5F6368.toInt())
        val template = LayoutInflater.from(context)
            .inflate(io.flutter.plugins.googlemobileads.R.layout.small_template_view_layout, null) as TemplateView
        template.setStyles(
            NativeTemplateStyle.Builder()
                .withMainBackgroundColor(surface)
                .withCallToActionBackgroundColor(ColorDrawable(color("primary", 0xFF1A73E8.toInt())))
                .withCallToActionTypefaceColor(color("onPrimary", 0xFFFFFFFF.toInt()))
                .withCallToActionTextTypeface(Typeface.DEFAULT_BOLD)
                .withCallToActionTextSize(14f)
                .withPrimaryTextTypefaceColor(color("onSurface", 0xFF202124.toInt()))
                .withPrimaryTextSize(15f)
                .withSecondaryTextTypefaceColor(muted)
                .withSecondaryTextSize(13f)
                .withTertiaryTextTypefaceColor(muted)
                .withTertiaryTextSize(12f)
                .build(),
        )
        template.setNativeAd(ad)
        val view = template.nativeAdView
        (view.parent as? ViewGroup)?.removeView(view)
        return view
    }
}
