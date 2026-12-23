# Panduan upload KasirPro ke Google Play

Semua bahan unggahan sudah dikumpulkan di `D:\MSTech\Kasir\KasirPro-PlayStore-1.0.0\`
(AAB, ikon, feature graphic, 8 screenshot, teks listing). Kerjakan berurutan.

## 0. Sebelum mulai (sekali)
- [ ] **Push situs terbaru:** `git -C D:\MSTech\Kasir\KasirPro\public push`, tunggu 1–2 menit, lalu pastikan
      https://sandypradana886.github.io/kasirpro-public/privacy.html bertanggal **23 Desember 2026**.
      Jangan ganti nama repo `kasirpro-public`: alamat itu tertanam di aplikasi.
- [ ] **Cadangkan kunci upload:** salin `android/upload-keystore.jks` dan `android/key.properties` ke tempat aman
      di luar laptop ini. Kalau hilang, update aplikasi harus lewat proses reset kunci di Google.
- [ ] **Buka login Google untuk umum:** https://console.cloud.google.com/auth/audience → **Publish app**.

## 1. Buat aplikasi
https://play.google.com/console → **Buat aplikasi**
- Nama aplikasi: `KasirPro: Kasir Offline UMKM`
- Nama paket (bila diminta): `com.sandika.kasirpro` — tidak bisa diganti lagi setelah ini
- Bahasa default: **Indonesia – id** · Jenis: **Aplikasi** · **Gratis**
- Email kontak: email developer Anda
- Centang pernyataan kebijakan, ekspor AS, dan Penandatanganan Aplikasi Play.

## 1a. Uji internal dulu (disarankan)
Bisa dilakukan sebelum bagian 2 selesai, dan biasanya tersedia dalam hitungan menit.
1. Uji dan rilis → Pengujian → **Pengujian internal** → buat daftar penguji berisi email Anda.
2. **Buat rilis baru** → unggah `KasirPro-1.0.0.aab` → nama rilis `1.0.0 (1)` → simpan dan luncurkan.
3. Uji dan rilis → Integritas aplikasi → Penandatanganan aplikasi → salin **SHA-1 "Sertifikat kunci penandatanganan aplikasi"**
   (bukan kunci upload).
4. https://console.cloud.google.com/auth/clients → Create client → **Android** → nama `KasirPro Play`,
   paket `com.sandika.kasirpro`, SHA-1 tadi. Tanpa ini login Google gagal di aplikasi dari Play Store.
5. Pasang lewat link penguji, lalu coba: login Google, satu transaksi, dan kebijakan privasi terbuka.
   KasirPro yang terpasang dari laptop memakai tanda tangan lain, jadi pakai **HP lain** untuk uji ini.
   Jangan copot aplikasi di HP utama sebelum datanya di-backup (Lainnya → Akun & data).

## 2. Siapkan aplikasi (Dasbor → "Siapkan aplikasi Anda")
| Bagian | Jawaban |
|---|---|
| Kebijakan privasi | `https://sandypradana886.github.io/kasirpro-public/privacy.html` |
| Akses aplikasi | **Semua fungsi tersedia tanpa akses khusus** (login Google hanya opsional untuk sinkron antar-HP; tidak perlu akun uji) |
| Iklan | **Ya, aplikasi saya berisi iklan** |
| Rating konten | Email: sandy.pradana8886@gmail.com · Kategori: **Semua jenis aplikasi lainnya / Utilitas, Produktivitas, Komunikasi** · semua pertanyaan kekerasan/seksual/narkoba/judi/UGC: **Tidak**; "berbagi lokasi pengguna": **Tidak**; "membeli barang digital": **Tidak** |
| Target audiens | **18 tahun ke atas** saja; tidak menarik bagi anak |
| Aplikasi berita | **Tidak** |
| Aplikasi pemerintah | **Tidak** |
| Fitur keuangan | **Aplikasi saya tidak menyediakan fitur keuangan** (hanya pencatatan kasir; tidak memproses pembayaran, pinjaman, atau dompet) |
| Aplikasi kesehatan | **Tidak** |
| ID iklan | **Ya** → tujuan: **Iklan atau pemasaran** (SDK Google Mobile Ads) |

### Keamanan data
- Apakah aplikasi mengumpulkan atau membagikan data pengguna yang diwajibkan? **Ya** (karena SDK AdMob)
- Semua data dienkripsi saat transit? **Ya**
- Cara pengguna meminta penghapusan data: data usaha di HP dihapus lewat aplikasi/uninstall; data sinkron di Google Drive dihapus pengguna sendiri
  lewat Google Drive → Setelan → Kelola aplikasi → KasirPro → Hapus data aplikasi tersembunyi (tercantum di kebijakan privasi).
  Pertanyaan "akun dibuat di aplikasi?": **Tidak** (login Google hanya untuk mengakses Drive milik pengguna).
- Jenis data (semuanya **dikumpulkan & dibagikan**, oleh SDK pihak ketiga, **tidak wajib diproses sementara**, **tidak bisa ditolak** kecuali lewat pengaturan iklan perangkat):
  | Kategori | Jenis | Tujuan |
  |---|---|---|
  | Lokasi | **Perkiraan lokasi** (dari IP) | Iklan atau pemasaran, Pencegahan penipuan |
  | Aktivitas aplikasi | **Interaksi aplikasi** | Iklan atau pemasaran, Analisis |
  | Info & performa aplikasi | **Log error**, **Diagnostik** | Analisis, Pencegahan penipuan |
  | ID perangkat atau lainnya | **ID perangkat atau ID lainnya** | Iklan atau pemasaran, Pencegahan penipuan |
- Tambahan karena **sinkron lewat Google Drive** (opsional, dikirim ke Drive pengguna sendiri, tidak ke server developer).
  Deklarasikan dengan jujur sebagai **dikumpulkan, tidak dibagikan**, **opsional**, tujuan **Fungsi aplikasi**:
  | Kategori | Jenis |
  |---|---|
  | Info pribadi | **Alamat email** (akun Google yang masuk) |
  | Info pribadi | **Nama**, **Nomor telepon** (data pelanggan di transaksi) |
  | Info keuangan | **Histori pembelian** (transaksi penjualan toko) |
  | File & dokumen | **File & dokumen** (file backup) |
- Foto produk: tidak pernah meninggalkan perangkat.
- Bluetooth (printer): izin `BLUETOOTH_SCAN` ditandai `neverForLocation` — tidak perlu deklarasi lokasi.

## 3. Pengaturan toko
- Kategori: **Bisnis** · Tag: Kasir/POS, Bisnis kecil, Inventaris
- Email: `sandy.pradana8886@gmail.com` · Situs: `https://sandypradana886.github.io` (wajib sama dengan situs app-ads.txt)

## 4. Listingan toko utama (id-ID)
Salin dari `listing-id.md`:
- Nama, deskripsi singkat, deskripsi lengkap
- Ikon: `ikon-512.png`
- Feature graphic: `feature-graphic-1024x500.png`
- Screenshot ponsel: `screenshots/01_pilih_usaha.png` … `08_konter.png` (8 file, 1080×1920)
- Tablet: kosongkan (opsional)

Terjemahan **English (United States) – en-US**: Listingan toko → Kelola terjemahan → tambah en-US → salin `store/listing-en.md` (gambar boleh sama).

## 5. Pengujian tertutup (wajib untuk akun developer pribadi baru)
Berlaku untuk akun pribadi yang dibuat setelah 13 November 2023. Akun yang lebih lama boleh langsung ke Produksi.
https://support.google.com/googleplay/android-developer/answer/14151465

1. Pengujian → **Pengujian tertutup** → Buat jalur (mis. "Alpha").
2. Penguji: buat daftar email Google **minimal 12 orang**; bagikan link ikut-serta ke mereka.
3. Buat rilis → unggah `KasirPro-1.0.0.aab`, atau pilih dari **Library** bila sudah diunggah di uji internal
   - Penandatanganan: pilih **Gunakan Penandatanganan Aplikasi oleh Google Play** (default).
   - Nama rilis: `1.0.0 (1)` · Catatan rilis: dari `store/listing-id.md`.
4. Negara: **Indonesia** (boleh tambah lainnya).
5. Kirim untuk ditinjau. Setelah disetujui, **12 penguji harus ikut serta minimal 14 hari berturut-turut.**
6. Setelah 14 hari: Dasbor → **Ajukan akses produksi** → isi kuesioner singkat → rilis ke Produksi
   (bisa promosikan rilis yang sama dari pengujian tertutup).

## 6. Setelah aplikasi terbit
- AdMob → Aplikasi → KasirPro → **Tautkan ke toko aplikasi** (cari "KasirPro").
- AdMob → Privasi & pesan → buat pesan **GDPR** (EEA/UK) untuk KasirPro → Publikasikan.
- Pantau Play Console → Kualitas → Android vitals (crash/ANR).

## Update berikutnya
1. Naikkan `version:` di `pubspec.yaml` (mis. `1.0.1+2` — angka setelah `+` wajib naik).
2. Jalankan `build_aab.bat`.
3. Unggah AAB baru ke jalur yang sama.
4. Screenshot baru: `flutter test test_screens/store_shots_test.dart --update-goldens` lalu `python store/make_screenshots.py`.

## Info teknis rilis 1.0.0
- applicationId `com.sandika.kasirpro` · versionCode 1 · versionName 1.0.0 · minSdk 24 · targetSdk 36
- Izin: Kamera (pindai barcode/foto produk), Internet & ID iklan (AdMob), Perangkat di sekitar/Bluetooth (printer struk,
  `neverForLocation`). Tidak ada izin lokasi, kontak, SMS, penyimpanan.
- Sinkron: Google Drive appDataFolder (scope `drive.appdata`), Client ID web lewat `GOOGLE_SERVER_CLIENT_ID` di `admob.json`.
- AdMob App ID `ca-app-pub-3845435069956123~2257032554`, unit Native `ca-app-pub-3845435069956123/7317787540`,
  Pembuka `ca-app-pub-3845435069956123/3022860836`, Berhadiah `ca-app-pub-3845435069956123/8269795570`.
- Batasi iklan pinjol: ikuti `store/ADMOB-BLOKIR-PINJOL.md`.
- File mapping R8 & simbol native sudah ikut di dalam AAB.
