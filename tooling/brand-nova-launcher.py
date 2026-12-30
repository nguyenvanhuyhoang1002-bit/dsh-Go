#!/usr/bin/env python3
"""Generate NOVA's Android launcher artwork using the supplied rabbit mascot."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / "app/assets/nova/nova_mascot.gif"
RES = ROOT / "app/android/app/src/main/res"
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def make_art(size: int, mascot: Image.Image):
    bg = Image.new("RGBA", (size, size))
    pix = bg.load()
    for y in range(size):
        t = y / max(1, size - 1)
        for x in range(size):
            dx = (x - size * .34) / (size * .92)
            dy = (y - size * .22) / (size * .94)
            glow = max(0.0, 1.0 - (dx * dx + dy * dy) ** .5)
            a, b = (9, 16, 42), (35, 63, 142)
            pix[x, y] = (
                min(255, int(a[0] * (1-t) + b[0] * t + 8 * glow)),
                min(255, int(a[1] * (1-t) + b[1] * t + 24 * glow)),
                min(255, int(a[2] * (1-t) + b[2] * t + 38 * glow)), 255)
    draw = ImageDraw.Draw(bg)
    draw.ellipse((size*.07, size*.07, size*.93, size*.93),
                 outline=(87, 210, 255, 92), width=max(1, size//96))
    draw.ellipse((size*.10, size*.10, size*.90, size*.90),
                 outline=(173, 221, 255, 35), width=max(1, size//192))

    fg = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    halo = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(halo).ellipse((size*.18, size*.15, size*.82, size*.84),
                                fill=(45, 202, 255, 45))
    halo = halo.filter(ImageFilter.GaussianBlur(max(1, size*.07)))
    fg = Image.alpha_composite(fg, halo)
    scale = min(size*.66/mascot.width, size*.74/mascot.height)
    rabbit = mascot.resize((max(1, round(mascot.width*scale)),
                            max(1, round(mascot.height*scale))),
                           Image.Resampling.LANCZOS)
    x, y = (size-rabbit.width)//2, (size-rabbit.height)//2 + round(size*.012)
    shadow = Image.new("RGBA", rabbit.size, (0, 0, 0, 0))
    alpha = rabbit.getchannel("A").filter(ImageFilter.GaussianBlur(max(1, size*.025)))
    shadow.putalpha(alpha.point(lambda v: int(v*.35)))
    fg.alpha_composite(shadow, (x, y+max(1, size//72)))
    fg.alpha_composite(rabbit, (x, y))
    full = Image.alpha_composite(bg, fg)
    circle = full.copy()
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, size-1, size-1), fill=255)
    circle.putalpha(mask)
    return full, fg, circle


def main():
    if not ASSET.is_file():
        raise SystemExit(f"Exact NOVA mascot asset not found: {ASSET}")
    source = Image.open(ASSET).convert("RGBA")
    bounds = source.getchannel("A").getbbox()
    if not bounds:
        raise SystemExit("NOVA mascot is fully transparent")
    mascot = source.crop(bounds)
    for density, factor in DENSITIES.items():
        small_size = round(48 * factor)
        adaptive_size = round(108 * factor)
        full, _, circle = make_art(small_size, mascot)
        _, foreground, _ = make_art(adaptive_size, mascot)
        folder = RES / f"mipmap-{density}"
        folder.mkdir(parents=True, exist_ok=True)
        for name in ("ic_launcher", "ic_launcher_frost", "ic_launcher_ink", "ic_launcher_night"):
            full.convert("RGB").save(folder / f"{name}.png", optimize=True)
            circle.save(folder / f"{name}_round.png", optimize=True)
            foreground.save(folder / f"{name}_foreground.png", optimize=True)
    # Android 13 themed icons use the same supplied mascot as a single-colour alpha mask.
    mono_size = 108
    mono = Image.new("RGBA", (mono_size, mono_size), (0, 0, 0, 0))
    scale = min(mono_size * .68 / mascot.width, mono_size * .74 / mascot.height)
    rabbit = mascot.resize((max(1, round(mascot.width * scale)),
                            max(1, round(mascot.height * scale))),
                           Image.Resampling.LANCZOS)
    white = Image.new("RGBA", rabbit.size, (255, 255, 255, 255))
    white.putalpha(rabbit.getchannel("A"))
    mono.alpha_composite(white, ((mono_size-rabbit.width)//2,
                                 (mono_size-rabbit.height)//2))
    mono_dir = RES / "drawable-nodpi"
    mono_dir.mkdir(parents=True, exist_ok=True)
    mono.save(mono_dir / "ic_launcher_monochrome_mask.png", optimize=True)
    print("PASS: all NOVA launcher icons now use the supplied rabbit mascot.")


if __name__ == "__main__":
    main()
