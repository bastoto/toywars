"""Interact lane, milestone Q: six more side quests in chapters 1-4 (where this lane's were thinnest).
Writes assets/story/side/ix_*.json and adds their reward stickers to assets/story/collectibles.json.
Run: python tools/story/make_side_q.py

Shared ids: no quest opens an object the main story or another quest opens with a verb; state objectives
reset what they check when they start.
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(__file__))
from dlg_util import keep_splits, split_long

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
SIDE = os.path.join(ROOT, "assets", "story", "side")
COLL = os.path.join(ROOT, "assets", "story", "collectibles.json")


def L(who, en, fr):
    return {"who": who, "en": en, "fr": fr}


def T(en, fr):
    return {"text": en, "text_fr": fr}


def say(i, scene=True):
    return {"do": "dialogue", "id": i, "scene": scene}


REWARDS = []


def quest(qid, chapter, room, after, title, title_fr, desc, desc_fr, objectives, dialogue, reward, **extra):
    q = {"id": qid, "chapter": chapter, "room": room, "auto": "chapter"}
    if after:
        q["after"] = after
    q.update({"title": title, "title_fr": title_fr, "desc": desc, "desc_fr": desc_fr})
    q.update(extra)
    q["objectives"] = objectives
    REWARDS.append(reward)
    q["on_done"] = q.get("on_done", []) + [{"do": "give_item", "item": "sticker:" + reward}]
    q["dialogue"] = dialogue
    p = os.path.join(SIDE, qid + ".json")
    if os.path.exists(p):
        with open(p, encoding="utf-8") as f:
            keep_splits(q["dialogue"], json.load(f).get("dialogue", {}))
    split_long(q["dialogue"])
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(q, f, ensure_ascii=False, indent="\t")
        f.write("\n")
    return q


def _write(q):
    with open(os.path.join(SIDE, q["id"] + ".json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(q, f, ensure_ascii=False, indent="\t")
        f.write("\n")


def chain(q, cuts):
    """As make_side_o.chain: a quest's own toys only exist while the part that needs them runs. q keeps its
    id (offered as before); the next parts (id_2...) are started by the previous one ("auto": "manual")."""
    objs = q["objectives"]
    bounds = [0] + list(cuts) + [len(objs)]
    toys = {t["id"]: t for t in q.get("toys", [])}
    parts = []
    for k in range(len(bounds) - 1):
        part = {kk: v for kk, v in q.items() if kk not in ("objectives", "toys", "on_done", "on_start", "after", "auto", "dialogue")}
        part["id"] = q["id"] if k == 0 else "%s_%d" % (q["id"], k + 1)
        part["auto"] = "chapter" if k == 0 else "manual"
        if k == 0:
            for kk in ("after", "on_start"):
                if kk in q:
                    part[kk] = q[kk]
        part["objectives"] = objs[bounds[k]:bounds[k + 1]]
        need = [toys[o["toy"]] for o in part["objectives"] if o.get("toy") in toys]
        if need:
            part["toys"] = need
        parts.append(part)
    for k, part in enumerate(parts):
        part["on_done"] = [{"do": "start_quest", "id": parts[k + 1]["id"]}] if k + 1 < len(parts) else q.get("on_done", [])
        part["dialogue"] = q["dialogue"]
        _write(part)


# ---------------------------------------------------------------- ch.1: three books nobody pulls any more
quest("ix_bedtime_books", 1, "bedroom", "c1_camp", "Three Old Books", "Trois vieux livres",
      "Bramble says every book on Noa's bottom shelves was read to her once. Three of them were read a hundred times.",
      "Bramble dit que chaque livre des étagères du bas a été lu à Noa au moins une fois. Trois d'entre eux, cent fois.",
      [dict(type="goto", toy="bramble", radius=10, **T("Bramble wants to show you Noa's shelf", "Bramble veut te montrer l'étagère de Noa"),
            on_done=[say("ix_bb_start")]),
       dict(type="interact", target="bedroom.book_7", verb="pull", **T("The one with the torn spine", "Celui au dos déchiré"),
            on_done=[say("ix_bb_one", False)]),
       dict(type="interact", target="bedroom.book_9", verb="pull", **T("The one that smells of jam", "Celui qui sent la confiture"),
            on_done=[say("ix_bb_two", False)]),
       dict(type="interact", target="bedroom.book_10", verb="pull", **T("The one with her name in it, twice", "Celui avec son nom dedans, deux fois"),
            on_done=[say("ix_bb_three")])],
      {"ix_bb_start": {"mode": "scene", "lines": [
          L("bramble", "Mmm. Every night, Pip. I sat on the pillow and listened. Three of these I know by heart. I can't read. I just know them.", "Mmm. Tous les soirs, Pip. J'étais assis sur l'oreiller et j'écoutais. Trois de ces livres, je les connais par cœur. Je ne sais pas lire. Je les connais, c'est tout.")]},
       "ix_bb_one": {"mode": "radio", "lines": [
           L("bramble", "'The Hedgehog Who Hated Hats.' Sam does all the voices. The hedgehog sounds like a man with a cold. Noa laughs at the same page every time. Page nine.", "« Le hérisson qui détestait les chapeaux. » Sam fait toutes les voix. Le hérisson a la voix d'un monsieur enrhumé. Noa rit à la même page chaque fois. Page neuf.")]},
       "ix_bb_two": {"mode": "radio", "lines": [
           L("bramble", "'Twelve Tiny Trains.' Inès reads that one fast, because Noa counts the trains and gets cross if one is skipped. She was three. She is still cross about train seven.", "« Douze petits trains. » Inès le lit vite, parce que Noa compte les trains et se fâche si on en saute un. Elle avait trois ans. Elle est encore fâchée pour le train numéro sept.")]},
       "ix_bb_three": {"mode": "scene", "lines": [
           L("pip", "This one has 'NOA' on the first page, in crayon. And again on the last page, smaller, in pencil. Neater.", "Celui-ci a « NOA » sur la première page, au crayon de couleur. Et encore sur la dernière, plus petit, au crayon gris. Plus soigné."),
           L("bramble", "She wrote the first one at four, the second at seven. Mmm. Same book, same girl, three years apart. That's what books are for, I think. Measuring.", "Elle a écrit le premier à quatre ans, le deuxième à sept. Mmm. Même livre, même fille, trois ans plus tard. C'est à ça que servent les livres, je crois. À mesurer."),
           L("pip", "Sir. ...What do toys measure with?", "Chef. ... Et les jouets, ils mesurent avec quoi ?"),
           L("bramble", "With her. How tall she's grown since the last time she hugged you. Mmm.", "Avec elle. De combien elle a grandi depuis la dernière fois qu'elle t'a serré. Mmm.")]}},
      "k_ix_books", on_start=[{"do": "set_state", "id": i, "patch": {"pulled": False, "open": False}} for i in ("bedroom.book_7", "bedroom.book_9", "bedroom.book_10")])

# ---------------------------------------------------------------- ch.2: the paperback staircase (Seven)
chain(quest("ix_paperback_stairs", 2, "hallway", "c2_seven", "The Paperback Staircase", "L'escalier de poche",
      "The spiral stairs up the hall cabinet are made of detective novels glued together. Seven wants to read the titles. All of them.",
      "L'escalier en colimaçon du buffet est fait de romans policiers collés ensemble. Sept veut lire les titres. Tous.",
      [dict(type="goto", marker="hallway.stairs_base", radius=12, **T("The spiral stairs: Seven wants to read them", "L'escalier en colimaçon : Sept veut le lire")),
       dict(type="possess", kind="robot", toy="ix_stairs_seven", **T("Seven is waiting at the foot of the stairs. Ride him", "Sept attend au pied de l'escalier. Prends son contrôle")),
       dict(type="goto", kind="robot", marker="hallway.stairs_base", radius=10, **T("The bottom step", "La première marche"),
            on_done=[say("ix_ps_start", False)]),
       dict(type="goto", kind="robot", marker="hallway.stairs_top", radius=10, **T("Hover up, step by step, reading", "Monte en vol stationnaire, marche par marche, en lisant"),
            on_done=[say("ix_ps_top")]),
       dict(type="unpossess", **T("Hop off Seven", "Descends de Sept"))],
      {"ix_ps_start": {"mode": "radio", "lines": [
          L("seven", "Step one: 'Murder at the Lighthouse'. Step two: 'Murder on the Night Ferry'. Step three: 'Murder, Probably'. I see a pattern.", "Marche un : « Meurtre au phare ». Marche deux : « Meurtre sur le ferry de nuit ». Marche trois : « Meurtre, sans doute ». Je vois un motif.")]},
       "ix_ps_top": {"mode": "scene", "lines": [
           L("seven", "Forty-one steps. Forty-one detective novels. Every one has a pencil tick on the last page and a date. The last date is three years ago.", "Quarante et une marches. Quarante et un romans policiers. Chacun a une petite coche au crayon sur la dernière page, et une date. La dernière date, c'est il y a trois ans."),
           L("pip", "Grandpa's?", "Ceux de Papi ?"),
           L("seven", "He read them, then he glued them into stairs so Noa could reach the top shelf. He turned his favourite things into a way up. I would like to do that one day. I do not know how yet.", "Il les a lus, puis il les a collés en escalier pour que Noa puisse atteindre l'étagère du haut. Il a transformé ce qu'il aimait en un moyen de monter. J'aimerais faire ça un jour. Je ne sais pas encore comment."),
           L("pip", "You counted the steps for me. That's a start.", "Tu as compté les marches pour moi. C'est un début.")]}},
      "k_ix_stairs",
      # Seven comes to the hall for this (the chapter's own Seven stays in the kitchen)
      toys=[{"id": "ix_stairs_seven", "type": "robot", "name": "Seven", "marker": "hallway.stairs_base", "offset": [6, 0, 6]}]), [1])  # Seven comes down to the stairs only once you are there

# ---------------------------------------------------------------- ch.3: Gobble and the water
quest("ix_gobble_water", 3, "bathroom", "c3_tide", "Gobble and the Bath", "Gobble et le bain",
      "Gobble is a dinosaur. Dinosaurs, he has heard, lived near swamps. Gobble has never been near anything wetter than a dribble.",
      "Gobble est un dinosaure. Les dinosaures, il paraît, vivaient près des marais. Gobble n'a jamais rien approché de plus mouillé qu'une goutte de bave.",
      [dict(type="goto", toy="gobble", radius=10, **T("Gobble is staring at the bath", "Gobble fixe la baignoire"), on_done=[say("ix_gw_start")]),
       dict(type="possess", kind="dino", toy="gobble", **T("Ride Gobble", "Prends le contrôle de Gobble")),
       dict(type="goto", kind="dino", marker="bathroom.tub_rim", radius=10, **T("Up to the rim of the bath", "Monte sur le bord de la baignoire"),
            on_done=[say("ix_gw_rim", False)]),
       dict(type="goto", kind="dino", marker="bathroom.bath_water", radius=12, **T("One foot in. Just one", "Un pied dedans. Un seul"),
            on_done=[say("ix_gw_in")]),
       dict(type="unpossess", **T("Let him paddle", "Laisse-le barboter"))],
      {"ix_gw_start": {"mode": "scene", "lines": [
          L("gobble", "Pip. Swamps. Dinosaurs lived in swamps. It's on the box I came in. I've never been in one. What if I'm the only dinosaur who doesn't like swamps?", "Pip. Les marais. Les dinosaures vivaient dans les marais. C'est écrit sur ma boîte. Je n'y suis jamais allé. Et si j'étais le seul dinosaure qui n'aime pas les marais ?"),
          L("corkbeard", "Arr. Only one way to find out, lad. Over the side.", "Arr. Il n'y a qu'un moyen de savoir, mon gars. Par-dessus bord.")]},
       "ix_gw_rim": {"mode": "radio", "lines": [
           L("gobble", "It's very big from up here. And very wet. It's wet all the way down.", "C'est très grand, vu d'ici. Et très mouillé. C'est mouillé jusqu'en bas.")]},
       "ix_gw_in": {"mode": "scene", "lines": [
           L("gobble", "...Oh. Oh! It's warm! Nobody told me swamps were warm!", "... Oh. Oh ! C'est chaud ! Personne ne m'avait dit que les marais étaient chauds !"),
           L("corkbeard", "That's a bath, lad, not a swamp. But a dinosaur who likes a bath is still a dinosaur. Arr.", "C'est un bain, mon gars, pas un marais. Mais un dinosaure qui aime le bain reste un dinosaure. Arr."),
           L("gobble", "I'm going to tell everyone. I'm a bath dinosaur. The first one. Probably the best one.", "Je vais le dire à tout le monde. Je suis un dinosaure de bain. Le premier. Sûrement le meilleur.")]}},
      "k_ix_bath_dino")

# ---------------------------------------------------------------- ch.3: Coco at the mirror
quest("ix_coco_mirror", 3, "bathroom", "c3_tide", "Mirror, Mirror", "Miroir, miroir",
      "Coco hasn't looked in a mirror since the Great Glitter Incident. She says she's not ready. She says it very loudly.",
      "Coco ne s'est pas regardée dans un miroir depuis le Grand Incident des Paillettes. Elle dit qu'elle n'est pas prête. Elle le dit très fort.",
      [dict(type="goto", toy="coco", radius=10, **T("Coco is pretending not to look at the mirror", "Coco fait semblant de ne pas regarder le miroir"), on_done=[say("ix_cm_start")]),
       dict(type="state", target="bathroom.light_switch", key="on", op="==", value=True, **T("A mirror needs light: switch it on", "Un miroir a besoin de lumière : allume"),
            on_start=[{"do": "set_state", "id": "bathroom.light_switch", "patch": {"on": False}}]),
       dict(type="possess", kind="doll", toy="coco", **T("Ride Coco", "Prends le contrôle de Coco")),
       dict(type="goto", kind="doll", marker="bathroom.vanity_top", radius=10, **T("Up to the mirror", "Jusqu'au miroir"), on_done=[say("ix_cm_mirror")]),
       dict(type="unpossess", **T("Give her a minute", "Laisse-lui une minute"))],
      {"ix_cm_start": {"mode": "scene", "lines": [
          L("coco", "Darling, I know what I look like. I looked like it before the glitter and I look like it after. Mostly after. There's still some in my left ear.", "Mon chou, je sais à quoi je ressemble. J'y ressemblais avant les paillettes et j'y ressemble après. Surtout après. Il en reste dans mon oreille gauche."),
          L("pip", "Then it's just a look. In and out. I'll be right there.", "Alors c'est juste un coup d'œil. Aller-retour. Je serai juste là.")]},
       "ix_cm_mirror": {"mode": "scene", "lines": [
           L("coco", "...Oh. The paint's chipped on my nose. My dress has a crayon line. Théo, I think, or a very small burglar.", "... Oh. La peinture de mon nez est écaillée. Ma robe a un trait de crayon. Théo, je pense, ou un très petit cambrioleur."),
           L("coco", "And I look like a toy someone plays with every day. ...You know, darling, that is the best look there is.", "Et j'ai l'air d'un jouet avec qui on joue tous les jours. ... Tu sais, mon chou, c'est le plus beau look qui soit."),
           L("coco", "Don't tell anyone I said something sincere. I have a reputation.", "Ne dis à personne que j'ai dit quelque chose de sincère. J'ai une réputation.")]}},
      "k_ix_mirror")

# ---------------------------------------------------------------- ch.4: vacuum day (Brick, the hazard engine)
vac = {"living_room.ixq_vac_1": [-34, 0, -30], "living_room.ixq_vac_2": [34, 0, -30], "living_room.ixq_vac_3": [34, 0, 24],
       "living_room.ixq_vac_4": [-34, 0, 24], "living_room.ixq_vhide_sofa": [-50, 0, -10], "living_room.ixq_vhide_chair": [50, 0, 10],
       "living_room.ixq_vhide_piano": [54, 0, -58], "living_room.ixq_antenna": [-46, 0.5, -4]}
VHIDES = ["living_room.ixq_vhide_sofa", "living_room.ixq_vhide_chair", "living_room.ixq_vhide_piano"]
quest("ix_vacuum_day", 4, "living_room", "c4_brick", "Vacuum Day", "Jour d'aspirateur",
      "Sam is vacuuming the living room. Brick lost his antenna under the sofa years ago. The vacuum is heading straight for it.",
      "Sam passe l'aspirateur dans le salon. Brique a perdu son antenne sous le canapé il y a des années. L'aspirateur fonce droit dessus.",
      [dict(type="goto", toy="brick", radius=10, **T("Brick is shouting at the vacuum", "Brique crie sur l'aspirateur"), on_done=[say("ix_vd_start")]),
       dict(type="evade", hazard="ixq_vac", marker="living_room.ixq_antenna", radius=8, hides=VHIDES, hide_radius=9, checkpoint="living_room.door", **T(
            "Under the sofa before the vacuum gets there: freeze by the sofa, the armchair or the piano when it swings round",
            "Sous le canapé avant l'aspirateur : fige-toi près du canapé, du fauteuil ou du piano quand il fait demi-tour"),
            on_start=[{"do": "hazard", "id": "ixq_vac", "look": "vacuum", "path": ["living_room.ixq_vac_1", "living_room.ixq_vac_2", "living_room.ixq_vac_3", "living_room.ixq_vac_4"],
                       "speed": 11, "radius": 12, "pause": 2.0}],
            on_done=[say("ix_vd_found", False)]),
       dict(type="evade", hazard="ixq_vac", marker="living_room.door", radius=10, hides=VHIDES, hide_radius=9, checkpoint="living_room.ixq_antenna", **T(
            "Back to Brick with the antenna", "Retour vers Brique avec l'antenne"),
            on_done=[{"do": "hazard_stop", "id": "ixq_vac"}]),
       dict(type="goto", toy="brick", radius=10, **T("Give Brick his antenna", "Rends son antenne à Brique"), on_done=[say("ix_vd_done")])],
      {"ix_vd_start": {"mode": "scene", "lines": [
          L("brick", "That machine ate my antenna. I heard it go up the tube. I've hated it ever since. It's coming for the sofa, Private. My antenna's still under there. Half of it.", "Cette machine a mangé mon antenne. Je l'ai entendue monter dans le tuyau. Je la déteste depuis. Elle arrive vers le canapé, soldat. Mon antenne est encore là-dessous. La moitié."),
          L("pip", "Then I go under first. Hold my helmet.", "Alors j'y vais en premier. Tiens mon casque.")]},
       "ix_vd_found": {"mode": "radio", "lines": [
           L("pip", "Got it! Bent, dusty, a hair clip stuck to it. The vacuum's turning... freeze, freeze, freeze.", "Je l'ai ! Tordue, poussiéreuse, une barrette collée dessus. L'aspirateur fait demi-tour... on se fige, on se fige.")]},
       "ix_vd_done": {"mode": "scene", "lines": [
           L("brick", "My antenna. ...Bent. Doesn't matter. It points up. A tank with an antenna that points up is a tank that's still listening.", "Mon antenne. ... Tordue. Ça ne fait rien. Elle pointe vers le haut. Un char avec une antenne qui pointe vers le haut, c'est un char qui écoute encore."),
           L("brick", "Listening for what, you ask? Her. Coming back to play. Two years I've been listening. Today I heard the vacuum and I thought it was her. Hmph.", "Écoute quoi, tu demandes ? Elle. Qu'elle revienne jouer. Deux ans que j'écoute. Aujourd'hui, j'ai entendu l'aspirateur et j'ai cru que c'était elle. Hmph."),
           L("pip", "She'll come, Brick. We'll make sure.", "Elle viendra, Brique. On s'en occupera.")]}},
      "k_ix_antenna", markers=vac)

# ---------------------------------------------------------------- ch.4: Skylark and the ceiling lamp's shadow
quest("ix_shadow_puppets", 4, "living_room", "c4_skylark", "Shadow Puppets", "Ombres chinoises",
      "Noa makes shadow animals on the wall with the big lamp. Skylark wants to make one too: a real plane's shadow, as big as a real plane.",
      "Noa fait des ombres d'animaux sur le mur avec la grande lampe. Alouette veut en faire une aussi : l'ombre d'un vrai avion, aussi grande qu'un vrai avion.",
      [dict(type="goto", toy="skylark", radius=10, **T("Skylark has an idea about the lamp", "Alouette a une idée avec la lampe"), on_done=[say("ix_sh_start")]),
       dict(type="state", target="living_room.curtains", key="open", op="==", value=False, marker="living_room.window_sill", **T(
            "Close the curtains: shadows need a dark room", "Ferme les rideaux : les ombres ont besoin d'une pièce sombre"),
            on_start=[{"do": "set_state", "id": "living_room.curtains", "patch": {"open": True}}]),
       dict(type="state", target="living_room.lamp", key="on", op="==", value=True, **T("Switch the big lamp on", "Allume la grande lampe"),
            on_start=[{"do": "set_state", "id": "living_room.lamp", "patch": {"on": False}}]),
       dict(type="possess", kind="plane", toy="skylark", **T("Ride Skylark", "Prends le contrôle d'Alouette")),
       dict(type="goto", kind="plane", marker="living_room.ixq_lampshade", radius=9, **T("Fly between the lamp and the wall", "Vole entre la lampe et le mur"),
            on_done=[say("ix_sh_done")]),
       dict(type="unpossess", **T("Land", "Atterris"))],
      {"ix_sh_start": {"mode": "scene", "lines": [
          L("skylark", "Every night Noa makes a rabbit, a dog and a very bad swan on that wall. I want to be a shadow. A big one. As big as a real plane.", "Tous les soirs, Noa fait un lapin, un chien et un très mauvais cygne sur ce mur. Je veux être une ombre. Une grande. Aussi grande qu'un vrai avion.")]},
       "ix_sh_done": {"mode": "scene", "lines": [
           L("pip", "Look at the wall. Wingspan from the bookcase to the door.", "Regarde le mur. Les ailes vont de la bibliothèque à la porte."),
           L("skylark", "That's me. That's ME! I'm a jumbo jet! I'm an airliner! I'm... I'm exactly the size I always felt.", "C'est moi. C'est MOI ! Je suis un gros porteur ! Je suis un avion de ligne ! Je suis... exactement de la taille que je me suis toujours sentie."),
           L("clash", "Keep still, I'm doing a monkey next to you. ...There. A monkey riding an airliner. Noa would love this.", "Bouge pas, je fais un singe à côté de toi. ... Voilà. Un singe qui pilote un avion de ligne. Noa adorerait.")]}},
      "k_ix_shadows", markers={"living_room.ixq_lampshade": [-38, 44, -70]})

# rewards
with open(COLL, encoding="utf-8") as f:
    coll = json.load(f)
have = {c["id"] for c in coll["sticker"]}
for r in REWARDS:
    if r not in have:
        coll["sticker"].append({"id": r, "room": "", "reward": True})
with open(COLL, "w", encoding="utf-8", newline="\n") as f:
    json.dump(coll, f, ensure_ascii=False, indent="\t")
    f.write("\n")
print("side quests written:", len(REWARDS))
