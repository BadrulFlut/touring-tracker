"""Ikon launcher Android dari desain AppLogo (lib/shared/ui/map_ui.dart):
jalan lurus membentang ke pegunungan di latar oranye.
Jalankan dari root proyek: python3 tool/make_icon.py [preview.png]"""
import sys
from PIL import Image, ImageDraw

ACCENT, INK, WHITE = (255, 106, 19, 255), (17, 17, 17, 255), (255, 255, 255, 255)

# Semua koordinat relatif (0..1) terhadap kotak gambar.
MOUNTAINS = [(0.10, 0.56), (0.30, 0.30), (0.43, 0.44), (0.60, 0.20), (0.90, 0.56)]
ROAD = [(0.47, 0.56), (0.53, 0.56), (0.80, 0.92), (0.20, 0.92)]
DASHES = [(0.575, 0.625), (0.68, 0.75), (0.80, 0.88)]  # rentang y garis tengah


def draw(size, background=True, inset=0.0):
    S = size * 4
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if background:
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.23), fill=ACCENT)
    box = S * (1 - 2 * inset)
    off = S * inset
    xy = lambda p: (off + p[0] * box, off + p[1] * box)
    # Pegunungan (hitam) dengan puncak bersalju (putih).
    d.polygon([xy(p) for p in MOUNTAINS], fill=INK)
    snow = [(0.60, 0.20), (0.675, 0.29), (0.635, 0.27), (0.60, 0.30), (0.565, 0.27), (0.536, 0.29)]
    d.polygon([xy(p) for p in snow], fill=WHITE)
    # Jalan (putih) melebar ke depan.
    d.polygon([xy(p) for p in ROAD], fill=WHITE)
    # Marka tengah putus-putus (oranye), makin dekat makin lebar.
    for y0, y1 in DASHES:
        t0, t1 = (y0 - 0.56) / 0.36, (y1 - 0.56) / 0.36
        w0, w1 = 0.006 + 0.022 * t0, 0.006 + 0.022 * t1
        d.polygon([xy((0.5 - w0, y0)), xy((0.5 + w0, y0)), xy((0.5 + w1, y1)), xy((0.5 - w1, y1))], fill=ACCENT)
    return im.resize((size, size), Image.LANCZOS)


if __name__ == '__main__':
    if len(sys.argv) > 1:
        draw(512).save(sys.argv[1])
        sys.exit()
    res = 'android/app/src/main/res'
    for k, v in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
        draw(v).save(f'{res}/mipmap-{k}/ic_launcher.png')
    # Adaptive icon: latar oranye dari warna, gambar di zona aman.
    for k, v in {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}.items():
        draw(v, background=False, inset=0.23).save(f'{res}/mipmap-{k}/ic_launcher_foreground.png')
    draw(512).save('assets/images/app_icon_512.png')
