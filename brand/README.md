# Brand KasirPro

Satu simbol untuk seluruh keluarga produk KasirPro:

- **Struk** putih dengan sobekan zig-zag → aplikasi kasir
- **Huruf K** dari ruang kosong di dalam struk → KasirPro
- **Koin amber `#F5B301`** di pojok → uang. Warnanya **sama di semua varian**, jadi jadi penanda keluarga brand

Brand turunan hanya mengganti **warna utama** dan **nama varian**. Bentuk simbol tidak boleh diubah.

| Varian | Utama | Gelap |
|---|---|---|
| KasirPro (induk) | `#0F3D3E` | `#0A2B2C` |
| Warung | `#059669` | `#047857` |
| Laundry | `#2563EB` | `#1D4ED8` |
| Kafe | `#C2410C` | `#9A3412` |
| Salon | `#DB2777` | `#BE185D` |
| Apotek | `#0D9488` | `#0F766E` |

Wordmark: **Kasir** (Poppins ExtraBold) + **Pro** (Poppins Regular), nama varian di bawahnya (Poppins SemiBold).
SVG logo horizontal memakai font Poppins. Untuk dipakai di luar komputer yang punya Poppins, pakai versi PNG.

## Isi folder

```
brand/
  gen.py            # sumber geometri simbol + generator semua aset
  android_res.py    # membuat ikon launcher & splash Android untuk satu varian
  assets/<varian>/  # icon.svg, icon_512.png (Play Store), logo horizontal (terang & putih), pratinjau splash
```

Di aplikasi Flutter:

- `lib/core/brand/brand.dart`: konfigurasi varian (`BrandConfig.current`)
- `lib/core/brand/brand_mark.dart`: simbol digambar dengan Canvas, tanpa file gambar
- `lib/core/brand/splash_screen.dart`: splash animasi
- `lib/app/boot.dart`: menampilkan splash selama database disiapkan

## Membuat varian baru (mis. KasirPro Laundry)

1. Di `lib/core/brand/brand.dart`, ganti `static const current = warung;` menjadi `laundry`.
   Warna tema, kartu ringkasan, dan splash ikut berubah otomatis.
2. Buat ulang resource Android:
   ```bash
   pip install cairosvg pillow
   python brand/android_res.py laundry android/app/src/main/res
   ```
3. Ganti `android:label` di `AndroidManifest.xml` dan `applicationId` di `android/app/build.gradle.kts`
   (mis. `com.kasirpro.laundry`).

Untuk menambah varian di luar daftar, tambahkan baris di `VARIANTS` (`gen.py`) dan konstanta baru di `brand.dart`.
