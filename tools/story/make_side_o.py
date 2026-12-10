"""Interact lane, milestone O: longer side quests (several steps, a character payoff, two chains across
chapters), the post-game toy-box reunion and four gold-only challenge variants.
Writes assets/story/side/ix_*.json and adds the reward stickers to assets/story/collectibles.json.
Run: python tools/story/make_side_o.py  (after tools/story/make_challenges.py: the gold variants copy its files)

Shared ids: every quest puts the objects it opens back to closed in its on_start (an earlier chapter or quest
may have left them open), and none uses an object the main story opens with a verb.
"""
import copy, json, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
SIDE = os.path.join(ROOT, "assets", "story", "side")
COLL = os.path.join(ROOT, "assets", "story", "collectibles.json")


def L(who, en, fr):
    return {"who": who, "en": en, "fr": fr}


def T(en, fr):
    return {"text": en, "text_fr": fr}


def say(i, scene=True):
    return {"do": "dialogue", "id": i, "scene": scene}


def shut(*ids):
    return [{"do": "set_state", "id": i, "patch": {"open": False}} for i in ids]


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


REWARDS = []


def quest(qid, chapter, room, after, title, title_fr, desc, desc_fr, objectives, dialogue, reward=None, **extra):
    q = {"id": qid, "chapter": chapter, "room": room, "auto": "chapter"}
    if after:
        q["after"] = after
    q.update({"title": title, "title_fr": title_fr, "desc": desc, "desc_fr": desc_fr})
    q.update(extra)
    q["objectives"] = objectives
    if reward:
        REWARDS.append(reward)
        q["on_done"] = q.get("on_done", []) + [{"do": "give_item", "item": "sticker:" + reward}]
    q["dialogue"] = dialogue
    write(q)
    return q


def chain(q, cuts):
    """Memory: a quest's own toys only exist while their part of the quest runs. Splits q's objectives at
    `cuts` into parts: q keeps its id (offered as before, no toys), the next parts (id_2, id_3...) are
    started by the previous part ("auto": "manual", never offered by themselves) and each brings only the
    toys its objectives name. The last part gets q's on_done (the reward)."""
    objs = q["objectives"]
    bounds = [0] + list(cuts) + [len(objs)]
    toys = {t["id"]: t for t in q.get("toys", [])}
    parts = []
    for k in range(len(bounds) - 1):
        part = {kk: v for kk, v in q.items() if kk not in ("objectives", "toys", "on_done", "on_start", "after", "auto")}
        part["id"] = q["id"] if k == 0 else "%s_%d" % (q["id"], k + 1)
        part["auto"] = "chapter" if k == 0 else "manual"
        if k == 0:
            if "after" in q:
                part["after"] = q["after"]
            if "on_start" in q:
                part["on_start"] = q["on_start"]
        part["objectives"] = objs[bounds[k]:bounds[k + 1]]
        need = {o.get("toy") for o in part["objectives"]}
        part_toys = [toys[t] for t in need if t in toys]
        if part_toys:
            part["toys"] = part_toys
        parts.append(part)
    for k, part in enumerate(parts):
        part["on_done"] = [{"do": "start_quest", "id": parts[k + 1]["id"]}] if k + 1 < len(parts) else q.get("on_done", [])
        # keep the key order readable: dialogue last
        d = part.pop("dialogue")
        part["dialogue"] = d
        write(part)
    return parts


# =====================================================================================================
# Chain: Grandpa Jules's notebook (ch.2 the hall cabinet -> ch.6 the visor -> post-game the last page)
# =====================================================================================================
quest("ix_jules_notebook", 2, "hallway", "c2_hall", "Grandpa's Notebook", "Le carnet de Papi",
      "Seven heard something rattle in the hall cabinet. He would like it catalogued.",
      "Sept a entendu quelque chose cliqueter dans le buffet de l'entrée. Il aimerait que ce soit catalogué.",
      [dict(type="goto", marker="hallway.cabinet_base", radius=12, **T("The hall cabinet: Seven heard a rattle", "Le buffet de l'entrée : Sept a entendu un cliquetis"),
            on_done=[say("ix_jn_start")]),
       dict(type="interact", target="hallway.cabinet_2", verb="open", **T("Open the bottom drawer, on the right", "Ouvre le tiroir du bas, à droite"),
            on_done=[say("ix_jn_drawer")]),
       dict(type="goto", marker="hallway.stairs_top", radius=10, **T("The notebook says 'top shelf'. Climb the spiral stairs", "Le carnet dit « étagère du haut ». Monte l'escalier en colimaçon"),
            on_done=[say("ix_jn_stairs", False)]),
       dict(type="interact", target="hallway.cabinet_3", verb="open", **T("Open the tall door on the left", "Ouvre la grande porte de gauche"),
            on_done=[say("ix_jn_tin")]),
       dict(type="interact", target="hallway.cabinet_4", verb="open", **T("And the one on the right", "Et celle de droite"),
            on_done=[say("ix_jn_photo")])],
      {"ix_jn_start": {"mode": "radio", "lines": [
          L("seven", "Pip. The hall cabinet rattled at 14:02. Cabinets do not rattle. Something inside is either loose or alive. Please check which.", "Pip. Le buffet de l'entrée a cliqueté à 14 h 02. Les buffets ne cliquettent pas. Quelque chose dedans est soit mal rangé, soit vivant. Vérifie lequel, s'il te plaît.")]},
       "ix_jn_drawer": {"mode": "scene", "lines": [
           L("pip", "Screws in a biscuit tin. String. And a little black notebook with an elastic band. 'J. - REPAIRS.'", "Des vis dans une boîte à biscuits. De la ficelle. Et un petit carnet noir avec un élastique. « J. - RÉPARATIONS »."),
           L("pip", "Every page is a thing in this house. 'Kitchen tap: new washer.' 'Noa's music box: spring.' 'Rest of the list: top shelf.'", "Chaque page, c'est une chose de cette maison. « Robinet de la cuisine : joint neuf. » « Boîte à musique de Noa : ressort. » « Suite de la liste : étagère du haut. »")]},
       "ix_jn_stairs": {"mode": "radio", "lines": [
           L("pip", "Up the spiral stairs. Every step is a paperback glued to the next. Grandpa built a staircase out of detective novels.", "En haut de l'escalier en colimaçon. Chaque marche est un livre de poche collé au suivant. Papi a construit un escalier en romans policiers.")]},
       "ix_jn_tin": {"mode": "scene", "lines": [
           L("pip", "A tin of buttons, sorted by colour. And a page torn out of the notebook, folded inside: 'Robot, seventh of the line. Joints stiff. Oiled. He counts everything. Let him.'", "Une boîte de boutons, triés par couleur. Et une page arrachée du carnet, pliée dedans : « Robot, septième de la série. Articulations raides. Huilé. Il compte tout. Laissez-le faire. »"),
           L("seven", "...That is me. He oiled me. I remember the smell. I did not know he wrote it down.", "... C'est moi. Il m'a huilé. Je me souviens de l'odeur. Je ne savais pas qu'il l'avait écrit.")]},
       "ix_jn_photo": {"mode": "scene", "lines": [
           L("pip", "A photo. An old man at the kitchen table with a screwdriver, and a tin robot on a tea towel, open like a patient. Somebody wrote on the back: 'Seven gets a check-up. 1987.'", "Une photo. Un vieux monsieur à la table de la cuisine avec un tournevis, et un robot en fer-blanc sur un torchon, ouvert comme un patient. Quelqu'un a écrit au dos : « Sept passe sa visite. 1987. »"),
           L("seven", "Catalogue complete. Items: one notebook, one tin, one photograph. Value: I do not have a number for it. That has never happened before.", "Catalogue terminé. Objets : un carnet, une boîte, une photo. Valeur : je n'ai pas de chiffre. Ça ne m'était jamais arrivé."),
           L("pip", "Keep the notebook, Seven. The rest of the list is still out there.", "Garde le carnet, Sept. Le reste de la liste est encore quelque part.")]}},
      reward="k_ix_jules_photo", on_start=shut("hallway.cabinet_2", "hallway.cabinet_3", "hallway.cabinet_4"))

quest("ix_wobble_visor", 6, "hallway", "", "The Knight's Visor", "La visière du chevalier",
      "Grandpa's notebook, page twelve: 'Knight: visor off, kept safe. Give back when he's brave enough.' Sir Wobblesworth has been brave enough for years.",
      "Le carnet de Papi, page douze : « Chevalier : visière enlevée, rangée. À lui rendre quand il sera assez courageux. » Sire Bancal l'est depuis des années.",
      [dict(type="goto", marker="hallway.stairs_base", radius=10, **T("Page twelve: 'top of the stairs, behind the right door'", "Page douze : « en haut de l'escalier, derrière la porte de droite »"),
            on_done=[say("ix_wv_start")]),
       dict(type="goto", marker="hallway.stairs_top", radius=10, **T("Up the spiral stairs", "Monte l'escalier en colimaçon")),
       dict(type="interact", target="hallway.cabinet_4", verb="open", **T("Open the tall door on the right", "Ouvre la grande porte de droite"),
            on_done=[say("ix_wv_found")]),
       dict(type="goto", toy="wobble", radius=10, **T("Bring the visor to Sir Wobblesworth", "Apporte la visière à Sire Bancal"),
            on_done=[say("ix_wv_done")])],
      {"ix_wv_start": {"mode": "radio", "lines": [
          L("pip", "Seven gave me a page from Grandpa's notebook this morning. He said: 'It is about the knight. I calculated that he should not wait any longer.'", "Sept m'a donné une page du carnet de Papi ce matin. Il a dit : « Ça concerne le chevalier. J'ai calculé qu'il ne devait plus attendre. »")]},
       "ix_wv_found": {"mode": "scene", "lines": [
           L("pip", "A tin visor wrapped in a handkerchief. And a label on string: 'For Sir W., when he's ready. He'll know when.'", "Une visière en fer-blanc enveloppée dans un mouchoir. Et une étiquette au bout d'une ficelle : « Pour Sire B., quand il sera prêt. Il saura quand. »")]},
       "ix_wv_done": {"mode": "scene", "lines": [
           L("wobble", "My visor. Jules took it off when I fell down the stairs in 1991. He said a knight should see where he's going before he hides his face.", "Ma visière. Jules me l'a enlevée quand je suis tombé dans l'escalier en 1991. Il disait qu'un chevalier doit voir où il va avant de cacher son visage."),
           L("pip", "And now?", "Et maintenant ?"),
           L("wobble", "Now I know where I'm going. ...I shall wear it up. Visor up. A knight who has nothing to hide, Sir Pip.", "Maintenant, je sais où je vais. ... Je la porterai relevée. Visière levée. Un chevalier qui n'a rien à cacher, Sire Pip.")]}},
      reward="k_ix_visor", on_start=shut("hallway.cabinet_4"))

# =====================================================================================================
# Chapter 2, the hall in the afternoon
# =====================================================================================================
post = {"hallway.ixq_post_1": [-62, 0.5, -4], "hallway.ixq_post_2": [-20, 0.5, 14], "hallway.ixq_post_3": [30, 0.5, -16],
        "hallway.ixq_post_4": [62, 0.5, -4]}
chain(quest("ix_shoe_post", 2, "hallway", "c2_hall", "Shoe Post", "La poste des chaussures",
      "Noa leaves notes in the family's shoes. Dash has been the postman since she was four. Today the post is late.",
      "Noa laisse des mots dans les chaussures de la famille. Dash est le facteur depuis qu'elle a quatre ans. Aujourd'hui, le courrier est en retard.",
      [dict(type="interact", target="hallway.shoe_rack", verb="open", **T("Look in the red trainer on the shoe rack", "Regarde dans la basket rouge du range-chaussures"),
            on_done=[say("ix_sp_shoe")]),
       dict(type="interact", target="hallway.coat_pocket", verb="open", **T("The second note: the yellow raincoat's pocket", "Le deuxième mot : la poche de l'imperméable jaune"),
            on_done=[say("ix_sp_pocket")]),
       dict(type="possess", kind="racer", toy="ix_post_dash", **T("Dash is waiting by the kitchen door. Ride him", "Dash attend près de la porte de la cuisine. Prends son contrôle")),
       dict(type="race", kind="racer", time=40, bonus=5, radius=8, checkpoints=list(post.keys()), **T(
            "Deliver before anyone comes home: bedroom door, rug, bathroom door, kitchen door",
            "Livre avant que quelqu'un rentre : porte de la chambre, tapis, porte de la salle de bain, porte de la cuisine"),
            fail="Too late, the post is late! Again.", fail_fr="Trop tard, le courrier est en retard ! Encore.",
            on_start=[say("ix_sp_go", False)]),
       dict(type="unpossess", **T("Hop out of Dash", "Descends de Dash"), on_done=[say("ix_sp_done")])],
      {"ix_sp_shoe": {"mode": "scene", "lines": [
          L("pip", "A folded note in Dad's trainer. In crayon: 'DAD. YOU ARE THE BEST AT PANCAKES AND THE WORST AT SINGING. LOVE NOA.'", "Un mot plié dans la basket de Papa. Au crayon : « PAPA. TU ES LE MEILLEUR POUR LES CRÊPES ET LE PIRE POUR CHANTER. BISOUS NOA. »")]},
       "ix_sp_pocket": {"mode": "scene", "lines": [
           L("pip", "Another one, in her own raincoat: 'TO ME. DON'T BE SCARED OF THE DENTIST. HE IS JUST A MAN.'", "Un autre, dans son propre imperméable : « À MOI. N'AIE PAS PEUR DU DENTISTE. C'EST JUSTE UN MONSIEUR. »"),
           L("dash", "That one's a classic. She writes to herself before the scary days. I deliver those first. Hop in, rookie!", "Celui-là, c'est un classique. Elle s'écrit à elle-même avant les jours qui font peur. Je livre ceux-là en premier. Monte, le bleu !")]},
       "ix_sp_go": {"mode": "radio", "lines": [
           L("dash", "Bedroom door, rug, bathroom, kitchen. Same round since she was four. My best is under thirty seconds. My second best is also under thirty seconds. Go go go!", "Porte de la chambre, tapis, salle de bain, cuisine. La même tournée depuis ses quatre ans. Mon record est sous les trente secondes. Mon deuxième record aussi. Fonce !")]},
       "ix_sp_done": {"mode": "scene", "lines": [
           L("dash", "Post delivered! You know why I do it? Because one day she'll stop writing them. And on that day I want to have delivered every single one.", "Courrier livré ! Tu sais pourquoi je fais ça ? Parce qu'un jour, elle arrêtera de les écrire. Et ce jour-là, je veux les avoir tous livrés."),
           L("pip", "Dash... that's the least fast thing you've ever said.", "Dash... c'est la chose la moins rapide que tu aies jamais dite."),
           L("dash", "Don't tell anyone. Bad for the brand.", "Le dis à personne. Mauvais pour l'image.")]}},
      reward="k_ix_shoe_post", markers=post,
      # the postman comes to the hall for his round (the chapter's own Dash stays in the kitchen)
      toys=[{"id": "ix_post_dash", "type": "racer", "name": "Dash", "marker": "hallway.from_kitchen", "offset": [-6, 0, 0]}], on_start=shut("hallway.shoe_rack", "hallway.coat_pocket")), [2])  # Dash comes to the hall only for his round

quest("ix_radiator_band", 2, "hallway", "c2_hall", "The Radiator Band", "Le groupe du radiateur",
      "Clash used to wake the whole house with his cymbals. Now he says the radiator has better rhythm than he ever had.",
      "Clash réveillait toute la maison avec ses cymbales. Maintenant, il dit que le radiateur a plus de rythme que lui.",
      [dict(type="goto", toy="clash", radius=10, **T("Clash wants to show you something in the hall", "Clash veut te montrer quelque chose dans le couloir")),
       dict(type="state", target="hallway.radiator_valve", key="on", op="==", value=True, marker="hallway.radiator_valve", **T(
            "Turn the radiator valve: Clash wants to hear the pipes", "Tourne la vanne du radiateur : Clash veut entendre les tuyaux"),
            on_start=[{"do": "set_state", "id": "hallway.radiator_valve", "patch": {"on": False}}], on_done=[say("ix_rb_pipes")]),
       dict(type="possess", kind="monkey", toy="clash", **T("Ride Clash: monkeys climb", "Prends le contrôle de Clash : les singes grimpent")),
       dict(type="goto", kind="monkey", marker="hallway.radiator_top", radius=8, **T("Climb the pipe to the top of the radiator", "Grimpe le long du tuyau jusqu'en haut du radiateur"),
            on_done=[say("ix_rb_top")]),
       dict(type="unpossess", **T("Hop off Clash", "Descends de Clash"), on_done=[say("ix_rb_done")])],
      {"ix_rb_pipes": {"mode": "radio", "lines": [
          L("clash", "Listen! Clank... tik tik... CLONK. Clank... tik tik... CLONK. That's a waltz! The radiator is playing a waltz!", "Écoute ! Clang... tic tic... CLONG. Clang... tic tic... CLONG. C'est une valse ! Le radiateur joue une valse !")]},
       "ix_rb_top": {"mode": "scene", "lines": [
           L("clash", "From up here you can feel it in your feet. Warm, and on the beat. When Noa was a baby, I banged my cymbals and she cried. Every time.", "D'ici, on le sent dans les pieds. Chaud, et en rythme. Quand Noa était bébé, je tapais mes cymbales et elle pleurait. À chaque fois."),
           L("clash", "Then Grandpa took my cymbals off. I was so angry. I sat on this radiator for a week. And I learned to listen instead.", "Alors Papi m'a enlevé mes cymbales. J'étais tellement en colère. Je suis resté assis sur ce radiateur une semaine. Et j'ai appris à écouter, à la place.")]},
       "ix_rb_done": {"mode": "scene", "lines": [
           L("pip", "Do you miss them? The cymbals?", "Elles te manquent ? Les cymbales ?"),
           L("clash", "Every day. But a band needs someone who listens. ...Tik tik, CLONK. Hear that? We're a duo now, me and the heating.", "Tous les jours. Mais un groupe a besoin de quelqu'un qui écoute. ... Tic tic, CLONG. T'entends ? On est un duo maintenant, moi et le chauffage.")]}},
      reward="k_ix_radiator",
      spots=[{"id": "hallway.radiator_climb", "pos": [-24, 0, -26], "verb": "use", "prompt": "Climb the radiator pipe", "prompt_fr": "Grimper le long du tuyau",
              "requires": ["monkey"], "reach": 7.0}],
      on_interact={"hallway.radiator_climb": [{"do": "climb", "marker": "hallway.radiator_top"}]})

# =====================================================================================================
# Chapter 1, the bedroom: Dash's first garage
# =====================================================================================================
quest("ix_first_garage", 1, "bedroom", "c1_camp", "The First Garage", "Le premier garage",
      "Dash keeps saying he 'used to have a garage'. Nobody believes him. Noa's desk drawer might.",
      "Dash répète qu'il « avait un garage, avant ». Personne ne le croit. Le tiroir du bureau de Noa, peut-être.",
      [dict(type="interact", target="bedroom.drawer_1", verb="open", **T("Open the top drawer of Noa's desk", "Ouvre le tiroir du haut du bureau de Noa"),
            on_done=[say("ix_fg_drawer")]),
       dict(type="possess", kind="racer", toy="dash", **T("Ride Dash", "Prends le contrôle de Dash")),
       dict(type="goto", kind="racer", marker="bedroom.ixq_garage", radius=9, **T("Under the bed: the old shoebox", "Sous le lit : la vieille boîte à chaussures"),
            on_done=[say("ix_fg_box")]),
       dict(type="unpossess", **T("Park", "Gare-toi"), on_done=[say("ix_fg_done")])],
      {"ix_fg_drawer": {"mode": "scene", "lines": [
          L("pip", "Felt-tips, a ruler, a sticker sheet... and a drawing of a shoebox with a door cut in it. 'DASH'S GARAGE. KEEP OUT. (EXCEPT DASH.)'", "Des feutres, une règle, des autocollants... et un dessin de boîte à chaussures avec une porte découpée. « GARAGE DE DASH. DÉFENSE D'ENTRER. (SAUF DASH.) »"),
          L("dash", "SEE? I told you! It's real! It's under the bed, I'd know that box anywhere!", "TU VOIS ? Je te l'avais dit ! Il existe ! Il est sous le lit, je reconnaîtrais cette boîte entre mille !")]},
       "ix_fg_box": {"mode": "scene", "lines": [
           L("pip", "A shoebox with a door cut in the side, a car painted on the roof, and DASH in glitter glue. It's full of socks now.", "Une boîte à chaussures avec une porte découpée sur le côté, une voiture peinte sur le toit, et DASH en paillettes. Elle est pleine de chaussettes maintenant."),
           L("dash", "...Socks. They turned my garage into a sock drawer.", "... Des chaussettes. Ils ont transformé mon garage en tiroir à chaussettes.")]},
       "ix_fg_done": {"mode": "scene", "lines": [
           L("pip", "She kept it, though. Under her bed. With your name still on it.", "Mais elle l'a gardée. Sous son lit. Avec ton nom toujours dessus."),
           L("dash", "...Yeah. Yeah, she did. Okay. The socks can stay. But I'm parking in it tonight. Nobody tell the socks.", "... Ouais. Ouais, c'est vrai. Bon. Les chaussettes peuvent rester. Mais je me gare dedans ce soir. Personne ne prévient les chaussettes.")]}},
      reward="k_ix_garage", markers={"bedroom.ixq_garage": [-40, 0.5, 4]}, on_start=shut("bedroom.drawer_1"))

# =====================================================================================================
# Chapter 4, the living room: the cat, and Coco's ribbon
# =====================================================================================================
cat_m = {"living_room.ixq_cat_1": [-34, 0, -30], "living_room.ixq_cat_2": [34, 0, -30], "living_room.ixq_cat_3": [34, 0, 24],
         "living_room.ixq_cat_4": [-34, 0, 24], "living_room.ixq_hide_sofa": [-50, 0, -10], "living_room.ixq_hide_chair": [50, 0, 10],
         "living_room.ixq_hide_piano": [54, 0, -58], "living_room.ixq_ribbon": [-48, 0.5, -4]}
HIDES = ["living_room.ixq_hide_sofa", "living_room.ixq_hide_chair", "living_room.ixq_hide_piano"]
quest("ix_coco_ribbon", 4, "living_room", "c4_tv", "Coco's Ribbon", "Le ruban de Coco",
      "Biscotte stole Coco's ribbon and took it under the sofa. Biscotte is awake. Biscotte is always awake when it matters.",
      "Biscotte a volé le ruban de Coco et l'a emporté sous le canapé. Biscotte est réveillée. Biscotte est toujours réveillée quand ça compte.",
      [dict(type="goto", toy="coco", radius=10, **T("Coco is calling you, very dramatically", "Coco t'appelle, de façon très théâtrale"), on_done=[say("ix_cr_start")]),
       dict(type="evade", hazard="ixq_cat", marker="living_room.ixq_ribbon", radius=8, hides=HIDES, hide_radius=9, checkpoint="living_room.door", **T(
            "Under the sofa, past the cat: freeze by the sofa, the armchair or the piano when she turns",
            "Sous le canapé, en passant le chat : fige-toi près du canapé, du fauteuil ou du piano quand elle se retourne"),
            on_start=[{"do": "hazard", "id": "ixq_cat", "look": "cat", "path": ["living_room.ixq_cat_1", "living_room.ixq_cat_2", "living_room.ixq_cat_3", "living_room.ixq_cat_4"],
                       "speed": 12, "radius": 12, "pause": 2.5}],
            on_done=[say("ix_cr_found")]),
       dict(type="evade", hazard="ixq_cat", marker="living_room.door", radius=10, hides=HIDES, hide_radius=9, checkpoint="living_room.ixq_ribbon", **T(
            "Back across the rug with the ribbon", "Retraverse le tapis avec le ruban"),
            on_done=[{"do": "hazard_stop", "id": "ixq_cat"}]),
       dict(type="goto", toy="coco", radius=10, **T("Give Coco her ribbon", "Rends son ruban à Coco"), on_done=[say("ix_cr_done")])],
      {"ix_cr_start": {"mode": "scene", "lines": [
          L("coco", "Darling. Darling. That cat has my ribbon. The blue one. The one I wore for Noa's first school photo.", "Mon chou. Mon chou. Ce chat a mon ruban. Le bleu. Celui que je portais pour la première photo de classe de Noa."),
          L("pip", "You were in her school photo?", "Tu étais sur sa photo de classe ?"),
          L("coco", "In her lap, front row. She wasn't allowed. She did it anyway. Get it back and I'll tell you everything.", "Sur ses genoux, au premier rang. Ce n'était pas permis. Elle l'a fait quand même. Récupère-le et je te raconte tout.")]},
       "ix_cr_found": {"mode": "radio", "lines": [
           L("pip", "Got it! Blue, a bit chewed, smells of cat. Under here there are also four hair clips, a crayon and a very old biscuit.", "Je l'ai ! Bleu, un peu mâchouillé, ça sent le chat. Là-dessous, il y a aussi quatre barrettes, un crayon et un très vieux biscuit.")]},
       "ix_cr_done": {"mode": "scene", "lines": [
           L("coco", "Oh, it's ruined. It's perfect. Tie it on me. No, the other side. The photo side.", "Oh, il est fichu. Il est parfait. Attache-le-moi. Non, de l'autre côté. Le côté de la photo."),
           L("coco", "The photographer said 'no toys'. Noa said 'she's not a toy, she's my friend'. He took the picture to make her stop talking. I've been her friend on paper ever since.", "Le photographe a dit « pas de jouets ». Noa a dit « c'est pas un jouet, c'est mon amie ». Il a pris la photo pour qu'elle arrête de parler. Depuis, je suis son amie sur papier."),
           L("pip", "It suits you, Coco.", "Il te va bien, Coco."),
           L("coco", "Everything suits me, darling. But this suits me most.", "Tout me va, mon chou. Mais ça, ça me va le mieux.")]}},
      reward="k_ix_ribbon", markers=cat_m)

# =====================================================================================================
# Chapter 4, the window seat (Skylark)
# =====================================================================================================
quest("ix_window_seat", 4, "living_room", "c4_skylark", "The Window Seat", "Le rebord de la fenêtre",
      "Skylark has never been outside. The living-room window is the nearest thing. The curtains are shut.",
      "Alouette n'est jamais sortie. La fenêtre du salon, c'est ce qui s'en approche le plus. Les rideaux sont fermés.",
      [dict(type="goto", toy="skylark", radius=10, **T("Skylark is staring at the curtains", "Alouette fixe les rideaux"), on_done=[say("ix_ws_start", False)]),
       dict(type="state", target="living_room.curtains", key="open", op="==", value=True, marker="living_room.window_sill", **T(
            "Open the living-room curtains", "Ouvre les rideaux du salon"),
            on_start=[{"do": "set_state", "id": "living_room.curtains", "patch": {"open": False}}]),
       dict(type="possess", kind="plane", toy="skylark", **T("Ride Skylark", "Prends le contrôle d'Alouette")),
       dict(type="goto", kind="plane", marker="living_room.window_sill", radius=10, **T("Land on the window sill", "Pose-toi sur le rebord de la fenêtre"),
            on_done=[say("ix_ws_sill")]),
       dict(type="unpossess", **T("Sit with her a while", "Reste un moment avec elle"), on_done=[say("ix_ws_done")])],
      {"ix_ws_start": {"mode": "radio", "lines": [
          L("skylark", "Pip. Behind those curtains there's a window, and behind the window there's outside. I'd just like to look. Just look.", "Pip. Derrière ces rideaux, il y a une fenêtre, et derrière la fenêtre, il y a dehors. J'aimerais juste regarder. Juste regarder.")]},
       "ix_ws_sill": {"mode": "scene", "lines": [
          L("skylark", "Pip. Look. A pigeon. A real one. It's just... sitting there. On nothing. On a wire. Like it's easy.", "Pip. Regarde. Un pigeon. Un vrai. Il est juste... posé là. Sur rien. Sur un fil. Comme si c'était facile."),
          L("skylark", "I was a present from Grandpa's airshow. He said 'one day she'll fly outside'. Then the window had a lock put on, because of Théo.", "J'étais un cadeau du meeting aérien de Papi. Il disait « un jour, elle volera dehors ». Et puis on a mis un verrou à la fenêtre, à cause de Théo.")]},
       "ix_ws_done": {"mode": "scene", "lines": [
           L("pip", "Do you wish you could go?", "Tu voudrais partir ?"),
           L("skylark", "Sometimes. But the pigeon has to find its own way home every night. I always know where mine is. ...I'll take the window seat, thank you. For now.", "Des fois. Mais le pigeon doit retrouver sa maison tout seul chaque soir. Moi, je sais toujours où est la mienne. ... Je prends le rebord de la fenêtre, merci. Pour l'instant.")]}},
      reward="k_ix_window")

# =====================================================================================================
# Chapter 5, the kitchen at night: Sam's midnight snack (and the third line of the sticky note in ch.6)
# =====================================================================================================
sam_m = {"kitchen.ixq_sam_1": [44, 0, 40], "kitchen.ixq_sam_2": [44, 0, -18], "kitchen.ixq_sam_3": [14, 0, -30], "kitchen.ixq_sam_4": [26, 0, 6],
         "kitchen.ixq_hide_table": [0, 0, 16], "kitchen.ixq_hide_bin": [-30, 0, 8], "kitchen.ixq_hide_bowls": [-34, 0, 26],
         "kitchen.ixq_fridge": [40, 0.5, -26]}
quest("ix_midnight_snack", 5, "kitchen", "c5_cat", "The Midnight Snack", "Le goûter de minuit",
      "Sam is up. Sam is in slippers. Sam is heading for the fridge, and in the fridge is a birthday cake.",
      "Sam est levé. Sam est en chaussons. Sam se dirige vers le frigo, et dans le frigo, il y a un gâteau d'anniversaire.",
      [dict(type="goto", marker="kitchen.door", radius=12, **T("Bramble heard slippers heading for the kitchen", "Bramble a entendu des chaussons aller vers la cuisine"),
            on_done=[say("ix_ms_start", False)]),
       dict(type="state", target="kitchen.light_switch", key="on", op="==", value=False, **T(
            "Kitchen light off: he won't see you in the dark", "Lumière de la cuisine éteinte : il ne te verra pas dans le noir"),
            on_start=[{"do": "set_state", "id": "kitchen.light_switch", "patch": {"on": True}}]),
       dict(type="evade", hazard="ixq_sam", marker="kitchen.ixq_fridge", radius=9, hides=["kitchen.ixq_hide_table", "kitchen.ixq_hide_bin", "kitchen.ixq_hide_bowls"],
            hide_radius=8, checkpoint="kitchen.door", **T(
            "Beat him to the fridge: freeze under the table, by the bin or by the bowls when he shuffles past",
            "Arrive au frigo avant lui : fige-toi sous la table, près de la poubelle ou des gamelles quand il passe"),
            on_start=[{"do": "hazard", "id": "ixq_sam", "look": "slippers", "path": ["kitchen.ixq_sam_1", "kitchen.ixq_sam_2", "kitchen.ixq_sam_3", "kitchen.ixq_sam_4"],
                       "speed": 8, "radius": 10, "pause": 3.5}],
            on_done=[{"do": "hazard_stop", "id": "ixq_sam"}, say("ix_ms_note")]),
       dict(type="talk", dialogue="ix_ms_done")],
      {"ix_ms_start": {"mode": "radio", "lines": [
          L("bramble", "Bramble to Pip. Sam's in the kitchen. In his slippers, with a fork. I repeat: with a fork. Inès's note is on the cake. He's going to read it and eat a candle anyway. Over.", "Bramble à Pip. Sam est dans la cuisine. En chaussons, avec une fourchette. Je répète : avec une fourchette. Le mot d'Inès est sur le gâteau. Il va le lire et manger une bougie quand même. Terminé.")]},
       "ix_ms_note": {"mode": "scene", "lines": [
           L("pip", "The note on the foil: 'SAM: this is NOT a snack. Love, Inès.' And under it, in Sam's writing, still wet: 'Just one candle? - S.'", "Le mot sur l'alu : « SAM : ce n'est PAS un goûter. Bisous, Inès. » Et dessous, de l'écriture de Sam, encore fraîche : « Juste une bougie ? - S. »"),
           L("pip", "There's a pencil on the shelf. It's taller than me. ...Right.", "Il y a un crayon sur l'étagère. Il est plus grand que moi. ... Bon.")]},
       "ix_ms_done": {"mode": "scene", "lines": [
           L("pip", "N. O. Full stop. In capitals, as big as a soldier can write.", "N. O. N. Point. En majuscules, aussi gros qu'un soldat peut écrire."),
           L("bramble", "He's reading it. He's... laughing. Quietly. He's putting the fork back. He said 'fair enough' to the fridge. Over.", "Il le lit. Il... rit. Tout doucement. Il remet la fourchette. Il a dit « d'accord, d'accord » au frigo. Terminé."),
           L("bramble", "Tomorrow they'll all think the other one wrote it. Best kind of mystery. Mmm.", "Demain, chacun croira que c'est l'autre qui l'a écrit. Le meilleur genre de mystère. Mmm.")]}},
      reward="k_ix_snack", markers=sam_m)

# =====================================================================================================
# Chapter 3, the hall on a golden afternoon: Corkbeard's lighthouse (darkness)
# =====================================================================================================
quest("ix_lighthouse", 3, "bathroom", "c3_tide", "Corkbeard's Lighthouse", "Le phare de Barbe-Bouchon",
      "Corkbeard says every proper harbour has a lighthouse. The bathroom has a light switch. He would like to make do.",
      "Barbe-Bouchon dit que tout port qui se respecte a un phare. La salle de bain a un interrupteur. Il veut bien s'en contenter.",
      [dict(type="goto", toy="corkbeard", radius=10, **T("Corkbeard wants a word about harbours", "Barbe-Bouchon veut te parler de ports"), on_done=[say("ix_lh_start", False)]),
       dict(type="state", target="bathroom.light_switch", key="on", op="==", value=False, **T(
            "Lights out over the harbour: switch the bathroom light off", "Extinction des feux sur le port : éteins la lumière de la salle de bain"),
            on_start=[{"do": "set_state", "id": "bathroom.light_switch", "patch": {"on": True}}],
            on_done=[say("ix_lh_dark", False)]),
       dict(type="possess", kind="pirate", toy="corkbeard", **T("Ride Corkbeard", "Prends le contrôle de Barbe-Bouchon")),
       dict(type="goto", kind="pirate", marker="bathroom.vanity_top", radius=10, **T("Climb to the top of the vanity: the lighthouse", "Monte en haut du meuble du lavabo : le phare"),
            on_done=[say("ix_lh_top")]),
       dict(type="state", target="bathroom.light_switch", key="on", op="==", value=True, **T(
            "Now light the lighthouse", "Maintenant, allume le phare"), on_done=[say("ix_lh_done")]),
       dict(type="unpossess", **T("Ashore", "À terre"))],
      {"ix_lh_start": {"mode": "radio", "lines": [
          L("corkbeard", "Arr. A harbour with no lighthouse is just a puddle with ambitions. Douse the lights, matey, and we'll make one.", "Arr. Un port sans phare, c'est juste une flaque qui a de l'ambition. Éteins les lumières, moussaillon, et on va en fabriquer un.")]},
       "ix_lh_dark": {"mode": "radio", "lines": [
           L("pip", "Dark. Just the tap dripping and the blue from the window. It does feel like the sea at night.", "Noir. Juste le robinet qui goutte et le bleu de la fenêtre. On se croirait vraiment sur la mer, la nuit.")]},
       "ix_lh_top": {"mode": "scene", "lines": [
           L("corkbeard", "Up here, see? Every boat in that bath steers by this spot. Grandpa Jules made clocks, you know. He said a lighthouse is just a clock that tells boats where, instead of when.", "Là-haut, tu vois ? Chaque bateau de cette baignoire se guide sur cet endroit. Papi Jules fabriquait des horloges, tu sais. Il disait qu'un phare, c'est juste une horloge qui dit aux bateaux où, au lieu de quand."),
           L("corkbeard", "He used to stand Noa on this very spot and say 'You're the lighthouse. Shine so I can find you.' Now hit the light, matey.", "Il mettait Noa debout juste ici et il disait « C'est toi le phare. Brille, que je te retrouve. » Allez, allume, moussaillon.")]},
       "ix_lh_done": {"mode": "scene", "lines": [
           L("corkbeard", "There she shines. ...Arr. Something in me eye. A bit of soap. Pirates get a lot of soap in the eye.", "La voilà qui brille. ... Arr. J'ai quelque chose dans l'œil. Un peu de savon. Les pirates prennent beaucoup de savon dans l'œil."),
           L("pip", "Of course, Captain.", "Bien sûr, capitaine.")]}},
      reward="k_ix_lighthouse")

# =====================================================================================================
# Post-game (after THE END): the last page, the reunion, the gold-only records
# =====================================================================================================
quest("ix_jules_last_page", 7, "hallway", "c7_key", "The Last Page", "La dernière page",
      "Seven kept Grandpa's notebook. One page was never read: it was stuck to the back cover with jam.",
      "Sept a gardé le carnet de Papi. Une page n'a jamais été lue : elle était collée à la couverture avec de la confiture.",
      [dict(type="goto", marker="hallway.stairs_top", radius=10, **T("Up the spiral stairs, one more time", "En haut de l'escalier en colimaçon, une dernière fois"),
            on_done=[say("ix_lp_start", False)]),
       dict(type="goto", marker="hallway.storage_box", radius=12, **T("The STORAGE box, where Lumen waited", "La boîte RANGEMENT, où Lumen attendait"),
            on_done=[say("ix_lp_page")]),
       dict(type="goto", marker="bedroom.ixc_lantern_home", radius=14, **T("Read it to Lumen, by Noa's bed", "Lis-la à Lumen, près du lit de Noa"),
            on_done=[say("ix_lp_done")])],
      {"ix_lp_start": {"mode": "radio", "lines": [
          L("seven", "Pip. The last page has unstuck. I have not read it. It says 'for the moon' at the top. Reading other people's post is not correct.", "Pip. La dernière page s'est décollée. Je ne l'ai pas lue. Il y a écrit « pour la lune » en haut. Lire le courrier des autres, ce n'est pas correct.")]},
       "ix_lp_page": {"mode": "scene", "lines": [
           L("pip", "Up here the box is just a box again. Lighter, somehow. ...The page says: 'Moon lamp. Wind gently: three turns, not four. Tell her stories. She is afraid of the dark too.'", "Ici, la boîte n'est plus qu'une boîte. Plus légère, on dirait. ... La page dit : « Lampe lune. Remonter doucement : trois tours, pas quatre. Lui raconter des histoires. Elle a peur du noir, elle aussi. »")]},
       "ix_lp_done": {"mode": "scene", "lines": [
           L("lumen_named", "...He knew. All those years, he knew I was afraid too. He wound me three turns, never four, and he told me about the clocks in his shop.", "... Il savait. Toutes ces années, il savait que moi aussi j'avais peur. Il me remontait de trois tours, jamais quatre, et il me parlait des horloges de sa boutique."),
           L("pip", "Then I'll tell you stories. I've got a lot now. A knight with his visor up. A robot who counts peas. A cat who can be distracted by fish.", "Alors je te raconterai des histoires. J'en ai plein maintenant. Un chevalier visière levée. Un robot qui compte les petits pois. Un chat qu'on distrait avec des poissons."),
           L("lumen_named", "Three turns, little soldier. Not four. And start with the cat.", "Trois tours, petit soldat. Pas quatre. Et commence par le chat.")]}},
      reward="k_ix_last_page", postgame=True)

# the reunion: every friend somewhere in the apartment, each with a line after the story. Memory: at most
# three toy kinds per room, one in the hall and one in the living room (the heaviest room) (every room borders the hall, two rooms load at once)
R = [("bramble", "teddy", "Bramble", "bedroom.bed_top", [0, 0, 0],
      "On Noa's bed, where I belong. She sleeps with the lantern on one side and me on the other. Two moons, she says. One of them is a bear. Mmm.",
      "Sur le lit de Noa, là où est ma place. Elle dort avec la lanterne d'un côté et moi de l'autre. Deux lunes, elle dit. L'une des deux est un ours. Mmm."),
     ("dash", "racer", "Dash", "bedroom.ixc_bounce_1", [0, 0, 0],
      "Morning post's delivered, rookie. Fastest round ever. Want to know my secret? I wasn't in a hurry.",
      "Courrier du matin livré, le bleu. Ma tournée la plus rapide. Tu veux mon secret ? J'étais pas pressé."),
     ("clash", "monkey", "Clash", "hallway.radiator_top", [0, 0, 0],
      "Tik tik, CLONK. The radiator and me are rehearsing for Christmas. You're on triangle.",
      "Tic tic, CLONG. Le radiateur et moi, on répète pour Noël. Toi, tu es au triangle."),
     ("seven", "robot", "Seven", "kitchen.fridge_top", [0, 0, 0],
      "I have counted the days since the night of the key. Eleven. I have also counted the bad nights since. Zero. That is my favourite number now.",
      "J'ai compté les jours depuis la nuit de la clé. Onze. J'ai aussi compté les mauvaises nuits depuis. Zéro. C'est mon chiffre préféré maintenant."),
     ("gobble", "dino", "Gobble", "kitchen.ixc_relay_1", [0, 0, 0],
      "I'm guarding the biscuit tin. From the outside. I've grown. ...Mostly from the outside.",
      "Je garde la boîte à biscuits. De l'extérieur. J'ai grandi. ... Surtout de l'extérieur."),
     ("corkbeard", "pirate", "Corkbeard", "bathroom.tub_rim", [0, 0, 0],
      "The lighthouse is lit every night now, matey. Noa does it herself. Arr. Soap in the eye again.",
      "Le phare est allumé tous les soirs maintenant, moussaillon. Noa le fait elle-même. Arr. Encore du savon dans l'œil."),
     ("coco", "doll", "Coco", "living_room.piano", [0, 0, 8],
      "Darling! The ribbon has been to three tea parties and a bath. It's never looked better. Neither have I.",
      "Mon chou ! Le ruban est allé à trois goûters et dans un bain. Il n'a jamais été aussi beau. Moi non plus."),
     ("wobble", "knight", "Sir Wobblesworth", "bathroom.door", [-8, 0, -8],
      "Visor up, Sir Pip! I have knighted the cat. She did not notice. That is the highest honour a cat can give.",
      "Visière levée, Sire Pip ! J'ai adoubé le chat. Elle n'a rien remarqué. C'est le plus grand honneur qu'un chat puisse accorder."),
     ("brick", "tank", "Brick", "kitchen.door", [-10, 0, -8],
      "Night shift's quiet now, Private. I keep doing it anyway. Somebody stays up, so everybody else can sleep.",
      "La garde de nuit est calme maintenant, soldat. Je continue quand même. Quelqu'un veille, pour que tout le monde puisse dormir."),
     ("skylark", "plane", "Skylark", "bedroom.window_sill", [0, 0, 0],
      "The pigeon came back. Every morning, same wire. We have an understanding. I wave a wing. It ignores me. Best friends.",
      "Le pigeon est revenu. Tous les matins, le même fil. On a un accord. Je fais coucou d'une aile. Il m'ignore. Meilleurs amis."),
     ("hush", "ninja", "Hush", "bathroom.vanity_top", [0, 0, 0],
      "...You found me. Nobody finds me. ...Good. Keep watch with me a minute.",
      "... Tu m'as trouvé. Personne ne me trouve. ... Bien. Monte la garde avec moi une minute.")]
objs, dlg, toys = [], {}, []
for tid, kind, name, marker, off, en, fr in R:
    toys.append({"id": "ix_re_" + tid, "type": kind, "name": name, "marker": marker, "offset": off})
    objs.append(dict(type="goto", toy="ix_re_" + tid, marker=marker, radius=10, **T("Find %s" % name, "Trouve %s" % ({"Sir Wobblesworth": "Sire Bancal", "Skylark": "Alouette", "Brick": "Brique", "Corkbeard": "Barbe-Bouchon", "Seven": "Sept", "Hush": "Chut"}.get(name, name))),
                     # memory: a friend found goes back to their own business (their kind's rig cache is freed;
                     # eleven kinds kept at once would pass the Low budget)
                     on_done=[say("ix_re_" + tid, False), {"do": "remove_toy", "toy": "ix_re_" + tid}]))
    dlg["ix_re_" + tid] = {"mode": "radio", "lines": [L(tid, en, fr)]}
objs.append(dict(type="talk", dialogue="ix_re_done"))
dlg["ix_re_done"] = {"mode": "scene", "lines": [
    L("pip", "Everyone. Every single one. In every room of the house.", "Tout le monde. Chacun d'eux. Dans chaque pièce de la maison."),
    L("bramble", "Bramble to Pip. That's what a toy box is, you know. Not the box. Everyone who knows where everyone else is. Over.", "Bramble à Pip. C'est ça, un coffre à jouets, tu sais. Pas la boîte. Tous ceux qui savent où sont tous les autres. Terminé."),
    L("pip", "Pip to Bramble. Received. ...Over and out.", "Pip à Bramble. Bien reçu. ... Terminé, à vous.")]}
quest("ix_toy_reunion", 7, "", "c7_key", "The Toy Box Reunion", "Les retrouvailles du coffre à jouets",
      "The house is warm again. Every friend Pip made is somewhere in the apartment. Go and find them all.",
      "La maison est de nouveau chaude. Chaque ami que Pip s'est fait est quelque part dans l'appartement. Va tous les retrouver.",
      objs, dlg, reward="k_ix_reunion", toys=toys, postgame=True,
      on_start=[{"do": "unlock", "id": "hallway.door_living_room"}, {"do": "set_state", "id": "hallway.door_living_room", "patch": {"open": True}}])
# memory: one friend out at a time (each part brings only the friend it looks for)
chain(json.load(open(os.path.join(SIDE, "ix_toy_reunion.json"), encoding="utf-8")), list(range(1, len(R))))

# gold-only records: four courses, the friend's own best to beat (all three medals at the record)
GOLD = [("ix_ch_bed_tunnel", "dash", "racer", "Dash", "Dash's Record", "Le record de Dash",
         "Dash's personal best on the under-bed express. Gold or nothing: he says silver is just a shiny way of losing.",
         "Le record personnel de Dash sur l'express sous le lit. L'or ou rien : il dit que l'argent, c'est juste une façon brillante de perdre."),
        ("ix_ch_kit_counter", "dash", "racer", "Dash", "Countertop Record", "Le record du plan de travail",
         "The countertop run, at Dash's pace. He did it with a crumb stuck in his wheel.", "Le parcours du plan de travail, au rythme de Dash. Il l'a fait avec une miette coincée dans la roue."),
        ("ix_ch_kit_launch", "seven", "robot", "Seven", "Perfect Trajectory", "La trajectoire parfaite",
         "Seven has recalculated the toaster launch. The margin for error is now zero. He finds this relaxing.", "Sept a recalculé le lancer du grille-pain. La marge d'erreur est maintenant nulle. Il trouve ça reposant."),
        ("ix_ch_bath_catwalk", "coco", "doll", "Coco", "Coco's Encore", "Le rappel de Coco",
         "The bath-rim catwalk, at the pace Coco walked it in her ribbon. Darling, she didn't even look down.", "Le défilé sur le bord de la baignoire, au rythme de Coco avec son ruban. Mon chou, elle n'a même pas regardé en bas.")]
GOLD_LINES = {
    "ix_ch_gold_bed_tunnel": {
        "intro": [L("dash", "My record. Set the morning after the key, with nobody watching. Beat it and I'll tell everyone. Lose and I'll tell everyone louder.", "Mon record. Établi le matin après la clé, sans personne pour regarder. Bats-le et je le dirai à tout le monde. Perds et je le dirai encore plus fort.")],
        "done": [L("dash", "...Okay. Okay okay okay. You're faster than me under a bed. I'm putting that on a sticker. A small one.", "... D'accord. D'accord d'accord d'accord. T'es plus rapide que moi sous un lit. Je vais mettre ça sur un autocollant. Un petit.")]},
    "ix_ch_gold_kit_counter": {
        "intro": [L("dash", "Countertop, full send. I did it with a crumb in my wheel. No excuses today: the crumbs are all gone. Seven counted.", "Le plan de travail, à fond. Je l'ai fait avec une miette dans la roue. Pas d'excuse aujourd'hui : il n'y a plus de miettes. Sept les a comptées.")],
        "done": [L("dash", "Gold! Proper gold! Don't tell the toaster. It thinks it's the fastest thing in this kitchen.", "De l'or ! Du vrai ! Le dis pas au grille-pain. Il se croit le plus rapide de la cuisine.")]},
    "ix_ch_gold_kit_launch": {
        "intro": [L("seven", "New calculation. Margin for error: zero. Probability of the sink: unchanged, and rude. Please land exactly where I say.", "Nouveau calcul. Marge d'erreur : zéro. Probabilité de l'évier : inchangée, et impolie. Atterris exactement là où je dis.")],
        "done": [L("seven", "Exact. I have nothing to correct. That has happened twice in my life. The other time was Grandpa's oil.", "Exact. Je n'ai rien à corriger. C'est arrivé deux fois dans ma vie. L'autre fois, c'était l'huile de Papi.")]},
    "ix_ch_gold_bath_catwalk": {
        "intro": [L("coco", "The encore, darling. Same rim, my pace, ribbon on. Nobody looks down at an encore. Especially not the performer.", "Le rappel, mon chou. Même rebord, mon rythme, ruban attaché. Personne ne regarde en bas pendant un rappel. Surtout pas l'artiste.")],
        "done": [L("coco", "Bravo. Bravo! Almost as good as me, darling. Almost.", "Bravo. Bravo ! Presque aussi bien que moi, mon chou. Presque.")]},
}
for src, tid, kind, name, title, title_fr, desc, desc_fr in GOLD:
    with open(os.path.join(SIDE, src + ".json"), encoding="utf-8") as f:
        b = json.load(f)
    g = copy.deepcopy(b)
    gid = src.replace("ix_ch_", "ix_ch_gold_")
    gold = max(5, int(round(b["medals"]["gold"] * 0.85)))
    g.update({"id": gid, "chapter": 7, "after": "c7_key", "title": title, "title_fr": title_fr, "desc": desc, "desc_fr": desc_fr,
              "medals": {"gold": gold, "silver": gold, "bronze": gold, "unit": "seconds"}, "postgame": True})
    for o in g["objectives"]:
        if o["type"] == "race":
            o["time"] = int(round(gold * 1.25))
            o["fail"], o["fail_fr"] = "Not a record. Again!", "Pas un record. Encore !"
        if o["type"] == "possess":
            o["toy"] = "ix_gold_" + tid
    room = b["start"].split(".")[0]
    g["toys"] = [{"id": "ix_gold_" + tid, "type": kind, "name": name, "marker": b["start"], "offset": [6, 0, 0]}]
    # the dialogue ids must be the variant's own, and so must the lines (no repeat of the original course's)
    ren = {k: k.replace(src, gid) for k in g.get("dialogue", {})}
    g["dialogue"] = {ren[k]: v for k, v in g.get("dialogue", {}).items()}
    for k in g["dialogue"]:
        part = "intro" if k.endswith("_intro") else "done"
        g["dialogue"][k] = {"mode": "scene", "lines": GOLD_LINES[gid][part]}
    s = json.dumps(g, ensure_ascii=False)
    for k, v in ren.items():
        s = s.replace('"%s"' % k, '"%s"' % v)
    write(json.loads(s))

# rewards in collectibles.json (the counters know them)
with open(COLL, encoding="utf-8") as f:
    coll = json.load(f)
have = {c["id"] for c in coll["sticker"]}
for r in REWARDS:
    if r not in have:
        coll["sticker"].append({"id": r, "room": "", "reward": True})
with open(COLL, "w", encoding="utf-8", newline="\n") as f:
    json.dump(coll, f, ensure_ascii=False, indent="\t")
    f.write("\n")
print("side quests written:", 10, "+ gold variants:", len(GOLD), "rewards:", len(REWARDS))
