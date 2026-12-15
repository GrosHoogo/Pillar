#!/usr/bin/env python3 -I
"""Builds AppIcon.icns, the menu bar glyph and the README logo from Resources/Brand/logo-source.png.

Usage: python3 -I Scripts/make-icons.py   (needs Pillow; macOS `iconutil`)
"""
import os, shutil, subprocess, tempfile
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Resources/Brand/logo-source.png")
im = Image.open(SRC).convert("RGBA")

# 1. Tile bounds (ignore the faint shadow baked into the source).
solid = im.split()[3].point(lambda a: 255 if a > 160 else 0)
tile = im.crop(solid.getbbox())

# 2. App icon: macOS grid (824 pt tile centred in 1024) with a soft shadow.
def icon(size):
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    t = tile.resize((824, 824), Image.LANCZOS)
    shadow = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 90), (100, 112), t.split()[3])
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(14)))
    canvas.alpha_composite(t, (100, 100))
    return canvas.resize((size, size), Image.LANCZOS)

with tempfile.TemporaryDirectory() as tmp:
    iconset = os.path.join(tmp, "AppIcon.iconset")
    os.makedirs(iconset)
    for base in (16, 32, 128, 256, 512):
        icon(base).save(os.path.join(iconset, f"icon_{base}x{base}.png"))
        icon(base * 2).save(os.path.join(iconset, f"icon_{base}x{base}@2x.png"))
    subprocess.run(["iconutil", "-c", "icns", iconset, "-o", os.path.join(ROOT, "Resources/AppIcon.icns")], check=True)

# 3. README logo.
tile.resize((512, 512), Image.LANCZOS).save(os.path.join(ROOT, "Resources/Brand/logo.png"), optimize=True)

# 4. Menu bar template glyph: the dark "P" shape as black-with-alpha.
white = Image.new("RGBA", tile.size, (255, 255, 255, 255))
white.alpha_composite(tile)
lum = white.convert("L")
m = int(tile.width * 0.12)  # ignore the tile edge
lum.paste(255, (0, 0, tile.width, m)); lum.paste(255, (0, tile.height - m, tile.width, tile.height))
lum.paste(255, (0, 0, m, tile.height)); lum.paste(255, (tile.width - m, 0, tile.width, tile.height))
alpha = lum.point(lambda v: max(0, min(255, int((215 - v) * 255 / 95))))
glyph = Image.new("RGBA", tile.size, (0, 0, 0, 255))
glyph.putalpha(alpha)
box = glyph.split()[3].point(lambda a: 255 if a > 60 else 0).getbbox()
glyph = glyph.crop(box)
for scale, name in ((1, "MenuBarIcon.png"), (2, "MenuBarIcon@2x.png")):
    h = 15 * scale
    w = round(glyph.width * h / glyph.height)
    glyph.resize((w, h), Image.LANCZOS).save(os.path.join(ROOT, "Resources", name))
print("done")
