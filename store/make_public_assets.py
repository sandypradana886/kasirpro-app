"""Menyiapkan aset web untuk public/ (landing page + kebijakan privasi).

Jalankan dari folder proyek setelah screenshot diperbarui:
  python store/make_public_assets.py
"""
import os
import shutil

from fontTools import subset
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PUB = os.path.join(ROOT, 'public', 'assets')
os.makedirs(os.path.join(PUB, 'fonts'), exist_ok=True)
os.makedirs(os.path.join(PUB, 'screens'), exist_ok=True)

# 1. Font Poppins: subset Latin, format WOFF (tanpa Google Fonts → tidak ada permintaan ke pihak ketiga).
UNICODES = 'U+0020-007E,U+00A0-00FF,U+2013-2014,U+2018-201D,U+2022,U+2026,U+20AC'
for weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']:
    src = os.path.join(ROOT, 'assets', 'fonts', f'Poppins-{weight}.ttf')
    out = os.path.join(PUB, 'fonts', f'poppins-{weight.lower()}.woff')
    subset.main([src, f'--unicodes={UNICODES}', '--flavor=woff', '--layout-features=*', f'--output-file={out}'])
shutil.copy(os.path.join(ROOT, 'assets', 'fonts', 'OFL-Poppins.txt'), os.path.join(PUB, 'fonts', 'OFL.txt'))

# 2. Ikon & gambar berbagi
icon = Image.open(os.path.join(ROOT, 'store', 'kasirpro icon-512.png')).convert('RGB')
icon.resize((192, 192), Image.LANCZOS).save(os.path.join(PUB, 'icon-192.png'), optimize=True)
icon.resize((180, 180), Image.LANCZOS).save(os.path.join(PUB, 'apple-touch-icon.png'), optimize=True)
icon.resize((32, 32), Image.LANCZOS).save(os.path.join(PUB, 'favicon-32.png'), optimize=True)
fg = Image.open(os.path.join(ROOT, 'store', 'feature-graphic-1024x500.png')).convert('RGB')
fg.save(os.path.join(PUB, 'og-image.png'), optimize=True)

# 3. Screenshot promosi (galeri) — WebP kecil
shots = sorted(f for f in os.listdir(os.path.join(ROOT, 'store', 'screenshots', 'phone')) if f.endswith('.png'))
for f in shots:
    im = Image.open(os.path.join(ROOT, 'store', 'screenshots', 'phone', f)).convert('RGB')
    im.resize((540, 960), Image.LANCZOS).save(os.path.join(PUB, 'screens', f.replace('.png', '.webp')), quality=82)

# 4. Layar mentah untuk mockup HP di hero
for name in ['02_beranda', '03_kasir', '04_pesanan', '06_bengkel']:
    im = Image.open(os.path.join(ROOT, 'test_screens', 'store', f'{name}.png')).convert('RGB')
    im.resize((540, 1170), Image.LANCZOS).save(os.path.join(PUB, 'screens', f'app_{name[3:]}.webp'), quality=84)

total = 0
for dp, _, fs in os.walk(os.path.join(ROOT, 'public')):
    for f in fs:
        total += os.path.getsize(os.path.join(dp, f))
print('ok, total public/ =', round(total / 1024), 'KB')
