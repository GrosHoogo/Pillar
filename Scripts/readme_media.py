#!/usr/bin/env python3
"""Builds the README images and GIF from the debug scene renders.

Usage: Scripts/readme_media.py <scenes_dir> <output_dir>
The scenes come from `Pillar --snapshot-scenes <dir>` (debug build, fictional demo data only).
Needs Pillow, numpy and ffmpeg.
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SCENES, OUT = sys.argv[1], sys.argv[2]
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(OUT, exist_ok=True)


def scene(name):
    return Image.open(os.path.join(SCENES, name + ".png")).convert("RGBA")


def font(size, weight="Semibold"):
    f = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    f.set_variation_by_name(weight)
    return f


def gradient(w, h, top, bottom):
    t = np.linspace(0, 1, h)[:, None, None]
    arr = (np.array(top) * (1 - t) + np.array(bottom) * t).astype(np.uint8)
    return Image.fromarray(np.repeat(arr, w, axis=1)).convert("RGBA")


def glow(base, center, radius, color, alpha):
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).ellipse([center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius],
                                  fill=color + (alpha,))
    return Image.alpha_composite(base, layer.filter(ImageFilter.GaussianBlur(radius * 0.55)))


def shadow(img, blur, offset, opacity):
    pad = blur * 3
    layer = Image.new("RGBA", (img.width + pad * 2, img.height + pad * 2), (0, 0, 0, 0))
    alpha = img.split()[3].point(lambda v: int(v * opacity))
    layer.paste((0, 0, 0, 255), (pad, pad + offset), alpha)
    return layer.filter(ImageFilter.GaussianBlur(blur)), pad


def paste_with_shadow(canvas, img, xy, blur=40, offset=24, opacity=0.55):
    sh, pad = shadow(img, blur, offset, opacity)
    canvas.alpha_composite(sh, (xy[0] - pad, xy[1] - pad))
    canvas.alpha_composite(img, xy)


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, img.width, img.height], radius, fill=255)
    out = img.copy()
    out.putalpha(Image.composite(img.split()[3], Image.new("L", img.size, 0), mask))
    return out


def wallpaper(w, h):
    base = gradient(w, h, (28, 22, 74), (14, 12, 38))
    for c, r, col, a in [((w * 0.2, h * 0.85), h * 0.55, (255, 94, 120), 150), ((w * 0.8, h * 0.9), h * 0.5, (255, 164, 76), 120),
                         ((w * 0.5, h * 0.35), h * 0.6, (94, 92, 230), 120), ((w * 0.95, h * 0.2), h * 0.35, (50, 173, 230), 90)]:
        base = glow(base, (int(c[0]), int(c[1])), int(r), col, a)
    return base


def fit(img, width):
    return img.resize((width, int(img.height * width / img.width)), Image.LANCZOS)


# ---------------------------------------------------------------- banner (logo + slogan + island)
def make_banner():
    w, h = 2400, 820
    canvas = gradient(w, h, (20, 16, 54), (9, 8, 24))
    canvas = glow(canvas, (330, 700), 420, (255, 94, 120), 120)
    canvas = glow(canvas, (1700, 760), 520, (94, 92, 230), 140)
    canvas = glow(canvas, (2300, 120), 380, (255, 164, 76), 90)
    logo = Image.open(os.path.join(REPO, "Resources/Brand/logo.png")).convert("RGBA").resize((210, 210), Image.LANCZOS)
    paste_with_shadow(canvas, rounded(logo, 48), (150, 190), blur=26, offset=14, opacity=0.5)
    d = ImageDraw.Draw(canvas)
    d.text((150, 430), "Pillar", font=font(150, "Bold"), fill=(255, 255, 255, 255))
    d.text((156, 600), "Everything, in one little space.", font=font(46, "Regular"), fill=(214, 210, 240, 255))
    d.text((156, 672), "Native Dynamic Island for macOS  ·  Swift  ·  MIT", font=font(30, "Medium"), fill=(150, 146, 190, 255))
    island = fit(scene("music"), 1180)
    paste_with_shadow(canvas, rounded(island, 30), (1130, 150), blur=50, offset=30, opacity=0.65)
    canvas.convert("RGB").save(os.path.join(OUT, "banner.png"), optimize=True)


# ---------------------------------------------------------------- GitHub social preview (1280x640)
def make_social():
    w, h = 2560, 1280
    canvas = gradient(w, h, (20, 16, 54), (9, 8, 24))
    canvas = glow(canvas, (300, 1150), 700, (255, 94, 120), 120)
    canvas = glow(canvas, (1900, 1250), 800, (94, 92, 230), 140)
    canvas = glow(canvas, (2500, 100), 600, (255, 164, 76), 90)
    logo = Image.open(os.path.join(REPO, "Resources/Brand/logo.png")).convert("RGBA").resize((200, 200), Image.LANCZOS)
    paste_with_shadow(canvas, rounded(logo, 46), (140, 150), blur=26, offset=14, opacity=0.5)
    d = ImageDraw.Draw(canvas)
    d.text((140, 390), "Pillar", font=font(220, "Bold"), fill=(255, 255, 255, 255))
    d.text((148, 650), "Your Mac's notch,", font=font(84, "Semibold"), fill=(235, 232, 250, 255))
    d.text((148, 750), "finally useful.", font=font(84, "Semibold"), fill=(235, 232, 250, 255))
    d.text((148, 930), "Native  \u00b7  Private  \u00b7  Open source", font=font(44, "Medium"), fill=(150, 146, 190, 255))
    island = rounded(fit(scene("music"), 1240), 36)
    paste_with_shadow(canvas, island, (1180, 330), blur=60, offset=34, opacity=0.65)
    canvas.convert("RGB").resize((1280, 640), Image.LANCZOS).save(os.path.join(OUT, "social-preview.png"), optimize=True)


# ---------------------------------------------------------------- stills
def make_stills():
    for name in ("home", "music", "clipboard"):
        fit(scene(name), 1640).save(os.path.join(OUT, name + ".png"), optimize=True)
    names = [("midnight", "home"), ("ocean", "theme-ocean"), ("forest", "theme-forest"),
             ("sunset", "theme-sunset"), ("violet", "theme-violet"), ("graphite", "theme-graphite")]
    cw, gap = 820, 40
    canvas = Image.new("RGBA", (cw * 3 + gap * 4, (cw // 2 + 70) * 2 + gap * 3), (0, 0, 0, 0))
    for i, (label, file) in enumerate(names):
        img = rounded(fit(scene(file), cw), 26)
        x = gap + (i % 3) * (cw + gap)
        y = gap + (i // 3) * (img.height + 70 + gap)
        paste_with_shadow(canvas, img, (x, y), blur=18, offset=10, opacity=0.45)
        ImageDraw.Draw(canvas).text((x + cw // 2, y + img.height + 34), label.capitalize(), font=font(30, "Medium"),
                                    fill=(150, 150, 160, 255), anchor="mm")
    canvas.save(os.path.join(OUT, "themes.png"), optimize=True)


# ---------------------------------------------------------------- tour GIF
def make_gif():
    width = 860
    cache = {}

    def frame(name):
        if name not in cache:
            bg = Image.new("RGBA", scene(name).size, (0, 0, 0, 255))
            bg.alpha_composite(scene(name))
            cache[name] = fit(bg, width).convert("RGB")
        return cache[name]

    frames = []

    def hold(name, n):
        frames.extend([frame(name)] * n)

    def fade(a, b, n):
        for i in range(1, n + 1):
            frames.append(Image.blend(frame(a), frame(b), i / (n + 1)))

    hold("home", 20)
    fade("home", "lyrics-00", 3)
    lyric = [f"lyrics-{i:02d}" for i in range(11)]
    for name in lyric:            # lyric lines change with a cut, never a crossfade
        hold(name, 6)
    fade(lyric[-1], "clipboard", 3)
    hold("clipboard", 22)
    fade("clipboard", "home", 3)
    sequence = ["home", "theme-ocean", "theme-forest", "theme-sunset", "theme-violet", "home"]
    for a, b in zip(sequence, sequence[1:]):
        hold(a, 9)
        fade(a, b, 2)
    with tempfile.TemporaryDirectory() as tmp:
        for i, f in enumerate(frames):
            f.save(os.path.join(tmp, f"f{i:04d}.png"))
        palette = os.path.join(tmp, "palette.png")
        src = os.path.join(tmp, "f%04d.png")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "10", "-i", src,
                        "-vf", "palettegen=max_colors=96:stats_mode=full", palette], check=True)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "10", "-i", src, "-i", palette,
                        "-lavfi", "paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle",
                        "-loop", "0", os.path.join(OUT, "tour.gif")], check=True)
    print("gif frames:", len(frames))


make_banner()
make_social()
make_stills()
make_gif()
for f in sorted(os.listdir(OUT)):
    print(f, os.path.getsize(os.path.join(OUT, f)) // 1024, "KB")
