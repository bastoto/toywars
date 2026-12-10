#!/usr/bin/env python3
"""Static story-contract checker: can a human player actually do every story objective?

Run before every story push (docs/STORY_CONTRACTS.md, "Reach check"):

    python tools/story/reach_check.py            # every chapter + side quest, Low and High
    python tools/story/reach_check.py --only ch1 # files whose name starts with "ch1"
    python tools/story/reach_check.py --all      # also list the OK lines
    python tools/story/reach_check.py --strict   # SUSPECT lines fail too

It reads the story data (assets/story/chapters/*.json, assets/story/side/*.json, collectibles.json) and a
world dump, tools/story/reach_world.json: room transforms, every house / story marker in world space, the
walkable nav mesh of every room and every live Interactable (focus, reach, requirement) with the stand points
around it and their line of sight, on Low (quality 0, the Switch profile) and High (2). The dump is made by a
short headless engine run (no window, ~30 s, ~400 MB) and only needs remaking when the house / object code
changes; the checker says so when src/map or src/interact no longer match it:

    powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 -Scenario story_reach -Headless -Timeout 600

The reach model is the game's own (src/interact/interactable.gd, interact.gd): a player can use an object
when |pawn origin + UP*0.9 - focus_global()| <= reach (the server allows +2.5, the prompt does not) and the
ray from that eye point to the focus is not blocked by WORLD geometry. Where a pawn can stand is the nav
mesh (agent radius 0.75, step 0.75, slope 46 deg): walkable from a room's floor, plus what each toy can jump
up to (jump heights parsed from src/pawns), plus the story's own climbs ("climb" actions) and start /
teleport points. Planes fly; racers and tanks only drive.

Verdicts:  OK  |  UNREACHABLE (no standable spot in reach for any toy that may do it)  |  MISSING (unknown
object / marker / item source)  |  LOW-ONLY-MISSING (exists on High, not on Low)  |  SUSPECT (works, but
only in a way a player may not find: from a toy the text doesn't name, no line of sight, only from the
chapter start point...). Reviewed SUSPECT lines can be accepted with a reason in reach_reviewed.json.
Exit code 1 when a blocker (UNREACHABLE / MISSING / LOW-ONLY-MISSING) is found.
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import math
import os
import re
import sys
from collections import defaultdict

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DUMP = os.path.join(ROOT, "tools", "story", "reach_world.json")
REVIEWED = os.path.join(ROOT, "tools", "story", "reach_reviewed.json")
QUALITY_NAMES = {"0": "Low", "2": "High"}

EYE = 0.9            # Interactable.distance_to_actor: pawn origin + UP * 0.9
GAP = 2.6            # horizontal gap between two nav islands a pawn can step / jump across (2 x agent radius + a bit)
STEP = 0.75          # nav agent_max_climb (pawns step up ledges this high without jumping)
NAV_SLACK = 0.75     # the nav mesh is eroded by the agent radius: a pawn stands up to this much closer
JUMP_TOL = 0.5       # nav erosion where a ramp meets a top (cell height, agent radius on a slope): a step that is
                     # really flush shows as a small rise between two islands
BLOCKERS = ("UNREACHABLE", "MISSING", "LOW-ONLY-MISSING")

## Floors the nav mesh can't see (it bakes static colliders only): moving "wade" floors etc., room-local
## [centre x, y, z], [size x, z], with what makes them. Keep in step with the code named.
PLATES = [
    # bathtub (map_library.bathroom: pos [-25, 0, -32], length 62, depth 28, walls 3; bath.gd: full level 12,
    # the wade floor rides 0.6 under it; story chapter 3 fills it before its bath objectives)
    {"room": "bathroom", "center": (-25.0, 11.4, -32.0), "size": (56.0, 22.0), "why": "the bath water (wade floor, full bath)"},
]


# --- small vector helpers -------------------------------------------------------------------------------

def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def dist(a, b):
    return math.sqrt(dot(sub(a, b), sub(a, b)))


def fmt(p):
    return "(%.1f, %.1f, %.1f)" % tuple(p)


def closest_on_tri(p, a, b, c):
    """Closest point to p on triangle abc (Ericson, Real-Time Collision Detection 5.1.5)."""
    ab, ac, ap = sub(b, a), sub(c, a), sub(p, a)
    d1, d2 = dot(ab, ap), dot(ac, ap)
    if d1 <= 0 and d2 <= 0:
        return a
    bp = sub(p, b)
    d3, d4 = dot(ab, bp), dot(ac, bp)
    if d3 >= 0 and d4 <= d3:
        return b
    vc = d1 * d4 - d3 * d2
    if vc <= 0 and d1 >= 0 and d3 <= 0:
        return add(a, mul(ab, d1 / (d1 - d3)))
    cp = sub(p, c)
    d5, d6 = dot(ab, cp), dot(ac, cp)
    if d6 >= 0 and d5 <= d6:
        return c
    vb = d5 * d2 - d1 * d6
    if vb <= 0 and d2 >= 0 and d6 <= 0:
        return add(a, mul(ac, d2 / (d2 - d6)))
    va = d3 * d6 - d5 * d4
    if va <= 0 and (d4 - d3) >= 0 and (d5 - d6) >= 0:
        w = (d4 - d3) / ((d4 - d3) + (d5 - d6))
        return add(b, mul(sub(c, b), w))
    denom = 1.0 / (va + vb + vc)
    v, w = vb * denom, vc * denom
    return add(a, add(mul(ab, v), mul(ac, w)))


def yaw_rot(yaw_deg, v):
    """Basis(Vector3.UP, yaw) * v, as Godot does it."""
    r = math.radians(yaw_deg)
    c, s = math.cos(r), math.sin(r)
    return (v[0] * c + v[2] * s, v[1], -v[0] * s + v[2] * c)


def v3(a, default=(0.0, 0.0, 0.0)):
    if a is None:
        return default
    return (float(a[0]), float(a[1]), float(a[2]))


# --- toys: what each kind can climb (parsed from the pawn scripts) --------------------------------------

def toy_stats():
    src = os.path.join(ROOT, "src", "pawns")

    def grab(text, pat, default):
        m = re.search(pat, text)
        return float(m.group(1)) if m else default

    pawn = open(os.path.join(src, "pawn.gd"), encoding="utf-8").read()
    gravity = grab(pawn, r"var gravity := ([\d.]+)", 26.0)
    base_possess = grab(pawn, r"var possess_radius := ([\d.]+)", 3.0)
    walker = open(os.path.join(src, "walker_toy.gd"), encoding="utf-8").read()
    walker_jump = grab(walker, r"var jump_velocity := ([\d.]+)", 10.0)
    trooper = open(os.path.join(src, "trooper.gd"), encoding="utf-8").read()
    out = {"trooper": {"climb": 0.9 * grab(trooper, r"JUMP_VEL := ([\d.]+)", 9.5) ** 2 / (2 * gravity), "possess": 0.0, "fly": False}}
    for f in sorted(glob.glob(os.path.join(src, "toys", "*.gd"))):
        kind = os.path.splitext(os.path.basename(f))[0]
        t = open(f, encoding="utf-8").read()
        walks = re.search(r"^extends (WalkerToy|FighterToy)", t, re.M) is not None
        jv = grab(t, r"jump_velocity = ([\d.]+)", walker_jump) if walks else 0.0
        jumps = grab(t, r"max_jumps = (\d+)", 1.0)
        climb = 0.9 * jumps * jv * jv / (2 * gravity)
        if "HOVER_FUEL_USE" in t:   # robot: lift-off + 2 s of hover jets at 2.5 u/s
            climb += 5.0
        out[kind] = {"climb": climb, "possess": grab(t, r"possess_radius = ([\d.]+)", base_possess),
                     "fly": kind == "plane"}
    return out


TOYS = toy_stats()
ALL_KINDS = sorted(k for k in TOYS if k != "trooper")


## Ways up the nav mesh can't see, room-local: a walkable link between two points (any walking toy), or a
## launcher (from a point you have to climb onto, up to `up` higher and `range` away in plan).
LINKS = [
    # hallway.gd _stairs: the craft-stick spiral (0.7 risers) from the floor to the hall cabinet top; its
    # trimesh collider only exists while a pawn is near the tube, so the baked nav mesh never has it
    {"room": "hallway", "a": (-24.5, 0.0, -16.0), "b": (-47.0, 70.0, -24.5), "why": "the craft-stick stairs"},
]
LAUNCHES = [
    # toaster.gd: a toy standing on the toaster (kitchen prop at [-39.5, 33, -56], body 6.2 tall) is thrown
    # 46 u/s straight up when the toast pops (~40 up) and steers in the air
    {"room": "kitchen", "at": (-39.5, 39.2, -56.0), "up": 40.0, "range": 30.0, "why": "the toaster launch"},
]


# --- the walkable world (nav mesh islands) ---------------------------------------------------------------

class Nav:
    def __init__(self, qd, plates=()):
        self.polys = []           # {room, pts, tris, comp, bb}
        self.grid = defaultdict(list)
        self.cell = 4.0
        vkey_of = {}
        parent = {}

        def find(x):
            while parent[x] != x:
                parent[x] = parent[parent[x]]
                x = parent[x]
            return x

        edge_owner = defaultdict(list)
        for room, n in sorted(qd["nav"].items()):
            verts = [tuple(v) for v in n["verts"]]
            for poly in n["polys"]:
                pts = [verts[i] for i in poly]
                if len(pts) < 3:
                    continue
                pi = len(self.polys)
                parent[pi] = pi
                keys = []
                for p in pts:
                    k = (round(p[0] * 10), round(p[1] * 10), round(p[2] * 10))
                    keys.append(vkey_of.setdefault(k, len(vkey_of)))
                for i in range(len(keys)):
                    a, b = keys[i], keys[(i + 1) % len(keys)]
                    edge_owner[(min(a, b), max(a, b))].append(pi)
                xs = [p[0] for p in pts]
                zs = [p[2] for p in pts]
                ys = [p[1] for p in pts]
                self.polys.append({"room": room, "pts": pts, "keys": keys,
                                   "tris": [(pts[0], pts[i], pts[i + 1]) for i in range(1, len(pts) - 1)],
                                   "bb": (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs))})
                for gx in range(int(math.floor(min(xs) / self.cell)), int(math.floor(max(xs) / self.cell)) + 1):
                    for gz in range(int(math.floor(min(zs) / self.cell)), int(math.floor(max(zs) / self.cell)) + 1):
                        self.grid[(gx, gz)].append(pi)
        for room, pts in plates:
            # a synthetic floor: one quad, its own island
            pi = len(self.polys)
            parent[pi] = pi
            keys = []
            for p in pts:
                keys.append(vkey_of.setdefault(("plate", pi, p), len(vkey_of)))
            for i in range(len(keys)):
                a, b = keys[i], keys[(i + 1) % len(keys)]
                edge_owner[(min(a, b), max(a, b))].append(pi)
            xs = [p[0] for p in pts]
            zs = [p[2] for p in pts]
            ys = [p[1] for p in pts]
            self.polys.append({"room": room, "pts": pts, "keys": keys, "plate": True,
                               "tris": [(pts[0], pts[i], pts[i + 1]) for i in range(1, len(pts) - 1)],
                               "bb": (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs))})
            for gx in range(int(math.floor(min(xs) / self.cell)), int(math.floor(max(xs) / self.cell)) + 1):
                for gz in range(int(math.floor(min(zs) / self.cell)), int(math.floor(max(zs) / self.cell)) + 1):
                    self.grid[(gx, gz)].append(pi)
        for owners in edge_owner.values():
            for o in owners[1:]:
                ra, rb = find(owners[0]), find(o)
                if ra != rb:
                    parent[ra] = rb
        comp_id = {}
        self.comps = []
        for pi, p in enumerate(self.polys):
            r = find(pi)
            if r not in comp_id:
                comp_id[r] = len(self.comps)
                self.comps.append({"room": p["room"], "polys": [], "area": 0.0, "ysum": 0.0, "ymin": 1e9, "ymax": -1e9})
            c = self.comps[comp_id[r]]
            p["comp"] = comp_id[r]
            c["polys"].append(pi)
            for a, b, cc in p["tris"]:
                ar = abs((b[0] - a[0]) * (cc[2] - a[2]) - (cc[0] - a[0]) * (b[2] - a[2])) * 0.5
                c["area"] += ar
                c["ysum"] += ar * (a[1] + b[1] + cc[1]) / 3.0
            c["ymin"] = min(c["ymin"], p["bb"][2])
            c["ymax"] = max(c["ymax"], p["bb"][3])
        for c in self.comps:
            c["y"] = c["ysum"] / c["area"] if c["area"] > 0 else c["ymin"]
        # island links: boundary points (every ~1 unit along the outline) of two islands close in plan -> the
        # rise between them
        boundary = defaultdict(set)   # comp -> boundary points
        for (a, b), owners in edge_owner.items():
            if len(owners) == 1:
                p = self.polys[owners[0]]
                pa = p["pts"][p["keys"].index(a)]
                pb = p["pts"][p["keys"].index(b)]
                n = max(1, int(math.ceil(dist(pa, pb) / 1.0)))
                for i in range(n + 1):
                    boundary[p["comp"]].add(add(pa, mul(sub(pb, pa), i / n)))
        bgrid = defaultdict(list)
        for ci, pts in boundary.items():
            for p in pts:
                bgrid[(int(math.floor(p[0] / GAP)), int(math.floor(p[2] / GAP)))].append((ci, p))
        self.rise = {}                # (from comp, to comp) -> lowest rise (to.y - from.y) over close vertex pairs
        for (gx, gz), items in bgrid.items():
            near = []
            for dx in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    near.extend(bgrid.get((gx + dx, gz + dz), []))
            for ca, pa in items:
                for cb, pb in near:
                    if ca == cb:
                        continue
                    if (pa[0] - pb[0]) ** 2 + (pa[2] - pb[2]) ** 2 > GAP * GAP:
                        continue
                    r = pb[1] - pa[1]
                    if r < self.rise.get((ca, cb), 1e9):
                        self.rise[(ca, cb)] = r
        self.adj = defaultdict(list)
        for (ca, cb), r in self.rise.items():
            self.adj[ca].append((cb, r))
        self._closure = {}

    def _cands(self, p, r=0.0):
        out = set()
        for gx in range(int(math.floor((p[0] - r) / self.cell)), int(math.floor((p[0] + r) / self.cell)) + 1):
            for gz in range(int(math.floor((p[2] - r) / self.cell)), int(math.floor((p[2] + r) / self.cell)) + 1):
                out.update(self.grid.get((gx, gz), ()))
        return out

    def ground(self, p, above=1.5):
        """Where a toy put at p comes to rest: the highest nav surface under it (it falls), or p."""
        best = None
        for pi in self._cands(p, 0.5):
            poly = self.polys[pi]
            for a, b, c in poly["tris"]:
                q = closest_on_tri((p[0], poly["bb"][3] + 1.0, p[2]), a, b, c)
                if abs(q[0] - p[0]) > 0.8 or abs(q[2] - p[2]) > 0.8 or q[1] > p[1] + above:
                    continue
                if best is None or q[1] > best[1]:
                    best = q
        return best if best is not None else p

    def near_comps(self, p, r):
        """Islands with a polygon within r of p in plan."""
        out = set()
        for pi in self._cands(p, r):
            bb = self.polys[pi]["bb"]
            dx = max(bb[0] - p[0], 0.0, p[0] - bb[1])
            dz = max(bb[4] - p[2], 0.0, p[2] - bb[5])
            if dx * dx + dz * dz <= r * r:
                out.add(self.polys[pi]["comp"])
        return out

    def locate(self, p, tol=1.2):
        """Nav island under / at a point (None when it is not on the nav mesh)."""
        best, best_d = None, tol
        for pi in self._cands(p, 0.6):
            poly = self.polys[pi]
            for a, b, c in poly["tris"]:
                q = closest_on_tri(p, a, b, c)
                d = dist(p, q)
                if d < best_d:
                    best, best_d = poly["comp"], d
        return best

    def nearest(self, p, comps, r):
        """(distance, point, island) of the closest nav point to p within r, in the given islands."""
        best = (1e9, None, None)
        for pi in self._cands(p, r):
            poly = self.polys[pi]
            if comps is not None and poly["comp"] not in comps:
                continue
            bb = poly["bb"]
            if p[0] < bb[0] - r or p[0] > bb[1] + r or p[2] < bb[4] - r or p[2] > bb[5] + r or p[1] < bb[2] - r or p[1] > bb[3] + r:
                continue
            for a, b, c in poly["tris"]:
                q = closest_on_tri(p, a, b, c)
                d = dist(p, q)
                if d < best[0]:
                    best = (d, q, poly["comp"])
        return best

    def closure(self, starts, climb, fly=False):
        """Islands reachable from `starts` walking, dropping and jumping up to `climb`."""
        if fly:
            return set(range(len(self.comps)))
        key = (frozenset(starts), round(climb, 2))
        if key in self._closure:
            return self._closure[key]
        seen = set(starts)
        todo = list(starts)
        while todo:
            c = todo.pop()
            for nb, r in self.adj[c]:
                if nb not in seen and r <= max(climb, STEP) + JUMP_TOL:
                    seen.add(nb)
                    todo.append(nb)
        self._closure[key] = seen
        return seen

    def describe(self, ci, floors):
        if ci is None:
            return "-"
        c = self.comps[ci]
        if ci in floors:
            return "%s floor" % c["room"]
        return "%s surface y=%.1f (%.0f u2)" % (c["room"], c["y"], c["area"])


# --- story data ----------------------------------------------------------------------------------------

def load_story():
    files = []
    for f in sorted(glob.glob(os.path.join(ROOT, "assets", "story", "chapters", "*.json"))):
        d = json.load(open(f, encoding="utf-8"))
        files.append({"name": os.path.basename(f)[:-5], "main": True, "d": d, "chapter": int(d.get("chapter", 99)),
                      "quests": d.get("quests", [])})
    for f in sorted(glob.glob(os.path.join(ROOT, "assets", "story", "side", "*.json"))):
        d = json.load(open(f, encoding="utf-8"))
        # challenges and post-game quests run in free play: the post-game "chapter" (8) is loaded then, not
        # the chapter they are filed under (its climbs, cast and placeholders are gone)
        free = bool(d.get("challenge")) or bool(d.get("postgame"))
        files.append({"name": os.path.basename(f)[:-5], "main": False, "d": d, "chapter": 8 if free else int(d.get("chapter", 99)),
                      "quests": [d] if "objectives" in d else d.get("quests", [])})
    return files


def actions_in(x):
    """Every action dict nested anywhere in a quest / objective / file (on_done, on_start, phases...)."""
    out = []
    if isinstance(x, dict):
        if "do" in x and isinstance(x.get("do"), str):
            out.append(x)
        for k, v in x.items():
            if k in ("text", "text_fr", "desc", "desc_fr"):
                continue
            out.extend(actions_in(v))
    elif isinstance(x, list):
        for v in x:
            out.extend(actions_in(v))
    return out


def source_hash():
    files = []
    for top in ("src/map", "src/interact"):
        for dp, _dn, fn in os.walk(os.path.join(ROOT, top)):
            for f in fn:
                if f.endswith(".gd"):
                    files.append(os.path.relpath(os.path.join(dp, f), ROOT).replace("\\", "/"))
    files.sort()
    acc = "".join(hashlib.md5(open(os.path.join(ROOT, f), "rb").read()).hexdigest() for f in files)
    return hashlib.md5(acc.encode("utf-8")).hexdigest()


# --- the checker ----------------------------------------------------------------------------------------

class World:
    def __init__(self, qname, qd, story):
        self.q = qname
        self.qd = qd
        self.objects = qd["objects"]
        self.rooms = qd["rooms"]
        plates = []
        for pl in PLATES:
            cx, cy, cz = pl["center"]
            hx, hz = pl["size"][0] * 0.5 - NAV_SLACK, pl["size"][1] * 0.5 - NAV_SLACK
            pts = [self.room_xf(pl["room"], (cx + sx * hx, cy, cz + sz * hz)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            plates.append((pl["room"], pts))
        self.nav = Nav(qd, plates)
        self._reach = {}
        self.links = []
        for ln in LINKS:
            a = self.nav.locate(self.room_xf(ln["room"], ln["a"]), 2.0)
            b = self.nav.nearest(self.room_xf(ln["room"], ln["b"]), None, 4.0)[2]
            if a is not None and b is not None:
                self.links.append((a, b, None, ln["why"]))
        self.launches = [(self.room_xf(l["room"], l["at"]), l["up"], l["range"], l["why"]) for l in LAUNCHES]
        # quest-file markers ("markers": {"<room>.<name>": [x, y, z, yaw?]}, room-local)
        self.quest_markers = {}
        for f in story:
            for src in [f["d"]] + f["quests"]:
                for name, v in (src.get("markers") or {}).items():
                    self.quest_markers.setdefault(name, []).append((f["name"], v))
        self.floors = set()
        for room in self.rooms:
            for mk in ("spawn", "start", "door"):
                p = qd["markers"].get("%s.%s" % (room, mk))
                if p:
                    c = self.nav.locate(tuple(p), 1.5)
                    if c is None:
                        _d, _q, c = self.nav.nearest(tuple(p), None, 3.0)
                    if c is not None:
                        self.floors.add(c)

    def room_xf(self, room, local):
        r = self.rooms.get(room)
        if r is None:
            return None
        return add(tuple(r["origin"]), yaw_rot(r["yaw"], local))

    def marker(self, name, fname=None):
        """World position of a story marker (house markers, then quest-file markers, then StoryMarkers)."""
        if not isinstance(name, str) or name == "":
            return None
        if name in self.qd["markers"]:
            return tuple(self.qd["markers"][name])
        defs = self.quest_markers.get(name)
        if defs:
            own = [v for fn, v in defs if fn == fname] or [defs[0][1]]
            return self.room_xf(name.split(".")[0], v3(own[0]))
        if name in self.qd["story_markers"]:
            return tuple(self.qd["story_markers"][name])
        return None

    def reach_set(self, kind, extra=()):
        t = TOYS.get(kind, TOYS["trooper"])
        key = (kind, tuple(sorted(extra)))
        if key in self._reach:
            return self._reach[key]
        got = set(self.nav.closure(tuple(sorted(set(self.floors) | set(extra))), t["climb"], t["fly"]))
        if not t["fly"]:
            for _ in range(4):
                more = set()
                for a, b, kinds, why in self.links:
                    if a in got and b not in got:
                        more.add(b)
                    if b in got and a not in got:
                        more.add(a)
                for at, up, rng, why in self.launches:
                    # get onto the launcher: an island you can reach close by, at most your climb below it
                    board = any(c in got and self.nav.comps[c]["ymax"] >= at[1] - t["climb"] - JUMP_TOL
                                for c in self.nav.near_comps(at, 5.0))
                    if board:
                        for c in self.nav.near_comps(at, rng):
                            if self.nav.comps[c]["ymin"] <= at[1] + up and c not in got:
                                more.add(c)
                if not more:
                    break
                got = set(self.nav.closure(tuple(sorted(got | more)), t["climb"], False))
        self._reach[key] = got
        return got


class Checker:
    def __init__(self, args):
        self.args = args
        self.story = load_story()
        self.dump = json.load(open(DUMP, encoding="utf-8"))
        self.worlds = {q: World(q, qd, self.story) for q, qd in sorted(self.dump["quality"].items())}
        self.reviewed = json.load(open(REVIEWED, encoding="utf-8")) if os.path.exists(REVIEWED) else {}
        self.rows = []
        self.cur_actions = []
        self.cur_quest = None
        self.lantern_at = ""       # Lumen's marker for the objective being checked (latest "lantern" action)
        self.spots = {}            # placeholder id -> (file name, spot dict)
        for f in self.story:
            for key in ("stub_spots", "spots"):
                for sp in f["d"].get(key, []) or []:
                    self.spots.setdefault(str(sp.get("id")), (f["name"], sp))
        self.requires_override = {}
        self.climbs = defaultdict(list)       # file -> [(object id, marker)]
        self.contents = defaultdict(list)     # item -> [(file, container)]
        self.gives = defaultdict(set)         # item -> {file}
        self.locks = defaultdict(set)         # file -> ids locked
        self.unlocks = defaultdict(set)       # file -> ids unlocked
        self.unlock_toys = defaultdict(list)  # file -> [kind] (whole file)
        for f in self.story:
            acts = actions_in(f["d"])
            for a in acts:
                do = a.get("do")
                if do == "requires":
                    self.requires_override[str(a.get("id"))] = list(a.get("kinds", []))
                elif do == "contents" and a.get("item"):
                    self.contents[str(a["item"])].append((f["name"], str(a.get("id"))))
                elif do == "give_item":
                    self.gives[str(a.get("item"))].add(f["name"])
                elif do == "lock":
                    self.locks[f["name"]].add(str(a.get("id")))
                elif do == "unlock":
                    self.unlocks[f["name"]].add(str(a.get("id")))
                elif do == "unlock_toy":
                    self.unlock_toys[f["name"]].append(str(a.get("kind")))
            for oid, hook in (f["d"].get("on_interact") or {}).items():
                for a in actions_in(hook):
                    if a.get("do") == "climb":
                        self.climbs[f["name"]].append((oid, str(a.get("marker"))))
            for q in f["quests"]:
                for oid, hook in (q.get("on_interact") or {}).items():
                    for a in actions_in(hook):
                        if a.get("do") == "climb":
                            self.climbs[f["name"]].append((oid, str(a.get("marker"))))
        self.chap_file = {f["chapter"]: f for f in self.story if f["main"]}
        coll = json.load(open(os.path.join(ROOT, "assets", "story", "collectibles.json"), encoding="utf-8"))
        self.collectibles = coll

    # --- context ---------------------------------------------------------------------------------------

    def context_files(self, f):
        """Files whose hooks (climbs) are live while f's objectives run: itself + its chapter's main file."""
        out = [f["name"]]
        cf = self.chap_file.get(f["chapter"])
        if cf and cf["name"] != f["name"]:
            out.append(cf["name"])
        return out

    def unlocked_before(self, f, q, oi):
        """Toy kinds unlocked when objective oi of quest q (file f) starts (lenient for the same chapter)."""
        kinds = set()
        for g in self.story:
            if g["main"] and g["chapter"] < f["chapter"]:
                kinds.update(self.unlock_toys[g["name"]])
        if f["chapter"] >= 8:
            return set(ALL_KINDS)
        cf = self.chap_file.get(f["chapter"])
        if not f["main"] and cf:
            kinds.update(self.unlock_toys[cf["name"]])  # side quests open mid-chapter: lenient
        # the main chapter: quests in chain order, objectives in order
        if f["main"]:
            order = self.chain_order(f)
            for qq in order:
                if qq is q:
                    break
                kinds.update(a.get("kind") for a in actions_in(qq) if a.get("do") == "unlock_toy")
        for qq in [q]:
            for o in qq.get("objectives", [])[:oi]:
                kinds.update(a.get("kind") for a in actions_in(o) if a.get("do") == "unlock_toy")
            kinds.update(a.get("kind") for a in actions_in(qq.get("objectives", [])[oi].get("on_start", [])) if a.get("do") == "unlock_toy")
            kinds.update(a.get("kind") for a in actions_in(qq.get("on_start", [])) if a.get("do") == "unlock_toy")
        kinds.update(a.get("kind") for a in actions_in(f["d"].get("setup", [])) if a.get("do") == "unlock_toy")
        return kinds

    def chain_order(self, f):
        qs = {str(q.get("id")): q for q in f["quests"]}
        first = str(f["d"].get("first_quest", f["quests"][0].get("id") if f["quests"] else ""))
        order, todo = [], [first]
        while todo:
            qid = todo.pop(0)
            if qid not in qs or qs[qid] in order:
                continue
            order.append(qs[qid])
            for a in actions_in(qs[qid]):
                if a.get("do") == "start_quest":
                    todo.append(str(a.get("id")))
        order += [q for q in f["quests"] if q not in order]
        return order

    def cast(self, f):
        """Named toys that can be alive during f: [(id, kind, marker, offset, where)]: f's own and its chapter's
        cast first (chapter "toys" and quest-level "toys", which spawn while that quest runs), then the other
        files of the same chapter (side quests running at the same time), then anywhere (marked)."""
        out = []
        cf = self.chap_file.get(f["chapter"])
        tiers = [[f] + ([cf] if cf and cf is not f else []),
                 [g for g in self.story if g["chapter"] == f["chapter"] and g is not f and g is not cf],
                 [g for g in self.story if g["chapter"] != f["chapter"]]]
        seen = set()
        for tier, files in enumerate(tiers):
            for src in files:
                for holder in [src["d"]] + [q for q in src["quests"] if q is not src["d"]]:
                    for t in holder.get("toys", []) or []:
                        tid = str(t.get("id"))
                        if tid in seen:
                            continue
                        seen.add(tid)
                        out.append((tid, str(t.get("type")), str(t.get("marker", "")), v3(t.get("offset")),
                                    "" if tier == 0 else ("cast of %s" % src["name"])))
        return out

    def extra_starts(self, w, f):
        """Islands the story puts the hero on by itself: the chapter start (its opening quest only) and the
        teleports that have run by now."""
        out = []   # (island, why, required kinds or None)
        if f["main"] and self.cur_quest is not None and self.chain_order(f) and self.chain_order(f)[0] is self.cur_quest:
            p = w.marker(str(f["d"].get("start", "")), f["name"])
            if p:
                out.append((w.nav.locate(p, 1.5), "chapter start " + str(f["d"].get("start")), None))
        for a in self.cur_actions:
            if a.get("do") == "teleport":
                p = w.marker(str(a.get("marker")), f["name"])
                if p:
                    out.append((w.nav.locate(p, 1.5), "teleport " + str(a.get("marker")), None))
        return [o for o in out if o[0] is not None]

    def climb_islands(self, w, f, kind):
        """Islands reached through the story's "climb" hooks (bed post, curtain...) by `kind`."""
        got = []
        for fn in self.context_files(f):
            for oid, mk in self.climbs[fn]:
                req = self.requires_of(w, oid)
                if req and kind not in req:
                    continue
                p = w.marker(mk, fn)
                if p is None:
                    continue
                ci = w.nav.locate(p, 1.5)
                if ci is None:
                    ci = w.nav.nearest(p, None, 3.0)[2]
                if ci is None:
                    continue
                tgt = self.target(w, oid)
                if tgt is None:
                    continue
                base = w.reach_set(kind)
                ok, _d, _c, _los = self.best_stand(w, tgt, base)
                if ok:
                    got.append((ci, "climb %s -> %s" % (oid, mk)))
        return got

    def reach_islands(self, w, f, kind, start_ok=True):
        """(islands, notes) a hero of `kind` can stand on during f."""
        base = set(w.reach_set(kind))
        why = {}
        for ci, how in self.climb_islands(w, f, kind):
            if ci not in base:
                for c2 in w.reach_set(kind, (ci,)) - base:
                    why.setdefault(c2, how)
                base |= w.reach_set(kind, (ci,))
        if start_ok:
            for ci, how, _k in self.extra_starts(w, f):
                if ci not in base:
                    more = w.reach_set(kind, (ci,)) - base
                    for c2 in more:
                        why.setdefault(c2, how)
                    base |= more
        return base, why

    # --- objects -----------------------------------------------------------------------------------------

    def requires_of(self, w, oid):
        if oid in self.requires_override:
            return self.requires_override[oid]
        o = w.objects.get(oid)
        if o is not None:
            return list(o.get("requires") or [])
        if oid in self.spots:
            return list(self.spots[oid][1].get("requires") or [])
        return []

    def target(self, w, oid):
        """{focus, reach, radius, samples or None, placeholder} for an id, or None."""
        if oid.endswith(".item"):
            oid = oid[:-5]
        o = w.objects.get(oid)
        if o is None:
            # parts that report as their parent (living_room.remote_* -> living_room.remote): the easiest one
            parts = [k for k, v in w.objects.items() if v.get("lock_parent") == oid]
            if parts:
                o = w.objects[sorted(parts)[0]]
        if o is not None:
            return {"id": oid, "focus": tuple(o["focus"]), "reach": float(o["reach"]), "radius": float(o["radius"]),
                    "samples": o["samples"], "placeholder": False, "cls": o["cls"]}
        if oid == "hallway.lantern" and self.lantern_at:
            # src/interact/objects/lantern.gd rides on Lumen (StoryLantern, placed by "lantern" actions): its key
            # sits ~5 from Lumen's marker, so count its reach 20 as 15 from the marker
            mp = w.marker(self.lantern_at, None)
            if mp is not None:
                return {"id": oid, "focus": add(mp, (0, 0.9, 0)), "reach": 15.0, "radius": 4.0, "samples": None,
                        "placeholder": True, "cls": "lantern"}
        if oid in self.spots:
            fn, sp = self.spots[oid]
            room = str(sp.get("room", oid.split(".")[0]))
            if "marker" in sp:
                mp = w.marker(str(sp["marker"]), fn)
                if mp is None:
                    return None
                room = str(sp["marker"]).split(".")[0]
                pos = add(mp, yaw_rot(w.rooms[room]["yaw"], v3(sp.get("offset"))))
            else:
                pos = w.room_xf(room, v3(sp.get("pos")))
                if pos is None:
                    return None
            reach = float(sp.get("reach", 5.0))
            return {"id": oid, "focus": add(pos, (0, 1.0, 0)), "reach": reach, "radius": max(2.0, reach * 0.35),
                    "samples": None, "placeholder": True, "cls": "placeholder"}
        return None

    def best_stand(self, w, tgt, islands):
        """(ok, eye distance, island, line of sight) of the best stand point for a target within islands."""
        f = tgt["focus"]
        if tgt["samples"] is None:
            d, q, c = w.nav.nearest(sub(f, (0, EYE, 0)), islands, tgt["reach"] + 3.0)
            if q is None:
                return False, None, None, None
            return d <= tgt["reach"] + NAV_SLACK * 0.5, d, c, None
        best = (False, None, None, None)
        for s in tgt["samples"]:
            p = (s[0], s[1], s[2])
            c = w.nav.locate(p, 0.8)
            if c is None or c not in islands:
                continue
            d = dist(add(p, (0, EYE, 0)), f)
            los = bool(s[3])
            ok = d <= tgt["reach"] and los
            key = (ok, los, -d)
            if best[1] is None or key > (best[0], bool(best[3]), -best[1]):
                best = (ok, d, c, los)
        return best

    # --- report ---------------------------------------------------------------------------------------------

    def add_row(self, f, q, oi, o, what, target, verdict, note, pos=None, kind="", surface=""):
        key = "%s:%s:%s:%s" % (f["name"], q.get("id"), oi, target)
        if verdict == "SUSPECT" and key in self.reviewed:
            verdict, note = "OK", "reviewed: " + str(self.reviewed[key])
        self.rows.append({"file": f["name"], "quest": str(q.get("id")), "i": oi, "type": what, "target": target,
                          "verdict": verdict, "note": note, "pos": pos, "kind": kind, "surface": surface, "key": key})

    def merge_rows(self):
        """Low and High give one row each per check: fold identical ones."""
        out = {}
        for r in self.rows:
            k = (r["key"], r["verdict"], r["note"])
            if k in out:
                out[k]["q"].add(r["q"])
            else:
                r2 = dict(r)
                r2["q"] = {r["q"]}
                out[k] = r2
        return list(out.values())

    # --- checks ---------------------------------------------------------------------------------------------

    def kinds_for(self, w, f, q, oi, o, oid=None):
        """Which pawns may do it: (kinds, named): the objective's kind, else the object's requirement, else anyone."""
        if o.get("kind"):
            return [str(o["kind"])], True
        req = self.requires_of(w, oid) if oid else []
        if req:
            return [k for k in req if k != "trooper"] + (["trooper"] if "trooper" in req else []), True
        unl = self.unlocked_before(f, q, oi)
        return ["trooper"] + sorted(k for k in unl if k in TOYS and not TOYS[k]["fly"]), False   # a plane can't stop to press

    def check_object(self, w, f, q, oi, o, oid, what):
        tgt = self.target(w, oid)
        if tgt is None:
            other = [ow for ow in self.worlds.values() if ow is not w and self.target(ow, oid) is not None]
            if other and w.q == "0":
                self.add_row(f, q, oi, o, what, oid, "LOW-ONLY-MISSING", "exists on High only (Low builds fewer of these)")
            else:
                self.add_row(f, q, oi, o, what, oid, "MISSING", "no object, placeholder or spot with this id")
            return
        req = self.requires_of(w, oid)
        if o.get("kind") and req and str(o["kind"]) not in req and not (str(o["kind"]) == "trooper" and "trooper" in req):
            self.add_row(f, q, oi, o, what, oid, "UNREACHABLE", "objective asks for %s but the object requires %s" % (o["kind"], req), tgt["focus"])
            return
        kinds, named = self.kinds_for(w, f, q, oi, o, oid)
        unl = self.unlocked_before(f, q, oi)
        results = []
        for k in kinds:
            isl, why = self.reach_islands(w, f, k)
            ok, d, c, los = self.best_stand(w, tgt, isl)
            results.append((k, ok, d, c, los, why.get(c)))
        good = [r for r in results if r[1]]
        lead = results[0]
        k, ok, d, c, los, via = (good[0] if good else lead)
        surf = w.nav.describe(c, w.floors)
        info = "reach %.1f, eye dist %s%s" % (tgt["reach"], "%.1f" % d if d is not None else "-",
                                               "" if tgt["samples"] is not None else " (placeholder: no LOS data)")
        if good:
            notes = []
            if via:
                notes.append("via " + via)
            if not named and k != "trooper":
                notes.append("only as %s (the trooper can't)" % k)
            if k != "trooper" and k not in unl and not str(o.get("type")) == "possess":
                notes.append("%s not unlocked yet here" % k)
            verdict = "SUSPECT" if [n for n in notes if not n.startswith("via ")] else "OK"
            self.add_row(f, q, oi, o, what, oid, verdict, "; ".join([info] + notes), tgt["focus"], k, surf)
            return
        # nothing works: say why
        any_isl = set(range(len(w.nav.comps)))
        okall, dall, call, losall = self.best_stand(w, tgt, any_isl)
        if d is not None and d <= tgt["reach"] and los is False:
            self.add_row(f, q, oi, o, what, oid, "SUSPECT", info + "; in reach but the line of sight is blocked", tgt["focus"], k, surf)
        elif okall:
            self.add_row(f, q, oi, o, what, oid, "UNREACHABLE", info + "; only usable from %s (no way up for %s)" % (
                w.nav.describe(call, w.floors), "/".join(kinds)), tgt["focus"], k, surf)
        else:
            self.add_row(f, q, oi, o, what, oid, "UNREACHABLE", info + "; no standable spot in reach at all (focus y=%.1f)" % tgt["focus"][1],
                         tgt["focus"], k, surf)

    def check_point(self, w, f, q, oi, o, name, radius, kinds, what, pos=None, named=True):
        p = pos if pos is not None else w.marker(name, f["name"])
        if p is None:
            self.add_row(f, q, oi, o, what, name, "MISSING", "unknown marker")
            return
        results = []
        for k in kinds:
            if TOYS.get(k, {}).get("fly"):
                results.append((k, True, 0.0, None, None))
                continue
            isl, why = self.reach_islands(w, f, k)
            best = (1e9, None, None)
            for t in (0.0, 0.5, 1.0):
                # a pawn counts in the air too: up to its jump / hover height above where it stands
                lift = TOYS.get(k, TOYS["trooper"])["climb"] * t
                d, qp, c = w.nav.nearest(sub(p, (0, lift, 0)), isl, radius + 3.0)
                if qp is not None and d < best[0]:
                    best = (d, qp, c)
            d, qp, c = best
            results.append((k, qp is not None and d < radius + NAV_SLACK, d if qp is not None else None, c, why.get(c)))
        good = [r for r in results if r[1]]
        k, ok, d, c, via = good[0] if good else results[0]
        surf = w.nav.describe(c, w.floors) if c is not None else ("flying" if ok else "-")
        info = "radius %.1f, nearest stand %s" % (radius, "%.1f" % d if d is not None else "> radius")
        if ok:
            notes = []
            if via:
                notes.append("via " + via)
            if not named and k != "trooper":
                notes.append("only as %s" % k)
            self.add_row(f, q, oi, o, what, name, "SUSPECT" if [n for n in notes if not n.startswith("via ")] else "OK",
                         "; ".join([info] + notes), p, k, surf)
        else:
            d2, q2, c2 = w.nav.nearest(p, None, radius + 3.0)
            extra = ("; only from %s" % w.nav.describe(c2, w.floors)) if q2 is not None and d2 < radius + NAV_SLACK else "; no standable spot within the radius"
            if what == "checkpoint" and any(TOYS.get(x, {}).get("climb", 0) > 2.0 for x in kinds):
                # a ring for a jumper / hover toy: long jumps and glides between islands are beyond this model
                self.add_row(f, q, oi, o, what, name, "SUSPECT", info + extra + " (as %s): an air route the model can't prove, fly it by hand" % "/".join(kinds), p, k, surf)
                return
            self.add_row(f, q, oi, o, what, name, "UNREACHABLE", info + extra + " (as %s)" % "/".join(kinds), p, k, surf)

    def actions_before(self, f, q, oi):
        """Actions that have run when objective oi of q starts, in order (the chapter's setup, earlier quests
        of the main chain, this quest's start, its earlier objectives, this objective's on_start)."""
        out = actions_in(f["d"].get("setup", []))
        cf = self.chap_file.get(f["chapter"])
        if not f["main"] and cf and f["d"].get("after"):
            # a side quest opens once its "after" quest is done: the main chain has run that far
            out = actions_in(cf["d"].get("setup", []))
            for qq in self.chain_order(cf):
                out += actions_in(qq)
                if str(qq.get("id")) == str(f["d"]["after"]):
                    break
            out += actions_in(f["d"].get("setup", []))
        if f["main"]:
            for qq in self.chain_order(f):
                if qq is q:
                    break
                out += actions_in(qq)
        out += actions_in(q.get("on_start", [])) + actions_in(q.get("objectives", [])[:oi])
        out += actions_in(q.get("objectives", [])[oi].get("on_start", [])) if oi < len(q.get("objectives", [])) else []
        return out

    def toy_pos(self, w, f, toy_id):
        for tid, kind, mk, off, _where in self.cast(f):
            if tid == toy_id:
                for a in self.cur_actions:
                    if a.get("do") == "move_toy" and str(a.get("toy")) == toy_id and a.get("marker"):
                        mk, off = str(a["marker"]), (0.0, 0.0, 0.0)   # moved by the story by now
                p = w.marker(mk, f["name"]) if mk else None
                if p is None:
                    return None, kind
                room = mk.split(".")[0]
                p = add(p, yaw_rot(w.rooms[room]["yaw"], off))
                return w.nav.ground(p), kind   # (StoryDirector.ground_at + gravity)
        return None, None

    def check_objective(self, w, f, q, oi, o):
        ty = str(o.get("type", ""))
        self.lantern_at = ""
        self.cur_actions = self.actions_before(f, q, oi)
        self.cur_quest = q
        for a in self.cur_actions:
            if a.get("do") == "lantern" and a.get("marker"):
                self.lantern_at = str(a["marker"])
        if ty in ("interact",):
            t = str(o.get("target", ""))
            if t.endswith("*"):
                ids = sorted(k for k in w.objects if k.startswith(t[:-1])) + sorted(k for k in self.spots if k.startswith(t[:-1]))
                if not ids:
                    self.add_row(f, q, oi, o, ty, t, "MISSING", "no object matches")
                    return
                t = ids[0]
            self.check_object(w, f, q, oi, o, t, ty)
        elif ty == "state":
            oid = str(o.get("target", ""))
            set_by_story = any(a.get("do") == "set_state" and a.get("id") == oid for a in actions_in(f["d"]))
            if self.target(w, oid) is None and set_by_story:
                return
            self.check_object(w, f, q, oi, o, oid, ty)
        elif ty == "sequence":
            for t in o.get("targets", []):
                self.check_object(w, f, q, oi, dict(o), str(t), "sequence")
        elif ty in ("goto", "stealth", "evade"):
            kinds = [str(o["kind"])] if o.get("kind") else None
            if kinds is None:
                unl = self.unlocked_before(f, q, oi)
                kinds = ["trooper"] + sorted(k for k in unl if k in TOYS)
            r = float(o.get("radius", 5.0 if ty == "goto" else 6.0))
            if o.get("toy"):
                p, _k = self.toy_pos(w, f, str(o["toy"]))
                if p is None:
                    self.add_row(f, q, oi, o, ty, "toy:" + str(o["toy"]), "MISSING", "named toy not in this chapter's cast")
                else:
                    self.check_point(w, f, q, oi, o, "toy:" + str(o["toy"]), float(o.get("radius", 8.0)), kinds, ty, p, bool(o.get("kind")))
            else:
                self.check_point(w, f, q, oi, o, str(o.get("marker", "")), r, kinds, ty, None, bool(o.get("kind")))
            for hm in o.get("hides", []) or []:
                self.check_point(w, f, q, oi, o, str(hm), float(o.get("hide_radius", 6.0)), kinds, "hide")
        elif ty == "deliver":
            self.check_item(w, f, q, oi, o)
            unl = self.unlocked_before(f, q, oi)
            kinds = [str(o["kind"])] if o.get("kind") else ["trooper"] + sorted(k for k in unl if k in TOYS)
            if o.get("toy"):
                p, _k = self.toy_pos(w, f, str(o["toy"]))
                if p is None:
                    self.add_row(f, q, oi, o, ty, "toy:" + str(o["toy"]), "MISSING", "named toy not in this chapter's cast")
                else:
                    self.check_point(w, f, q, oi, o, "toy:" + str(o["toy"]), float(o.get("radius", 5.0)), kinds, ty, p, False)
            else:
                self.check_point(w, f, q, oi, o, str(o.get("marker", "")), float(o.get("radius", 5.0)), kinds, ty, None, False)
        elif ty in ("collect", "have"):
            self.check_item(w, f, q, oi, o)
        elif ty == "possess":
            self.check_possess(w, f, q, oi, o)
        elif ty in ("race", "timed"):
            kind = str(o.get("kind", "trooper"))
            for cp in o.get("checkpoints", []):
                self.check_point(w, f, q, oi, o, str(cp), float(o.get("radius", 7.0)), [kind], "checkpoint")
        elif ty in ("survive", "defeat"):
            if o.get("marker") and w.marker(str(o["marker"]), f["name"]) is None:
                self.add_row(f, q, oi, o, ty, str(o["marker"]), "MISSING", "unknown marker")
        # HUD guidance / checkpoint markers must exist
        for key in ("marker", "checkpoint"):
            if ty in ("goto", "stealth", "evade", "deliver") and key == "marker":
                continue
            mk = o.get(key)
            if isinstance(mk, str) and mk and w.marker(mk, f["name"]) is None:
                self.add_row(f, q, oi, o, key, mk, "MISSING", "unknown %s marker" % key)

    def check_possess(self, w, f, q, oi, o):
        kind = str(o.get("kind", ""))
        cands = [(tid, k, mk, off) for tid, k, mk, off, where in self.cast(f)
                 if (not o.get("toy") or tid == str(o["toy"])) and (not kind or k == kind) and (o.get("toy") or not where)]
        unl = self.unlocked_before(f, q, oi)
        need = kind or (cands[0][1] if cands else "")
        if need and need not in unl:
            self.add_row(f, q, oi, o, "possess", need, "UNREACHABLE", "%s is not unlocked when this objective starts (unlocked: %s)" % (need, sorted(unl)))
        if not cands:
            if o.get("toy"):
                self.add_row(f, q, oi, o, "possess", "toy:" + str(o["toy"]), "MISSING", "named toy not in the cast")
            else:
                self.add_row(f, q, oi, o, "possess", kind, "SUSPECT", "no %s in this chapter's cast (only a toy brought along can do)" % kind)
            return
        rows = []
        for tid, k, mk, off in cands:
            p, _ = self.toy_pos(w, f, tid)
            if p is None:
                self.add_row(f, q, oi, o, "possess", "toy:" + tid, "MISSING", "cast marker %s unknown" % mk)
                return
            pr = TOYS.get(k, {}).get("possess", 3.0)
            self.check_point(w, f, q, oi, o, "toy:" + tid, pr, ["trooper"] + [x for x in sorted(unl) if x in TOYS and not TOYS[x]["fly"]], "possess", p, False)
            rows.append(self.rows[-1])
        # one reachable candidate is enough
        if any(r["verdict"] == "OK" for r in rows):
            for r in rows:
                if r["verdict"] != "OK":
                    self.rows.remove(r)

    def check_item(self, w, f, q, oi, o):
        item = str(o.get("item", ""))
        srcs = [(fn, cid) for fn, cid in self.contents.get(item, []) if fn in self.context_files(f) or fn == f["name"]]
        gives = self.gives.get(item, set())
        if not srcs and not gives:
            prev = [fn for fn, _c in self.contents.get(item, [])]
            self.add_row(f, q, oi, o, "item", item, "MISSING" if not prev else "SUSPECT",
                         "no container or give_item hands out '%s'%s" % (item, (" here (only in %s)" % prev) if prev else ""))
            return
        for fn, cid in srcs:
            self.check_object(w, f, q, oi, o, cid, "container")

    def check_collectibles(self, w):
        fake = {"name": "collectibles", "main": False, "chapter": 99, "d": {}, "quests": []}
        q = {"id": "collectibles"}
        for cat, lst in self.collectibles.items():
            if not isinstance(lst, list):
                continue
            for c in lst:
                cid = "%s:%s" % (cat, c.get("id"))
                if c.get("reward"):
                    continue   # handed out by a quest (give_item)
                if "container" in c:
                    self.check_object(w, fake, q, 0, {}, str(c["container"]), cid)
                    continue
                room = str(c.get("room", ""))
                if "marker" in c:
                    mp = w.marker(str(c["marker"]))
                    p = add(mp, yaw_rot(w.rooms[room]["yaw"], v3(c.get("pos")))) if mp and room in w.rooms else None
                else:
                    p = w.room_xf(room, v3(c.get("pos")))
                if p is None:
                    self.add_row(fake, q, 0, {}, cid, str(c.get("marker", room)), "MISSING", "unknown room / marker")
                    continue
                best = None
                for k in ["trooper"] + ALL_KINDS:
                    r = 2.2 if k == "trooper" else 4.0
                    if TOYS[k]["fly"]:
                        best = best or (k, 0.0)
                        continue
                    isl = w.reach_set(k)
                    d, qp, ci = w.nav.nearest(p, isl, r + 2.0)
                    if qp is not None and d < r + NAV_SLACK:
                        best = (k, d)
                        break
                if best is None:
                    self.add_row(fake, q, 0, {}, cid, cid, "SUSPECT", "optional find: no toy can get within pick-up range %s" % fmt(p), p)
                else:
                    self.add_row(fake, q, 0, {}, cid, cid, "OK", "as %s%s" % (best[0], " (flying)" if TOYS[best[0]]["fly"] else ""), p, best[0])

    def check_data(self):
        """Ids and references that don't depend on the world."""
        seen_q = {}
        fake_q = {"id": "-"}
        for f in self.story:
            for q in f["quests"]:
                qid = str(q.get("id"))
                if qid in seen_q and seen_q[qid] != f["name"]:
                    self.add_row(f, fake_q, 0, {}, "quest id", qid, "MISSING", "quest id also used in " + seen_q[qid])
                seen_q.setdefault(qid, f["name"])
            for a in actions_in(f["d"]):
                if a.get("do") == "start_quest":
                    qid = str(a.get("id"))
                    if not any(str(q.get("id")) == qid for g in self.story for q in g["quests"]):
                        self.add_row(f, fake_q, 0, {}, "start_quest", qid, "MISSING", "no quest with this id")
        # quest markers defined twice with different places
        w = next(iter(self.worlds.values()))
        chap_of = {f["name"]: f["chapter"] for f in self.story}
        for name, defs in w.quest_markers.items():
            by_ch = defaultdict(set)
            for fn, v in defs:
                by_ch[chap_of.get(fn)].add(tuple(round(float(x), 1) for x in v[:3]))
            if any(len(pts) > 1 for pts in by_ch.values()):
                fake = {"name": defs[0][0], "main": False, "chapter": 0, "d": {}, "quests": []}
                self.add_row(fake, fake_q, 0, {}, "marker clash", name, "SUSPECT", "defined differently in %s" % sorted({fn for fn, _v in defs}))
            if name in w.qd["markers"]:
                fake = {"name": defs[0][0], "main": False, "chapter": 0, "d": {}, "quests": []}
                self.add_row(fake, fake_q, 0, {}, "marker shadowed", name, "SUSPECT", "a house marker of this name wins over the quest file's (%s)" % sorted({fn for fn, _v in defs}))
        # containers whose item is set in several files (the registry keeps contents across chapters)
        by_cont = defaultdict(set)
        for item, lst in self.contents.items():
            for fn, cid in lst:
                by_cont[cid].add((fn, item))
        for cid, s in by_cont.items():
            items = {i for _f, i in s}
            if len(items) > 1:
                fake = {"name": sorted(s)[0][0], "main": False, "chapter": 0, "d": {}, "quests": []}
                self.add_row(fake, fake_q, 0, {}, "contents clash", cid, "SUSPECT", "holds different items in %s" % sorted(s))
        # locked targets with no unlock in the same file
        for f in self.story:
            for q in f["quests"]:
                for oi, o in enumerate(q.get("objectives", [])):
                    for t in [o.get("target")] + list(o.get("targets", []) or []):
                        if t and t in self.locks[f["name"]] and t not in self.unlocks[f["name"]]:
                            self.add_row(f, q, oi, o, "lock", str(t), "SUSPECT", "locked in this file and never unlocked here")

    def run(self):
        h = source_hash()
        stale = h != self.dump.get("source_hash")
        only = self.args.only
        self.check_data()
        for qname, w in self.worlds.items():
            for f in self.story:
                if only and not any(f["name"].startswith(o) for o in only):
                    continue
                for q in f["quests"]:
                    for oi, o in enumerate(q.get("objectives", [])):
                        n0 = len(self.rows)
                        self.check_objective(w, f, q, oi, o)
                        for r in self.rows[n0:]:
                            r["q"] = qname
            if not only:
                n0 = len(self.rows)
                self.check_collectibles(w)
                for r in self.rows[n0:]:
                    r["q"] = qname
        for r in self.rows:
            r.setdefault("q", "*")
        rows = self.merge_rows()
        order = {"UNREACHABLE": 0, "LOW-ONLY-MISSING": 1, "MISSING": 2, "SUSPECT": 3, "OK": 4}
        rows.sort(key=lambda r: (order[r["verdict"]], r["file"], r["quest"], r["i"]))
        counts = defaultdict(int)
        for r in rows:
            counts[r["verdict"]] += 1
            if r["verdict"] == "OK" and not self.args.all:
                continue
            qs = "+".join(QUALITY_NAMES.get(x, x) for x in sorted(r["q"])) if "*" not in r["q"] else "data"
            print("%-16s %-22s %-18s #%-2s %-10s %-34s %s" % (r["verdict"], r["file"], r["quest"], r["i"], r["type"], r["target"], qs))
            line = "      " + r["note"]
            if r["pos"] is not None:
                line += " | at %s" % fmt(r["pos"])
            if r["kind"]:
                line += " | as %s" % r["kind"]
            if r["surface"]:
                line += " | stand: %s" % r["surface"]
            print(line)
        print()
        print("reach check: %s" % ", ".join("%s %d" % (k, counts[k]) for k in ["OK", "SUSPECT", "MISSING", "LOW-ONLY-MISSING", "UNREACHABLE"]))
        if stale:
            print("WARNING: tools/story/reach_world.json is older than src/map / src/interact: remake it (see the header)")
        fail = any(counts[b] for b in BLOCKERS) or (self.args.strict and counts["SUSPECT"])
        return 1 if fail else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--only", nargs="*", help="file name prefixes (ch1, s_dojo, ix_...)")
    ap.add_argument("--all", action="store_true", help="also print OK lines")
    ap.add_argument("--strict", action="store_true", help="SUSPECT lines fail too")
    args = ap.parse_args()
    if not os.path.exists(DUMP):
        print("no %s: make it first (see the header of this script)" % DUMP)
        return 2
    return Checker(args).run()


if __name__ == "__main__":
    sys.exit(main())
