"""Buat ikon launcher Android dari desain AppLogo (lib/shared/ui/map_ui.dart).
Jalankan dari root proyek: python3 tool/make_icon.py"""
from PIL import Image, ImageDraw

ACCENT, INK, WHITE = (255, 106, 19, 255), (17, 17, 17, 255), (255, 255, 255, 255)
P = [(0.25, 0.78), (0.25, 0.48), (0.75, 0.60), (0.75, 0.28)]

def bez(t):
    u = 1 - t
    return tuple(P[0][i]*u**3 + 3*P[1][i]*u*u*t + 3*P[2][i]*u*t*t + P[3][i]*t**3 for i in range(2))

def draw(size, background=True, inset=0.0):
    S = size * 4
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if background:
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.23), fill=ACCENT)
    box = S * (1 - 2 * inset)
    off = S * inset
    xy = lambda p: (off + p[0] * box, off + p[1] * box)
    w = box * 0.13
    pts = [xy(bez(i / 200)) for i in range(201)]
    for x, y in pts:
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=WHITE)
    for t, r in [(0.12, 0.045), (0.45, 0.045), (0.86, 0.068)]:
        x, y = xy(bez(t)); rr = box * r
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=INK)
    return im.resize((size, size), Image.LANCZOS)

res = 'android/app/src/main/res'
for k, v in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    draw(v).save(f'{res}/mipmap-{k}/ic_launcher.png')
# Adaptive icon: latar oranye dari warna, gambar di zona aman 66%.
for k, v in {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}.items():
    draw(v, background=False, inset=0.20).save(f'{res}/mipmap-{k}/ic_launcher_foreground.png')
draw(512).save('assets/images/app_icon_512.png')
