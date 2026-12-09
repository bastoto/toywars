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
    dict(type="goto", marker="kitchen.door", radius=12, **T(
        "Bramble's worried about the cake. Through the hall to the kitchen", "Bramble s'inquiète pour le gâteau. Par le couloir, jusqu'à la cuisine")),
    dict(type="interact", target="kitchen.fridge", verb="open", **T(
        "Check on the cake in the fridge", "Va voir le gâteau dans le frigo"),
        on_done=[say("c6_cake")]),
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
            {"at": 24, "kind": "knight", "marker": "living_room.arena_n", "tag": "siege", "count": 2, "name": "Dimmed knight"},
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
    # act 3: the big Dimmed dino
    dict(type="defeat", tag="c6_dino", checkpoint="living_room.ixc_siege", save=True, **T(
        "Here comes something big! Calm the Big Dimmed Dino", "Voilà quelque chose de gros ! Calme le grand dino assombri"),
        on_start=[{"do": "mood", "mood": "cold"}, say("c6_dino"),
                  {"do": "spawn_enemy", "kind": "dino", "marker": "living_room.tv_side", "tag": "c6_dino", "boss": "Big Dimmed Dino", "boss_fr": "Le grand dino assombri", "name": "Big Dimmed Dino", "health": 3.0}],
        phases=[{"below": 0.6, "do": [say("c6_dino_mid", False), {"do": "spawn_enemy", "kind": "tank", "marker": "living_room.arena_w", "tag": "siege", "count": 1, "name": "Dimmed tank", "health": 1.0}]},
                {"below": 0.25, "do": [say("c6_dino_low", False)]}]),
    dict(type="defeat", tag="siege", save=True, **T("Calm the last Dimmed toys", "Calme les derniers jouets assombris"),
        on_done=[{"do": "mood", "mood": "normal"}, say("c6_plan")]),
    # rest: the evening after the party
    dict(type="goto", marker="living_room.hearth", radius=14, **T(
        "Evening. The party's over. Sit by the fire with your friends", "Le soir. La fête est finie. Assieds-toi près du feu avec tes amis"),
        on_start=[{"do": "mood", "mood": "normal", "time": 3.0}], on_done=[say("c6_evening")]),
    {"type": "chapter_end", "on_done": [{"do": "lantern", "marker": "hallway.storage_box", "glow": "cold"}, {"do": "chapter_end"}]},
]}
c6["quests"] = [morning]

d6.update({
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
        L("brick", "Tank coming through the west side! I've got it. Nobody touches the cake on my watch.", "Un char arrive par l'ouest ! Je m'en occupe. Personne ne touche au gâteau quand je monte la garde.")]},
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
    dict(type="goto", marker="hallway.radiator_top", radius=7, checkpoint="hallway.shoe_rack", **T(
        "Climb: shoe rack, then up onto the radiator", "Grimpe : le range-chaussures, puis le radiateur"),
        on_done=[{"do": "clear_enemies", "tag": "c7_watch"}, say("c7_radiator", False), {"do": "move_toy", "toy": "skylark", "marker": "hallway.radiator_top"}], save=True),
    dict(type="possess", kind="plane", toy="skylark", checkpoint="hallway.radiator_top", **T("Take off with Skylark", "Décolle avec Alouette")),
    race,
    dict(type="unpossess", checkpoint="hallway.cabinet_top", save=True, **T("Jump out onto the cabinet top", "Saute sur le haut du buffet"),
        on_done=[{"do": "teleport", "marker": "hallway.cabinet_top"}, {"do": "music", "id": "story_lumen_boss"}, say("c7_face")]),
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
        on_done=[{"do": "clear_enemies", "tag": "beams"}]),
    # phase 2: the friends hold the line below
    dict(final_wave, on_start=[{"do": "eject"}, say("c7_line", False)]),
    # phase 3: Lumen's Shadow (the line's leftovers go back to sleep first: fewer pawns, less memory)
    dict(shadow, on_start=[{"do": "clear_enemies", "tag": "final"}] + [a for a in shadow.get("on_start", []) if a.get("do") != "clear_enemies"]),
    # the choice: this part is Pip's alone
    dict(type="talk", dialogue="c7_choice"),
    dict({k: v for k, v in wind.items() if k != "marker"}, marker="hallway.ixc_lumen_wind", checkpoint="hallway.cabinet_top",
         on_start=[{"do": "lantern", "marker": "hallway.ixc_lumen_wind", "glow": "cold"},
                   {"do": "spawn_enemy", "kind": "teddy", "marker": "hallway.patrol_3", "tag": "last", "count": 2, "name": "Dimmed teddy", "health": 0.8},
                   say("c7_hold", False)],
         on_done=[{"do": "lantern", "marker": "", "glow": "warm"}, {"do": "cutscene", "id": "c7_warm"},
                  {"do": "mood", "mood": "normal", "time": 4.0}, {"do": "clear_enemies", "tag": ""}, {"do": "wait", "time": 1.0},
                  {"do": "music", "id": "story_brave"}, {"do": "cutscene", "id": "c7_wake"}]),
    # epilogue: the next morning, in Noa's room
    # memory: the night's cast goes home before Noa's room loads (their kinds' rig caches go with them)
    dict(type="cutscene", cutscene="c7_morning", on_start=[{"do": "remove_toy", "toy": "skylark"}, {"do": "remove_toy", "toy": "wobble"}, {"do": "remove_toy", "toy": "bramble"},
                                                           {"do": "teleport", "marker": "bedroom.ixc_pip_desk"}, {"do": "lantern", "marker": "bedroom.ixc_lantern_home", "glow": "warm"}],
         on_done=[]),
    {"type": "chapter_end", "on_done": [{"do": "chapter_end", "title": "THE END", "title_fr": "FIN", "subtitle": "Thank you for playing", "subtitle_fr": "Merci d'avoir joué"}]},
]}
c7["quests"] = [key]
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
        L("lumen_named", "Warm. Warm all the way through. Like the night Jules first wound me, and Inès was six, and afraid.", "Chaud. Chaud jusqu'au cœur. Comme la nuit où Jules m'a remontée la première fois, et qu'Inès avait six ans, et peur.")]},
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
save(os.path.join(DLG, "ch6.json"), d6)
save(os.path.join(DLG, "ch7.json"), d7)
print("ch6 objectives", len(morning["objectives"]), "ch7 objectives", len(key["objectives"]))
