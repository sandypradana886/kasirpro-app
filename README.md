# KasirPro

Satu aplikasi kasir (POS) offline untuk semua UMKM. Saat pertama dibuka, pengguna memilih jenis usaha;
warna, istilah, fitur, dan data contoh menyesuaikan. Data tiap jenis usaha disimpan di database terpisah.

| Jenis usaha | Warna | Fitur khas |
|---|---|---|
| Warung & Toko | #059669 | stok, barcode, laba |
| Kafe & Resto | #C2410C | meja / bawa pulang, catatan dapur, open bill, tiket dapur, layanan & PB1 |
| Salon & Barbershop | #DB2777 | stylist + komisi, antrian |
| Bengkel | #334155 | plat, KM, keluhan, mekanik + komisi, SPK |
| Konter HP | #7C3AED | pulsa/token, aksesoris, servis HP (IMEI, kelengkapan), teknisi, tanda terima |
| Laundry | #2563EB | modul sendiri: nota cucian, status, DP, WhatsApp |

- **applicationId:** `com.sandika.kasirpro` (permanen setelah terbit)
- **Flutter** 3.47 · Riverpod · SQLite · Poppins · google_mobile_ads 9 (banner + native, UMP)

## Struktur

```
lib/
  core/business/business.dart   # profil jenis usaha: warna, istilah, satuan, fitur
  core/ads/ads.dart             # ID iklan, persetujuan UMP, AdBanner, AdNativeCard
  core/receipt/                 # satu isi struk → cetak ESC/POS, gambar WhatsApp, teks
  app/boot.dart                 # splash → pilih usaha → aplikasi / modul Laundry
  app/business_switch.dart      # simpan & ganti jenis usaha
  features/onboarding/          # layar pilih jenis usaha
  data/db/seeders/              # data contoh per jenis usaha
  laundry/                      # modul Laundry (alur nota cucian)
store/                          # ikon 512, feature graphic, listing, kebijakan privasi
```

Aturan iklan ada di `core/ads/ad_rules.dart`. Iklan pembuka hanya di splash (maks. 1x per 4 jam, bukan untuk
pengguna baru), video berhadiah memberi bebas iklan 24 jam, dan pinjol dibatasi lewat `store/ADMOB-BLOKIR-PINJOL.md`.

Iklan **native** berlabel "Iklan" ada di tempat yang tidak mengganggu: paling bawah Beranda, paling
bawah Laporan, dan satu di sela Riwayat transaksi. Tidak ada iklan di Kasir, keranjang, pembayaran,
maupun form. Mode debug selalu memakai iklan uji.

## Struk

`ReceiptBuilder.doc` (penjualan) dan `NotaBuilder.doc` (laundry) menghasilkan satu `ReceiptDoc`. Cetak, gambar,
pratinjau, dan teks semuanya memakai isi itu. Untuk meninjau desainnya tanpa HP, jalankan
`flutter test test_screens/receipt_shots_test.dart`; hasilnya ada di `test_screens/out/struk_*`.

Gambar dikirim ke nomor pelanggan lewat extra Android `jid`, yang tidak didokumentasikan WhatsApp
(`ReceiptShare.kt`). Bila suatu saat berhenti bekerja, WhatsApp menampilkan daftar kontak. Opsi teks memakai wa.me resmi.

## Akun & sinkron antar-HP
Login Google; tiap HP menukar catatan perubahan lewat folder tersembunyi di Google Drive pengguna (tanpa server).
Kode di `lib/core/sync/`, cara kerja, batasan, dan cara mengaktifkannya di `store/GOOGLE-DRIVE-SETUP.md`.
Menambah tabel atau kolom rujukan? Daftarkan di `SyncSpecs` (`sync_engine.dart`).

## Menjalankan & tes

```bash
flutter pub get
flutter test
flutter run --release
```

## Rilis ke Google Play

### 1. AdMob (akun pub-3845435069956123)
- App ID `ca-app-pub-3845435069956123~2257032554` sudah tertanam (android/app/build.gradle.kts).
- Unit **Native** `ca-app-pub-3845435069956123/7317787540` ada di `admob.json` (dan jadi nilai bawaan kode).
- Privasi & pesan → buat pesan **GDPR (EEA/UK)** untuk aplikasi ini agar formulir persetujuan muncul.
- Setelah aplikasi terbit, tautkan aplikasi AdMob ke listing Play. `app-ads.txt` sudah aktif di
  https://sandypradana886.github.io/app-ads.txt — pastikan situs developer di Play Console sama.

### 2. Build
Jalankan `build_aab.bat` → `build/app/outputs/bundle/release/app-release.aab`
(ditandatangani dengan `android/upload-keystore.jks`; aktifkan Play App Signing saat upload pertama).
Naikkan `version:` di `pubspec.yaml` (mis. `1.0.1+2`) setiap kali mengunggah versi baru.

### 3. Situs: landing page + kebijakan privasi (`public/`)
Isi folder `public/` diunggah ke repo `sandypradana886.github.io` di dalam folder `kasirpro/`:
- https://sandypradana886.github.io/kasirpro-public/ — landing page
- https://sandypradana886.github.io/kasirpro-public/privacy.html — kebijakan privasi (alamat ini tertanam di aplikasi)

Langkah unggah ada di `store/PLAY-CONSOLE.md` bagian 0. Aset web (font, ikon, screenshot) dibuat ulang dengan
`python store/make_public_assets.py` setelah screenshot diperbarui.

### 4. Play Console
- **Detail aplikasi:** teks di `store/listing-id.md`; ikon `store/kasirpro icon-512.png`;
  feature graphic `store/feature-graphic-1024x500.png`; minimal 2 screenshot HP (disarankan 4–8).
- **Kategori:** Bisnis · **Email:** sandy.pradana8886@gmail.com · **Situs:** https://sandypradana886.github.io
- **Konten aplikasi:**
  - Kebijakan privasi: URL di atas
  - Iklan: **Ya, berisi iklan**
  - Akses aplikasi: semua fitur dapat diakses tanpa login
  - Target audiens: 18+ (aplikasi usaha, bukan untuk anak)
  - Rating konten: isi kuesioner (tanpa konten sensitif → rating semua umur)
  - ID iklan: **Ya**, dipakai untuk iklan (SDK AdMob)
  - Aplikasi keuangan: bukan layanan keuangan (aplikasi pencatatan kasir)
- **Keamanan data (Data safety):**
  - Data usaha (produk, transaksi, pelanggan) **tidak dikumpulkan** — hanya tersimpan di perangkat.
  - Dikumpulkan oleh SDK AdMob: **ID perangkat atau ID lainnya** (ID iklan), **Interaksi aplikasi**,
    **Diagnostik/crash**, **Perkiraan lokasi (dari IP)** — tujuan: Iklan atau pemasaran, Analitik, Pencegahan penipuan.
    Data dienkripsi saat transit; dibagikan ke Google untuk iklan.
  - Pengguna tidak dapat meminta penghapusan data server karena tidak ada akun/server.
- **Pengujian:** akun developer pribadi baru wajib **pengujian tertutup 12 penguji selama 14 hari**
  sebelum bisa produksi. Unggah AAB ke jalur *Closed testing* dulu.
