"""Generates the small tileable detail maps used by the StandardMaterial3D toys (original, procedural).

    python tools/art/make_detail.py

Outputs (assets/textures/detail/):
  plastic_n.png   moulded-plastic micro normal: EDM spark-erosion speckle, faint orange peel, fine scratches
  plastic_r.png   plastic roughness detail (R): oily fingerprints, smudges, scratches (base 0.7 -> Mats scales)
  fur_n.png       plush fur normal: combed strands in clumps
  fur_a.png       plush fur shading (grey): darker roots between clumps, lighter tips
  fine_detail_a.png / _n.png   isotropic close-range detail (tiles, lino, plaster, herringbone wood)
  wood_detail_a.png / _n.png   close-range wood detail (grain lines + open pores along v), grey centred on
                  0.5 so it fades to neutral in the small mips; *_low.png = 512 versions for the Low profile
All maps tile seamlessly (periodic noise). Needs numpy + Pillow.
"""
import math
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "textures", "detail"))
RNG = np.random.default_rng(20261208)


def periodic_noise(n, cells, seed, cells_y=None):
    """Tileable value noise (smoothstep-interpolated lattice, cells x cells_y) in [0, 1]."""
    cy = cells if cells_y is None else cells_y
    r = np.random.default_rng(seed)
    lat = r.random((cy, cells))
    def axis(c):
        x = np.arange(n) * c / n
        i0 = np.floor(x).astype(int)
        f = x - i0
        return i0, (i0 + 1) % c, f * f * (3 - 2 * f)
    y0, y1, fy = axis(cy)
    x0, x1, fx = axis(cells)
    a = lat[np.ix_(y0, x0)]
    b = lat[np.ix_(y0, x1)]
    c = lat[np.ix_(y1, x0)]
    d = lat[np.ix_(y1, x1)]
    fy = fy[:, None]
    fx = fx[None, :]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(n, base, octaves, seed, gain=0.5):
    out = np.zeros((n, n))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        out += periodic_noise(n, base * (2 ** o), seed + o * 101) * amp
        tot += amp
        amp *= gain
    return out / tot


def normal_from_height(h, strength):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = dy * strength  # OpenGL convention (green up)
    nz = np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([nx / ln, ny / ln, nz / ln], axis=-1) * 0.5 + 0.5
    return Image.fromarray((rgb * 255).clip(0, 255).astype(np.uint8), "RGB")


def wrap_dist(a, b, n):
    d = np.abs(a - b)
    return np.minimum(d, n - d)


def scratches(n, count, seed, max_len=0.35):
    r = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    out = np.zeros((n, n))
    for _ in range(count):
        cx, cy = r.random(2) * n
        ang = r.random() * math.pi
        ln = (0.05 + r.random() * max_len) * n
        w = 0.6 + r.random() * 0.9
        dx = xx - cx
        dy = yy - cy
        dx = (dx + n / 2) % n - n / 2
        dy = (dy + n / 2) % n - n / 2
        t = dx * math.cos(ang) + dy * math.sin(ang)
        s = -dx * math.sin(ang) + dy * math.cos(ang)
        bend = 0.0008 * ln * (r.random() - 0.5)
        s = s - bend * t * t / max(ln, 1)
        line = np.clip(1.0 - np.abs(s) / w, 0, 1) * (np.abs(t) < ln * 0.5)
        out = np.maximum(out, line * (0.4 + 0.6 * r.random()))
    return out


def fingerprints(n, count, seed):
    r = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    mask = np.zeros((n, n))
    for _ in range(count):
        cx, cy = r.random(2) * n
        ang = r.random() * math.pi
        a = n * (0.06 + 0.03 * r.random())
        b = a * 0.72
        dx = (xx - cx + n / 2) % n - n / 2
        dy = (yy - cy + n / 2) % n - n / 2
        u = dx * math.cos(ang) + dy * math.sin(ang)
        v = -dx * math.sin(ang) + dy * math.cos(ang)
        e = np.sqrt((u / a) ** 2 + (v / b) ** 2)
        pad = np.clip((1.0 - e) / 0.35, 0, 1)
        rr = np.sqrt((u * 1.1) ** 2 + v ** 2) + 2.5 * np.sin(u * 0.05 + v * 0.03)
        ridge = 0.5 + 0.5 * np.sin(rr * 2 * math.pi / 4.0)
        mask = np.maximum(mask, pad * (0.35 + 0.65 * ridge) * (0.6 + 0.4 * r.random()))
    return mask


def plastic(n=512):
    speck = fbm(n, 64, 2, 11)
    peel = fbm(n, 6, 3, 12)
    scr = scratches(n, 34, 13)
    h = (speck - 0.5) * 0.35 + (peel - 0.5) * 1.6 - scr * 0.9
    nrm = normal_from_height(h, 2.2)
    smudge = np.clip((fbm(n, 4, 3, 14) - 0.5) * 3.0, 0, 1)
    prints = fingerprints(n, 5, 15)
    rough = 0.7 + 0.3 * np.clip(np.maximum(smudge * 0.6, prints) + scr * 0.9, 0, 1)
    rough += (speck - 0.5) * 0.04
    rimg = Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8), "L")
    return nrm, rimg


def fur(n=512):
    # combed strands (noise stretched along y) gathered into soft clumps, lighter tips on the clump ridges
    strands = (periodic_noise(n, 160, 200, 10) * 0.55 + periodic_noise(n, 96, 201, 6) * 0.3 + periodic_noise(n, 256, 202, 16) * 0.15)
    clumps = fbm(n, 8, 3, 400)
    ridge = 1.0 - np.abs(clumps - 0.5) * 2.0
    h = strands * 0.8 + ridge * 0.9
    nrm = normal_from_height(h, 6.0)
    t = np.clip((h - h.min()) / (h.max() - h.min()), 0, 1)
    shade = 0.58 + 0.42 * t
    aimg = Image.fromarray((shade * 255).astype(np.uint8), "L").convert("RGB")
    return nrm, aimg


def wood_detail(n=1024):
    # fine grain lines (long along y), a few darker latewood bands, open pores = short dark dashes
    lines = periodic_noise(n, 180, 500, 3) * 0.55 + periodic_noise(n, 90, 501, 2) * 0.3 + periodic_noise(n, 360, 502, 6) * 0.15
    bands = periodic_noise(n, 24, 503, 1)
    late = np.clip((bands - 0.55) * 4.0, 0, 1)
    pores_f = periodic_noise(n, 300, 504, 40)
    pores = np.clip((pores_f - 0.82) * 10.0, 0, 1)
    tone = (lines - 0.5) * 0.6 - late * 0.12 - pores * 0.22
    tone -= tone.mean()
    a = np.clip(0.5 + tone, 0, 1)
    h = lines * 0.6 - pores * 0.9 - late * 0.2
    nrm = normal_from_height(h, 2.5)
    return Image.fromarray((a * 255).astype(np.uint8), "L"), nrm


def fine_detail(n=1024):
    # isotropic close-range detail for glazed tiles, lino, plaster and herringbone wood (any orientation):
    # soft mottling at three scales and sparse pinhole speckle
    mott = periodic_noise(n, 12, 600) * 0.45 + periodic_noise(n, 40, 601) * 0.3 + periodic_noise(n, 140, 602) * 0.15 + periodic_noise(n, 330, 604) * 0.1
    speck = np.clip((periodic_noise(n, 230, 603) * 0.6 + periodic_noise(n, 410, 605) * 0.4 - 0.72) * 7.0, 0, 1)
    tone = (mott - 0.5) * 0.6 - speck * 0.25
    tone -= tone.mean()
    a = np.clip(0.5 + tone, 0, 1)
    h = mott * 0.6 - speck * 0.8
    return Image.fromarray((a * 255).astype(np.uint8), "L"), normal_from_height(h, 2.0)


def main():
    os.makedirs(OUT, exist_ok=True)
    n, r = plastic()
    n.save(os.path.join(OUT, "plastic_n.png"))
    r.save(os.path.join(OUT, "plastic_r.png"))
    fn, fa = fur()
    fn.save(os.path.join(OUT, "fur_n.png"))
    fa.save(os.path.join(OUT, "fur_a.png"))
    wa, wn = wood_detail()
    wa.save(os.path.join(OUT, "wood_detail_a.png"))
    wn.save(os.path.join(OUT, "wood_detail_n.png"))
    wa.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "wood_detail_a_low.png"))
    wn.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "wood_detail_n_low.png"))
    fa, fn2 = fine_detail()
    fa.save(os.path.join(OUT, "fine_detail_a.png"))
    fn2.save(os.path.join(OUT, "fine_detail_n.png"))
    fa.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "fine_detail_a_low.png"))
    fn2.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "fine_detail_n_low.png"))
    print("detail maps written to", OUT)


if __name__ == "__main__":
    main()
