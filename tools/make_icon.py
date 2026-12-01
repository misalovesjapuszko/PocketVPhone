#!/usr/bin/env python3
"""Draw PocketVPhone's icon from geometry only -- no bitmaps, no image models.

The mark is a virtual iPhone with a play mark: PocketVPhone runs iOS/iPadOS.
Everything is built from rounded rectangles, circles, triangles and gradients
in Pillow, at 4x, then reduced. The same geometry is written as an SVG beside
the preview so the icon can be re-drawn at any size.

    python3 tools/make_icon.py

Writes:
    docs/icon.png, docs/icon.svg                  preview and vector source
    docs/icon-1024.png                            opaque marketing size
    ios/Henge/Resources/AppIcon*.png              the flat icons Info.plist names
    ios/Henge/AppIcon.icon/Assets/l0.png, l1.png  Icon Composer layers
"""
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageDraw, ImageFilter
except ImportError:  # pragma: no cover - a clear message beats an import traceback
    raise SystemExit("Pillow is required: python3 -m pip install pillow")

ROOT = Path(__file__).resolve().parents[1]

# Palette (matches Theme.swift: night page, iris accent, signal teal).
NIGHT_TOP = (22, 27, 58)
NIGHT_BOTTOM = (6, 8, 18)
IRIS = (106, 92, 255)
BLUE = (61, 123, 255)
SIGNAL = (67, 229, 208)
BODY_TOP = (247, 249, 255)
BODY_BOTTOM = (198, 210, 241)
SCREEN_TOP = (12, 17, 39)
SCREEN_BOTTOM = (18, 31, 68)

SS = 4  # supersampling


def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def vertical_gradient(size, top, bottom):
    w, h = size
    image = Image.new("RGB", (1, h))
    draw = ImageDraw.Draw(image)
    for y in range(h):
        draw.point((0, y), fill=lerp(top, bottom, y / max(h - 1, 1)))
    return image.resize((w, h))


def radial_glow(size, center, radius, color, strength=1.0):
    """A soft circle of colour on black, for screen-blending onto the page."""
    w, h = size
    small = (max(w // 8, 1), max(h // 8, 1))
    layer = Image.new("RGB", small, (0, 0, 0))
    draw = ImageDraw.Draw(layer)
    cx, cy = center[0] * small[0] / w, center[1] * small[1] / h
    r = radius * small[0] / w
    for i in range(24, 0, -1):
        t = i / 24
        rr = r * t
        draw.ellipse((cx - rr, cy - rr, cx + rr, cy + rr),
                     fill=tuple(round(c * strength * (1 - t) ** 1.7) for c in color))
    return layer.filter(ImageFilter.GaussianBlur(radius=max(small[0] / 18, 1))).resize((w, h))


def backdrop(size):
    """Night sky with an iris haze at the top right and a signal hint low left."""
    grad = vertical_gradient(size, NIGHT_TOP, NIGHT_BOTTOM).convert("RGB")
    glow = radial_glow(size, (size[0] * 0.82, size[1] * 0.16), size[0] * 0.62, IRIS, 0.95)
    glow = ImageChops.add(glow, radial_glow(size, (size[0] * 0.12, size[1] * 0.9), size[0] * 0.5, SIGNAL, 0.33))
    return ImageChops.screen(grad, glow)


def device_geometry(s):
    """The centered phone: outer body and inner screen rectangles (rounded boxes)."""
    w, h = s * 0.46, s * 0.66
    x, y = (s - w) / 2, (s - h) / 2 + s * 0.015
    inset = s * 0.035
    return (x, y, x + w, y + h), (x + inset, y + inset, x + w - inset, y + h - inset), s * 0.105


def draw_mark(size, with_backdrop, with_sheen=False):
    """RGBA artwork at `size` (already supersampled)."""
    mode = "RGBA"
    image = Image.new(mode, size, (0, 0, 0, 0))
    if with_backdrop:
        image.alpha_composite(backdrop(size).convert("RGBA"))

    draw = ImageDraw.Draw(image)
    (bx0, by0, bx1, by1), (sx0, sy0, sx1, sy1), radius = device_geometry(size[0])
    s = size[0]

    # A soft shadow under the phone lifts it off the page.
    shadow = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((bx0, by0 + s * 0.022, bx1, by1 + s * 0.022),
                                             radius=radius, fill=(0, 0, 0, 150))
    image.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(s * 0.028)))

    # Body: a light metal slab. Build it as a gradient masked to a rounded rect.
    body = vertical_gradient((int(bx1 - bx0), int(by1 - by0)), BODY_TOP, BODY_BOTTOM).convert("RGBA")
    body_mask = Image.new("L", body.size, 0)
    ImageDraw.Draw(body_mask).rounded_rectangle((0, 0, body.size[0] - 1, body.size[1] - 1),
                                                radius=radius, fill=255)
    image.paste(body, (int(bx0), int(by0)), body_mask)

    # Screen: near-black glass with a faint blue wash.
    screen = vertical_gradient((int(sx1 - sx0), int(sy1 - sy0)), SCREEN_TOP, SCREEN_BOTTOM).convert("RGBA")
    screen_mask = Image.new("L", screen.size, 0)
    ImageDraw.Draw(screen_mask).rounded_rectangle((0, 0, screen.size[0] - 1, screen.size[1] - 1),
                                                  radius=radius * 0.74, fill=255)
    image.paste(screen, (int(sx0), int(sy0)), screen_mask)

    # Dynamic Island: a dark pill inside the body, above the glass.
    island_w, island_h = s * 0.115, s * 0.026
    island = (s / 2 - island_w / 2, by0 + s * 0.028, s / 2 + island_w / 2, by0 + s * 0.028 + island_h)
    draw.rounded_rectangle(island, radius=island_h / 2, fill=(6, 8, 18, 255))

    # Play mark, in the signal-to-iris sweep. A glow sits under it.
    cx, cy = (sx0 + sx1) / 2, (sy0 + sy1) / 2 + s * 0.004
    side = s * 0.165
    tri = [(cx - side * 0.42, cy - side * 0.60), (cx - side * 0.42, cy + side * 0.60),
           (cx + side * 0.62, cy)]

    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).polygon(tri, fill=(*SIGNAL, 190))
    image.alpha_composite(glow.filter(ImageFilter.GaussianBlur(s * 0.035)))

    # Gradient-fill the triangle by masking a diagonal gradient within its bounds.
    tri_image = Image.new("RGBA", size, (0, 0, 0, 0))
    minx, miny = min(p[0] for p in tri), min(p[1] for p in tri)
    maxx, maxy = max(p[0] for p in tri), max(p[1] for p in tri)
    bw, bh = max(int(maxx - minx), 1), max(int(maxy - miny), 1)
    grad = Image.new("RGB", (bw, bh))
    gd = ImageDraw.Draw(grad)
    for i in range(bw + bh):
        gd.line([(i, 0), (0, i)], fill=lerp(SIGNAL, IRIS, i / max(bw + bh - 1, 1)))
    tri_mask = Image.new("L", size, 0)
    ImageDraw.Draw(tri_mask).polygon(tri, fill=255)
    shifted_mask = Image.new("L", (bw, bh), 0)
    ImageDraw.Draw(shifted_mask).polygon([(x - minx, y - miny) for x, y in tri], fill=255)
    tri_image.paste(grad.convert("RGBA"), (int(minx), int(miny)), shifted_mask)
    image.alpha_composite(tri_image)

    # A thin specular edge along the body's top-left.
    if with_sheen:
        sheen = Image.new("RGBA", size, (0, 0, 0, 0))
        sd = ImageDraw.Draw(sheen)
        sd.arc((bx0 + s * 0.012, by0 + s * 0.012, bx1 - s * 0.012, by1 - s * 0.012),
               start=150, end=250, fill=(255, 255, 255, 90), width=max(int(s * 0.006), 1))
        image.alpha_composite(sheen)

    # Two quiet orbiting dots: signal above the phone, iris below left.
    dot = s * 0.020
    draw.ellipse((s * 0.225 - dot, s * 0.255 - dot, s * 0.225 + dot, s * 0.255 + dot),
                 fill=(*SIGNAL, 235))
    draw.ellipse((s * 0.775 - dot * 0.8, s * 0.735 - dot * 0.8, s * 0.775 + dot * 0.8, s * 0.735 + dot * 0.8),
                 fill=(*IRIS, 210))
    return image


def rounded(image, radius_fraction=0.2237):
    """Give the preview its iOS squircle-ish corner (the system masks the real icon)."""
    w, h = image.size
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius=round(w * radius_fraction), fill=255)
    out = image.copy()
    out.putalpha(mask)
    return out


def scaled(size, with_backdrop=True, with_sheen=False, corner=None):
    big = (size * SS, size * SS)
    image = draw_mark(big, with_backdrop=with_backdrop, with_sheen=with_sheen)
    image = image.resize((size, size), Image.LANCZOS)
    if corner:
        image = rounded(image, corner)
    return image


def svg():
    """The same geometry, vector, for the repository and future redraws."""
    s = 1024
    (bx0, by0, bx1, by1), (sx0, sy0, sx1, sy1), radius = device_geometry(s)
    island_w, island_h = s * 0.115, s * 0.026
    ix, iy = s / 2 - island_w / 2, by0 + s * 0.028
    cx, cy = (sx0 + sx1) / 2, (sy0 + sy1) / 2 + s * 0.004
    side = s * 0.165
    tri = [(cx - side * 0.42, cy - side * 0.60), (cx - side * 0.42, cy + side * 0.60),
           (cx + side * 0.62, cy)]
    dot = s * 0.020
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {s} {s}" width="{s}" height="{s}">
  <defs>
    <linearGradient id="night" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#161b3a"/><stop offset="1" stop-color="#060812"/>
    </linearGradient>
    <radialGradient id="haze" cx="0.82" cy="0.16" r="0.62">
      <stop offset="0" stop-color="#6a5cff" stop-opacity="0.85"/>
      <stop offset="1" stop-color="#6a5cff" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="body" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#f7f9ff"/><stop offset="1" stop-color="#c6d2f1"/>
    </linearGradient>
    <linearGradient id="glass" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#0c1127"/><stop offset="1" stop-color="#121f44"/>
    </linearGradient>
    <linearGradient id="play" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#43e5d0"/><stop offset="1" stop-color="#6a5cff"/>
    </linearGradient>
  </defs>
  <rect width="{s}" height="{s}" fill="url(#night)"/>
  <rect width="{s}" height="{s}" fill="url(#haze)"/>
  <rect x="{bx0:.1f}" y="{by0 + s * 0.022:.1f}" width="{bx1 - bx0:.1f}" height="{by1 - by0:.1f}" rx="{radius:.1f}" fill="#000" opacity="0.35"/>
  <rect x="{bx0:.1f}" y="{by0:.1f}" width="{bx1 - bx0:.1f}" height="{by1 - by0:.1f}" rx="{radius:.1f}" fill="url(#body)"/>
  <rect x="{sx0:.1f}" y="{sy0:.1f}" width="{sx1 - sx0:.1f}" height="{sy1 - sy0:.1f}" rx="{radius * 0.74:.1f}" fill="url(#glass)"/>
  <rect x="{ix:.1f}" y="{iy:.1f}" width="{island_w:.1f}" height="{island_h:.1f}" rx="{island_h / 2:.1f}" fill="#060812"/>
  <polygon points="{tri[0][0]:.1f},{tri[0][1]:.1f} {tri[1][0]:.1f},{tri[1][1]:.1f} {tri[2][0]:.1f},{tri[2][1]:.1f}" fill="url(#play)"/>
  <circle cx="{s * 0.225:.1f}" cy="{s * 0.255:.1f}" r="{dot:.1f}" fill="#43e5d0"/>
  <circle cx="{s * 0.775:.1f}" cy="{s * 0.735:.1f}" r="{dot * 0.8:.1f}" fill="#6a5cff"/>
</svg>
'''


def main():
    docs = ROOT / "docs"
    resources = ROOT / "ios/Henge/Resources"
    layers = ROOT / "ios/Henge/AppIcon.icon/Assets"
    for folder in (docs, resources, layers):
        folder.mkdir(parents=True, exist_ok=True)

    # Preview: rounded, on transparency, for the README and docs.
    scaled(512, corner=0.2237).save(docs / "icon.png", optimize=True)
    (docs / "icon.svg").write_text(svg())

    # The flat icons Info.plist names. Opaque squares: iOS masks the corners.
    for name, size in {
        "AppIcon60x60@2x.png": 120,
        "AppIcon60x60@3x.png": 180,
        "AppIcon76x76@2x~ipad.png": 152,
        "AppIcon83.5x83.5@2x~ipad.png": 167,
    }.items():
        scaled(size).convert("RGB").save(resources / name, optimize=True)

    # A full-size opaque square for store listings and README images; not bundled in the app.
    scaled(1024).convert("RGB").save(docs / "icon-1024.png", optimize=True)

    # Icon Composer: the device and play mark as a glass layer, plus a quiet sheen.
    scaled(1024, with_backdrop=False, with_sheen=False).save(layers / "l0.png", optimize=True)
    sheen = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    d = ImageDraw.Draw(sheen)
    d.ellipse((150, 80, 900, 620), fill=(255, 255, 255, 18))
    sheen.filter(ImageFilter.GaussianBlur(70)).save(layers / "l1.png", optimize=True)

    print("wrote docs/icon.png, docs/icon.svg and the AppIcon set")


if __name__ == "__main__":
    main()
