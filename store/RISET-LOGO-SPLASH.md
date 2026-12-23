# Riset logo & splash (23 Desember 2026)

**Keputusan: logo sekarang tetap dipakai.** Yang berubah hanya splash-nya. Tiga konsep di bawah disimpan sebagai bahan.

Konsep yang bisa diputar: `brand/konsep-logo.html` (buka di browser).

## Logo pesaing (15 ikon dari pencarian Play Store Indonesia)
| Pola | Contoh | Akibatnya |
|---|---|---|
| Huruf K putih berujung bulat | Kasgo (hijau dan biru) | Mirip K di logo kita, terutama mode Warung dan Laundry |
| Mesin kasir | Kasir Pintar, Kasir Pintar Pro, Free Kasir | Sudah umum, hindari |
| Warung/kanopi | Kasir Warung (dikalabs), Zobaze | Sudah umum, hindari |
| Tulisan nama | Qasir, Bisa Kasir, Grab Merchant | Sulit dibaca di ukuran kecil |

## Kelemahan logo sekarang
- Ada tiga unsur kecil (struk, K, koin); sobekan struk dan koin hampir hilang di ukuran 24–48 px.
- Huruf K di dalamnya tidak khas.

## Aturan yang dipakai
- Ikon Play Store: PNG 512x512 persegi penuh, maks. 1024 KB, tanpa sudut membulat dan bayangan buatan sendiri.
  https://developer.android.com/distribute/google-play/resources/icon-design-specifications
- Jangan menaruh teks peringkat, harga, atau kategori pada aset. https://support.google.com/googleplay/android-developer/answer/9866151
- Sejak Android 12 sistem selalu menampilkan splash sendiri. Ikonnya boleh beranimasi (AnimatedVectorDrawable),
  dianjurkan paling lama 1.000 ms di HP. https://developer.android.com/develop/ui/views/launch/splash-screen
- Frame pertama Flutter sebaiknya sama dengan splash Android supaya tidak melompat.
  https://docs.flutter.dev/platform-integration/android/splash-screen

## Konsep
| | Kelebihan | Kekurangan |
|---|---|---|
| A. Tombol K | Animasi paling interaktif; tidak dipakai pesaing yang dicek | K kurang terbaca di 24 px; mirip ikon "menu aplikasi" |
| **B. Struk K (saran)** | K paling jelas di ukuran kecil; ide struk dari logo lama tetap ada | Sobekan struk hanya terlihat di ukuran besar |
| C. K Lunas | Maknanya langsung terbaca: lunas | Ujung bulatnya masih dekat dengan Kasgo |

Kemiripan hanya dicek dengan mata pada 15 ikon itu, bukan pencarian merek dagang (cek di https://pdki-indonesia.dgip.go.id).

## Splash yang dipasang
- Urutan 1,3 detik: logo utuh → koin terlempar dan struk baru tercetak → huruf K digoreskan → koin mendarat → nama muncul.
- Layar diketuk: koin terlempar, disertai getar halus.
- Waktu tunggu minimal tetap 1,4 detik seperti sebelumnya.
- Digambar dengan Canvas Flutter (`lib/core/brand/`), tanpa paket tambahan. Dipakai semua jenis usaha, termasuk Laundry.
- Splash sistem Android menampilkan logo utuh (`drawable/splash_mark.xml`) yang lalu digerakkan oleh aplikasi.
- Bila animasi dimatikan di HP, logo langsung tampil lengkap.
- Meninjau tiap tahap: `flutter test --update-goldens test_screens/splash_shots_test.dart`.
