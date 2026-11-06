"""Membuat resource Android (ikon launcher + splash native) untuk satu varian KasirPro.

Pemakaian:  python android_res.py warung  /path/ke/proyek/android/app/src/main/res
"""
import os
import sys

import cairosvg

import gen

DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def png(svg_text, path, px):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    cairosvg.svg2png(bytestring=svg_text.encode(), write_to=path, output_width=px, output_height=px)


def monochrome(svg_text, cut_hex, path, px):
    """Ikon tematik Android 13: hanya alpha yang dipakai sistem.
    Bagian berwarna brand (huruf K, celah koin) dijadikan lubang transparan."""
    import io
    from PIL import Image
    data = cairosvg.svg2png(bytestring=svg_text.encode(), output_width=px * 4, output_height=px * 4)
    im = Image.open(io.BytesIO(data)).convert("RGBA")
    cr, cg, cb = (int(cut_hex[i:i + 2], 16) for i in (1, 3, 5))
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    src, dst = im.load(), out.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, b, a = src[x, y]
            if a == 0:
                continue
            # jarak ke warna brand: dekat = lubang, jauh = isi
            dist = abs(r - cr) + abs(g - cg) + abs(b - cb)
            keep = min(1.0, dist / 180)
            dst[x, y] = (255, 255, 255, int(a * keep))
    out = out.resize((px, px), Image.LANCZOS)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out.save(path)


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n") as f:
        f.write(text)


def main(slug, res):
    name, color, dark = gen.VARIANTS[slug]

    # Ikon launcher lama (< Android 8) dan adaptive icon (Android 8+)
    for d, f in DENSITIES.items():
        png(gen.app_icon(color), f"{res}/mipmap-{d}/ic_launcher.png", int(48 * f))
        png(gen.adaptive_fg(color), f"{res}/mipmap-{d}/ic_launcher_foreground.png", int(108 * f))
        monochrome(gen.adaptive_fg(color), color, f"{res}/mipmap-{d}/ic_launcher_monochrome.png", int(108 * f))

    write(f"{res}/mipmap-anydpi-v26/ic_launcher.xml", """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
""")

    write(f"{res}/values/colors.xml", f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Warna brand KasirPro {name}. Ganti di sini untuk varian lain. -->
    <color name="ic_launcher_background">{color}</color>
    <color name="splash_background">{color}</color>
</resources>
""")

    # Splash Android 11 ke bawah: warna brand + ikon di tengah
    png(gen.app_icon(color), f"{res}/drawable-xxxhdpi/splash_logo.png", 640)  # 160dp
    launch = """<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_background" />
    <item>
        <bitmap android:gravity="center" android:src="@drawable/splash_logo" />
    </item>
</layer-list>
"""
    write(f"{res}/drawable/launch_background.xml", launch)
    write(f"{res}/drawable-v21/launch_background.xml", launch)

    # Splash Android 12+: API SplashScreen sistem (ikon di dalam lingkaran)
    png(gen.splash_icon(color), f"{res}/drawable-xxxhdpi/splash_icon.png", 1152)  # 288dp

    styles = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.{base}.NoTitleBar">
        <item name="android:forceDarkAllowed">false</item>
        <item name="android:windowFullscreen">false</item>
        <item name="android:windowDrawsSystemBarBackgrounds">true</item>
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:statusBarColor">@color/splash_background</item>
        <item name="android:navigationBarColor">@color/splash_background</item>{extra}
    </style>
    <style name="NormalTheme" parent="@android:style/Theme.{base}.NoTitleBar">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
"""
    v31 = """
        <item name="android:windowSplashScreenBackground">@color/splash_background</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/splash_icon</item>"""
    write(f"{res}/values/styles.xml", styles.format(base="Light", extra=""))
    write(f"{res}/values-night/styles.xml", styles.format(base="Black", extra=""))
    write(f"{res}/values-v31/styles.xml", styles.format(base="Light", extra=v31))
    write(f"{res}/values-night-v31/styles.xml", styles.format(base="Black", extra=v31))
    print(f"Resource Android untuk KasirPro {name} ditulis ke {res}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
