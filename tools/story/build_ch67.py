"""Chapters 6 and 7 (interact lane owns them since milestone F): writes assets/story/chapters/ch6.json,
ch7.json and assets/story/dialogue/ch6.json, ch7.json. Existing dialogue lines are kept (read back from the
files) and the new ones added here. Run: python tools/story/build_ch67.py
"""
import json, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
CH = os.path.join(ROOT, "assets", "story", "chapters")
DLG = os.path.join(ROOT, "assets", "story", "dialogue")


def L(who, en, fr):
    return {"who": who, "en": en, "fr": fr}


def T(en, fr):
    return {"text": en, "text_fr": fr}


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def save(p, d):
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, ensure_ascii=False, indent="\t")
        f.write("\n")


def say(i, scene=True):
    return {"do": "dialogue", "id": i, "scene": scene}


# ================================================================================================
# Chapter 6: The Party Plan (Saturday morning, living room)
# ================================================================================================
c6 = load(os.path.join(CH, "ch6.json"))
d6 = load(os.path.join(DLG, "ch6.json"))

c6["setup"] = [
    {"do": "unlock", "id": "hallway.door_living_room"},
    {"do": "set_state", "id": "hallway.door_living_room", "patch": {"open": True}},
    {"do": "contents", "id": "living_room.book_2", "item": "cocktail_lance"},
    # objects earlier chapters leave open or pressed: put them back so this chapter's verbs are offered
    {"do": "set_state", "id": "living_room.sofa_cushion_1", "patch": {"open": False}},
    {"do": "set_state", "id": "living_room.toy_chest", "patch": {"open": False}},
    {"do": "set_state", "id": "kitchen.fridge", "patch": {"open": False}},
    {"do": "set_state", "id": "kitchen.toaster", "patch": {"down": False}},
    {"do": "set_state", "id": "kitchen.cupboard_2", "patch": {"open": False}},
]
c6["hours"] = 2.0
c6["first_quest"] = "c6_party"

morning = {"id": "c6_party", "main": True, "title": "The Party Plan", "title_fr": "Le plan de la fête",
           "desc": "Noa's birthday party is tonight. Lumen's Dimmed army is coming for the cake table.",
           "desc_fr": "La fête d'anniversaire de Noa, c'est ce soir. L'armée assombrie de Lumen vient pour la table du gâteau.",
           "on_start": [{"do": "set_state", "id": "living_room.curtains", "patch": {"open": False}},
                        {"do": "set_state", "id": "living_room.lamp", "patch": {"on": False}},
                        {"do": "set_state", "id": "living_room.fireplace", "patch": {"on": False}}],
           "objectives": [
    {"type": "talk", "dialogue": "c6_arrive"},
    dict(type="state", target="living_room.curtains", key="open", op="==", value=True, **T(
        "Dad drew the curtains to hang the banner. Pull the cord: let the sun in",
        "Papa a tiré les rideaux pour accrocher la banderole. Tire le cordon : fais entrer le soleil"),
        on_done=[say("c6_sun", False)]),
    dict(type="goto", marker="living_room.toy_chest", radius=12, save=True, **T(
        "Wake Sir Wobblesworth by the toy chest", "Réveille Sire Bancal près du coffre à jouets"),
        on_done=[say("c6_knight"), {"do": "unlock_toy", "kind": "knight", "name": "Sir Wobblesworth"}]),
    dict(type="possess", kind="knight", toy="wobble", **T("Take over Sir Wobblesworth", "Prends le contrôle de Sire Bancal"),
        on_done=[say("c6_shield", False)]),
    dict(type="defeat", tag="c6_drill", **T(
        "Shield drill: a Dimmed plane on the bookcase. Guard up, walk in, calm it",
        "Exercice du bouclier : un avion assombri sur la bibliothèque. Garde haute, avance, calme-le"),
        on_start=[say("c6_drill"), {"do": "spawn_enemy", "kind": "plane", "marker": "living_room.bookcase", "tag": "c6_drill", "name": "Dimmed plane", "health": 0.6}],
        on_done=[say("c6_drill_done", False)]),
    dict(type="goto", toy="brick", radius=9, **T("Rally the friends: Brick, by the armchair", "Rassemble les amis : Brique, près du fauteuil"),
        on_done=[say("c6_brick")]),
    {"type": "talk", "dialogue": "c6_skylark"},
    {"type": "talk", "dialogue": "c6_gobble"},
    # Théo's treasure hunt: Noa's paper crown, taken apart by the baby and hidden in three places
    dict(type="interact", target="living_room.sofa_cushion_1", verb="pull", **T(
        "Noa's paper crown is in pieces. Théo was here. Look under the sofa cushion",
        "La couronne en papier de Noa est en morceaux. Théo est passé par là. Regarde sous le coussin du canapé"),
        on_start=[say("c6_crown")], on_done=[say("c6_crown_1", False)]),
    dict(type="possess", kind="teddy", toy="bramble", **T("The next piece is in Théo's toy box. Ride Bramble: the lid is heavy",
        "Le morceau suivant est dans le coffre de Théo. Prends le contrôle de Bramble : le couvercle est lourd")),
    dict(type="interact", target="living_room.toy_chest", verb="open", kind="teddy", marker="living_room.toy_chest", **T(
        "Lift the toy box lid", "Soulève le couvercle du coffre"), on_done=[say("c6_crown_2")]),
    dict(type="goto", marker="living_room.tv_front", radius=10, **T(
        "The last piece went where Théo always crawls: behind the TV", "Le dernier morceau est là où Théo rampe toujours : derrière la télé"),
        on_done=[say("c6_crown_3")]),
    # Skylark scouts from the high ground
    dict(type="possess", kind="plane", toy="skylark", **T("Skylark wants to scout from above. Take off", "Alouette veut faire du repérage d'en haut. Décolle"),
        on_done=[say("c6_scout", False)]),
    dict(type="race", kind="plane", time=60, bonus=4, radius=9, checkpoints=["living_room.ixc_c6scout_%d" % i for i in range(1, 6)], **T(
        "Scout the room: round the high points to the top of the bookcase", "Repère la pièce : fais le tour des hauteurs jusqu'au haut de la bibliothèque"),
        fail="Too slow: the Dimmed would have seen you. Again!", fail_fr="Trop lent : les assombris t'auraient vu. Encore !",
        on_done=[say("c6_scout_done")]),
    dict(type="unpossess", **T("Land and hop out", "Atterris et descends")),
    dict(type="goto", marker="kitchen.door", radius=12, **T(
        "Bramble's worried about the cake. Through the hall to the kitchen", "Bramble s'inquiète pour le gâteau. Par le couloir, jusqu'à la cuisine")),
    dict(type="interact", target="kitchen.fridge", verb="open", **T(
        "Check on the cake in the fridge", "Va voir le gâteau dans le frigo"),
        on_done=[say("c6_cake")]),
    # Seven's decoy: make the kitchen sound like a party so the Dimmed come the wrong way first
    dict(type="state", target="kitchen.kettle", key="on", op="==", value=True, **T(
        "Seven's plan: make the kitchen sound like a party. First, the kettle", "Le plan de Sept : que la cuisine ait l'air d'une fête. D'abord, la bouilloire"),
        on_start=[say("c6_decoy")]),
    dict(type="interact", target="kitchen.toaster", verb="push", **T("The toaster: push the lever", "Le grille-pain : baisse la manette")),
    dict(type="state", target="kitchen.radio", key="on", op="==", value=True, **T("The kitchen radio, loud", "La radio de la cuisine, fort")),
    dict(type="state", target="kitchen.microwave", key="running", op="==", value=True, **T(
        "And the microwave: shut the door and start it, for the ding", "Et le micro-ondes : ferme la porte et lance-le, pour le ding"),
        on_done=[say("c6_decoy_done", False)]),
    # it works too well: two Dimmed teddies through the cat flap
    dict(type="survive", time=30, marker="kitchen.fridge_front", checkpoint="kitchen.door", **T(
        "It worked! Too well. Two scouts through the cat flap: keep them off the fridge", "Ça a marché ! Trop bien. Deux éclaireurs par la chatière : éloigne-les du frigo"),
        waves=[{"at": 1, "kind": "teddy", "marker": "kitchen.cat_flap", "tag": "c6_raid", "count": 2, "name": "Dimmed teddy", "health": 0.7},
               {"at": 15, "kind": "plane", "marker": "kitchen.cat_flap", "tag": "c6_raid", "count": 1, "name": "Dimmed plane", "health": 0.6}],
        on_done=[say("c6_raid_done", False)]),
    dict(type="defeat", tag="c6_raid", checkpoint="kitchen.door", **T("Calm the last scout", "Calme le dernier éclaireur")),
    dict(type="goto", marker="living_room.door", radius=12, **T("Back to the living room: the party's there", "Retour au salon : la fête, c'est là-bas")),
    dict(type="state", target="living_room.radio", key="on", op="==", value=True, **T(
        "Inès's list says: music from ten o'clock. Switch on the radio", "La liste d'Inès dit : musique à partir de dix heures. Allume la radio"),
        on_done=[say("c6_music")]),
    dict(type="sequence", targets=["living_room.piano_key_1", "living_room.piano_key_3", "living_room.piano_key_5", "living_room.piano_key_8"], **T(
        "Grandpa's chime on the piano calls every friend: first, third, fifth, last key",
        "Le carillon de Papi au piano appelle tous les amis : première, troisième, cinquième, dernière touche"),
        marker="living_room.piano", on_done=[say("c6_chime")]),
    dict(type="interact", target="living_room.fireplace", **T("Light the fireplace: a warm glow against the cold",
        "Allume la cheminée : une lueur chaude contre le froid"), on_done=[say("c6_fire", False)]),
    dict(type="state", target="living_room.lamp", key="on", op="==", value=True, **T(
        "And the floor lamp: the foot switch on its base", "Et le lampadaire : l'interrupteur au pied"),
        on_done=[say("c6_warm", False)]),
    dict(type="interact", target="living_room.book_5", verb="pull", **T(
        "Gobble wants a wall: pull a book off the bottom shelf for the barricade",
        "Gobble veut un mur : tire un livre de l'étagère du bas pour la barricade"),
        marker="living_room.bookcase", on_done=[say("c6_wall", False)]),
    dict(type="goto", marker="living_room.cake_table", radius=16, checkpoint="living_room.ixc_siege", save=True, **T(
        "Take position by the cake table", "Prends position près de la table du gâteau"),
        on_done=[{"do": "mood", "mood": "cold"}, say("c6_siege")]),
    dict(type="state", target="living_room.tv", key="volume", op=">=", value=3, marker="living_room.remote", **T(
        "Turn the TV volume all the way up with the remote", "Monte le son de la télé à fond avec la télécommande"),
        on_start=[{"do": "set_state", "id": "living_room.tv", "patch": {"on": True}}, say("c6_volume")],
        on_done=[say("c6_loud", False)]),
    # siege, act 1: the first waves
    dict(type="survive", time=40, marker="living_room.cake_table", **T("Hold the cake table!", "Tiens la table du gâteau !"),
        checkpoint="living_room.ixc_siege", waves=[
            {"at": 1, "kind": "teddy", "marker": "living_room.tv_side", "tag": "siege", "count": 2, "name": "Dimmed teddy"},
            {"at": 12, "kind": "teddy", "marker": "living_room.tv_side", "tag": "siege", "count": 2, "name": "Dimmed teddy"},
            {"at": 24, "kind": "teddy", "marker": "living_room.arena_n", "tag": "siege", "count": 2, "name": "Dimmed teddy"},
            {"at": 34, "kind": "plane", "marker": "living_room.arena_w", "tag": "siege", "count": 1, "name": "Dimmed plane"}]),
    # act 2: Lumen puts the warm lights out; relight them under attack
    dict(type="interact", target="living_room.fireplace", checkpoint="living_room.ixc_siege", **T(
        "The fire's out! Relight it, quick", "Le feu s'est éteint ! Rallume-le, vite"),
        on_start=[{"do": "set_state", "id": "living_room.fireplace", "patch": {"on": False}},
                  {"do": "set_state", "id": "living_room.lamp", "patch": {"on": False}},
                  {"do": "set_state", "id": "living_room.curtains", "patch": {"open": False}},
                  say("c6_dark", False),
                  {"do": "spawn_enemy", "kind": "teddy", "marker": "living_room.arena_w", "tag": "siege", "count": 2, "name": "Dimmed teddy"}],
        on_done=[say("c6_relit", False)]),
    dict(type="state", target="living_room.curtains", key="open", op="==", value=True, **T(
        "And the curtains: let the sun back in!", "Et les rideaux : refais entrer le soleil !"),
        on_done=[{"do": "mood", "mood": "normal", "time": 2.0}]),
    # act 2b: a wedge of Dimmed teddies at the hall door; only Brick can ram through it (ch.6 uses three enemy
    # kinds, teddy, plane and the dino boss: the in-play budget spawns one of each at once)
    dict(type="possess", kind="tank", toy="brick", checkpoint="living_room.ixc_siege", **T(
        "A wedge of Dimmed teddies at the door! Ride Brick", "Un coin d'oursons assombris à la porte ! Prends le contrôle de Brique"),
        on_start=[say("c6_wedge", False), {"do": "spawn_enemy", "kind": "teddy", "marker": "living_room.door", "tag": "c6_wedge", "count": 3, "name": "Dimmed teddy", "health": 0.8}]),
    dict(type="defeat", tag="c6_wedge", checkpoint="living_room.ixc_siege", **T(
        "Break the wedge: ram and shell them", "Brise le coin : fonce et pilonne-les"),
        on_done=[say("c6_wedge_done", False)]),
    dict(type="unpossess", **T("Hop out of Brick", "Descends de Brique")),
    # act 3: the big Dimmed dino
    dict(type="defeat", tag="c6_dino", checkpoint="living_room.ixc_siege", save=True, **T(
        "Here comes something big! Calm the Big Dimmed Dino", "Voilà quelque chose de gros ! Calme le grand dino assombri"),
        on_start=[{"do": "mood", "mood": "cold"}, say("c6_dino"),
                  {"do": "spawn_enemy", "kind": "dino", "marker": "living_room.tv_side", "tag": "c6_dino", "boss": "Big Dimmed Dino", "boss_fr": "Le grand dino assombri", "name": "Big Dimmed Dino", "health": 3.0}],
        phases=[{"below": 0.6, "do": [say("c6_dino_mid", False), {"do": "spawn_enemy", "kind": "teddy", "marker": "living_room.arena_w", "tag": "siege", "count": 1, "name": "Dimmed teddy", "health": 1.0}]},
                {"below": 0.25, "do": [say("c6_dino_low", False)]}]),
    dict(type="defeat", tag="siege", save=True, **T("Calm the last Dimmed toys", "Calme les derniers jouets assombris"),
        on_done=[{"do": "mood", "mood": "normal"}, say("c6_plan")]),
    # one runs off with a candle: the chase through the cat flap
    dict(type="race", time=40, bonus=4, radius=8, checkpoints=["living_room.cat_flap", "kitchen.cat_flap", "kitchen.pet_corner"], **T(
        "One Dimmed plane is fleeing with a birthday candle! After it: through the cat flap", "Un avion assombri s'enfuit avec une bougie d'anniversaire ! Poursuis-le : par la chatière"),
        fail="It got away... no, there it is. Again!", fail_fr="Il s'est échappé... non, le voilà. Encore !",
        on_start=[say("c6_chase", False)]),
    dict(type="defeat", tag="c6_thief", **T("Corner it by the pet bowls and calm it", "Coince-le près des gamelles et calme-le"),
        on_start=[{"do": "spawn_enemy", "kind": "plane", "marker": "kitchen.pet_corner", "tag": "c6_thief", "name": "Dimmed plane", "health": 0.6}],
        on_done=[say("c6_candle")]),
    # the party, told after the fact (calm exploration before the night)
    dict(type="state", target="living_room.tv", key="on", op="==", value=True, marker="living_room.remote", **T(
        "Evening. Sam left the birthday video in the TV. Switch it on with the remote", "Le soir. Sam a laissé la vidéo d'anniversaire dans la télé. Allume-la avec la télécommande"),
        on_start=[{"do": "set_state", "id": "living_room.tv", "patch": {"on": False, "volume": 1}}, {"do": "mood", "mood": "normal", "time": 3.0}]),
    dict(type="state", target="living_room.tv", key="channel", op="==", value=2, marker="living_room.remote", **T(
        "Channel two: the video", "Chaîne deux : la vidéo"), on_done=[say("c6_video")]),
    dict(type="goto", marker="living_room.coffee_table", radius=14, **T(
        "Noa left something on the coffee table, under a paper plate", "Noa a laissé quelque chose sur la table basse, sous une assiette en carton"),
        on_done=[say("c6_drawing")]),
    dict(type="sequence", targets=["living_room.piano_key_5", "living_room.piano_key_5", "living_room.piano_key_6", "living_room.piano_key_5", "living_room.piano_key_8", "living_room.piano_key_7"],
        marker="living_room.piano", **T(
        "Play her the birthday tune on the piano: fifth, fifth, sixth, fifth, last, seventh key", "Joue-lui l'air d'anniversaire au piano : cinquième, cinquième, sixième, cinquième, dernière, septième touche"),
        on_done=[say("c6_song")]),
    dict(type="possess", kind="plane", toy="skylark", **T("Skylark wants one more flight: the balloons", "Alouette veut un dernier vol : les ballons")),
    dict(type="race", kind="plane", time=55, bonus=4, radius=9, checkpoints=["living_room.ixc_c6balloons_%d" % i for i in range(1, 7)], **T(
        "Slalom through the party balloons on the ceiling", "Slalom entre les ballons de la fête au plafond"),
        fail="Popped one! Again, gently.", fail_fr="Tu en as éclaté un ! Encore, doucement.", on_done=[say("c6_balloons")]),
    dict(type="unpossess", **T("Land", "Atterris")),
    dict(type="goto", toy="gobble", marker="living_room.arena_w", radius=9, **T("Where's Gobble? Follow the rustling wrapping paper", "Où est Gobble ? Suis le bruit du papier cadeau"),
        on_start=[{"do": "start_quest", "id": "c6_gobble"}],
        on_done=[say("c6_wrap")]),
    # Gobble, unwrapped, wants to be brave once: the last Dimmed balloon-poppers, then Théo's toy chest
    dict(type="possess", kind="dino", toy="gobble", **T(
        "Gobble wants to practise being brave. Ride him", "Gobble veut s'entraîner à être courageux. Prends son contrôle"),
        on_start=[say("c6_roar")]),
    dict(type="defeat", tag="c6_poppers", **T(
        "Two Dimmed planes are popping the last balloons. Roar them down", "Deux avions assombris éclatent les derniers ballons. Fais-les tomber d'un rugissement"),
        on_start=[{"do": "spawn_enemy", "kind": "plane", "marker": "living_room.arena_n", "tag": "c6_poppers", "count": 2, "name": "Dimmed plane", "health": 0.6},
                  {"do": "spawn_enemy", "kind": "teddy", "marker": "living_room.arena_w", "tag": "c6_poppers", "name": "Dimmed teddy", "health": 0.6}],
        on_done=[say("c6_roar_done")]),
    dict(type="state", target="living_room.toy_chest", key="open", op="==", value=False, marker="living_room.toy_chest", **T(
        "Théo's toys are everywhere. Gobble is heavy enough: shut the toy chest lid", "Les jouets de Théo traînent partout. Gobble est assez lourd : referme le couvercle du coffre"),
        on_start=[{"do": "set_state", "id": "living_room.toy_chest", "patch": {"open": True}}], on_done=[say("c6_chest")]),
    dict(type="unpossess", **T("Hop off Gobble", "Descends de Gobble")),
    # Wobblesworth knights Pip with a wooden spoon from the kitchen
    dict(type="goto", marker="kitchen.door", radius=12, **T(
        "Sir Wobblesworth needs a wooden spoon. To the kitchen", "Sire Bancal a besoin d'une cuillère en bois. À la cuisine"),
        on_start=[say("c6_spoon")]),
    dict(type="interact", target="kitchen.cupboard_2", verb="open", **T(
        "The cupboard by the stove", "Le placard près de la cuisinière")),
    dict(type="goto", marker="living_room.hearth", radius=14, **T("Bring it to the hearth: kneel", "Apporte-la devant la cheminée : agenouille-toi"),
        on_done=[say("c6_knighted")]),
    # tidy up: the room the family will wake up to
    dict(type="state", target="living_room.tv", key="on", op="==", value=False, marker="living_room.remote", **T(
        "Tidy up before the grown-ups come down. The TV first", "Range avant que les grands descendent. La télé d'abord"),
        on_start=[{"do": "set_state", "id": "living_room.tv", "patch": {"on": True}}, say("c6_tidy")]),
    dict(type="goto", marker="living_room.coffee_table", radius=14, **T(
        "Noa's drawing: straighten it under the plate, so it's the first thing she sees", "Le dessin de Noa : remets-le droit sous l'assiette, pour que ce soit la première chose qu'elle voie"),
        on_done=[say("c6_tidy_drawing")]),
    dict(type="goto", marker="living_room.cake_table", radius=14, **T(
        "Last look at the cake table. Every crumb where it fell", "Un dernier coup d'œil à la table du gâteau. Chaque miette là où elle est tombée"),
        on_done=[say("c6_tidy_done")]),
    # Brick's night shift: the scouts Skylark saw this morning try the hall door one last time
    dict(type="possess", kind="tank", toy="brick", checkpoint="living_room.door", **T(
        "Brick volunteers for the night shift at the hall door. Ride with him", "Brique se porte volontaire pour la garde de nuit à la porte du couloir. Monte avec lui"),
        on_start=[{"do": "move_toy", "toy": "brick", "marker": "living_room.door"}, say("c6_shift")]),
    dict(type="survive", time=35, marker="living_room.door", checkpoint="living_room.door", **T(
        "Under the door: blue light. Hold the doorway", "Sous la porte : de la lumière bleue. Tiens le seuil"),
        waves=[{"at": 1, "kind": "teddy", "marker": "living_room.cat_flap", "tag": "c6_shift", "count": 2, "name": "Dimmed teddy", "health": 0.7},
               {"at": 16, "do": [say("c6_shift_mid", False)]},
               {"at": 18, "kind": "teddy", "marker": "living_room.cat_flap", "tag": "c6_shift", "count": 2, "name": "Dimmed teddy", "health": 0.8}],
        on_done=[{"do": "clear_enemies", "tag": "c6_shift"}, say("c6_shift_done")]),
    dict(type="unpossess", **T("Leave Brick on watch", "Laisse Brique de garde")),
    # rest: the evening after the party
    dict(type="goto", marker="living_room.hearth", radius=14, **T(
        "Evening. The party's over. Sit by the fire with your friends", "Le soir. La fête est finie. Assieds-toi près du feu avec tes amis"),
        on_start=[{"do": "mood", "mood": "normal", "time": 3.0}], on_done=[say("c6_evening")]),
    {"type": "chapter_end", "on_done": [{"do": "lantern", "marker": "hallway.storage_box", "glow": "cold"}, {"do": "chapter_end"}]},
]}
# memory (in-play budget): Gobble only comes out of the wrapping paper after the siege. His pawn is brought in
# by a silent helper quest (no title, never finishes) started at that beat, so the siege and the dino boss
# have one friend fewer on the field
LATE_SAVED = {  # the friends' entries, kept here once they leave the chapter's opening cast
    "wobble": {"id": "wobble", "type": "knight", "name": "Sir Wobblesworth", "name_fr": "Sire Bancal", "marker": "living_room.toy_chest", "offset": [0, 0, -8]},
    "bramble": {"id": "bramble", "type": "teddy", "name": "Bramble", "marker": "living_room.start", "offset": [-10, 0, -4]},
    "brick": {"id": "brick", "type": "tank", "name": "Brick", "name_fr": "Brique", "marker": "living_room.armchair", "offset": [-16, 0, -6]},
    "skylark": {"id": "skylark", "type": "plane", "name": "Skylark", "name_fr": "Alouette", "marker": "living_room.arena_n"},
}
GOBBLE = {"id": "gobble", "type": "dino", "name": "Gobble", "marker": "living_room.arena_w", "offset": [6, 0, 0]}
c6["toys"] = [t for t in c6.get("toys", []) if t.get("id") != "gobble"]
gobble_q = {"id": "c6_gobble", "main": False, "toys": [GOBBLE],
            "objectives": [{"type": "flag", "flag": "c6_gobble_never", "text": "", "text_fr": ""}]}
# the same for Bramble (out for the crown hunt), Brick (out at the rally) and Skylark (out for the scouting flight): the chapter opens with
# two friends fewer, and the in-play budget (the chapter start plus one of each enemy kind) stays under target
late_qs = []
for tid in ("wobble", "bramble", "brick", "skylark"):
    ent = next((t for t in c6.get("toys", []) if t.get("id") == tid), None) or LATE_SAVED.get(tid)
    if ent is None:
        continue
    LATE_SAVED[tid] = ent
    c6["toys"] = [t for t in c6.get("toys", []) if t.get("id") != tid]
    qid = "c6_%s" % tid
    # Wobblesworth is there once the sun is in (the beat that sends Pip to wake him by the toy chest)
    first = morning["objectives"][2] if tid == "wobble" else next(o for o in morning["objectives"] if o.get("toy") == tid)
    first["on_start"] = [a for a in first.get("on_start", []) if not (a.get("do") == "start_quest" and a.get("id") == qid)]
    first["on_start"].insert(0, {"do": "start_quest", "id": qid})
    late_qs.append({"id": qid, "main": False, "toys": [ent],
                    "objectives": [{"type": "flag", "flag": qid + "_never", "text": "", "text_fr": ""}]})
c6["quests"] = [morning, gobble_q] + late_qs

d6.update({
    "c6_roar": {"mode": "scene", "lines": [
        L("gobble", "Pip. Being a present was nice. But I want to know what it's like to be brave. Just once. Before tonight.", "Pip. Être un cadeau, c'était bien. Mais je veux savoir ce que ça fait d'être courageux. Une seule fois. Avant ce soir."),
        L("pip", "Then we'll do it together. You roar. I'll aim.", "Alors on le fait ensemble. Toi, tu rugis. Moi, je vise."),
        L("gobble", "My roar squeaks at the end. Noa says it's because I'm a baby dinosaur. I'm forty-one centimetres.", "Mon rugissement couine à la fin. Noa dit que c'est parce que je suis un bébé dinosaure. Je mesure quarante et un centimètres.")]},
    "c6_roar_done": {"mode": "scene", "lines": [
        L("gobble", "They fell! They fell because of ME! ...And the squeak. Mostly me, a bit the squeak.", "Ils sont tombés ! Ils sont tombés à cause de MOI ! ... Et du couinement. Surtout moi, un peu le couinement."),
        L("bramble", "That's how brave sounds the first time, Gobble. A bit squeaky. Mmm.", "C'est le bruit du courage, la première fois, Gobble. Un peu couinant. Mmm.")]},
    "c6_chest": {"mode": "radio", "lines": [
        L("gobble", "Lid shut. Théo's rattle, his ring, the sock he chews: all in. I sat on it. I'm good at sitting on things. It's a skill.", "Couvercle fermé. Le hochet de Théo, son anneau, la chaussette qu'il mâchouille : tout est dedans. Je me suis assis dessus. Je suis doué pour m'asseoir sur les choses. C'est un talent.")]},
    "c6_tidy": {"mode": "scene", "lines": [
        L("bramble", "Inès comes down every night after a party. She doesn't clean. She just walks round in her socks and looks at the mess, and smiles.", "Inès descend tous les soirs après une fête. Elle ne range pas. Elle fait juste le tour en chaussettes, elle regarde le bazar, et elle sourit."),
        L("pip", "Then we leave her the good mess. We just switch off what would wake the baby.", "Alors on lui laisse le bon bazar. On éteint juste ce qui réveillerait le bébé."),
        L("brick", "The video's still on. On a loop. That's Sam: he watched it four times and fell asleep at the fifth.", "La vidéo tourne encore. En boucle. Ça, c'est Sam : il l'a regardée quatre fois et s'est endormi à la cinquième.")]},
    "c6_tidy_drawing": {"mode": "scene", "lines": [
        L("pip", "There. The drawing, straight. The moon in the corner, the yellow one. She'll see it with her cereal.", "Voilà. Le dessin, bien droit. La lune dans le coin, la jaune. Elle la verra avec ses céréales."),
        L("wobble", "A knight approves. A battlefield must be left with its banners standing.", "Un chevalier approuve. Un champ de bataille doit être laissé bannières debout.")]},
    "c6_tidy_done": {"mode": "scene", "lines": [
        L("pip", "A paper crown, taped back together. Eight candles, a bit bent. Forty-three crumbs. And a bit of everyone's fingerprints in the icing.", "Une couronne en papier, recollée au scotch. Huit bougies, un peu tordues. Quarante-trois miettes. Et un peu des empreintes de tout le monde dans le glaçage."),
        L("bramble", "That's a good party, Pip. You can count a good party in crumbs. Grandpa said that. Mmm.", "Ça, c'est une bonne fête, Pip. Une bonne fête, ça se compte en miettes. Papi disait ça. Mmm.")]},
    "c6_shift": {"mode": "scene", "lines": [
        L("brick", "Somebody has to watch the door tonight. Old tanks don't sleep much. Get in, Private. You can sit on the hatch.", "Il faut quelqu'un pour surveiller la porte cette nuit. Les vieux chars ne dorment pas beaucoup. Monte, soldat. Tu peux t'asseoir sur la trappe."),
        L("pip", "Brick... why do you always take the night?", "Brique... pourquoi tu prends toujours la nuit ?"),
        L("brick", "Jules. Grandpa. A watchmaker. He worked at night, when the house was quiet and only the clocks were talking. He'd tell me: 'Somebody stays up, so everybody else can sleep.' I liked his job.", "Jules. Papi. Horloger. Il travaillait la nuit, quand la maison dormait et que seules les horloges parlaient. Il me disait : « Quelqu'un veille, pour que tout le monde puisse dormir. » J'aimais bien son métier.")]},
    "c6_shift_mid": {"mode": "radio", "lines": [
        L("skylark", "Two more behind them! Big ones, slow, all cold fur. Somebody dimmed the bears from the bottom of the toy box!", "Deux autres derrière eux ! Des gros, lents, tout en fourrure froide. Quelqu'un a assombri les ours du fond du coffre !"),
        L("wobble", "Then go gently, Brick. A cold bear is still a bear. Bump them home.", "Alors doucement, Brique. Un ours froid reste un ours. Ramène-les chez eux d'un petit coup.")]},
    "c6_shift_done": {"mode": "scene", "lines": [
        L("brick", "Door held. They'll try again tonight, upstairs. Not here. Not on my watch.", "Porte tenue. Ils réessaieront cette nuit, en haut. Pas ici. Pas pendant ma garde."),
        L("brick", "Go and sit by the fire, Private. I'll wake you when it's time. ...Sir Private. Sir Pip. Whatever you are now.", "Va t'asseoir près du feu, soldat. Je te réveillerai quand ce sera l'heure. ... Sire soldat. Sire Pip. Enfin, ce que tu es maintenant.")]},
    "c6_spoon": {"mode": "scene", "lines": [
        L("wobble", "Private. Today you held a table against an army. That is not a private's work. Fetch me a wooden spoon: there is a ceremony that must be done properly.", "Soldat. Aujourd'hui, tu as tenu une table contre une armée. Ce n'est pas le travail d'un soldat. Va me chercher une cuillère en bois : il y a une cérémonie qui doit être faite dans les règles."),
        L("brick", "He did this to me in 2019. I'm still Sir Brick on Tuesdays.", "Il m'a fait ça en 2019. Je suis encore Sire Brique le mardi.")]},
    "c6_knighted": {"mode": "scene", "lines": [
        L("wobble", "Kneel. ...Kneel a bit more. You're very short already, but kneel. By the spoon that knighted me, I dub thee Sir Pip of the Cake Table.", "À genoux. ... Un peu plus. Tu es déjà très petit, mais à genoux. Par la cuillère qui m'a adoubé, je te fais chevalier : Sire Pip de la Table du Gâteau."),
        L("pip", "Thank you, sir. ...Do I have to stop saluting?", "Merci, messire. ... Je dois arrêter de saluer ?"),
        L("wobble", "Never. A knight who still salutes is the best kind. The princess did the same: she knighted me, and then she saluted.", "Jamais. Un chevalier qui salue encore, c'est le meilleur genre. La princesse a fait pareil : elle m'a adoubé, et puis elle a salué."),
        L("bramble", "Sir Pip. Mmm. It suits you. Over.", "Sire Pip. Mmm. Ça te va bien. Terminé.")]},
    "c6_video": {"mode": "scene", "lines": [
        L("pip", "It's the party. Noa in her paper crown, slightly crooked. Théo eating the wrapping paper. Inès laughing so hard she drops the camera.", "C'est la fête. Noa dans sa couronne en papier, un peu de travers. Théo qui mange le papier cadeau. Inès qui rit tellement qu'elle fait tomber la caméra."),
        L("bramble", "And there: Sam, singing. Badly. On purpose. Noa sings worse to beat him. Grandpa taught them that.", "Et là : Sam, qui chante. Faux. Exprès. Noa chante encore plus faux pour gagner. C'est Papi qui leur a appris."),
        L("brick", "The cake table. In the background. Not a crumb out of place. ...We did that.", "La table du gâteau. Au fond. Pas une miette de travers. ... C'est nous qui avons fait ça.")]},
    "c6_drawing": {"mode": "scene", "lines": [
        L("pip", "A drawing. 'THANK YOU FOR MY PARTY.' Everyone's in it: Mum, Dad, Théo as a potato with eyes...", "Un dessin. « MERCI POUR MA FÊTE. » Tout le monde est dedans : Maman, Papa, Théo en patate avec des yeux..."),
        L("pip", "...and down the bottom, small, all of us. A teddy, a knight, a plane, a tank, a dinosaur. And a green soldier, saluting.", "... et tout en bas, en petit, nous tous. Un ours, un chevalier, un avion, un char, un dinosaure. Et un soldat vert, qui salue."),
        L("bramble", "And in the corner, Pip. Look. A little moon. Coloured in blue, then coloured over in yellow, very hard.", "Et dans le coin, Pip. Regarde. Une petite lune. Coloriée en bleu, puis recoloriée en jaune, très fort.")]},
    "c6_song": {"mode": "scene", "lines": [
        L("gobble", "Happy birthday to youuu... I'm singing. Is this singing? It's roaring with a tune.", "Joyeux anniversaire... Je chante. C'est chanter, ça ? C'est rugir avec un air."),
        L("brick", "I'm not singing. I'm humming. Tanks hum. It's the engine.", "Je ne chante pas. Je fredonne. Les chars fredonnent. C'est le moteur."),
        L("wobble", "Happy birthday, dear prin-cess! ...Too loud? A knight sings to the back of the hall.", "Joyeux anniversaire, chè-re prin-cesse ! ... Trop fort ? Un chevalier chante jusqu'au fond de la salle.")]},
    "c6_balloons": {"mode": "radio", "lines": [
        L("skylark", "Not one popped! I flew between forty balloons in the dark. If that's not outside, it's close enough.", "Pas un seul éclaté ! J'ai volé entre quarante ballons dans le noir. Si ce n'est pas dehors, c'est presque pareil.")]},
    "c6_wrap": {"mode": "scene", "lines": [
        L("gobble", "Don't look. I'm wrapped. I wrapped myself. I wanted to know what it's like to be a present.", "Ne regarde pas. Je suis emballé. Je me suis emballé tout seul. Je voulais savoir ce que ça fait d'être un cadeau."),
        L("pip", "And what's it like?", "Et alors, ça fait quoi ?"),
        L("gobble", "Crinkly. And everybody looks at you like you might be something wonderful. ...Noa looked at me like that, once. When I was new.", "Ça crisse. Et tout le monde te regarde comme si tu pouvais être quelque chose de merveilleux. ... Noa m'a regardé comme ça, une fois. Quand j'étais neuf."),
        L("bramble", "She still does, Gobble. You just have to be unwrapped to see it. Mmm.", "Elle te regarde encore comme ça, Gobble. Il faut juste être déballé pour le voir. Mmm.")]},
    "c6_decoy": {"mode": "scene", "lines": [
        L("seven", "Pip. I have been studying Dimmed toys. They go towards noise and warmth, in that order, at an average speed of two tiles per second.", "Pip. J'ai étudié les jouets assombris. Ils vont vers le bruit et la chaleur, dans cet ordre, à une vitesse moyenne de deux carreaux par seconde."),
        L("seven", "If this kitchen sounds like a party first, they will come here first. And the real party gets more time. Kettle, toaster, radio, microwave. Sam's Saturday, compressed.", "Si cette cuisine a l'air d'une fête en premier, ils viendront ici en premier. Et la vraie fête gagne du temps. Bouilloire, grille-pain, radio, micro-ondes. Le samedi de Sam, compressé."),
        L("gobble", "Can the decoy party have snacks?", "La fausse fête peut avoir des en-cas ?")]},
    "c6_decoy_done": {"mode": "radio", "lines": [
        L("seven", "Whistle, pop, music, ding. Acoustically, this kitchen is now hosting forty people. I am almost proud of it.", "Sifflet, pop, musique, ding. Acoustiquement, cette cuisine reçoit maintenant quarante personnes. J'en suis presque fier.")]},
    "c6_raid_done": {"mode": "radio", "lines": [
        L("gobble", "Nobody touched the fridge. I was standing very close to it. For guarding reasons.", "Personne n'a touché au frigo. J'étais tout près. Pour des raisons de garde.")]},
    "c6_chase": {"mode": "radio", "lines": [
        L("skylark", "It's got a candle! The number eight! Through the cat flap, towards the kitchen!", "Il a une bougie ! Le chiffre huit ! Par la chatière, vers la cuisine !"),
        L("bramble", "Not the eight. She's been saying 'I'll be eight' for a whole year. Get it back, Pip!", "Pas le huit. Elle dit « j'aurai huit ans » depuis un an entier. Récupère-la, Pip !")]},
    "c6_candle": {"mode": "scene", "lines": [
        L("pip", "Got it. A wax number eight, a bit bent. ...It was trying to take it to Lumen. A candle is a little light.", "Je l'ai. Un huit en cire, un peu tordu. ... Il essayait de l'emporter à Lumen. Une bougie, c'est une petite lumière."),
        L("bramble", "Mmm. Everything in this house is trying to get her some light. Even the ones she dimmed.", "Mmm. Tout dans cette maison essaie de lui apporter de la lumière. Même ceux qu'elle a éteints."),
        L("pip", "Then tonight we bring her some. The right way.", "Alors ce soir, on lui en apporte. De la bonne façon.")]},
    "c6_crown": {"mode": "scene", "lines": [
        L("bramble", "Pip. Noa's crown. The paper one she made for today, with the glitter. It was on the coffee table and now it isn't.", "Pip. La couronne de Noa. Celle en papier qu'elle a faite pour aujourd'hui, avec les paillettes. Elle était sur la table basse et elle n'y est plus."),
        L("pip", "There's a trail of glitter. And a very small, very sticky handprint.", "Il y a une traînée de paillettes. Et une toute petite empreinte de main, très collante."),
        L("bramble", "Théo. He takes things apart to see if they're still there when he puts them back. They usually aren't.", "Théo. Il démonte les choses pour voir si elles sont encore là quand il les remet. En général, non.")]},
    "c6_crown_1": {"mode": "radio", "lines": [
        L("pip", "One piece! The front, with the big gold star. And a teething ring. Very damp.", "Un morceau ! Le devant, avec la grande étoile dorée. Et un anneau de dentition. Très mouillé.")]},
    "c6_crown_2": {"mode": "scene", "lines": [
        L("bramble", "Mmm. Here's the side piece, under his rattle. He hides the important things in here. He hid me in here once, for a whole week.", "Mmm. Voilà le morceau du côté, sous son hochet. Il cache les choses importantes ici. Il m'y a caché une fois, une semaine entière."),
        L("pip", "Because you're important.", "Parce que tu es important."),
        L("bramble", "...Because I'm soft. But thank you.", "... Parce que je suis doux. Mais merci.")]},
    "c6_crown_3": {"mode": "scene", "lines": [
        L("pip", "Last piece, behind the TV, with three crayons, a cracker and Dad's car keys.", "Le dernier morceau, derrière la télé, avec trois crayons, un biscuit et les clés de voiture de Papa."),
        L("wobble", "A crown! Give it here, Private: I shall guard it until the princess returns. A knight knows crowns.", "Une couronne ! Donne-la-moi, soldat : je la garderai jusqu'au retour de la princesse. Un chevalier s'y connaît en couronnes."),
        L("brick", "Leave the car keys where they are. Sam needs a reason to panic every morning.", "Laisse les clés de voiture où elles sont. Sam a besoin d'une raison de paniquer chaque matin.")]},
    "c6_scout": {"mode": "radio", "lines": [
        L("skylark", "Up we go! The high points: the lamp, the piano, the curtain rail, then the top of the bookcase. You can see the whole hall door from there.", "On monte ! Les hauteurs : la lampe, le piano, la tringle, puis le haut de la bibliothèque. De là, on voit toute la porte du couloir.")]},
    "c6_scout_done": {"mode": "scene", "lines": [
        L("skylark", "There. Under the hall door. Blue light. Lots of it. They're lining up like the guests will tonight.", "Là. Sous la porte du couloir. De la lumière bleue. Beaucoup. Ils font la queue comme le feront les invités ce soir."),
        L("pip", "Then we know where they'll come from. Brick, Gobble: the door side. Wobble, the cake. Skylark, you call it from up here.", "Alors on sait par où ils arriveront. Brique, Gobble : côté porte. Bancal, le gâteau. Alouette, tu annonces d'ici."),
        L("skylark", "A lighthouse with wings. I said that this morning. It's even better now that it's true.", "Un phare avec des ailes. Je l'ai dit ce matin. C'est encore mieux maintenant que c'est vrai.")]},
    "c6_wedge": {"mode": "radio", "lines": [
        L("brick", "Wedge formation at the door. Textbook. Somebody taught them. Private, get in. I've been waiting forty years to ram something on purpose.", "Formation en coin à la porte. Comme dans le manuel. Quelqu'un leur a appris. Soldat, monte. J'attends depuis quarante ans de foncer sur quelque chose exprès.")]},
    "c6_wedge_done": {"mode": "radio", "lines": [
        L("brick", "Wedge broken. ...That was the best day of my career. Don't tell the others I said 'best'.", "Coin brisé. ... C'était le plus beau jour de ma carrière. Ne dis pas aux autres que j'ai dit « plus beau ».")]},
    "c6_cake": {"mode": "scene", "lines": [
        L("pip", "There it is. Chocolate, three layers, eight candles waiting in a row. And a sticky note on the foil.", "Le voilà. Chocolat, trois étages, huit bougies qui attendent en rang. Et un post-it sur le papier alu."),
        L("pip", "'SAM: this is NOT a snack. Love, Inès.' And under it, in different handwriting: 'Just one candle? - S.' And under that: 'NO.'", "« SAM : ce n'est PAS un goûter. Bisous, Inès. » Et en dessous, d'une autre écriture : « Juste une bougie ? - S. » Et encore en dessous : « NON. »"),
        L("bramble", "Bramble to Pip. That's them. That's this whole family, on one sticky note. Over.", "Bramble à Pip. C'est eux. C'est toute cette famille, sur un seul post-it. Terminé."),
        L("gobble", "I could guard the fridge. From the inside. It's very important cake work.", "Je pourrais garder le frigo. De l'intérieur. C'est du travail de gâteau très important."),
        L("pip", "Nice try, Gobble. Shut the door. The cake's safe in here; the table's what they'll go for tonight.", "Bien essayé, Gobble. Ferme la porte. Le gâteau est à l'abri ici ; c'est la table qu'ils viseront ce soir.")]},
    "c6_music": {"mode": "scene", "lines": [
        L("coco", "Finally, a soundtrack. A party without music is just a lot of people standing near a cake.", "Enfin, une bande-son. Une fête sans musique, c'est juste plein de gens debout près d'un gâteau."),
        L("brick", "In my day, parties had marching bands.", "De mon temps, les fêtes avaient des fanfares."),
        L("bramble", "Sam's playlist. He made it last night. Track one is the song Noa danced to when she was three. He still cries at it. Mmm.", "La playlist de Sam. Il l'a faite hier soir. La première chanson, c'est celle sur laquelle Noa dansait à trois ans. Il pleure encore en l'écoutant. Mmm.")]},
    "c6_sun": {"mode": "radio", "lines": [
        L("bramble", "Bramble to Pip. Sunshine! Lumen's light is cold. The sun is warm. Dimmed toys don't like warm. Over.", "Bramble à Pip. Du soleil ! La lumière de Lumen est froide. Le soleil est chaud. Les jouets assombris n'aiment pas le chaud. Terminé."),
        L("pip", "Then we fill this room with warm. Every lamp, every fire, every window.", "Alors on remplit cette pièce de chaud. Chaque lampe, chaque feu, chaque fenêtre.")]},
    "c6_drill": {"mode": "radio", "lines": [
        L("skylark", "Dimmed plane on the bookcase! It's taking potshots at the balloons!", "Avion assombri sur la bibliothèque ! Il tire sur les ballons !"),
        L("wobble", "A target! At last! Guard up, Private, and walk INTO it. Courage is mostly walking.", "Une cible ! Enfin ! Garde haute, soldat, et marche DESSUS. Le courage, c'est surtout de la marche.")]},
    "c6_drill_done": {"mode": "radio", "lines": [
        L("wobble", "Not a scratch on the tin! The shield remembers. Tonight, it will remember harder.", "Pas une rayure sur le fer-blanc ! Le bouclier se souvient. Ce soir, il se souviendra encore plus fort.")]},
    "c6_chime": {"mode": "scene", "lines": [
        L("pip", "Do, mi, sol, do. Grandpa's chime. Everybody in this house knows what it means: come home.", "Do, mi, sol, do. Le carillon de Papi. Tout le monde dans cette maison sait ce que ça veut dire : rentrez."),
        L("coco", "Darling, I heard it from the bathroom. I came. I did my hair first, but I came.", "Mon chou, je l'ai entendu depuis la salle de bain. Je suis venue. Je me suis coiffée d'abord, mais je suis venue."),
        L("seven", "I heard it in the kitchen. I counted the notes. Four. Correct number. Reporting for party duty.", "Je l'ai entendu dans la cuisine. J'ai compté les notes. Quatre. Bon nombre. Au rapport pour la fête."),
        L("bramble", "They all came, Pip. Every friend you made. You did that. Not the chime. You.", "Ils sont tous venus, Pip. Chaque ami que tu t'es fait. C'est toi qui as fait ça. Pas le carillon. Toi.")]},
    "c6_warm": {"mode": "radio", "lines": [
        L("bramble", "Fire, lamp, sunshine. It's the warmest this room has been since Grandpa's last Christmas. Over.", "Le feu, la lampe, le soleil. Cette pièce n'a pas été aussi chaude depuis le dernier Noël de Papi. Terminé.")]},
    "c6_wall": {"mode": "radio", "lines": [
        L("gobble", "A book wall! I'll stand behind it. Or in front of it. Whichever is braver. ...Behind it.", "Un mur de livres ! Je me mets derrière. Ou devant. Ce qui est le plus courageux. ... Derrière.")]},
    "c6_relit": {"mode": "radio", "lines": [
        L("wobble", "The fire lives! Did you see that? The cold ones stepped back from it!", "Le feu vit ! Vous avez vu ? Les froids ont reculé devant lui !")]},
    "c6_dino": {"mode": "scene", "lines": [
        L("gobble", "That's... that's the big dino from the toy shop window. Noa wanted him so much. She got me instead.", "C'est... c'est le grand dino de la vitrine du magasin de jouets. Noa le voulait tellement. Elle m'a eu moi à la place."),
        L("pip", "And she loves you, Gobble. Help me show him he doesn't have to be cold.", "Et elle t'aime, Gobble. Aide-moi à lui montrer qu'il n'a pas besoin d'être froid."),
        L("gobble", "...ROAR. That was for courage. Mine, not his.", "... ROAR. C'était pour le courage. Le mien, pas le sien.")]},
    "c6_dino_mid": {"mode": "radio", "lines": [
        L("brick", "Another one coming through the west side! I've got it. Nobody touches the cake on my watch.", "Un autre arrive par l'ouest ! Je m'en occupe. Personne ne touche au gâteau quand je monte la garde.")]},
    "c6_dino_low": {"mode": "radio", "lines": [
        L("skylark", "He's slowing down! His glow's going warm at the edges! Keep going!", "Il ralentit ! Sa lueur se réchauffe sur les bords ! Continue !")]},
    "c6_evening": {"mode": "scene", "lines": [
        L("bramble", "They sang. Badly. On purpose. Noa blew out all eight candles in one go and then pretended she hadn't so she could do it again.", "Ils ont chanté. Faux. Exprès. Noa a soufflé les huit bougies d'un coup, puis a fait semblant que non pour recommencer."),
        L("gobble", "I ate a crumb. One crumb. It was the size of my head. It was the best day of my life.", "J'ai mangé une miette. Une seule. Elle était grosse comme ma tête. C'était le plus beau jour de ma vie."),
        L("brick", "Hmph. Good party. ...Good party, Private.", "Hmph. Bonne fête. ... Bonne fête, soldat."),
        L("pip", "And up there, the STORAGE box is glowing blue. She's tired. She's scared. She's waiting.", "Et là-haut, la boîte RANGEMENT brille en bleu. Elle est fatiguée. Elle a peur. Elle attend."),
        L("bramble", "Tonight, then. Rest first. Even heroes nap. Especially heroes. Mmm.", "Ce soir, alors. D'abord, du repos. Même les héros font la sieste. Surtout les héros. Mmm.")]},
})

# ================================================================================================
# Chapter 7: The Winding Key (Saturday night, hallway; the epilogue in the bedroom)
# ================================================================================================
c7 = load(os.path.join(CH, "ch7.json"))
d7 = load(os.path.join(DLG, "ch7.json"))
ob7 = c7["quests"][0]["objectives"]
race = dict(next(o for o in ob7 if o["type"] == "race"))
race["checkpoints"] = ["hallway.ixc_c7climb_1", "hallway.ixc_c7climb_2", "hallway.ixc_c7climb_3", "hallway.ixc_c7climb_4", "hallway.cabinet_top"]
final_wave = next(o for o in ob7 if o["type"] == "survive" and any(w.get("tag") == "final" for w in o.get("waves", [])))
shadow = next(o for o in ob7 if o["type"] == "defeat" and o.get("tag") == "shadow")
wind = next(o for o in ob7 if o["type"] == "interact" and o.get("target") == "hallway.lantern")
final_wave = {k: v for k, v in final_wave.items() if k != "on_start"}

key = {"id": "c7_key", "main": True, "title": "The Winding Key", "title_fr": "La clé du remontoir",
       "desc": "The party's over. The house is asleep. Up on the top shelf, Lumen's spring is nearly still.",
       "desc_fr": "La fête est finie. La maison dort. Tout en haut, le ressort de Lumen est presque arrêté.",
       "objectives": [
    dict(type="talk", dialogue="c7_arrive", on_done=[{"do": "lantern", "marker": "hallway.storage_box", "glow": "cold"}, {"do": "mood", "mood": "cold"}]),
    dict(type="goto", toy="bramble", radius=9, **T("Before the climb: Bramble, by the living-room door", "Avant l'escalade : Bramble, près de la porte du salon"),
        on_done=[say("c7_goodbye")]),
    dict(type="state", target="hallway.light_switch", key="on", op="==", value=False, marker="hallway.light_switch", **T(
        "Hall light off: what they can't see, they can't dim", "Éteins la lumière du couloir : ce qu'ils ne voient pas, ils ne peuvent pas l'éteindre"),
        on_done=[{"do": "flag", "flag": "lights_off", "value": True}, say("c7_dark", False)]),
    # everyone at the foot of the cabinet: each friend says why they came
    dict(type="goto", marker="hallway.cabinet_base", radius=12, **T("Gather everyone at the foot of the hall cabinet", "Rassemble tout le monde au pied du buffet"),
        on_done=[say("c7_gather")]),
    # ram: the Dimmed have piled up at the foot of the cabinet; Brick breaks through
    dict(type="possess", kind="tank", toy="brick", **T("The Dimmed have piled up at the foot of the cabinet. Ride Brick", "Les assombris se sont entassés au pied du buffet. Prends le contrôle de Brique"),
        on_start=[say("c7_ram", False), {"do": "spawn_enemy", "kind": "teddy", "marker": "hallway.cabinet_base", "tag": "c7_pile", "count": 3, "name": "Dimmed teddy", "health": 0.7}]),
    dict(type="defeat", tag="c7_pile", **T("Ram through the pile", "Fonce dans le tas"), on_done=[say("c7_ram_done", False)]),
    dict(type="unpossess", **T("Hop out of Brick", "Descends de Brique")),
    # Noa's room, one last time before the climb
    dict(type="goto", marker="bedroom.door", radius=10, **T("Before the climb: look in on Noa", "Avant l'escalade : va voir Noa"),
        on_done=[say("c7_noa")]),
    dict(type="interact", target="bedroom.night_light", **T("The empty moon socket by her bed", "La prise de la lune, vide, près de son lit"),
        on_done=[say("c7_socket")]),
    dict(type="interact", target="bedroom.clock", **T(
        "Practise on Noa's alarm clock: wind it for the morning", "Entraîne-toi sur le réveil de Noa : remonte-le pour le matin"),
        on_done=[say("c7_clock")]),
    dict(type="state", target="bedroom.desk_lamp", key="on", op="==", value=True, **T(
        "Switch Noa's desk lamp on low, so she doesn't wake in the dark", "Allume la lampe du bureau de Noa, pour qu'elle ne se réveille pas dans le noir"),
        on_done=[say("c7_lamp")]),
    dict(type="interact", target="bedroom.book_6", verb="pull", **T(
        "A book sticks out of Noa's shelf, read to bits. Pull it out", "Un livre dépasse de l'étagère de Noa, lu et relu. Tire-le"),
        on_done=[say("c7_book")]),
    dict(type="goto", marker="bedroom.bed", radius=16, **T(
        "Say goodnight to Noa. Quietly", "Dis bonne nuit à Noa. Tout doucement"),
        on_done=[say("c7_goodnight")]),
    dict(type="goto", marker="hallway.from_bedroom", radius=10, **T("Back to the hall", "Retour au couloir"),
        on_done=[say("c7_ambush", False)]),
    # the hall ambush: Wobblesworth's shield holds the bedroom door
    dict(type="possess", kind="knight", toy="wobble", checkpoint="hallway.from_bedroom", **T(
        "An ambush at Noa's door! Take Sir Wobblesworth's shield", "Une embuscade à la porte de Noa ! Prends le bouclier de Sire Bancal"),
        on_start=[{"do": "move_toy", "toy": "wobble", "marker": "hallway.from_bedroom"}]),
    dict(type="survive", time=30, marker="hallway.from_bedroom", checkpoint="hallway.from_bedroom", **T(
        "Hold Noa's door: nothing wakes her tonight", "Tiens la porte de Noa : rien ne la réveille ce soir"),
        waves=[{"at": 1, "kind": "teddy", "marker": "hallway.patrol_1", "tag": "c7_door", "count": 2, "name": "Dimmed teddy", "health": 0.7},
               {"at": 14, "kind": "knight", "marker": "hallway.patrol_2", "tag": "c7_door", "count": 1, "name": "Dimmed knight", "health": 0.8}],
        on_done=[{"do": "clear_enemies", "tag": "c7_door"}, say("c7_door_held", False)]),
    dict(type="unpossess", **T("Back on foot", "Retour à pied")),
    # before the crossing: the hall, searched (warm the radiator for Clash, Grandpa's coat, the cabinet drawer)
    dict(type="state", target="hallway.radiator_valve", key="on", op="==", value=True, marker="hallway.radiator_valve", **T(
        "Clash will climb the radiator pipe. Turn the valve: the Dimmed hate warm metal", "Clash va grimper le long du tuyau du radiateur. Tourne la vanne : les assombris détestent le métal chaud"),
        on_start=[say("c7_search")], on_done=[say("c7_valve", False)]),
    dict(type="interact", target="hallway.coat_pocket", verb="open", **T(
        "Something glints in the pocket of the coat on the floor", "Quelque chose brille dans la poche du manteau par terre"),
        on_done=[say("c7_pocket")]),
    dict(type="interact", target="hallway.cabinet_1", verb="open", **T(
        "The cabinet's bottom drawer: the one nobody opens", "Le tiroir du bas du buffet : celui que personne n'ouvre"),
        on_done=[say("c7_receipt")]),
    dict(type="stealth", tag="c7_watch", detect=14, marker="hallway.shoe_rack", radius=8, checkpoint="hallway.from_living", **T(
        "Cross the hall to the shoe rack without being seen", "Traverse le couloir jusqu'au range-chaussures sans être vu"),
        fail="Spotted! Back to the living-room door.", fail_fr="Repéré ! Retour à la porte du salon.",
        on_start=[{"do": "music", "id": "story_night_patrol"},
                  {"do": "spawn_enemy", "kind": "teddy", "marker": "hallway.patrol_1", "tag": "c7_watch", "name": "Dimmed teddy", "health": 1.0},
                  {"do": "spawn_enemy", "kind": "knight", "marker": "hallway.patrol_2", "tag": "c7_watch", "name": "Dimmed knight", "health": 1.0}]),
    dict(type="defeat", tag="c7_guard", checkpoint="hallway.shoe_rack", **T(
        "A Dimmed plane circles the radiator. Calm it before you climb", "Un avion assombri tourne autour du radiateur. Calme-le avant de grimper"),
        on_start=[{"do": "spawn_enemy", "kind": "plane", "marker": "hallway.radiator_top", "tag": "c7_guard", "name": "Dimmed plane", "health": 0.7}, say("c7_guard", False)],
        on_done=[say("c7_guard_done", False)]),
    # Clash climbs what a soldier can't: the radiator's pipe
    dict(type="possess", kind="monkey", toy="clash", checkpoint="hallway.shoe_rack", **T(
        "Clash is waiting by the radiator. Ride him: monkeys climb", "Clash attend près du radiateur. Prends son contrôle : les singes grimpent"),
        on_start=[say("c7_clash")]),
    dict(type="goto", kind="monkey", marker="hallway.radiator_top", radius=8, checkpoint="hallway.shoe_rack", save=True, **T(
        "Climb the radiator pipe to the top", "Grimpe le long du tuyau du radiateur jusqu'en haut"),
        on_done=[{"do": "clear_enemies", "tag": "c7_watch"}, say("c7_radiator", False), {"do": "move_toy", "toy": "skylark", "marker": "hallway.radiator_top"}]),
    dict(type="possess", kind="plane", toy="skylark", checkpoint="hallway.radiator_top", **T("Take off with Skylark", "Décolle avec Alouette")),
    race,
    dict(type="unpossess", checkpoint="hallway.cabinet_top", save=True, **T("Jump out onto the cabinet top", "Saute sur le haut du buffet"),
        on_done=[{"do": "teleport", "marker": "hallway.cabinet_top"}]),
    # the top of the cabinet: everything the family put away, before Lumen notices you
    dict(type="goto", marker="hallway.hall_cabinet_top", radius=6, **T(
        "The top of the cabinet. Boxes everywhere. Look around, quietly", "Le haut du buffet. Des boîtes partout. Regarde autour de toi, sans bruit"),
        on_done=[say("c7_boxes"), {"do": "music", "id": "story_lumen_boss"}, say("c7_face")]),
    # Lumen, phase 1: cold beams. Skylark flies Wobblesworth up; Pip takes the shield.
    dict(type="possess", kind="knight", toy="wobble", checkpoint="hallway.cabinet_top", **T(
        "Skylark flew Sir Wobblesworth up! Take his shield", "Alouette a monté Sire Bancal ! Prends son bouclier"),
        on_start=[{"do": "move_toy", "toy": "wobble", "marker": "hallway.cabinet_top"}, say("c7_shield", False)]),
    dict(type="survive", time=35, marker="hallway.cabinet_top", checkpoint="hallway.cabinet_top", **T(
        "Lumen's cold beams! Shield up and hold the top of the cabinet", "Les rayons froids de Lumen ! Bouclier levé, tiens le haut du buffet"),
        waves=[{"at": 1, "kind": "plane", "marker": "hallway.patrol_1", "tag": "beams", "count": 1, "name": "Cold beam"},
               {"at": 12, "kind": "plane", "marker": "hallway.patrol_2", "tag": "beams", "count": 1, "name": "Cold beam"},
               {"at": 22, "do": [say("c7_beams", False)]},
               {"at": 24, "kind": "plane", "marker": "hallway.patrol_3", "tag": "beams", "count": 2, "name": "Cold beam"}],
        on_done=[{"do": "clear_enemies", "tag": "beams"}, say("c7_mem1")]),
    # phase 2: the friends hold the line below
    dict(final_wave, on_start=[{"do": "eject"}, say("c7_line", False)], on_done=[say("c7_mem2")]),
    # phase 3: Lumen's Shadow (the line's leftovers go back to sleep first: fewer pawns, less memory)
    dict(shadow, on_start=[{"do": "clear_enemies", "tag": "final"}] + [a for a in shadow.get("on_start", []) if a.get("do") != "clear_enemies"]),
    # her light goes out: Pip climbs up to her in the dark
    dict(type="goto", marker="hallway.ixc_lumen_wind", radius=15, checkpoint="hallway.cabinet_top", **T(
        "Her light's gone out. Find her in the dark, on top of the box", "Sa lumière s'est éteinte. Trouve-la dans le noir, en haut de la boîte"),
        on_start=[{"do": "lantern", "marker": "hallway.ixc_lumen_wind", "glow": "off"}, {"do": "mood", "mood": "cold", "time": 2.0}, say("c7_out", False)]),
    # the choice: this part is Pip's alone
    dict(type="talk", dialogue="c7_choice", on_done=[{"do": "lantern", "marker": "", "glow": "cold"}]),
    dict({k: v for k, v in wind.items() if k != "marker"}, marker="hallway.ixc_lumen_wind", checkpoint="hallway.cabinet_top",
         on_start=[{"do": "lantern", "marker": "hallway.ixc_lumen_wind", "glow": "cold"},
                   {"do": "spawn_enemy", "kind": "teddy", "marker": "hallway.patrol_3", "tag": "last", "count": 2, "name": "Dimmed teddy", "health": 0.8},
                   say("c7_hold", False)],
         on_done=[{"do": "lantern", "marker": "", "glow": "warm"}, {"do": "cutscene", "id": "c7_warm"},
                  {"do": "mood", "mood": "normal", "time": 4.0}, {"do": "clear_enemies", "tag": ""}, {"do": "wait", "time": 1.0},
                  {"do": "music", "id": "story_brave"}, {"do": "cutscene", "id": "c7_wake"}]),
    # Lumen's first warm look: Skylark flies the hall below her light, past every friend who came
    dict(type="possess", kind="plane", toy="skylark", checkpoint="hallway.cabinet_top", **T(
        "Lumen wants to see the hall in her own warm light. Fly Skylark down through it", "Lumen veut voir le couloir dans sa propre lumière chaude. Descends-y avec Alouette"),
        on_start=[{"do": "move_toy", "toy": "skylark", "marker": "hallway.cabinet_top"}, say("c7_tour")]),
    dict(type="race", kind="plane", time=70, bonus=6, radius=10,
         checkpoints=["hallway.ixc_c7climb_4", "hallway.ixc_c7climb_3", "hallway.ixc_c7climb_2", "hallway.ixc_c7climb_1", "hallway.from_bedroom"], **T(
        "Spiral down the hall, back through Clash's hoops, to Noa's door", "Descends en spirale dans le couloir, à travers les cerceaux de Clash, jusqu'à la porte de Noa"),
        fail="Too fast for her to see! Again, gently.", fail_fr="Trop vite pour qu'elle voie ! Encore, doucement.",
        on_done=[say("c7_tour_done")]),
    dict(type="unpossess", checkpoint="hallway.from_bedroom", **T("Land by Noa's door", "Atterris près de la porte de Noa")),
    dict(type="talk", dialogue="c7_mem3"),
    # epilogue: the next morning, in Noa's room
    # memory: the night's cast goes home before Noa's room loads (their kinds' rig caches go with them)
    # the night ends behind a fade: the morning's room builds while the screen is black
    dict(type="cutscene", cutscene="c7_morning", on_start=[{"do": "set_state", "id": "interact.fade", "patch": {"to": 1.0, "time": 0.8}},
                                                           {"do": "wait", "time": 0.9}, {"do": "remove_toy", "toy": "skylark"}, {"do": "remove_toy", "toy": "wobble"}, {"do": "remove_toy", "toy": "bramble"}, {"do": "remove_toy", "toy": "clash"}, {"do": "remove_toy", "toy": "brick"},
                                                           {"do": "teleport", "marker": "bedroom.ixc_pip_desk"}, {"do": "lantern", "marker": "bedroom.ixc_lantern_home", "glow": "warm"},
                                                           {"do": "set_state", "id": "interact.fade", "patch": {"to": 0.0, "time": 1.6}}],
         on_done=[]),
    {"type": "chapter_end", "on_done": [{"do": "chapter_end", "title": "THE END", "title_fr": "FIN", "subtitle": "Thank you for playing", "subtitle_fr": "Merci d'avoir joué"}]},
]}
# readability (milestone P): the cabinet-top fights face out over the hall; the climb restarts on the floor
# in front of the shoe rack, not inside it
for o in key["objectives"]:
    if o.get("checkpoint") == "hallway.cabinet_top":
        o["checkpoint"] = "hallway.ixc_cab_watch"
    if o.get("checkpoint") == "hallway.shoe_rack":
        o["checkpoint"] = "hallway.ixc_hclimb_1"
    for a in o.get("on_done", []):
        if a.get("do") == "teleport" and a.get("marker") == "hallway.cabinet_top":
            a["marker"] = "hallway.ixc_cab_watch"
c7["quests"] = [key]
# French polish on a kept line (milestone P)
for _dk in d7:
    for ln in d7[_dk].get("lines", []):
        ln["fr"] = ln["fr"].replace("l'a écrit de nouveau", "l'a réécrit")
# free play after THE END (story engine S11, chapters/postgame.json first, then this on top, every load):
# the morning after, Lumen at home by Noa's bed, Pip at Noa's desk
c7["post_game"] = {"setup": [{"do": "lantern", "marker": "bedroom.ixc_lantern_home", "glow": "warm"},
                             {"do": "unlock", "id": "hallway.door_living_room"}, {"do": "set_state", "id": "hallway.door_living_room", "patch": {"open": True}},
                             {"do": "unlock", "id": "hallway.lantern"}],
                   "time_of_day": "morning", "start": "bedroom.ixc_pip_desk"}
# the moon book has its own id (ch.1 pulls bedroom.book_2 for the Sergeant's map); objects ch.7 opens start shut
c7["setup"] = [a for a in c7.get("setup", []) if not (a.get("do") == "set_state" and a.get("id") in ("bedroom.book_6", "hallway.coat_pocket", "hallway.cabinet_1"))] + [
    {"do": "set_state", "id": "bedroom.book_6", "patch": {"pulled": False, "open": False}},
    {"do": "set_state", "id": "hallway.coat_pocket", "patch": {"open": False}},
    {"do": "set_state", "id": "hallway.cabinet_1", "patch": {"open": False}}]
# Clash joins for the climb (one more toy kind: the Low budget allows it since milestone J)
c7["toys"] = [t for t in c7.get("toys", []) if t.get("id") not in ("clash", "brick")] + [
    {"id": "clash", "type": "monkey", "name": "Clash", "marker": "hallway.shoe_rack"},
    {"id": "brick", "type": "tank", "name": "Brick", "marker": "hallway.from_living"}]
c7["spots"] = [{"id": "hallway.radiator_climb", "pos": [-24, 0, -26], "verb": "use", "prompt": "Climb the radiator pipe", "prompt_fr": "Grimper le long du tuyau",
                "requires": ["monkey"], "reach": 7.0}]
c7["on_interact"] = dict(c7.get("on_interact", {}), **{"hallway.radiator_climb": [{"do": "climb", "marker": "hallway.radiator_top"}]})
c7["stub_spots"] = [sp for sp in c7.get("stub_spots", []) if sp.get("id") != "hallway.lantern"]
c7["cutscenes"] = {
    # hallway-local: Lumen on the STORAGE box at (-59, 83, -24.5), Pip below on the cabinet top (-47, 70); the
    # hall is 160 x 92 x 64. Shot lengths fit the lines (the box types ~42 chars/s, then holds 1.4 s + 0.045 s/char)
    "c7_warm": [
        {"room": "hallway", "from": [-70, 90.5, -29], "to": [-67, 90.5, -29.5], "look": [-59, 87, -24.5], "dur": 30.0, "dialogue": "c7_wind"},
    ],
    "c7_wake": [
        {"room": "hallway", "from": [-67, 90.5, -29.5], "to": [-66, 91, -30], "look": [-59, 87, -24.5], "dur": 9.0, "dialogue": "c7_wake_1"},
        {"room": "hallway", "from": [-10, 16, 14], "to": [-24, 12, 10], "look": "hallway.runner_rug", "dur": 11.0, "dialogue": "c7_wake_2"},
    ],
    # bedroom-local: the lantern home at (-28, 0, 47) by the head of the bed; Noa's desk at (38, 28, -43)
    "c7_morning": [
        {"room": "bedroom", "from": [-36, 40, 8], "to": [-42, 34, 14], "look": [-53, 24, 30], "dur": 8.0, "dialogue": "c7_morning_1"},
        {"room": "bedroom", "from": [30, 33, -24], "to": [30, 32, -26.5], "look": "hero", "dur": 42.0, "dialogue": "c7_epilogue"},
    ],
}

d7.update({
    "c7_clash": {"mode": "scene", "lines": [
        L("clash", "Pip! Pip. I was the first one she dimmed. I scared everybody. I clanged at the baby.", "Pip ! Pip. J'ai été le premier qu'elle a éteint. J'ai fait peur à tout le monde. J'ai fait clang sur le bébé."),
        L("clash", "Let me do one useful thing tonight. Soldiers can't climb pipes. Monkeys can. ...Quietly. I taped my cymbals.", "Laisse-moi faire une chose utile ce soir. Les soldats ne grimpent pas aux tuyaux. Les singes, si. ... Sans bruit. J'ai scotché mes cymbales.")]},
    "c7_ram": {"mode": "radio", "lines": [
        L("brick", "A pile of Dimmed at the foot of the cabinet. Somebody stacked them like sandbags. In, Private. I came out of retirement for this.", "Un tas d'assombris au pied du buffet. Quelqu'un les a empilés comme des sacs de sable. Monte, soldat. Je suis sorti de ma retraite pour ça.")]},
    "c7_ram_done": {"mode": "radio", "lines": [
        L("brick", "Path's clear. From here it's up, and tanks don't do up. ...Bring her back warm, Private. That's an order from a lower rank.", "Le passage est libre. À partir d'ici, ça monte, et les chars ne montent pas. ... Ramène-la au chaud, soldat. C'est un ordre d'un grade inférieur.")]},
    "c7_book": {"mode": "scene", "lines": [
        L("pip", "'The Moon Who Was Afraid of the Dark.' The cover's held on with tape. Inside, in big wobbly letters: INÈS. And under it, in smaller ones: NOA.", "« La lune qui avait peur du noir. » La couverture tient avec du scotch. Dedans, en grosses lettres tremblées : INÈS. Et en dessous, plus petit : NOA."),
        L("bramble", "Inès read it to her every night for a year. The moon in the story hides behind the clouds because she thinks nobody needs her. Then a little girl calls her name.", "Inès le lui a lu tous les soirs pendant un an. La lune de l'histoire se cache derrière les nuages parce qu'elle croit que personne n'a besoin d'elle. Et puis une petite fille l'appelle par son nom."),
        L("pip", "How does it end?", "Ça finit comment ?"),
        L("bramble", "The last page is torn out. Noa tore it when she was two. Nobody's sure any more. Mmm. Maybe that's tonight's job.", "La dernière page est déchirée. Noa l'a arrachée à deux ans. Plus personne n'est sûr. Mmm. C'est peut-être le travail de ce soir.")]},
    "c7_goodnight": {"mode": "scene", "lines": [
        L("pip", "Goodnight, Noa. You were eight all day. You did it very well.", "Bonne nuit, Noa. Tu as eu huit ans toute la journée. Tu l'as très bien fait."),
        L("pip", "I'm going to get your moon. She's scared, that's all. Scared isn't bad. You taught me that: you look under the bed, then you say hello.", "Je vais chercher ta lune. Elle a peur, c'est tout. Avoir peur, ce n'est pas être méchant. C'est toi qui me l'as appris : tu regardes sous le lit, et puis tu dis bonjour."),
        L("skylark", "She's smiling in her sleep. That counts as permission. Let's go.", "Elle sourit en dormant. Ça compte comme une permission. On y va.")]},
    "c7_search": {"mode": "radio", "lines": [
        L("bramble", "Bramble to Pip. Before you cross, the hall has things in it the Dimmed don't know about. Grown-up things. Warm things. Over.", "Bramble à Pip. Avant de traverser, le couloir cache des choses que les assombris ne connaissent pas. Des choses de grands. Des choses chaudes. Terminé.")]},
    "c7_valve": {"mode": "radio", "lines": [
        L("clash", "Pipes clanking! That's warm going up! Nothing cold will sit on that radiator now. Clash climbs it in four seconds. Three, if you clap.", "Les tuyaux cognent ! C'est le chaud qui monte ! Rien de froid ne restera sur ce radiateur. Clash le grimpe en quatre secondes. Trois, si tu applaudis.")]},
    "c7_pocket": {"mode": "scene", "lines": [
        L("pip", "Noa's raincoat. In the pocket: a conker, a bus ticket, and a little brass key. Too small for a door.", "L'imperméable de Noa. Dans la poche : un marron, un ticket de bus, et une petite clé en laiton. Trop petite pour une porte."),
        L("bramble", "That's a spare. Lumen's spare winding key. Grandpa gave it to Inès, and Inès gave it to Noa, and Noa put it in a pocket and forgot it. Like you do with things you're sure you'll always have.", "C'est un double. La clé de secours de Lumen. Papi l'a donnée à Inès, Inès l'a donnée à Noa, et Noa l'a mise dans une poche et l'a oubliée. Comme on fait avec les choses qu'on est sûr de toujours avoir."),
        L("pip", "Then she was never meant to stay up there. Somebody always had the key.", "Alors elle n'a jamais été censée rester là-haut. Quelqu'un avait toujours la clé.")]},
    "c7_receipt": {"mode": "scene", "lines": [
        L("pip", "Screwdrivers. String. And a yellow card, folded in four: 'Moon lamp. Repaired, 1987. Repaired, 1995. Repaired, 2009. Not for the bin. J.'", "Des tournevis. De la ficelle. Et une carte jaune, pliée en quatre : « Lampe lune. Réparée, 1987. Réparée, 1995. Réparée, 2009. Pas pour la poubelle. J. »"),
        L("wobble", "Three times mended. Like my shield. A thing that's been mended three times is not old, Private. It's loved on purpose.", "Réparée trois fois. Comme mon bouclier. Une chose réparée trois fois n'est pas vieille, soldat. Elle est aimée exprès.")]},
    "c7_tour": {"mode": "scene", "lines": [
        L("lumen_named", "The hall. I haven't seen it in... I don't know. Up here, time is just dust. Is it still the same red rug?", "Le couloir. Je ne l'ai pas vu depuis... je ne sais pas. Ici, le temps, c'est juste de la poussière. C'est toujours le même tapis rouge ?"),
        L("skylark", "Climb aboard, Pip. Let's show her. Slowly. A moon should see everything, slowly.", "Monte, Pip. On lui montre. Doucement. Une lune doit tout voir, doucement.")]},
    "c7_tour_done": {"mode": "scene", "lines": [
        L("lumen_named", "The rug is the same. The coats are new. And the toys on the floor, waking up. They are all looking at me, and none of them are afraid.", "Le tapis est le même. Les manteaux sont nouveaux. Et les jouets par terre, qui se réveillent. Ils me regardent tous, et aucun n'a peur."),
        L("skylark", "That's what it looks like from the outside, Lumen. From up high. I've only just found out, too.", "C'est à ça que ça ressemble, vu de dehors, Lumen. De là-haut. Moi aussi, je viens juste de le découvrir.")]},
    "c7_mem3": {"mode": "scene", "lines": [
        L("lumen_named", "Little soldier. When Inès went away to school, she wrote me a letter. A real one, with a stamp. Jules read it to me, because lamps can't read.", "Petit soldat. Quand Inès est partie en pension, elle m'a écrit une lettre. Une vraie, avec un timbre. Jules me l'a lue, parce que les lampes ne savent pas lire."),
        L("lumen_named", "'Dear Moon. I am not scared at night any more. Please look after the next one.' I thought it meant goodbye. I put myself in the box so I wouldn't have to hear it again.", "« Chère Lune. Je n'ai plus peur la nuit. S'il te plaît, occupe-toi du prochain. » J'ai cru que ça voulait dire adieu. Je me suis mise dans la boîte pour ne plus l'entendre."),
        L("pip", "It wasn't goodbye. It was a job. The next one is asleep in there, with your book on her shelf.", "Ce n'était pas un adieu. C'était un travail. La prochaine dort là-dedans, avec ton livre sur son étagère."),
        L("lumen_named", "...Then I had better be there when she wakes up.", "... Alors je ferais bien d'être là quand elle se réveillera.")]},
    "c7_mem1": {"mode": "scene", "lines": [
        L("lumen_named", "Do you know the first night? A storm. Inès was eight. Every flash, she counted, like her father taught her. She got to three and hid under the blanket.", "Tu connais la première nuit ? Un orage. Inès avait huit ans. À chaque éclair, elle comptait, comme son père lui avait appris. Elle arrivait à trois et se cachait sous la couverture."),
        L("lumen_named", "Jules wound me and set me by her bed, and she came out from under the blanket. Just her eyes. Then her nose. Then all of her.", "Jules m'a remontée et posée près de son lit, et elle est sortie de sous la couverture. Juste les yeux. Puis le nez. Puis tout entière."),
        L("pip", "You kept her brave.", "Tu l'as rendue courageuse."),
        L("lumen_named", "I kept her company. It is not the same thing. It took me forty years to learn that.", "Je lui ai tenu compagnie. Ce n'est pas la même chose. Il m'a fallu quarante ans pour l'apprendre.")]},
    "c7_mem2": {"mode": "scene", "lines": [
        L("lumen_named", "Do you know what STORAGE means, little soldier? It means 'later'. And 'later' is a place where nobody ever goes.", "Tu sais ce que veut dire RANGEMENT, petit soldat ? Ça veut dire « plus tard ». Et « plus tard », c'est un endroit où personne ne va jamais."),
        L("lumen_named", "I have heard the boxes up here. The roller skates. The cot. The tape player. Nobody winds them. Nobody even remembers they ran.", "J'ai entendu les boîtes, là-haut. Les patins à roulettes. Le berceau. Le lecteur de cassettes. Personne ne les remonte. Personne ne se souvient même qu'ils marchaient."),
        L("pip", "Noa drew you. Last week. 'MY MOON.' In crayon. She coloured you yellow so hard she broke the crayon.", "Noa t'a dessinée. La semaine dernière. « MA LUNE ». Au crayon. Elle t'a coloriée en jaune si fort qu'elle a cassé le crayon."),
        L("lumen_named", "...Then why does it still feel like going dark?", "... Alors pourquoi ai-je encore l'impression de m'éteindre ?")]},
    "c7_boxes": {"mode": "scene", "lines": [
        L("pip", "Boxes. 'INES - SKATES.' 'BABY - COT.' 'JULES - TOOLS - DO NOT THROW AWAY', underlined three times.", "Des boîtes. « INÈS - PATINS. » « BÉBÉ - BERCEAU. » « JULES - OUTILS - NE PAS JETER », souligné trois fois."),
        L("pip", "Nobody throws anything away in this family. They just put it up high, where it's safe and a bit sad.", "Personne ne jette rien dans cette famille. Ils mettent juste les choses en hauteur, là où c'est à l'abri et un peu triste."),
        L("bramble", "Bramble to Pip. Then she was never going in the bin. Tell her that. Over.", "Bramble à Pip. Alors elle n'allait jamais finir à la poubelle. Dis-lui ça. Terminé.")]},
    "c7_gather": {"mode": "scene", "lines": [
        L("wobble", "Before we climb: a knight's custom. Everyone says why they came. I came because a princess knighted me with a spoon and I never thanked her.", "Avant l'escalade : une coutume de chevalier. Chacun dit pourquoi il est venu. Moi, parce qu'une princesse m'a adoubé avec une cuillère et que je ne l'ai jamais remerciée."),
        L("skylark", "I came because you let me fly when everyone else said a toy plane was for shelves.", "Je suis venu parce que tu m'as laissé voler quand tout le monde disait qu'un avion jouet, c'était pour les étagères."),
        L("bramble", "I came because you lent me a spark on the first morning and never asked for it back. ...And because somebody has to say 'over'.", "Je suis venu parce que tu m'as prêté une lueur le premier matin et que tu ne me l'as jamais redemandée. ... Et parce qu'il faut quelqu'un pour dire « terminé »."),
        L("pip", "I came because Noa wrote BRAVE on me before she could spell it right. It said BRAV for a year.", "Je suis venu parce que Noa a écrit BRAVE sur moi avant de savoir l'écrire. Il y a eu BRAV pendant un an.")]},
    "c7_ambush": {"mode": "radio", "lines": [
        L("bramble", "Pip, behind you! They followed the light from Noa's lamp! Don't let them in there!", "Pip, derrière toi ! Ils ont suivi la lumière de la lampe de Noa ! Ne les laisse pas entrer !")]},
    "c7_door_held": {"mode": "radio", "lines": [
        L("wobble", "The princess sleeps on! Not one of them crossed the threshold. I shall tell this story at every party until the end of time.", "La princesse dort toujours ! Pas un n'a franchi le seuil. Je raconterai cette histoire à chaque fête jusqu'à la fin des temps.")]},
    "c7_noa": {"mode": "scene", "lines": [
        L("pip", "She's asleep. Projector stars all over the ceiling, going round and round.", "Elle dort. Les étoiles du projecteur partout au plafond, qui tournent, tournent."),
        L("bramble", "Bramble to Pip. She tried to stay awake for the stars. She lasted until the third time round. Over.", "Bramble à Pip. Elle a essayé de rester éveillée pour les étoiles. Elle a tenu jusqu'au troisième tour. Terminé.")]},
    "c7_socket": {"mode": "scene", "lines": [
        L("pip", "The moon socket. Still empty. There's a little worn patch on the wall where the lantern's warmth used to be.", "La prise de la lune. Toujours vide. Il y a une petite tache usée sur le mur, là où était la chaleur de la lanterne."),
        L("pip", "Eight years she had it. Her mum had it before that. Forty years of nights in this one spot.", "Huit ans qu'elle l'avait. Sa maman l'avait avant. Quarante ans de nuits à cet endroit précis.")]},
    "c7_clock": {"mode": "scene", "lines": [
        L("pip", "Turn, turn, turn... It fights back a bit at the end. That's how you know it's full.", "Tourne, tourne, tourne... Il résiste un peu à la fin. C'est comme ça qu'on sait qu'il est plein."),
        L("bramble", "Grandpa Jules taught Noa that. 'Gently, and stop when it pushes back.' She was five. She wound everything for a month. Even the oven timer.", "Papi Jules lui a appris ça. « Doucement, et arrête quand ça résiste. » Elle avait cinq ans. Elle a tout remonté pendant un mois. Même le minuteur du four."),
        L("pip", "Gently, and stop when it pushes back. Got it.", "Doucement, et arrête quand ça résiste. Compris.")]},
    "c7_lamp": {"mode": "radio", "lines": [
        L("bramble", "Good. If tonight goes wrong, at least she won't wake up in the dark. Now go. Over.", "Bien. Si ce soir tourne mal, au moins elle ne se réveillera pas dans le noir. Maintenant, vas-y. Terminé.")]},
    "c7_out": {"mode": "radio", "lines": [
        L("lumen_named", "...", "..."),
        L("bramble", "Pip, the blue's gone out up there. All of it. Is she... is she still...", "Pip, le bleu s'est éteint là-haut. Tout. Est-ce qu'elle... est-ce qu'elle est encore..."),
        L("pip", "I can hear the spring. Barely. Tick... tick. I'm going up.", "J'entends le ressort. À peine. Tic... tic. Je monte.")]},
    "c7_guard": {"mode": "radio", "lines": [
        L("skylark", "That's... that's a plane like me. Dimmed. Circling the radiator like it's guarding a nest.", "C'est... c'est un avion comme moi. Assombri. Il tourne autour du radiateur comme s'il gardait un nid."),
        L("pip", "Then I'll be gentle. Wake it, don't break it.", "Alors je serai doux. Le réveiller, pas le casser.")]},
    "c7_guard_done": {"mode": "radio", "lines": [
        L("skylark", "It's asleep. It'll wake up as itself tomorrow. ...Like me, once.", "Il dort. Il se réveillera lui-même demain. ... Comme moi, une fois.")]},
    "c7_goodbye": {"mode": "scene", "lines": [
        L("bramble", "I can't climb that, Pip. Too heavy. Too sleepy. I'll hold the bottom. That's what I'm good at.", "Je ne peux pas grimper ça, Pip. Trop lourd. Trop endormi. Je tiens le bas. C'est ce que je fais de mieux."),
        L("pip", "Bramble... if my spark runs out up there...", "Bramble... si ma lueur s'éteint là-haut..."),
        L("bramble", "Then I'll be right here when you wake up. Like the first morning. You lent me a spark then. I kept a sliver. Here. Take it back for the climb.", "Alors je serai juste là quand tu te réveilleras. Comme le premier matin. Tu m'avais prêté une lueur. J'en ai gardé un éclat. Tiens. Reprends-le pour l'escalade."),
        L("pip", "No. Keep it. Somebody has to say 'over' when I get back.", "Non. Garde-le. Il faut quelqu'un pour dire « terminé » quand je reviendrai."),
        L("bramble", "...Over, then. Go.", "... Terminé, alors. Vas-y.")]},
    "c7_dark": {"mode": "radio", "lines": [
        L("bramble", "Light's off. Remember Hush: the dark isn't a thing that comes in. It's the hall with its eyes shut. Over.", "Lumière éteinte. Souviens-toi de Chut : le noir, ce n'est pas quelque chose qui entre. C'est le couloir qui ferme les yeux. Terminé.")]},
    "c7_radiator": {"mode": "radio", "lines": [
        L("skylark", "Nice climbing! I'm coming to you. Hold on to something that isn't hot.", "Belle escalade ! J'arrive. Accroche-toi à quelque chose qui ne brûle pas.")]},
    "c7_shield": {"mode": "radio", "lines": [
        L("wobble", "I have never been this high! I am not afraid. My base is merely expressing itself. Take the shield, Private!", "Je n'ai jamais été aussi haut ! Je n'ai pas peur. Mon socle s'exprime, c'est tout. Prends le bouclier, soldat !")]},
    "c7_beams": {"mode": "radio", "lines": [
        L("lumen_named", "You bring a tin plate against forty years of light?", "Tu m'opposes une assiette en fer-blanc contre quarante ans de lumière ?"),
        L("wobble", "It is POLISHED tin, madam.", "C'est du fer-blanc POLI, madame.")]},
    "c7_line": {"mode": "radio", "lines": [
        L("bramble", "They're climbing the cabinet! Wobble, Skylark, Brick, everyone: down here with me! Pip, you stay up there!", "Ils escaladent le buffet ! Bancal, Alouette, Brique, tout le monde : avec moi en bas ! Pip, toi, tu restes là-haut !")]},
    "c7_choice": {"mode": "scene", "lines": [
        L("lumen_named", "Listen to me, little soldier. You can still climb down. Keep your spark. Go back to the toybox and be brave for years.", "Écoute-moi, petit soldat. Tu peux encore redescendre. Garde ta lueur. Retourne dans le coffre et sois courageux pendant des années."),
        L("pip", "Brave isn't something I keep. Noa wrote it on me. It's for using.", "Courageux, ce n'est pas quelque chose qu'on garde. Noa l'a écrit sur moi. C'est fait pour servir."),
        L("bramble", "Pip... I can see what you're going to do. ...Go on. We've got the bottom of the cabinet. Over.", "Pip... je vois ce que tu vas faire. ... Vas-y. On tient le bas du buffet. Terminé.")]},
    "c7_hold": {"mode": "radio", "lines": [
        L("wobble", "Two more climbing! Hold the key, Private, we shall handle the stairs. The cabinet. The stairs of the cabinet.", "Encore deux qui grimpent ! Tiens la clé, soldat, on s'occupe de l'escalier. Du buffet. De l'escalier du buffet.")]},
    "c7_wake_1": {"mode": "radio", "lines": [
        L("lumen_named", "Warm. Warm all the way through. Like the night Jules first wound me, and Inès was eight, and afraid.", "Chaud. Chaud jusqu'au cœur. Comme la nuit où Jules m'a remontée la première fois, et qu'Inès avait huit ans, et peur.")]},
    "c7_wake_2": {"mode": "radio", "lines": [
        L("clash", "...Clang? I'm me. I'm me again! CLANG!", "... Clang ? Je suis moi. Je suis redevenu moi ! CLANG !"),
        L("bramble", "Everyone's waking up. Softly. Like a Sunday. Pip? Pip, answer me. Over.", "Tout le monde se réveille. Doucement. Comme un dimanche. Pip ? Pip, réponds-moi. Terminé.")]},
    "c7_morning_1": {"mode": "radio", "lines": [
        L("bramble", "Morning. The lantern's on Noa's bed, glowing gold. She fell asleep holding it, and it never went dark once.", "Le matin. La lanterne est sur le lit de Noa, elle brille, dorée. Noa s'est endormie en la tenant, et elle ne s'est pas éteinte une seule fois.")]},
})

for k in ("c7_ready", "c7_wind"):
    pass  # kept as written by the story lane

save(os.path.join(CH, "ch6.json"), c6)
save(os.path.join(CH, "ch7.json"), c7)
import sys as _sys
_sys.path.insert(0, os.path.dirname(__file__))
from dlg_util import keep_splits, split_long
for _n, _d in (("ch6.json", d6), ("ch7.json", d7)):
    keep_splits(_d, load(os.path.join(DLG, _n)))  # the story lane's line splits survive a rebuild
    split_long(_d)
save(os.path.join(DLG, "ch6.json"), d6)
save(os.path.join(DLG, "ch7.json"), d7)
print("ch6 objectives", len(morning["objectives"]), "ch7 objectives", len(key["objectives"]))
