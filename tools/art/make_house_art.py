"""Generates the printed art and surface textures of the other rooms of the house (kitchen, bathroom,
living room). Original, procedural designs; invented brands only.

    python tools/art/make_house_art.py

Outputs (assets/textures/)
  art/house_atlas.png      labels and pictures: cereal boxes, soup can, milk carton, fridge drawings,
                           calendar, game board, shampoo labels, bath prints, paintings, photos, TV cartoon,
                           jigsaw, sheet music, board-game boxes
  art/house_plaid.png      tileable plaid (sofa throw blanket)
  art/house_rug.png        living-room rug print (fitted over the rug)
  art/house_rug_q0..3.png  the same rug at 4x in 2 x 2 quadrants (2048 max each) for toy-level close-ups
                           on Medium/High (Mats.fabric picks them); house_rug_x2.png = 2x for Low
  (--floors) house_checker/, house_octagon/, house_subway/, house_parquet/: tile / lino / parquet sets,
                           superseded by the material library and no longer shipped
  ../../src/map/rooms/house_art.gd   atlas UV rectangles (generated GDScript)
Reuses the drawing helpers of make_art.py (2x supersampling, Lilita One / Fredoka fonts).
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import make_art as A  # noqa: E402
from make_art import C, S, W, box, circ, crayon_fill, crayon_line, done, grain, line, new, paper, paste_fill, poly, star_pts, text  # noqa: E402

ROOT = A.ROOT
OUT = A.OUT
TEX = os.path.join(ROOT, "assets", "textures")
FREDOKA = os.path.join(ROOT, "assets", "fonts", "Fredoka.ttf")


def ftext(d, x, y, s, size, fill, anchor="mm"):
    f = ImageFont.truetype(FREDOKA, int(size * A.SS))
    d.text((S(x), S(y)), s, font=f, fill=fill, anchor=anchor)


def gradient(w, h, top, bottom):
    im = Image.new("RGB", (w * A.SS, h * A.SS))
    a = np.linspace(0, 1, h * A.SS)[:, None, None]
    t = np.array(C(top)[:3], dtype=float)[None, None, :]
    b = np.array(C(bottom)[:3], dtype=float)[None, None, :]
    arr = (t * (1 - a) + b * a) * np.ones((1, w * A.SS, 1))
    im = Image.fromarray(arr.astype(np.uint8), "RGB")
    return im, ImageDraw.Draw(im, "RGBA")


def bowl(d, cx, cy, r, col="#ffffff", milk="#fffdf6"):
    d.pieslice([S(cx - r), S(cy - r * 0.9), S(cx + r), S(cy + r * 0.9)], 0, 180, fill=C(col), outline=C("#2a2a3a"), width=W(3))
    d.ellipse([S(cx - r), S(cy - r * 0.22), S(cx + r), S(cy + r * 0.22)], fill=C(milk), outline=C("#2a2a3a"), width=W(3))


# ------------------------------------------------------------------------------------------------
# kitchen labels
CEREAL = [
    ("STAR", "PUFFS", "#2f6fd0", "#1d4fa8", "#ffd84d", "#ffb703"),
    ("CHOCO", "ROCKETS", "#8a3b2b", "#5d241a", "#ffd2a8", "#ff7b54"),
    ("HONEY", "LOOPS", "#ffb627", "#f08a24", "#ffffff", "#6b3e12"),
]


def cereal_front(k, w=240, h=340):
    w1, w2, top, bot, ink, ink2 = CEREAL[k]
    im, d = gradient(w, h, top, bot)
    rnd = random.Random(100 + k)
    # sunburst behind the bowl
    cx, cy = w / 2, h * 0.68
    for i in range(16):
        a0 = i / 16 * math.tau
        a1 = a0 + math.tau / 32
        poly(d, [(cx, cy), (cx + math.cos(a0) * 300, cy + math.sin(a0) * 300), (cx + math.cos(a1) * 300, cy + math.sin(a1) * 300)], (255, 255, 255, 28))
    text(d, w / 2, h * 0.12, w1, 58, C(ink), C("#1a1a2a"), 4)
    text(d, w / 2, h * 0.27, w2, 46, C(ink2), C("#1a1a2a"), 4)
    bowl(d, cx, cy, 82)
    # the cereal bits
    for i in range(16):
        x = cx + rnd.uniform(-68, 68)
        y = cy - rnd.uniform(2, 34) + abs(x - cx) * 0.18
        if k == 0:
            poly(d, star_pts(x, y, 13, 6, rot=rnd.uniform(-90, 0)), C("#ffd84d"), C("#c77d00"), 2)
        elif k == 1:
            poly(d, [(x - 6, y + 10), (x - 6, y - 4), (x, y - 14), (x + 6, y - 4), (x + 6, y + 10)], C("#6b3020"), C("#3a1810"), 2)
        else:
            circ(d, x, y, 10, C("#ffcf5a"), C("#b86b10"), 2)
            circ(d, x, y, 4, C("#f6e7c8"))
    # spoon
    d.line([S(cx + 40), S(cy - 30), S(cx + 110), S(cy - 110)], fill=C("#d9dde3"), width=W(10))
    d.ellipse([S(cx + 22), S(cy - 44), S(cx + 52), S(cy - 22)], fill=C("#e8ebef"), outline=C("#8a8f98"), width=W(2))
    # mascot / badge
    if k == 0:
        poly(d, star_pts(w * 0.2, h * 0.43, 30, 14), C("#ffd84d"), C("#1a1a2a"), 3)
        circ(d, w * 0.17, h * 0.42, 3, C("#1a1a2a"))
        circ(d, w * 0.23, h * 0.42, 3, C("#1a1a2a"))
        d.arc([S(w * 0.16), S(h * 0.42), S(w * 0.24), S(h * 0.46)], 0, 180, fill=C("#1a1a2a"), width=W(2))
    elif k == 1:
        rx, ry = w * 0.8, h * 0.42
        poly(d, [(rx - 12, ry + 26), (rx - 12, ry - 10), (rx, ry - 32), (rx + 12, ry - 10), (rx + 12, ry + 26)], C("#f2f2f2"), C("#1a1a2a"), 3)
        poly(d, [(rx - 6, ry + 26), (rx, ry + 44), (rx + 6, ry + 26)], C("#ffb703"))
        circ(d, rx, ry - 4, 6, C("#8fd3ff"), C("#1a1a2a"), 2)
    else:
        bx, by = w * 0.2, h * 0.43
        d.ellipse([S(bx - 18), S(by - 12), S(bx + 18), S(by + 12)], fill=C("#ffd23c"), outline=C("#1a1a2a"), width=W(3))
        for j in (-6, 4):
            box(d, bx + j, by - 12, bx + j + 5, by + 12, C("#1a1a2a"))
        d.ellipse([S(bx - 8), S(by - 30), S(bx + 6), S(by - 12)], fill=(220, 240, 255, 220), outline=C("#1a1a2a"), width=W(2))
    circ(d, w * 0.83, h * 0.9, 24, C("#e63946"), C("#ffffff"), 3)
    text(d, w * 0.83, h * 0.9, "NEW!", 15, C("#ffffff"))
    ftext(d, w * 0.36, h * 0.94, "with 8 vitamins", 13, C("#ffffff"))
    return done(grain(im, 6, 11 + k), w, h)


def cereal_side(k, w=88, h=340):
    _, _, top, bot, ink, _ = CEREAL[k]
    im, d = gradient(w, h, top, bot)
    box(d, 8, 60, w - 8, h - 50, C("#fffdf6"), 6)
    ftext(d, w / 2, 76, "NUTRITION", 10, C("#1a1a2a"))
    for i in range(14):
        y = 92 + i * 14
        d.line([S(14), S(y), S(w - 14), S(y)], fill=C("#9aa0a8"), width=W(1))
        box(d, 14, y + 3, 14 + 20 + (i * 7) % 30, y + 9, C("#5b6170"))
    text(d, w / 2, 30, CEREAL[k][0], 18, C(ink), C("#1a1a2a"), 2)
    return done(im, w, h)


def cereal_top(k, w=240, h=88):
    _, _, top, bot, _, _ = CEREAL[k]
    im, d = new(w, h, C(bot))
    d.line([S(0), S(h / 2), S(w), S(h / 2)], fill=C("#000000", 60), width=W(2))
    return done(im, w, h)


def soup_label(w=432, h=151):
    im, d = new(w, h, C("#fbf7ee"))
    box(d, 0, 0, w, h * 0.55, C("#d63a2f"))
    d.line([S(0), S(h * 0.55), S(w), S(h * 0.55)], fill=C("#e8b84a"), width=W(4))
    for rep in (0, 1):
        x0 = rep * w / 2
        text(d, x0 + w * 0.25, h * 0.2, "TOM'S", 30, C("#ffffff"), C("#7a1a14"), 2)
        text(d, x0 + w * 0.25, h * 0.42, "TOMATO", 24, C("#ffe7a8"))
        text(d, x0 + w * 0.25, h * 0.75, "SOUP", 30, C("#d63a2f"))
        circ(d, x0 + w * 0.1, h * 0.75, 15, C("#e8b84a"), C("#a87a14"), 2)
        circ(d, x0 + w * 0.42, h * 0.76, 16, C("#e8413a"), C("#8a1a14"), 2)
        poly(d, star_pts(x0 + w * 0.42, h * 0.76 - 14, 7, 3), C("#3f9a3a"))
    return done(grain(im, 5, 21), w, h)


def milk_front(w=140, h=350):
    im, d = new(w, h, C("#ffffff"))
    rnd = random.Random(7)
    for _ in range(7):
        x, y = rnd.uniform(0, w), rnd.uniform(h * 0.55, h)
        d.ellipse([S(x - 18), S(y - 12), S(x + 18), S(y + 12)], fill=C("#1d1d24"))
    box(d, 0, 0, w, h * 0.14, C("#3a7bd5"))
    text(d, w / 2, h * 0.24, "MOO", 40, C("#3a7bd5"))
    text(d, w / 2, h * 0.36, "MILK", 34, C("#e63946"))
    cx, cy = w / 2, h * 0.53
    d.ellipse([S(cx - 30), S(cy - 26), S(cx + 30), S(cy + 26)], fill=C("#ffffff"), outline=C("#1d1d24"), width=W(3))
    d.ellipse([S(cx - 22), S(cy + 4), S(cx + 22), S(cy + 26)], fill=C("#f7b6c2"), outline=C("#1d1d24"), width=W(2))
    circ(d, cx - 10, cy - 6, 4, C("#1d1d24"))
    circ(d, cx + 10, cy - 6, 4, C("#1d1d24"))
    poly(d, [(cx - 30, cy - 18), (cx - 44, cy - 30), (cx - 26, cy - 26)], C("#1d1d24"))
    poly(d, [(cx + 30, cy - 18), (cx + 44, cy - 30), (cx + 26, cy - 26)], C("#1d1d24"))
    return done(im, w, h)


def milk_side(w=140, h=350):
    im, d = new(w, h, C("#3a7bd5"))
    text(d, w / 2, h * 0.14, "FRESH", 26, C("#ffffff"))
    box(d, 12, h * 0.3, w - 12, h * 0.85, C("#ffffff"), 6)
    for i in range(10):
        y = h * 0.34 + i * 18
        d.line([S(20), S(y), S(w - 20), S(y)], fill=C("#9aa0a8"), width=W(1))
    return done(im, w, h)


def milk_top(w=140, h=140):
    im, d = new(w, h, C("#ffffff"))
    return done(im, w, h)


def fridge_drawing(k, w=280, h=210):
    rnd = random.Random(300 + k)
    im, d = paper(w, h, 300 + k, (253, 252, 245))
    if k == 0:  # the family in front of the house, big sun
        sx, sy = w * 0.85, h * 0.2
        paste_fill(im, crayon_fill(d, [(sx + math.cos(a / 10 * math.tau) * 24, sy + math.sin(a / 10 * math.tau) * 24) for a in range(10)], C("#ffd23c"), rnd))
        for i in range(8):
            a = i / 8 * math.tau
            crayon_line(d, [(sx + math.cos(a) * 30, sy + math.sin(a) * 30), (sx + math.cos(a) * 46, sy + math.sin(a) * 46)], C("#f5a623"), 5, rnd)
        for x in range(0, w, 8):
            crayon_line(d, [(x, h - 6), (x + rnd.uniform(-4, 4), h - 26)], C("#3fae49"), 4, rnd, 1)
        for i, (x, s, c) in enumerate([(0.18, 1.0, "#e53935"), (0.36, 0.95, "#1e88e5"), (0.52, 0.6, "#8e24aa"), (0.66, 0.55, "#fb8c00")]):
            px = w * x
            top = h * (0.35 + (1 - s) * 0.4)
            d.ellipse([S(px - 12 * s), S(top), S(px + 12 * s), S(top + 24 * s)], outline=C("#333333"), width=W(3))
            crayon_line(d, [(px, top + 24 * s), (px, h * 0.78)], C(c), 6, rnd)
            crayon_line(d, [(px - 18 * s, top + 40 * s), (px + 18 * s, top + 36 * s)], C(c), 5, rnd)
            crayon_line(d, [(px, h * 0.78), (px - 10, h * 0.9)], C("#333333"), 4, rnd)
            crayon_line(d, [(px, h * 0.78), (px + 10, h * 0.9)], C("#333333"), 4, rnd)
        text(d, w * 0.27, h * 0.14, "MY FAMILY", 26, C("#e53935"))
    elif k == 1:  # the dog
        cx, cy = w * 0.45, h * 0.6
        body = [(cx - 70, cy - 20), (cx + 50, cy - 26), (cx + 60, cy + 20), (cx - 66, cy + 24)]
        paste_fill(im, crayon_fill(d, body, C("#c58b52"), rnd))
        crayon_line(d, body + [body[0]], C("#6d4c2a"), 5, rnd)
        head = [(cx + 40 + math.cos(a / 12 * math.tau) * 34, cy - 50 + math.sin(a / 12 * math.tau) * 30) for a in range(12)]
        paste_fill(im, crayon_fill(d, head, C("#d9a066"), rnd))
        crayon_line(d, head + [head[0]], C("#6d4c2a"), 5, rnd)
        circ(d, cx + 52, cy - 56, 5, C("#222222"))
        circ(d, cx + 72, cy - 44, 7, C("#222222"))
        for lx in (-50, -24, 22, 46):
            crayon_line(d, [(cx + lx, cy + 20), (cx + lx, cy + 56)], C("#6d4c2a"), 7, rnd)
        crayon_line(d, [(cx - 70, cy - 14), (cx - 100, cy - 44)], C("#6d4c2a"), 6, rnd)
        text(d, w * 0.25, h * 0.15, "REX", 34, C("#1e88e5"))
        poly(d, A.star_pts(w * 0.85, h * 0.2, 22, 9), C("#fdd835"))
    else:  # rocket in space with "I <3 U"
        box(d, 0, 0, w, h, C("#1f2a5a"))
        rnd2 = random.Random(9)
        for _ in range(40):
            circ(d, rnd2.uniform(0, w), rnd2.uniform(0, h), rnd2.uniform(1, 2.5), C("#ffffff"))
        rx, ry = w * 0.4, h * 0.55
        body = [(rx - 22, ry + 40), (rx - 22, ry - 20), (rx, ry - 60), (rx + 22, ry - 20), (rx + 22, ry + 40)]
        paste_fill(im, crayon_fill(d, body, C("#eeeeee"), rnd))
        crayon_line(d, body + [body[0]], C("#e53935"), 5, rnd)
        crayon_line(d, [(rx - 10, ry + 44), (rx, ry + 80), (rx + 10, ry + 44)], C("#ff9800"), 7, rnd)
        paste_fill(im, crayon_fill(d, [(w * 0.78 + math.cos(a / 12 * math.tau) * 26, h * 0.3 + math.sin(a / 12 * math.tau) * 26) for a in range(12)], C("#ab47bc"), rnd))
        text(d, w * 0.75, h * 0.8, "I <3 U", 28, C("#ff6f9c"))
    return done(im, w, h)


def shopping_list(w=140, h=200):
    im, d = paper(w, h, 77, (255, 253, 240))
    for i in range(9):
        y = 30 + i * 19
        d.line([S(8), S(y), S(w - 8), S(y)], fill=C("#a8c8e8"), width=W(1))
    d.line([S(22), S(0), S(22), S(h)], fill=C("#f0a0a0"), width=W(1))
    for i, s in enumerate(["milk", "eggs", "apples", "bread", "COOKIES!!"]):
        ftext(d, 28, 24 + i * 19, s, 14, C("#2a3a8a"), anchor="ls")
    return done(im, w, h)


def calendar(w=260, h=340):
    im, d = new(w, h, C("#ffffff"))
    box(d, 0, 0, w, h * 0.45, C("#8fd3e8"))
    circ(d, w * 0.78, h * 0.1, 18, C("#ffd23c"))
    poly(d, [(0, h * 0.45), (w * 0.3, h * 0.25), (w * 0.6, h * 0.45)], C("#6cc06a"))
    poly(d, [(w * 0.4, h * 0.45), (w * 0.72, h * 0.2), (w, h * 0.45)], C("#4f9e4f"))
    box(d, 0, h * 0.45, w, h * 0.53, C("#e63946"))
    text(d, w / 2, h * 0.49, "MAY", 24, C("#ffffff"))
    cw = w / 7
    for r in range(5):
        for c in range(7):
            n = r * 7 + c + 1
            if n > 31:
                continue
            x, y = c * cw + cw / 2, h * 0.57 + r * (h * 0.085)
            ftext(d, x, y + 8, str(n), 12, C("#e63946" if c == 6 else "#333333"))
            if n == 14:
                d.ellipse([S(x - 11), S(y - 4), S(x + 11), S(y + 18)], outline=C("#e53935"), width=W(2))
    return done(im, w, h)


# ------------------------------------------------------------------------------------------------
# bathroom labels and prints
def bottle_label(k, w, h):
    name, col, ink = [("BUBBLY", "#ff7eb6", "#ffffff"), ("SUDS", "#2bb3b8", "#ffffff"), ("FIZZY", "#ffcf3f", "#e0457b")][k]
    im, d = new(w, h, C(col))
    rnd = random.Random(400 + k)
    for _ in range(12):
        x, y, r = rnd.uniform(0, w), rnd.uniform(0, h), rnd.uniform(4, 12)
        circ(d, x, y, r, (255, 255, 255, 90), (255, 255, 255, 180), 1)
    text(d, w / 2, h * 0.45, name, int(h * 0.3), C(ink), C("#333344"), 2)
    ftext(d, w / 2, h * 0.78, "bubble bath" if k != 1 else "kids shampoo", int(h * 0.13), C(ink))
    return done(im, w, h)


def bath_print(w=300, h=400):
    im, d = gradient(w, h, "#bfe9ff", "#e9f8ff")
    # waves
    for i, c in enumerate(["#5ab4e8", "#3d9ad6", "#2b7fbf"]):
        y0 = h * (0.62 + i * 0.1)
        pts = [(0, h)] + [(x, y0 + math.sin(x / 26 + i) * 8) for x in range(0, w + 6, 6)] + [(w, h)]
        poly(d, pts, C(c))
    # sailing duck
    cx, cy = w * 0.5, h * 0.56
    poly(d, [(cx - 70, cy), (cx + 70, cy), (cx + 50, cy + 30), (cx - 50, cy + 30)], C("#e56b3a"), C("#7a2a10"), 3)
    d.line([S(cx), S(cy), S(cx), S(cy - 170)], fill=C("#6d4c2a"), width=W(5))
    poly(d, [(cx + 4, cy - 165), (cx + 4, cy - 30), (cx + 90, cy - 30)], C("#ffffff"), C("#9aa0a8"), 2)
    poly(d, [(cx, cy - 170), (cx - 26, cy - 160), (cx, cy - 150)], C("#e63946"))
    d.ellipse([S(cx - 60), S(cy - 50), S(cx - 6), S(cy - 4)], fill=C("#ffd23c"), outline=C("#9a6b00"), width=W(3))
    circ(d, cx - 34, cy - 62, 18, C("#ffd23c"), C("#9a6b00"), 3)
    poly(d, [(cx - 52, cy - 62), (cx - 70, cy - 56), (cx - 52, cy - 52)], C("#ff8c1a"))
    circ(d, cx - 40, cy - 66, 3, C("#222222"))
    text(d, w / 2, h * 0.12, "BATH TIME", 34, C("#2b7fbf"))
    return done(im, w, h)


def bath_print_fish(w=300, h=300):
    im, d = gradient(w, h, "#2bb3b8", "#1b7f9a")
    rnd = random.Random(55)
    for _ in range(14):
        x, y, r = rnd.uniform(0, w), rnd.uniform(0, h), rnd.uniform(4, 14)
        circ(d, x, y, r, (255, 255, 255, 60), (255, 255, 255, 180), 2)
    cx, cy = w * 0.48, h * 0.55
    d.ellipse([S(cx - 80), S(cy - 50), S(cx + 60), S(cy + 50)], fill=C("#ff9f43"), outline=C("#8a4a10"), width=W(4))
    poly(d, [(cx + 50, cy), (cx + 110, cy - 50), (cx + 110, cy + 50)], C("#ff9f43"), C("#8a4a10"), 4)
    for sx in (-30, 0):
        d.arc([S(cx + sx - 20), S(cy - 40), S(cx + sx + 20), S(cy + 40)], 300, 60, fill=C("#ffffff"), width=W(6))
    circ(d, cx - 50, cy - 12, 9, C("#ffffff"))
    circ(d, cx - 48, cy - 12, 5, C("#222222"))
    for k in range(5):
        circ(d, cx - 110 + k * 4, cy - 40 - k * 26, 5 + k * 2, (255, 255, 255, 0), C("#ffffff"), 2)
    return done(im, w, h)


# ------------------------------------------------------------------------------------------------
# living room pictures
def painting_sea(w=480, h=300):
    im, d = gradient(w, h, "#ffd9a0", "#ff9e7a")
    circ(d, w * 0.7, h * 0.42, 40, C("#fff2c2"))
    for i, c in enumerate(["#3f7fbf", "#336fae", "#2a5e98"]):
        y0 = h * (0.55 + i * 0.12)
        pts = [(0, h)] + [(x, y0 + math.sin(x / 30 + i * 2) * 5) for x in range(0, w + 8, 8)] + [(w, h)]
        poly(d, pts, C(c))
    # lighthouse on rocks
    poly(d, [(w * 0.06, h * 0.75), (w * 0.24, h * 0.62), (w * 0.34, h * 0.78)], C("#6b5a4a"))
    lx = w * 0.18
    poly(d, [(lx - 14, h * 0.66), (lx - 9, h * 0.3), (lx + 9, h * 0.3), (lx + 14, h * 0.66)], C("#ffffff"), C("#333344"), 2)
    for k in range(3):
        y = h * (0.36 + k * 0.1)
        box(d, lx - 12 + k, y, lx + 12 - k, y + h * 0.05, C("#e63946"))
    box(d, lx - 9, h * 0.24, lx + 9, h * 0.3, C("#ffe27a"))
    poly(d, [(lx - 12, h * 0.24), (lx, h * 0.18), (lx + 12, h * 0.24)], C("#333344"))
    # sailboat
    bx, by = w * 0.55, h * 0.66
    poly(d, [(bx - 30, by), (bx + 30, by), (bx + 22, by + 12), (bx - 22, by + 12)], C("#8a4a2a"))
    poly(d, [(bx, by - 2), (bx, by - 60), (bx + 32, by - 4)], C("#ffffff"))
    for k in range(3):
        x = w * (0.42 + k * 0.08)
        d.arc([S(x - 8), S(h * 0.2), S(x + 8), S(h * 0.25)], 200, 340, fill=C("#5a4a4a"), width=W(2))
    return done(grain(im, 8, 61), w, h)


def painting_hills(w=420, h=300):
    im, d = gradient(w, h, "#9fd8ff", "#e9f7ff")
    circ(d, w * 0.18, h * 0.22, 28, C("#ffe27a"))
    poly(d, [(0, h * 0.7), (w * 0.35, h * 0.42), (w * 0.75, h * 0.7)], C("#8ccf6e"))
    poly(d, [(w * 0.3, h * 0.75), (w * 0.7, h * 0.38), (w, h * 0.6), (w, h * 0.75)], C("#6fb85a"))
    box(d, 0, h * 0.7, w, h, C("#5aa24a"))
    tx, ty = w * 0.7, h * 0.62
    box(d, tx - 5, ty - 30, tx + 5, ty + 20, C("#7a5233"))
    circ(d, tx, ty - 46, 30, C("#3f8f3f"))
    circ(d, tx - 20, ty - 30, 20, C("#4aa04a"))
    rnd = random.Random(62)
    for _ in range(30):
        x, y = rnd.uniform(0, w), rnd.uniform(h * 0.75, h)
        circ(d, x, y, 3, C(rnd.choice(["#ffffff", "#ffd23c", "#ff7eb6"])))
    for k in range(3):
        cx = w * (0.4 + k * 0.17)
        for j in range(3):
            circ(d, cx + j * 14, h * 0.16 + (j % 2) * 4, 12, C("#ffffff"))
    return done(grain(im, 8, 62), w, h)


def photo(k, w=200, h=260):
    im, d = new(w, h, C("#ffffff"))
    bg = [("#8fd3e8", "#f6d79a"), ("#f7c6a0", "#e8a070"), ("#c9e4a8", "#9fcf7a")][k]
    box(d, 10, 10, w - 10, h - 40, C(bg[0]))
    box(d, 10, h * 0.55, w - 10, h - 40, C(bg[1]))
    if k == 0:  # two kids at the beach
        for i, (x, c) in enumerate([(0.36, "#e53935"), (0.64, "#1e88e5")]):
            px = w * x
            circ(d, px, h * 0.38, 16, C("#f2c29b"), C("#6d4c2a"), 2)
            box(d, px - 16, h * 0.44, px + 16, h * 0.62, C(c), 6)
            circ(d, px - 5, h * 0.37, 2, C("#222222"))
            circ(d, px + 5, h * 0.37, 2, C("#222222"))
        circ(d, w * 0.8, h * 0.18, 14, C("#ffe27a"))
    elif k == 1:  # the dog
        cx, cy = w / 2, h * 0.42
        d.ellipse([S(cx - 46), S(cy - 40), S(cx + 46), S(cy + 46)], fill=C("#c58b52"), outline=C("#6d4c2a"), width=W(3))
        d.ellipse([S(cx - 62), S(cy - 30), S(cx - 30), S(cy + 30)], fill=C("#8a5a32"))
        d.ellipse([S(cx + 30), S(cy - 30), S(cx + 62), S(cy + 30)], fill=C("#8a5a32"))
        circ(d, cx - 16, cy - 6, 6, C("#222222"))
        circ(d, cx + 16, cy - 6, 6, C("#222222"))
        circ(d, cx, cy + 16, 9, C("#222222"))
        d.arc([S(cx - 14), S(cy + 16), S(cx + 14), S(cy + 34)], 0, 180, fill=C("#222222"), width=W(3))
    else:  # grandparents
        for i, (x, c, hair) in enumerate([(0.36, "#8e24aa", "#dddddd"), (0.64, "#2e7d32", "#bbbbbb")]):
            px = w * x
            circ(d, px, h * 0.36, 18, C("#f2c29b"), C("#6d4c2a"), 2)
            d.pieslice([S(px - 19), S(h * 0.36 - 20), S(px + 19), S(h * 0.36 + 8)], 180, 360, fill=C(hair))
            box(d, px - 20, h * 0.44, px + 20, h * 0.62, C(c), 8)
            d.arc([S(px - 8), S(h * 0.37), S(px + 8), S(h * 0.41)], 0, 180, fill=C("#222222"), width=W(2))
    return done(grain(im, 5, 70 + k), w, h)


def tv_show(w=560, h=315):
    im, d = gradient(w, h, "#2a2470", "#5a3aa8")
    rnd = random.Random(81)
    for _ in range(60):
        circ(d, rnd.uniform(0, w), rnd.uniform(0, h * 0.8), rnd.uniform(1, 2.6), C("#ffffff"))
    circ(d, w * 0.8, h * 0.28, 46, C("#ff9e5a"))
    d.ellipse([S(w * 0.8 - 80), S(h * 0.28 - 12), S(w * 0.8 + 80), S(h * 0.28 + 12)], outline=C("#ffd8a8"), width=W(6))
    box(d, 0, h * 0.8, w, h, C("#7a62c8"))
    for i in range(6):
        circ(d, 40 + i * 100, h * 0.86, 16, C("#6a52b8"))
    # cartoon robot waving
    rx, ry = w * 0.36, h * 0.58
    box(d, rx - 40, ry - 30, rx + 40, ry + 50, C("#c9d3df"), 10, C("#2a2a3a"), 3)
    box(d, rx - 30, ry - 80, rx + 30, ry - 34, C("#dfe6ee"), 12, C("#2a2a3a"), 3)
    circ(d, rx - 12, ry - 58, 8, C("#4ad6ff"), C("#2a2a3a"), 2)
    circ(d, rx + 12, ry - 58, 8, C("#4ad6ff"), C("#2a2a3a"), 2)
    d.line([S(rx), S(ry - 80), S(rx), S(ry - 100)], fill=C("#2a2a3a"), width=W(3))
    circ(d, rx, ry - 102, 6, C("#ff5a5a"))
    d.line([S(rx + 40), S(ry - 10), S(rx + 80), S(ry - 50)], fill=C("#c9d3df"), width=W(12))
    d.line([S(rx - 40), S(ry - 10), S(rx - 64), S(ry + 30)], fill=C("#c9d3df"), width=W(12))
    box(d, rx - 16, ry, rx + 16, ry + 24, C("#ff5a5a"), 4)
    # rocket zooming
    kx, ky = w * 0.62, h * 0.4
    poly(d, [(kx - 40, ky + 8), (kx + 20, ky + 8), (kx + 46, ky), (kx + 20, ky - 8), (kx - 40, ky - 8)], C("#ffffff"), C("#2a2a3a"), 2)
    poly(d, [(kx - 40, ky + 8), (kx - 70, ky), (kx - 40, ky - 8)], C("#ffb703"))
    text(d, w * 0.5, h * 0.1, "ROBO PALS", 40, C("#ffd84d"), C("#1a1a3a"), 4)
    return done(im, w, h)


def puzzle(w=300, h=220, box_art=False):
    im, d = gradient(w, h, "#9fd8ff", "#fff0c8")
    cx = w * 0.5
    box(d, cx - 60, h * 0.4, cx + 60, h * 0.85, C("#d9c7a8"), 0, C("#6a5a4a"), 2)
    for x in (cx - 72, cx + 48):
        box(d, x, h * 0.25, x + 24, h * 0.85, C("#cdb998"), 0, C("#6a5a4a"), 2)
        poly(d, [(x - 4, h * 0.25), (x + 12, h * 0.1), (x + 28, h * 0.25)], C("#e63946"))
    box(d, cx - 14, h * 0.62, cx + 14, h * 0.85, C("#6a4a2a"))
    box(d, 0, h * 0.85, w, h, C("#6fb85a"))
    if not box_art:
        # a few pieces missing (table shows through) and the piece seams
        rnd = random.Random(91)
        for i in range(6):
            x, y = rnd.uniform(0, w - 50), rnd.uniform(0, h - 50)
            box(d, x, y, x + 48, y + 48, C("#c79a64"))
            circ(d, x + 24, y, 10, C("#c79a64"))
        for x in range(0, w, 50):
            d.line([S(x), S(0), S(x), S(h)], fill=(80, 60, 40, 90), width=W(1))
        for y in range(0, h, 50):
            d.line([S(0), S(y), S(w), S(y)], fill=(80, 60, 40, 90), width=W(1))
    else:
        text(d, w * 0.5, h * 0.12, "500 PIECES", 26, C("#ffffff"), C("#333344"), 3)
    return done(im, w, h)


def sheet_music(w=220, h=280):
    im, d = paper(w, h, 95, (252, 250, 240))
    ftext(d, w / 2, 22, "Twinkle Song", 18, C("#222222"))
    rnd = random.Random(96)
    for s in range(5):
        y0 = 50 + s * 44
        for i in range(5):
            d.line([S(14), S(y0 + i * 5), S(w - 14), S(y0 + i * 5)], fill=C("#333333"), width=W(1))
        for n in range(7):
            x = 30 + n * 26
            y = y0 + rnd.randint(-2, 6) * 2.5
            d.ellipse([S(x - 4), S(y - 3), S(x + 4), S(y + 3)], fill=C("#222222"))
            d.line([S(x + 4), S(y), S(x + 4), S(y - 16)], fill=C("#222222"), width=W(1.5))
    return done(im, w, h)


def gameboard(w=220, h=560):
    im, d = new(w, h, C("#fff4d6"))
    cols = ["#ff7b7b", "#ffd166", "#7bd389", "#6cb4ff", "#c79bff"]
    cw, ch = w / 4, h / 10
    n = 40
    for r in range(10):
        for c in range(4):
            idx = r * 4 + (c if r % 2 == 0 else 3 - c)
            x, y = c * cw, h - (r + 1) * ch
            box(d, x + 2, y + 2, x + cw - 2, y + ch - 2, C(cols[(r + c) % 5]), 6)
            text(d, x + cw / 2, y + ch / 2, str(idx + 1), 18, C("#ffffff"), C("#555566"), 2)
    for (x0, y0, x1, y1) in [(0.2, 0.85, 0.45, 0.55), (0.7, 0.5, 0.85, 0.2)]:
        for o in (-8, 8):
            d.line([S(w * x0 + o), S(h * y0), S(w * x1 + o), S(h * y1)], fill=C("#8a5a32"), width=W(5))
        for t in range(1, 6):
            px = w * (x0 + (x1 - x0) * t / 6)
            py = h * (y0 + (y1 - y0) * t / 6)
            d.line([S(px - 8), S(py), S(px + 8), S(py)], fill=C("#8a5a32"), width=W(4))
    pts = [(w * 0.75 + math.sin(t / 6) * 26, h * 0.65 + t * 4) for t in range(0, 40)]
    d.line([(S(x), S(y)) for x, y in pts], fill=C("#3fae49"), width=W(12), joint="curve")
    circ(d, pts[0][0], pts[0][1], 10, C("#3fae49"))
    box(d, w * 0.2, 2, w * 0.8, 26, C("#ffffff"), 8)
    text(d, w / 2, 14, "FINISH", 18, C("#e63946"))
    return done(im, w, h)


GAMES = [("SPACE", "SNAKES", "#1d2a6b", "#7bd389"), ("LADDER", "RACE", "#e85d3a", "#ffd166"), ("DINO", "DASH", "#3f9a4a", "#ffd166")]


def game_lid(k, w=360, h=252):
    t1, t2, bg, ink = GAMES[k]
    im, d = new(w, h, C(bg))
    rnd = random.Random(500 + k)
    if k == 0:
        for _ in range(40):
            circ(d, rnd.uniform(0, w), rnd.uniform(0, h), rnd.uniform(1, 2.5), C("#ffffff"))
        circ(d, w * 0.82, h * 0.25, 30, C("#ff9e5a"))
        pts = [(w * 0.1 + t * 7, h * 0.75 + math.sin(t / 3) * 16) for t in range(40)]
        d.line([(S(x), S(y)) for x, y in pts], fill=C("#7bd389"), width=W(16), joint="curve")
        circ(d, pts[-1][0], pts[-1][1], 14, C("#7bd389"))
        circ(d, pts[-1][0] + 4, pts[-1][1] - 4, 4, C("#222222"))
    elif k == 1:
        for i in range(3):
            x = w * (0.2 + i * 0.3)
            for o in (-12, 12):
                d.line([S(x + o), S(h * 0.95), S(x + o + 30), S(h * 0.45)], fill=C("#ffd166"), width=W(6))
            for t in range(1, 6):
                px = x + 30 * t / 6
                py = h * (0.95 - 0.5 * t / 6)
                d.line([S(px - 12), S(py), S(px + 12), S(py)], fill=C("#ffd166"), width=W(5))
        poly(d, A.star_pts(w * 0.85, h * 0.2, 20, 9), C("#ffffff"))
    else:
        dx, dy = w * 0.5, h * 0.7
        d.ellipse([S(dx - 60), S(dy - 30), S(dx + 50), S(dy + 30)], fill=C("#a3e05a"), outline=C("#1f5a1f"), width=W(4))
        d.ellipse([S(dx + 30), S(dy - 70), S(dx + 80), S(dy - 30)], fill=C("#a3e05a"), outline=C("#1f5a1f"), width=W(4))
        circ(d, dx + 62, dy - 54, 5, C("#222222"))
        for i in range(4):
            poly(d, [(dx - 40 + i * 20, dy - 28), (dx - 30 + i * 20, dy - 46), (dx - 20 + i * 20, dy - 28)], C("#ffd166"))
        for x in (-40, -10, 20):
            box(d, dx + x, dy + 20, dx + x + 12, dy + 44, C("#a3e05a"))
    text(d, w / 2, h * 0.18, t1, 44, C(ink), C("#1a1a2a"), 4)
    text(d, w / 2, h * 0.4, t2, 40, C("#ffffff"), C("#1a1a2a"), 4)
    box(d, w * 0.72, h * 0.82, w * 0.97, h * 0.97, C("#ffffff"), 8)
    ftext(d, w * 0.845, h * 0.895, "ages 5+", 14, C("#333344"))
    return done(grain(im, 6, 510 + k), w, h)


def game_side(k, w=360, h=62):
    t1, t2, bg, ink = GAMES[k]
    im, d = new(w, h, C(bg))
    text(d, w / 2, h / 2, t1 + " " + t2, 30, C(ink), C("#1a1a2a"), 3)
    return done(im, w, h)


def plain(col, w=120, h=84):
    im, d = new(w, h, C(col))
    return done(grain(im, 6, 3), w, h)


# ------------------------------------------------------------------------------------------------
# fabric prints
def gingham(s=256, col="#d9443a"):
    im = Image.new("RGB", (s, s), (255, 255, 255))
    arr = np.ones((s, s, 3), dtype=float) * 255
    c = np.array(C(col)[:3], dtype=float)
    n = 8
    band = (np.arange(s) // (s // n)) % 2 == 0
    v = band[None, :].astype(float)
    hz = band[:, None].astype(float)
    cover = 0.5 * v + 0.5 * hz
    arr = arr * (1 - cover[..., None]) + (c * 0.9 + 25) * cover[..., None]
    both = (v * hz)[..., None]
    arr = arr * (1 - both) + c * both
    rnd = np.random.default_rng(5)
    arr += rnd.normal(0, 4, arr.shape)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


def plaid(s=256):
    base = np.array(C("#e9b44c")[:3], dtype=float)
    arr = np.ones((s, s, 3)) * base
    stripes = [(0, 40, "#2f6f73", 0.85), (60, 70, "#c8483a", 0.9), (120, 160, "#2f6f73", 0.85), (200, 206, "#f7efe0", 0.9), (226, 232, "#c8483a", 0.9)]
    for a, b, col, k in stripes:
        c = np.array(C(col)[:3], dtype=float)
        for axis in (0, 1):
            m = np.zeros((s, s), dtype=float)
            if axis == 0:
                m[:, a:b] = 1
            else:
                m[a:b, :] = 1
            arr = arr * (1 - m[..., None] * k * 0.5) + c * m[..., None] * k * 0.5
    # twill diagonal texture
    yy, xx = np.mgrid[0:s, 0:s]
    arr *= (0.94 + 0.06 * ((xx + yy) % 4 < 2))[..., None]
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


def rug(w=1024, h=716):
    im, d = new(w, h, C("#f3e6cc"))
    teal, coral, mustard, navy, cream = C("#2f7f86"), C("#e0735a"), C("#e9b44c"), C("#28406a"), C("#f3e6cc")
    box(d, 0, 0, w, h, navy)
    box(d, 30, 30, w - 30, h - 30, coral)
    box(d, 54, 54, w - 54, h - 54, cream)
    # border motif: little diamonds between two lines
    for x in range(80, w - 60, 44):
        for y in (42, h - 42):
            poly(d, [(x, y - 9), (x + 9, y), (x, y + 9), (x - 9, y)], mustard)
    for y in range(80, h - 60, 44):
        for x in (42, w - 42):
            poly(d, [(x, y - 9), (x + 9, y), (x, y + 9), (x - 9, y)], mustard)
    box(d, 96, 96, w - 96, h - 96, teal)
    box(d, 112, 112, w - 112, h - 112, cream)
    # field pattern: soft lattice of small flowers
    for gx in range(150, w - 120, 70):
        for gy in range(150, h - 120, 70):
            for k in range(4):
                a = k * math.pi / 2
                circ(d, gx + math.cos(a) * 9, gy + math.sin(a) * 9, 6, (224, 115, 90, 120))
            circ(d, gx, gy, 4, (233, 180, 76, 200))
    # central medallion
    cx, cy = w / 2, h / 2
    for r, col in [(190, navy), (170, mustard), (140, teal), (110, coral), (70, cream), (40, navy)]:
        pts = []
        for i in range(16):
            a = i / 16 * math.tau
            rr = r if i % 2 == 0 else r * 0.82
            pts.append((cx + math.cos(a) * rr * 1.25, cy + math.sin(a) * rr))
        poly(d, pts, col)
    for (x, y) in [(150, 150), (w - 150, 150), (150, h - 150), (w - 150, h - 150)]:
        poly(d, [(x, y - 34), (x + 34, y), (x, y + 34), (x - 34, y)], teal)
        poly(d, [(x, y - 18), (x + 18, y), (x, y + 18), (x - 18, y)], mustard)
    img = done(im, w, h)
    # woven noise
    arr = np.asarray(img).astype(float)
    arr += np.random.default_rng(7).normal(0, 6, arr.shape)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")


# ------------------------------------------------------------------------------------------------
# surface textures (albedo / normal / roughness)
def normal_from_height(hgt, strength=2.0):
    gy, gx = np.gradient(hgt.astype(float))
    nx = -gx * strength
    ny = gy * strength  # OpenGL convention (Godot): +Y up
    nz = np.ones_like(nx)
    n = np.stack([nx, ny, nz], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8), "RGB")


def blur(a, r):
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(r))
    return np.asarray(im).astype(float)


def save_set(folder, albedo, normal, rough):
    p = os.path.join(TEX, folder)
    os.makedirs(p, exist_ok=True)
    albedo.save(os.path.join(p, "albedo.jpg"), quality=92)
    normal.save(os.path.join(p, "normal.jpg"), quality=95)
    rough.save(os.path.join(p, "rough.jpg"), quality=92)


def tile_noise(s, scale, seed):
    """Tileable value noise (bilinear on a wrapped lattice)."""
    rnd = np.random.default_rng(seed)
    g = rnd.random((scale, scale))
    y = np.linspace(0, scale, s, endpoint=False)
    y0 = np.floor(y).astype(int)
    f = y - y0
    f = f * f * (3 - 2 * f)
    y1 = (y0 + 1) % scale
    a = g[y0][:, y0] * (1 - f)[None, :] + g[y0][:, y1] * f[None, :]
    b = g[y1][:, y0] * (1 - f)[None, :] + g[y1][:, y1] * f[None, :]
    return a * (1 - f)[:, None] + b * f[:, None]


def checker(s=1024, n=8):
    t = s // n
    yy, xx = np.mgrid[0:s, 0:s]
    cell = ((xx // t) + (yy // t)) % 2
    cream = np.array([239, 230, 211], float)
    red = np.array([201, 74, 64], float)
    alb = np.where(cell[..., None] == 0, cream, red)
    mott = (tile_noise(s, 8, 1) - 0.5) * 0.06 + (tile_noise(s, 32, 2) - 0.5) * 0.03
    alb *= (1 + mott)[..., None]
    fx = (xx % t) / t
    fy = (yy % t) / t
    edge = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy)) * t
    seam = np.clip(1 - edge / 1.6, 0, 1)
    alb *= (1 - 0.18 * seam)[..., None]
    hgt = 255 - seam * 140 + (tile_noise(s, 16, 3) - 0.5) * 6
    rough = 95 + (tile_noise(s, 16, 4) - 0.5) * 30 + seam * 80
    return (Image.fromarray(np.clip(alb, 0, 255).astype(np.uint8), "RGB"), normal_from_height(blur(hgt, 1.2), 0.35),
            Image.fromarray(np.clip(rough, 0, 255).astype(np.uint8), "L").convert("RGB"))


def octagon(s=1024, n=16):
    t = s / n
    yy, xx = np.mgrid[0:s, 0:s].astype(float)
    fx = (xx % t) / t - 0.5
    fy = (yy % t) / t - 0.5
    ax, ay = np.abs(fx), np.abs(fy)
    octd = np.maximum(np.maximum(ax, ay), (ax + ay) * 0.7071 / 0.86)  # octagon distance (0.5 = edge)
    corner = np.maximum(np.abs(np.abs(fx) - 0.5), np.abs(np.abs(fy) - 0.5)) < 0.16
    grout = (octd > 0.465) & ~corner
    dot_edge = (np.maximum(np.abs(np.abs(fx) - 0.5), np.abs(np.abs(fy) - 0.5)) > 0.13) & corner
    white = np.array([244, 244, 240], float)
    blue = np.array([88, 150, 196], float)
    gcol = np.array([196, 200, 200], float)
    alb = np.where(corner[..., None], blue, white)
    var = (tile_noise(s, 16, 11) - 0.5) * 0.05
    alb *= (1 + var)[..., None]
    alb = np.where((grout | dot_edge)[..., None], gcol, alb)
    hgt = np.where(grout | dot_edge, 60.0, 255.0)
    bevel = np.clip((0.465 - octd) / 0.04, 0, 1)
    hgt = np.where(corner, hgt, 60 + (hgt - 60) * np.where(grout, 0, bevel))
    rough = np.where(grout | dot_edge, 230.0, 40.0) + (tile_noise(s, 64, 12) - 0.5) * 20
    return (Image.fromarray(np.clip(alb, 0, 255).astype(np.uint8), "RGB"), normal_from_height(blur(hgt, 1.5), 1.2),
            Image.fromarray(np.clip(rough, 0, 255).astype(np.uint8), "L").convert("RGB"))


def subway(s=512, cols=4, rows=8):
    tw, th = s / cols, s / rows
    yy, xx = np.mgrid[0:s, 0:s].astype(float)
    row = (yy // th).astype(int)
    xo = xx + (row % 2) * tw / 2
    fx = (xo % tw)
    fy = (yy % th)
    edge = np.minimum(np.minimum(fx, tw - fx), np.minimum(fy, th - fy))
    grout = edge < 3.0
    bevel = np.clip((edge - 3.0) / 7.0, 0, 1)
    tid = (xo // tw).astype(int) * 7 + row * 13
    shade = ((tid * 2654435761) % 1000) / 1000.0
    white = np.array([246, 246, 242], float)
    alb = white[None, None, :] * (0.96 + 0.05 * shade)[..., None]
    alb = np.where(grout[..., None], np.array([205, 205, 200], float), alb)
    hgt = np.where(grout, 40.0, 140 + 115 * np.sqrt(bevel))
    rough = np.where(grout, 225.0, 30.0 + 30 * (1 - bevel))
    return (Image.fromarray(np.clip(alb, 0, 255).astype(np.uint8), "RGB"), normal_from_height(blur(hgt, 1.0), 1.4),
            Image.fromarray(np.clip(rough, 0, 255).astype(np.uint8), "L").convert("RGB"))


def parquet(s=1024, cell=256, planks=3):
    """Basketweave parquet: cells of 3 oak planks, alternating direction (tiles every 2 cells)."""
    oak = Image.open(os.path.join(TEX, "oak_veneer_01", "albedo.jpg")).convert("RGB").resize((1024, 1024))
    oak_r = Image.open(os.path.join(TEX, "oak_veneer_01", "rough.jpg")).convert("L").resize((1024, 1024))
    alb = Image.new("RGB", (s, s))
    rgh = Image.new("L", (s, s))
    hgt = np.zeros((s, s), float) + 255
    rnd = random.Random(42)
    pw = cell // planks
    for cy in range(s // cell):
        for cx in range(s // cell):
            horiz = (cx + cy) % 2 == 0
            for p in range(planks):
                ox, oy = rnd.randint(0, 1024 - cell), rnd.randint(0, 1024 - pw)
                crop = oak.crop((ox, oy, ox + cell, oy + pw))
                rcrop = oak_r.crop((ox, oy, ox + cell, oy + pw))
                tint = rnd.uniform(0.78, 1.02)
                crop = Image.fromarray(np.clip(np.asarray(crop).astype(float) * np.array([tint * 0.92, tint * 0.8, tint * 0.66]), 0, 255).astype(np.uint8))
                if horiz:
                    x0, y0 = cx * cell, cy * cell + p * pw
                else:
                    crop = crop.rotate(90, expand=True)
                    rcrop = rcrop.rotate(90, expand=True)
                    x0, y0 = cx * cell + p * pw, cy * cell
                alb.paste(crop, (x0, y0))
                rgh.paste(rcrop, (x0, y0))
                w_, h_ = crop.size
                yy, xx = np.mgrid[0:h_, 0:w_]
                e = np.minimum(np.minimum(xx, w_ - 1 - xx), np.minimum(yy, h_ - 1 - yy))
                hgt[y0:y0 + h_, x0:x0 + w_] = np.minimum(hgt[y0:y0 + h_, x0:x0 + w_], 120 + 135 * np.clip(e / 4.0, 0, 1))
    a = np.asarray(alb).astype(float)
    edge = (255 - hgt) / 135.0
    a *= (1 - 0.35 * edge)[..., None]
    rough = np.asarray(rgh).astype(float) * 0.55 + 70 + edge * 60
    return (Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB"), normal_from_height(blur(hgt, 1.0), 1.0),
            Image.fromarray(np.clip(rough, 0, 255).astype(np.uint8), "L").convert("RGB"))


# ------------------------------------------------------------------------------------------------
def pack(items, A_W, A_H, pad=8):
    """Shelf packer: tallest first. Returns {name: (x, y, w, h)}."""
    items = sorted(items, key=lambda it: -it[1].height)
    x = y = 0
    shelf = 0
    out = {}
    for name, img in items:
        if x + img.width > A_W:
            x = 0
            y += shelf + pad
            shelf = 0
        if y + img.height > A_H:
            raise RuntimeError("atlas full at " + name)
        out[name] = (x, y, img)
        x += img.width + pad
        shelf = max(shelf, img.height)
    return out


def rug_hd_quadrants():
    A.hd(rug).save(os.path.join(OUT, "house_rug_x2.png"))  # 2x single texture for the Low profile
    rq = A.hd(rug, ss=8, out=4)
    w, h = rq.width // 2, rq.height // 2
    for qi, (qx, qy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
        rq.crop((qx * w, qy * h, qx * w + w, qy * h + h)).save(os.path.join(OUT, "house_rug_q%d.png" % qi))


def main():
    os.makedirs(OUT, exist_ok=True)
    items = []
    for k in range(3):
        items.append(("cereal_%d" % k, cereal_front(k)))
        items.append(("cereal_side_%d" % k, cereal_side(k)))
        items.append(("cereal_top_%d" % k, cereal_top(k)))
        items.append(("fridge_drawing_%d" % k, fridge_drawing(k)))
        items.append(("photo_%d" % k, photo(k)))
        items.append(("game_%d" % k, game_lid(k)))
        items.append(("game_side_%d" % k, game_side(k)))
    items += [
        ("soup_label", soup_label()), ("milk_front", milk_front()), ("milk_side", milk_side()), ("milk_top", milk_top()),
        ("shopping_list", shopping_list()), ("calendar", calendar()), ("gameboard", gameboard()),
        ("shampoo_0", bottle_label(0, 190, 140)), ("shampoo_1", bottle_label(1, 270, 100)), ("shampoo_2", bottle_label(2, 190, 140)),
        ("bath_print", bath_print()), ("bath_print_fish", bath_print_fish()), ("painting_sea", painting_sea()),
        ("painting_hills", painting_hills()), ("tv_show", tv_show()), ("puzzle", puzzle()), ("puzzle_box", puzzle(200, 150, True)),
        ("sheet_music", sheet_music()), ("game_bottom", plain("#d8c7a8")),
    ]
    AW, AH = 2048, 2048
    placed = pack(items, AW, AH)
    atlas = Image.new("RGB", (AW, AH), (255, 255, 255))
    regions = {}
    for name, (x, y, img) in placed.items():
        atlas.paste(img.convert("RGB"), (x, y))
        # inset half a texel so mip filtering never bleeds the neighbours
        regions[name] = ((x + 1) / AW, (y + 1) / AH, (img.width - 2) / AW, (img.height - 2) / AH)
    atlas.save(os.path.join(OUT, "house_atlas.png"))
    plaid().save(os.path.join(OUT, "house_plaid.png"))
    rug().save(os.path.join(OUT, "house_rug.png"))
    rug_hd_quadrants()
    # floor / tile sets (checker, octagon, subway, parquet) were replaced by the material library
    # (Mats.surface tile_checker / tile_hex / tile_wall / parquet); the generators stay for reference.
    if "--floors" in sys.argv:
        save_set("house_checker", *checker())
        save_set("house_octagon", *octagon())
        save_set("house_subway", *subway())
        save_set("house_parquet", *parquet())

    gd = ["class_name HouseArt", "extends RefCounted",
          "## GENERATED by tools/art/make_house_art.py - UV rects (x, y, w, h) in house_atlas.png.", "",
          'const ATLAS := "res://assets/textures/art/house_atlas.png"',
          "## atlas height / width (pixel aspect of a region = size.x / size.y / ASPECT)",
          "const ASPECT := %.6f" % (AH / AW), "const R := {"]
    for k in sorted(regions):
        x, y, w, h = regions[k]
        gd.append('\t"%s": Rect2(%.6f, %.6f, %.6f, %.6f),' % (k, x, y, w, h))
    gd += ["}", "", "",
           "## uv_box faces [+X, -X, +Y, -Y, +Z, -Z] of a cereal box (front and back printed).",
           "static func cereal_faces(brand: int) -> Array:",
           "\tvar k := brand % 3",
           '\tvar side: Rect2 = R["cereal_side_%d" % k]',
           '\tvar top: Rect2 = R["cereal_top_%d" % k]',
           '\tvar front: Rect2 = R["cereal_%d" % k]',
           "\treturn [side, side, top, top, front, front]", ""]
    with open(os.path.join(ROOT, "src", "map", "rooms", "house_art.gd"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(gd))
    print("house art written:", len(regions), "regions")


if __name__ == "__main__":
    main()
