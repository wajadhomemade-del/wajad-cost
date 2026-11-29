#!/usr/bin/env python3
"""Regenerates the launcher icons from the approved artwork.

Source: assets/icon/wajad_cost_icon_source.jpg (never modified).
The artwork itself is only resized. The one change is that the black
background outside the rounded frame is made transparent for the Android icons.

Output (committed): branding/android/res/**, branding/ios/AppIcon.appiconset/**,
branding/play_store_icon_512.png.  Needs: Pillow, numpy, scipy.
"""
import json
import os
import shutil

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, 'assets', 'icon', 'wajad_cost_icon_source.jpg')
OUT_A = os.path.join(HERE, 'android', 'res')
OUT_I = os.path.join(HERE, 'ios', 'AppIcon.appiconset')

src = Image.open(SRC).convert('RGB')
W, H = src.size
assert W == H, 'icon source must be square'


def with_transparent_corners(im):
    """Alpha = 0 only for the black background connected to the image corners."""
    a = np.asarray(im).astype(int)
    dark = a.max(axis=2) < 28
    labels, _ = ndimage.label(dark)
    outside = np.zeros_like(dark)
    for y, x in [(0, 0), (0, W - 1), (H - 1, 0), (H - 1, W - 1)]:
        if labels[y, x]:
            outside |= labels == labels[y, x]
    # Close the thin JPEG fringe next to the frame, then soften the edge.
    outside = ndimage.binary_dilation(outside, iterations=2)
    alpha = Image.fromarray(((~outside) * 255).astype('uint8'), 'L')
    alpha = alpha.filter(ImageFilter.GaussianBlur(1.6))
    out = im.convert('RGBA')
    out.putalpha(alpha)
    return out


def resize_rgba(im, size):
    # Premultiplied resize avoids dark halos around the transparent corners.
    return im.convert('RGBa').resize((size, size), Image.LANCZOS).convert('RGBA')


art = with_transparent_corners(src)

# Background colour of the adaptive icon: median of the wood area (top band).
wood = np.asarray(src.crop((120, 120, 520, 360))).reshape(-1, 3)
bg = tuple(int(v) for v in np.median(wood, axis=0))
bg_hex = '#%02X%02X%02X' % bg


def save(im, *parts):
    p = os.path.join(*parts)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    im.save(p, optimize=True)


# --- Android -----------------------------------------------------------------
shutil.rmtree(os.path.join(HERE, 'android'), ignore_errors=True)
legacy = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
adaptive = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}
SAFE = 66 / 108  # Android's guaranteed-visible area of the 108dp adaptive canvas
for d, px in legacy.items():
    save(resize_rgba(art, px), OUT_A, f'mipmap-{d}', 'ic_launcher.png')
for d, px in adaptive.items():
    inner = round(px * SAFE)
    layer = Image.new('RGBA', (px, px), (0, 0, 0, 0))
    layer.alpha_composite(resize_rgba(art, inner), ((px - inner) // 2, (px - inner) // 2))
    save(layer, OUT_A, f'mipmap-{d}', 'ic_launcher_foreground.png')

os.makedirs(os.path.join(OUT_A, 'mipmap-anydpi-v26'), exist_ok=True)
with open(os.path.join(OUT_A, 'mipmap-anydpi-v26', 'ic_launcher.xml'), 'w') as f:
    f.write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
os.makedirs(os.path.join(OUT_A, 'values'), exist_ok=True)
with open(os.path.join(OUT_A, 'values', 'ic_launcher_background.xml'), 'w') as f:
    f.write(f'''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{bg_hex}</color>
</resources>
''')
save(resize_rgba(art, 512), HERE, 'play_store_icon_512.png')

# --- iOS (opaque, no alpha; iOS applies its own rounded mask) -----------------
shutil.rmtree(OUT_I, ignore_errors=True)
os.makedirs(OUT_I)
specs = [  # (idiom, point size, scale)
    ('iphone', 20, 2), ('iphone', 20, 3), ('iphone', 29, 2), ('iphone', 29, 3),
    ('iphone', 40, 2), ('iphone', 40, 3), ('iphone', 60, 2), ('iphone', 60, 3),
    ('ipad', 20, 1), ('ipad', 20, 2), ('ipad', 29, 1), ('ipad', 29, 2),
    ('ipad', 40, 1), ('ipad', 40, 2), ('ipad', 76, 1), ('ipad', 76, 2),
    ('ipad', 83.5, 2), ('ios-marketing', 1024, 1),
]
images, made = [], {}
for idiom, pt, sc in specs:
    px = round(pt * sc)
    ptxt = ('%g' % pt)
    name = f'Icon-App-{ptxt}x{ptxt}@{sc}x.png'
    if px not in made:
        made[px] = src.resize((px, px), Image.LANCZOS)  # RGB, no alpha
    made[px].save(os.path.join(OUT_I, name), optimize=True)
    images.append({'size': f'{ptxt}x{ptxt}', 'idiom': idiom,
                   'filename': name, 'scale': f'{sc}x'})
with open(os.path.join(OUT_I, 'Contents.json'), 'w') as f:
    json.dump({'images': images, 'info': {'version': 1, 'author': 'xcode'}}, f, indent=2)
    f.write('\n')
print('background', bg_hex)
