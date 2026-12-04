"""Generate UpPrism app icons for every Flutter platform from the BF-004 art.

Usage (from the repo root): python3 branding/generate_app_icons.py
Requires Pillow. Sources live in branding/source/ (BF-004 approved art).

The source art is a 1024px rounded tile with transparent corners and a soft
rim. Stores need opaque full-bleed squares (the OS applies its own mask), so
the tile interior is re-laid onto a flat background that matches it, with a
feathered edge so the art's rim and rounded corners disappear.
"""
import json
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
light_src, dark_src, tint_src = (
    os.path.join(root, "branding/source", f"upprism-icon-{v}-1024.png") for v in ("light", "dark", "tinted"))
S = 1024


def load(p):
    im = Image.open(p).convert("RGBA")
    assert im.size == (S, S), (p, im.size)
    return im


def bg_colour(im):
    # Interior points that are tile background in all three variants.
    pts = [(150, 150), (874, 150), (150, 874), (874, 874), (512, 110), (512, 930), (110, 300), (914, 300)]
    px = [im.getpixel(p)[:3] for p in pts]
    return tuple(sorted(c[i] for c in px)[len(px) // 2] for i in range(3))


def flatten(im, inset=44, radius=200, feather=18):
    """Opaque full-bleed square: tile interior over a flat matching colour."""
    bg = bg_colour(im)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (inset, inset, S - 1 - inset, S - 1 - inset), radius=radius, fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(feather))
    mask = ImageChops.multiply(mask, im.split()[3])
    out = Image.new("RGB", (S, S), bg)
    out.paste(im.convert("RGB"), (0, 0), mask)
    return out, bg


def save(img, path, size=None, mode=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if size:
        img = img.resize((size, size), Image.LANCZOS)
    if mode:
        img = img.convert(mode)
    img.save(path, optimize=True)


light, dark, tint = load(light_src), load(dark_src), load(tint_src)
light_flat, light_bg = flatten(light)
dark_flat, _ = flatten(dark)
tint_flat, _ = flatten(tint)
hexbg = "#%02X%02X%02X" % light_bg

# ── iOS: single-size 1024 catalog with Any / Dark / Tinted appearances ──────
ios = os.path.join(root, "ios/Runner/Assets.xcassets/AppIcon.appiconset")
for f in os.listdir(ios):
    os.remove(os.path.join(ios, f))
save(light_flat, f"{ios}/AppIcon-1024.png")
save(dark_flat, f"{ios}/AppIcon-Dark-1024.png")
save(tint_flat.convert("L"), f"{ios}/AppIcon-Tinted-1024.png")
img = lambda fn, app=None: {**({"appearances": [{"appearance": "luminosity", "value": app}]} if app else {}),
                            "filename": fn, "idiom": "universal", "platform": "ios", "size": "1024x1024"}
json.dump({"images": [img("AppIcon-1024.png"), img("AppIcon-Dark-1024.png", "dark"),
                      img("AppIcon-Tinted-1024.png", "tinted")],
           "info": {"author": "xcode", "version": 1}},
          open(f"{ios}/Contents.json", "w"), indent=2)

# ── Android: legacy mipmaps + adaptive (API 26+) + monochrome (API 33+) ─────
res = os.path.join(root, "android/app/src/main/res")
dens = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
# Petal silhouette for themed icons, from the grey "clear" art.
lum = tint_flat.convert("L")
sil_alpha = lum.point(lambda v: 0 if v < 45 else min(255, (v - 45) * 8))
for d, k in dens.items():
    save(light, f"{res}/mipmap-{d}/ic_launcher.png", round(48 * k))  # rounded tile, legacy launchers
    fg_px, vis_px = round(108 * k), round(72 * k)
    fg = Image.new("RGB", (fg_px, fg_px), light_bg)
    fg.paste(light_flat.resize((vis_px, vis_px), Image.LANCZOS), ((fg_px - vis_px) // 2,) * 2)
    save(fg, f"{res}/mipmap-{d}/ic_launcher_foreground.png")
    mono = Image.new("RGBA", (fg_px, fg_px), (0, 0, 0, 0))
    a = sil_alpha.resize((vis_px, vis_px), Image.LANCZOS)
    mono.paste(Image.new("RGBA", (vis_px, vis_px), (255, 255, 255, 255)), ((fg_px - vis_px) // 2,) * 2, a)
    save(mono, f"{res}/mipmap-{d}/ic_launcher_monochrome.png")
os.makedirs(f"{res}/mipmap-anydpi-v26", exist_ok=True)
open(f"{res}/mipmap-anydpi-v26/ic_launcher.xml", "w").write(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@color/ic_launcher_background" />\n'
    '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
    '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
    '</adaptive-icon>\n')
open(f"{res}/values/ic_launcher_background.xml", "w").write(
    '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
    f'    <color name="ic_launcher_background">{hexbg}</color>\n</resources>\n')

# ── macOS: rounded tile as supplied, standard sizes ─────────────────────────
mac = os.path.join(root, "macos/Runner/Assets.xcassets/AppIcon.appiconset")
for n in (16, 32, 64, 128, 256, 512, 1024):
    save(light, f"{mac}/app_icon_{n}.png", n)

# ── Web ────────────────────────────────────────────────────────────────────
web = os.path.join(root, "web")
save(light, f"{web}/favicon.png", 32)
save(light, f"{web}/icons/Icon-192.png", 192)
save(light, f"{web}/icons/Icon-512.png", 512)
for n in (192, 512):  # maskable: art inside the 80% safe circle
    c = Image.new("RGB", (S, S), light_bg)
    inner = round(S * 0.8)
    c.paste(light_flat.resize((inner, inner), Image.LANCZOS), ((S - inner) // 2,) * 2)
    save(c, f"{web}/icons/Icon-maskable-{n}.png", n)

# ── Windows ────────────────────────────────────────────────────────────────
light.save(os.path.join(root, "windows/runner/resources/app_icon.ico"),
           sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

print("background", hexbg)
