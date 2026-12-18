"""Extract the BandSync logo (BS + waveform) with transparency from the app icon.

The icon is bright gold artwork on a near-uniform dark background (~15, neutral)
with broad soft glow around both elements. The background level is measured as
the median of clean patches between the two glow fields; alpha comes from the
luminance excess over that level, and colors are un-premultiplied so the logo
composites faithfully on any dark background (the splash uses #0D0D0D).

Two post-processing steps keep the logo clean when centered on a larger
screen (where the icon's canvas-filling ambient glow would show as a visible
square):
  * an alpha curve (ALPHA_GAMMA) compresses the broad low-alpha glow field
    while keeping the tight halo around the artwork;
  * a smoothstep edge fade (EDGE_FADE px) brings alpha to zero before the
    canvas boundary so no image edge is ever visible.

Usage (from the project root, i.e. the directory containing pubspec.yaml):
    python3 tool/generate_splash_logo.py

Outputs:
  assets/splash/logo.png            1024x1024, full icon canvas (iOS / Android <12)
  assets/splash/logo_android12.png  1152x1152, content scaled to fit the Android
                                    12+ splash safe circle (768 px diameter)

After regenerating, run: dart run flutter_native_splash:create
"""
import os
import statistics
from pathlib import Path

from PIL import Image, ImageFilter
import PIL.ImageChops as IC

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / 'assets' / 'icon' / 'app_icon.png'
OUT_DIR = ROOT / 'assets' / 'splash'

GAIN = 3          # alpha gain on luminance excess
NOISE_FLOOR = 12  # alpha values below this are dropped (background grain)
ALPHA_GAMMA = 2.0 # compress the broad low-alpha glow field (keep tight halo)
EDGE_FADE = 160   # px from the canvas edge over which alpha fades to zero

img = Image.open(SRC).convert('RGB')
w, h = img.size
assert (w, h) == (1024, 1024), f"unexpected icon size {w}x{h}"
px = img.load()

# --- 1. background level: median of clean patches (between the two glow fields)
clean = []
for y in range(560, 721):
    for x in list(range(4, 121)) + list(range(904, 1021)):
        clean.append(px[x, y])
bg = [int(round(statistics.median(c[i] for c in clean))) for i in range(3)]
bg_lum = int(round(0.299 * bg[0] + 0.587 * bg[1] + 0.114 * bg[2]))
print(f'background level: {bg} (lum {bg_lum}) from {len(clean)} clean samples')

# --- 2. alpha from luminance excess over the background level
lum = img.convert('L')
excess = lum.point(lambda v: max(0, v - bg_lum))
alpha = excess.point(lambda v: min(255, v * GAIN))
alpha = alpha.point(lambda v: 0 if v < NOISE_FLOOR else v)

# --- 3. alpha curve + edge fade, then un-premultiply
def smoothstep(t):
    t = 0.0 if t < 0 else (1.0 if t > 1 else t)
    return t * t * (3.0 - 2.0 * t)

r, g, b = img.split()
al, rl, gl, bl = alpha.load(), r.load(), g.load(), b.load()
out = Image.new('RGBA', (w, h))
opx = out.load()
for y in range(h):
    for x in range(w):
        a = al[x, y]
        if a == 0:
            opx[x, y] = (0, 0, 0, 0)
            continue
        # compress the broad glow field, then fade out near the canvas edge
        a = int(round(255.0 * (a / 255.0) ** ALPHA_GAMMA))
        d = min(x, y, w - 1 - x, h - 1 - y)
        a = int(round(a * smoothstep(d / EDGE_FADE)))
        if a == 0:
            opx[x, y] = (0, 0, 0, 0)
            continue
        if a == 255:
            opx[x, y] = (rl[x, y], gl[x, y], bl[x, y], 255)
            continue
        fa = a / 255.0
        def unpremul(c, bgc):
            v = (c - bgc * (1.0 - fa)) / fa
            return 255 if v > 255 else (0 if v < 0 else int(round(v)))
        opx[x, y] = (unpremul(rl[x, y], bg[0]),
                     unpremul(gl[x, y], bg[1]),
                     unpremul(bl[x, y], bg[2]), a)

out = out.filter(ImageFilter.GaussianBlur(1))  # smooth grain + curve steps
os.makedirs(OUT_DIR, exist_ok=True)
out.save(str(OUT_DIR / 'logo.png'))
print('wrote logo.png (1024x1024)')

# --- 4. Android 12+ variant: 1152x1152, content inside the 768 px safe circle
# with a 10% margin (radius budget = 384 * 0.9)
lpx = lum.load()
cx, cy = w / 2.0, h / 2.0
max_r = 0.0
for y in range(h):
    for x in range(w):
        if lpx[x, y] > 60:
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if d > max_r:
                max_r = d
print(f'max content radius: {max_r:.1f} px (canvas center)')

A12 = 1152
SAFE_R = 384 * 0.9
scale = SAFE_R / max_r
size = int(round(w * scale))
logo_scaled = out.resize((size, size), Image.LANCZOS)
a12 = Image.new('RGBA', (A12, A12))
a12.paste(logo_scaled, ((A12 - size) // 2, (A12 - size) // 2), logo_scaled)
a12.save(str(OUT_DIR / 'logo_android12.png'))
print(f'wrote logo_android12.png (1152x1152, scale={scale:.3f}, logo {size}px)')
