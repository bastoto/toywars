"""Toy challenges (interact lane): writes assets/story/side/ix_ch_*.json and src/interact/courses.gd.

Each course is a list of checkpoints: own markers (room-local [x, y, z], registered into the apartment's
room markers by Interact._course_markers as "<room>.ixc_<course>_<n>") or existing house markers by name.
Medal thresholds come from the path length and the toy's top speed:
  gold = length / speed * 1.3 + overhead,  silver = gold * 1.35,  bronze = gold * 1.9,
  the race clock (fail and retry) = bronze * 1.3.
Run: python tools/story/make_challenges.py
"""
import json, math, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
SIDE = os.path.join(ROOT, "assets", "story", "side")

# house markers used by courses (global apartment coordinates, from shot.ps1 -Scenario ixids), for lengths only
HOUSE = {
    "kitchen.pet_corner": (84, 0, -134), "kitchen.cat_flap": (103, 0, -18), "living_room.cat_flap": (103, 0, 9),
    "living_room.under_sofa": (50, 0, 93), "hallway.shoe_rack": (-30, 9, -13), "hallway.radiator_top": (-38, 22.4, -69.5),
    "hallway.phone": (6, 24, -14), "hallway.hall_cabinet_top": (-78, 70, -64.5), "hallway.storage_box": (-89, 83, -64.5),
    "hallway.from_bedroom": (-98, 0, -48), "hallway.runner_rug": (-30, 0.3, -40), "hallway.from_kitchen": (38, 0, -48),
    "hallway.coat_stand": (20, 0, -28), "hallway.from_living": (-70, 0, -20), "hallway.from_bathroom": (6, 0, -60),
    "kitchen.toaster_top": None, "kitchen.fridge_top": None,
}

SPEED = {"racer": 30.0, "plane": 34.0, "monkey": 11.0, "dino": 9.0, "pirate": 8.0, "doll": 10.0, "knight": 10.0,
         "ninja": 12.0, "tank": 10.0, "robot": 9.0, "": 11.0}

markers = {}   # room -> {key: [x, y, z]}


def L(who, en, fr):
    return {"who": who, "en": en, "fr": fr}


def course(room, name, pts):
    """Own checkpoints: returns marker names, registers room-local positions."""
    out = []
    for i, p in enumerate(pts):
        key = "ixc_%s_%d" % (name, i + 1)
        markers.setdefault(room, {})[key] = [float(v) for v in p]
        out.append("%s.%s" % (room, key))
    return out


def length(names):
    pts = []
    for n in names:
        room, key = n.split(".", 1)
        if room in markers and key in markers[room]:
            pts.append((room, tuple(markers[room][key])))
        else:
            pts.append(("house", HOUSE.get(n)))
    tot = 0.0
    for (ra, a), (rb, b) in zip(pts, pts[1:]):
        if a is None or b is None or ra != rb:
            tot += 40.0   # a room change or an unknown marker: a rough allowance
        else:
            tot += math.dist(a, b)
    return tot


def medals(names, kind, overhead=0.0):
    t = length(names) / SPEED.get(kind, 11.0)
    gold = math.ceil(t * 1.3 + overhead)
    silver = math.ceil(gold * 1.35)
    bronze = math.ceil(gold * 1.9)
    return {"gold": gold, "silver": silver, "bronze": bronze, "unit": "seconds"}, math.ceil(bronze * 1.3)


import sys as _sys
_sys.path.insert(0, os.path.dirname(__file__))
from dlg_util import keep_splits, split_long


def write(q):
    p = os.path.join(SIDE, q["id"] + ".json")
    if "dialogue" in q:
        # the story lane's line splits survive a rebuild; lines still too long for the box are split
        if os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                keep_splits(q["dialogue"], json.load(f).get("dialogue", {}))
        split_long(q["dialogue"])
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(q, f, ensure_ascii=False, indent="\t")
        f.write("\n")


def challenge(cid, chapter, room, after, kind, ride, title, title_fr, desc, desc_fr, cps, text, text_fr,
              intro, done, radius=8, overhead=0.0, extra_start=None, extra_done=None, pre=None):
    med, limit = medals(cps, kind, overhead)
    # the toy's intro plays when the player takes the course on (rides the toy / reaches the start), not when
    # the chapter offers the challenge (every offered challenge would talk at once on load)
    intro_do = [{"do": "dialogue", "id": cid + "_intro", "scene": True}] + (extra_start or [])
    objs = []
    if kind:
        objs.append({"type": "possess", "kind": kind, "text": ride[0], "text_fr": ride[1], "on_done": intro_do})
    else:
        objs.append({"type": "goto", "marker": cps[0], "radius": radius, "text": "Go to the start", "text_fr": "Va au départ", "on_done": intro_do})
    objs += pre or []
    race = {"type": "race", "time": limit, "radius": radius, "checkpoints": cps, "text": text, "text_fr": text_fr,
            "fail": "Too slow! Back to the start.", "fail_fr": "Trop lent ! Retour au départ.",
            "on_done": [{"do": "dialogue", "id": cid + "_done", "scene": True}] + (extra_done or [])}
    if kind:
        race["kind"] = kind
    objs.append(race)
    q = {"id": cid, "chapter": chapter, "room": room, "auto": "chapter", "challenge": True, "medals": med,
         "title": title, "title_fr": title_fr, "desc": desc, "desc_fr": desc_fr,
         "start": cps[0], "objectives": objs,
         "dialogue": {cid + "_intro": {"mode": "scene", "lines": intro}, cid + "_done": {"mode": "scene", "lines": done}}}
    if after:
        q["after"] = after
    write(q)
    return cid, med


RIDE = {
    "racer": ("Ride Dash", "Prends le contrôle de Dash"), "monkey": ("Ride Clash", "Prends le contrôle de Clash"),
    "dino": ("Ride Gobble", "Prends le contrôle de Gobble"), "plane": ("Ride Skylark", "Prends le contrôle d'Alouette"),
    "pirate": ("Ride Captain Corkbeard", "Prends le contrôle du Capitaine Barbe-Bouchon"),
    "doll": ("Ride Coco", "Prends le contrôle de Coco"), "ninja": ("Ride Hush", "Prends le contrôle de Chut"),
    "knight": ("Ride Sir Wobblesworth", "Prends le contrôle de Sire Bancal"), "tank": ("Ride Brick", "Prends le contrôle de Brique"),
    "robot": ("Ride Seven", "Prends le contrôle de Sept"),
}
table = []

# --- bedroom ---------------------------------------------------------------------------------------------
cps = course("bedroom", "climb", [(-53, 19, 0), (-8, 21, 44), (38, 29, -38), (62, 67, 14)])
table.append(challenge("ix_ch_bed_climb", 2, "bedroom", "c2_hall", "monkey", RIDE["monkey"],
    "Summit Clash", "Le sommet de Clash", "Bed, toy chest, desk, bookshelf: the bedroom's four peaks, as fast as hands allow.",
    "Le lit, le coffre, le bureau, l'étagère : les quatre sommets de la chambre, aussi vite que les mains le permettent.",
    cps, "Climb the four peaks: bed, toy chest, desk, top of the bookshelf", "Grimpe les quatre sommets : lit, coffre, bureau, haut de l'étagère",
    [L("clash", "CLANG! Sorry. CLANG! I mean: four summits. I used to clash at the top of each one. Now I just want to get there first.", "CLANG ! Pardon. CLANG ! Je veux dire : quatre sommets. Avant, je cymbalais en haut de chacun. Maintenant, je veux juste y arriver le premier.")],
    [L("clash", "Top of the shelf! No clang. ...Okay, one small clang. A victory clang.", "En haut de l'étagère ! Pas de clang. ... Bon, un petit clang. Un clang de victoire.")], radius=7, overhead=4))
cps = course("bathroom", "smash", [(24, 1, -12), (34, 1, -2), (46, 1, 36), (6, 1, 30), (-18, 1, 41), (-6, 1, 30)])
table.append(challenge("ix_ch_bath_smash", 3, "bathroom", "c3_tide", "dino", RIDE["dino"],
    "Gobble's Tidy-Up", "Le grand rangement de Gobble", "Gobble has been told to tidy the bathroom. His method is to stomp through every pile of toilet rolls and towels.",
    "On a demandé à Gobble de ranger la salle de bain. Sa méthode : piétiner chaque pile de rouleaux et de serviettes.",
    cps, "Stomp through every pile: toilet rolls, towels, the big duck", "Piétine chaque pile : rouleaux, serviettes, le gros canard",
    [L("gobble", "Inès says: tidy the bathroom. I say: what if it's tidy when there are no piles left? ...Because I stepped on them.", "Maman dit : range la salle de bain. Moi je dis : et si c'était rangé quand il n'y a plus de tas ? ... Parce que je les ai piétinés.")],
    [L("gobble", "All tidy. Everything is on the floor, so nothing can fall off anything. That's science.", "Tout est rangé. Tout est par terre, donc plus rien ne peut tomber. C'est de la science.")], radius=8, overhead=3))
# Bramble's bounce (teddy, ch1): heavy toy, high jumps
cps = course("bedroom", "bounce", [(6, 0.5, 18), (-53, 19, 20), (-53, 19, -4), (-8, 21, 44), (6, 0.5, 6), (-30, 0.5, 30)])
table.append(challenge("ix_ch_bed_bounce", 1, "bedroom", "c1_eye", "teddy", RIDE.get("teddy", ("Ride Bramble", "Prends le contrôle de Bramble")),
    "Bramble's Bounce", "Les rebonds de Bramble", "The bed is a trampoline if you're heavy enough. Bramble is exactly heavy enough.",
    "Le lit devient un trampoline quand on est assez lourd. Bramble est exactement assez lourd.",
    cps, "Bounce the bed end to end, hop onto the toy chest, back to camp", "Rebondis d'un bout à l'autre du lit, saute sur le coffre, retour au camp",
    [L("bramble", "Mmm. Noa isn't allowed to jump on the bed. Nobody said anything about bears.", "Mmm. Noa n'a pas le droit de sauter sur le lit. Personne n'a rien dit pour les ours.")],
    [L("bramble", "Ohh. My stuffing is all on one side now. Worth it.", "Ohh. Tout mon rembourrage est d'un seul côté maintenant. Ça valait le coup.")], radius=8, overhead=6))
# Dash's under-bed tunnel run (racer, ch1)
cps = course("bedroom", "tunnel", [(20, 0.5, 30), (-53, 0.5, 30), (-53, 0.5, -14), (-10, 0.5, -46), (24, 0.5, -46), (60, 0.5, 0), (20, 0.5, 30)])
table.append(challenge("ix_ch_bed_tunnel", 1, "bedroom", "c1_camp", "racer", RIDE["racer"],
    "Under-Bed Express", "L'express sous le lit", "Under the bed end to end (mind the legs), round the block towers, past the desk and home along the shelf.",
    "Sous le lit d'un bout à l'autre (attention aux pieds), autour des tours de cubes, devant le bureau et retour le long de l'étagère.",
    cps, "Under the bed, round the blocks, past the desk, home", "Sous le lit, autour des cubes, devant le bureau, retour",
    [L("dash", "Under the bed it's dark and full of socks. Perfect race track. Socks are just speed bumps with feelings.", "Sous le lit, il fait noir et c'est plein de chaussettes. Piste parfaite. Les chaussettes, c'est des ralentisseurs avec des sentiments.")],
    [L("dash", "New record! Probably! I forgot to start counting! AGAIN!", "Nouveau record ! Sûrement ! J'ai oublié de compter ! ENCORE !")], radius=8, overhead=3))
cps = ["hallway.runner_rug", "hallway.coat_stand", "hallway.phone", "hallway.radiator_top", "hallway.hall_cabinet_top", "hallway.from_living"]
table.append(challenge("ix_ch_hall_rings", 7, "hallway", "", "plane", RIDE["plane"],
    "Night Flight", "Vol de nuit", "The last night before the battle. Skylark wants one lap of the hall: coat stand, phone, radiator, cabinet top.",
    "La dernière nuit avant la bataille. Alouette veut un tour du couloir : portemanteau, téléphone, radiateur, haut du buffet.",
    cps, "Fly the hall: coat stand, phone, radiator, cabinet top", "Vole dans le couloir : portemanteau, téléphone, radiateur, haut du buffet",
    [L("skylark", "I've never flown outside. But tonight the hall is the sky. One lap, Pip. For luck.", "Je n'ai jamais volé dehors. Mais ce soir, le couloir, c'est le ciel. Un tour, Pip. Pour la chance.")],
    [L("skylark", "Clear skies all the way to the cabinet. Whatever happens tomorrow: I flew tonight.", "Grand beau jusqu'au buffet. Quoi qu'il arrive demain : ce soir, j'ai volé.")], radius=8, overhead=3))

# --- kitchen ---------------------------------------------------------------------------------------------
cps = course("kitchen", "counter", [(0, 0.5, -20), (30, 34, -44), (-10, 34, -44), (-50, 34, -44), (-36, 0.5, -28), (0, 0.5, 16), (45, 0.5, 30), (0, 0.5, -20)])
table.append(challenge("ix_ch_kit_counter", 2, "kitchen", "c2_hall", "racer", RIDE["racer"],
    "Counter Run", "La course du plan de travail", "Up the tray ramp, the whole length of the counter, down the track and a lap under the table.",
    "La rampe du plateau, tout le plan de travail, la descente par la piste et un tour sous la table.",
    cps, "Up the ramp, along the counter, down the track, under the table", "La rampe, le plan de travail, la piste, sous la table",
    [L("dash", "Counter run! Seventeen seconds is my record. Sixteen if Sam isn't cooking. Fifteen if the toaster is off. GO!", "La course du plan de travail ! Dix-sept secondes, c'est mon record. Seize si Sam ne cuisine pas. Quinze si le grille-pain est éteint. PARTEZ !")],
    [L("dash", "Did you see that? Did you SEE that? Again. Again! Okay, after a little cooling down.", "T'as vu ça ? T'as VU ça ? Encore. Encore ! Bon, après une petite pause pour refroidir.")], radius=8, overhead=4))
cps = course("kitchen", "launch", [(-39.5, 42, -56)]) + ["kitchen.fridge_top"]
table.append(challenge("ix_ch_kit_launch", 2, "kitchen", "c2_seven", "robot", RIDE["robot"],
    "Toast Trajectory", "Trajectoire grillée", "Seven has computed a toaster launch that lands on top of the fridge. He would like someone else to test it.",
    "Sept a calculé un lancer de grille-pain qui atterrit sur le frigo. Il aimerait que quelqu'un d'autre le teste.",
    cps, "Climb on the toaster, push the lever, land on top of the fridge", "Monte sur le grille-pain, baisse la manette, atterris sur le frigo",
    [L("seven", "Launch angle: nearly vertical. Steering in the air: required. Probability of landing on the fridge: high. Probability of landing in the sink: also high.", "Angle de lancement : presque vertical. Pilotage en vol : obligatoire. Probabilité d'atterrir sur le frigo : élevée. Probabilité d'atterrir dans l'évier : élevée aussi.")],
    [L("seven", "Landed. I will now update the probability of the sink to 'lower'. Thank you for your service to science.", "Atterri. Je mets à jour la probabilité de l'évier : « plus basse ». Merci pour ton service rendu à la science.")], radius=7, overhead=8))
# start / finish on clear floor beside the bowls (kitchen.pet_corner itself is inside the dog bed)
rs = course("kitchen", "relay", [(-32, 0.5, 22)])
cps = rs + ["kitchen.cat_flap", "living_room.cat_flap", "living_room.under_sofa", "living_room.cat_flap", "kitchen.cat_flap"] + rs
table.append(challenge("ix_ch_flap_relay", 4, "kitchen", "c4_tv", "", None,
    "Cat Flap Relay", "Le relais de la chatière", "Biscotte's route: food bowl, cat flap, under the sofa and back. Biscotte does it in four seconds. You won't.",
    "L'itinéraire de Biscotte : la gamelle, la chatière, sous le canapé, et retour. Biscotte le fait en quatre secondes. Pas toi.",
    cps, "The cat's route: bowl, flap, under the sofa, and back", "La route du chat : gamelle, chatière, sous le canapé, et retour",
    [L("bramble", "Bramble to Pip. Biscotte does this every evening. I've timed her: you are about to lose to a cat. Good luck. Over.", "Bramble à Pip. Biscotte fait ça tous les soirs. Je l'ai chronométrée : tu vas perdre contre un chat. Bonne chance. Terminé.")],
    [L("pip", "Done! Through the flap twice and I only got stuck once.", "Fini ! Deux fois la chatière et je ne suis resté coincé qu'une fois."),
     L("bramble", "Mmm. Biscotte sends her regards. She watched the whole thing from the windowsill. Over.", "Mmm. Biscotte te salue. Elle a tout regardé depuis le rebord de la fenêtre. Terminé.")], radius=7, overhead=6))

# living-room target practice (Brick): three dummies, one after another (tank dummies: Brick's own rig)
tk = course("living_room", "target", [(-28, 0, 50), (60, 0, -20), (-60, 0, -50), (0, 0, 30)])
tmed = {"gold": 25, "silver": 34, "bronze": 50, "unit": "seconds"}
objs = [{"type": "possess", "kind": "tank", "text": RIDE["tank"][0], "text_fr": RIDE["tank"][1],
         "on_done": [{"do": "dialogue", "id": "ix_ch_liv_targets_intro", "scene": True}]}]
for i, mk in enumerate(tk[:3]):
    objs.append({"type": "defeat", "tag": "ixc_target_%d" % (i + 1),
                 "on_start": [{"do": "spawn_enemy", "kind": "tank", "marker": mk, "tag": "ixc_target_%d" % (i + 1), "name": "Practice dummy", "health": 0.35}],
                 "text": ["Target one: by the board games", "Target two: by the game box", "Target three: by the radiator"][i],
                 "text_fr": ["Cible un : près des jeux de société", "Cible deux : près de la boîte de jeu", "Cible trois : près du radiateur"][i]})
objs[-1]["on_done"] = [{"do": "dialogue", "id": "ix_ch_liv_targets_done", "scene": True}]
write({"id": "ix_ch_liv_targets", "chapter": 6, "room": "living_room", "auto": "chapter", "challenge": True,
       "medals": tmed, "title": "Target Practice", "title_fr": "Tir d'entraînement",
       "desc": "Brick wants to see if he's still got it. Three practice dummies, one after another, as fast as you can.",
       "desc_fr": "Brique veut voir s'il a encore la main. Trois mannequins d'entraînement, l'un après l'autre, le plus vite possible.",
       "start": tk[3], "objectives": objs,
       "dialogue": {"ix_ch_liv_targets_intro": {"mode": "scene", "lines": [L("brick", "Three targets. They pop up one at a time. Don't wait for them to say hello.", "Trois cibles. Elles sortent une par une. N'attends pas qu'elles disent bonjour.")]},
                    "ix_ch_liv_targets_done": {"mode": "scene", "lines": [L("brick", "Hm. Acceptable. ...Fine. Good. That was good, Private. Don't let it go to your turret.", "Hm. Acceptable. ... Bon. Bien. C'était bien, soldat. Que ça ne te monte pas à la tourelle.")]}}})
table.append(("ix_ch_liv_targets", tmed))

# --- bathroom --------------------------------------------------------------------------------------------
cps = course("bathroom", "regatta", [(-48, 12, -24), (-2, 12, -24), (-2, 12, -40), (-48, 12, -40), (-25, 12, -32)])
table.append(challenge("ix_ch_bath_regatta", 3, "bathroom", "c3_tide", "pirate", RIDE["pirate"],
    "The Bathtub Regatta", "La régate de la baignoire", "A full tub, four buoys (rubber ducks), one captain. Round the tub and back to the middle.",
    "Une baignoire pleine, quatre bouées (des canards), un capitaine. Le tour de la baignoire et retour au milieu.",
    cps, "Sail round the four duck buoys and back to the middle", "Fais le tour des quatre canards-bouées et reviens au milieu",
    [L("corkbeard", "Hoist the sails! A regatta, lad, in honour of the bath being full and the plughole being SHUT. Firmly shut.", "Hissez les voiles ! Une régate, moussaillon, en l'honneur de la baignoire pleine et de la bonde FERMÉE. Bien fermée.")],
    [L("corkbeard", "A fine bit of seamanship! Not a single duck capsized. Well. One. It was asking for it.", "Belle manœuvre ! Pas un seul canard chaviré. Enfin. Un. Il l'avait cherché.")], radius=8, overhead=4,
    extra_start=[{"do": "set_state", "id": "bathroom.plug", "patch": {"pulled": False}}, {"do": "set_state", "id": "bathroom.tap_bath", "patch": {"water": 1.0}}]))
cps = course("bathroom", "catwalk", [(8, 0.5, 6), (40, 17, -28), (47, 27, -6), (46, 23, 36), (-25, 21, -19), (-47, 31, 14)])
table.append(challenge("ix_ch_bath_catwalk", 3, "bathroom", "c3_tide", "doll", RIDE["doll"],
    "Coco's Catwalk", "Le défilé de Coco", "Toilet lid, washing machine, laundry basket, bath rim, vanity: Coco's runway is anything high and shiny.",
    "Abattant, lave-linge, panier à linge, rebord de la baignoire, lavabo : le podium de Coco, c'est tout ce qui est haut et brillant.",
    cps, "Hop the runway: toilet lid, washer, laundry, bath rim, vanity", "Saute le podium : abattant, lave-linge, linge, baignoire, lavabo",
    [L("coco", "Darling, a catwalk is just a floor that believes in itself. Double jump on the turns. And SMILE.", "Mon chou, un podium, c'est juste un sol qui croit en lui. Double saut dans les virages. Et SOURIS.")],
    [L("coco", "Fabulous. The vanity mirror says so, and the vanity mirror never lies. It just exaggerates.", "Fabuleux. Le miroir du lavabo le dit, et le miroir ne ment jamais. Il exagère, c'est tout.")], radius=7, overhead=6))
# Hush's lights-out stealth run: four chalk marks in the corners, two Dimmed sentries roaming the dark.
# Each mark is a stealth leg: a sentry that is hunting you within 9 units sends you back to the last mark.
marks = course("bathroom", "shadow", [(-4, 0.5, 4), (-38, 0.5, -8), (24, 0.5, -38), (32, 0.5, 22), (-24, 0.5, 32)])
sentries = course("bathroom", "sentry", [(6, 0, -14), (6, 0, 24)])
smed = {"gold": 28, "silver": 40, "bronze": 60, "unit": "seconds"}
objs = [{"type": "possess", "kind": "ninja", "text": RIDE["ninja"][0], "text_fr": RIDE["ninja"][1],
         "on_done": [{"do": "set_state", "id": "bathroom.curtains", "patch": {"open": False}}, {"do": "set_state", "id": "bathroom.light_switch", "patch": {"on": False}},
                     {"do": "dialogue", "id": "ix_ch_bath_shadow_intro", "scene": True},
                     {"do": "spawn_enemy", "kind": "robot", "marker": sentries[0], "tag": "ixc_sentry", "name": "Dimmed sentry", "health": 1.0},
                     {"do": "spawn_enemy", "kind": "knight", "marker": sentries[1], "tag": "ixc_sentry", "name": "Dimmed sentry", "health": 1.0}]}]
names = [("the corner by the vanity", "le coin du lavabo"), ("the corner by the toilet", "le coin des toilettes"),
         ("the corner by the washing machine", "le coin du lave-linge"), ("the corner by the towels", "le coin des serviettes")]
for k in range(4):
    objs.append({"type": "stealth", "tag": "ixc_sentry", "detect": 9, "radius": 6, "marker": marks[k + 1], "checkpoint": marks[k],
                 "text": "Mark %d of 4: %s, unseen" % (k + 1, names[k][0]), "text_fr": "Marque %d sur 4 : %s, sans être vu" % (k + 1, names[k][1]),
                 "fail": "Spotted! Back to the last mark.", "fail_fr": "Repéré ! Retour à la dernière marque."})
objs[-1]["on_done"] = [{"do": "clear_enemies", "tag": "ixc_sentry"}, {"do": "set_state", "id": "bathroom.curtains", "patch": {"open": True}},
                       {"do": "dialogue", "id": "ix_ch_bath_shadow_done", "scene": True}]
write({"id": "ix_ch_bath_shadow", "chapter": 5, "room": "bathroom", "auto": "chapter", "after": "c5_night", "challenge": True,
       "medals": smed, "title": "Lights Out Run", "title_fr": "Course dans le noir",
       "desc": "Curtains shut, light off, two Dimmed sentries roaming. Hush's chalk marks are in the four corners.",
       "desc_fr": "Rideaux tirés, lumière éteinte, deux sentinelles éteintes qui rôdent. Les marques à la craie de Chut sont dans les quatre coins.",
       "start": marks[0], "objectives": objs,
       "dialogue": {"ix_ch_bath_shadow_intro": {"mode": "scene", "lines": [L("hush", "...", "..."), L("pip", "He switched the light off, drew the curtains and pointed at two shapes moving in the dark. I think that means: don't let them see you.", "Il a éteint la lumière, tiré les rideaux et montré deux formes qui bougent dans le noir. Je crois que ça veut dire : ne te fais pas voir.")]},
                    "ix_ch_bath_shadow_done": {"mode": "scene", "lines": [L("hush", "...", "..."), L("pip", "He bowed! Hush bowed at me! ...I think. It's very dark.", "Il s'est incliné ! Chut s'est incliné devant moi ! ... Je crois. Il fait très noir.")]}}})
table.append(("ix_ch_bath_shadow", smed))

# --- living room -----------------------------------------------------------------------------------------
cps = course("living_room", "lowpass", [(0, 20, 30), (0, 7, -8), (-30, 40, -60), (-50, 32, -8), (-71, 76, 70), (68, 42, -60), (95, 50, 70), (0, 20, 30)])
table.append(challenge("ix_ch_liv_lowpass", 4, "living_room", "c4_skylark", "plane", RIDE["plane"],
    "Low Pass", "Rase-mottes", "Under the coffee table, round the lamp, over the sofa and the bookcase, past the piano and the big plant.",
    "Sous la table basse, autour du lampadaire, au-dessus du canapé et de la bibliothèque, devant le piano et la grande plante.",
    cps, "Fly low under the coffee table, then the grand tour", "Passe sous la table basse, puis le grand tour",
    [L("skylark", "Pilots call it a low pass. I call it: under the coffee table without touching the remote. Hold on to your helmet.", "Les pilotes appellent ça un rase-mottes. Moi j'appelle ça : passer sous la table basse sans toucher la télécommande. Tiens bien ton casque.")],
    [L("skylark", "Not a scratch on the remote! Brick, did you see? ...He saw. He's pretending he didn't.", "Pas une rayure sur la télécommande ! Brique, tu as vu ? ... Il a vu. Il fait semblant que non.")], radius=7, overhead=3))
# piano rhythm hop: the scale up and back down, by jumping on the keys (any toy)
keys = ["living_room.piano_key_%d" % k for k in [1, 2, 3, 4, 5, 6, 7, 8, 7, 6, 5, 4, 3, 2, 1]]
pmed = {"gold": 10, "silver": 15, "bronze": 25, "unit": "seconds"}
write({"id": "ix_ch_liv_scale", "chapter": 4, "room": "living_room", "auto": "chapter", "after": "c4_tune", "challenge": True,
       "medals": pmed, "title": "Scale Hop", "title_fr": "La gamme sautée",
       "desc": "Clash's warm-up: up the scale and back down again, by jumping from key to key. No wrong notes.",
       "desc_fr": "L'échauffement de Clash : monter la gamme et la redescendre, en sautant de touche en touche. Sans fausse note.",
       "start": "living_room.piano",
       "objectives": [{"type": "possess", "kind": "monkey", "text": RIDE["monkey"][0], "text_fr": RIDE["monkey"][1],
                       "on_done": [{"do": "dialogue", "id": "ix_ch_liv_scale_intro", "scene": True}]},
                      {"type": "sequence", "targets": keys, "text": "Hop the scale: do to do, and back down", "text_fr": "Saute la gamme : do jusqu'au do, et redescends",
                       "on_done": [{"do": "dialogue", "id": "ix_ch_liv_scale_done", "scene": True}]}],
       "dialogue": {"ix_ch_liv_scale_intro": {"mode": "scene", "lines": [L("clash", "Do re mi fa sol la si do! Then back down. If you miss a note it starts again. That's how my teacher did it. My teacher was a metronome.", "Do ré mi fa sol la si do ! Puis on redescend. Une fausse note et on recommence. C'est comme ça que faisait mon professeur. Mon professeur était un métronome.")]},
                    "ix_ch_liv_scale_done": {"mode": "scene", "lines": [L("clash", "Perfect scale! And not one cymbal. I'm growing as an artist.", "Gamme parfaite ! Et pas une seule cymbale. Je progresse en tant qu'artiste.")]}}})
table.append(("ix_ch_liv_scale", pmed))

# --- hallway ---------------------------------------------------------------------------------------------
# start on the floor in front of the shoe rack (hallway.shoe_rack is on top of it, inside its collider)
cps = course("hallway", "hclimb", [(0, 0.5, 14)]) + ["hallway.shoe_rack", "hallway.radiator_top", "hallway.hall_cabinet_top", "hallway.storage_box"]
table.append(challenge("ix_ch_hall_climb", 2, "hallway", "c2_hall", "monkey", RIDE["monkey"],
    "The Cabinet Ascent", "L'ascension du buffet", "Shoe rack, radiator, the top of the hall cabinet and the STORAGE box. Lumen's shelf, climbed for fun.",
    "Le range-chaussures, le radiateur, le haut du buffet de l'entrée et la boîte RANGEMENT. L'étagère de Lumen, escaladée pour le plaisir.",
    cps, "Climb: shoe rack, radiator, cabinet top, the STORAGE box", "Grimpe : range-chaussures, radiateur, haut du buffet, la boîte RANGEMENT",
    [L("clash", "The big climb. I came down this cabinet the night Lumen dimmed me. Going up it on purpose feels better.", "La grande escalade. Je suis descendu de ce buffet la nuit où Lumen m'a éteint. Le monter exprès, ça fait du bien.")],
    [L("clash", "Top of the world! Well, top of the hallway. Same thing, from down there.", "Le toit du monde ! Enfin, le haut du couloir. C'est pareil, vu d'en bas.")], radius=7, overhead=8))
cps = ["hallway.from_bedroom", "hallway.runner_rug", "hallway.from_kitchen", "hallway.coat_stand", "hallway.from_bathroom", "hallway.from_living", "hallway.runner_rug"]
table.append(challenge("ix_ch_hall_joust", 7, "hallway", "", "knight", RIDE["knight"],
    "The Hallway Joust", "La joute du couloir", "Sir Wobblesworth's tilting run: door to door down the hall, round the coat stand, and a final charge down the rug.",
    "La course de joute de Sire Bancal : de porte en porte dans le couloir, autour du portemanteau, et une dernière charge sur le tapis.",
    cps, "Charge door to door, round the coat stand, then down the rug", "Charge de porte en porte, autour du portemanteau, puis sur le tapis",
    [L("wobble", "A knight's last practice before the great battle! Every door is an opponent. Every opponent is a door. Charge!", "Dernier entraînement d'un chevalier avant la grande bataille ! Chaque porte est un adversaire. Chaque adversaire est une porte. Chargez !")],
    [L("wobble", "Huzzah! Not one wobble. ...Several wobbles. Glorious ones.", "Hourra ! Pas un seul vacillement. ... Plusieurs vacillements. Glorieux.")], radius=8, overhead=4))

# --- chapter 7's flight up the hall (used by assets/story/chapters/ch7.json, built by build_ch67.py):
# a rising spiral from the radiator to the top of the hall cabinet (hallway-local; the cabinet top is at
# (-47, 70, -24.5)). The old StoryMarkers climb_1..4 sat outside the apartment's hallway.
# where ch.7 sets Lumen down on the cabinet top for the winding (its key faces the player at cabinet_top)
markers.setdefault("hallway", {})["ixc_lumen_wind"] = [-59.0, 83.0, -24.5, -90.0]   # on the STORAGE box, key facing Pip
# ch.7's fights on the cabinet top: stand in front of the STORAGE box facing out over the hall (the plain
# cabinet_top marker faced the box from a step away: the camera saw only cardboard)
markers["hallway"]["ixc_cab_watch"] = [-44.0, 70.0, -24.5, 90.0]
# the epilogue: Lumen home again, on the floor by the head of Noa's bed, beside the moon socket
# (bedroom.night_light, on the wall at (-60, 9, 54.8)), facing into the room
# ch.6 Skylark's scouting flight: round the living room's high points to the top of the bookcase (living-local)
course("living_room", "c6scout", [(20, 34, 40), (60, 44, -50), (-40, 48, -60), (-80, 44, 30), (-60, 70, 70)])
# ch.6 evening: Skylark's slalom through the party balloons on the ceiling (living-local, near the 92 ceiling)
course("living_room", "c6balloons", [(30, 76, 20), (-10, 80, -30), (-60, 76, 0), (-30, 80, 50), (40, 78, 60), (0, 74, 10)])
# ch.6 siege: where Pip stands (and respawns) to defend the cake table, on the floor in front of it, facing the TV side
markers.setdefault("living_room", {})["ixc_siege"] = [26.0, 0.0, 12.0, -90.0]
markers.setdefault("bedroom", {})["ixc_lantern_home"] = [-53.0, 19.5, 30.0, 143.0]   # on Noa's bed, by the pillow
markers["bedroom"]["ixc_pip_desk"] = [30.0, 28.6, -33.0, 180.0]   # Pip on the front of Noa's desk, facing the room
course("hallway", "c7climb", [(-22, 32, -12), (8, 44, 4), (-20, 56, 12), (-40, 64, -4)])

# --- milestone Q: four more courses (Seven's hover, Brick's rally, Coco's sofa walk, Gobble's stomp) ----------
cps = course("hallway", "hover", [(40, 0.5, -4), (36, 26, 26), (0, 30, 0), (-8, 24, -29.5), (-46, 70, -24.5)])
table.append(challenge("ix_ch_hall_hover", 2, "hallway", "c2_seven", "robot", RIDE["robot"],
    "Hover Practice", "Entraînement au vol stationnaire", "Seven's jets work again. He would like to test them on the highest things in the hall, in order.",
    "Les réacteurs de Sept remarchent. Il aimerait les tester sur les choses les plus hautes du couloir, dans l'ordre.",
    cps, "Hover: the phone table, over the rug, the radiator, the top of the cabinet", "Vol stationnaire : la table du téléphone, au-dessus du tapis, le radiateur, le haut du buffet",
    [L("seven", "Jet test. Five points, rising. If I land on the cabinet I will have been higher than the cat. A first.", "Test des réacteurs. Cinq points, en montant. Si j'atterris sur le buffet, j'aurai été plus haut que le chat. Une première.")],
    [L("seven", "Higher than the cat. I have noted the date. I would like it noted by others too.", "Plus haut que le chat. J'ai noté la date. J'aimerais que d'autres la notent aussi.")], radius=9, overhead=8))
cps = course("living_room", "rally", [(50, 0.5, 50), (60, 0.5, 0), (30, 0.5, -40), (-40, 0.5, -40), (-70, 0.5, 10), (0, 0.5, 40), (50, 0.5, 50)])
table.append(challenge("ix_ch_liv_rally", 4, "living_room", "c4_brick", "tank", RIDE["tank"],
    "Brick's Rally", "Le rallye de Brique", "Brick has decided tanks can race. Round the rug, past the piano, along the hearth. He has not decided how to turn.",
    "Brique a décidé que les chars pouvaient faire la course. Autour du tapis, devant le piano, le long de la cheminée. Il n'a pas encore décidé comment tourner.",
    cps, "Round the living room: rug, piano, hearth, and back", "Le tour du salon : le tapis, le piano, la cheminée, et retour",
    [L("brick", "A rally. In a tank. Nobody's ever done it because nobody's ever been brave enough. Or silly enough. Engines on.", "Un rallye. En char. Personne ne l'a jamais fait parce que personne n'a jamais été assez courageux. Ou assez bête. Moteurs.")],
    [L("brick", "Hmph. Corners are overrated. ...Again. I'll take the inside line this time.", "Hmph. Les virages, c'est surfait. ... Encore. Cette fois, je prends la corde.")], radius=11, overhead=6))
cps = course("living_room", "sofawalk", [(50, 0.5, 50), (-50, 16, -8), (-30, 16, -8), (0, 16.3, -8), (30, 0.5, 20)])
table.append(challenge("ix_ch_liv_sofa_walk", 4, "living_room", "c4_tv", "doll", RIDE["doll"],
    "The Cushion Runway", "Le podium des coussins", "Coco's new runway: along the sofa cushions, a leap to the coffee table, and a bow on the rug.",
    "Le nouveau podium de Coco : le long des coussins du canapé, un saut jusqu'à la table basse, et une révérence sur le tapis.",
    cps, "Along the sofa, leap to the coffee table, bow on the rug", "Le long du canapé, saut jusqu'à la table basse, révérence sur le tapis",
    [L("coco", "Cushions are the hardest runway, darling. They sink. You keep walking as if they didn't.", "Les coussins, c'est le podium le plus dur, mon chou. Ils s'enfoncent. Tu marches comme si de rien n'était.")],
    [L("coco", "And the bow! Perfect. Nobody saw the wobble on the second cushion. I saw it. Nobody else.", "Et la révérence ! Parfait. Personne n'a vu le vacillement sur le deuxième coussin. Moi, je l'ai vu. Personne d'autre.")], radius=8, overhead=6))
# Gobble's stomp: three practice dummies on the kitchen floor (dino dummies: the same rig as Gobble, one
# toy kind in memory instead of two)
st = course("kitchen", "stomp", [(30, 0, -10), (-30, 0, 10), (10, 0, -30), (20, 0.5, 40)])
smed = {"gold": 22, "silver": 30, "bronze": 44, "unit": "seconds"}
objs = [{"type": "possess", "kind": "dino", "text": RIDE["dino"][0], "text_fr": RIDE["dino"][1],
         "on_done": [{"do": "dialogue", "id": "ix_ch_kit_stomp_intro", "scene": True}]}]
for i, mk in enumerate(st[:3]):
    objs.append({"type": "defeat", "tag": "ixc_stomp_%d" % (i + 1),
                 "on_start": [{"do": "spawn_enemy", "kind": "dino", "marker": mk, "tag": "ixc_stomp_%d" % (i + 1), "name": "Practice dummy", "health": 0.35}],
                 "text": ["Dummy one: by the fridge", "Dummy two: by the bin", "Dummy three: under the window"][i],
                 "text_fr": ["Mannequin un : près du frigo", "Mannequin deux : près de la poubelle", "Mannequin trois : sous la fenêtre"][i]})
objs[-1]["on_done"] = [{"do": "dialogue", "id": "ix_ch_kit_stomp_done", "scene": True}]
write({"id": "ix_ch_kit_stomp", "chapter": 2, "room": "kitchen", "auto": "chapter", "after": "c2_hall", "challenge": True,
       "medals": smed, "title": "Gobble's Stomp", "title_fr": "Le piétinement de Gobble",
       "desc": "Gobble wants to know if he's scary. Three practice dummies on the kitchen floor. Roar first, stomp second.",
       "desc_fr": "Gobble veut savoir s'il fait peur. Trois mannequins d'entraînement sur le carrelage. D'abord rugir, ensuite piétiner.",
       "start": st[3], "objectives": objs,
       "dialogue": {"ix_ch_kit_stomp_intro": {"mode": "scene", "lines": [L("gobble", "Okay. I'm scary. I'm very scary. They're only dummies, so if I'm not scary they won't tell anyone.", "Bon. Je fais peur. Je fais très peur. Ce ne sont que des mannequins, alors si je ne fais pas peur, ils ne le diront à personne.")]},
                    "ix_ch_kit_stomp_done": {"mode": "scene", "lines": [L("gobble", "I stomped them! All three! ...I said sorry to each one afterwards. Is that allowed?", "Je les ai piétinés ! Tous les trois ! ... Je me suis excusé auprès de chacun après. C'est permis ?")]}}})
table.append(("ix_ch_kit_stomp", smed))

# --- courses.gd ------------------------------------------------------------------------------------------
lines = ["extends RefCounted", "## Toy challenge checkpoints, room-local [x, y, z] (generated by tools/story/make_challenges.py: edit there).",
         "## Registered into the apartment's room markers by Interact._course_markers.", "", "const MARKERS := {"]
for room in sorted(markers):
    lines.append('\t"%s": {' % room)
    for k, v in markers[room].items():
        lines.append('\t\t"%s": [%s],' % (k, ", ".join("%g" % x for x in v)))
    lines.append("\t},")
lines.append("}")
with open(os.path.join(ROOT, "src", "interact", "courses.gd"), "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lines) + "\n")
for cid, med in table:
    print("%-22s gold %3s  silver %3s  bronze %3s" % (cid, med["gold"], med["silver"], med["bronze"]))
print(len(table), "challenges")

# --- free play (after THE END): every challenge brings its own toy, so it can be retried with no chapter cast.
# The toy has "after": "c7_key", so it only appears once the story is over (in the story, the chapter's own
# friend is the one you ride).
FRIEND = {"teddy": "Bramble", "racer": "Dash", "monkey": "Clash", "robot": "Seven", "dino": "Gobble", "doll": "Coco",
          "pirate": "Corkbeard", "plane": "Skylark", "tank": "Brick", "ninja": "Hush", "knight": "Sir Wobblesworth"}
for cid, _med in table:
    p = os.path.join(SIDE, cid + ".json")
    with open(p, encoding="utf-8") as f:
        q = json.load(f)
    kinds = [o["kind"] for o in q["objectives"] if o.get("type") == "possess" and o.get("kind")]
    if not kinds or not q.get("start"):
        continue
    # a challenge only starts at its start: riding the same kind of toy for the story elsewhere must not
    # advance it (and start its race in the director's single race slot)
    if q["objectives"][0].get("type") == "possess":
        q["objectives"].insert(0, {"type": "goto", "marker": q["start"], "radius": 10,
                                   "text": "Go to the start", "text_fr": "Va au départ"})
    q["toys"] = [t for t in q.get("toys", []) if not str(t.get("id", "")).startswith("ix_free_")] + [
        {"id": "ix_free_" + cid[6:], "type": kinds[0], "name": FRIEND.get(kinds[0], kinds[0]), "marker": q["start"],
         "offset": [6, 0, 0], "after": "c7_key"}]
    write(q)
print("free-play toys added")
