#!/usr/bin/env python3
"""Static physics check (docs/PHYSICS.md). No game launch.

    python tools/physics/prop_check.py            # code rules + the committed audit; exit 1 on an ERROR
    python tools/physics/prop_check.py --all      # also list the accepted exceptions
    python tools/physics/prop_check.py --accept   # after a new audit dump: record that it matches the code

Two parts:

1. CODE RULES, over src/**/*.gd (not src/dev): everything that pushes, freezes, moves or creates a physics
   body has to go through the few helpers that keep it bounded (PhysicsProp, Pawn.teleport_to,
   Interactable.moving_body). A line that really needs the raw call carries the marker `physics-ok` and a
   reason in a comment.

2. AUDIT RULES, over tools/physics/prop_audit.json: the collider audit and prop inventory made by the
   headless scenario (no window, ~10 s):
       powershell -NoProfile -ExecutionPolicy Bypass -File tools/shot.ps1 -Scenario propstress -Headless `
           -Timeout 600 -Engine "--fixed-fps 60" -Extra "--quality=2","--sections=audit+inventory+stand+walk"
       copy shots/propstress/propstress.json tools/physics/prop_audit.json ; python tools/physics/prop_check.py --accept
   It lists visible parts with no collider, props without one, kinematic parts nested in a moving prop, masses,
   bounce, damping and layers out of policy, and toys that ended inside something in the stand / walk tests.
   The check warns when src/map, src/interact or src/physics changed since the dump was accepted.
"""
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "src"
AUDIT = ROOT / "tools" / "physics" / "prop_audit.json"
STAMP = ROOT / "tools" / "physics" / "prop_audit.sha"

# --- part 1: code rules -----------------------------------------------------------------------------------

PHYS = "src/physics/physics_prop.gd"
RULES = [
    # (id, regex, files allowed to match, what to do instead)
    ("raw-impulse", r"\.?\bapply_(central_)?(impulse|force)\(|\bapply_torque(_impulse)?\(",
     {PHYS}, "push props with PhysicsProp.hit() / kick() / twist() / shove(): they bound the speed"),
    ("raw-freeze", r"\bfreeze(_mode)?\s*=[^=]",
     {PHYS, "src/anim/corpse.gd", "src/ui/main_menu.gd"},
     "freeze props with PhysicsProp.begin_scripted() / hold_at(): a frozen KINEMATIC body that moves sweeps the room"),
    ("kinematic-freeze", r"FREEZE_MODE_KINEMATIC", {PHYS},
     "never freeze a prop KINEMATIC on the server (only the client-side follower in PhysicsProp does)"),
    ("raw-velocity", r"\b(linear|angular)_velocity\s*=[^=]",
     {PHYS, "src/physics/debris.gd", "src/anim/corpse.gd"},
     "set speeds through PhysicsProp (end_scripted / release_hold / place_at_rest)"),
    ("raw-sleep", r"\bsleeping\s*=[^=]", {PHYS, "src/anim/corpse.gd", "src/map/house/house.gd"},
     "wake or rest a prop with PhysicsProp.wake() / rest(): a plain write emits no sleeping_state_changed"),
    ("new-rigid-body", r"\bRigidBody3D\.new\(\)", {"src/physics/debris.gd", "src/anim/corpse.gd"},
     "movable things are PhysicsProp (PropCatalog.make_prop); cosmetic bodies go through Debris / Corpse"),
    ("new-moving-body", r"\bAnimatableBody3D\.new\(\)", {"src/interact/interactable.gd", "src/interact/objects/bath.gd"},
     "moving colliders come from Interactable.moving_body() (host exception, instant snap)"),
    ("trimesh", r"ConcavePolygonShape3D|create_trimesh|create_multiple_convex", {"src/map/house/hallway.gd"},
     "boxes and simple convex shapes only (Switch); the one static trimesh is the craft-stick stairs"),
    ("new-material", r"\bPhysicsMaterial\.new\(\)", {PHYS, "src/physics/debris.gd", "src/anim/corpse.gd"},
     "friction and bounce come from PhysicsProp's tables"),
    ("layer-literal", r"\bcollision_(layer|mask)\s*=\s*[1-9]\d*\b", set(),
     "use the Layers constants"),
    ("pawn-jump", r"\b(pawn|toy|trooper|hero|pw|tr)\.(global_position|global_transform)\s*=[^=]",
     {"src/pawns/pawn.gd"},
     "jump a pawn with Pawn.teleport_to() (or set its transform before add_child): a plain change sweeps it"),
]


def code_findings():
    out = []
    for path in sorted(SRC.rglob("*.gd")):
        rel = path.relative_to(ROOT).as_posix()
        if rel.startswith("src/dev/"):
            continue
        for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split("#", 1)[0]
            if not code.strip() or "physics-ok" in line:
                continue
            for rid, rx, allowed, fix in RULES:
                if rel in allowed:
                    continue
                if re.search(rx, code):
                    out.append(("ERROR", rid, f"{rel}:{n}: {line.strip()[:110]}\n        -> {fix}"))
    return out


# --- part 2: audit rules ------------------------------------------------------------------------------------

# Visible parts that are deliberately not solid. Every entry is listed in docs/PHYSICS.md with its reason.
EXCEPT_TYPES = {
    "big_plant": "foliage: thin leaves and stems (the pot is solid)",
    "bathtub": "water and foam (liquid: you wade in it, the wade floor is the collider), taps, plug chain",
    "towel_rail": "hanging towel (cloth)",
    "laundry_basket": "clothes hanging over the rim (cloth)",
    "big_rug": "flat fringe (0.15 thick)",
    "cup": "pencils standing in the cup (thin)",
    "utensil_crock": "utensils standing in the crock (thin)",
    "toothbrush_cup": "toothbrushes standing in the cup (thin)",
    "vase": "flowers (thin stems, petals)",
    "plant": "cactus arms and flowers (small)",
    "castle": "pennants on the roofs (thin cloth)",
    "crayon_box": "crayon tips sticking out of the box (small)",
    "trophy": "handles (thin loops)",
    "kettle": "handle arch and spout (thin)",
    "pot": "handles (thin)",
    "rolling_pin": "the two handles (thin: the roller is the collider)",
    "toaster": "slots and lever on top (flat)",
    "kchair": "seat pad (flat)",
    "dog_bed": "cushion bulge (soft, under 1.5)",
    "coffee_table": "magazine on the shelf (flat)",
    "tv_stand": "trim strip (flat)",
    "microwave": "door handle, dial (small)",
    "radio": "aerial (thin rod)",
    "trash_bin": "pedal (flat)",
    "track": "side rails (under 1.5 high)",
    "radiator": "valve (small)",
    "counter": "tap spouts, sponge, sink strainer (small)",
    "fridge": "magnets, paper, things on top (flat or small), door seal",
    "washing_machine": "the drum is hollow (you can get in), laundry inside (cloth), dial",
    "vanity": "taps, basin rim, bottles inside the closed mirror cabinet",
    "toilet": "flush lever, roll holder arm (small)",
    "wall_cabinet": "handles (small)",
    "high_chair": "round legs inside square colliders (under 2 out)",
    "bed": "ball finials on the posts, piping (small)",
    "desk": "",
    "toy_chest": "rope handles (thin); the toys inside are one solid heap",
    "lamp": "springs along the arms (thin)",
    "sofa": "blanket fold (cloth)",
    "armchair": "",
    "piano": "pedals, badge, metronome, photo frame, key caps (small or flat)",
    "fireplace": "embers and flames (not solid), clock hands",
    "bookcase": "ornaments between the books, trailing plant on top (small, leaves)",
    "floor_lamp": "bulb and the rim of the shade (the shade is a cylinder just inside its cone)",
    "wall_shelf": "bracket arms, plant leaves",
    "range_hood": "light strip (flat)",
    "bookshelf": "",
}
# Shell / decor parts (room builders): path fragments -> reason.
EXCEPT_SHELL = [
    ("Curtains", "curtains, tie-backs, pull cords (cloth)"),
    ("Mobile", "the bedroom's hanging mobile (thin, turning, under the ceiling)"),
    ("CoatStand", "coats and scarf on the coat stand (cloth); the pole and base are solid"),
    ("CraftStairs", "craft-stick stairs: their static trimesh collider is added while a pawn or prop is near (memory)"),
    ("Hinge", "door leaves: panels and handles within 1.6 of the leaf collider"),
    ("valve", "radiator valve knob (small)"),
    ("ShoeRack", "shoes on the rack (small, within 2.1)"),
]
# Shell parts without a name: (room, where, reason).
EXCEPT_AT = [
    ("bathroom", [32.12, 42.62, 42.37], "bathrobe hanging on its hook (cloth)"),
    ("bathroom", [32.0, 44.0, 42.8], "the bathrobe's hook rail (under the robe, on the wall)"),
    ("kitchen", [-32.0, 45.15, -60.4], "herb pot saucer on the window sill (flat, the sill is solid)"),
    ("kitchen", [-20.0, 45.15, -60.4], "herb pot saucer on the window sill"),
    ("kitchen", [-8.0, 45.15, -60.4], "herb pot saucer on the window sill"),
]
CEILING_BAND = 30.0   # parts hanging within this of the ceiling: lamps, curtain rods (only planes get there)


def stale_hash():
    h = hashlib.sha1()
    for d in ("src/map", "src/interact", "src/physics"):
        for path in sorted((ROOT / d).rglob("*.gd")):
            h.update(path.relative_to(ROOT).as_posix().encode())
            h.update(path.read_bytes().replace(b"\r\n", b"\n"))
    return h.hexdigest()


def audit_findings(show_all):
    out = []
    if not AUDIT.exists():
        return [("WARN", "audit", f"no {AUDIT.relative_to(ROOT).as_posix()}: run the propstress scenario (see the top of this file)")]
    d = json.loads(AUDIT.read_text(encoding="utf-8"))
    if not STAMP.exists() or STAMP.read_text().strip() != stale_hash():
        out.append(("WARN", "stale", "src/map, src/interact or src/physics changed since the audit was accepted: "
                    "dump it again and run with --accept"))
    sec = d.get("sections", {})
    st = d.get("settings", {})
    if st:
        g = st.get("gravity")
        if g is not None and abs(g - 26.0) > 0.01:
            out.append(("ERROR", "gravity", f"default gravity is {g}: props, pawns and projectiles all fall at 26"))
        if (st.get("max_linear_velocity") or 0) > 80:
            out.append(("ERROR", "speed-limit", f"Jolt max_linear_velocity {st.get('max_linear_velocity')}: the safety net is 60"))
        if (st.get("sleep_velocity_threshold") or 0) < 0.1:
            out.append(("ERROR", "sleep", f"sleep_velocity_threshold {st.get('sleep_velocity_threshold')}: at 1 unit = 2.8 cm props never settle below 0.1"))
    audit = sec.get("audit", {})
    accepted = 0
    for room, r in audit.get("rooms", {}).items():
        for u in r.get("uncovered", []):
            reason = next((why for frag, why in EXCEPT_SHELL if frag in u["path"]), None)
            if reason is None:
                reason = next((why for rm, at, why in EXCEPT_AT if rm == room and max(abs(a - b) for a, b in zip(at, u["at"])) < 1.5), None)
            if reason is None and u["at"][1] > r["room_size"][1] - CEILING_BAND:
                reason = "ceiling fixture (lamp, curtain rod): out of reach except for planes"
            if reason is None and min(u["ext"]) <= 0.3:
                reason = "flat or thread-thin (pictures and decals on the walls, light pull cords)"
            if reason is None and max(u["ext"]) <= 2.6:
                reason = "small detail (under 2.6 units: coat hooks, the herbs on the kitchen sill)"
            if reason is None and u["max_out"] <= 2.0 and u["frac"] < 0.7:
                reason = "partly outside its collider by less than 2 units"
            if reason is None:
                out.append(("WARN", "shell-no-collider", f"{room}: {u['path']} at {u['at']} size {u['ext']} "
                            f"({int(u['frac'] * 100)}% of it, up to {u['max_out']} out) has no collider"))
            else:
                accepted += 1
                if show_all:
                    out.append(("OK", "exception", f"{room}: {u['path']} at {u['at']}: {reason}"))
        for n in r.get("nested", []):
            if n["parent"].startswith("RigidBody3D") and not n["child"].startswith("RigidBody3D"):
                out.append(("ERROR", "nested-body", f"{room} shell: {n['child']} under {n['parent']}"))
        seen = set()
        for p in r.get("props", []):
            t = p["tag"]
            if p["n_shape"] == 0 and p["n_mesh"] > 0:
                out.append(("ERROR", "no-collider", f"{room}: prop {t} has meshes and no collision shape at all"))
            if "trimesh" in p.get("shape_kinds", {}):
                out.append(("ERROR", "trimesh", f"{room}: prop {t} uses a trimesh collider"))
            if t in seen:
                continue
            seen.add(t)
            for u in p.get("uncovered", []):
                big = max(u["ext"]) >= 6.0 and sorted(u["ext"])[1] >= 3.0 and u["max_out"] >= 3.0
                if t in EXCEPT_TYPES and not big:
                    accepted += 1
                    if show_all:
                        out.append(("OK", "exception", f"{t}: part at {u['at']} size {u['ext']}: {EXCEPT_TYPES[t] or 'within tolerance'}"))
                elif t in EXCEPT_TYPES and EXCEPT_TYPES[t]:
                    accepted += 1
                    if show_all:
                        out.append(("OK", "exception", f"{t}: BIG part at {u['at']} size {u['ext']} up to {u['max_out']} out: {EXCEPT_TYPES[t]}"))
                else:
                    out.append(("WARN", "prop-no-collider", f"{t} ({room}): part {u['path']} at {u['at']} size {u['ext']} "
                                f"({int(u['frac'] * 100)}%, up to {u['max_out']} out) has no collider"))
    inv = sec.get("inventory", {})
    for lab, e in sorted(inv.get("by_type", {}).items()):
        if e["mass_min"] < 0.049:
            out.append(("ERROR", "mass", f"{lab}: {e['mass_min']:.3f} kg is under the 0.05 kg floor"))
        if e["bounce"] > 0.35:
            out.append(("ERROR", "bounce", f"{lab}: bounce {e['bounce']} (two props add theirs up: keep it <= 0.3)"))
        if e["layer"] != 16 or e["mask"] != 19:
            out.append(("ERROR", "layers", f"{lab}: layer {e['layer']} mask {e['mask']} (props are layer PROPS, mask WORLD|PAWNS|PROPS)"))
        if abs(e["gravity_scale"] - 1.0) > 0.001:
            out.append(("ERROR", "gravity-scale", f"{lab}: gravity scale {e['gravity_scale']}"))
        if e["ang_damp"] < 0.45:
            out.append(("ERROR", "damping", f"{lab}: angular damping {e['ang_damp']} (it would roll or spin on and on)"))
        if e.get("sub_bodies", 0) > 0 and show_all:
            out.append(("OK", "nested-body", f"{lab}: carries {e['sub_bodies']} kinematic part(s): Interactable.moving_body() excepts them from their host"))
    for r in inv.get("props", []):
        if r["min_extent"] < 2.4 and not r["ccd"] and not r["freeze"]:
            out.append(("ERROR", "thin-no-ccd", f"{r['label']} ({r['room']}): {r['min_extent']} thin without continuous collision"))
        if r["mass"] > 60:
            out.append(("WARN", "mass", f"{r['label']} ({r['room']}): {r['mass']} kg is heavier than any movable thing should be: make it static furniture"))
    pawns = inv.get("pawns", {})
    for kind, pw in sorted(pawns.items()):
        if pw["layer"] != 2 or pw["mask"] != 19:
            out.append(("ERROR", "layers", f"pawn {kind}: layer {pw['layer']} mask {pw['mask']} (pawns are layer PAWNS, mask WORLD|PAWNS|PROPS)"))
    stand = sec.get("stand", {})
    for tgt, n in sorted(stand.get("inside_from_collider_bottom_by_target", {}).items()):
        t = tgt.split("[")[0].split(".")[0]
        if t in EXCEPT_TYPES and EXCEPT_TYPES[t]:
            accepted += 1
            if show_all:
                out.append(("OK", "stand-inside", f"{tgt}: {n} drop(s) ended inside: {EXCEPT_TYPES[t]}"))
        else:
            out.append(("WARN", "stand-inside", f"{tgt}: {n} toy drop(s) ended inside it (below what is drawn there)"))
    for e in sec.get("walk", {}).get("through_surface", []):
        out.append(("WARN", "walk-through", f"the soldier walked {e['past_surface']} into {e['target']}"))
    out.append(("INFO", "summary", f"{accepted} accepted exceptions (listed in docs/PHYSICS.md; --all shows them)"))
    return out


def main():
    if "--accept" in sys.argv:
        STAMP.write_text(stale_hash() + "\n")
        print("accepted: the audit matches the current src/map, src/interact, src/physics")
        return 0
    show_all = "--all" in sys.argv
    findings = code_findings() + audit_findings(show_all)
    order = {"ERROR": 0, "WARN": 1, "INFO": 2, "OK": 3}
    findings.sort(key=lambda f: order[f[0]])
    for level, rid, text in findings:
        print(f"{level:5} {rid}: {text}")
    errors = sum(1 for f in findings if f[0] == "ERROR")
    warns = sum(1 for f in findings if f[0] == "WARN")
    print(f"\n{errors} error(s), {warns} warning(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
