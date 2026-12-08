"""Generates the game's printed/drawn 2D art (original, procedural) into assets/textures/art/.

    python tools/art/make_art.py

Outputs
  playmat.png      kid's road play-mat printed on the rug (towns, roads, park, river, roundabout)
  atlas.png        posters, crayon drawings, clock face, ruler + track strips, growth chart
  duvet.png        tileable duvet print (rockets, stars, planets)
  pillow.png       tileable pillowcase stripes
  decal_*.png      floor scuffs, crayon scribbles, stickers (Godot Decal textures)
  labels.png       packaging & labels for the house: cereal, juice, milk, shampoo, toothpaste, toy box,
                   crayon box, tissue print, stickers (ArtRegions.L, Mats.labels())
  ../../../src/map/art_regions.gd   UV rectangles of every atlas item (generated GDScript)
Everything is drawn at 2x and downsampled for anti-aliasing. Fonts: Lilita One / Fredoka (OFL).
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures", "art")
FONT = os.path.join(ROOT, "assets", "fonts", "LilitaOne-Regular.ttf")
FONT2 = os.path.join(ROOT, "assets", "fonts", "Fredoka.ttf")
SS = 2


def font(px):
    return ImageFont.truetype(FONT, int(px * SS))


def font2(px):
    return ImageFont.truetype(FONT2, int(px * SS))


def text2(d, x, y, s, size, fill, anchor="mm"):
    d.text((S(x), S(y)), s, font=font2(size), fill=fill, anchor=anchor)


def C(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def new(w, h, bg):
    # opaque art is drawn on RGB so translucent strokes BLEND (PIL replaces pixels on RGBA images)
    mode = "RGB" if len(bg) == 4 and bg[3] == 255 else "RGBA"
    im = Image.new(mode, (w * SS, h * SS), bg[:3] if mode == "RGB" else bg)
    return im, ImageDraw.Draw(im, "RGBA")


OUTK = 1  # output scale of done(): the same design at OUTK x the pixels (close-range HD outputs)


def done(im, w, h):
    return im.resize((w * OUTK, h * OUTK), Image.LANCZOS)


def hd(fn, *args, ss=4, out=2):
    """Runs a generator on a finer supersampling canvas and returns the same design `out` x larger."""
    global SS, OUTK
    old = (SS, OUTK)
    SS, OUTK = ss, out
    try:
        return fn(*args)
    finally:
        SS, OUTK = old


def S(v):
    return v * SS


def W(v):
    return max(1, int(round(v * SS)))


def box(d, x0, y0, x1, y1, fill, r=0, outline=None, width=0):
    d.rounded_rectangle([S(x0), S(y0), S(x1), S(y1)], radius=S(r), fill=fill, outline=outline, width=W(width))


def circ(d, x, y, r, fill, outline=None, width=0):
    d.ellipse([S(x - r), S(y - r), S(x + r), S(y + r)], fill=fill, outline=outline, width=W(width))


def poly(d, pts, fill, outline=None, width=0):
    d.polygon([(S(x), S(y)) for x, y in pts], fill=fill, outline=outline, width=W(width) if width else 1)


def line(d, pts, fill, width):
    d.line([(S(x), S(y)) for x, y in pts], fill=fill, width=W(width), joint="curve")
    for x, y in (pts[0], pts[-1]):
        circ(d, x, y, width / 2, fill)


def text(d, x, y, s, size, fill, outline=None, ow=0, anchor="mm"):
    f = font(size)
    if outline:
        d.text((S(x), S(y)), s, font=f, fill=fill, anchor=anchor, stroke_width=W(ow), stroke_fill=outline)
    else:
        d.text((S(x), S(y)), s, font=f, fill=fill, anchor=anchor)


def star_pts(cx, cy, ro, ri, n=5, rot=-90):
    pts = []
    for i in range(n * 2):
        a = math.radians(rot + 180.0 * i / n)
        r = ro if i % 2 == 0 else ri
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def grain(im, amount=10, seed=1, blur=0.6):
    """Adds subtle print/paper grain (works on the 2x canvas)."""
    from PIL import ImageChops
    w, h = im.size
    n = Image.effect_noise((max(w // 2, 1), max(h // 2, 1)), 40).resize((w, h), Image.BILINEAR)
    if blur:
        n = n.filter(ImageFilter.GaussianBlur(blur * SS))
    n = n.point(lambda v: max(0, min(255, int(128 + (v - 128) * amount / 40))))
    rgb = im.convert("RGB")
    out = ImageChops.add(rgb, Image.merge("RGB", (n, n, n)), 1.0, -128)
    if im.mode == "RGBA":
        out = out.convert("RGBA")
        out.putalpha(im.split()[3])
    return out

# ---------------------------------------------------------------------------------------------
# Crayon drawing helpers: wobbly thick strokes with waxy gaps.
def crayon_line(d, pts, col, width, rnd, passes=3):
    for p in range(passes):
        jit = [(x + rnd.uniform(-1.2, 1.2), y + rnd.uniform(-1.2, 1.2)) for x, y in pts]
        a = 150 + rnd.randint(0, 80)
        line(d, jit, col[:3] + (a,), width * rnd.uniform(0.55, 0.9))


def crayon_fill(d, pts, col, rnd, spacing=5, angle=None):
    """Scribble-hatch fill of a polygon (clipped approximately by bounding test)."""
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    ang = angle if angle is not None else rnd.uniform(-0.6, 0.6)
    ca, sa = math.cos(ang), math.sin(ang)
    mask = Image.new("L", d.im.size, 0)
    ImageDraw.Draw(mask).polygon([(S(x), S(y)) for x, y in pts], fill=255)
    layer = Image.new("RGBA", d.im.size, (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    diag = math.hypot(x1 - x0, y1 - y0)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    t = -diag
    while t < diag:
        ax, ay = cx + ca * -diag - sa * t, cy + sa * -diag + ca * t
        bx, by = cx + ca * diag - sa * t, cy + sa * diag + ca * t
        a = 120 + rnd.randint(0, 100)
        ld.line([(S(ax), S(ay)), (S(bx), S(by))], fill=col[:3] + (a,), width=W(rnd.uniform(2.0, 3.6)))
        t += spacing * rnd.uniform(0.7, 1.2)
    return layer, mask


def paste_fill(im, layer_mask):
    layer, mask = layer_mask
    im.paste(layer, (0, 0), Image.composite(layer, Image.new("RGBA", layer.size, (0, 0, 0, 0)), mask))


def paper(w, h, seed, tint=(250, 248, 240)):
    im, d = new(w, h, tint + (255,))
    rnd = random.Random(seed)
    for _ in range(int(w * h / 900)):  # paper fibres
        x, y = rnd.uniform(0, w), rnd.uniform(0, h)
        a = rnd.uniform(0, math.pi)
        l = rnd.uniform(2, 7)
        c = rnd.randint(205, 235)
        d.line([(S(x), S(y)), (S(x + math.cos(a) * l), S(y + math.sin(a) * l))], fill=(c, c, c - 6, 60), width=1)
    return im, d


# ---------------------------------------------------------------------------------------------
def playmat(w=2048, h=1408):
    rnd = random.Random(7)
    im, d = new(w, h, C("#7cc46b"))
    # grass texture: darker/lighter blades
    for _ in range(9000):
        x, y = rnd.uniform(0, w), rnd.uniform(0, h)
        c = rnd.choice([C("#6db85d", 120), C("#8fd07c", 120), C("#75be63", 110)])
        d.line([(S(x), S(y)), (S(x + rnd.uniform(-2, 2)), S(y - rnd.uniform(3, 7)))], fill=c, width=W(1.4))
    road = C("#5b6068")
    edge = C("#f3d04a")
    m = 110  # outer margin of the loop road
    rw = 104  # road width
    cx, cy = w / 2, h / 2
    # river (diagonal, bottom-left) with banks
    river = [(0, h * 0.70), (w * 0.18, h * 0.66), (w * 0.32, h * 0.78), (w * 0.40, h), (0, h)]
    poly(d, [(x, y - 14) for x, y in river[:4]] + [(w * 0.40 + 16, h), (0, h)], C("#d9c38e"))
    poly(d, river, C("#4fa7e3"))
    for i in range(60):
        x = rnd.uniform(0, w * 0.36)
        y = rnd.uniform(h * 0.76, h * 0.98)
        if y > h * 0.70 + (x / w) * 60:
            line(d, [(x, y), (x + 10, y - 3), (x + 20, y)], C("#a7d8f7", 200), 3)
    # loop road (rounded rectangle ring)
    box(d, m, m, w - m, h - m, road, r=170)
    box(d, m + rw, m + rw, w - m - rw, h - m - rw, C("#7cc46b"), r=90)
    # cross streets
    box(d, cx - rw / 2, m, cx + rw / 2, h - m, road)
    box(d, m, cy - rw / 2, w - m, cy + rw / 2, road)
    # roundabout in the middle (KOTH hill sits here)
    circ(d, cx, cy, 190, road)
    circ(d, cx, cy, 104, C("#8fd07c"), outline=C("#ffffff"), width=10)
    circ(d, cx, cy, 52, C("#5fae50"))
    circ(d, cx - 14, cy - 16, 22, C("#7fd06a"))
    # dashed centre lines
    def dashes(x0, y0, x1, y1, step=46, ln=24):
        L = math.hypot(x1 - x0, y1 - y0)
        n = int(L / step)
        for i in range(n):
            t0 = (i * step) / L
            t1 = (i * step + ln) / L
            line(d, [(x0 + (x1 - x0) * t0, y0 + (y1 - y0) * t0), (x0 + (x1 - x0) * t1, y0 + (y1 - y0) * t1)], C("#ffffff"), 6)
    dashes(m + 200, m + rw / 2, cx - 240, m + rw / 2)
    dashes(cx + 240, m + rw / 2, w - m - 200, m + rw / 2)
    dashes(m + 200, h - m - rw / 2, cx - 240, h - m - rw / 2)
    dashes(cx + 240, h - m - rw / 2, w - m - 200, h - m - rw / 2)
    dashes(m + rw / 2, m + 200, m + rw / 2, cy - 240)
    dashes(m + rw / 2, cy + 240, m + rw / 2, h - m - 200)
    dashes(w - m - rw / 2, m + 200, w - m - rw / 2, cy - 240)
    dashes(w - m - rw / 2, cy + 240, w - m - rw / 2, h - m - 200)
    dashes(cx, m + rw + 30, cx, cy - 210)
    dashes(cx, cy + 210, cx, h - m - rw - 30)
    dashes(m + rw + 30, cy, cx - 210, cy)
    dashes(cx + 210, cy, w - m - rw - 30, cy)
    # zebra crossings near the roundabout
    for (x, y, horiz) in [(cx, cy - 240, True), (cx, cy + 240, True), (cx - 260, cy, False), (cx + 260, cy, False)]:
        for i in range(-4, 5):
            if horiz:
                box(d, x + i * 20 - 6, y - 22, x + i * 20 + 6, y + 22, C("#ffffff"), r=2)
            else:
                box(d, x - 22, y + i * 20 - 6, x + 22, y + i * 20 + 6, C("#ffffff"), r=2)
    # bridge over the river where the loop road crosses it
    # blocks of the town (inside the loop): 4 quadrants
    quads = [
        (m + rw + 40, m + rw + 40, cx - rw / 2 - 40, cy - rw / 2 - 40),
        (cx + rw / 2 + 40, m + rw + 40, w - m - rw - 40, cy - rw / 2 - 40),
        (m + rw + 40, cy + rw / 2 + 40, cx - rw / 2 - 40, h - m - rw - 40),
        (cx + rw / 2 + 40, cy + rw / 2 + 40, w - m - rw - 40, h - m - rw - 40),
    ]
    roof_cols = ["#e8594f", "#f2a33a", "#5aa0e6", "#b483e0", "#f4d35e", "#ef7fae", "#6cc7b8"]

    def building(x0, y0, x1, y1, col):
        box(d, x0 + 8, y0 + 10, x1 + 8, y1 + 10, (0, 0, 0, 50), r=10)  # drop shadow
        box(d, x0, y0, x1, y1, C(col), r=10, outline=(40, 40, 50, 255), width=4)
        box(d, x0 + 14, y0 + 14, x1 - 14, y1 - 14, C(col).__class__(int(v * 0.88) if i < 3 else v for i, v in enumerate(C(col))), r=6)
        # rooftop details
        for _ in range(rnd.randint(1, 3)):
            bx = rnd.uniform(x0 + 24, max(x0 + 25, x1 - 60))
            by = rnd.uniform(y0 + 24, max(y0 + 25, y1 - 60))
            box(d, bx, by, bx + 34, by + 26, C("#d7dbe0"), r=4, outline=C("#8a9099"), width=2)
            circ(d, bx + 17, by + 13, 8, C("#9aa1aa"))

    def tree(x, y, r):
        circ(d, x + 6, y + 8, r, (0, 0, 0, 55))
        circ(d, x, y, r, C("#3f9b45"), outline=C("#2f7a35"), width=3)
        circ(d, x - r * 0.3, y - r * 0.3, r * 0.45, C("#58b65c"))

    # quadrant 0: houses + trees
    q = quads[0]
    building(q[0], q[1], q[0] + 220, q[1] + 170, roof_cols[0])
    building(q[0] + 250, q[1], q[2], q[1] + 150, roof_cols[1])
    building(q[0], q[1] + 210, q[0] + 180, q[3], roof_cols[2])
    for i in range(6):
        tree(rnd.uniform(q[0] + 220, q[2] - 30), rnd.uniform(q[1] + 190, q[3] - 30), rnd.uniform(22, 34))
    # quadrant 1: park with pond and paths
    q = quads[1]
    box(d, q[0], q[1], q[2], q[3], C("#93d27f"), r=30)
    d.ellipse([S(q[0] + 120), S(q[1] + 60), S(q[2] - 120), S(q[3] - 60)], fill=C("#6cc0ee"), outline=C("#d9c38e"), width=W(10))
    for i in range(10):
        a = i / 10 * math.tau
        tree((q[0] + q[2]) / 2 + math.cos(a) * (q[2] - q[0]) * 0.42, (q[1] + q[3]) / 2 + math.sin(a) * (q[3] - q[1]) * 0.40, rnd.uniform(20, 30))
    # quadrant 2: soccer field
    q = quads[2]
    box(d, q[0], q[1], q[2], q[3], C("#5fb653"), r=8)
    for i in range(8):
        if i % 2 == 0:
            x0 = q[0] + (q[2] - q[0]) * i / 8
            box(d, x0, q[1], x0 + (q[2] - q[0]) / 8, q[3], C("#69c05c"))
    box(d, q[0] + 16, q[1] + 16, q[2] - 16, q[3] - 16, None, r=4, outline=C("#ffffff"), width=6)
    fx = (q[0] + q[2]) / 2
    line(d, [(fx, q[1] + 16), (fx, q[3] - 16)], C("#ffffff"), 6)
    circ(d, fx, (q[1] + q[3]) / 2, 50, None, outline=C("#ffffff"), width=6)
    for gx, sgn in ((q[0] + 16, 1), (q[2] - 16, -1)):
        box(d, min(gx, gx + sgn * 70), (q[1] + q[3]) / 2 - 80, max(gx, gx + sgn * 70), (q[1] + q[3]) / 2 + 80, None, outline=C("#ffffff"), width=6)
    # quadrant 3: shops + parking lot + helipad building
    q = quads[3]
    building(q[0], q[1], q[0] + 200, q[1] + 200, roof_cols[3])
    circ(d, q[0] + 100, q[1] + 100, 60, C("#f4d35e"), outline=C("#ffffff"), width=8)
    text(d, q[0] + 100, q[1] + 104, "H", 70, C("#ffffff"))
    building(q[0] + 230, q[1], q[2], q[1] + 120, roof_cols[4])
    box(d, q[0] + 230, q[1] + 150, q[2], q[3], C("#6d727a"), r=8)
    for i in range(7):
        x = q[0] + 250 + i * ((q[2] - q[0] - 270) / 7)
        line(d, [(x, q[1] + 160), (x, q[1] + 230)], C("#ffffff"), 5)
        line(d, [(x, q[3] - 70), (x, q[3] - 10)], C("#ffffff"), 5)
    # outer ring: trees, a few houses, a train track along the top edge
    ty = 46
    box(d, 30, ty - 14, w - 30, ty + 14, C("#a37a52"))
    for x in range(40, w - 30, 26):
        box(d, x, ty - 20, x + 10, ty + 20, C("#7a5634"), r=2)
    line(d, [(30, ty - 9), (w - 30, ty - 9)], C("#b9bec6"), 5)
    line(d, [(30, ty + 9), (w - 30, ty + 9)], C("#b9bec6"), 5)
    for i in range(14):
        tree(rnd.uniform(w * 0.45, w - 60), rnd.uniform(h - 95, h - 40), rnd.uniform(18, 26))
    for i in range(8):
        tree(rnd.uniform(40, 90), rnd.uniform(140, h * 0.6), rnd.uniform(18, 24))
        tree(rnd.uniform(w - 90, w - 40), rnd.uniform(140, h - 140), rnd.uniform(18, 24))
    # little cars parked on the roads
    car_cols = ["#e8594f", "#f4d35e", "#5aa0e6", "#ffffff", "#9b6fd6"]
    for (x, y) in [(cx - 520, m + 30), (cx + 420, h - m - 70), (m + 30, cy + 380)]:
        col = C(rnd.choice(car_cols))
        box(d, x, y, x + 70, y + 40, col, r=12, outline=(40, 40, 50, 255), width=3)
        box(d, x + 18, y + 8, x + 52, y + 32, C("#bfe3ff"), r=6)
    # stitched border
    box(d, 8, 8, w - 8, h - 8, None, r=40, outline=C("#3b6fd1"), width=22)
    for i in range(0, int(2 * (w + h)), 30):
        pass
    d.rounded_rectangle([S(22), S(22), S(w - 22), S(h - 22)], radius=S(30), outline=(255, 255, 255, 200), width=W(3))
    im = grain(im, amount=8, seed=3)
    return done(im, w, h)


# ---------------------------------------------------------------------------------------------
def poster_space(w, h):
    rnd = random.Random(11)
    im, d = new(w, h, C("#1d2459"))
    for i in range(h):  # gradient
        t = i / h
        col = (int(29 + 40 * t), int(36 + 20 * t), int(89 + 60 * t), 255)
        d.line([(0, S(i)), (S(w), S(i))], fill=col, width=SS)
    for _ in range(140):
        x, y = rnd.uniform(0, w), rnd.uniform(0, h)
        r = rnd.choice([1.2, 1.6, 2.2, 3.2])
        circ(d, x, y, r, (255, 255, 230, rnd.randint(150, 255)))
    for _ in range(6):
        poly(d, star_pts(rnd.uniform(20, w - 20), rnd.uniform(20, h * 0.6), 10, 4), C("#fff3a8"))
    # ringed planet
    px, py, pr = w * 0.72, h * 0.28, w * 0.16
    d.ellipse([S(px - pr * 2), S(py - pr * 0.5), S(px + pr * 2), S(py + pr * 0.5)], outline=C("#f8c97a"), width=W(10))
    circ(d, px, py, pr, C("#ef8a5a"))
    for k in range(3):
        d.chord([S(px - pr), S(py - pr), S(px + pr), S(py + pr)], 200 + k * 10, 340 - k * 10, fill=C("#f6a873"))
    d.arc([S(px - pr * 2), S(py - pr * 0.5), S(px + pr * 2), S(py + pr * 0.5)], 0, 180, fill=C("#f8c97a"), width=W(10))
    # moon
    circ(d, w * 0.2, h * 0.2, w * 0.08, C("#dfe6f2"))
    circ(d, w * 0.2 + 10, h * 0.2 - 6, w * 0.02, C("#bcc6d8"))
    circ(d, w * 0.2 - 12, h * 0.2 + 12, w * 0.015, C("#bcc6d8"))
    # rocket
    rx, ry = w * 0.42, h * 0.58
    rot = math.radians(-28)

    def R(x, y):
        return (rx + x * math.cos(rot) - y * math.sin(rot), ry + x * math.sin(rot) + y * math.cos(rot))
    poly(d, [R(-26, 120), R(0, 190), R(26, 120)], C("#ffb33b"))  # flame
    poly(d, [R(-14, 120), R(0, 160), R(14, 120)], C("#fff0a0"))
    poly(d, [R(-40, 60), R(-80, 130), R(-36, 118)], C("#e8594f"))
    poly(d, [R(40, 60), R(80, 130), R(36, 118)], C("#e8594f"))
    poly(d, [R(-38, 120), R(-40, -40), R(0, -130), R(40, -40), R(38, 120)], C("#f4f4f8"), outline=C("#2c2f45"), width=4)
    poly(d, [R(-38, -38), R(0, -130), R(38, -38)], C("#e8594f"))
    c = R(0, 0)
    circ(d, c[0], c[1], 22, C("#5ec3f0"), outline=C("#2c2f45"), width=6)
    circ(d, c[0] - 7, c[1] - 7, 6, (255, 255, 255, 200))
    text(d, w / 2, h - 62, "TO THE STARS!", 54, C("#fff3a8"), outline=C("#2c2f45"), ow=4)
    return done(grain(im, 6, 5), w, h)


def poster_dino(w, h):
    rnd = random.Random(12)
    im, d = new(w, h, C("#bfe8ff"))
    for i in range(h):
        t = i / h
        d.line([(0, S(i)), (S(w), S(i))], fill=(int(191 + 50 * t), int(232 - 10 * t), int(255 - 120 * t), 255), width=SS)
    circ(d, w * 0.8, h * 0.18, 46, C("#ffd75e"))
    # volcano
    poly(d, [(w * 0.05, h * 0.62), (w * 0.28, h * 0.25), (w * 0.38, h * 0.25), (w * 0.62, h * 0.62)], C("#8b6a5a"))
    poly(d, [(w * 0.28, h * 0.25), (w * 0.33, h * 0.36), (w * 0.38, h * 0.25)], C("#f2683c"))
    for k in range(5):
        circ(d, w * 0.33 + rnd.uniform(-30, 30), h * 0.2 - k * 22, 20 + k * 6, (230, 230, 235, 220))
    # hills + ground
    d.ellipse([S(-w * 0.2), S(h * 0.55), S(w * 0.7), S(h * 1.1)], fill=C("#7cc46b"))
    d.ellipse([S(w * 0.3), S(h * 0.58), S(w * 1.3), S(h * 1.2)], fill=C("#69b85a"))
    box(d, 0, h * 0.78, w, h, C("#5fae50"))
    # long-neck dinosaur
    body = C("#5aa0e6")
    dx, dy = w * 0.48, h * 0.7
    d.ellipse([S(dx - 120), S(dy - 70), S(dx + 110), S(dy + 60)], fill=body, outline=C("#2c3e66"), width=W(5))
    line(d, [(dx + 60, dy - 30), (dx + 110, dy - 130), (dx + 130, dy - 220)], C("#5aa0e6"), 44)
    d.ellipse([S(dx + 100), S(dy - 262), S(dx + 190), S(dy - 205)], fill=body, outline=C("#2c3e66"), width=W(5))
    circ(d, dx + 160, dy - 240, 9, C("#ffffff"))
    circ(d, dx + 163, dy - 240, 5, C("#1b1b1b"))
    d.arc([S(dx + 150), S(dy - 232), S(dx + 182), S(dy - 214)], 20, 150, fill=C("#2c3e66"), width=W(4))
    line(d, [(dx - 100, dy), (dx - 180, dy + 20), (dx - 230, dy + 5)], C("#5aa0e6"), 26)
    for lx in (-70, -20, 40, 80):
        box(d, dx + lx - 16, dy + 20, dx + lx + 16, dy + 100, body, r=10, outline=C("#2c3e66"), width=4)
    for _ in range(9):
        circ(d, dx + rnd.uniform(-90, 80), dy + rnd.uniform(-50, 30), rnd.uniform(8, 14), C("#3f7fcc"))
    for k in range(7):
        poly(d, star_pts(dx - 80 + k * 30, dy - 70 + abs(k - 3) * 4, 16, 8, 3), C("#f4d35e"))
    text(d, w / 2, 70, "DINO PARK", 64, C("#ffffff"), outline=C("#2c3e66"), ow=5)
    return done(grain(im, 6, 6), w, h)


def poster_abc(w, h):
    im, d = new(w, h, C("#fff6e0"))
    cols = ["#e8594f", "#f2a33a", "#f4d35e", "#6cc06a", "#5aa0e6", "#9b6fd6", "#ef7fae"]
    letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    nx, ny = 7, 4
    cw, ch = (w - 40) / nx, (h - 110) / ny
    text(d, w / 2, 46, "MY ABC", 52, C("#e8594f"), outline=C("#ffffff"), ow=4)
    for i, L in enumerate(letters):
        x = 20 + (i % nx) * cw
        y = 90 + (i // nx) * ch
        col = C(cols[i % len(cols)])
        box(d, x + 6, y + 6, x + cw - 6, y + ch - 6, col, r=16, outline=C("#ffffff"), width=5)
        text(d, x + cw / 2, y + ch / 2 + 4, L, ch * 0.62, C("#ffffff"), outline=(0, 0, 0, 90), ow=2)
    box(d, 3, 3, w - 3, h - 3, None, r=18, outline=C("#f2a33a"), width=8)
    return done(grain(im, 6, 7), w, h)


def drawing_house(w, h, seed=21):
    rnd = random.Random(seed)
    im, d = paper(w, h, seed)
    # sun with rays
    sx, sy = w * 0.84, h * 0.18
    paste_fill(im, crayon_fill(d, [(sx + math.cos(a / 10 * math.tau) * 48, sy + math.sin(a / 10 * math.tau) * 48) for a in range(10)], C("#ffd23c"), rnd))
    for k in range(10):
        a = k / 10 * math.tau
        crayon_line(d, [(sx + math.cos(a) * 60, sy + math.sin(a) * 60), (sx + math.cos(a) * 92, sy + math.sin(a) * 92)], C("#f5a623"), 8, rnd)
    # grass
    for x in range(0, w, 9):
        crayon_line(d, [(x, h - 10), (x + rnd.uniform(-6, 6), h - 50 - rnd.uniform(0, 24))], C("#3fae49"), 6, rnd, 1)
    # house
    hx, hy, hw, hh = w * 0.22, h * 0.45, w * 0.36, h * 0.42
    paste_fill(im, crayon_fill(d, [(hx, hy), (hx + hw, hy), (hx + hw, hy + hh), (hx, hy + hh)], C("#f0a3c0"), rnd))
    crayon_line(d, [(hx, hy), (hx + hw, hy), (hx + hw, hy + hh), (hx, hy + hh), (hx, hy)], C("#c2185b"), 6, rnd)
    roof = [(hx - 26, hy), (hx + hw / 2, hy - hh * 0.62), (hx + hw + 26, hy)]
    paste_fill(im, crayon_fill(d, roof, C("#e53935"), rnd))
    crayon_line(d, roof + [roof[0]], C("#b71c1c"), 6, rnd)
    door = [(hx + hw * 0.4, hy + hh * 0.45), (hx + hw * 0.62, hy + hh * 0.45), (hx + hw * 0.62, hy + hh), (hx + hw * 0.4, hy + hh)]
    paste_fill(im, crayon_fill(d, door, C("#8d5524"), rnd))
    win = [(hx + hw * 0.08, hy + hh * 0.18), (hx + hw * 0.3, hy + hh * 0.18), (hx + hw * 0.3, hy + hh * 0.42), (hx + hw * 0.08, hy + hh * 0.42)]
    paste_fill(im, crayon_fill(d, win, C("#4fc3f7"), rnd))
    crayon_line(d, win + [win[0]], C("#1565c0"), 5, rnd)
    # flower + stick figure family
    fx, fy = w * 0.72, h * 0.72
    crayon_line(d, [(fx, fy), (fx, fy + 70)], C("#2e7d32"), 6, rnd)
    for k in range(6):
        a = k / 6 * math.tau
        paste_fill(im, crayon_fill(d, [(fx + math.cos(a) * 26 + math.cos(b / 6 * math.tau) * 12, fy + math.sin(a) * 26 + math.sin(b / 6 * math.tau) * 12) for b in range(6)], C("#ab47bc"), rnd))
    paste_fill(im, crayon_fill(d, [(fx + math.cos(b / 8 * math.tau) * 12, fy + math.sin(b / 8 * math.tau) * 12) for b in range(8)], C("#ffd23c"), rnd))
    px = w * 0.9
    crayon_line(d, [(px, h * 0.58), (px, h * 0.78)], C("#333333"), 5, rnd)
    crayon_line(d, [(px - 22, h * 0.66), (px + 22, h * 0.64)], C("#333333"), 5, rnd)
    crayon_line(d, [(px, h * 0.78), (px - 18, h * 0.92)], C("#333333"), 5, rnd)
    crayon_line(d, [(px, h * 0.78), (px + 18, h * 0.92)], C("#333333"), 5, rnd)
    d.ellipse([S(px - 16), S(h * 0.5), S(px + 16), S(h * 0.58)], outline=C("#333333"), width=W(5))
    return done(im, w, h)


def drawing_tank(w, h, seed=22):
    rnd = random.Random(seed)
    im, d = paper(w, h, seed, (252, 250, 236))
    # tank
    tx, ty = w * 0.12, h * 0.55
    body = [(tx, ty), (tx + w * 0.5, ty), (tx + w * 0.46, ty + h * 0.2), (tx + w * 0.04, ty + h * 0.2)]
    paste_fill(im, crayon_fill(d, body, C("#4caf50"), rnd))
    crayon_line(d, body + [body[0]], C("#1b5e20"), 6, rnd)
    tur = [(tx + w * 0.14, ty), (tx + w * 0.18, ty - h * 0.14), (tx + w * 0.34, ty - h * 0.14), (tx + w * 0.38, ty)]
    paste_fill(im, crayon_fill(d, tur, C("#66bb6a"), rnd))
    crayon_line(d, tur + [tur[0]], C("#1b5e20"), 6, rnd)
    crayon_line(d, [(tx + w * 0.34, ty - h * 0.08), (tx + w * 0.62, ty - h * 0.16)], C("#1b5e20"), 10, rnd)
    for k in range(5):
        d.ellipse([S(tx + w * 0.06 + k * w * 0.085), S(ty + h * 0.16), S(tx + w * 0.06 + k * w * 0.085 + 40), S(ty + h * 0.16 + 40)], outline=C("#333333"), width=W(5))
    # plane
    pxx, pyy = w * 0.62, h * 0.22
    crayon_line(d, [(pxx, pyy), (pxx + w * 0.26, pyy)], C("#1e88e5"), 22, rnd)
    crayon_line(d, [(pxx + w * 0.1, pyy - 50), (pxx + w * 0.14, pyy + 50)], C("#1e88e5"), 14, rnd)
    crayon_line(d, [(pxx + w * 0.02, pyy - 26), (pxx, pyy)], C("#1e88e5"), 10, rnd)
    for k in range(3):  # wobbly bullets line
        crayon_line(d, [(pxx - 30 - k * 40, pyy + 30 + k * 30), (pxx - 46 - k * 40, pyy + 40 + k * 30)], C("#f57c00"), 5, rnd, 1)
    # explosion scribble
    ex, ey = w * 0.82, h * 0.7
    pts = []
    for k in range(16):
        a = k / 16 * math.tau
        r = 70 if k % 2 == 0 else 36
        pts.append((ex + math.cos(a) * r, ey + math.sin(a) * r))
    paste_fill(im, crayon_fill(d, pts, C("#ffca28"), rnd))
    crayon_line(d, pts + [pts[0]], C("#e53935"), 6, rnd)
    text(d, w * 0.27, h * 0.12, "ME!", 64, C("#e53935"))
    crayon_line(d, [(w * 0.27, h * 0.2), (w * 0.25, h * 0.38)], C("#e53935"), 6, rnd)
    return done(im, w, h)


def drawing_rainbow(w, h, seed=23):
    rnd = random.Random(seed)
    im, d = paper(w, h, seed)
    cols = ["#e53935", "#fb8c00", "#fdd835", "#43a047", "#1e88e5", "#8e24aa"]
    cx, cy = w / 2, h * 0.95
    for i, c in enumerate(cols):
        r = w * 0.44 - i * 26
        pts = [(cx + math.cos(math.pi + a / 40 * math.pi) * r, cy + math.sin(math.pi + a / 40 * math.pi) * r) for a in range(41)]
        crayon_line(d, pts, C(c), 24, rnd, 2)
    for (x, y) in [(w * 0.12, h * 0.78), (w * 0.88, h * 0.78), (w * 0.5, h * 0.18)]:
        for k in range(5):
            circ(d, x + (k - 2) * 26, y + (abs(k - 2) * 8), 30, (255, 255, 255, 255), outline=C("#90a4ae"), width=3)
    return done(im, w, h)


def clock_face(s):
    im, d = new(s, s, (0, 0, 0, 0))
    circ(d, s / 2, s / 2, s / 2 - 2, C("#fffdf5"))
    for i in range(60):
        a = i / 60 * math.tau
        r0 = s * 0.44 if i % 5 else s * 0.40
        line(d, [(s / 2 + math.sin(a) * r0, s / 2 - math.cos(a) * r0), (s / 2 + math.sin(a) * s * 0.46, s / 2 - math.cos(a) * s * 0.46)], C("#3a3a4a"), 3 if i % 5 else 7)
    cols = ["#e8594f", "#f2a33a", "#5aa0e6", "#6cc06a"]
    for i in range(1, 13):
        a = i / 12 * math.tau
        text(d, s / 2 + math.sin(a) * s * 0.32, s / 2 - math.cos(a) * s * 0.32, str(i), s * 0.11, C(cols[i % 4]))
    return done(im, s, s)


def ruler_strip(w, h):
    im, d = new(w, h, C("#ffd54f"))
    n = 60
    for i in range(n + 1):
        x = 12 + (w - 24) * i / n
        ln = h * 0.5 if i % 10 == 0 else (h * 0.34 if i % 5 == 0 else h * 0.2)
        line(d, [(x, 2), (x, 2 + ln)], C("#3a3020"), 4 if i % 5 == 0 else 3)
        if i % 10 == 0 and 0 < i < n:
            text(d, x, h * 0.74, str(i // 10 * 5), h * 0.3, C("#3a3020"))
    box(d, 0, 0, w, h, None, outline=C("#e0a800"), width=3)
    return done(im, w, h)


def track_strip(w, h):
    im, d = new(w, h, C("#ff7a1a"))
    for i in range(14):
        x0 = 30 + i * (w - 60) / 14
        box(d, x0, h / 2 - 5, x0 + (w - 60) / 28, h / 2 + 5, C("#ffffff"), r=4)
    box(d, 0, 6, w, 14, C("#fff0e0"))
    box(d, 0, h - 14, w, h - 6, C("#fff0e0"))
    # chequered start line
    sq = h / 8
    for i in range(8):
        for j in range(2):
            if (i + j) % 2 == 0:
                box(d, 40 + j * sq, i * sq, 40 + (j + 1) * sq, (i + 1) * sq, C("#1b1b1b"))
            else:
                box(d, 40 + j * sq, i * sq, 40 + (j + 1) * sq, (i + 1) * sq, C("#ffffff"))
    return done(im, w, h)


def growth_chart(w, h):
    im, d = new(w, h, C("#fff8e7"))
    cols = ["#e8594f", "#f2a33a", "#f4d35e", "#6cc06a", "#5aa0e6", "#9b6fd6"]
    for i in range(6):
        box(d, 0, h * i / 6, 18, h * (i + 1) / 6, C(cols[i]))
    for i in range(0, 41):
        y = h - 10 - (h - 20) * i / 40
        ln = 40 if i % 5 == 0 else 22
        line(d, [(22, y), (22 + ln, y)], C("#5a4a3a"), 3)
        if i % 5 == 0 and i:
            text(d, 78, y, str(i * 3), 22, C("#5a4a3a"))
    for k, (y, c) in enumerate([(0.82, "#e8594f"), (0.6, "#5aa0e6"), (0.38, "#6cc06a")]):
        poly(d, star_pts(w * 0.72, h * y, 14, 6), C(c))
    return done(im, w, h)


def duvet(s=1024):
    rnd = random.Random(31)
    im, d = new(s, s, C("#4b84d6"))
    # soft diagonal stripes
    for k in range(-s, 2 * s, 128):
        poly(d, [(k, 0), (k + 64, 0), (k + 64 + s, s), (k + s, s)], C("#5590de"))
    items = []
    grid = 4
    for gy in range(grid):
        for gx in range(grid):
            x = (gx + 0.5) * s / grid + rnd.uniform(-30, 30)
            y = (gy + 0.5) * s / grid + rnd.uniform(-30, 30)
            items.append((x, y, (gx + gy) % 3))
    for (x, y, kind) in items:
        for ox in (-s, 0, s):  # wrap for tiling
            for oy in (-s, 0, s):
                X, Y = x + ox, y + oy
                if not (-120 < X < s + 120 and -120 < Y < s + 120):
                    continue
                if kind == 0:  # rocket
                    poly(d, [(X - 16, Y + 30), (X - 16, Y - 20), (X, Y - 48), (X + 16, Y - 20), (X + 16, Y + 30)], C("#ffffff"))
                    poly(d, [(X - 16, Y - 20), (X, Y - 48), (X + 16, Y - 20)], C("#ff6b5e"))
                    poly(d, [(X - 16, Y + 10), (X - 32, Y + 38), (X - 16, Y + 30)], C("#ff6b5e"))
                    poly(d, [(X + 16, Y + 10), (X + 32, Y + 38), (X + 16, Y + 30)], C("#ff6b5e"))
                    circ(d, X, Y - 4, 8, C("#9fe0ff"))
                    poly(d, [(X - 9, Y + 30), (X, Y + 52), (X + 9, Y + 30)], C("#ffcc3d"))
                elif kind == 1:
                    poly(d, star_pts(X, Y, 30, 13), C("#ffd84d"))
                else:
                    circ(d, X, Y, 26, C("#9bdc6e"))
                    d.arc([S(X - 46), S(Y - 12), S(X + 46), S(Y + 12)], 160, 380, fill=C("#ffffff"), width=W(5))
    for _ in range(120):
        x, y = rnd.uniform(0, s), rnd.uniform(0, s)
        circ(d, x, y, rnd.uniform(2, 4), (255, 255, 255, 200))
    return done(grain(im, 5, 9), s, s)


def pillow(s=512):
    im, d = new(s, s, C("#fbfbff"))
    for k in range(0, s, 64):
        box(d, 0, k, s, k + 26, C("#ffd1dc"))
        box(d, 0, k + 26, s, k + 32, C("#ffffff"))
    for k in range(0, s, 64):
        for j in range(0, s, 64):
            circ(d, j + 32, k + 48, 5, C("#ff9fb6"))
    return done(grain(im, 4, 10), s, s)


def decal_scuff(s=256, seed=41):
    rnd = random.Random(seed)
    im, d = new(s, s, (0, 0, 0, 0))
    for _ in range(26):
        x, y = rnd.uniform(40, s - 40), rnd.uniform(40, s - 40)
        a = rnd.uniform(-0.4, 0.4)
        l = rnd.uniform(30, 90)
        line(d, [(x, y), (x + math.cos(a) * l, y + math.sin(a) * l)], (30, 25, 20, rnd.randint(20, 60)), rnd.uniform(2, 6))
    im = im.filter(ImageFilter.GaussianBlur(SS * 1.2))
    return done(im, s, s)


def decal_scribble(s=512, seed=42, col="#e53935"):
    rnd = random.Random(seed)
    im, d = new(s, s, (0, 0, 0, 0))
    x, y = s * 0.2, s * 0.5
    pts = []
    for k in range(80):
        x += rnd.uniform(-14, 22)
        y += math.sin(k * 0.9) * 40 + rnd.uniform(-12, 12)
        x = min(max(x, 40), s - 40)
        y = min(max(y, 60), s - 60)
        pts.append((x, y))
    for p in range(3):
        crayon_line(d, pts, C(col), 12, rnd, 1)
    # a sun doodle
    cx, cy = s * 0.75, s * 0.25
    crayon_line(d, [(cx + math.cos(a / 20 * math.tau) * 36, cy + math.sin(a / 20 * math.tau) * 36) for a in range(21)], C("#fdd835"), 10, rnd)
    for k in range(8):
        a = k / 8 * math.tau
        crayon_line(d, [(cx + math.cos(a) * 46, cy + math.sin(a) * 46), (cx + math.cos(a) * 66, cy + math.sin(a) * 66)], C("#fdd835"), 8, rnd, 1)
    return done(im, s, s)


def decal_sticker(s=256, kind="star"):
    im, d = new(s, s, (0, 0, 0, 0))
    if kind == "star":
        poly(d, star_pts(s / 2, s / 2 + 8, s * 0.46, s * 0.2), C("#ffffff"))
        poly(d, star_pts(s / 2, s / 2 + 8, s * 0.4, s * 0.17), C("#ffcc2e"))
        poly(d, star_pts(s / 2 - 10, s / 2, s * 0.16, s * 0.07), (255, 255, 255, 160))
    elif kind == "heart":
        pts = []
        for i in range(60):
            t = i / 60 * math.tau
            x = 16 * math.sin(t) ** 3
            y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
            pts.append((s / 2 + x * s / 38, s / 2 + y * s / 38))
        poly(d, [(s / 2 + (x - s / 2) * 1.12, s / 2 + (y - s / 2) * 1.12) for x, y in pts], C("#ffffff"))
        poly(d, pts, C("#ff5c8a"))
    else:  # bolt
        pts = [(s * 0.55, s * 0.05), (s * 0.2, s * 0.55), (s * 0.46, s * 0.55), (s * 0.38, s * 0.95), (s * 0.8, s * 0.4), (s * 0.54, s * 0.4)]
        poly(d, [(x + (x - s / 2) * 0.1, y + (y - s / 2) * 0.1) for x, y in pts], C("#ffffff"))
        poly(d, pts, C("#3d8bff"))
    return done(im, s, s)


# ---------------------------------------------------------------------------------------------
BOOKS = [
    ("DINOS", "#5fae50", "dino"), ("SPACE", "#2a3a8f", "rocket"), ("PIRATES", "#8a4b2a", "anchor"),
    ("ABC", "#e8594f", "abc"), ("ROBOTS", "#7d8a99", "robot"), ("FAIRY TALES", "#c06bd6", "crown"),
    ("BUGS", "#f2a33a", "bug"), ("OCEAN", "#2f8fd6", "fish"), ("TRUCKS", "#f4c430", "truck"),
    ("MAGIC", "#4b2a7a", "wand"), ("CASTLES", "#b5503c", "castle"), ("1 2 3", "#36a3a0", "num"),
    ("ANIMALS", "#e07a3a", "paw"), ("JUNGLE", "#2e7d32", "tree"), ("STARS", "#1d2459", "star"),
    ("MONSTERS", "#6cbf3a", "monster"),
]


def book_icon(d, kind, cx, cy, s, rnd):
    w = C("#ffffff")
    if kind == "dino":
        d.ellipse([S(cx - s), S(cy - s * 0.4), S(cx + s * 0.6), S(cy + s * 0.5)], fill=w)
        line(d, [(cx + s * 0.3, cy - s * 0.1), (cx + s * 0.7, cy - s * 0.9)], w, s * 0.35)
        circ(d, cx + s * 0.8, cy - s * 0.95, s * 0.28, w)
        for k in (-0.6, -0.1, 0.3):
            box(d, cx + s * k - s * 0.1, cy + s * 0.3, cx + s * k + s * 0.1, cy + s * 0.8, w, r=4)
    elif kind == "rocket":
        poly(d, [(cx - s * 0.3, cy + s * 0.6), (cx - s * 0.3, cy - s * 0.3), (cx, cy - s), (cx + s * 0.3, cy - s * 0.3), (cx + s * 0.3, cy + s * 0.6)], w)
        poly(d, [(cx - s * 0.3, cy + s * 0.2), (cx - s * 0.65, cy + s * 0.75), (cx - s * 0.3, cy + s * 0.6)], w)
        poly(d, [(cx + s * 0.3, cy + s * 0.2), (cx + s * 0.65, cy + s * 0.75), (cx + s * 0.3, cy + s * 0.6)], w)
        circ(d, cx, cy - s * 0.15, s * 0.14, C("#2a3a8f"))
    elif kind == "anchor":
        line(d, [(cx, cy - s * 0.7), (cx, cy + s * 0.7)], w, s * 0.18)
        line(d, [(cx - s * 0.4, cy - s * 0.35), (cx + s * 0.4, cy - s * 0.35)], w, s * 0.16)
        d.arc([S(cx - s * 0.7), S(cy - s * 0.2), S(cx + s * 0.7), S(cy + s * 0.75)], 10, 170, fill=w, width=W(s * 0.16))
        circ(d, cx, cy - s * 0.85, s * 0.18, None, outline=w, width=s * 0.1)
    elif kind == "abc":
        for k, L in enumerate("ABC"):
            text(d, cx - s * 0.65 + k * s * 0.65, cy + (k % 2) * s * 0.2, L, s * 0.9, w)
    elif kind == "robot":
        box(d, cx - s * 0.6, cy - s * 0.55, cx + s * 0.6, cy + s * 0.55, w, r=s * 0.2)
        circ(d, cx - s * 0.25, cy - s * 0.1, s * 0.15, C("#7d8a99"))
        circ(d, cx + s * 0.25, cy - s * 0.1, s * 0.15, C("#7d8a99"))
        box(d, cx - s * 0.3, cy + s * 0.22, cx + s * 0.3, cy + s * 0.32, C("#7d8a99"))
        line(d, [(cx, cy - s * 0.55), (cx, cy - s * 0.85)], w, s * 0.08)
        circ(d, cx, cy - s * 0.9, s * 0.1, w)
    elif kind == "crown":
        poly(d, [(cx - s * 0.75, cy + s * 0.5), (cx - s * 0.75, cy - s * 0.3), (cx - s * 0.37, cy + s * 0.05), (cx, cy - s * 0.6), (cx + s * 0.37, cy + s * 0.05), (cx + s * 0.75, cy - s * 0.3), (cx + s * 0.75, cy + s * 0.5)], w)
    elif kind == "bug":
        d.ellipse([S(cx - s * 0.6), S(cy - s * 0.55), S(cx + s * 0.6), S(cy + s * 0.75)], fill=w)
        line(d, [(cx, cy - s * 0.5), (cx, cy + s * 0.75)], C("#f2a33a"), s * 0.06)
        for k in (-1, 1):
            for j in range(2):
                circ(d, cx + k * s * 0.3, cy + j * s * 0.4 - s * 0.05, s * 0.1, C("#f2a33a"))
        circ(d, cx, cy - s * 0.62, s * 0.25, w)
    elif kind == "fish":
        d.ellipse([S(cx - s * 0.7), S(cy - s * 0.4), S(cx + s * 0.4), S(cy + s * 0.4)], fill=w)
        poly(d, [(cx + s * 0.3, cy), (cx + s * 0.85, cy - s * 0.4), (cx + s * 0.85, cy + s * 0.4)], w)
        circ(d, cx - s * 0.4, cy - s * 0.08, s * 0.08, C("#2f8fd6"))
    elif kind == "truck":
        box(d, cx - s * 0.8, cy - s * 0.4, cx + s * 0.2, cy + s * 0.35, w, r=4)
        box(d, cx + s * 0.22, cy - s * 0.15, cx + s * 0.75, cy + s * 0.35, w, r=6)
        for k in (-0.5, 0.45):
            circ(d, cx + s * k, cy + s * 0.42, s * 0.18, C("#333333"), outline=w, width=3)
    elif kind == "wand":
        line(d, [(cx - s * 0.6, cy + s * 0.7), (cx + s * 0.2, cy - s * 0.1)], w, s * 0.12)
        poly(d, star_pts(cx + s * 0.32, cy - s * 0.28, s * 0.45, s * 0.2), C("#ffd84d"))
    elif kind == "castle":
        box(d, cx - s * 0.7, cy - s * 0.2, cx + s * 0.7, cy + s * 0.7, w)
        for k in (-0.7, 0.4):
            box(d, cx + s * k, cy - s * 0.6, cx + s * k + s * 0.3, cy - s * 0.1, w)
        box(d, cx - s * 0.15, cy + s * 0.25, cx + s * 0.15, cy + s * 0.7, C("#b5503c"), r=s * 0.15)
    elif kind == "num":
        for k, L in enumerate("123"):
            text(d, cx - s * 0.6 + k * s * 0.6, cy - (k % 2) * s * 0.2, L, s * 0.95, w)
    elif kind == "paw":
        d.ellipse([S(cx - s * 0.4), S(cy - s * 0.05), S(cx + s * 0.4), S(cy + s * 0.6)], fill=w)
        for k in range(4):
            a = math.radians(-150 + k * 40)
            circ(d, cx + math.cos(a) * s * 0.6, cy + math.sin(a) * s * 0.55, s * 0.17, w)
    elif kind == "tree":
        box(d, cx - s * 0.12, cy + s * 0.1, cx + s * 0.12, cy + s * 0.8, w)
        for (ox, oy, r) in ((0, -0.35, 0.45), (-0.35, -0.05, 0.35), (0.35, -0.05, 0.35)):
            circ(d, cx + ox * s, cy + oy * s, r * s, w)
    elif kind == "star":
        poly(d, star_pts(cx, cy, s * 0.8, s * 0.35), C("#ffd84d"))
        for _ in range(8):
            circ(d, cx + rnd.uniform(-s, s), cy + rnd.uniform(-s, s), 2.5, w)
    else:  # monster
        d.ellipse([S(cx - s * 0.7), S(cy - s * 0.7), S(cx + s * 0.7), S(cy + s * 0.7)], fill=w)
        circ(d, cx, cy - s * 0.15, s * 0.28, C("#6cbf3a"))
        circ(d, cx, cy - s * 0.15, s * 0.12, C("#1b1b1b"))
        d.chord([S(cx - s * 0.4), S(cy + s * 0.05), S(cx + s * 0.4), S(cy + s * 0.5)], 0, 180, fill=C("#6cbf3a"))
        for k in (-1, 1):
            poly(d, [(cx + k * s * 0.5, cy - s * 0.55), (cx + k * s * 0.85, cy - s * 1.0), (cx + k * s * 0.3, cy - s * 0.7)], w)


def books_atlas(bk=1.6, per_row=5, A=2048, H=2048):
    """16 designs: front cover (200x250 design units) + spine (40x250) each, rendered bk x larger, plus
    page-edge strips and an open page. Close-range pass: bk = 1.6 in a 2048 x 2048 atlas (books_hd.png,
    High); books.png is the same layout downscaled to 1024 x 1024 (Low), so the UV regions are shared."""
    rnd = random.Random(51)
    img = Image.new("RGBA", (A, H), (255, 255, 255, 255))
    regions = {}
    cw, sw, hh = 200, 40, 250
    TW, TH, CW = int((cw + sw) * bk), int(hh * bk), int(cw * bk)
    for i, (title, col, icon) in enumerate(BOOKS):
        row, colx = divmod(i, per_row)
        x0, y0 = colx * (TW + 16), row * (TH + 4)
        im, d = new(cw + sw, hh, C(col))
        dark = tuple(int(v * 0.72) for v in C(col)[:3]) + (255,)
        # cloth texture streaks
        for _ in range(500):
            y = rnd.uniform(0, hh)
            d.line([(S(0), S(y)), (S(cw + sw), S(y + rnd.uniform(-1, 1)))], fill=(255, 255, 255, 14) if rnd.random() < 0.5 else (0, 0, 0, 14), width=1)
        # spine: bands + vertical title
        box(d, cw, 0, cw + sw, hh, dark)
        for yb in (16, hh - 22):
            box(d, cw + 2, yb, cw + sw - 2, yb + 6, C("#ffd27a"))
        ts = Image.new("RGBA", (S(hh - 60), S(sw)), (0, 0, 0, 0))
        tdr = ImageDraw.Draw(ts)
        fs = font(min(26, 300 / max(len(title), 1)))
        tdr.text((ts.width / 2, ts.height / 2), title, font=fs, fill=C("#fff6e0"), anchor="mm")
        ts = ts.rotate(90, expand=True)
        im.paste(ts, (S(cw), S(30)), ts)
        # cover: frame, icon, title
        box(d, 10, 10, cw - 10, hh - 10, None, r=10, outline=(255, 255, 255, 120), width=3)
        book_icon(d, icon, cw / 2, hh * 0.42, 52, rnd)
        text(d, cw / 2, hh * 0.82, title, min(30, 320 / max(len(title), 1)), C("#ffffff"), outline=dark, ow=3)
        tile = done(grain(im, 6, i), TW, TH)
        img.paste(tile, (x0, y0))
        regions["cover_%d" % i] = (x0 / A, y0 / H, CW / A, TH / H)
        regions["spine_%d" % i] = ((x0 + CW) / A, y0 / H, (TW - CW) / A, TH / H)
    last_row, last_col = divmod(len(BOOKS) - 1, per_row)
    bx, by = (last_col + 1) * (TW + 16), last_row * (TH + 4)  # free space after the last book
    # page edges: cream with fine lines (used on the three open sides of the page block)
    pe, d = new(1024, 64, C("#f6f0dc"))
    for k in range(0, 64, 2):
        d.line([(0, S(k)), (S(1024), S(k))], fill=(200, 190, 165, 120), width=1)
    pw, ph = int(1024 * bk), int(64 * bk)
    img.paste(done(pe, pw, ph), (bx, by))
    regions["pages"] = (bx / A, by / H, pw / A, ph / H)
    # the same page edges turned 90 degrees (fore-edge of a standing book)
    pv, d = new(64, 400, C("#f6f0dc"))
    for k in range(0, 64, 2):
        d.line([(S(k), 0), (S(k), S(400))], fill=(200, 190, 165, 120), width=1)
    vw, vh = int(64 * bk), int(400 * bk)
    img.paste(done(pv, vw, vh), (bx, by + ph + 8))
    regions["pages_v"] = (bx / A, (by + ph + 8) / H, vw / A, vh / H)
    # an open page: a little picture and lines of "text"
    pg, d = new(200, 250, C("#fbf7ea"))
    box(d, 24, 22, 176, 104, C("#cfe8f7"), r=8)
    circ(d, 60, 50, 14, C("#ffd84d"))
    poly(d, [(30, 104), (90, 60), (130, 90), (150, 74), (176, 104)], C("#7cc46b"))
    for k in range(8):
        y = 124 + k * 14
        box(d, 24, y, 176 - (40 if k % 3 == 2 else 0), y + 6, (120, 112, 100, 150), r=3)
    gw, gh = int(200 * bk), int(250 * bk)
    img.paste(done(pg, gw, gh), (bx + vw + 16, by + ph + 8))
    regions["page"] = ((bx + vw + 16) / A, (by + ph + 8) / H, gw / A, gh / H)
    return img, regions


def livery_items():
    out = {}
    # army star in a ring (tank, trooper helmet decals)
    im, d = new(256, 256, (0, 0, 0, 0))
    circ(d, 128, 128, 112, None, outline=C("#f4f1e4"), width=16)
    poly(d, star_pts(128, 134, 96, 38), C("#f4f1e4"))
    out["army_star"] = done(im, 256, 256)
    # racing number discs
    for n in ("3", "7"):
        im, d = new(256, 256, (0, 0, 0, 0))
        circ(d, 128, 128, 122, C("#ffffff"))
        circ(d, 128, 128, 108, None, outline=C("#1b1b1b"), width=8)
        text(d, 128, 136, n, 170, C("#1b1b1b"))
        out["race_%s" % n] = done(im, 256, 256)
    # plane roundel
    im, d = new(256, 256, (0, 0, 0, 0))
    for r, c in ((122, "#ffffff"), (96, "#2f6fd6"), (64, "#ffffff"), (36, "#e8594f")):
        circ(d, 128, 128, r, C(c))
    out["roundel"] = done(im, 256, 256)
    # flame stripe (racer)
    im, d = new(512, 128, (0, 0, 0, 0))
    for k, c in enumerate(("#ffd23c", "#ff8a2a", "#e53935")):
        pts = [(0, 30 + k * 8), (300 - k * 40, 30 + k * 8)]
        for j in range(5):
            x = 300 - k * 40 + j * 40
            pts += [(x + 28, 10 + k * 10 + (j % 2) * 20), (x + 40, 64)]
        pts += [(300 - k * 40, 98 - k * 8), (0, 98 - k * 8)]
        poly(d, pts, C(c))
    out["flames"] = done(im, 512, 128)
    # hazard stripes (robot, plane)
    im, d = new(512, 64, C("#f4c430"))
    for x in range(-64, 576, 64):
        poly(d, [(x, 64), (x + 32, 0), (x + 64, 0), (x + 32, 64)], C("#1b1b1b"))
    out["hazard"] = done(im, 512, 64)
    # stencil text plate
    im, d = new(256, 96, (0, 0, 0, 0))
    text(d, 128, 50, "TB-07", 64, C("#f4f1e4"))
    out["stencil"] = done(im, 256, 96)
    # polka dots tile (doll dress), heart patch (teddy)
    im, d = new(256, 256, C("#ffffff"))
    for y in range(0, 256, 64):
        for x in range(0, 256, 64):
            circ(d, x + 32 + (16 if (y // 64) % 2 else 0), y + 32, 12, C("#ff7fb0"))
    out["polka"] = done(im, 256, 256)
    im, d = new(256, 256, (0, 0, 0, 0))
    pts = []
    for i in range(60):
        t = i / 60 * math.tau
        pts.append((128 + 16 * math.sin(t) ** 3 * 6.5, 128 - (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * 6.5))
    poly(d, pts, C("#ff6b8a"))
    for i in range(0, 60, 3):  # stitches
        x, y = pts[i]
        x2, y2 = 128 + (x - 128) * 0.88, 128 + (y - 128) * 0.88
        line(d, [(x2, y2), (x2 + 4, y2 + 2)], C("#ffffff"), 3)
    out["heart_patch"] = done(im, 256, 256)
    return out

def decal_scorch(s=256, seed=61):
    """Soot blotch for explosion marks: dark core, ragged rim, radial streaks (alpha)."""
    rnd = random.Random(seed)
    im = Image.new("RGBA", (s * SS, s * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    c = s / 2
    for k in range(70):  # radial soot streaks
        a = rnd.uniform(0, math.tau)
        l = rnd.uniform(0.25, 0.48) * s
        w = rnd.uniform(2, 7)
        line(d, [(c, c), (c + math.cos(a) * l, c + math.sin(a) * l)], (20, 16, 14, rnd.randint(70, 150)), w)
    for r in range(int(s * 0.36), 0, -3):  # layered blotch, darker inside
        t = 1.0 - r / (s * 0.36)
        pts = []
        for k in range(36):
            a = k / 36 * math.tau
            rr = r * (1.0 + rnd.uniform(-0.12, 0.12))
            pts.append((c + math.cos(a) * rr, c + math.sin(a) * rr))
        poly(d, pts, (14, 11, 10, int(40 + 60 * t)))
    im = im.filter(ImageFilter.GaussianBlur(SS * 0.9))
    return done(im, s, s)

def polka_tile(s=256):
    """Tileable tone-on-tone polka dots: white ground, soft grey dots (multiplied by the team colour)."""
    im, d = new(s, s, (255, 255, 255, 255))
    for (x, y) in ((64, 64), (192, 192), (192, 64 - 256), (64, 192)):
        pass
    for y in range(0, s + 64, 64):
        for x in range(0, s + 64, 64):
            ox = 32 if (y // 64) % 2 else 0
            circ(d, (x + ox) % (s + 64) - 0, y, 13, (196, 188, 200, 255))
            circ(d, (x + ox) % (s + 64) - 3, y - 3, 4, (232, 228, 236, 255))
    return done(im, s, s)


# ---------------------------------------------------------------------------------------------
# Packaging & labels (original designs, no real brands): cereal box, juice & milk cartons, shampoo,
# toothpaste, toy box for a wind-up robot, crayon box, tissue-box print, die-cut stickers.

def burst(d, cx, cy, ro, ri, n, fill, outline=None):
    poly(d, star_pts(cx, cy, ro, ri, n, rot=-90), fill, outline=outline, width=3 if outline else 0)


def stripes_bg(d, w, h, c1, c2, step=28, ang=0.5):
    box(d, 0, 0, w, h, c1)
    for k in range(-h, w + h, step * 2):
        poly(d, [(k, 0), (k + step, 0), (k + step - h * ang, h), (k - h * ang, h)], c2)


def cereal_front(w=360, h=480):
    im, d = new(w, h, C("#ffcf3f"))
    for k in range(18):  # sunburst rays
        a0 = math.radians(k * 20)
        a1 = math.radians(k * 20 + 10)
        poly(d, [(w / 2, h * 0.55), (w / 2 + math.cos(a0) * 600, h * 0.55 + math.sin(a0) * 600),
                 (w / 2 + math.cos(a1) * 600, h * 0.55 + math.sin(a1) * 600)], C("#ffe27a"))
    box(d, 0, 0, w, 120, C("#e8433c"))
    text(d, w / 2, 44, "TOYBOX", 52, C("#ffffff"), outline=C("#8e1f1a"), ow=5)
    text(d, w / 2, 96, "CRUNCH", 44, C("#ffe27a"), outline=C("#8e1f1a"), ow=5)
    cx, cy = w / 2, h * 0.66  # bowl of star-shaped cereal with a milk splash
    d.ellipse([S(cx - 130), S(cy - 30), S(cx + 130), S(cy + 30)], fill=C("#fdfdfb"))
    d.chord([S(cx - 130), S(cy - 120), S(cx + 130), S(cy + 110)], 0, 180, fill=C("#3d7be0"))
    rnd = random.Random(71)
    for _ in range(26):
        x = cx + rnd.uniform(-110, 110)
        y = cy + rnd.uniform(-34, 4)
        burst(d, x, y, 13, 6, 5, C(rnd.choice(["#f2a33a", "#e8594f", "#f4d35e", "#ef7fae"])), outline=C("#9a5b14"))
    for k in range(5):
        circ(d, cx + 100 + k * 9, cy - 46 - k * 12, 9 - k, C("#ffffff"))
    sx, sy = w * 0.2, h * 0.44  # spoon mascot
    d.ellipse([S(sx - 26), S(sy - 34), S(sx + 26), S(sy + 30)], fill=C("#c9d3df"), outline=C("#6b7685"), width=W(3))
    circ(d, sx - 9, sy - 6, 5, C("#1b1b1f"))
    circ(d, sx + 9, sy - 6, 5, C("#1b1b1f"))
    d.arc([S(sx - 12), S(sy - 2), S(sx + 12), S(sy + 16)], 20, 160, fill=C("#1b1b1f"), width=W(3))
    box(d, sx - 6, sy + 28, sx + 6, sy + 90, C("#c9d3df"), r=5)
    burst(d, w * 0.82, h * 0.33, 48, 34, 12, C("#e8433c"), outline=C("#ffffff"))
    text(d, w * 0.82, h * 0.33, "NEW!", 26, C("#ffffff"))
    text2(d, w / 2, h - 42, "crunchy stars - made with oats & honey", 15, C("#8e1f1a"))
    box(d, 3, 3, w - 3, h - 3, None, r=6, outline=C("#ffffff"), width=4)
    return done(grain(im, 7, 72), w, h)


def cereal_side(w=120, h=480):
    im, d = new(w, h, C("#fff6dc"))
    box(d, 0, 0, w, 70, C("#e8433c"))
    text(d, w / 2, 36, "TBC", 34, C("#ffffff"), outline=C("#8e1f1a"), ow=3)
    text2(d, w / 2, 96, "Fun facts", 16, C("#8e1f1a"))
    rnd = random.Random(73)
    y = 120
    while y < h - 80:
        box(d, 12, y, w - 12 - rnd.uniform(0, 40), y + 5, (150, 120, 90, 150), r=2)
        y += 13
    box(d, 14, h - 74, w - 14, h - 14, C("#ffffff"), r=6, outline=C("#3d7be0"), width=3)  # a little maze
    for k in range(4):
        line(d, [(22 + k * 20, h - 66), (22 + k * 20, h - 40 - (k % 2) * 16)], C("#3d7be0"), 3)
    return done(grain(im, 6, 74), w, h)


def carton(w, h, title, sub, col, accent, art, seed):
    im, d = new(w, h, C("#ffffff"))
    box(d, 0, 0, w, h * 0.28, C(col))
    words = title.split(" ")
    if len(words) == 2:
        text(d, w / 2, h * 0.085, words[0], 34, C("#ffffff"), outline=C(accent), ow=4)
        text(d, w / 2, h * 0.2, words[1], 34, C("#ffffff"), outline=C(accent), ow=4)
    else:
        text(d, w / 2, h * 0.14, title, min(42, 420 / max(len(title), 1)), C("#ffffff"), outline=C(accent), ow=4)
    art(d, w / 2, h * 0.6)
    text2(d, w / 2, h * 0.92, sub, 18, C(accent))
    box(d, 3, 3, w - 3, h - 3, None, r=6, outline=C(col), width=5)
    return done(grain(im, 6, seed), w, h)


def juice_art(d, cx, cy):
    circ(d, cx, cy + 10, 70, C("#e8433c"))
    circ(d, cx - 24, cy - 14, 16, C("#ff8a80"))
    box(d, cx - 5, cy - 82, cx + 5, cy - 52, C("#7a4a24"), r=3)
    poly(d, [(cx + 4, cy - 70), (cx + 46, cy - 92), (cx + 40, cy - 60)], C("#6cc06a"))
    text(d, cx, cy + 14, "100%", 30, C("#ffffff"))


def milk_art(d, cx, cy):
    # a friendly cow face
    for sx in (-1, 1):
        d.ellipse([S(cx + sx * 62 - 18), S(cy - 66), S(cx + sx * 62 + 18), S(cy - 44)], fill=C("#f4f4f0"), outline=C("#2a2a2e"), width=W(3))
    box(d, cx - 52, cy - 70, cx + 52, cy + 40, C("#ffffff"), r=40, outline=C("#2a2a2e"), width=3)
    circ(d, cx - 30, cy - 46, 16, C("#2a2a2e"))
    circ(d, cx + 34, cy - 20, 12, C("#2a2a2e"))
    circ(d, cx - 20, cy - 20, 6, C("#1b1b1f"))
    circ(d, cx + 20, cy - 20, 6, C("#1b1b1f"))
    d.ellipse([S(cx - 44), S(cy + 8), S(cx + 44), S(cy + 62)], fill=C("#ffb3c1"), outline=C("#2a2a2e"), width=W(3))
    circ(d, cx - 16, cy + 34, 6, C("#c45c74"))
    circ(d, cx + 16, cy + 34, 6, C("#c45c74"))


def shampoo(w=240, h=360):
    im, d = new(w, h, C("#7fd3e8"))
    rnd = random.Random(81)
    for _ in range(40):
        r = rnd.uniform(4, 22)
        circ(d, rnd.uniform(0, w), rnd.uniform(0, h), r, (255, 255, 255, 90), outline=(255, 255, 255, 200), width=2)
    box(d, 16, h * 0.18, w - 16, h * 0.5, C("#ffffff"), r=24)
    text(d, w / 2, h * 0.27, "BUBBLY", 40, C("#ef5b9c"), outline=C("#ffffff"), ow=2)
    text(d, w / 2, h * 0.41, "SUDS", 44, C("#2f8fd6"))
    cx, cy = w / 2, h * 0.72  # rubber duck
    d.ellipse([S(cx - 46), S(cy - 10), S(cx + 40), S(cy + 40)], fill=C("#ffd84d"))
    circ(d, cx + 22, cy - 18, 24, C("#ffd84d"))
    poly(d, [(cx + 42, cy - 22), (cx + 66, cy - 16), (cx + 42, cy - 8)], C("#f28c28"))
    circ(d, cx + 28, cy - 24, 4, C("#1b1b1f"))
    text2(d, w / 2, h - 22, "kids shampoo - gentle formula", 14, C("#1d4f7a"))
    return done(grain(im, 5, 82), w, h)


def toothpaste(w=300, h=100):
    im, d = new(w, h, C("#ffffff"))
    stripes_bg(d, w, h, C("#ffffff"), C("#d8f3ef"), 18, 0.3)
    box(d, 0, 0, 70, h, C("#36a3a0"))
    text(d, 35, h / 2, "ms", 34, C("#ffffff"))
    text(d, 180, h * 0.42, "MINTY SMILE", 30, C("#36a3a0"))
    text2(d, 180, h * 0.78, "fresh mint toothpaste", 15, C("#1d6b69"))
    return done(grain(im, 5, 83), w, h)


def toy_box(w=480, h=360):
    im, d = new(w, h, C("#2f6fd6"))
    stripes_bg(d, w, h, C("#2f6fd6"), C("#3a7ee6"), 30, 0.6)
    box(d, w * 0.36, 50, w - 26, h - 26, C("#cfe8f7"), r=16, outline=C("#ffffff"), width=6)  # window
    cx, cy = w * 0.67, h * 0.58  # the wind-up robot inside
    box(d, cx - 44, cy - 40, cx + 44, cy + 50, C("#c8ccd6"), r=10, outline=C("#6b7685"), width=3)
    box(d, cx - 34, cy - 100, cx + 34, cy - 46, C("#c8ccd6"), r=10, outline=C("#6b7685"), width=3)
    circ(d, cx - 14, cy - 74, 9, C("#ffd84d"), outline=C("#6b7685"), width=2)
    circ(d, cx + 14, cy - 74, 9, C("#ffd84d"), outline=C("#6b7685"), width=2)
    line(d, [(cx, cy - 100), (cx, cy - 124)], C("#6b7685"), 4)
    circ(d, cx, cy - 128, 8, C("#e8433c"))
    for k, c in enumerate(["#e8433c", "#ffd84d", "#6cc06a"]):
        circ(d, cx - 22 + k * 22, cy, 8, C(c))
    box(d, cx - 70, cy - 30, cx - 46, cy + 30, C("#c8ccd6"), r=8)
    box(d, cx + 46, cy - 30, cx + 70, cy + 30, C("#c8ccd6"), r=8)
    text(d, w * 0.19, 78, "ROBO", 50, C("#ffd84d"), outline=C("#0f2f6b"), ow=5)
    text(d, w * 0.19, 132, "PAL", 56, C("#ffffff"), outline=C("#0f2f6b"), ow=5)
    burst(d, w * 0.19, 230, 56, 40, 14, C("#e8433c"), outline=C("#ffffff"))
    text(d, w * 0.19, 222, "WIND", 20, C("#ffffff"))
    text(d, w * 0.19, 244, "IT UP!", 20, C("#ffffff"))
    text2(d, w * 0.19, h - 40, "ages 4+", 20, C("#ffffff"))
    return done(grain(im, 6, 91), w, h)


def toy_box_side(w=160, h=360):
    im, d = new(w, h, C("#ffd84d"))
    text(d, w / 2, 50, "ROBO", 34, C("#2f6fd6"))
    text(d, w / 2, 88, "PAL", 38, C("#e8433c"))
    for k, t in enumerate(["walks!", "beeps!", "lights!"]):
        burst(d, w / 2, 150 + k * 62, 28, 20, 10, C("#ffffff"))
        text2(d, w / 2, 150 + k * 62, t, 16, C("#2f6fd6"))
    box(d, 20, h - 50, w - 20, h - 20, C("#ffffff"), r=4)
    for k in range(14):  # bar code
        box(d, 26 + k * 8, h - 46, 29 + k * 8 + (k % 3), h - 26, C("#1b1b1f"))
    return done(grain(im, 6, 92), w, h)


def crayon_box_front(w=300, h=200):
    im, d = new(w, h, C("#2e9a4a"))
    box(d, 0, h * 0.62, w, h, C("#ffd84d"))
    d.chord([S(-40), S(h * 0.42), S(w + 40), S(h * 0.82)], 180, 360, fill=C("#ffd84d"))
    text(d, w / 2, h * 0.3, "CRAYONS", 50, C("#ffffff"), outline=C("#145c2a"), ow=5)
    cols = ["#e8433c", "#f2a33a", "#f4d35e", "#6cc06a", "#2f8fd6", "#9b6fd6", "#ef7fae", "#7a4a24"]
    for k, c in enumerate(cols):
        x = 30 + k * 31
        poly(d, [(x, h * 0.9), (x, h * 0.72), (x + 9, h * 0.62), (x + 18, h * 0.72), (x + 18, h * 0.9)], C(c), outline=C("#5a3a10"), width=2)
    text2(d, w * 0.86, h * 0.13, "12", 22, C("#ffd84d"))
    box(d, 3, 3, w - 3, h - 3, None, r=4, outline=C("#145c2a"), width=4)
    return done(grain(im, 7, 93), w, h)


def crayon_box_side(w=114, h=200):
    im, d = new(w, h, C("#2e9a4a"))
    box(d, 0, h * 0.62, w, h, C("#ffd84d"))
    text(d, w / 2, h * 0.32, "12", 40, C("#ffffff"), outline=C("#145c2a"), ow=4)
    text2(d, w / 2, h * 0.8, "colours", 16, C("#145c2a"))
    return done(grain(im, 6, 94), w, h)


def tissue_print(s=240):
    im, d = new(s, s, C("#fdf3f6"))
    rnd = random.Random(95)
    for _ in range(14):
        cx, cy = rnd.uniform(0, s), rnd.uniform(0, s)
        c = C(rnd.choice(["#ef7fae", "#9b6fd6", "#5aa0e6", "#6cc06a"]))
        for ox in (-s, 0, s):
            for oy in (-s, 0, s):
                for k in range(5):
                    a = math.radians(k * 72)
                    circ(d, cx + ox + math.cos(a) * 9, cy + oy + math.sin(a) * 9, 7, c)
                circ(d, cx + ox, cy + oy, 5, C("#ffd84d"))
    return done(grain(im, 4, 96), s, s)


def sticker(kind, s=160):
    im, d = new(s, s, (0, 0, 0, 0))
    c = s / 2
    if kind == "rocket":
        circ(d, c, c, c - 4, C("#ffffff"))
        circ(d, c, c, c - 14, C("#2a3a8f"))
        poly(d, [(c - 16, c + 40), (c - 16, c - 10), (c, c - 46), (c + 16, c - 10), (c + 16, c + 40)], C("#f4f4f0"))
        circ(d, c, c - 6, 8, C("#5aa0e6"))
        poly(d, [(c - 16, c + 12), (c - 34, c + 42), (c - 16, c + 40)], C("#e8433c"))
        poly(d, [(c + 16, c + 12), (c + 34, c + 42), (c + 16, c + 40)], C("#e8433c"))
        poly(d, [(c - 10, c + 40), (c, c + 64), (c + 10, c + 40)], C("#f2a33a"))
    elif kind == "smile":
        circ(d, c, c, c - 4, C("#ffffff"))
        circ(d, c, c, c - 14, C("#ffd84d"))
        circ(d, c - 20, c - 14, 9, C("#1b1b1f"))
        circ(d, c + 20, c - 14, 9, C("#1b1b1f"))
        d.arc([S(c - 34), S(c - 20), S(c + 34), S(c + 38)], 20, 160, fill=C("#1b1b1f"), width=W(7))
    elif kind == "dino":
        circ(d, c, c, c - 4, C("#ffffff"))
        circ(d, c, c, c - 14, C("#6cc06a"))
        d.ellipse([S(c - 40), S(c - 6), S(c + 22), S(c + 30)], fill=C("#2e7d32"))
        line(d, [(c + 10, c), (c + 30, c - 34)], C("#2e7d32"), 14)
        circ(d, c + 34, c - 38, 12, C("#2e7d32"))
        for k in (-28, -10, 8):
            box(d, c + k - 5, c + 20, c + k + 5, c + 40, C("#2e7d32"), r=3)
    else:  # rainbow
        box(d, 6, c - 50, s - 6, c + 52, C("#ffffff"), r=26)
        for k, col in enumerate(["#e8433c", "#f2a33a", "#f4d35e", "#6cc06a", "#2f8fd6"]):
            r = 60 - k * 9
            d.arc([S(c - r), S(c + 30 - r), S(c + r), S(c + 30 + r)], 180, 360, fill=C(col), width=W(9))
    return done(im, s, s)


def labels_atlas():
    A, H = 2048, 768
    img = Image.new("RGBA", (A, H), (255, 255, 255, 255))
    regions = {}

    def put(name, im, x, y):
        img.paste(im, (x, y), im if im.mode == "RGBA" else None)
        regions[name] = (x / A, y / H, im.width / A, im.height / H)

    put("cereal_front", cereal_front(), 0, 0)
    put("cereal_side", cereal_side(), 368, 0)
    put("juice", carton(240, 360, "APPLE JUICE", "no added sugar", "#e8433c", "#7a1f1a", juice_art, 75), 496, 0)
    put("milk", carton(240, 360, "FRESH MILK", "from happy cows", "#2f8fd6", "#123f73", milk_art, 76), 744, 0)
    put("shampoo", shampoo(), 992, 0)
    put("toy_box", toy_box(), 1240, 0)
    put("toy_box_side", toy_box_side(), 1728, 0)
    put("toothpaste", toothpaste(), 1240, 368)
    put("crayon_box", crayon_box_front(), 496, 368)
    put("crayon_box_side", crayon_box_side(), 804, 368)
    put("tissue", tissue_print(), 926, 368)
    for i, k in enumerate(("rocket", "smile", "dino", "rainbow")):
        put("sticker_" + k, sticker(k), 1548 + (i % 2) * 168, 368 + (i // 2) * 168)
    cb, d = new(128, 128, C("#c9a070"))  # plain cardboard (flaps, carton tops)
    rnd = random.Random(97)
    for _ in range(300):
        x, y = rnd.uniform(0, 128), rnd.uniform(0, 128)
        d.line([(S(x), S(y)), (S(x + rnd.uniform(-4, 4)), S(y + rnd.uniform(2, 6)))], fill=(120, 90, 50, 60), width=1)
    put("cardboard", done(cb, 128, 128), 1240, 476)
    return img, regions


# ---------------------------------------------------------------------------------------------
def main():
    os.makedirs(OUT, exist_ok=True)
    playmat().convert("RGB").save(os.path.join(OUT, "playmat.png"))
    duvet().convert("RGB").save(os.path.join(OUT, "duvet.png"))
    pillow().convert("RGB").save(os.path.join(OUT, "pillow.png"))
    decal_scuff().save(os.path.join(OUT, "decal_scuff.png"))
    decal_scribble().save(os.path.join(OUT, "decal_scribble.png"))
    decal_sticker(kind="star").save(os.path.join(OUT, "decal_star.png"))
    decal_sticker(kind="heart").save(os.path.join(OUT, "decal_heart.png"))
    decal_sticker(kind="bolt").save(os.path.join(OUT, "decal_bolt.png"))
    decal_scorch().save(os.path.join(OUT, "decal_scorch.png"))
    polka_tile().convert("RGB").save(os.path.join(OUT, "polka_tile.png"))

    A = 2048
    atlas = Image.new("RGBA", (A, A), (255, 255, 255, 255))
    regions = {}

    def put(name, img, x, y):
        atlas.paste(img, (x, y))
        regions[name] = (x / A, y / A, img.width / A, img.height / A)

    put("poster_space", poster_space(480, 640), 0, 0)
    put("poster_dino", poster_dino(480, 640), 496, 0)
    put("poster_abc", poster_abc(640, 480), 992, 0)
    put("clock", clock_face(384), 1648, 0)
    put("drawing_house", drawing_house(560, 420), 992, 496)
    put("drawing_tank", drawing_tank(560, 420), 0, 656)
    put("drawing_rainbow", drawing_rainbow(480, 360), 576, 656)
    put("growth", growth_chart(128, 1024), 1920, 400)
    put("ruler", ruler_strip(1900, 96), 0, 1440)
    put("track", track_strip(1900, 128), 0, 1552)
    lv = livery_items()
    x = 0
    for name in ("army_star", "race_3", "race_7", "roundel", "polka", "heart_patch"):
        put(name, lv[name], x, 1690)
        x += 264
    put("flames", lv["flames"].resize((448, 112), Image.LANCZOS), 1592, 1690)
    put("hazard", lv["hazard"].resize((448, 56), Image.LANCZOS), 1592, 1810)
    put("stencil", lv["stencil"], 1592, 1874)
    atlas.save(os.path.join(OUT, "atlas.png"))
    bimg, bregions = hd(books_atlas, out=1)
    bimg.convert("RGB").save(os.path.join(OUT, "books_hd.png"))
    bimg.convert("RGB").resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "books.png"))
    # close-range HD prints (High profile; Mats.hd() picks them, Low keeps the files above)
    hd(duvet).convert("RGB").save(os.path.join(OUT, "duvet_hd.png"))
    hd(pillow).convert("RGB").save(os.path.join(OUT, "pillow_hd.png"))
    pm = hd(playmat).convert("RGB")
    for qi, (qx, qy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
        pm.crop((qx * 2048, qy * 1408, qx * 2048 + 2048, qy * 1408 + 1408)).save(os.path.join(OUT, "playmat_q%d.png" % qi))
    limg, lregions = labels_atlas()
    limg.save(os.path.join(OUT, "labels.png"))

    gd = ["class_name ArtRegions", "extends RefCounted", "## GENERATED by tools/art/make_art.py - UV rects (x, y, w, h) in atlas.png.", "", "const ATLAS := \"res://assets/textures/art/atlas.png\"", "const R := {"]
    for k, (x, y, w, h) in regions.items():
        gd.append('\t"%s": Rect2(%.6f, %.6f, %.6f, %.6f),' % (k, x, y, w, h))
    gd.append("}")
    gd.append("")
    gd.append('const BOOKS := "res://assets/textures/art/books.png"')
    gd.append("const B := {")
    for k, (x, y, w, h) in bregions.items():
        gd.append('\t"%s": Rect2(%.6f, %.6f, %.6f, %.6f),' % (k, x, y, w, h))
    gd.append("}")
    gd.append("const BOOK_COUNT := %d" % len(BOOKS))
    gd.append("")
    gd.append('## Packaging & labels for the house (cereal, cartons, shampoo, toothpaste, toy box, crayon box,')
    gd.append('## tissue print, die-cut stickers with alpha): see Mats.labels() / Mats.label_decal().')
    gd.append('const LABELS := "res://assets/textures/art/labels.png"')
    gd.append("const L := {")
    for k, (x, y, w, h) in lregions.items():
        gd.append('\t"%s": Rect2(%.6f, %.6f, %.6f, %.6f),' % (k, x, y, w, h))
    gd.append("}")
    gd.append("const BOOK_COLORS := [" + ", ".join('Color("%s")' % c for _, c, _ in BOOKS) + "]")
    gd.append("")
    gd.append("")
    gd.append("static func px_aspect(name: String) -> float:")
    gd.append("\tvar r: Rect2 = R[name]")
    gd.append("\treturn r.size.x / r.size.y")
    with open(os.path.join(ROOT, "src", "map", "art_regions.gd"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(gd) + "\n")
    print("art written to", OUT, "regions:", len(regions))


if __name__ == "__main__":
    main()
