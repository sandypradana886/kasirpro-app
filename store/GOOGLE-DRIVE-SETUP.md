# Mengaktifkan login & sinkron antar-HP (sekali saja)

Login dan sinkron memakai akun Google dan folder aplikasi tersembunyi di Google Drive
milik pengguna (scope `drive.appdata`). Aplikasi tidak bisa melihat file lain di Drive mereka,
dan developer tidak menerima data apa pun. Agar tombol **Masuk dengan Google** muncul,
Google Cloud perlu disiapkan sekali, lalu Client ID-nya dimasukkan ke `admob.json`.

Selama `GOOGLE_SERVER_CLIENT_ID` di `admob.json` masih kosong, kartu **Akun & sinkron**
menampilkan "Login belum tersedia di versi aplikasi ini" dan tombol masuk di layar pertama tidak tampil.
Fitur lain tetap berjalan seperti biasa.

## 1. Proyek & API
1. Buka https://console.cloud.google.com/ dan buat proyek, misalnya **KasirPro**.
2. Buka **APIs & Services → Library**, cari **Google Drive API**, lalu klik **Enable**.

## 2. Layar persetujuan OAuth (Google Auth Platform)
1. Buka **APIs & Services → OAuth consent screen**, lalu klik **Get started**.
2. Isi kolomnya:
   - App name: `KasirPro` · email dukungan: `sandy.pradana8886@gmail.com`
   - Audience: **External** · email kontak: `sandy.pradana8886@gmail.com`
3. Di **Branding**, isi:
   - Home page: `https://sandypradana886.github.io/kasirpro-public/`
   - Privacy policy: `https://sandypradana886.github.io/kasirpro-public/privacy.html`
   - Authorized domain: `sandypradana886.github.io`
4. Di **Data Access → Add or remove scopes**, centang `.../auth/drive.appdata`, lalu simpan.
5. Di **Audience**, klik **Publish app** (status *In production*).
   `drive.appdata` termasuk scope tidak sensitif, jadi biasanya tidak perlu verifikasi panjang.
   Selama status masih *Testing*, hanya email di daftar **Test users** yang bisa login.

## 3. Client ID
Buka **APIs & Services → Credentials → Create credentials → OAuth client ID**, lalu buat **empat** client:

| Jenis | Nama | Package name | SHA-1 |
|---|---|---|---|
| Android | KasirPro (Play) | `com.sandika.kasirpro` | **App signing key** dari Play Console → Pengujian & rilis → Integritas aplikasi → Penandatanganan aplikasi |
| Android | KasirPro (upload) | `com.sandika.kasirpro` | `58:15:43:91:73:82:99:CC:DC:32:F8:36:BC:2A:B7:68:71:B1:DC:1D` |
| Android | KasirPro (debug) | `com.sandika.kasirpro` | `6B:90:2D:3F:D7:D9:8C:62:07:A7:62:71:0A:29:B1:A6:C3:49:9A:F3` |
| **Web application** | KasirPro server | – | – |

- Client **Play** dipakai aplikasi yang diunduh dari Google Play. SHA-1 ini baru ada setelah AAB pertama diunggah.
- Client **upload** dipakai APK yang dipasang langsung ke HP lewat `adb install`.
- Salin **Client ID** milik client *Web application*. Bentuknya `1234567890-abc...apps.googleusercontent.com`.

## 4. Masukkan ke build
Buka `admob.json` (file ini tidak ikut di-commit), lalu isi Client ID web tadi:
Cukup isi baris `GOOGLE_SERVER_CLIENT_ID`; baris lain jangan diubah:
```json
"GOOGLE_SERVER_CLIENT_ID": "1234567890-abc...apps.googleusercontent.com"
```
Lalu build seperti biasa: `build_aab.bat` untuk Play, atau
`flutter build apk --release --dart-define-from-file=admob.json` untuk dipasang ke HP.

## Cara kerjanya
- **Login:** Lainnya → Akun & data → **Masuk dengan Google**, atau tombol **Sudah punya akun?** di layar pertama.
  Tiap jenis usaha disinkronkan terpisah.
- **HP pertama:** datanya menjadi isi akun. **HP berikutnya:** bila sudah punya data sendiri, pengguna memilih
  **Gabungkan** atau **Pakai data akun saja**. Data contoh tidak ikut terkirim tanpa persetujuan.
- **Kapan berjalan:** perubahan dikirim sekitar 15 detik setelah terjadi dan saat aplikasi ditinggal. Perubahan HP lain
  diambil tiap ±45 detik selama aplikasi terbuka (5 menit bila belum ada HP lain) dan saat aplikasi dibuka.
  Tanpa internet kasir tetap jalan; perubahan menyusul.
- **Penggabungan:** transaksi, item, dan pembayaran dari semua HP dikumpulkan. Stok = jumlah perubahan semua HP, jadi dua HP
  yang menjual barang sama tetap dihitung keduanya. Untuk data yang diedit di dua HP (mis. harga), edit terakhir menang.
- **Nomor transaksi** mendapat kode dua huruf per HP (`TRX-261223-KT-0001`) supaya hampir tidak mungkin kembar;
  bila tetap kembar, salah satunya diberi akhiran.
- **File di Drive:** `ks2_<usaha>_...json.gz`. Setelah ±40 file kecil, dibuat satu salinan lengkap lalu file lama dihapus.
- **Kode:** `lib/core/sync/` (`sync_engine.dart` penggabungan, `sync_session.dart` satu putaran, `cloud_sync.dart` jadwal & akun).
  Tes: `test/sync_test.dart`.

## Batasannya
- Foto produk tidak ikut; pengaturan printer dan tema tetap per HP.
- Selama HP belum sinkron, stok yang tampil bisa tertinggal, sehingga dua HP dapat menjual barang terakhir yang sama
  (stok lalu menjadi minus).
- Transaksi yang sama dibatalkan di dua HP sebelum sempat sinkron mengembalikan stok dua kali.
- **Hapus semua data** dan **Pulihkan backup** di HP yang tersambung berlaku untuk semua HP.
- Semua HP memakai akun Google yang sama, jadi belum ada pembatasan hak akses pemilik dan kasir.
- **Hapus data akun:** Google Drive (web) → ⚙️ → Settings → **Manage apps** → KasirPro → **Delete hidden app data**.
