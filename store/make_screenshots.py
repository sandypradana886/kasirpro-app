"""Menyusun screenshot Play Store 1080x1920 dari layar mentah test_screens/store/*.png.

Jalankan dari folder proyek:
  flutter test test_screens/store_shots_test.dart --update-goldens
  python store/make_screenshots.py
Hasil: store/screenshots/phone/*.png
"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'test_screens', 'store')
OUT = os.path.join(ROOT, 'store', 'screenshots', 'phone')
FONTS = os.path.join(ROOT, 'assets', 'fonts')
os.makedirs(OUT, exist_ok=True)

W, H = 1080, 1920

# (file, judul, subjudul, warna utama, warna gelap)
SHOTS = [
    ('01_pilih_usaha', 'Satu aplikasi untuk\nsemua usaha', 'Warung, kafe, salon, bengkel, konter HP & laundry', '0F3D3E', '0A2B2C'),
    ('02_beranda', 'Penjualan hari ini,\nsekali lihat', 'Omzet, laba, dan pesanan yang belum dibayar', 'C2410C', '9A3412'),
    ('03_kasir', 'Kasir cepat,\ncukup ketuk', 'Tanpa internet — stok berkurang otomatis', 'C2410C', '9A3412'),
    ('04_pesanan', 'Meja, catatan dapur,\nbayar belakangan', 'Simpan pesanan & bagikan tiket dapur', 'C2410C', '9A3412'),
    ('05_laporan', 'Laporan\notomatis', 'Laba kotor, menu terlaris, metode bayar', 'C2410C', '9A3412'),
    ('06_bengkel', 'Bengkel: SPK\n& komisi mekanik', 'Plat, KM, keluhan, dan estimasi biaya', '334155', '1E293B'),
    ('07_onboarding', 'Siap pakai\ndalam 1 menit', 'Isi nama usaha, coba data contoh, langsung jualan', 'DB2777', 'BE185D'),
    ('08_konter', 'Konter HP: pulsa,\naksesoris & servis', 'Tanda terima servis & stok aksesoris', '7C3AED', '6D28D9'),
]


def hexrgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def font(name, size):
    return ImageFont.truetype(os.path.join(FONTS, f'Poppins-{name}.ttf'), size)


def rounded(im, r):
    mask = Image.new('L', im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, im.size[0] - 1, im.size[1] - 1], radius=r, fill=255)
    out = Image.new('RGBA', im.size, (0, 0, 0, 0))
    out.paste(im, (0, 0), mask)
    return out


for name, title, sub, c1, c2 in SHOTS:
    a, b = hexrgb(c1), hexrgb(c2)
    bg = Image.new('RGB', (W, H))
    d = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3)))
    bg = bg.convert('RGBA')
    # Ornamen lingkaran halus
    ov = Image.new('RGBA', bg.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    od.ellipse([W - 360, -220, W + 200, 340], fill=(255, 255, 255, 22))
    od.ellipse([-260, H - 520, 300, H + 40], fill=(255, 255, 255, 14))
    bg = Image.alpha_composite(bg, ov)
    d = ImageDraw.Draw(bg)

    y = 96
    for line in title.split('\n'):
        d.text((W // 2, y), line, font=font('ExtraBold', 74), fill='white', anchor='ma')
        y += 92
    d.text((W // 2, y + 14), sub, font=font('Medium', 34), fill=(255, 255, 255, 215), anchor='ma')

    # Layar HP dengan bingkai & bayangan
    raw = Image.open(os.path.join(RAW, f'{name}.png')).convert('RGB')
    top = y + 96
    ph = H - top + 140  # sengaja terpotong di bawah agar terasa "keluar" bingkai
    pw = int(raw.width * ph / raw.height)
    if pw > 760:
        pw = 760
        ph = int(raw.height * pw / raw.width)
    screen = rounded(raw.resize((pw, ph), Image.LANCZOS), 44)
    frame_pad = 16
    frame = Image.new('RGBA', (pw + frame_pad * 2, ph + frame_pad * 2), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle([0, 0, frame.width - 1, frame.height - 1], radius=58, fill=(17, 24, 28, 255))
    frame.paste(screen, (frame_pad, frame_pad), screen)
    shadow = Image.new('RGBA', bg.size, (0, 0, 0, 0))
    x = (W - frame.width) // 2
    ImageDraw.Draw(shadow).rounded_rectangle([x + 10, top + 30, x + frame.width + 10, top + frame.height + 30],
                                             radius=60, fill=(0, 0, 0, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(28))
    bg = Image.alpha_composite(bg, shadow)
    bg.paste(frame, (x, top), frame)
    bg.convert('RGB').save(os.path.join(OUT, f'{name}.png'), optimize=True)
    print('ok', name)
