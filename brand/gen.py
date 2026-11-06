"""Generator aset brand KasirPro (logo, ikon launcher, splash) untuk semua varian.

Konsep simbol: "Struk + K + Koin"
- Struk (nota) putih dengan sobekan zig-zag di bawah  -> identitas kasir
- Huruf K terbentuk dari ruang kosong di dalam struk  -> KasirPro
- Koin amber di pojok kanan atas                       -> uang / "Pro", warna tetap di semua brand
Brand turunan hanya mengganti warna latar + nama. Bentuk simbol tidak pernah berubah.
"""
import os
import cairosvg

OUT = os.path.join(os.path.dirname(__file__), "out")
COIN = "#F5B301"
COIN_DARK = "#C98A00"
INK = "#0F2B26"

VARIANTS = {
    # slug: (nama tampilan, warna utama, warna gelap untuk gradasi halus)
    "kasirpro": ("KasirPro", "#0F3D3E", "#0A2B2C"),
    "warung": ("Warung", "#059669", "#047857"),
    "laundry": ("Laundry", "#2563EB", "#1D4ED8"),
    "kafe": ("Kafe", "#C2410C", "#9A3412"),
    "salon": ("Salon", "#DB2777", "#BE185D"),
    "apotek": ("Apotek", "#0D9488", "#0F766E"),
}


def symbol(fg="#FFFFFF", cut=None, coin=True, scale=1.0, tx=0.0, ty=0.0):
    """Simbol pada kanvas 108x108 (grid adaptive icon Android, area aman ~66)."""
    cut = cut or "#059669"
    # Struk: lebar 40, atas membulat, bawah zig-zag 5 gigi
    left, right, top, bottom = 33, 75, 25, 80
    teeth = 5
    w = (right - left) / teeth
    zig = []
    for i in range(teeth, 0, -1):
        x_end = left + (i - 1) * w
        x_mid = x_end + w / 2
        zig.append(f"L{x_mid:.2f},{bottom + 5:.2f} L{x_end:.2f},{bottom:.2f}")
    r = 7
    receipt = (
        f"M{left},{top + r} Q{left},{top} {left + r},{top} "
        f"L{right - r},{top} Q{right},{top} {right},{top + r} "
        f"L{right},{bottom} " + " ".join(zig) + " Z"
    )
    # Huruf K (dipotong dari struk dengan warna latar)
    k = (
        f'<rect x="42" y="36" width="7.5" height="34" rx="3.75" fill="{cut}"/>'
        f'<path d="M50.5 53 L61.5 39.5 M50.5 53 L63.5 69.5" stroke="{cut}" stroke-width="7.5" '
        f'stroke-linecap="round" stroke-linejoin="round" fill="none"/>'
    )
    coin_svg = ""
    if coin:
        coin_svg = (
            f'<circle cx="76.5" cy="28" r="10.5" fill="{cut}"/>'  # celah pemisah koin dari struk
            f'<circle cx="76.5" cy="28" r="8" fill="{COIN}"/>'
            f'<circle cx="76.5" cy="28" r="4.6" fill="none" stroke="{COIN_DARK}" stroke-width="1.6" opacity=".55"/>'
        )
    return (
        f'<g transform="translate({tx} {ty}) scale({scale})">'
        f'<path d="{receipt}" fill="{fg}"/>{k}{coin_svg}</g>'
    )


def svg(content, size=108, bg=None, rx=None):
    bg_svg = ""
    if bg:
        bg_svg = f'<rect width="{size}" height="{size}" rx="{rx or 0}" fill="{bg}"/>'
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size} {size}" '
        f'width="{size}" height="{size}">{bg_svg}{content}</svg>'
    )


def app_icon(color):
    """Ikon persegi membulat (Play Store / preview)."""
    return svg(symbol(cut=color, scale=1.24, tx=-13.4, ty=-12.6), bg=color, rx=24)


def adaptive_fg(color):
    """Foreground adaptive icon: simbol di tengah area aman 66dp, latar transparan."""
    # Area aman adaptive icon = lingkaran diameter 66 di tengah kanvas 108.
    # Simbol diperkecil & dipusatkan agar koin dan sudut struk tidak terpotong.
    s = 0.76
    return svg(symbol(cut=color, scale=s, tx=54 - 58 * s, ty=54 - 51 * s))


def splash_icon(color):
    """Ikon splash Android 12+: kanvas 288, sistem memotongnya jadi lingkaran 192.
    Latar sudah warna brand, jadi yang tampil cukup simbol putih (tanpa kotak)."""
    s = 1.65
    cx, cy = 58, 51  # titik tengah simbol (struk + koin) di grid 108
    return svg(symbol(cut=color, scale=s, tx=144 - cx * s, ty=144 - cy * s), size=288)


def lockup(color, name, dark_text=True, width=520, height=140):
    """Logo horizontal: ikon + 'KasirPro' + nama varian."""
    text = INK if dark_text else "#FFFFFF"
    sub = color if dark_text else "rgba(255,255,255,.78)"
    icon = (
        f'<g transform="translate(10 18) scale(0.963)">'
        f'<rect width="108" height="108" rx="26" fill="{color}"/>'
        f'{symbol(cut=color, scale=1.24, tx=-13.4, ty=-12.6)}</g>'
    )
    sub_text = "" if name == "KasirPro" else (
        f'<text x="142" y="112" font-family="Poppins" font-weight="600" font-size="30" '
        f'letter-spacing="0.5" fill="{sub}">{name}</text>'
    )
    y_main = 74 if name != "KasirPro" else 92
    main = (
        f'<text x="140" y="{y_main}" font-family="Poppins" font-weight="800" font-size="52" '
        f'letter-spacing="-1" fill="{text}">Kasir<tspan fill="{text}" font-weight="400">Pro</tspan></text>'
    )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width} {height}" width="{width}" height="{height}">'
        f'{icon}{main}{sub_text}</svg>'
    )


def splash_full(color, dark, name, w=1080, h=2340):
    """Splash penuh (referensi desain + gambar fallback)."""
    s = 2.6
    icon = (
        f'<g transform="translate({w/2 - 54*s} {h/2 - 54*s - 120}) scale({s})">'
        f'<rect width="108" height="108" rx="28" fill="rgba(255,255,255,.12)"/>'
        f'{symbol(cut=color, scale=1.24, tx=-13.4, ty=-12.6)}</g>'
    )
    sub = "" if name == "KasirPro" else (
        f'<text x="{w/2}" y="{h/2 + 250}" text-anchor="middle" font-family="Poppins" font-weight="600" '
        f'font-size="54" fill="rgba(255,255,255,.8)" letter-spacing="2">{name.upper()}</text>'
    )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w}" height="{h}">'
        f'<defs><radialGradient id="g" cx="50%" cy="42%" r="75%"><stop offset="0" stop-color="{color}"/>'
        f'<stop offset="1" stop-color="{dark}"/></radialGradient></defs>'
        f'<rect width="{w}" height="{h}" fill="url(#g)"/>{icon}'
        f'<text x="{w/2 + 34}" y="{h/2 + 170}" text-anchor="end" font-family="Poppins" font-weight="800" '
        f'font-size="96" fill="#fff" letter-spacing="-2">Kasir</text>'
        f'<text x="{w/2 + 36}" y="{h/2 + 170}" text-anchor="start" font-family="Poppins" font-weight="400" '
        f'font-size="96" fill="#fff" letter-spacing="-2">Pro</text>{sub}'
        f'<text x="{w/2}" y="{h - 140}" text-anchor="middle" font-family="Poppins" font-weight="500" '
        f'font-size="34" fill="rgba(255,255,255,.6)">by MS Tech</text></svg>'
    )


def write(path, content, png=None):
    full = os.path.join(OUT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w") as f:
        f.write(content)
    if png:
        for size, png_path in png:
            p = os.path.join(OUT, png_path)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            cairosvg.svg2png(bytestring=content.encode(), write_to=p, output_width=size[0], output_height=size[1])


if __name__ == "__main__":
    for slug, (name, color, dark) in VARIANTS.items():
        write(f"{slug}/icon.svg", app_icon(color), png=[((512, 512), f"{slug}/icon_512.png")])
        write(f"{slug}/adaptive_foreground.svg", adaptive_fg(color),
              png=[((432, 432), f"{slug}/adaptive_foreground_432.png")])
        write(f"{slug}/splash_icon.svg", splash_icon(color), png=[((1152, 1152), f"{slug}/splash_icon_1152.png")])
        write(f"{slug}/logo_horizontal.svg", lockup(color, name), png=[((1040, 280), f"{slug}/logo_horizontal.png")])
        write(f"{slug}/logo_horizontal_white.svg", lockup(color, name, dark_text=False),
              png=[((1040, 280), f"{slug}/logo_horizontal_white.png")])
        write(f"{slug}/splash_legacy.svg", app_icon(color), png=[((640, 640), f"{slug}/splash_legacy_640.png")])
        write(f"{slug}/splash_full.svg", splash_full(color, dark, name), png=[((540, 1170), f"{slug}/splash_preview.png")])
    print("done")
