# Story mode: "The Winding Key"

The single-player campaign of Toybox Takeover (fr: *La Clé du remontoir*). This page is the story
bible (research, premise, cast, world, chapters, unlocks, side content, hour budget) and the
reference for building content (how to add a quest, a dialogue, an interactable). The interaction
system itself is in `docs/INTERACTION.md`.

---

## 1. Research: what we took from games that tell stories well

We studied principles, not plots. Each principle below is applied somewhere in sections 2 to 9.

**Structure.** We use three acts, with a deliberate turn in the middle of act 2, because act 2 is
long and tends to sag [1]. The hero's journey is a toolkit, not a template: most game writing uses
Vogler's 12 steps, and their linear shape fits interactive play poorly [2][3]. So we keep the beats
that matter: the call, the threshold, the ordeal, the return. **Kishōtenketsu** (introduce, develop,
twist, conclude) needs no conflict. Nintendo applies it to a single mechanic: introduce it where
failure is impossible, develop it, twist it, then drop it [4][5][6]. Every chapter introduces one new
toy ability this way and retires it before it gets stale.

**Characters.** The *want* is the outer goal the hero thinks will fix things. The *need* is the inner
change that actually does. Satisfying endings grant the need, not the want [7][8]. For the companion
we asked: "is this a relationship or a burden?" [9][10]. A companion should never block progress and
should never be an escort mission [11]. Even its mistakes should be invisible to the player [12]. An
antagonist needs a motive that makes sense from where they stand. They should be present across the
story, not only in the last fight [13][14].

**Midpoint and climax.** The midpoint is a reversal: new information that changes the hero's
direction and raises the stakes [15]. Every payoff needs a setup, and every setup needs a payoff [16].
At the climax the game's own verbs should be at full strength. A climax that asks for a different
kind of play causes ludonarrative dissonance [17]. Give emotional moments room, and let earlier
actions come back as visible consequences [18].

**Environmental storytelling.** Players reconstruct "what happened here" from staged spaces [19][20].
Our working rules come from Carson [21]:
- the player should know where they are within 15 seconds;
- arrange cause-and-effect vignettes;
- leave breadcrumbs from whoever was here before;
- show time passing when a place is revisited;
- spotlight one key prop instead of clutter.

Household objects can carry the plot: notes, labels, a calendar. Fewer objects focus attention
[22][23].

**Ability-gated exploration.** Abilities are keys and the world is the lock [24]. Fix the power-up
order first, then build the map around it. Show locked paths early so players remember them [25].
Start constrained and open up, with more than one route [26]. Make revisits pay off, because new
abilities change how old rooms are crossed [27]. Prefer a connected world to menus [28]. A gate must
read clearly, or it feels arbitrary [29].

**Pacing.** Schell's interest curve: a hook, rising peaks separated by rests, and a finale that tops
them, repeated at every scale [30]. The Left 4 Dead director cycles build-up, peak and relax [31].
Uncharted 2 plots intensity per chapter. It puts a quiet stretch after each set piece, keeps puzzles
out of peak moments, and warns against too many set pieces [32][33]. We score every chapter's beats
1 to 5 (section 6).

**Side content.** Filter side quests hard: CDPR rejects about 90 % of pitches and declared war on
fetch quests [34][35]. Side stories should show the hero's other sides and balance the main plot's
tone [36]. Collectibles should carry story, like the backpacks in Marvel's Spider-Man that hold
mementos of the hero's past [37]. They should also reward curiosity, not templates; nobody is meant
to find them all [38][39].

**Long campaigns.** Give each chapter a mechanic that comes out of its story [40]. Retire mechanics
once they are mastered [4]. One unifying verb, like Mario Odyssey's capture, ties many abilities
together; ours is possession [41]. Respect the player's time and never pad [42][43].

**Everyday objects.** Systemic objects react to the player and to each other, like the "chemistry
engine" in Breath of the Wild [44]. Non-combat verbs create stories players retell [45]. Ordinary
detail is what makes a home feel lived in [46].

### Sources

1. No Film School, midpoint reversal: https://nofilmschool.com/midpoint-reversal
2. DiGRA paper, the monomyth in game discourse: https://dl.digra.org/index.php/dl/article/download/2972/2956/3015
3. Gameshub, "The hero's journey: does it work for all games?": https://www.gameshub.com/news/features/the-heros-journey-and-monomyth-does-it-work-for-all-games-6670/
4. Engadget, why Mario levels are brilliant (kishōtenketsu): https://www.engadget.com/2015/03/17/super-mario-3d-world-design/
5. Kotaku, Miyamoto's comics and Mario: https://kotaku.com/how-drawing-comics-helped-shigeru-miyamoto-make-great-m-5901805
6. Wikipedia, Kishōtenketsu: https://en.wikipedia.org/wiki/Kish%C5%8Dtenketsu
7. No Film School, want vs need: https://nofilmschool.com/character-want-vs-need
8. Game Developer, player motivation in story-driven games: https://gamedeveloper.com/design/the-unreliable-gamemaster-player-motivation-in-story-driven-games
9. Game Informer, keeping players connected with Elizabeth: https://gameinformer.com/b/news/archive/2014/03/18/by-your-side-irrational-discusses-how-it-kept-players-connected-with-elizabeth
10. PC Gamer, the team wanted to cut Elizabeth: https://www.pcgamer.com/bioshock-infinite-elizabeth
11. Game Informer, why Atreus won't be annoying: https://gameinformer.com/b/features/archive/2018/01/22/three-reasons-kratos-son-wont-be-annoying-in-god-of-war
12. Game Developer, Ellie's buddy AI (GDC 2014): https://www.gamedeveloper.com/design/video-ellie-s-buddy-ai-in-i-the-last-of-us-i-
13. Square Enix Collective, what makes a good villain: https://collective.square-enix-games.com/news/makes-good-videogame-villain
14. Game Developer, "Conscience is but a word": https://gamedeveloper.com/game-platforms/conscience-is-but-a-word-why-videogames-need-better-villains
15. StudioBinder, midpoint examples: https://www.studiobinder.com/blog/examples-of-midpoint-in-movies/
16. Final Draft, setups and payoffs: https://www.finaldraft.com/blog/how-to-put-setups-and-payoffs-in-your-scripts
17. Wikipedia, ludonarrative dissonance: https://en.wikipedia.org/wiki/Ludonarrative_dissonance
18. Game Developer, CDPR quest design takeaways (GDC 2023): https://www.gamedeveloper.com/marketing/10-key-takeaways-from-the-quest-design-of-cyberpunk-2077-and-the-witcher-3
19. GDC Vault, Smith & Worch, "What Happened Here?" (2010): https://www.gdcvault.com/play/1012647
20. Nieman Storyboard, write-up of that talk: https://niemanstoryboard.org/2011/01/14/harvey-smith-on-environmental-storytelling-and-embedding-narrative/
21. Game Developer, Carson, environmental storytelling and theme parks: https://www.gamedeveloper.com/design/environmental-storytelling-creating-immersive-3d-worlds-using-lessons-learned-from-the-theme-park-industry
22. Game Developer, Gone Home's design constraints: https://www.gamedeveloper.com/design/how-i-gone-home-i-s-design-constraints-lead-to-a-powerful-story
23. PCGamesN, Gaynor interview: https://www.pcgamesn.com/indie/interview-fullbrights-steve-gaynor-what-made-gone-home-work
24. Kotaku, how Zelda dungeons are designed (Boss Keys): https://kotaku.com/a-look-at-how-zelda-dungeons-are-designed-1787085981
25. PC Gamer, designing a great Metroidvania map: https://pcgamer.com/how-to-design-a-great-metroidvania-map
26. Boss Keys, the world design of Hollow Knight (transcript): https://amara.org/subtitles/1YBjcP2T6VPf/en/1/download/The%20World%20Design%20of%20Hollow%20Knight%20%20Boss%20Keys.en.txt
27. Game Developer, the foundation of Metroidvania design: https://www.gamedeveloper.com/design/the-foundation-of-metroidvania-design
28. TheGamer, Dark Souls interconnected design: https://www.thegamer.com/dark-souls-1-fromsoftwares-magnum-opus-of-interconnected-level-design/
29. Chalmers thesis on readable ability gating: https://odr.chalmers.se/bitstreams/8525149d-438e-4256-aa12-6ef74f4c45ae/download
30. Schell, the lens of the interest curve: https://gamefroot-developer.gitbooks.io/jesse-schell-the-art-of-game-design-lenses-1-to-1/content/061.html
31. Valve, AI systems of Left 4 Dead (Booth): https://cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf
32. Game Developer, Uncharted 2 pacing principles: https://gamedeveloper.com/design/charting-through-pacing-of-uncharted-2-part-1---pacing-principles
33. FRVR, Uncharted set-piece overload: https://frvr.com/blog/news/oh-my-god-weve-got-to-have-set-pieces-uncharted-2-designer-explains-how-its-unprecedented-success-caused-uncharted-3s-big-flaw/
34. PC Gamer, CDPR rejects 90 % of quest pitches: https://pcgamer.com/games/rpg/how-are-cd-projekts-side-quests-so-good-cyberpunk-quest-designer-says-they-reject-over-90-of-their-pitches
35. MCV, the war on fetch quests: https://mcvuk.com/the-witcher-3-quest-designers-talk-balancing-story-with-gameplay-and-declaring-war-on-fetch-quests/
36. PC Gamer, the Like a Dragon director on side quests: https://www.pcgamer.com/games/rpg/like-a-dragon-series-director-sums-up-why-sidequests-are-essential-to-a-great-rpg-with-a-single-metaphor-a-good-main-dish-alone-will-not-earn-you-a-michelin-star
37. Screen Rant, the Spider-Man backpacks: https://screenrant.com/marvels-spiderman-backpacks-easter-eggs-new-york-landmarks/
38. GamesRadar, "Making Collectibles Count" (GDC 2025): https://www.gamesradar.com/games/the-legend-of-zelda/im-lookin-at-you-korok-seeds-former-diablo-and-ghost-of-tsushima-dev-outlines-what-makes-a-good-collectible-and-dunks-zelda-breath-of-the-wilds-worst-grind-into-c-tier
39. GamesRadar, you were never meant to find every Korok seed: https://www.gamesradar.com/zelda-breath-of-the-wild-has-a-ridiculous-amount-of-korok-seeds-because-you-were-never-meant-to-find-them-all
40. Unreal Engine, It Takes Two marries story and gameplay: https://www.unrealengine.com/developer-interviews/it-takes-two-lovingly-marries-story-and-gameplay-together
41. TIME, Super Mario Odyssey E3 interview: https://time.com/4816417/super-mario-odyssey-interview-e3/
42. PC Gamer, Shen on short games: https://www.pcgamer.com/games/rpg/former-starfield-lead-quest-designer-says-were-seeing-a-resurgence-of-short-games-because-people-are-becoming-fatigued-with-100-hour-monsters
43. Tampere PlayLab, respect players' time: https://blogs.tuni.fi/playlab/features/time-is-fleeting-and-various-other-things-so-please-have-some-respect-for-it/
44. GamesBeat, Breath of the Wild's chemistry engine: https://gamesbeat.com/the-legend-of-zelda-breath-of-the-wild-makes-chemistry-just-as-important-as-physics/
45. PC Gamer, immersive-sim designers roundtable: https://pcgamer.com/the-designers-of-dishonored-bioshock-2-and-deus-ex-swap-stories-about-making-pcs-most-complex-games
46. Giant Bomb, "It's coming from inside the house": https://giantbomb.com/articles/it-s-coming-from-inside-the-house

---

## 2. Premise

**Logline.** In a family apartment, one pocket-sized green soldier holds a spark of life. He lends it
to tanks, planes, dolls and dinosaurs to stop a heartbroken wind-up night-light. Before the birthday
party at the end of the week, the night-light means to drain the glow out of every toy in the home.

**Our angle.** The toys are *not* secretly alive, and nobody is hiding from the humans. Only one toy
is awake. Everything else is truly asleep: plastic, plush and tin. Possession is literal:

- **Why Pip can possess.** On her first day of school, Noa wrote **BRAVE** on his base in marker and
  carried him in her pocket all day. That night, during a storm, Grandpa's lantern *Lumen* poured its
  warmest glow into the soldier she was clutching. Pip woke up. Lumen's glow is the **spark**.
  Lending it to a toy (diving in) wakes that toy for as long as Pip is inside.
- **What it costs.** Each time Pip leaves a toy, a sliver of his spark stays behind. That is why the
  toys he has ridden begin to stir on their own: they become friends who talk, help and follow the
  story. Pip's own spark gets thinner each time. He doesn't know this until the midpoint.
- **The mirror.** Lumen does the opposite. It *takes* glow from toys to stay lit, leaving them
  **Dimmed**: cold blue eyes, stiff and puppet-like. Dimmed toys are the enemies. Pip gives; Lumen
  takes. Both do it because they are afraid of being forgotten.

**Themes.** Growing up without throwing away; courage as giving, not keeping; being remembered vs.
lasting forever; a home seen through its objects.

**Tone.** Warm, funny, a little bittersweet: a Saturday-morning cartoon with heart. Toy-scale action
stays cartoon (no blood: toys break into plastic parts, then wake up again later).

---

## 3. Cast

### Pip (protagonist): Private Pip, the green trooper
- **Want:** be a real hero. Bring his lost platoon home, defeat Lumen and save the toybox.
- **Need:** learn that courage is giving something of yourself, and that he can't hold on to
  everything (or everyone) forever.
- **Arc:** eager rookie who salutes everything → leader who rallies the house's toys → gives his
  last spark to rewind Lumen instead of destroying it. The epilogue answers the cost: Noa writes BRAVE
  again, and the spark comes back faint and small, enough. This is set up in chapter 1 and paid off at
  the end.
- **Voice:** short, keen, military-cartoon ("Private Pip, reporting!"). His blips are high and
  bouncy.

### Bramble (companion): the teddy bear
- The first toy Pip ever lends his spark to (chapter 1). Afterwards he keeps a sliver: awake, but
  "too heavy and too sleepy to keep up".
- **Not a burden (research §2):** Bramble stays at **base camp** in the toy chest and talks to Pip
  through a toy walkie-talkie clipped to Pip's back ("Bramble to Pip, over"). He gives hints, banter
  and warmth, never escort missions. Pip can still ride him as a possessable teddy whenever one is
  near. At set pieces he joins physically.
- **Arc:** anxious → brave in his own way. At the midpoint Lumen dims him (the stakes become
  personal). In chapter 5 Pip rescues him. In the finale he holds the line so Pip can climb.
- **Voice:** slow, low blips; long "mmm"s; loves naps and honey-coloured things.

### Lumen (antagonist): the brass moon-lantern night-light
- A wind-up lantern: a brass crescent moon with a pierced star shade and a music-box tune. It was
  built 40 years ago by Noa's grandfather **Jules**, a watchmaker, for Noa's mum when *she* was scared
  of the dark. Grandpa is gone now. Lumen watched over two generations of children.
- **Motive:** the parents bought Noa a new star projector for her 8th birthday (Saturday). Lumen has
  been put on the top shelf of the hall cabinet in a box marked "STORAGE". Its spring is nearly run
  down, and it believes that once it goes dark it will be forgotten forever. So it learned to *pull*
  glow out of toys to stay lit. On the birthday night it means to drain every toy at once and shine
  so bright that the family can never put it away.
- **Why we understand it:** it isn't wrong that it is being put away. It is wrong about what being
  remembered means. Pip, who owes it his life, is the one who can tell it.
- **Presence across the story (research §2):** its tune drifts through rooms; its cold light flickers
  under doors; Dimmed toys carry its blue glow. It speaks to Pip only in chapter 2's broadcast, in
  chapter 4 (the reveal) and in the finale.

### The toys (each possessable toy is a character and an ability key)
| Toy | Name | Character | Story role |
|---|---|---|---|
| Teddy Bear | **Bramble** | gentle worrier, nap expert | companion (above) |
| Monster Racer | **Dash** | hyper, counts everything in seconds | ch. 1 ally; time trials |
| Cymbal Monkey | **Clash** | Lumen's first victim; can't stop clashing | ch. 1-2 mini-boss, then a friend; climbs |
| Wind-up Robot | **Seven** | literal, polite, very honest | ch. 2 ally (found in the fridge, frozen stiff) |
| Wind-up Dino | **Gobble** | always hungry, secretly shy | ch. 2 boss (Dimmed), then an ally |
| Pirate Captain | **Captain Corkbeard** | grand, theatrical, terrified of the plughole | ch. 3 boss (Dimmed), then an ally |
| Glam Doll | **Coco** | performer, sharp tongue, warm heart | ch. 3 ally; the stage-show side quest |
| Prop Plane | **Skylark** | dreamer who has never flown outdoors | ch. 4 ally (high places) |
| RC Tank | **Brick** | grumpy veteran who lost his remote years ago | ch. 4 ally (heavy firepower) |
| Knight | **Sir Wobblesworth** | pompous, honourable, wobbly | ch. 6 ally (shield vs. Lumen's beams) |
| Ninja | **Hush** | says nothing at all ("..."); teaches stealth | ch. 5 ally |

### The family (never shown; told through objects, sounds and notes)
- **Noa** (8): drawings everywhere, a birthday on Saturday, half-afraid of the dark, too proud to say
  so.
- **Inès** (mum, architect): plans on the fridge, measuring tapes, the "STORAGE" labels.
- **Sam** (dad): cooks, plays the piano badly, leaves sticky notes.
- **Théo** (baby, 1): the high chair, the baby monitor, chewed toys.
- **Grandpa Jules** (watchmaker, gone): his letters in a book, his tools, the lantern.
- **Biscotte** (the cat): a force of nature, shown as a shadow, a paw and a purr. A stealth hazard,
  never a villain.
- **Grandma** (Jules's widow, Inès's mother, never named): calls on the answering machine ("it's Mum"),
  brings the cake on Saturday. French: Mamie.

**Names as used in the script (all lanes):** Noa (8, she); Théo (her baby brother, 1, chews things, can't
talk or tease); Sam (Dad, he, cooks, works nights this week); Inès (Mum, she, architect, Jules's daughter: "The Moon
Who Was Afraid of the Dark" was her childhood book before it was Noa's); Grandpa Jules (Papi Jules in
French; watchmaker, Inès's father; made the jam-jar "first moon", then Lumen, for little Inès (the storm photo); thirty
years later Lumen watched over Noa, her spring tired, and he was making her a new one when he died); Grandma (Mamie); Biscotte the cat (she; French "le chat" / "Biscotte").
Lumen is **she** (French "elle", "la veilleuse"). The week: Monday ch.1 ... Saturday night ch.7, the
epilogue on Sunday morning; the party is Saturday at six.

---

## 4. The world at toy scale

The apartment is the map, one floor. The trooper is 1.8 units tall; 1 unit ≈ 2.8 cm. A step is a
cliff, the hallway a highway, a fridge a skyscraper. Rooms are joined by doors (ajar, or a crawl gap
under a closed door), a cat flap and a vent.

```
                 ┌──────────────┐
                 │   BATHROOM   │
                 └──────┬───────┘
┌──────────┐     ┌──────┴────────────────────────┐     ┌──────────────┐
│ BEDROOM  ├─────┤   HALLWAY (hub, hall cabinet) ├─────┤   KITCHEN    │
│ (Noa's)  │     │   STORAGE shelf = Lumen's lair│     │              │
└──────────┘     └──────┬────────────────────────┘     └──────┬───────┘
                        │                                     │ cat flap
                 ┌──────┴────────────────────────────────────┴┐
                 │               LIVING ROOM                   │
                 └─────────────────────────────────────────────┘
```

- **Noa's bedroom** (base camp in the toy chest): desk, bookshelf, bed, play-mat.
- **Hallway** (new, the hub): long runner rug, coat stand, shoe rack, the tall **hall cabinet** with
  the STORAGE box on top (Lumen's lair), radiator, a door to every room.
- **Kitchen:** fridge, toaster, microwave, oven, kettle, sink, drawers, the pet corner.
- **Bathroom:** bath (taps fill it), toilet (flush), sink, the washing machine (laundry corner).
- **Living room:** TV and remote, piano, radio, bookcase, fireplace, sofa (under-sofa crawl).

Time passes over the week (morning → afternoon → golden hour → night), and rooms change between
visits: the party decorations grow, the STORAGE box moves, the Dimmed toys' blue light spreads
(research §1, "show time passing").

---

## 5. Abilities and unlock order (the keys)

Possession is the one verb. Every new toy is a new key, introduced safely, developed, twisted, then
retired as the main gimmick of the next chapter (kishōtenketsu per ability).

| # | Unlock (chapter) | Ability = key | Opens / used for |
|---|---|---|---|
| 0 | Pip (ch. 1) | walk, jump, crouch-crawl, **interact** (pull, open, press, read) | books, drawers, switches; under-door gaps |
| 1 | Bramble, teddy (ch. 1) | **heavy**: presses heavy buttons, pushes big things, ground slam | toy-chest lid, remote buttons, the stuck drawer |
| 2 | Dash, racer (ch. 1) | **speed**: boost runs, ramp jumps, timed gates | closing-door runs, time trials |
| 3 | Clash, monkey (ch. 2) | **climb**: scales cords, curtains and towels (monkey-only climb spots) | curtain to the windowsill, towel to the vanity |
| 4 | Seven, robot (ch. 2) | **hover jump + laser**: crosses gaps, burns thread, powers sensors | counter gaps, sewing-thread gates |
| 5 | Gobble, dino (ch. 2) | **roar**: knocks things over, scares Dimmed toys, wakes stuck appliances | stuck oven door, Dimmed patrols |
| 6 | Corkbeard, pirate (ch. 3) | **cork shot**: hits far buttons, sails the bath | far switches, the plug chain |
| 7 | Coco, doll (ch. 3) | **double jump + dash** | high ledges without a ramp |
| 8 | Skylark, plane (ch. 4) | **flight** | bookcase top, cabinet top, high shelves |
| 9 | Brick, tank (ch. 4) | **firepower + armour** | breaking Dimmed barricades, heavy pushing |
| 10 | Hush, ninja (ch. 5) | **stealth dash, wall vault** | night patrols, the cat |
| 11 | Sir Wobblesworth, knight (ch. 6) | **shield**: blocks Lumen's cold beams | the finale's beam corridors |

Gates are readable: every gate shows an icon of the toy that opens it (a paw print for heavy, a
banana for climb, wings for flight...), and the first time Pip sees one, Bramble says what it needs.
Several gates are shown chapters before they can be opened (research §5).

---

## 6. Chapters (main path)

Each chapter: a beat list with intensity (1 calm to 5 peak), the milestones (story-gating
interactions), the boss or set piece, and the music. Music reuses the director (calm room set while
exploring, battle set in fights, stingers at milestones).

### Chapter 1: "BRAVE" (Monday morning, bedroom) · designed 1.5 h
| Beat | Int. | Milestone |
|---|---|---|
| Wake on the desk; Noa's marker "BRAVE" on Pip's base (camera rail) | 1 | interact: read the base |
| Walkie-talkie crackles: Bramble, half-asleep, can't move | 1 | find the walkie-talkie in the pencil pot |
| Bramble lost his button eye: it fell into a book on the shelf | 2 | pull books out of the shelf, open them, find the button |
| Climb down via the desk lamp cord / the chair; first possession: Bramble | 2 | possess the teddy (introduce) |
| Heavy press: Bramble pushes the stuck toy-chest lid open: base camp | 2 | interact as teddy (develop) |
| Lumen's tune from the hallway; the room goes cold blue; Clash (Dimmed monkey) attacks | 4 | defeat Clash (twist: the toy you rode now fights you) |
| Dash the racer: the door is closing; boost under it before it shuts | 3 | timed run (conclude) |
| Crawl under the door → hallway; chapter end card | 1 | room transition |

### Chapter 2: "The Long Hall" (Tuesday afternoon, hallway + kitchen) · designed 2 h
- Hallway hub intro: every door shown, three of them locked by gates you can't open yet (signposting).
- Clash wakes from his Dimming, ashamed; Pip forgives him; the monkey **climbs** (introduce).
- Kitchen: the fridge (hinged door, cold mist) holds **Seven** the robot, frozen stiff. Get him out:
  microwave him gently (timer dial), funny fail if it's too long.
- Toaster launch to the counter (funny use as story tool); Seven's hover-jump across the sink gap.
- **Boss: Gobble the Dimmed dino** in the pet corner. Use the oven light to reveal his weak spot, then
  roar back as Gobble.
- Lumen's first broadcast through the kitchen radio: a voice, a tune, a threat that sounds like a
  plea.

### Chapter 3: "High Tide" (Wednesday, golden hour, bathroom) · designed 2 h
- Bath taps (hot/cold) fill the tub; the water level rises to reach the ducks' island.
- Coco the doll on the vanity: double jump; her side quest begins.
- Toilet flush as a funny set piece (a Dimmed toy gets flushed... and comes back clean).
- **Boss: Captain Corkbeard, Dimmed**, on a rubber-duck flotilla in the bath. Pull the plug chain
  (cork-shot it as the pirate) to drain the "sea" around him.
- Quiet beat after the fight: Corkbeard, freed, talks about his old ship (the shampoo bottle).

### Chapter 4: "Channel Surfing" (Thursday, living room) · designed 2.5 h · **midpoint**
- TV and remote: Bramble (carried there) jumps on the big buttons; channels switch, an original
  cartoon plays (shader).
- Skylark the plane: the first flight to the bookcase top (introduce flight safely).
- Brick the tank: his remote is under the sofa (crawl); he rejoins grumbling.
- Piano keys: play Lumen's tune (heard all week) to open the music box hidden in the piano bench.
- **Reveal (midpoint reversal):** inside is Grandpa's letter: "the lantern gives a little of its light
  to whatever a child holds tight at night". Lumen made Pip. Then Lumen appears, explains its fear,
  and dims **Bramble** in front of Pip. Pip learns his spark wears thin with every possession.
- Chapter end: Pip alone; the walkie-talkie is silent. (The low point.)

### Chapter 5: "Lights Out" (Friday night, whole apartment) · designed 2 h
- Night lighting; light switches matter (dark = hidden, lit = seen).
- Hush the ninja teaches stealth through Dimmed patrols in the hallway.
- Biscotte the cat (shadow, paw) in the kitchen: a stealth set piece, the cat flap shortcut.
- Rescue Bramble from the laundry: the washing machine (open, cycle, spin) in the bathroom.
- Bramble wakes, warm again, thanks to Pip's spark, so the cost is real and Pip pays it willingly.

### Chapter 6: "The Party Plan" (Saturday morning, kitchen + living room) · designed 2 h
- The family prepares the party (sounds, notes, balloons, the cake in the fridge).
- Pip rallies every friend he has made (each one shows up for a reason set up earlier).
- Sir Wobblesworth's shield: blocking cold beams (introduce/develop).
- **Set piece: the siege of the cake table.** Lumen's Dimmed army attacks; defend with every toy
  (survive objective).
- Lumen goes back to the STORAGE shelf for the night. The plan: climb the hall cabinet tonight.

### Chapter 7: "The Winding Key" (Saturday night, hallway + bedroom) · designed 1.5 h
- The ascent of the hall cabinet: every ability used once more (climb, hover, fly, shield).
- **Final boss: Lumen** in three phases.
  1. Cold beams (shield).
  2. Dimmed waves (Pip's friends hold the line).
  3. Lumen's spring nearly stops, the light gutters, and Pip has to choose.
- **Climax (the game's verbs at full strength):** Pip doesn't break Lumen. He holds the winding key
  (hold-to-interact while the friends defend him) and gives his last spark to wind it. Lumen's light
  turns warm, and every Dimmed toy wakes softly.
- **Epilogue (morning):** Noa finds the lantern and asks to keep it by her bed, next to the new
  projector. Pip is just plastic now... until she picks him up and writes **BRAVE** on his base again.
  His spark flickers back: small, enough.
- Post-game: free roam of the apartment with side quests and collectibles.

### Pacing graph (intensity per chapter, 1-5)
`ch1 2→4→1 · ch2 2→3→5→2 · ch3 2→3→5→1 · ch4 2→3→4→5(reveal)→1 · ch5 3→4→3→2 · ch6 2→3→5→2 · ch7 4→5→5→1`
Each chapter ends low (a rest), puzzles sit outside the peaks, and the finale tops everything.

---

## 7. Side quests (one per friend: they show the hero's other sides)

| Quest | Friend | What it adds | Main verbs |
|---|---|---|---|
| Nap Spot | Bramble | the cosiest spot in the house (sun patch, radiator) | explore, interact |
| Time Trials | Dash | a gate run in every room, medals | race |
| Clash's Concert | Clash | play a tune on the piano keys; an apology to the toys he scared | interact, rhythm |
| The Missing Key | Seven | his own wind-up key is lost in a kitchen drawer | open drawers, deliver |
| Gobble's Diet | Gobble | fridge foods he's allowed (a gentle joke about being shy) | fridge, deliver |
| Corkbeard's Treasure | Corkbeard | the old ship (shampoo bottle) and the pearl (a bath bead) | swim, cork shot |
| Coco's Comeback | Coco | the stage show: lights, curtains, radio music, an audience of toys | switches, curtains, radio |
| First Flight | Skylark | rings through the living room; the window at last (a view, not outside) | fly |
| Brick's Remote | Brick | the lost remote; he admits he missed being played with | crawl, deliver |
| The Silent Dojo | Hush | stealth challenge rooms at night | stealth |
| The Lance | Sir Wobblesworth | his lost lance (a cocktail stick) in the kitchen | find, deliver |
| Grandpa's Watch | (Pip) | the collectible watch parts (below) | everything |

**Ability-gated secrets (S5): earlier rooms, new abilities.** Each one is a small side quest file that
brings its toy into an earlier room and pays off with a collectible and a character moment.

| Quest | Chapters | Room | Gate | Pay-off |
|---|---|---|---|---|
| `s_curtain_bed` Up the Curtain | 2-4 | bedroom | monkey climbs the curtain to the window sill | gear + Clash's "happy clash" |
| `s_stuck_drawer` The Stuck Drawer | 2-4 | bedroom | a heavy toy (teddy, tank, dino) yanks desk drawer 2 | gear |
| `s_fridge_top` On Top of the Cold | 3-4 | kitchen | robot jets up the side of the fridge | gear + Seven gets over the freezer |
| `s_dino_roar` A Proper Roar | 3-4 | kitchen | dino roars at the dog bed | sticker (Noa drew Gobble a bow tie) |
| `s_sky_shelf` Skylark's Lookout | 4 | bedroom | plane lands on top of the bookshelf | gear + the paper plane that never flew |
| `s_tank_push` Brick's Shove | 4 | hallway | tank shoves the shoe rack | soldier (Corporal Shoelace) |
| `s_curtain_living` The Golden Window | 4+ | living room | monkey climbs to the big window | gear + Grandpa's workshop faced west |

## 8. Collectibles (curiosity, with story)

- **The Lost Platoon (40 green soldiers):** Pip's bucket spilled years ago; they're scattered
  (under the sofa, in drawers, inside the fridge door, in a boot). They're not awake. Pip brings each
  one home and they line up at base camp, so the camp visibly grows.
- **Grandpa's Watch Parts (12 gears and springs):** hidden in the most interaction-heavy places (in a
  book, behind the toaster crumb tray, in the piano). Each comes with one line from Grandpa's
  notebook, and together they tell his story. All 12 repair his pocket watch: an extra scene in the
  epilogue.
- **Noa's Stickers (24):** her drawings on walls and inside cupboards, small jokes and fears; they
  build her character.
- None is required; counters show in the journal per room.

## 9. Enemies, bosses, set pieces

- **Dimmed toys** (enemies): any roster toy with cold blue eyes, driven by the bot AI
  (`bot_controller.gd`) on an enemy team; they hit softer on Easy. A Dimmed toy beaten falls asleep
  and later wakes as itself.
- **Bosses:** Clash (ch. 1), Gobble (ch. 2), Corkbeard (ch. 3), Lumen's avatar (ch. 4, unwinnable
  moment), the cake siege (ch. 6), Lumen (ch. 7). Bosses are roster toys with boosted health and a
  mechanic tied to a household object (oven light, bath plug, TV remote, cold beams, winding key).
- **Set pieces:** the closing door run, the fridge thaw, the toaster launch, the bath flood, the TV
  channel surf, the midpoint reveal, the night patrol, the cat, the washing machine, the cake siege,
  the cabinet ascent.

## 10. Music needs (for the lead)

The existing director covers exploring (calm room sets), fighting (battle sets), night (night
sets) and stingers (possess, lead...). Story-specific tracks that would raise the emotional beats
(none generated by this lane):

| Track | Mood | Where | Length |
|---|---|---|---|
| Lumen's Tune (music box) | fragile, nostalgic, 3/4 waltz, celesta/music box | leitmotif: ch. 1 tease, ch. 4 piano, ch. 7 finale | 45 s loop |
| Lumen Theme (boss) | music-box motif over orchestral toy percussion, minor | ch. 7 final boss | 2:30 loop |
| The Reveal | quiet piano + strings variation of Lumen's tune | ch. 4 midpoint | 1:00 |
| Night Patrol | sneaky pizzicato + soft clock ticks | ch. 5 stealth | 2:00 loop |
| BRAVE (ending) | warm, hopeful, the tune in a major key | epilogue + credits | 2:00 |

Ids reserved by the lead: `story_lumen_tune`, `story_lumen_boss`, `story_reveal`, `story_night_patrol`,
`story_brave`. They are wired (`music` action); until a track exists the room sets keep playing.

---

## 11. Hours: designed vs built (kept honest)

"Designed" is the target length of the chapter in the bible. "Built now" is our estimate for a first-time
player of what exists today. It is not measured with players, and it is based on the number of objectives,
the walking distances and the fights. "Verified" means that `story_smoke` (all objectives solved by script)
passes and that screenshots were checked. It does **not** mean that a person played the chapter by hand.

| Chapter | Where (the connected apartment) | Designed | Built | Built now (est.) | Verified playable |
|---|---|---|---|---|---|
| 1 BRAVE | bedroom, then the crawl gap under the shut door | 1.5 h | yes (slice: cutscenes, night-light, Clash boss, two soldiers home, the sergeant's map read by the desk lamp and Clash's bed-post climb, the alarm clock and morning curtains, the sergeant's drill (lights, fall-in, Dash runs orders, a salute to the empty socket), Dash race, crawl gap; the robot-vacuum set piece (hide cover to cover, then Bramble pulls its plug), 3 optional finds in books (Grandpa's Lumen sketch, Noa's star, a soldier bookmark)); S9: the desk expedition (Bramble props the chest lid, Clash climbs to the sergeant's binoculars); S11: Dash's mat rally and the bedtime ritual ("Goodnight, moon") | 85-100 min | `story_ch1` walkthrough in the apartment, screenshots read |
| 2 The Long Hall | hallway (the cabinet signpost), then the kitchen (real fridge, tap, toaster) | 2 h | partial, deepened (5 quests: tap-jet crossing, Seven's battery from the sink drawer, the toaster ding that calls Gobble, Seven hovers to the answering machine: Grandma's message about Saturday and Jules's lantern, two-phase Gobble boss, the window talk; the dinner-rush set piece (Dad's slippers, a microwave ping changes his route), 3 optional finds in the cupboards (Grandma's soup recipe, Noa's potato family, a soldier in the pasta jar)); S9: the sleeping cat on the hall runner (set piece), a doll's teacup of warm water for Gobble, 2 more finds; S10: the washing-up (three soldiers under the table while Mum walks the sink), the kitchen orchestra (radio, then kettle, toaster, microwave in the family's morning order), 2 more finds, Dash's hallway lap (race) and Seven warming up on the radiator | 115-130 min | `story_smoke` |
| 3 High Tide | hallway, then the bathroom | 2 h | partial, deepened (3 quests: Coco's mirror, the bath taps, two-phase Corkbeard, the truce regatta on a refilled bath with a toilet-paper flag, Gobble faces the washing machine "sock monster", Coco's message in the mirror steam; the bath squall set piece (Corkbeard crosses behind the wave, the plug ends the storm), 3 optional fragments (the folded roll, the fox song, the height chart)); S9: Seven bounced onto the vanity by the toilet lid, Coco through the dripping tap to her mascara wand, Grandpa's shaving brush; S10: Gobble's spin-cycle ride, Corkbeard's three lost corks in the bath corners (the gear named Compass), the wool note on the dial, the duck derby round the bath (race), the GENTLY flush handle and the plug chain of old house keys; S11: Gobble's victory lap and Coco's toothpaste portrait | 120-135 min | `story_smoke` |
| 4 Channel Surfing (midpoint) | hallway, then the living room (real TV, remote, bookcase) | 2.5 h | partial, deepened (6 quests: storm photo, quiet moment with Bramble, the storm story by the fire and Grandpa's mantel clock, the fox cartoon on channel 4 (sound down: Dad naps), piano, letter, Pip forced out as Bramble is taken; the cushion-fort battle on the sofa (waves, the lamp flickers mid-fight), the hunt for Grandpa's glasses, ticket and pencil before the letter, 2 optional finds); S9: past Dad's twitching feet while he naps, Clash's bookcase summit (the hidden beach photo), 2 more finds; S10: static from the TV (a fight that stops when the fox comes on), Skylark at the storm window, Grandpa's lullaby on the piano before the letter, 3 more finds, Brick shoves the toy basket shut, Skylark stands the face-down photo back up on the piano | 135-155 min | `story_smoke` |
| 5 Lights Out | hallway at night (patrols), then the bathroom laundry | 2 h | partial, deepened (light switch, two stealth legs, the vent, the washing-machine defence, rescue, the cat flap, embers in the hearth for a cold Bramble, then Hush runs up the curtain to the moon window: why Lumen looks at it; the cat prowling the living room (freeze by sofa, armchair or piano), the first moon (a jam jar) in a cupboard) | about 2 h (interact lane, at design) | `story_smoke` |
| 6 The Party Plan | living room | 2 h | partial, deepened (rally the friends, light the real fireplace, real TV volume draws the siege, 5 waves + lights-out beat; Before the Guests rounds) | about 2 h (interact lane, at design) | `story_smoke` |
| 7 The Winding Key | hallway: the hall cabinet and the STORAGE box | 1.5 h | partial, deepened (spiral flight up the hall, waves, shadow boss with a phase, 4 s hold to wind Lumen, epilogue; Night Watch rounds) | about 1.5 h (interact lane, at design) | `story_smoke` |
| **Main path** | | **13.5 h** | | **~13-13.5 h** (ch.1-4 about 7.5-8 h, ch.5-7 about 5.5 h) | |
| Side quests (§7) + revisit secrets | per room | 5-8 h | partial (53 files: 23 story quests (friends, secrets, 7 ability-gated revisits, 3 friend rounds) + 14 object quests and 16 medal challenges from the interact lane) | ~2-2.5 h | `story_side` |
| Collectibles (§8) | all rooms | 2-4 h | 52 lost soldiers, 11 journal pages (one in free play), 35 watch parts, stickers (5 only in free play), room sets with prizes, hints in the journal | ~2.5 h | `story_finds` (placement), ch1 pickups played |
| **Total today** | | **20-25 h** | | **~18-19.5 h** | |

The gap between designed and built is mostly in three places:
- revisits: 7 ability-gated secrets now send later toys back to earlier rooms (flight, curtain climbing,
  hover jets, heavy pulls, a tank shove, a roar; §7), but the main path still mostly stays in one or two
  rooms per chapter;
- side quests (10 of about 24 planned are written, and they are short);
- the many collectibles per room.

There is also per-chapter padding by real exploration puzzles, which only works once the interact lane's
objects are in. The systems and data formats are built for that. See §14.

## 12. Interactables needed (for the interact lane)

The story drives objects only through the `Interact` API (`docs/STORY_CONTRACTS.md`): it listens to
`interacted` / `state_changed` / `item_revealed`, and calls `set_locked`, `set_contents`, `set_state`.
Ids follow the contract (`<room>.<object>[_<n>]`). **Bold** = the main path depends on it; the rest are
used by side quests, collectibles or flavour.

States the story reads are written as `{key: value}`. "Story locks" means the story calls
`set_locked(id, true, reason)` until a milestone.

### Bedroom (chapter 1, chapter 7 epilogue)
| Id | Verbs | Behaviour the story relies on |
|---|---|---|
| **`bedroom.book_<n>`** (bookshelf books) | pull, open, read | pull out of the shelf, open; reveal `set_contents` item when opened. Story puts `button_eye` in one bottom-shelf book and a watch gear in another. `{open: true}` |
| **`bedroom.toy_chest`** | open, close | heavy lid: `requires ["teddy", "tank", "robot", "dino"]`. Open = base camp. `{open: true}` |
| **`bedroom.walkie_talkie`** | pick_up / collect | a small toy walkie-talkie on the desk (in or by the pencil cup). Story item `walkie`. |
| `bedroom.drawer_<n>` (desk drawers) | open, close | containers (story puts a gear / a sticker inside) |
| `bedroom.desk_lamp` | toggle | `{on: bool}`; flavour, ch5 night hiding |
| `bedroom.light_switch` | toggle | `{on: bool}` room light (ch5 / ch7 night) |
| `bedroom.curtains` | pull (open / close) | `{open: bool}` |
| `bedroom.clock` | use (wind), read | flavour line "it's 7:42"; side quest |
| `bedroom.night_light` | use | the empty socket where Lumen's moon used to glow (ch1 tease: "something used to be here") |

### Hallway (chapters 2, 5, 7)
| Id | Verbs | Behaviour |
|---|---|---|
| **`hallway.storage_box`** | open | the STORAGE box on top of the hall cabinet: Lumen's lair (ch7). Story locks it until ch7. |
| **`hallway.lantern`** | use (hold) | **Lumen** itself, inside the box (ch7 climax): a long hold ("wind the key", ~4 s, interruptible) while enemies attack. `{wound: 0..1}` if possible; otherwise story times the hold from `interacted`. |
| **`hallway.cabinet_<n>`** (hall cabinet doors / drawers) | open, close | climbing route up the cabinet (open drawers = steps). `{open: bool}` |
| `hallway.phone` (landline on a hall table) | press (play message) | answering-machine message: story plays a dialogue (`interacted` with verb `press`) |
| `hallway.shoe_rack`, `hallway.coat_pocket` | open / search | containers (collectibles) |
| `hallway.radiator_valve` | use | flavour (warm spot: Bramble's nap side quest) |

### Kitchen (chapters 2, 5, 6)
| Id | Verbs | Behaviour |
|---|---|---|
| **`kitchen.fridge`** | open, close | inside must be walkable (shelves you can stand on); the story places the frozen robot toy (Seven) on a shelf and the birthday cake (ch6). `{open: bool}`; contents per shelf ok |
| **`kitchen.microwave`** | open, close, use (timer) | `{open, running}`; when a run ends the story reads what was inside (thaw Seven: ch2). Needs `state_changed` when it dings. |
| **`kitchen.toaster`** | push (lever) | pops after a moment; **launches whatever stands on top** up to the wall cabinets (ch2 route) |
| **`kitchen.oven`** | open, toggle (light) | oven light on = lights the pet corner (ch2 boss weak spot). `{light: bool}` |
| `kitchen.tap` | toggle | water runs; `{on: bool}` (Gobble's side quest, flavour) |
| `kitchen.kettle` | toggle | boils, steam, click (ch5: steam hides you) |
| `kitchen.drawer_<n>` / `kitchen.cupboard_<n>` | open | containers (Seven's wind-up key: side quest) |
| `kitchen.radio` | toggle | `{on: bool}`; story uses it for Lumen's broadcast (ch2) |

### Bathroom (chapters 3, 5)
| Id | Verbs | Behaviour |
|---|---|---|
| **`bathroom.tap_bath`** | toggle | fills the bath: `{water: 0..1}` must rise while on (and stay); the story waits for `water >= 0.8` (ch3) |
| **`bathroom.plug`** (plug chain) | pull | drains the bath: `water` falls to 0 (ch3 boss) |
| **`bathroom.toilet`** | press (flush) | flush; story reads `interacted` (ch3 gag) |
| **`bathroom.washing_machine`** | open, use (cycle) | door + cycle (ch5: Bramble is inside; open the door after the cycle). `{open, running}` |
| `bathroom.tap_sink` | toggle | flavour |
| `bathroom.mirror_cabinet` | open | container (gear) |

### Living room (chapters 4, 6)
| Id | Verbs | Behaviour |
|---|---|---|
| **`living_room.tv`** | toggle, press | `{on, channel}`; an original cartoon per channel. If one channel can show a "night lantern" image (Lumen's broadcast, ch4), the story will tune to it with `set_state`. |
| **`living_room.remote`** | press (buttons: power, channel up/down) | big buttons, pressed by jumping on them or by a toy; power button stiff: `requires` heavy toy (teddy) in ch4 |
| **`living_room.piano`** | press (keys) | each key plays a note; story listens to the sequence of key ids (`living_room.piano_key_<n>` or verb + state) to detect Lumen's tune (5 notes) |
| **`living_room.piano_bench`** | open | container: Grandpa's letter (story item `letter`); story locks it until the tune is played |
| `living_room.book_<n>` | pull, open | containers (gears, a photo) |
| `living_room.lamp` (floor lamp), `living_room.curtains` | toggle / pull | Coco's stage-show side quest |
| `living_room.radio` (or record player) | toggle | music on: stage show |
| `living_room.clock` (mantel) | use | flavour |
| `living_room.sofa_cushion_<n>` | pull / push | lift a cushion: hidden collectibles, Brick's remote (side quest) |

**Status (S4):** interact milestone B and house run 2 built every object above; the story data uses
their ids. Still placeholders: `hallway.light_switch` (ch5: please build a real one by the living-room
door) and `hallway.lantern` (Lumen's winding key: story-owned, a 4 s hold).

**Ids already aligned with milestone A** (story data now targets them):
- `kitchen.drawer_2` holds `seven_key` (side quest), `kitchen.drawer_3` (right by the sink) the `battery` (`c2_supplies`);
- `kitchen.fridge` holds a watch gear;
- `living_room.remote_power` with `set_requires(... ["teddy", "tank", "dino"])` in chapter 4;
- `living_room.remote` (any button);
- `living_room.tv` channel 4 ("Night Lantern") for Lumen's broadcast;
- `living_room.book_1` (gear) and `book_2` (`cocktail_lance`).

Every other id in the tables above is covered for now by a story **placeholder** (`StoryPlaceholder`,
the chapter's `stub_spots`): a minimal real Interactable at the right place (same targeting, prompt,
locks, requirements and containers as the real objects). It is freed the moment a real object with
the same id is built, so the interact lane can build them in any order. Building
the bold ones in the bedroom first would turn chapter 1 into a fully physical slice:
`bedroom.walkie_talkie` (a yellow toy walkie-talkie stands on the desk now), `bedroom.book_*`,
`bedroom.toy_chest`, `bedroom.door`.

**Item models wanted** (revealed items; today any other id shows a gold star):

| Item id (or prefix) | Look |
|---|---|
| `button_eye` | a dark brown 4-hole coat button (Bramble's eye) |
| `seven_key`, `winding_key` | a brass wind-up key (key model ok) |
| `gear:*` | a small brass gear (gear model ok) |
| `soldier:*` | a little green army man |
| `sticker:*` | a pink star sticker |
| `pearl` | a pearly bath bead |
| `cocktail_lance` | a cocktail stick with a paper flag |
| `brick_remote` | a small RC remote with a tank sticker |
| `letter`, `photo`, `walkie` | the existing models |

**Pickups the story places itself** (collectibles lying around: green soldiers, watch gears,
stickers) are auto-collected by walking over them (story code, `src/story/`), so they need nothing from
the interact lane. Items inside containers use `set_contents` + the revealed `<container>.item`.

## 13. Rooms and markers needed (for the house lane)

**Rooms:** the five planned (bedroom, hallway, kitchen, bathroom, living room) are enough for the main
path. The hallway needs, as decor or props:
- a **tall hall cabinet** (about 70 units, climbable by drawers / doors, ledges) with the **STORAGE
  box** on top;
- a small hall table with the landline phone;
- a shoe rack, a coat stand, a radiator and a runner rug.

Optional, only if cheap: a laundry nook off the bathroom (otherwise the washing machine stands in the
bathroom).

**Connections the story uses:**
- bedroom ↔ hallway: crawl under the bedroom door. This is the end of chapter 1, so the door must be
  closed in chapter 1 and crawlable.
- hallway ↔ kitchen: the door left ajar (vehicles pass).
- hallway ↔ bathroom: a closed door with a crawl gap; the story unlocks it in chapter 3.
- hallway ↔ living room: an ajar door.
- kitchen ↔ living room: the **cat flap** (shortcut, chapter 5 stealth).
- bathroom ↔ kitchen: a **vent** (chapter 5, optional route).

The story needs a way to keep a passage shut until a milestone, for example
`set_locked("hallway.door_bathroom", true, "...")` if doors are interactables, or a House call.

**Markers** (`room.markers`, addressed `<room>.<name>`). The story uses each one as a spawn point,
quest target, cutscene camera or boss arena. Positions in brackets are suggestions in the versus
room's local space; on the single-room maps the story falls back to these values.
| Marker | Use |
|---|---|
| `bedroom.desk_top` [30, 28.4, -40] | ch1 start (Pip wakes on the desk) |
| `bedroom.desk_edge` [24, 28.4, -36] | ch1 first goal (the edge of the desk) |
| `bedroom.floor_desk` [28, 0, -24] | ch1 "get down" goal |
| `bedroom.bookshelf` [56, 0, 14] | ch1 books |
| `bedroom.bed` [-53, 18.4, 18] | Bramble on the bed |
| `bedroom.camp` [-8, 0, 36] | base camp (toy chest front) |
| `bedroom.arena` [6, 0, 6] | ch1 boss arena (play-mat) |
| `bedroom.door` [44, 0, 50] | ch1 end: crawl gap |
| `bedroom.cam_window` [0, 40, 40] | cutscene camera |
| `hallway.from_bedroom`, `hallway.from_kitchen`, `hallway.from_bathroom`, `hallway.from_living` | arrivals |
| `hallway.cabinet_base`, `hallway.cabinet_top` | ch7 ascent start / boss arena |
| `hallway.phone` | ch2 answering machine |
| `kitchen.fridge_front`, `kitchen.counter`, `kitchen.pet_corner` (boss arena), `kitchen.cat_flap` | ch2, ch5 |
| `bathroom.tub_rim`, `bathroom.tub_center` (boss arena), `bathroom.washer` | ch3, ch5 |
| `living_room.tv_front`, `living_room.piano`, `living_room.bookcase_top`, `living_room.under_sofa`, `living_room.cake_table` | ch4, ch6 |

Each room also needs a `<room>.start` marker, the default spawn when a save or chapter starts there.

---

## 14. How the story is built (for the lead and other lanes)

**Code** (`src/story/`):
- `story_director.gd`: `match.story`. It runs quests, actions and enemies, and handles saves.
- `mode_story.gd`: the `"story"` game mode.
- `story_state.gd`: the save data (see `docs/STORY_CONTRACTS.md` §3).
- `story_data.gd`: loads JSON.
- `story_launch.gd`: starts the story from a slot.
- `story_rooms.gd`: builds the single-room story maps.
- `story_markers.gd`: fallback markers.
- `story_enemies.gd` and `story_enemy_controller.gd`: Dimmed toys on the bot AI. Beaten ones fall asleep.
- `story_pickup.gd`: walk-over collectibles.
- `story_lantern.gd`: Lumen.
- `story_mood.gd`: the cold light.
- `ui/`: HUD (objective, compass, waypoint, toasts, boss bar, titles), dialogue box with the synthesized
  `voice.gd` blips and the drawn `portrait.gd`, the `cutscene.gd` camera rail, `story_menu.gd` (3 slots)
  and `journal.gd`.
- `story_api.gd`: the only door to the Interact autoload and the House API.
- `story_placeholder.gd`: minimal real Interactables standing in for objects the interact lane hasn't
  built yet (see §12); freed as soon as the real object with that id exists.

**Data** (`assets/story/`):
- `cast.json`: speakers (name, colour, voice pitch/timbre, portrait look).
- `items.json`, `collectibles.json`.
- `side/<id>.json`: one file per side quest (format below).
- `chapters/chN.json`.
- `dialogue/*.json`.

French goes beside every English string as `<key>_fr` (or `"fr"` in a dialogue line).
`tools/i18n/fr_story.py` collects it into `strings.csv`; run `python tools/i18n/make_csv.py`.

**A chapter** (`chapters/chN.json`):
- `title`, `subtitle`, `room`, `time_of_day`, `start` (marker), `hours`.
- `toys`: the named cast, `[{id, type, name, marker, offset, rot}]`. `id` is used by objectives (`toy`).
- `setup`: actions run on every load (locks, contents).
- `on_interact`: `{object id: [actions]}`, flavour reactions.
- `cutscenes`: `{id: [shots]}`.
- `first_quest`, `quests`.
- `stub_spots`: placeholders `[{id, pos | marker + offset, verb, prompt, requires, reach, look}]`, used
  only while no real object has that id. `pos` values in story data are room-local (the room is the id's
  prefix, or `room`); markers are the house's (`<room>.<name>`), else the story's own (`story_markers.gd`).
- Doors: `hallway.door_bedroom|kitchen|bathroom|living_room`, `kitchen.cat_flap`, `bathroom.vent` with
  `{open}` (and `crawl` for the bedroom door); `lock` = shut with a reason.

**A quest:**
- `{id, main, title, desc, objectives: [...], on_start, on_done}`.
- An objective is `{type, text, marker, checkpoint, save, on_start, on_done, ...}`.

| type | fields | done when |
|---|---|---|
| `goto` | marker (or toy), radius, kind? | the hero (riding that kind) is near the marker / named toy |
| `collected` | cat, count | that many collectibles of a category are found |
| `interact` | target (id, `*` suffix = prefix), verb?, kind? | `Interact.interacted` fires for it (by that toy kind) |
| `state` | target, key, op, value | `Interact.get_state(target)[key] op value` |
| `collect` / `have` | item, count | the item is in the bag (a revealed `<container>.item` collected gives it) |
| `deliver` | item, toy or marker, radius, consume | the hero brings the item there |
| `possess` / `unpossess` | kind?, toy? | the hero rides that toy / is back on foot |
| `defeat` | tag, phases [{below, do}] | every enemy spawned with that tag is beaten; phases fire once when the first one's health drops below a ratio |
| `race` | checkpoints [markers], time, bonus, kind, radius | all hoops passed in time (it restarts on failure) |
| `survive` | time, waves [{at, kind, marker, count, tag}] | the time has passed |
| `stealth` | marker, tag, detect | the marker is reached without a Dimmed toy of that tag hunting you (else back to the checkpoint) |
| `sequence` | targets [ids] | the ids are interacted with in that order |
| `evade` | hazard, marker, radius, hides [markers], hide_radius, kind? | the marker is reached; caught by the hazard outside a hiding spot -> back to the checkpoint (set pieces) |
| `talk` / `cutscene` / `wait` | dialogue / cutscene / time | it played |
| `flag`, `room`, `chapter_end` | | |

**Actions:**
- story flow: `dialogue {id, scene, once}`, `note`, `cutscene`, `title`, `start_quest {id, requires}`, `chapter_end`;
- toys and the bag: `unlock_toy {kind, name}`, `give_item`, `take_item`, `move_toy`, `remove_toy`, `flag`;
- objects (through the Interact API): `lock` / `unlock`, `contents`, `set_state`;
- enemies: `spawn_enemy {kind, marker, tag, count, boss, health, shielded, wreck}`, `unshield {tag}`, `clear_enemies`;
- position and saving: `teleport`, `checkpoint`, `save`;
- presentation: `mood {cold|normal}`, `lantern {marker, glow cold|warm|off|remove}`, `toast`, `sting`, `sfx`, `wait`;
- set pieces: `hazard {id, look vacuum|cat|slippers|wave, path [markers], speed, radius, pause}` starts a
  big moving thing walking a loop (re-issue it with another path to change its route mid-scene),
  `hazard_stop {id}`. Script `story_hazard.gd`, loaded on demand.
- set-piece props: `props {id, items: [{look cushion|box, marker, offset, size [x,y,z], rot, color}]}`
  spawns plain shapes with collision (the cushion fort's walls), `props_clear {id}` removes them.
- exploration: a collectible with `"container": "<object id>"` hides in that object; pair it with a
  chapter `on_interact` dialogue with `"once": true` for its family story fragment.
- `launch`: only while the real toaster is missing (placeholder for its launch).

**A side quest** (`assets/story/side/<id>.json`, one file per quest; other lanes add new files only):
```
{ "id": "s_nap",                   // = the file name; must not look like a chapter id ("c3_...")
  "chapter": 1,                    // offered from this chapter on
  "room": "bedroom",               // where it is tracked on the HUD ("" = anywhere)
  "auto": "chapter",               // offered automatically (the only mode today)
  "after": "c1_camp",              // optional: only once this main quest is done
  "title": "Nap Spot", "title_fr": "Le coin sieste",
  "desc": "...", "desc_fr": "...",
  "objectives": [ ...same objective types as main quests... ],
  "on_start": [actions], "on_done": [actions],
  "dialogue": { "s_nap_done": {"mode": "scene", "lines": [{"who", "en", "fr"}]} } }  // its own lines
```
- Optional: `"until": N` (only open up to chapter N; a running one is marked `missed` after that),
  `"toys"` (its own named cast, same format as a chapter's: `{id, type, name, marker, offset}`, spawned
  while its room is loaded and the quest runs), `"spots"` (placeholder objects like `stub_spots`, e.g.
  a curtain only a monkey can climb) and `"on_interact"` (`{object id: [actions]}` while it runs).
- **Challenges** (replayable, with medals): add `"medals": {"gold": 16, "silver": 22, "bronze": 30, "unit":
  "seconds"}` (`unit` `seconds` / `time` or `score` / `points`), optionally `"challenge": true` and
  `"start": "<room>.<marker>"`. A challenge's own `"toys"` spawn whenever it runs (also on a retry
  chapters later), so it can bring its toy into the room after the chapter's cast has moved on.
  - Result: the time of the quest's `race` / `timed` objectives (seconds, summed, lower is better). With
    `unit: "seconds"` and no race, the quest's own time from start to done (scenes and dialogue don't
    count). With `unit: "score"`, the score (higher is better). Score comes from the
    `{"do": "score", "add": 1}` action (e.g. in `on_interact` hooks for targets) on the running challenge.
  - When it ends: a medal toast with the result ("New best!"), a stinger (gold `victory`, silver
    `flag_captured`, bronze `lead`, none `draw`), and the save keeps `{best, medal, by, tries}` in
    `flags.challenges[<id>]` (best result and best medal kept separately).
  - Retry: Journal > Challenges (every challenge played or running, best, targets, a Retry button that
    puts you back at `start`), a "Try again" spot at `start` once it has been played, or the
    `{"do": "retry", "id": "<id>"}` action. Rewards in `on_done` are given again on a retry only if they
    are not collectibles you already own.
  - Test: `shot.ps1 -Scenario story_medals [-Extra "--only=<id>"]` plays it twice and opens the journal.
  - Example: `s_trials` (Dash's bedroom time trial).
- `"markers": {"<room>.<name>": [x, y, z, yaw]}`: room-local points (yaw in degrees, optional) the quest
  uses by name like any marker (checkpoints, start, toys). Looked up after the house's markers and before
  the story's own; only while the quest runs (and for its `start` on a retry).
- `climb {marker, time, sfx}` action: the ridden toy scrambles up to a marker (curtain, cord, hover
  jets). Pair it with a spot that `requires` the right kind.
- Rewards: `{"do": "give_item", "item": "gear:<id>"}` / `"sticker:<id>"` / `"soldier:<id>"` gives a
  collectible. List it in `collectibles.json` with `"reward": true` so the counters know it.
- Ids starting with `s_` are taken by the story lane. Other lanes should prefix their own, e.g.
  `ix_secret_fridge_magnet`.
- French: put a `<key>_fr` beside each text, or `"fr"` in dialogue lines. `tools/i18n/fr_story.py` picks
  them up from every JSON under `assets/story/`, so no separate French file is needed.

**A dialogue** (`dialogue/*.json`):
- `{id: {mode: "scene" | "radio", lines: [{who, en, fr, radio?}]}}`.
- Scene dialogues stop the game and advance with A / Space / E (B skips).
- Radio dialogues play while you move.

**Post-game (free play after THE END).** The last `chapter_end` sets the flag `story_done` and the save's
checkpoint to the post-game start; "Continue" then loads `chapters/postgame.json` instead of a chapter:
every door and passage open, afternoon light, every toy kind unlocked, no main quest. In free play:
- every side quest is offered whatever its `chapter`, and `until` no longer applies ("missed" ones open
  again), except quests with both `until` and their own `toys` (the ability secrets that bring a second
  copy of a friend: the reunion already places every friend; memory on Low);
- every challenge (`"challenge": true`) is **dormant**: no steps advance, no toy spawns, no race slot is
  taken. It wakes when the player starts it from Journal > Challenges (every challenge is listed there in
  free play) or from its "Start" / "Try again" spot at its `start` marker; only one is awake at a time
  (starting another puts the first back to sleep);
- story toys (chapter cast and side-quest toys) leave with their room when it unloads, unless ridden or
  driven elsewhere, and come back when it loads again (free play walks every room);
- every collectible not yet found is still there (pickups per loaded room, container finds);
- the last chapter may carry a `"post_game": {"setup": [...], "time_of_day": "morning", "start": "<marker>"}`
  block: in free play its `setup` runs on every load after the free-play one (instead of the chapter's own
  setup, which never runs again), and its `time_of_day` / `start` replace the defaults;
- a side quest with `"postgame": true` opens **only** in free play (the interact lane's toy-box reunion,
  gold-only challenge variants);
- `story_budget -Extra "--chapters=pg"` measures it (159.7 MB on Low at its start).

**A collectible** (`collectibles.json`):
- categories `soldier` / `gear` / `sticker`, each `{id, room, pos | marker}`, or `container` (an
  Interact id), plus `note` (gears).
- Free ones are walk-over pickups; the ones in a container come out through `set_contents`.
- Categories: `soldier`, `gear`, `sticker` and `page` (Grandpa's journal: 10 pages that tell how Lumen was
  made; their `note` is the page text, shown in Journal > Finds in order).
- `marker` + `pos` (offset) places a pickup on a house marker (high places = ability gates: flight,
  climbing, hover jets). `hint` / `hint_fr`: shown in Journal > Finds under "Still hidden in this room"
  (three at most) while it is not found.
- Room sets: once every find of a room is collected, a toast and a sting, a gold star on the journal map,
  and the prize from `"sets": {room: "cat:id"}` (a sticker per room).

**An interactable:** see `docs/INTERACTION.md` (interact lane). The story needs the ids in §12.

**Tests:**
- `tools/shot.ps1 -Scenario story_ch1`: chapter 1 walkthrough, screenshots.
- `story_smoke [-Extra "--from=N"]`: plays every chapter by solving each objective; exit code 6 if stuck.
- `story_ui`: pause menu, journal tabs.
- Saves of these scenarios go to slot 3 (index 2).

---

## 15. Memory (Low / Switch profile)

**Limit (S7, lead decision):** story mode on Low: **fail above 175 MB static, work at 173 MB or less**
(`story_budget` warns above 173). Why: `mem_budget.gd` already accepts 178 MB for `low_split4` (4-player
split-screen on the Switch profile), so single-player story at 175 stays inside the envelope the project
accepts; static memory is a small part of the Switch's ~3.2 GB; the old 168/170 was a content-growth guard.
Measure with `-Engine "--fixed-fps 60" -Extra "--seed=1234"` (repeatable to about ±0.35 MB). The older
sections below were written against 166-168.

**Raised to 180 / 178 (2026-12-13, lead decision, radio and barks merges).** Main already read 174.0 MB worst
(ch5) before them; the radio adds ~1.8 MB from boot and the barks ~0.8 MB (176.6 worst with both). The Low match
profiles got the same +5 MB in `mem_budget.gd` (low_split4 is now 183), so the reasoning above still holds.

### Cut for memory, restore later
Kept out on Low so every chapter stays at 167 MB or less in a full session. Put them back once a release
export (no debug compile data) gives the headroom:
- ~~Chapter 6: Skylark and Gobble over the radio; big Dimmed knight instead of the big dino.~~ **Restored
  in S5** (house run 4: chapter 6 measured 163.7 MB without them; with them 164.9 MB fresh, Low, seed 1234).
- **Chapter 6:** Coco's stage show moved to chapter 4 (she spawns there now).
- **Chapter 7:** a three-kind cast (Skylark, Bramble, Wobble) instead of five (Brick and Clash were cut; Clash's hoops stay in the race text).
- **Ability-gated secrets:** the side quests that bring their own toy close after chapter 4 (`"until": 4`; S6: at 5 their plane, monkey and tank loaded at chapter 5's start, about 1.8 MB),
  so their toys never load in chapters 5 to 7.

Measured with `shot.ps1 -Scenario story_budget -Low [-Extra "--chapters=1+2+...,--limit=166"]`. The
scenario starts each chapter, plays its opening and reads static memory, working set and VRAM. To see
what each story script costs, run `story_mem -Low`.

**Where the story's static memory goes (debug binary, Low):**
- The story scripts cost about 4.4-5.0 MB of compiled GDScript together. The director alone is about
  0.5 MB; the rest is how the class graph compiles. Comments cost nothing (tested).
- Each toy kind present costs about 0.6 MB, for its rig and LOD caches (measured: chapter 7 lost
  1.2 MB when its cast went from 5 to 3 kinds).
- Parsed story data was about 1 MB with every chapter loaded. Now only the current chapter, `side`
  and the shared files stay parsed (`StoryData.keep_only_chapter`).
- Collectible pickups exist only in loaded rooms. The lantern script loads only in the two chapters
  that use it.

**Results** (static MB at chapter start; the limit for versus Low is 170):

| Chapter | Before (in-session run) | After (in-session run) | After (fresh process) |
|---|---|---|---|
| 1 | 167.1 | 166.3 | 165.7 |
| 2 | 167.9 | 166.9 | |
| 3 | 162.6 | 161.4 | |
| 4 | 161.4 | ~161 | |
| 5 | 168.9 | 167.0 | |
| 6 | 170.7 | 169.3 | 168.1 |
| 7 | 171.5 | 170.5 (5 kinds) | 169.2 (5 kinds), 168.0 (3 kinds, kept) |

The target was 166 MB or less in the worst chapter, and **it is not met**. Static memory falls
about 1-2 MB per chapter, and the worst moments are the living-room and hallway set pieces (6-9 toy kinds
on screen).

What would close the gap:
- release builds, which don't keep the debug compile data;
- or toy rig/LOD caches that are freed when a kind leaves the room (perf / house lanes);
- or a story Low limit of 170 MB, like versus. Story runs no 10-bot match, so its working set
  (860-920 MB) and VRAM (224-243 MB) are below the versus figures.

Story waves now reuse the kinds already in the chapter's cast, so fights add no new rig caches.

**S4 (limit 168, a full session):**
- `RigSkin` now reference-counts the shared rig geometry, skin and LODs per toy kind and frees them
  when the last pawn of that kind is freed.
- At chapter start the director drops the SFX stream cache and, on Low, MeshGen part meshes nothing
  else holds.
- The chapter 6 cast is lighter: Coco plays in chapter 4, and Skylark and Gobble speak over the radio.
- `story_budget` now runs from `scenarios.gd`, so the story test harness (0.3 MB) is no longer counted.

| Chapter | Full session, Low static MB |
|---|---|
| 1 | 162.5 |
| 2 | 164.0 |
| 3 | 158.4 |
| 4 | ~155 |
| 5 | 164.0-164.6 |
| 6 | 166.6 (was 169.2-169.4) |
| 7 | 167.5-168.2 |

**S5 (limit 168, full session, after merging interact milestone C):** the merge added about 1 MB in every
chapter (169.0 in ch7). Parsed side quest files are now dropped except the running ones
(`StoryData.keep_side`; 27 files, more coming from the interact lane), and side dialogue is looked up by its
quest id instead of a scan of every file.

| Chapter | Full session, Low static MB | Fresh process |
|---|---|---|
| 1 | 162.2 | |
| 2 | 165.6 | |
| 3 | 158.4 | |
| 4 | 158.0 | |
| 5 | 166.8 | ~166.9 |
| 6 | 167.6 | ~166.5 |
| 7 | 167.9 | 165.0 |

**End of S5** (after merging interact E/F and house run 4, ch.6 cast restored; full session, Low,
`--seed=1234 --fixed-fps 60`): ch1 163.7, ch2 166.2, ch3 159.4, ch4 159.1, **ch5 168.2**, ch6 167.8,
ch7 167.9. Fresh process: ch6 164.9, ch7 165.0. The session drift (about 3 MB) is what puts ch5 0.2 MB
over the 168 limit.

**S6, session drift measured** (`story_budget` now logs a `STORY DRIFT` line per chapter: object and
resource counts, and the sizes of the Mats / MeshGen / RigSkin / Fx / Particles / Corpse / Sfx caches).
Chapter 5 started fresh: 167.7 MB. The same chapter after chapters 1-4 in the same process: 167.8 MB.
The drift between a fresh process and a full session through chapter 5 is now **about 0.1 MB**: the
rig refcount, the cache trims and `keep_side` already release what earlier chapters used. The earlier
"3 MB" compared chapter 7 runs from different builds. So chapter 5 was heavy on its own: six rig kinds
at its start (trooper, Hush, Bramble and three patrol kinds). Its patrols were briefly Dimmed teddies and a
robot; with the 175 MB limit (S7) the knight / robot / dino patrols are back: three silhouettes read better in the dark.

**S8, in play** (`story_budget -Low ... --inplay`: at each chapter start, one of every enemy kind the
chapter can spawn, all at once, a pessimistic worst case): ch1 170.3, ch2 173.9, ch3 165.0, ch4 166.5,
ch5 171.5 MB (limit 175, target 173). The first enemy of a session costs about 5-6 MB on its own (bot AI
and navigation, compiled once), whatever its kind. Ch2 is 0.9 MB above the target: that is the Gobble
boss's second phase (Gobble plus two Dimmed racers), a real moment of play. Both kinds are already in the
chapter's cast, so a kind swap would not help; it stays under the 175 limit.

The 167 target is **not met** in chapters 6 and 7 (0.6-0.9 MB over). About 3 MB of it is session drift
(compiled scripts of every toy kind and object met so far: they stay loaded), and chapter 7 holds the
bedroom only because the hall cabinet is next to its door (no part of chapter 7 happens there). Locking
the bedroom door in chapter 7 plus a house rule "don't prefetch a room behind a locked door" would leave
chapter 7 with the hallway alone.
