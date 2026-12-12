# -*- coding: utf-8 -*-
"""Toybox Takeover in-vehicle radio: stations, voices, scripts and music requests (the single source).

Everything here is original and invented: no real brand, product, person or trademarked toy name.
Read by tools/radio/build.py (voices, mixing, Ogg encode, src/core/radio_data.gd).

Segments
  kind   id | link | intro | ad | call | news | weather | traffic | song | jingle
  lines  [(voice, english, french), ...]  each line is one TTS clip; numbers are written in words
  bed    music id mixed quietly under the speech (MUSIC below), or None
  song   for kind "intro": the song this link introduces (the scheduler plays them back to back)
Songs and jingles are music files (language-neutral, shared by EN and FR).
"""

# ------------------------------------------------------------------------------------------------ voices
# Designed with Qwen3-TTS VoiceDesign from these descriptions (no recording of anyone). French takes are
# designed separately (same description + ACCENT_FR, a French reference line), never cloned from English.
ACCENT_FR = ("Speaks French as a native speaker from France, with natural metropolitan French pronunciation "
             "and intonation, no English or foreign accent at all.")

VOICES = {
    "dj_hits": {
        "who": "Candy Sparkle, Toybox Hits DJ",
        "design": "A bubbly, hyper young woman radio DJ in her twenties, bright and sparkly, fast and giggly, "
                  "huge smile in the voice, bubblegum pop radio host energy.",
        "ref": "Hi hi hi, toys! It's Candy, and you're on the brightest station in the whole toy box! Let's dance!",
        "ref_fr": "Coucou les jouets ! C'est Candy, et vous êtes sur la station la plus pétillante de tout le coffre ! On danse !",
        "seed": 4101,
    },
    "dj_rock": {
        "who": "Rusty, Plastic Rock DJ",
        "design": "A gravelly, raspy, smoky middle-aged male rock radio DJ, low and laid-back but intense, "
                  "cool and dry humour, late-night rock station voice.",
        "ref": "Yeah. This is Rusty. Crank it up, keep it loud, and never, ever say sorry to the neighbours.",
        "ref_fr": "Ouais. Ici Rusty. Montez le son, gardez ça fort, et ne vous excusez jamais auprès des voisins.",
        "seed": 4202,
    },
    "dj_bed": {
        "who": "Mister Snooze, Bedtime FM host",
        "design": "A very soft, slow, sleepy, warm and velvety deep male late-night radio host, almost whispering, "
                  "gentle and cosy, yawning a little, soothing.",
        "ref": "Good evening, little ones. It's late now. Get comfortable, close your eyes, and let the music carry you.",
        "ref_fr": "Bonsoir, les petits. Il est tard maintenant. Installez-vous bien, fermez les yeux, et laissez la musique vous bercer.",
        "seed": 4303,
    },
    "dj_talk": {
        "who": "Doctor Patch, Battery Talk host",
        "design": "A warm, caring, reassuring middle-aged woman talk-radio host, a kind advice therapist, "
                  "clear and calm with a touch of theatrical drama, friendly.",
        "ref": "Good afternoon, and welcome to the show. Take a deep breath. Tell me what's on your mind.",
        "ref_fr": "Bonjour, et bienvenue dans l'émission. Prenez une grande inspiration. Dites-moi ce qui vous tracasse.",
        "seed": 4404,
    },
    "news": {
        "who": "Newsreader, Battery Talk",
        "design": "A crisp, serious, formal male newsreader, clear diction, measured pace, very professional "
                  "broadcast voice, completely deadpan.",
        "ref": "Good afternoon. Here are the headlines. The kitchen remains closed this evening after an incident involving the toaster.",
        "ref_fr": "Bonjour. Voici les titres. La cuisine reste fermée ce soir après un incident impliquant le grille-pain.",
        "seed": 4505,
    },
    "dj_arcade": {
        "who": "Player One, Retro Arcade DJ",
        "design": "An enthusiastic, nerdy young man radio DJ, quick and playful, excited about video games, "
                  "a bit geeky, cheerful and punchy.",
        "ref": "Player One here, and the high score is still mine! Grab a controller, we're going to the next level!",
        "ref_fr": "Ici Joueur Un, et le meilleur score est toujours à moi ! Attrapez une manette, on passe au niveau suivant !",
        "seed": 4606,
    },
    "ad_m": {
        "who": "Commercial announcer (deep, trailer)",
        "design": "A deep, booming, dramatic male movie-trailer announcer, very low and resonant, "
                  "over-the-top serious, slow and epic.",
        "ref": "In a world where every toy must choose. One hero. One battery. One chance.",
        "ref_fr": "Dans un monde où chaque jouet doit choisir. Un héros. Une pile. Une seule chance.",
        "seed": 4707,
    },
    "ad_f": {
        "who": "Commercial announcer (bright, salesy)",
        "design": "A bright, cheesy, super salesy female TV commercial announcer, fast-talking and enthusiastic, "
                  "big fake smile, very upbeat.",
        "ref": "Wow! It's new! It's shiny! And it's only available for a limited time! Call now!",
        "ref_fr": "Waouh ! C'est nouveau ! C'est brillant ! Et c'est disponible pour une durée limitée ! Appelez vite !",
        "seed": 4808,
    },
    "caller_duck": {
        "who": "Caller: a small rubber duck",
        "design": "A small, squeaky, high-pitched and nervous comical cartoon voice, fast and fluttery, "
                  "a little breathless and very polite.",
        "ref": "Oh, hello! Hi! Is this thing on? Sorry, I'm a little nervous. I've never been on the radio before.",
        "ref_fr": "Oh, bonjour ! Salut ! Ça marche, là ? Pardon, je suis un peu nerveux. Je ne suis jamais passé à la radio.",
        "seed": 4909,
    },
    "caller_teddy": {
        "who": "Caller: an anxious old teddy bear",
        "design": "A big, deep, soft and gentle elderly male voice, slow and worried, anxious and trembling a little, "
                  "huge kind teddy bear.",
        "ref": "Hello, Doctor. I'm sorry to bother you. It's just... I haven't been sleeping well. Not since the noise started.",
        "ref_fr": "Bonjour, docteur. Pardon de vous déranger. C'est juste que... je dors mal. Depuis que le bruit a commencé.",
        "seed": 5010,
    },
    "caller_doll": {
        "who": "Caller: a posh, dramatic doll",
        "design": "A posh, dramatic, theatrical woman with a refined and haughty voice, elegant, offended, "
                  "melodramatic like a soap opera star.",
        "ref": "Darling, I simply cannot believe it. After everything I've done. The outrage. The absolute outrage.",
        "ref_fr": "Très chère, je n'arrive tout simplement pas à y croire. Après tout ce que j'ai fait. Quel scandale. Quel scandale absolu.",
        "seed": 5111,
    },
}

# ------------------------------------------------------------------------------------------------ music
# Composed with ACE-Step 1.5 (music-composer MCP). Songs ship (stereo Ogg); beds and stings are only mixed
# under speech. "dur" in seconds. Lyrics (when sung) are original. Never name existing works or artists.
MUSIC = {
    # --- 1 Toybox Hits
    "hits_wind_me_up": {"kind": "song", "station": "hits", "title": "Wind Me Up", "artist": "The Sparkle Twins",
        "title_fr": "Remonte-moi", "artist_fr": "The Sparkle Twins", "dur": 110, "bpm": 118, "key": "E major",
        "prompt": "bubblegum pop, bright synths, catchy female vocals, handclaps, glockenspiel accents, upbeat, sparkling, radio-friendly pop hit, polished production",
        "lyrics": "[verse]\nTurn my little key, I'm ready to go\nSpinning on the carpet, putting on a show\nClick click click, my gears are in tune\nDancing on the dresser by the light of the moon\n\n[chorus]\nWind me up, wind me up, I could dance all night\nWind me up, wind me up, till the morning light\nClick click click, I never stop\nWind me up and watch me pop\n\n[verse]\nBatteries are bright and my paint is new\nEvery little spring is in love with you\n\n[chorus]\nWind me up, wind me up, I could dance all night\nWind me up, wind me up, till the morning light\nClick click click, I never stop\nWind me up and watch me pop"},
    "hits_plastic_heart": {"kind": "song", "station": "hits", "title": "Plastic Heart", "artist": "Dolly Dazzle",
        "title_fr": "Cœur en plastique", "artist_fr": "Dolly Dazzle", "dur": 105, "bpm": 84, "key": "A major",
        "prompt": "sweet pop ballad, soft piano, warm strings, gentle female vocals, heartfelt, dreamy, light drums, emotional teen pop",
        "lyrics": "[verse]\nLeft out in the garden when the rain came down\nWaiting by the sandbox for you to come around\n\n[chorus]\nI've got a plastic heart, but it beats for you\nBend it, drop it, it's still true\nPlastic heart, I won't break in two\n\n[bridge]\nEven with a scratch, even with a dent\nEvery little moment was a moment well spent\n\n[chorus]\nI've got a plastic heart, but it beats for you\nBend it, drop it, it's still true\nPlastic heart, I won't break in two"},
    "hits_bounce": {"kind": "song", "station": "hits", "title": "Bounce Bounce", "artist": "The Bouncy Balls",
        "title_fr": "Rebondis", "artist_fr": "Les Balles Rebondissantes", "dur": 105, "bpm": 124, "key": "G major",
        "prompt": "energetic dance pop, punchy four-on-the-floor beat, bouncy synth bass, group vocals, playful, party, bright and fun",
        "lyrics": "[verse]\nOff the wall and off the floor\nBouncing higher than before\nHit the lamp and hit the door\nEveryone is shouting more\n\n[chorus]\nBounce bounce, hit the ceiling\nBounce bounce, what a feeling\nRolling under the sofa, we don't care\nBounce bounce, everywhere\n\n[chorus]\nBounce bounce, hit the ceiling\nBounce bounce, what a feeling\nRolling under the sofa, we don't care\nBounce bounce, everywhere"},
    "hits_jingle": {"kind": "jingle", "station": "hits", "dur": 12, "bpm": 120, "key": "E major",
        "prompt": "radio station jingle, bubblegum pop, bright female choir singing, synth sparkle, short and catchy, big finish",
        "lyrics": "[chorus]\nToy-box Hits!\nNinety-nine point nine!"},
    "hits_bed": {"kind": "bed", "station": "hits", "dur": 60, "bpm": 120, "key": "E major",
        "prompt": "upbeat bubblegum pop instrumental, bright synths, handclaps, light and bouncy, radio DJ background bed"},
    # --- 2 Plastic Rock
    "rock_batteries": {"kind": "song", "station": "rock", "title": "Batteries Not Included", "artist": "The Loose Screws",
        "title_fr": "Piles non fournies", "artist_fr": "Les Vis Desserrées", "dur": 100, "bpm": 168, "key": "E major",
        "prompt": "fast pop punk, distorted power chords, driving drums, shouted energetic male vocals, gang vocals, raw garage energy",
        "lyrics": "[verse]\nTook me out the box on my birthday morning\nTwisted off my ties with no kind of warning\nPressed my button once and nothing happened\nDaddy read the label and he started laughing\n\n[chorus]\nBatteries not included!\nBatteries not included!\nI'm a toy with no power, I'm a toy with no juice\nBatteries not included, what's the use!\n\n[chorus]\nBatteries not included!\nBatteries not included!\nI'm a toy with no power, I'm a toy with no juice\nBatteries not included, what's the use!"},
    "rock_glued": {"kind": "song", "station": "rock", "title": "Glued Back Together", "artist": "Kid Kaboom",
        "title_fr": "Recollé", "artist_fr": "Kid Kaboom", "dur": 110, "bpm": 126, "key": "D major",
        "prompt": "anthemic arena rock, big electric guitars, pounding drums, powerful male rock vocals, fist-pumping, triumphant",
        "lyrics": "[verse]\nFell off the table on a Saturday night\nBroke into pieces but I put up a fight\nA drop of glue, a little tape\nI'm back in shape\n\n[chorus]\nI'm glued back together, stronger than before\nA little bit crooked, but I'm back for more\nGlued back together, standing on the floor\n\n[chorus]\nI'm glued back together, stronger than before\nA little bit crooked, but I'm back for more\nGlued back together, standing on the floor"},
    "rock_under_bed": {"kind": "song", "station": "rock", "title": "Under the Bed", "artist": "Dust Bunny Doom",
        "title_fr": "Sous le lit", "artist_fr": "Dust Bunny Doom", "dur": 105, "bpm": 92, "key": "E minor",
        "prompt": "heavy stoner rock, slow crushing riffs, fuzzy bass, big drums, deep dramatic male vocals, dark but playful",
        "lyrics": "[verse]\nDown in the darkness where the lost toys go\nSocks and crumbs and a lonely yo-yo\n\n[chorus]\nUnder the bed, under the bed\nThe dust is rising, the monsters fled\nUnder the bed, under the bed\nWe rule the shadows, enough said\n\n[chorus]\nUnder the bed, under the bed\nThe dust is rising, the monsters fled\nUnder the bed, under the bed\nWe rule the shadows, enough said"},
    "rock_jingle": {"kind": "jingle", "station": "rock", "dur": 12, "bpm": 140, "key": "E major",
        "prompt": "radio station jingle, hard rock, screaming guitar riff, gritty male vocals shouting, short, huge drum fill ending",
        "lyrics": "[chorus]\nPlastic Rock!\nOne-oh-one point five!"},
    "rock_bed": {"kind": "bed", "station": "rock", "dur": 60, "bpm": 110, "key": "E major",
        "prompt": "laid-back rock instrumental, crunchy electric guitar riff, steady drums, bass groove, cool radio DJ background bed"},
    # --- 3 Bedtime FM
    "bed_music_box_moon": {"kind": "song", "station": "bed", "title": "Music Box Moon", "artist": "The Night-Lights",
        "title_fr": "Lune de boîte à musique", "artist_fr": "Les Veilleuses", "dur": 115, "bpm": 72, "key": "F major",
        "prompt": "lo-fi hip hop, music box melody, soft vinyl crackle, mellow Rhodes piano, gentle boom bap drums, sleepy, cosy, relaxed",
        "lyrics": None},
    "bed_windowsill_jazz": {"kind": "song", "station": "bed", "title": "Windowsill Jazz", "artist": "Teddy and the Slippers",
        "title_fr": "Jazz du rebord de fenêtre", "artist_fr": "Nounours et les Chaussons", "dur": 115, "bpm": 80, "key": "B flat major",
        "prompt": "soft late-night jazz trio, brushed drums, upright bass, gentle piano, warm, intimate, calm, smoky lounge",
        "lyrics": None},
    "bed_button_eyes": {"kind": "song", "station": "bed", "title": "Close Your Button Eyes", "artist": "Mama Mitten",
        "title_fr": "Ferme tes yeux en boutons", "artist_fr": "Mama Mitten", "dur": 105, "bpm": 66, "key": "C major",
        "prompt": "gentle lullaby, soft hushed female vocals, celesta, harp, warm strings, very calm, tender, dreamy",
        "lyrics": "[verse]\nClose your button eyes, little bear\nThe moon is in the window and it's waiting there\nThe cars are parked, the blocks are stacked\nThe night-light hums, the soldiers nap\n\n[chorus]\nSleep, sleep, the toy box is deep\nSleep, sleep, your dreams are yours to keep\n\n[chorus]\nSleep, sleep, the toy box is deep\nSleep, sleep, your dreams are yours to keep"},
    "bed_jingle": {"kind": "jingle", "station": "bed", "dur": 12, "bpm": 70, "key": "F major",
        "prompt": "soft radio station jingle, dreamy, music box and harp, hushed gentle choir humming, calm sleepy, short",
        "lyrics": "[chorus]\nBedtime F M\nSweet dreams"},
    "bed_bed": {"kind": "bed", "station": "bed", "dur": 60, "bpm": 70, "key": "F major",
        "prompt": "very soft ambient lullaby instrumental, music box, warm pads, slow and sleepy, quiet radio background bed"},
    # --- 4 Battery Talk
    "talk_bed": {"kind": "bed", "station": "talk", "dur": 60, "bpm": 96, "key": "C major",
        "prompt": "light talk radio background music, soft piano and pizzicato strings, friendly, gentle, unobtrusive, warm"},
    "talk_news_bed": {"kind": "bed", "station": "talk", "dur": 50, "bpm": 120, "key": "D minor",
        "prompt": "news broadcast background music, urgent synth pulses, ticking percussion, serious, steady, newsroom bed"},
    "talk_jingle": {"kind": "jingle", "station": "talk", "dur": 10, "bpm": 110, "key": "C major",
        "prompt": "talk radio station jingle, warm a cappella choir singing, short, friendly, bright brass sting at the end",
        "lyrics": "[chorus]\nBattery Talk!\nTalk to us!"},
    "talk_theme": {"kind": "song", "station": "talk", "title": "Battery Talk Theme", "artist": "The House Band",
        "title_fr": "Générique de Piles et Paroles", "artist_fr": "L'orchestre maison", "dur": 75, "bpm": 100, "key": "C major",
        "prompt": "cheerful talk show theme, jazzy big band, walking bass, muted trumpets, playful, light, retro radio",
        "lyrics": None},
    # --- 5 Retro Arcade
    "arcade_bonus": {"kind": "song", "station": "arcade", "title": "Bonus Stage", "artist": "Chip Chop",
        "title_fr": "Niveau bonus", "artist_fr": "Chip Chop", "dur": 100, "bpm": 150, "key": "C major",
        "prompt": "upbeat chiptune, 8-bit video game music, square wave lead, arpeggios, fast and happy, retro arcade bonus level",
        "lyrics": None},
    "arcade_boss": {"kind": "song", "station": "arcade", "title": "Boss of the Kitchen", "artist": "Chip Chop",
        "title_fr": "Le boss de la cuisine", "artist_fr": "Chip Chop", "dur": 100, "bpm": 160, "key": "A minor",
        "prompt": "intense chiptune boss battle, 8-bit, driving bass arpeggios, dramatic square leads, fast noise drums, epic retro",
        "lyrics": None},
    "arcade_high_score": {"kind": "song", "station": "arcade", "title": "High Score", "artist": "Pixel Kitty",
        "title_fr": "Meilleur score", "artist_fr": "Pixel Kitty", "dur": 100, "bpm": 112, "key": "F major",
        "prompt": "chill chiptune, 8-bit, warm square wave melody, gentle arpeggios, relaxed groove, nostalgic high score screen",
        "lyrics": None},
    "arcade_jingle": {"kind": "jingle", "station": "arcade", "dur": 10, "bpm": 140, "key": "C major",
        "prompt": "8-bit radio station jingle, chiptune fanfare, coin sound, power-up arpeggio, short and punchy",
        "lyrics": None},
    "arcade_bed": {"kind": "bed", "station": "arcade", "dur": 60, "bpm": 120, "key": "C major",
        "prompt": "light chiptune instrumental loop, 8-bit, bouncy bass, soft square lead, playful radio DJ background bed"},
    # --- ad beds (shared)
    "ad_bed_bright": {"kind": "bed", "station": "", "dur": 45, "bpm": 128, "key": "G major",
        "prompt": "cheesy upbeat commercial jingle music, ukulele, whistling, glockenspiel, handclaps, happy advertising bed"},
    "ad_bed_epic": {"kind": "bed", "station": "", "dur": 45, "bpm": 90, "key": "D minor",
        "prompt": "epic cinematic movie trailer music, big drums, dramatic orchestra, brass hits, tense build, overly serious"},
    "ad_bed_calm": {"kind": "bed", "station": "", "dur": 45, "bpm": 92, "key": "C major",
        "prompt": "calm infomercial background music, soft electric piano, light pads, gentle, reassuring, corporate"},
}

# ------------------------------------------------------------------------------------------------ stations
STATIONS = [
    {"id": "hits", "num": 1, "freq": "99.9", "name_en": "Toybox Hits", "name_fr": "Tubes du Coffre",
     "tag_en": "Bubblegum pop, all day", "tag_fr": "Pop acidulée non-stop", "dj": "Candy Sparkle", "dj_fr": "Candy Paillette",
     "color": "#ff6fcf", "bed": "hits_bed", "pattern": "music"},
    {"id": "rock", "num": 2, "freq": "101.5", "name_en": "Plastic Rock", "name_fr": "Rock Plastique",
     "tag_en": "Rock and punk for action figures", "tag_fr": "Rock et punk pour figurines", "dj": "Rusty", "dj_fr": "Rusty",
     "color": "#ff7a2e", "bed": "rock_bed", "pattern": "music"},
    {"id": "bed", "num": 3, "freq": "88.0", "name_en": "Bedtime FM", "name_fr": "Radio Doudou",
     "tag_en": "Lullabies and late-night jazz", "tag_fr": "Berceuses et jazz de minuit", "dj": "Mister Snooze", "dj_fr": "Monsieur Roupillon",
     "color": "#8f8cff", "bed": "bed_bed", "pattern": "music"},
    {"id": "talk", "num": 4, "freq": "1.5 V", "name_en": "Battery Talk", "name_fr": "Piles et Paroles",
     "tag_en": "News, weather and feelings", "tag_fr": "Infos, météo et émotions", "dj": "Doctor Patch", "dj_fr": "Docteur Rustine",
     "color": "#35d6b4", "bed": "talk_bed", "pattern": "talk"},
    {"id": "arcade", "num": 5, "freq": "64.0", "name_en": "Retro Arcade", "name_fr": "Arcade Rétro",
     "tag_en": "Chiptune, 8 bits, zero lag", "tag_fr": "Chiptune, 8 bits, zéro latence", "dj": "Player One", "dj_fr": "Joueur Un",
     "color": "#7be04a", "bed": "arcade_bed", "pattern": "music"},
]


def S(id, kind, lines, bed=None, song=None, stations=None):
    return {"id": id, "kind": kind, "lines": lines, "bed": bed, "song": song, "stations": stations}


SEGMENTS = [
    # ============================================================ 1 TOYBOX HITS (Candy Sparkle)
    S("hits_id1", "id", [("dj_hits", "You're listening to Toybox Hits, ninety-nine point nine! All hits, all day, batteries included!",
                          "Vous écoutez Tubes du Coffre, quatre-vingt-dix-neuf neuf ! Que des tubes, toute la journée, piles comprises !")], "hits_bed"),
    S("hits_id2", "id", [("dj_hits", "Toybox Hits! So catchy, the kid will hum it for six years!",
                          "Tubes du Coffre ! Tellement entraînant que le petit va le fredonner pendant six ans !")], "hits_bed"),
    S("hits_id3", "id", [("dj_hits", "Toybox Hits. Now with extra glitter. Sorry, the glitter is permanent.",
                          "Tubes du Coffre. Maintenant avec encore plus de paillettes. Désolée, les paillettes, ça ne part jamais.")], "hits_bed"),
    S("hits_link1", "link", [("dj_hits", "Hi hi hi, toys! Candy Sparkle here, with you all afternoon!",
                              "Coucou les jouets ! C'est Candy Paillette, avec vous tout l'après-midi !"),
                             ("dj_hits", "If you're stuck under the bed, turn it up! The dust bunnies can't dance. But you can!",
                              "Si vous êtes coincés sous le lit, montez le son ! Les moutons de poussière ne savent pas danser. Mais vous, oui !")], "hits_bed"),
    S("hits_link2", "link", [("dj_hits", "Big shout-out to the yo-yo in the hallway. Up, down, up, down... Honey, pick a lane!",
                              "Gros bisous au yo-yo du couloir. En haut, en bas, en haut, en bas... Chéri, décide-toi !")], "hits_bed"),
    S("hits_link3", "link", [("dj_hits", "Quick reminder: if a human walks in, freeze! Do your best floppy pose!",
                              "Petit rappel : si un humain entre, on ne bouge plus ! Votre plus belle pose toute molle !"),
                             ("dj_hits", "Ooh, I love a floppy pose.", "Oh, j'adore les poses toutes molles.")], "hits_bed"),
    S("hits_link4", "link", [("dj_hits", "Hot gossip! Word on the shelf is, the new doll has real hair. Real hair, people!",
                              "Potin brûlant ! Sur l'étagère, on raconte que la nouvelle poupée a de vrais cheveux. De vrais cheveux !"),
                             ("dj_hits", "The rest of us got ours painted on. It's fine. I'm fine!",
                              "Nous, on a eu des cheveux peints. Ça va. Tout va bien !")], "hits_bed"),
    S("hits_link5", "link", [("dj_hits", "Driving something with wheels right now? Windows down, volume up, and mind the cat!",
                              "Vous conduisez un truc à roulettes en ce moment ? Vitres baissées, son à fond, et attention au chat !")], "hits_bed"),
    S("hits_intro1", "intro", [("dj_hits", "And here's the number one song in every toy box this week! Wind it up!",
                                "Et voici le numéro un de tous les coffres à jouets cette semaine ! On remonte la clé !")], "hits_bed", "hits_wind_me_up"),
    S("hits_intro2", "intro", [("dj_hits", "Now a slow one, for all the toys who got left at the park. We love you. Someone will come back. Probably.",
                                "Maintenant, un slow pour tous les jouets oubliés au parc. On vous aime. Quelqu'un va revenir. Sûrement.")], "hits_bed", "hits_plastic_heart"),
    S("hits_intro3", "intro", [("dj_hits", "Here's The Bouncy Balls with their new single! Try not to roll under the fridge!",
                                "Voici les Balles Rebondissantes avec leur nouveau single ! Essayez de ne pas rouler sous le frigo !")], "hits_bed", "hits_bounce"),

    # ============================================================ 2 PLASTIC ROCK (Rusty)
    S("rock_id1", "id", [("dj_rock", "Plastic Rock, one-oh-one point five. Turn it up till the batteries rattle.",
                          "Rock Plastique, cent un cinq. Montez le son jusqu'à ce que les piles tremblent.")], "rock_bed"),
    S("rock_id2", "id", [("dj_rock", "Plastic Rock. Loud enough to wake the baby. Don't wake the baby.",
                          "Rock Plastique. Assez fort pour réveiller le bébé. Ne réveillez pas le bébé.")], "rock_bed"),
    S("rock_id3", "id", [("dj_rock", "You're on Plastic Rock. No ballads. No lullabies. No mercy.",
                          "Vous êtes sur Rock Plastique. Pas de slows. Pas de berceuses. Pas de pitié.")], "rock_bed"),
    S("rock_link1", "link", [("dj_rock", "This is Rusty, coming at you from the top of the wardrobe. Yeah. I climbed it. Took me three days.",
                              "Ici Rusty, en direct du haut de l'armoire. Ouais. J'ai grimpé. Ça m'a pris trois jours.")], "rock_bed"),
    S("rock_link2", "link", [("dj_rock", "Respect to every action figure out there missing an arm. Rock and roll doesn't need two arms. It needs heart.",
                              "Respect à toutes les figurines qui ont perdu un bras. Le rock'n'roll n'a pas besoin de deux bras. Il a besoin de cœur.")], "rock_bed"),
    S("rock_link3", "link", [("dj_rock", "Somebody called in asking for something calmer. Listen, pal. This is Plastic Rock. Calm is on another frequency.",
                              "Quelqu'un a appelé pour demander un truc plus calme. Écoute, mon pote. Ici, c'est Rock Plastique. Le calme, c'est sur une autre fréquence.")], "rock_bed"),
    S("rock_link4", "link", [("dj_rock", "Fun fact. The vacuum cleaner is the loudest band in the house. They've never played one song I like.",
                              "Le saviez-vous ? L'aspirateur est le groupe le plus bruyant de la maison. Ils n'ont jamais joué une seule chanson que j'aime.")], "rock_bed"),
    S("rock_link5", "link", [("dj_rock", "The cat knocked me off the shelf again last night. Landed on my feet. Well. On my head. Same thing, when you're plastic.",
                              "Le chat m'a encore fait tomber de l'étagère cette nuit. J'ai atterri sur mes pieds. Enfin, sur ma tête. Pour du plastique, c'est pareil.")], "rock_bed"),
    S("rock_intro1", "intro", [("dj_rock", "Here's a punk anthem from The Loose Screws. Batteries not included. Never were.",
                                "Voici un hymne punk des Vis Desserrées. Piles non fournies. Elles ne l'ont jamais été.")], "rock_bed", "rock_batteries"),
    S("rock_intro2", "intro", [("dj_rock", "This one goes out to everybody who's been dropped, cracked, and glued back together. You still rock.",
                                "Celle-ci est pour tous ceux qui ont été lâchés, fêlés, et recollés. Vous assurez toujours.")], "rock_bed", "rock_glued"),
    S("rock_intro3", "intro", [("dj_rock", "Something heavy now. Straight from the dark under the bed, it's Dust Bunny Doom.",
                                "Un truc lourd maintenant. Tout droit des ténèbres sous le lit, voici Dust Bunny Doom.")], "rock_bed", "rock_under_bed"),

    # ============================================================ 3 BEDTIME FM (Mister Snooze)
    S("bed_id1", "id", [("dj_bed", "Bedtime FM. Eighty-eight point zero. Shhh. Shhhh.",
                         "Radio Doudou. Quatre-vingt-huit. Chut. Chuuut.")], "bed_bed"),
    S("bed_id2", "id", [("dj_bed", "Bedtime FM. The softest station in the house. Now with extra fluff.",
                         "Radio Doudou. La station la plus douce de la maison. Avec encore plus de peluche.")], "bed_bed"),
    S("bed_id3", "id", [("dj_bed", "You're listening to Bedtime FM. Please don't fall asleep at the wheel.",
                         "Vous écoutez Radio Doudou. Merci de ne pas vous endormir au volant.")], "bed_bed"),
    S("bed_link1", "link", [("dj_bed", "Good evening, little ones. This is Mister Snooze. Tonight's first dedication is from a sock puppet, to the other sock.",
                             "Bonsoir, les petits. Ici Monsieur Roupillon. Première dédicace de la soirée : d'une marionnette chaussette, à l'autre chaussette."),
                            ("dj_bed", "Wherever you went... the dryer misses you too.",
                             "Où que tu sois partie... le sèche-linge pense à toi, lui aussi.")], "bed_bed"),
    S("bed_link2", "link", [("dj_bed", "A dedication from Teddy, on the top bunk, to Bunny, on the bottom bunk.",
                             "Une dédicace de Nounours, en haut des lits superposés, pour Lapinou, en bas."),
                            ("dj_bed", "He says: sorry for the kicking. It was a dream about carrots.",
                             "Il dit : pardon pour les coups de pied. C'était un rêve de carottes.")], "bed_bed"),
    S("bed_link3", "link", [("dj_bed", "Remember, toys. If the night-light flickers, it's just tired. Like all of us. Mmm.",
                             "N'oubliez pas, les jouets. Si la veilleuse clignote, c'est qu'elle est fatiguée. Comme nous tous. Mmm.")], "bed_bed"),
    S("bed_link4", "link", [("dj_bed", "A little tip for a good night's sleep. Count wind-up sheep. One... click. Two... click.",
                             "Un petit conseil pour bien dormir. Comptez les moutons mécaniques. Un... clic. Deux... clic."),
                            ("dj_bed", "Oh. Sorry. I nodded off there.", "Oh. Pardon. Je me suis assoupi.")], "bed_bed"),
    S("bed_link5", "link", [("dj_bed", "It's late. The fridge is humming. The clock is ticking. And somewhere, a little toy car is driving very, very slowly.",
                             "Il est tard. Le frigo ronronne. L'horloge fait tic-tac. Et quelque part, une petite voiture roule très, très doucement."),
                            ("dj_bed", "That's you. Drive safe.", "C'est vous. Prudence sur la route.")], "bed_bed"),
    S("bed_intro1", "intro", [("dj_bed", "And now, something soft, from the bottom of the music box.",
                               "Et maintenant, un air tout doux, venu du fond de la boîte à musique.")], "bed_bed", "bed_music_box_moon"),
    S("bed_intro2", "intro", [("dj_bed", "A little jazz, for the toys still awake on the windowsill.",
                               "Un peu de jazz, pour les jouets encore réveillés sur le rebord de la fenêtre.")], "bed_bed", "bed_windowsill_jazz"),
    S("bed_intro3", "intro", [("dj_bed", "Close your button eyes. This one's a lullaby.",
                               "Fermez vos yeux en boutons. Voici une berceuse.")], "bed_bed", "bed_button_eyes"),

    # ============================================================ 4 BATTERY TALK (Doctor Patch + callers + news)
    S("talk_id1", "id", [("dj_talk", "Battery Talk. Real talk, for real toys. Big batteries and small batteries welcome.",
                          "Piles et Paroles. De vraies paroles pour de vrais jouets. Petites et grosses piles bienvenues.")], "talk_bed"),
    S("talk_id2", "id", [("news", "You're listening to Battery Talk. If your voice box still works, give us a call.",
                          "Vous écoutez Piles et Paroles. Si votre boîte à voix marche encore, appelez-nous.")], "talk_bed"),
    S("talk_id3", "id", [("dj_talk", "Battery Talk. News, weather, and feelings. Mostly feelings.",
                          "Piles et Paroles. Les infos, la météo, et les émotions. Surtout les émotions.")], "talk_bed"),
    S("talk_link1", "link", [("dj_talk", "Good afternoon, I'm Doctor Patch, and this is Battery Talk. The only show where nobody gets put back in the box.",
                              "Bonjour, ici le docteur Rustine, et vous écoutez Piles et Paroles. La seule émission où personne ne retourne dans le carton."),
                             ("dj_talk", "The lines are open. Let's talk.", "Le standard est ouvert. Parlons-en.")], "talk_bed"),
    S("talk_link2", "link", [("dj_talk", "Before the next caller, a thought for today. A scratch is not the end. A scratch is a story.",
                              "Avant le prochain appel, une pensée pour aujourd'hui. Une rayure, ce n'est pas la fin. Une rayure, c'est une histoire.")], "talk_bed"),
    S("talk_call_sofa", "call", [
        ("dj_talk", "Line one, you're on Battery Talk.", "Ligne un, vous êtes sur Piles et Paroles."),
        ("caller_duck", "Hi, Doctor! Long-time listener. I've been under the sofa since Tuesday.",
         "Bonjour, docteur ! Je vous écoute depuis toujours. Je suis sous le canapé depuis mardi."),
        ("dj_talk", "Oh dear. What can you see down there?", "Oh, mon pauvre. Qu'est-ce que vous voyez, là-dessous ?"),
        ("caller_duck", "A crayon, two raisins, and a coin. The raisins are getting... wrinkly.",
         "Un crayon, deux raisins secs et une pièce. Les raisins deviennent tout... ridés."),
        ("dj_talk", "Raisins are always wrinkly, sweetie.", "Les raisins secs sont toujours ridés, mon chou."),
        ("caller_duck", "Oh! Oh, that's a relief.", "Ah ! Ah, ça me rassure."),
        ("dj_talk", "Here's what you do. Squeak. Loudly. Every time the dog walks by. Somebody will move the sofa eventually. Usually at Christmas.",
         "Voilà ce que vous allez faire. Couinez. Fort. À chaque fois que le chien passe. Quelqu'un finira par déplacer le canapé. En général, à Noël."),
    ], "talk_bed"),
    S("talk_call_vacuum", "call", [
        ("dj_talk", "Line two, go ahead.", "Ligne deux, je vous écoute."),
        ("caller_teddy", "Doctor, it's every Saturday. The roaring. The sucking. It took my left button eye in March.",
         "Docteur, c'est tous les samedis. Le grondement. L'aspiration. Il m'a pris mon œil bouton gauche en mars."),
        ("dj_talk", "The vacuum cleaner.", "L'aspirateur."),
        ("caller_teddy", "Don't say its name!", "Ne dites pas son nom !"),
        ("dj_talk", "Okay, okay. Breathe. Do you have stuffing?", "D'accord, d'accord. Respirez. Vous êtes rembourré ?"),
        ("caller_teddy", "Yes. Lots.", "Oui. Beaucoup."),
        ("dj_talk", "Then you're too big to be swallowed. Say it with me. I am too fluffy to fit.",
         "Alors vous êtes trop gros pour être avalé. Répétez après moi. Je suis trop moelleux pour passer."),
        ("caller_teddy", "I am too fluffy to fit... Oh. Oh, that does feel better.",
         "Je suis trop moelleux pour passer... Oh. Oh, ça fait du bien."),
    ], "talk_bed"),
    S("talk_call_regift", "call", [
        ("dj_talk", "Line three, you're live.", "Ligne trois, vous êtes à l'antenne."),
        ("caller_doll", "Doctor, I was a birthday present. For a lovely little girl. And then... she wrapped me up again. And gave me to her cousin!",
         "Docteur, j'étais un cadeau d'anniversaire. Pour une adorable petite fille. Et puis... elle m'a remballée. Et m'a offerte à sa cousine !"),
        ("dj_talk", "Ah. You've been regifted.", "Ah. On vous a offerte deux fois."),
        ("caller_doll", "I still have the first price tag on my foot! The humiliation!",
         "J'ai encore la première étiquette de prix sous le pied ! Quelle humiliation !"),
        ("dj_talk", "Darling, listen to me. You were so special, she had to give you away twice.",
         "Ma chère, écoutez-moi. Vous étiez si précieuse qu'elle a dû vous offrir deux fois."),
        ("caller_doll", "Twice. Yes. I am twice as special. Thank you, Doctor.",
         "Deux fois. Oui. Je suis deux fois plus précieuse. Merci, docteur."),
    ], "talk_bed"),
    S("talk_call_dog", "call", [
        ("dj_talk", "Line four, you're on the air.", "Ligne quatre, vous êtes à l'antenne."),
        ("caller_duck", "Doctor, the dog thinks I'm his. He carries me everywhere. In his mouth.",
         "Docteur, le chien croit que je suis à lui. Il me promène partout. Dans sa gueule."),
        ("dj_talk", "And how does that make you feel?", "Et qu'est-ce que vous ressentez ?"),
        ("caller_duck", "Damp. Mostly damp.", "De l'humidité. Surtout de l'humidité."),
        ("dj_talk", "Sweetie, that's love. Slobbery, terrible love. But love.",
         "Mon chou, c'est de l'amour. Un amour baveux et terrible. Mais de l'amour."),
    ], "talk_bed"),
    S("talk_news1", "news", [
        ("news", "Battery Talk news. The great sock shortage continues. A single sock was found behind the washing machine this morning. Its partner is still missing.",
         "Le journal de Piles et Paroles. La grande pénurie de chaussettes continue. Une chaussette seule a été retrouvée ce matin derrière la machine à laver. Sa jumelle est toujours portée disparue."),
        ("news", "In sport, the marble championship was cancelled, after every competitor rolled under the radiator.",
         "En sport, le championnat de billes a été annulé : tous les concurrents ont roulé sous le radiateur."),
    ], "talk_news_bed"),
    S("talk_news2", "news", [
        ("news", "The headlines. The kitchen drawer has been declared a no-go zone after reports of loose rubber bands.",
         "Les titres. Le tiroir de la cuisine est déclaré zone interdite après des signalements d'élastiques en liberté."),
        ("news", "And the family leaves on holiday next week. Experts say the toys will have the whole house to themselves. Experts are very excited.",
         "Et la famille part en vacances la semaine prochaine. Selon les experts, les jouets auront toute la maison pour eux. Les experts sont très contents."),
    ], "talk_news_bed"),
    S("talk_weather1", "weather", [
        ("news", "Now the weather. Sunny on the windowsill, cloudy under the bed.",
         "Et maintenant, la météo. Soleil sur le rebord de la fenêtre, nuageux sous le lit."),
        ("news", "Eighty percent chance of juice spill in the kitchen around snack time. Bring a napkin.",
         "Quatre-vingts pour cent de risque de jus renversé dans la cuisine à l'heure du goûter. Prévoyez une serviette."),
    ], "talk_news_bed"),
    S("talk_weather2", "weather", [
        ("news", "The weather. A cold front from the open fridge will cross the kitchen this afternoon.",
         "La météo. Un front froid venu du frigo ouvert traversera la cuisine cet après-midi."),
        ("news", "Bath time tonight brings heavy rain and bubbles, with a strong risk of rubber ducks.",
         "Ce soir, l'heure du bain apportera de fortes pluies et des bulles, avec un risque élevé de canards en plastique."),
    ], "talk_news_bed"),
    S("talk_traffic1", "traffic", [
        ("news", "Traffic now. A big jam on the stairs. A spring toy has stopped halfway down and refuses to move. Toy cars, please use the banister.",
         "Info trafic. Gros bouchon dans l'escalier. Un ressort s'est arrêté à mi-hauteur et refuse d'avancer. Petites voitures, passez par la rampe."),
        ("news", "The hallway rug is bunched up again. Expect bumps.",
         "Le tapis du couloir fait encore des plis. Attention aux bosses."),
    ], "talk_news_bed"),
    S("talk_traffic2", "traffic", [
        ("news", "Traffic. The living room is closed. The cat is lying in the middle of the floor, and nobody is brave enough.",
         "Info trafic. Le salon est fermé. Le chat est couché en plein milieu, et personne n'ose passer."),
        ("news", "Planes are advised to avoid the ceiling fan. It is on.",
         "Les avions sont priés d'éviter le ventilateur du plafond. Il est allumé."),
    ], "talk_news_bed"),

    # ============================================================ 5 RETRO ARCADE (Player One)
    S("arcade_id1", "id", [("dj_arcade", "Insert coin! You're listening to Retro Arcade, sixty-four point zero. Press start!",
                            "Insérez une pièce ! Vous écoutez Arcade Rétro, soixante-quatre. Appuyez sur start !")], "arcade_bed"),
    S("arcade_id2", "id", [("dj_arcade", "Retro Arcade. Eight bits. Zero lag. Infinite continues.",
                            "Arcade Rétro. Huit bits. Zéro latence. Crédits infinis.")], "arcade_bed"),
    S("arcade_id3", "id", [("dj_arcade", "Retro Arcade. Today's high score? You.",
                            "Arcade Rétro. Le meilleur score du jour ? Vous.")], "arcade_bed"),
    S("arcade_link1", "link", [("dj_arcade", "Player One here! Today's high score goes to the toy car who did three laps of the kitchen without touching the dog. Legend!",
                                "Ici Joueur Un ! Le meilleur score du jour revient à la petite voiture qui a fait trois tours de cuisine sans toucher le chien. Une légende !")], "arcade_bed"),
    S("arcade_link2", "link", [("dj_arcade", "Pro tip. If you fall off the table, that's not game over. That's just a really big jump. Respawn at the rug!",
                                "Astuce de pro. Si vous tombez de la table, ce n'est pas game over. C'est juste un très grand saut. Réapparition au tapis !")], "arcade_bed"),
    S("arcade_link3", "link", [("dj_arcade", "Reminder. Blowing into the cartridge doesn't fix anything. But it does feel nice.",
                                "Rappel. Souffler dans la cartouche ne répare rien. Mais ça fait du bien.")], "arcade_bed"),
    S("arcade_link4", "link", [("dj_arcade", "Shout-out to the tin robot by the TV, who's been on the loading screen since nineteen eighty-seven. Hang in there, buddy!",
                                "Big up au robot en fer-blanc près de la télé, bloqué sur l'écran de chargement depuis mille neuf cent quatre-vingt-sept. Tiens bon, mon pote !")], "arcade_bed"),
    S("arcade_link5", "link", [("dj_arcade", "Achievement unlocked: listening to the radio while driving! Bonus points for wearing a helmet.",
                                "Succès débloqué : écouter la radio en conduisant ! Points bonus si vous portez un casque.")], "arcade_bed"),
    S("arcade_intro1", "intro", [("dj_arcade", "Coming up, a bonus stage! Collect all the coins!",
                                  "Et maintenant, un niveau bonus ! Ramassez toutes les pièces !")], "arcade_bed", "arcade_bonus"),
    S("arcade_intro2", "intro", [("dj_arcade", "Uh oh. Boss music. Don't panic. Okay, panic a little.",
                                  "Oh oh. Musique de boss. Pas de panique. Bon, un peu de panique.")], "arcade_bed", "arcade_boss"),
    S("arcade_intro3", "intro", [("dj_arcade", "Here's a tune from the high score screen. Enter your three initials!",
                                  "Voici l'air de l'écran des scores. Entrez vos trois initiales !")], "arcade_bed", "arcade_high_score"),

    # ============================================================ ADS (shared by every station; Bedtime FM only gets the calm ones)
    S("ad_batteries", "ad", [
        ("ad_m", "Feeling slow? Voice box going... deep?", "Coup de mou ? Votre boîte à voix devient... toute grave ?"),
        ("ad_f", "You need Sparky Juice Batteries! Now with forty percent more zap!",
         "Il vous faut les piles Jus d'Étincelle ! Maintenant avec quarante pour cent de zap en plus !"),
        ("ad_m", "Sparky Juice. Because nobody wants to say mama like a sleepy cow.",
         "Jus d'Étincelle. Parce que personne n'a envie de dire maman comme une vache endormie."),
        ("ad_f", "Do not lick the batteries. Do not put batteries in the bath. Seriously. Sparky Juice!",
         "Ne léchez pas les piles. Ne mettez pas les piles dans le bain. Sérieusement. Jus d'Étincelle !"),
    ], "ad_bed_bright", stations=["hits", "rock", "talk", "arcade"]),
    S("ad_glue", "ad", [
        ("ad_f", "Lost a leg in a tragic stair accident?", "Perdu une jambe dans un terrible accident d'escalier ?"),
        ("ad_m", "Arm fell off during a daring rescue?", "Un bras tombé pendant un sauvetage héroïque ?"),
        ("ad_f", "Try Second Chance Glue! Good as new! Or at least, in one piece!",
         "Essayez la colle Seconde Chance ! Comme neuf ! Ou au moins, en un seul morceau !"),
        ("ad_m", "Second Chance Glue. Please do not glue yourself to the cat.",
         "Colle Seconde Chance. Merci de ne pas vous coller au chat."),
    ], "ad_bed_bright", stations=["hits", "rock", "talk", "arcade"]),
    S("ad_attic", "ad", [
        ("ad_m", "One day, it will happen to you. The kid grows up. The box. The tape. The attic.",
         "Un jour, ça vous arrivera. L'enfant grandit. Le carton. Le scotch. Le grenier."),
        ("ad_f", "That's why there's Attic Shield! The insurance for toys who don't want to be put away!",
         "C'est pour ça qu'il y a Grenier Sécurité ! L'assurance des jouets qui ne veulent pas être rangés !"),
        ("ad_m", "Boxed up? We send a team of hamsters to chew through the tape.",
         "On vous a mis en carton ? Nous envoyons une équipe de hamsters ronger le scotch."),
        ("ad_f", "Attic Shield. You're not old. You're vintage!", "Grenier Sécurité. Vous n'êtes pas vieux. Vous êtes vintage !"),
    ], "ad_bed_epic", stations=["hits", "rock", "talk", "arcade"]),
    S("ad_dust", "ad", [
        ("ad_f", "Dust bunnies. They're grey. They're fluffy. They're everywhere.",
         "Les moutons de poussière. Ils sont gris. Ils sont moelleux. Ils sont partout."),
        ("ad_m", "One spray of Bunny Be Gone, and they hop right off! Smells like fresh lemons and victory.",
         "Un pschitt de Mouton Dehors, et ils détalent ! Parfum citron frais et victoire."),
        ("ad_f", "Bunny Be Gone does not work on real bunnies. Please be nice to real bunnies.",
         "Mouton Dehors ne fonctionne pas sur les vrais moutons. Soyez gentils avec les vrais moutons."),
    ], "ad_bed_bright", stations=["hits", "rock", "talk", "arcade"]),
    S("ad_polish", "ad", [
        ("ad_m", "Is your plastic looking dull? Tired? Like a toy from a cereal box?",
         "Votre plastique a l'air terne ? Fatigué ? Comme un jouet trouvé dans un paquet de céréales ?"),
        ("ad_f", "Shiny Shell Polish! One wipe, and you'll sparkle like the day you were unwrapped!",
         "Le lustrant Coquille Brillante ! Un coup de chiffon, et vous brillerez comme au jour du déballage !"),
        ("ad_m", "Shiny Shell. Warning: may cause the kid to love you again. Side effects include hugs.",
         "Coquille Brillante. Attention : l'enfant pourrait vous aimer à nouveau. Effets secondaires : des câlins."),
    ], "ad_bed_calm"),
    S("ad_spa", "ad", [
        ("ad_f", "Tired? Sticky? Still covered in jam from last Tuesday?",
         "Fatigué ? Collant ? Encore couvert de confiture depuis mardi dernier ?"),
        ("ad_m", "Treat yourself at the Rinse Cycle Spa. Warm water, gentle bubbles, and only a little bit of spinning.",
         "Offrez-vous le Spa Cycle Doux. De l'eau tiède, des bulles légères, et juste un tout petit peu d'essorage."),
        ("ad_f", "Rinse Cycle Spa. Top rack only. Soft toys, please use the gentle cycle.",
         "Spa Cycle Doux. Panier du haut uniquement. Peluches, programme délicat, s'il vous plaît."),
    ], "ad_bed_calm"),
    S("ad_lawyer", "ad", [
        ("ad_m", "Have you been stepped on in the dark? Chewed by a puppy? Sat on by a grown-up?",
         "Vous avez été piétiné dans le noir ? Mâchouillé par un chiot ? Un adulte s'est assis sur vous ?"),
        ("ad_m", "You may be entitled to compensation! Call Button and Partners, lawyers for toys. We fight for your stuffing!",
         "Vous avez peut-être droit à une indemnité ! Appelez Maître Bouton et Associés, avocats pour jouets. Nous défendons votre rembourrage !"),
    ], "ad_bed_epic", stations=["hits", "rock", "talk", "arcade"]),
    S("ad_cereal", "ad", [
        ("ad_f", "Kids love Crunchy Surprise cereal, with a free toy in every box!",
         "Les enfants adorent les céréales Croustillant Surprise, avec un jouet offert dans chaque paquet !"),
        ("ad_m", "Wait. A toy... in every box?", "Attendez. Un jouet... dans chaque paquet ?"),
        ("ad_f", "Join the Crunchy Surprise team! Travel! Adventure! Milk!",
         "Rejoignez l'équipe Croustillant Surprise ! Les voyages ! L'aventure ! Le lait !"),
        ("ad_m", "I'll pass.", "Sans moi."),
    ], "ad_bed_bright", stations=["hits", "rock", "talk", "arcade"]),
]

# Scheduler patterns (the game cycles through these slot kinds; each slot picks from its pool with a
# no-repeat shuffle bag; a "song" slot is preceded by that song's intro link about half the time).
PATTERNS = {
    "music": ["id", "song", "link", "song", "ad", "ad", "jingle", "song", "link", "song", "ad", "id", "song", "link", "song", "ad"],
    "talk": ["id", "link", "call", "ad", "news", "weather", "call", "ad", "jingle", "call", "traffic", "ad", "id", "song",
             "call", "news", "ad", "link", "call", "traffic", "weather", "ad"],
}
