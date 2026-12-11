"""Generates Zeechat's icon, splash logo and interface sounds (needs Pillow)."""
import math, os, struct, wave
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
RES = os.path.join(ROOT, 'android/app/src/main/res')
A, B = (18, 184, 134), (14, 165, 233)


def gradient(n):
    im = Image.new('RGB', (n, n))
    px = im.load()
    for y in range(n):
        for x in range(n):
            t = (x + y) / (2 * n - 2)
            px[x, y] = tuple(round(A[i] + (B[i] - A[i]) * t) for i in range(3))
    return im


def mark(n, scale, knock):
    """White speech bubble with a Z cut out (knock = colour image behind it)."""
    s = 4
    N = n * s
    m = Image.new('L', (N, N), 0)
    d = ImageDraw.Draw(m)
    c, w = N / 2, N * scale
    l, t, r, b = c - w / 2, c - w * .47, c + w / 2, c + w * .37
    d.rounded_rectangle((l, t, r, b), radius=w * .28, fill=255)
    d.polygon([(l + w * .16, b - w * .12), (l + w * .12, b + w * .16), (l + w * .46, b - w * .02)], fill=255)
    zl, zr, zt, zb, th = c - w * .22, c + w * .22, t + w * .2, b - w * .2, w * .105
    d.rounded_rectangle((zl, zt, zr, zt + th), radius=th * .4, fill=0)
    d.rounded_rectangle((zl, zb - th, zr, zb), radius=th * .4, fill=0)
    d.polygon([(zr - th * 1.45, zt + th * .5), (zr, zt + th * .5), (zl + th * 1.45, zb - th * .5), (zl, zb - th * .5)], fill=0)
    m = m.resize((n, n), Image.LANCZOS)
    out = Image.new('RGBA', (n, n), (255, 255, 255, 0))
    out.putalpha(m)
    return out


def rounded(n, radius):
    m = Image.new('L', (n * 4, n * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, n * 4 - 1, n * 4 - 1), radius=radius * 4, fill=255)
    return m.resize((n, n), Image.LANCZOS)


def full(n, radius=.23):
    im = gradient(n).convert('RGBA')
    im.alpha_composite(mark(n, .62, None))
    im.putalpha(rounded(n, round(n * radius)))
    return im


def save(im, path):
    path = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)


master = full(1024)
save(master, 'assets/icon/zeechat.png')
for d, k in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    save(master.resize((round(48 * k),) * 2, Image.LANCZOS), f'android/app/src/main/res/mipmap-{d}/ic_launcher.png')
    save(mark(round(108 * k), .42, None), f'android/app/src/main/res/mipmap-{d}/ic_launcher_foreground.png')
    save(gradient(round(108 * k)), f'android/app/src/main/res/mipmap-{d}/ic_launcher_background.png')
    save(master.resize((round(96 * k),) * 2, Image.LANCZOS), f'android/app/src/main/res/drawable-{d}/splash_logo.png')
os.makedirs(RES + '/mipmap-anydpi-v26', exist_ok=True)
open(RES + '/mipmap-anydpi-v26/ic_launcher.xml', 'w').write(
    '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
    '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
    '    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>\n</adaptive-icon>\n')
for n, f in ((192, 'Icon-192'), (512, 'Icon-512'), (192, 'Icon-maskable-192'), (512, 'Icon-maskable-512')):
    im = full(n, 0 if 'mask' in f else .23)
    save(im, f'web/icons/{f}.png')
save(full(32), 'web/favicon.png')
ios = os.path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
if os.path.isdir(ios):
    for f in os.listdir(ios):
        if f.endswith('.png'):
            n = Image.open(os.path.join(ios, f)).width
            full(1024, 0).convert('RGB').resize((n, n), Image.LANCZOS).save(os.path.join(ios, f))


def sound(name, notes):
    """notes: (start s, length s, from Hz, to Hz, volume)"""
    sr = 44100
    total = max(s + l for s, l, *_ in notes) + .02
    buf = [0.0] * int(sr * total)
    for s, l, f0, f1, v in notes:
        ph = 0
        for i in range(int(sr * l)):
            t = i / (sr * l)
            ph += 2 * math.pi * (f0 + (f1 - f0) * t) / sr
            env = min(1, t / .06) * (1 - t) ** 2
            buf[int(s * sr) + i] += v * env * (math.sin(ph) + .2 * math.sin(2 * ph))
    path = os.path.join(ROOT, 'assets/sounds')
    os.makedirs(path, exist_ok=True)
    with wave.open(f'{path}/{name}.wav', 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, x)) * 30000)) for x in buf))


sound('react', [(0, .09, 420, 900, .7), (.07, .13, 900, 1250, .5)])
sound('sent', [(0, .11, 520, 780, .5)])
sound('received', [(0, .1, 780, 660, .5), (.08, .14, 990, 990, .4)])
print('assets ready')
