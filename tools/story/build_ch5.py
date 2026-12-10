"""Chapter 5 "Lights Out" (interact lane owns it since milestone M): writes assets/story/chapters/ch5.json and
assets/story/dialogue/ch5.json from the story lane's S8 version (tools/story/base/ch5_s8*.json, kept as the
base so the script can be re-run) plus the beats added here. Run: python tools/story/build_ch5.py
"""
import copy, json, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
CH = os.path.join(ROOT, "assets", "story", "chapters")
DLG = os.path.join(ROOT, "assets", "story", "dialogue")
BASE = os.path.join(os.path.dirname(__file__), "base")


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


c5 = load(os.path.join(BASE, "ch5_s8.json"))
d5 = load(os.path.join(BASE, "ch5_s8_dialogue.json"))
Q = {q["id"]: q for q in c5["quests"]}
night = Q["c5_night"]
# the hall light is on at the start whatever ch.4 left (the first lesson is switching it off)
c5["setup"] = [a for a in c5.get("setup", []) if a.get("id") not in ("hallway.light_switch", "bathroom.light_switch")] + [
    {"do": "set_state", "id": "hallway.light_switch", "patch": {"on": True}},
    # Friday night: the bathroom's light is off (the drum glows by the night-light and the moon)
    {"do": "set_state", "id": "bathroom.light_switch", "patch": {"on": False}}]
base = copy.deepcopy(night["objectives"])


def ob(i):
    return copy.deepcopy(base[i])


# hallway-local (160 x 92 x 64, x -80..80, z -32..32): Sam's sleepy walk to the kitchen and back, the cat's
# loop by the kitchen door later, and the places a toy can freeze out of sight
night["markers"] = {
    "hallway.sam_1": [-60, 0, 2], "hallway.sam_2": [8, 0, 12], "hallway.sam_3": [62, 0, 2], "hallway.sam_4": [8, 0, -12],
    "hallway.cat_1": [26, 0, -12], "hallway.cat_2": [52, 0, -14], "hallway.cat_3": [52, 0, 8], "hallway.cat_4": [26, 0, 8],
    "hallway.hide_shoes": [0, 0, 24], "hallway.hide_table": [36, 0, 22], "hallway.hide_radiator": [-8, 0, -24],
    "hallway.hide_coat": [52, 0, 24], "hallway.hide_cabinet": [-50, 0, -12],
}
HIDES = ["hallway.hide_shoes", "hallway.hide_table", "hallway.hide_radiator", "hallway.hide_coat", "hallway.hide_cabinet"]

o_switch = ob(2)
o_switch["on_done"] = [{"do": "flag", "flag": "lights_off"}, say("c5_dark", False)]
o_rack = ob(3)
o_kdoor = ob(4)
o_kdoor["checkpoint"] = "hallway.coat_stand"
o_vent = ob(5)
o_vent.pop("on_start", None)
o_washer = ob(8)
o_washer["on_done"] = [a for a in o_washer["on_done"] if a.get("do") != "dialogue"]
o_washer["on_done"].insert(2, say("c5_drum"))
o_washer["on_done"].insert(3, say("c5_cycle"))
o_survive = ob(9)
o_survive.update(time=40, waves=[
    {"at": 10, "do": [say("c5_spin", False)]},
    {"at": 14, "kind": "dino", "marker": "bathroom.vent", "tag": "cycle", "count": 1, "name": "Dimmed dino", "health": 0.8},
    {"at": 26, "do": [say("c5_spin2", False)]},
    {"at": 28, "kind": "robot", "marker": "bathroom.door", "tag": "cycle", "count": 1, "name": "Dimmed robot", "health": 0.8}])
o_survive.update(T("Keep them off the machine until the cycle stops", "Éloigne-les de la machine jusqu'à la fin du cycle"))

night["objectives"] = [
    ob(0), ob(1), o_switch,
    o_rack,
    # Hush's first lesson: freeze. Sam gets up for a glass of water and shuffles down the hall
    dict(type="evade", hazard="sam", marker="hallway.coat_stand", radius=9, hides=HIDES, hide_radius=8, checkpoint="hallway.hide_rack", **T(
        "Footsteps! Sam is up. Freeze in cover (shoes, hall table, radiator, coats) and reach the coat stand",
        "Des pas ! Sam est levé. Fige-toi à couvert (chaussures, table du couloir, radiateur, manteaux) et rejoins le portemanteau"),
        on_start=[say("c5_lesson1"), {"do": "hazard", "id": "sam", "look": "slippers", "path": ["hallway.sam_1", "hallway.sam_2", "hallway.sam_3", "hallway.sam_4"],
                                       "speed": 9, "radius": 10, "pause": 3.0}],
        on_done=[{"do": "hazard_stop", "id": "sam"}, say("c5_sam_done", False)]),
    o_kdoor,
    # lesson two: make your own night. Then the kitchen patrol, in the dark
    dict(type="state", target="kitchen.light_switch", key="on", op="==", value=False, checkpoint="kitchen.door", **T(
        "Sam left the kitchen light on. Make your own night: switch it off", "Sam a laissé la lumière de la cuisine allumée. Fabrique ta nuit : éteins-la"),
        on_start=[{"do": "set_state", "id": "kitchen.light_switch", "patch": {"on": True}}, {"do": "clear_enemies", "tag": "patrol"}, say("c5_lesson2")],
        on_done=[say("c5_kdark", False)]),
    dict(type="stealth", tag="kpatrol", detect=13, marker="kitchen.vent", radius=8, checkpoint="kitchen.door", **T(
        "Two Dimmed by the table. Get behind the pet bowls without being seen", "Deux assombris près de la table. Glisse-toi derrière les gamelles sans être vu"),
        fail="Spotted! Back to the kitchen door.", fail_fr="Repéré ! Retour à la porte de la cuisine.",
        on_start=[{"do": "spawn_enemy", "kind": "robot", "marker": "kitchen.table_floor", "tag": "kpatrol", "name": "Dimmed robot", "health": 1.0},
                  {"do": "spawn_enemy", "kind": "knight", "marker": "kitchen.fridge_front", "tag": "kpatrol", "name": "Dimmed knight", "health": 1.0}],
        on_done=[say("c5_vent_hint")]),
    o_vent,
    dict(ob(6), on_done=[{"do": "clear_enemies", "tag": "kpatrol"}]),
    ob(7),
    # the rescue: Bramble in the drum, round and round, behind the glass
    o_washer, o_survive, ob(10), ob(11), ob(12),
    dict(type="talk", dialogue="c5_why"),
    # Bramble is too big for the duct: he walks out by the door, with Pip's spark in him, past the cat
    dict(type="goto", marker="hallway.from_bathroom", radius=9, kind="teddy", checkpoint="bathroom.washer", **T(
        "Walk Bramble out by the bathroom door. Slowly, like a bear", "Fais sortir Bramble par la porte de la salle de bain. Doucement, comme un ours"),
        on_start=[{"do": "unlock", "id": "hallway.door_bathroom"}, {"do": "set_state", "id": "hallway.door_bathroom", "patch": {"open": True}}, say("c5_out")]),
    dict(type="evade", hazard="cat", marker="hallway.from_kitchen", radius=9, kind="teddy", hides=HIDES, hide_radius=8, checkpoint="hallway.from_bathroom", **T(
        "Biscotte is back, circling the kitchen door. Freeze when she looks, and get Bramble to the kitchen",
        "Biscotte est revenue, elle tourne devant la porte de la cuisine. Fige-toi quand elle regarde, et emmène Bramble à la cuisine"),
        on_start=[say("c5_cat2"), {"do": "hazard", "id": "cat", "look": "cat", "path": ["hallway.cat_1", "hallway.cat_2", "hallway.cat_3", "hallway.cat_4"],
                                    "speed": 11, "radius": 11, "pause": 2.5}],
        on_done=[{"do": "hazard_stop", "id": "cat"}, say("c5_cat2_done")]),
    dict(ob(13), **T("Let Bramble rest by the fridge", "Laisse Bramble se reposer près du frigo")),
    # the first moon: Hush knows the cupboard where Grandpa's jam jar lives
    # a state, not an "open" verb: the cupboard holds the story lane's jam-jar find, a player may have left it open
    dict(type="state", target="kitchen.cupboard_4", key="open", op="==", value=True, marker="kitchen.door", checkpoint="kitchen.door", **T(
        "Hush is pointing at a cupboard. He wants you to see something", "Chut montre un placard. Il veut te montrer quelque chose"),
        on_start=[say("c5_jar_hint", False)], on_done=[say("c5_jar_story")]),
    # one small warm light for a friend, and what it costs
    dict(type="state", target="kitchen.oven_light", key="on", op="==", value=True, marker="kitchen.fridge_front", checkpoint="kitchen.door", **T(
        "Bramble is shivering. The oven light is warm: just for a minute", "Bramble grelotte. La lumière du four est chaude : juste une minute"),
        on_start=[say("c5_shiver", False)], on_done=[say("c5_oven")]),
    # lesson three: the low road. Hush takes Pip out through the cat flap, past a second patrol
    dict(type="possess", kind="ninja", toy="hush", checkpoint="kitchen.door", **T(
        "Hush has been waiting by the vent. Ride him", "Chut attendait près de la grille. Prends son contrôle"),
        on_start=[{"do": "move_toy", "toy": "hush", "marker": "kitchen.vent"}, say("c5_lesson3")]),
    dict(type="stealth", tag="kpatrol2", detect=13, marker="kitchen.cat_flap", radius=8, checkpoint="kitchen.door", **T(
        "The low road: the cat flap, past the patrol at the table", "Le chemin du bas : la chatière, en passant la patrouille de la table"),
        fail="Spotted! Back to the kitchen door.", fail_fr="Repéré ! Retour à la porte de la cuisine.",
        on_start=[{"do": "spawn_enemy", "kind": "robot", "marker": "kitchen.table_floor", "tag": "kpatrol2", "name": "Dimmed robot", "health": 1.0},
                  {"do": "spawn_enemy", "kind": "dino", "marker": "kitchen.fridge_front", "tag": "kpatrol2", "name": "Dimmed dino", "health": 1.0}]),
    dict(ob(15), on_done=[{"do": "clear_enemies", "tag": "kpatrol2"}, {"do": "move_toy", "toy": "bramble", "marker": "living_room.cat_flap"}, say("c5_end")]),
    dict(type="unpossess", **T("Hop off Hush", "Descends de Chut")),
]

# the living room: the embers, then lesson four (the lamp), then the cat
vig = Q["c5_vigil"]
vig["objectives"] = vig["objectives"] + [
    dict(type="state", target="living_room.lamp", key="on", op="==", value=False, **T(
        "The fire is enough light for friends. Switch the big lamp off", "Le feu suffit comme lumière pour les amis. Éteins la grande lampe"),
        on_start=[{"do": "set_state", "id": "living_room.lamp", "patch": {"on": True}}, say("c5_lesson4")],
        on_done=[say("c5_lamp_off", False)]),
]
cat = Q["c5_cat"]
cat_ev = cat["objectives"][1]
cat["objectives"] = [cat["objectives"][0],
    # lesson five: use what she loves. The TV, sound off, the aquarium channel
    dict(type="evade", hazard="cat", marker="living_room.coffee_table", radius=10, hides=cat_ev["hides"], hide_radius=cat_ev.get("hide_radius", 9),
         checkpoint="living_room.hearth", **T(
        "The remote is on the coffee table, in the middle of her circle. Freeze by the sofa, the armchair or the piano when she turns",
        "La télécommande est sur la table basse, au milieu de son cercle. Fige-toi près du canapé, du fauteuil ou du piano quand elle se retourne"),
        on_start=[say("c5_lesson5")]),
    dict(type="state", target="living_room.tv", key="on", op="==", value=True, marker="living_room.coffee_table", **T(
        "TV on, sound off. Cats can't resist the fish", "Télé allumée, sans le son. Les chats ne résistent pas aux poissons"),
        on_start=[{"do": "set_state", "id": "living_room.tv", "patch": {"on": False, "volume": 0, "channel": 2}}],
        on_done=[{"do": "hazard", "id": "cat", "look": "cat", "path": ["living_room.tv_front", "living_room.cat_tv"], "speed": 6, "radius": 9, "pause": 6.0},
                 say("c5_fish", False)]),
    dict(cat_ev, **T("To the window, while she watches the fish", "Jusqu'à la fenêtre, pendant qu'elle regarde les poissons")),
]
cat["markers"] = dict(cat.get("markers", {}), **{"living_room.cat_tv": [76, 0, 6]})

# the moon window: before the end, the patrol follows; Hush's last lesson, and his first sentence
moon = Q["c5_moon"]
# the lamp stays off (lesson four) even on a save resumed here
NIGHT_LR = [{"do": "set_state", "id": "living_room.lamp", "patch": {"on": False}}, {"do": "set_state", "id": "living_room.fireplace", "patch": {"on": True}}]
moon["on_start"] = moon.get("on_start", []) + NIGHT_LR
cat["on_start"] = [a for a in cat.get("on_start", []) if a.get("id") not in ("living_room.lamp", "living_room.fireplace")] + NIGHT_LR
mo = moon["objectives"]
end_i = next(i for i, o in enumerate(mo) if o["type"] == "unpossess")
moon["objectives"] = mo[:end_i] + [
    dict(type="defeat", tag="c5_last", kind="ninja", checkpoint="living_room.window_sill", **T(
        "The patrol followed you through the cat flap. Drop on them from the dark", "La patrouille vous a suivis par la chatière. Tombe-leur dessus depuis l'ombre"),
        # one enemy kind only (memory: the living room at night is the chapter's heaviest room)
        # (and a beat later than the objective, so the spawn never lands on a room build's peak)
        on_start=[say("c5_last", False), {"do": "wait", "time": 3.0},
                  {"do": "spawn_enemy", "kind": "robot", "marker": "living_room.cat_flap", "tag": "c5_last", "count": 2, "name": "Dimmed robot", "health": 0.8}],
        on_done=[say("c5_hush_speaks")]),
] + mo[end_i:]

# ------------------------------------------------------------------ dialogue
# by the fire: a longer talk (what the night cost Pip)
d5["c5_vigil_talk"]["lines"] += [
    L("pip", "Bramble... when I gave you the spark, something went with it. I can't remember the smell of the toy shop any more. Is that bad?", "Bramble... quand je t'ai donné l'étincelle, quelque chose est parti avec. Je ne me souviens plus de l'odeur du magasin de jouets. C'est grave ?"),
    L("bramble", "Mmm. You gave me a bit of where you came from. So now you have to keep a bit of where you are. This fire. This rug. Us.", "Mmm. Tu m'as donné un peu d'où tu viens. Alors maintenant, il faut garder un peu d'où tu es. Ce feu. Ce tapis. Nous."),
    L("hush", "...", "..."),
    L("pip", "Hush is sitting with his back to us, facing the dark. Keeping watch. ...He does that every night, doesn't he?", "Chut est assis dos à nous, face au noir. Il monte la garde. ... Il fait ça toutes les nuits, hein ?"),
    L("bramble", "Every night for four years. Nobody ever asked him to. Mmm.", "Toutes les nuits depuis quatre ans. Personne ne le lui a jamais demandé. Mmm."),
]
# Lumen is "she" everywhere else in the story (ch.6, ch.7, the bedroom): same here
mt = d5["c5_moon_talk"]["lines"]
mt[1]["who"], mt[1]["en"], mt[1]["fr"] = "pip", "He's pointing at the window. The real moon. Every night, Lumen turns her face to it.", "Il montre la fenêtre. La vraie lune. Chaque nuit, Lumen tourne son visage vers elle."
mt[2]["en"], mt[2]["fr"] = "She's not angry. She's... homesick? For something she never had.", "Elle n'est pas en colère. Elle a... le mal du pays ? De quelque chose qu'elle n'a jamais eu."
mt[3]["who"], mt[3]["en"], mt[3]["fr"] = "hush", "...", "..."  # Hush keeps silent until the end of the chapter (his line moved to c5_hush_speaks)
mt[4]["en"], mt[4]["fr"] = "Then maybe we don't fight her. Maybe we finish the job.", "Alors on ne la combat peut-être pas. On finit peut-être le travail."

# Hush stays silent until the end of the chapter: one word ("Cat."), then nods
ci = d5["c5_cat_intro"]["lines"]
ci[2]["en"], ci[2]["fr"] = "...", "..."
ci.append(L("pip", "He nodded. Very slowly. Right: cat is enough.", "Il a hoché la tête. Très lentement. D'accord : chat, ça suffit."))
cd = d5["c5_cat_done"]["lines"]
cd[1]["en"], cd[1]["fr"] = "...", "..."
cd.append(L("pip", "Hush is giving me a thumbs up. Beneath a cat's notice: best place to be.", "Chut me fait un pouce levé. Indignes de l'attention d'un chat : la meilleure place qui soit."))

d5.update({
    "c5_lesson1": {"mode": "scene", "lines": [
        L("pip", "Footsteps. Big ones. Slippers. ...It's Sam. He's up for a glass of water, eyes half shut.", "Des pas. Des grands. Des chaussons. ... C'est Sam. Il s'est levé pour un verre d'eau, les yeux à moitié fermés."),
        L("hush", "...", "..."),
        L("pip", "Hush just... stopped. Mid-step. One foot in the air. Like a photo of a ninja.", "Chut vient de... s'arrêter. En plein pas. Un pied en l'air. Comme une photo de ninja."),
        L("pip", "Right. Lesson one: a grown-up only sees what moves. Freeze in cover when he comes. Move when he's gone.", "D'accord. Première leçon : un grand ne voit que ce qui bouge. Fige-toi à couvert quand il arrive. Bouge quand il est passé.")]},
    "c5_sam_done": {"mode": "radio", "lines": [
        L("pip", "He walked right past me. He said 'night, soldier' in his sleep. ...Does that count as being seen?", "Il est passé juste à côté de moi. Il a dit « bonne nuit, soldat » en dormant. ... Ça compte comme être vu ?"),
        L("hush", "...", "...")]},
    "c5_lesson2": {"mode": "radio", "lines": [
        L("pip", "Kitchen light's on. Sam forgot it. Hush is pointing at the switch, then at me, then at the switch.", "La lumière de la cuisine est allumée. Sam l'a oubliée. Chut montre l'interrupteur, puis moi, puis l'interrupteur."),
        L("pip", "Lesson two: you don't wait for the dark. You make it.", "Deuxième leçon : on n'attend pas le noir. On le fabrique.")]},
    "c5_kdark": {"mode": "radio", "lines": [
        L("pip", "Click. Fridge hum. Blue oven clock. Two shapes by the table, glowing cold. They didn't see the light go. They hunt light, not us.", "Clic. Le ronron du frigo. L'horloge bleue du four. Deux formes près de la table, qui brillent froid. Ils n'ont pas vu la lumière s'éteindre. Ils chassent la lumière, pas nous.")]},
    "c5_drum": {"mode": "scene", "lines": [
        L("pip", "The washing machine. Round and round. And in the glass... a paw. A brown ear. A face going past, every turn.", "La machine à laver. Elle tourne et tourne. Et dans le hublot... une patte. Une oreille marron. Un visage qui passe, à chaque tour."),
        L("pip", "Bramble. BRAMBLE! It's me! I'm here!", "Bramble. BRAMBLE ! C'est moi ! Je suis là !"),
        L("pip", "...He can't hear me. Or he can't answer. His walkie light is off.", "... Il ne m'entend pas. Ou il ne peut pas répondre. La lumière de son talkie est éteinte.")]},
    "c5_spin": {"mode": "radio", "lines": [
        L("pip", "Hold on, Bramble. Every time you come past, I'll be right here. Every single time.", "Tiens bon, Bramble. Chaque fois que tu passes, je serai là. À chaque fois.")]},
    "c5_spin2": {"mode": "radio", "lines": [
        L("pip", "The drum's slowing down. Twenty turns. Ten. His ear's against the glass. ...Is that his walkie? A crackle. Just one.", "Le tambour ralentit. Vingt tours. Dix. Son oreille est contre le hublot. ... C'est son talkie ? Un grésillement. Un seul.")]},
    "c5_why": {"mode": "scene", "lines": [
        L("pip", "Bramble, how did you end up in the wash?", "Bramble, comment tu t'es retrouvé dans la machine ?"),
        L("bramble", "Théo was sick on me. At dinner. Inès said 'oh, Bramble', very sadly, and picked me up by the ear, and I knew.", "Théo a été malade sur moi. Au dîner. Inès a dit « oh, Bramble », très tristement, elle m'a pris par l'oreille, et j'ai su."),
        L("bramble", "It's not the water. It's not the spinning. It's that you come out smelling of soap, of somebody else's house. And you're scared she won't know you.", "Ce n'est pas l'eau. Ce n'est pas le tambour. C'est qu'on en ressort avec l'odeur du savon, l'odeur d'une autre maison. Et on a peur qu'elle ne nous reconnaisse pas."),
        L("bramble", "And then the cold came in, through the glass. Blue. It said 'nobody's coming. They'll forget you in here.' And for a while... I believed it.", "Et puis le froid est entré, à travers le hublot. Bleu. Il disait « personne ne viendra. Ils t'oublieront là-dedans. » Et pendant un moment... je l'ai cru."),
        L("pip", "I came.", "Je suis venu."),
        L("bramble", "You came. Every time I went round, there you were, in the glass. Small and green and shouting. Best thing I ever saw.", "Tu es venu. À chaque tour, tu étais là, dans le hublot. Petit, vert, en train de crier. La plus belle chose que j'aie jamais vue.")]},
    "c5_out": {"mode": "radio", "lines": [
        L("bramble", "I'm too big for the duct, Pip. Stay in me a little longer? My legs are made of wet towel. Out by the door, slowly, like a bear.", "Je suis trop gros pour le conduit, Pip. Reste encore un peu en moi ? J'ai les jambes en serviette mouillée. Par la porte, doucement, comme un ours.")]},
    "c5_cat2": {"mode": "scene", "lines": [
        L("pip", "Biscotte. Sitting in front of the kitchen door, tail going like a metronome.", "Biscotte. Assise devant la porte de la cuisine, la queue qui bat comme un métronome."),
        L("bramble", "She sleeps on me, you know. When nobody's looking. Mmm. That doesn't mean she won't bat me across the floor.", "Elle dort sur moi, tu sais. Quand personne ne regarde. Mmm. Ça ne veut pas dire qu'elle ne va pas me faire glisser à coups de patte."),
        L("pip", "Same as Sam. She sees what moves. Freeze when she looks.", "Comme Sam. Elle voit ce qui bouge. On se fige quand elle regarde.")]},
    "c5_cat2_done": {"mode": "scene", "lines": [
        L("bramble", "She sniffed me. She sniffed me and walked away. ...I smell of soap. She didn't know me.", "Elle m'a reniflé. Elle m'a reniflé et elle est partie. ... Je sens le savon. Elle ne m'a pas reconnu."),
        L("pip", "She'll know you tomorrow. Tonight, not being known is the best thing that could happen to us.", "Elle te reconnaîtra demain. Ce soir, ne pas être reconnu, c'est ce qui pouvait nous arriver de mieux.")]},
    "c5_jar_hint": {"mode": "radio", "lines": [
        L("hush", "...", "..."),
        L("pip", "Hush is pointing at the top cupboard. Then at Bramble. Then at his own heart. That's a lot of pointing.", "Chut montre le placard du haut. Puis Bramble. Puis son propre cœur. Ça fait beaucoup de choses montrées.")]},
    "c5_jar_story": {"mode": "scene", "lines": [
        L("pip", "Behind the flour: an old jam jar. A little torch taped inside, with brown tape. A paper moon glued on the glass.", "Derrière la farine : un vieux pot de confiture. Une petite lampe de poche scotchée dedans, avec du scotch marron. Une lune en papier collée sur le verre."),
        L("bramble", "Mmm. I know that jar. That's the first moon. Before Lumen. The first night Inès was scared of the dark, Grandpa made it from the pantry in five minutes, because she was crying.", "Mmm. Je connais ce pot. C'est la première lune. Avant Lumen. La première nuit où Inès a eu peur du noir, Papi l'a faite avec ce qu'il y avait dans le placard, en cinq minutes, parce qu'elle pleurait."),
        L("bramble", "It worked. So that week he sat at his workbench every night and built a real one. Brass, with a winding key. She had it in time for the big storm.", "Ça a marché. Alors, cette semaine-là, il s'est mis à son établi tous les soirs et il en a fabriqué une vraie. En laiton, avec une clé à remonter. Elle l'a eue à temps pour le grand orage."),
        L("pip", "Lumen.", "Lumen."),
        L("hush", "...Kept.", "... Gardé."),
        L("bramble", "In this family things don't get thrown away, Pip. They get put up high. Jars, lamps, bears who smell of soap. Mmm. Hush keeps this one safe. I think he was waiting for someone to show it to.", "Dans cette famille, on ne jette rien, Pip. On range en hauteur. Les pots, les lampes, les ours qui sentent le savon. Mmm. Chut garde celui-là. Je crois qu'il attendait quelqu'un à qui le montrer.")]},
    "c5_shiver": {"mode": "radio", "lines": [
        L("bramble", "Sorry. My teeth are chattering. I don't have teeth. Something's chattering.", "Pardon. Je claque des dents. Je n'ai pas de dents. Quelque chose claque.")]},
    "c5_oven": {"mode": "scene", "lines": [
        L("bramble", "Oh. Orange. Like toast. Like the inside of a pocket. ...Thank you, Pip.", "Oh. Orange. Comme du pain grillé. Comme l'intérieur d'une poche. ... Merci, Pip."),
        L("hush", "...!", "... !"),
        L("pip", "And that's the cost. Two Dimmed by the table, turning towards the glow. A light for a friend is a light for everyone.", "Et voilà le prix. Deux assombris près de la table, qui se tournent vers la lueur. Une lumière pour un ami, c'est une lumière pour tout le monde."),
        L("bramble", "Worth it. Go. I'll stay in the warm and pretend to be a tea towel.", "Ça valait le coup. Va. Je reste au chaud et je fais semblant d'être un torchon.")]},
    "c5_lesson3": {"mode": "radio", "lines": [
        L("hush", "...", "..."),
        L("pip", "He's pointing down. Under the table, along the skirting, to the cat flap. Lesson three: grown-ups look at eye height. Dimmed look at the light. Nobody looks at the floor.", "Il montre le bas. Sous la table, le long de la plinthe, jusqu'à la chatière. Troisième leçon : les grands regardent à hauteur d'yeux, les assombris regardent la lumière. Personne ne regarde par terre.")]},
    "c5_lesson4": {"mode": "radio", "lines": [
        L("pip", "Bramble's warm. The fire's going. And the big lamp is still on by the sofa, like a lighthouse saying 'toys here'.", "Bramble a chaud. Le feu brûle. Et la grande lampe est encore allumée près du canapé, comme un phare qui dirait « des jouets ici »."),
        L("hush", "...", "..."),
        L("pip", "Lesson four, I think: the fire is enough light for friends. Anything more is for enemies.", "Quatrième leçon, je crois : le feu suffit comme lumière pour les amis. Le reste, c'est pour les ennemis.")]},
    "c5_lamp_off": {"mode": "radio", "lines": [
        L("bramble", "There. Just the embers. That's how this room looked when Grandpa sat up with Inès when she had chickenpox. Orange, and quiet. Mmm.", "Voilà. Juste les braises. C'est comme ça qu'était cette pièce quand Papi veillait Inès qui avait la varicelle. Orange, et calme. Mmm.")]},
    "c5_lesson5": {"mode": "scene", "lines": [
        L("pip", "Biscotte. On the rug again, right between us and the window.", "Biscotte. Encore sur le tapis, pile entre nous et la fenêtre."),
        L("hush", "...", "..."),
        L("pip", "He's miming a fish. Swimming. Then pointing at the TV. Lesson five: don't fight what's bigger. Give it something it loves more than you.", "Il mime un poisson. Qui nage. Puis il montre la télé. Cinquième leçon : on ne combat pas ce qui est plus gros. On lui donne quelque chose qu'il aime plus que toi.")]},
    "c5_fish": {"mode": "radio", "lines": [
        L("pip", "The aquarium channel. No sound. Biscotte's nose is touching the screen. Her tail's gone completely still.", "La chaîne de l'aquarium. Sans le son. Biscotte a le nez collé à l'écran. Sa queue s'est complètement arrêtée.")]},
    "c5_last": {"mode": "radio", "lines": [
        L("pip", "Clanking, at the cat flap! The patrol followed us. Two robots, heading for the hall. For the bedrooms.", "Ça cliquette à la chatière ! La patrouille nous a suivis. Deux robots, vers le couloir. Vers les chambres."),
        L("pip", "Hush. Last lesson?", "Chut. Dernière leçon ?")]},
    "c5_hush_speaks": {"mode": "scene", "lines": [
        L("hush", "...Good.", "... Bien."),
        L("pip", "Whole sentences! You've been saving those.", "Des phrases entières ! Tu les gardais en réserve."),
        L("hush", "Noa got me from a cracker. A Christmas cracker. She said ninjas don't talk, so I didn't. For four years.", "Noa m'a eu dans une papillote. Une papillote de Noël. Elle a dit que les ninjas ne parlent pas, alors je n'ai pas parlé. Pendant quatre ans."),
        L("hush", "The last lesson is this: the dark is not where you hide. It's where you keep watch. For the ones asleep.", "La dernière leçon, c'est celle-ci : le noir n'est pas l'endroit où on se cache. C'est l'endroit où on veille. Pour ceux qui dorment."),
        L("hush", "And Lumen... she was made to be a moon for one little girl. Nobody finished telling her how. Finish it, Pip.", "Et Lumen... elle a été faite pour être la lune d'une petite fille. Personne n'a fini de lui expliquer comment. Finis-le, Pip."),
        L("bramble", "Four years and he saved his best line for you, Pip. Mmm.", "Quatre ans, et il a gardé sa meilleure phrase pour toi, Pip. Mmm.")]},
})
# the hint now plays once the kitchen patrol is behind you
d5["c5_vent_hint"]["mode"] = "radio"

# the jar is a main beat now: its old one-line find would play on top of the scene
c5["on_interact"] = {k: v for k, v in c5.get("on_interact", {}).items() if k != "kitchen.cupboard_4"}
c5["quests"] = [Q[q["id"]] for q in c5["quests"]]
save(os.path.join(CH, "ch5.json"), c5)
import sys as _sys
_sys.path.insert(0, os.path.dirname(__file__))
from dlg_util import keep_splits, split_long
if os.path.exists(os.path.join(DLG, "ch5.json")):
    keep_splits(d5, load(os.path.join(DLG, "ch5.json")))
split_long(d5)
save(os.path.join(DLG, "ch5.json"), d5)
print("ch5 objectives", sum(len(q["objectives"]) for q in c5["quests"]))
