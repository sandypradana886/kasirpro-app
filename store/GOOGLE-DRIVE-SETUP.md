# Mengaktifkan backup Google Drive (sekali saja)

Fitur backup otomatis memakai login Google dan folder aplikasi tersembunyi di Google Drive
milik pengguna (scope `drive.appdata`). Aplikasi tidak bisa melihat file lain di Drive mereka,
dan developer tidak menerima data apa pun. Agar tombol **Masuk dengan Google** muncul,
Google Cloud perlu disiapkan sekali, lalu Client ID-nya dimasukkan ke `admob.json`.

Selama `GOOGLE_SERVER_CLIENT_ID` di `admob.json` masih kosong, kartu backup Google Drive
menampilkan "Belum tersedia di versi aplikasi ini" dan tombol pulihkan di layar pertama tidak tampil.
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
   - Home page: `https://sandypradana886.github.io/kasirpro/`
   - Privacy policy: `https://sandypradana886.github.io/kasirpro/privacy.html`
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
```json
{
  "ADMOB_NATIVE": "ca-app-pub-3845435069956123/7317787540",
  "GOOGLE_SERVER_CLIENT_ID": "1234567890-abc...apps.googleusercontent.com"
}
```
Lalu build seperti biasa: `build_aab.bat` untuk Play, atau
`flutter build apk --release --dart-define-from-file=admob.json` untuk dipasang ke HP.

## Cara kerjanya
- **Login:** Lainnya → Backup & data → **Masuk dengan Google**.
- **Kapan backup berjalan:** saat aplikasi dibuka (±4 detik setelahnya), setiap 15 menit selama aplikasi terbuka,
  dan saat aplikasi ditutup atau ditinggal. Saat ditutup tanpa ada perubahan, aplikasi tidak memakai internet sama sekali.
- **Hanya yang berubah:** trigger SQLite mencatat baris yang berubah ke tabel `change_log`. Yang dikirim hanya
  baris-baris itu, sebagai file *delta* (JSON, dikompres gzip).
  Setiap 30 delta, atau bila ada ≥ 800 perubahan sekaligus, aplikasi mengirim satu *snapshot* lengkap
  lalu menghapus file lama, sehingga Drive tetap ringkas.
- **Cek data terbaru:** setiap kali backup berjalan, aplikasi lebih dulu memeriksa apakah ada backup lebih baru dari HP lain.
  Bila ada, backup dijeda dan beranda menampilkan ajakan **Pulihkan**. Data tidak pernah ditimpa otomatis.
  Pengguna juga bisa memilih **Pakai data HP ini** untuk menggantikan backup di Drive.
- **Ganti HP / pasang ulang:** di layar pertama, ketuk **Sudah pernah pakai? Pulihkan dari Google Drive**,
  login, lalu pilih usaha yang mau dipulihkan.
- **Batasan:** ini fitur backup dan pindah HP, bukan pemakaian bersamaan di dua HP. Bila dua HP mengubah data di waktu
  yang sama, yang dipakai adalah salah satunya (dipilih pengguna). Foto produk tidak ikut dibackup.
- **Hapus backup:** di Google Drive (web) buka ⚙️ → Settings → **Manage apps** → KasirPro → **Delete hidden app data**.
