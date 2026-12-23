# Membatasi iklan pinjol di AdMob

Berlaku untuk semua unit iklan (native, pembuka, video). Dikerjakan di https://admob.google.com:
**Aplikasi → KasirPro → Kontrol pemblokiran**.

1. **Kategori umum** → blokir **Personal Lending & Borrowing** (pinjaman pribadi).
   Pemblokiran kategori [tidak mendukung bahasa Indonesia](https://support.google.com/admob/answer/9087501),
   jadi langkah 2 dan 3 tetap perlu.
2. **Iklan pemasangan aplikasi** ([panduan](https://support.google.com/admob/answer/6033677)) → cari lalu blokir:
   AdaKami, Kredit Pintar, Easycash, Rupiah Cepat, AdaPundi, JULO, UangMe, PinjamDuit, Indodana, KrediOne,
   Kredito, UATAS, BantuSaku, Indosaku, Asetku, Kredivo, Akulaku, Finplus, Cairin, Pinjamin.
   Batasnya 500 aplikasi.
3. **URL pengiklan** ([panduan](https://support.google.com/admob/answer/3150172)) → blokir situs pinjol yang terlihat
   muncul. Berlaku dalam 24 jam.
4. **Pusat peninjauan iklan** → cek seminggu sekali, blokir iklan pinjol yang masih lolos.

Google menyatakan penyaringan ini tidak menjamin semua iklan terblokir. Sebagai lapis tambahan, aplikasi menyaring
iklan **native** dari kata kuncinya (`loanPattern` di `lib/core/ads/ad_rules.dart`). Isi iklan pembuka dan video
tidak bisa dibaca aplikasi.
