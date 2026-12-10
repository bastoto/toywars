# French for the story lane (docs/STORY.md). Merged into strings.csv by make_csv.py (FR.update).
# Two sources:
#   1. the story data (assets/story/**/*.json): every "<key>" with a "<key>_fr" beside it, and every
#      dialogue line {"en", "fr"} -> collected automatically;
#   2. CODE: strings written in src/story/** (UI, toasts) -> listed below.
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "story"))

CODE = {
    "Story": "Histoire",
    "STORY": "HISTOIRE",
    "The Winding Key · one week in the apartment, one tiny soldier with a spark.": "La Clé du remontoir · une semaine dans l'appartement, un tout petit soldat et une étincelle.",
    "Slot %d": "Emplacement %d",
    "Chapter": "Chapitre",
    "Empty": "Vide",
    "finds": "trouvailles",
    "Continue": "Continuer",
    "New game": "Nouvelle partie",
    "Delete": "Supprimer",
    "Keep": "Garder",
    "Choose a difficulty.": "Choisis une difficulté.",
    "This replaces the save in this slot.": "Cela remplace la sauvegarde de cet emplacement.",
    "Easy": "Facile",
    "Normal": "Normal",
    "Hard": "Difficile",
    "Delete this save?": "Supprimer cette sauvegarde ?",
    "Your progress in this slot will be lost.": "Ta progression dans cet emplacement sera perdue.",
    "Journal": "Journal",
    "JOURNAL": "JOURNAL",
    "Quests": "Quêtes",
    "Map": "Plan",
    "Finds": "Trouvailles",
    "You": "Toi",
    "Hallway": "Couloir",
    "Pink: finds collected / hidden in the room.  Yellow: your objective.": "Rose : trouvailles ramassées / cachées dans la pièce.  Jaune : ton objectif.",
    "The Lost Platoon": "Le régiment perdu",
    "Pip's old bucket spilled years ago. Bring them home to the toy chest.": "Le vieux seau de Pip s'est renversé il y a des années. Ramène-les au coffre à jouets.",
    "Grandpa's Watch Parts": "Les pièces de la montre de Papi",
    "Gears and springs from Grandpa Jules's pocket watch, each with a note.": "Des engrenages et des ressorts de la montre de gousset de Papi Jules, chacun avec une note.",
    "Noa's Stickers": "Les autocollants de Noa",
    "Noa's little drawings, stuck where you'd least expect.": "Les petits dessins de Noa, collés là où on s'y attend le moins.",
    "Lost soldier": "Soldat perdu",
    "Watch part": "Pièce de montre",
    "Noa's sticker": "Autocollant de Noa",
    "New quest": "Nouvelle quête",
    "Side quest": "Quête annexe",
    "Quest complete": "Quête terminée",
    "Possession unlocked": "Nouveau jouet à contrôler",
    "New friend: %s": "Nouvel ami : %s",
    "Caught in the open! Back to cover.": "Pris à découvert ! Retour à l'abri.",
    "Grandpa's journal page": "Page du carnet de Papi",
    "Grandpa's Journal": "Le carnet de Papi",
    "Pages from Grandpa Jules's workshop journal, scattered through the apartment. Read in order, they tell how Lumen was made.": "Des pages du carnet d'atelier de Papi Jules, éparpillées dans l'appartement. Lues dans l'ordre, elles racontent comment Lumen a été fabriqué.",
    "Still hidden in this room": "Encore caché dans cette pièce",
    "Every find in the %s!": "Toutes les trouvailles : %s !",
    "Free Play": "Jeu libre",
    "Gold medal!": "Médaille d'or !",
    "Silver medal!": "Médaille d'argent !",
    "Bronze medal!": "Médaille de bronze !",
    "No medal this time": "Pas de médaille cette fois",
    "New best!": "Nouveau record !",
    "Try again: %s": "Réessayer : %s",
    "Start: %s": "Commencer : %s",
    "Challenges": "Défis",
    "Retry": "Réessayer",
    "Best: %s": "Record : %s",
    "Gold %s · Silver %s · Bronze %s": "Or %s · Argent %s · Bronze %s",
    "No challenge played yet. Friends around the apartment have some for you.": "Aucun défi joué pour l'instant. Tes amis dans l'appartement en ont pour toi.",
    "Got: %s": "Obtenu : %s",
    "Needs: %s": "Il faut : %s",
    "%d left": "encore %d",
    "Back at the checkpoint": "Retour au point de contrôle",
    "A / Space: next    B: skip": "A / Espace : suite    B : passer",
    "Chapter complete": "Chapitre terminé",
    "To be continued...": "À suivre...",
    "Too slow! Try again.": "Trop lent ! Recommence.",
    "It's stuck.": "C'est coincé.",
    "Needs a heavier toy": "Il faut un jouet plus lourd",
    "[E / Y]  ": "[E / Y]  ",
    "(protected)": "(protégé)",
    # toy ability readouts (GameText.hud_phrases)
    "PILLOW BAZOOKA": "BAZOOKA À OREILLERS", "SLAM READY": "ÉCRASEMENT PRÊT", "ROCKETS READY": "ROQUETTES PRÊTES",
    "BOMB READY": "BOMBE PRÊTE", "CANNON READY": "CANON PRÊT", "ROAR READY": "RUGISSEMENT PRÊT", "DASH READY": "SPRINT PRÊT",
    "HIGH-KICK READY": "COUP DE PIED PRÊT", "GUARD BROKEN!": "GARDE BRISÉE !", "OVERHEATED!": "SURCHAUFFE !",
    "RE-CORKING...": "REBOUCHAGE...", "RELOADING": "RECHARGEMENT", "CORK PISTOL": "PISTOLET À BOUCHON",
    "GLAM BLASTER": "BLASTER GLAMOUR", "x2 JUMP": "DOUBLE SAUT", "RE-CORK": "REBOUCHER", "HIGH-KICK": "COUP DE PIED",
    "HANDBAG": "SAC À MAIN", "CUTLASS": "SABRE", "CYMBALS": "CYMBALES", "ROCKETS": "ROQUETTES", "CANNON": "CANON",
    "SHIELD": "BOUCLIER", "SWORD": "ÉPÉE", "STARS": "ÉTOILES", "CORKS": "BOUCHONS", "BOOST": "TURBO", "HOVER": "VOL",
    "LASER": "LASER", "NITRO": "NITRO", "BOMB": "BOMBE", "SLAM": "ÉCRASEMENT", "DASH": "SPRINT", "BITE": "MORSURE",
    "ROAR": "RUGISSEMENT",
    "That toy is Dimmed: calm it down first": "Ce jouet est assombri : calme-le d'abord",
    "This toy is still fast asleep. Follow the story: it will wake when it's needed": "Ce jouet dort encore à poings fermés. Suis l'histoire : il se réveillera quand on aura besoin de lui",
    "Only a trooper fits": "Seul un soldat peut passer",
}


def _walk(node, out):
    if isinstance(node, dict):
        if "en" in node and "fr" in node and isinstance(node["en"], str):
            out[node["en"]] = node["fr"]
        for k, v in node.items():
            if isinstance(v, str) and (k + "_fr") in node and isinstance(node[k + "_fr"], str):
                out[v] = node[k + "_fr"]
            _walk(v, out)
    elif isinstance(node, list):
        for v in node:
            _walk(v, out)


def collect():
    out = dict(CODE)
    for root, _dirs, files in os.walk(DATA):
        for f in sorted(files):
            if f.endswith(".json"):
                with open(os.path.join(root, f), encoding="utf-8") as fh:
                    _walk(json.load(fh), out)
    return out


FR = collect()
