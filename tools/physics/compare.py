#!/usr/bin/env python3
"""Before / after table of two propstress.json files (docs/PHYSICS.md, section 9).

    python tools/physics/compare.py tools/physics/data/before_full.json shots/propstress_after/propstress.json
    python tools/physics/compare.py before.json after.json --collision tools/physics/data/before_collision.json

The collision baseline (audit / settle / stand / walk on the unchanged game) was a run of its own.
"""
import json
import sys


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def g(d, *keys, default=None):
    for k in keys:
        if not isinstance(d, dict) or k not in d:
            return default
        d = d[k]
    return d


def fmt(x):
    if x is None:
        return "-"
    if isinstance(x, bool):
        return "yes" if x else "no"
    if isinstance(x, float):
        return f"{x:.1f}" if abs(x) >= 10 else f"{x:.2f}"
    return str(x)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) < 2:
        print(__doc__)
        return 2
    before, after = load(args[0]), load(args[1])
    coll = load(sys.argv[sys.argv.index("--collision") + 1]) if "--collision" in sys.argv else before
    b, a, c = before["sections"], after["sections"], coll["sections"]
    rows = []

    def row(name, bv, av):
        rows.append((name, fmt(bv), fmt(av)))

    for room in ("bedroom", "living_room"):
        for phase, label in (("pull", "PULL every book"), ("open", "OPEN them where they lie"), ("close", "CLOSE them")):
            k = f"{room}_{phase}"
            if k not in g(b, "books", default={}) and k not in g(a, "books", default={}):
                continue
            row(f"{room}: {label}", "", "")
            row("  other props: fastest (units/s)", g(b, "books", k, "by_vmax"), g(a, "books", k, "by_vmax"))
            row("  other props: furthest moved", g(b, "books", k, "by_dmax"), g(a, "books", k, "by_dmax"))
            row("  other props moved > 1 / > 20 / > 60", "%s / %s / %s" % (g(b, "books", k, "by_moved"), g(b, "books", k, "by_far"), g(b, "books", k, "by_very_far")),
                "%s / %s / %s" % (g(a, "books", k, "by_moved"), g(a, "books", k, "by_far"), g(a, "books", k, "by_very_far")))
            row("  the books: fastest (units/s)", g(b, "books", k, "ac_vmax"), g(a, "books", k, "ac_vmax"))
            row("  the books: fastest spin (rad/s)", g(b, "books", k, "ac_wmax"), g(a, "books", k, "ac_wmax"))
            if phase == "pull":
                row("  landed out from the shelf: mean / max", "%s / %s" % (fmt(g(b, "books", k, "land_out_mean")), fmt(g(b, "books", k, "land_out_max"))),
                    "%s / %s" % (fmt(g(a, "books", k, "land_out_mean")), fmt(g(a, "books", k, "land_out_max"))))
                row("  landed more than 30 out", g(b, "books", k, "landed_over_30_out"), g(a, "books", k, "landed_over_30_out"))
            row("  nothing awake any more after (s; the wait is capped at 12 or 15)", g(b, "books", k, "sleep_s"), g(a, "books", k, "sleep_s"))
            row("  still awake at the end (before: by the node's flag, which the engine left stale)", g(b, "books", k, "awake_end"), g(a, "books", k, "awake_end"))
    for room in ("bedroom", "living_room"):
        for e in g(a, "books", f"{room}_single", default=[]) or []:
            row(f"{room}: ONE book pulled from a shelf {fmt(e.get('shelf_height'))} up", "", "")
            row("  landed this far beyond where it is let go", None, e.get("beyond_slide_out"))
            row("  fastest (units/s) / spin (rad/s)", None, "%s / %s" % (fmt(e.get("book_vmax")), fmt(e.get("book_wmax"))))
            row("  asleep after (s)", None, e.get("asleep_s"))
            row("  other props moved > 1", None, e.get("others_moved"))
    row("weapons (impulse only)", "", "")
    for k, label in (("rifle_light", "rifle burst on the lightest prop"), ("punch_light", "teddy punch on it"), ("roar_light", "dino roar on it"),
                     ("roar_heavy", "dino roar on the trophy"), ("grenade_castle", "grenade in the block castle"), ("shell_books", "tank shell among the books")):
        bv, av = g(b, "weapons", k, default={}), g(a, "weapons", k, default={})
        hit = "ac_vmax" if k.split("_")[0] in ("rifle", "punch", "roar") else "by_vmax"
        row(f"  {label}: fastest (units/s)", bv.get(hit), av.get(hit))
        if "moved" in bv or "moved" in av:
            row(f"  {label}: ended this far away", bv.get("moved"), av.get("moved"))
    row("push (pawns into props)", "", "")
    worst_b = max([max(v.get("by_vmax", 0), v.get("ac_vmax", 0)) for v in g(b, "push", default={}).values() if isinstance(v, dict)] or [None])
    worst_a = g(a, "push", "worst_speed")
    row("  fastest any prop went (units/s)", worst_b, worst_a)
    row("stream: a messy room leaves memory and comes back", "", "")
    row("  props not where they were left", g(b, "stream", "bedroom", "moved_by_reload"), g(a, "stream", "bedroom", "moved_by_reload"))
    row("  furthest from where it was left", g(b, "stream", "bedroom", "moved_by_reload_max"), g(a, "stream", "bedroom", "moved_by_reload_max"))
    row("  fastest prop once woken (units/s)", g(b, "stream", "bedroom", "by_vmax"), g(a, "stream", "bedroom", "by_vmax"))
    row("  moved > 20 once woken", g(b, "stream", "bedroom", "by_far"), g(a, "stream", "bedroom", "by_far"))
    row("restore: the saved object state applied again", "", "")
    row("  books not where they lay", g(b, "restore", "books", "books_moved_by_restore"), g(a, "restore", "books", "books_moved_by_restore"))
    row("  props moved > 20 afterwards", g(b, "restore", "books", "by_far"), g(a, "restore", "books", "by_far"))
    row("collision (own baseline run)", "", "")
    row("  idle flat: props awake by themselves at load", g(c, "settle", "idle", "awake_at_load"), g(a, "settle", "idle", "awake_at_load"))
    for room in ("hallway", "bedroom", "kitchen", "bathroom", "living_room"):
        row(f"  {room}: woken where built, furthest moved", g(c, "settle", room, "by_dmax"), g(a, "settle", room, "by_dmax"))
    row("  props built overlapping something", sum(g(c, "settle", r, "overlaps", default=0) for r in ("hallway", "bedroom", "kitchen", "bathroom", "living_room")),
        sum(g(a, "settle", r, "overlaps", default=0) for r in ("hallway", "bedroom", "kitchen", "bathroom", "living_room")))
    cs, as_ = g(c, "stand", default={}), g(a, "stand", default={})
    off = {"racer": 0.7, "tank": 0.15}
    c_inside = as_.get("inside_from_collider_bottom")
    b_inside = cs.get("inside_from_collider_bottom")
    if b_inside is None and "inside" in cs:   # the baseline listed every case measured from the pawn's origin
        b_inside = sum(1 for e in cs["inside"] if e["sunk"] - off.get(e["pawn"], 0.0) > 0.8)
    row("  toy drops that ended on top", g(cs, "totals", "on_top"), g(as_, "totals", "on_top"))
    row("  toy drops that ended inside what is drawn", b_inside, c_inside)
    row("  toy drops that ended off the target (it left)", g(cs, "totals", "off"), g(as_, "totals", "off"))
    row("  props shot away (> 20 units/s) by a landing toy", cs.get("props_kicked_over_20"), as_.get("props_kicked_over_20"))
    row("  fastest of those (units/s)", cs.get("prop_kick_vmax"), as_.get("prop_kick_vmax"))
    row("audit: prop types with a visible part outside every collider", g(c, "audit", "totals", "types_with_uncovered_parts"), g(a, "audit", "totals", "types_with_uncovered_parts"))
    row("audit: such parts", g(c, "audit", "totals", "uncovered_prop_parts"), g(a, "audit", "totals", "uncovered_prop_parts"))
    row("physics tick, idle flat (ms): scripts / server step", "%s / %s" % (fmt(g(c, "settle", "idle", "script_ms_mean")), fmt(g(c, "settle", "idle", "step_ms_mean"))),
        "%s / %s" % (fmt(g(a, "settle", "idle", "script_ms_mean")), fmt(g(a, "settle", "idle", "step_ms_mean"))))
    row("physics tick, a room's props all awake (ms): scripts / server step", "%s / %s" % (fmt(g(c, "settle", "living_room", "script_ms_mean")), fmt(g(c, "settle", "living_room", "step_ms_mean"))),
        "%s / %s" % (fmt(g(a, "settle", "living_room", "script_ms_mean")), fmt(g(a, "settle", "living_room", "step_ms_mean"))))
    row("every prop of the flat kicked awake: all asleep after (s; -1 = not within 10 s)", g(b, "cost", "all_asleep_after_s"), g(a, "cost", "all_asleep_after_s"))
    row("  per tick while they fly (ms): scripts / server step mean / max", None, "%s / %s / %s" % (fmt(g(a, "cost", "kick_script_ms_mean")), fmt(g(a, "cost", "kick_step_ms_mean")), fmt(g(a, "cost", "kick_step_ms_max"))))
    w = max(len(r[0]) for r in rows)
    print(f"| {'Measure'.ljust(w)} | Before | After |")
    print(f"|{'-' * (w + 2)}|---|---|")
    for name, bv, av in rows:
        print(f"| {name.ljust(w)} | {bv} | {av} |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
