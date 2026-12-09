# TOYBOX TAKEOVER — Game Plan  *(working title)*

> Redefined 2026-12-07. Supersedes the old "Toy Wars FPS" prototype (kept in `_legacy/` for reference).


## 0. Status (updated 2026-12-08)

**Playable now** — double-click `Play Toybox Takeover.bat` (runs with a RAM safety limit).

| Area | State |
|---|---|
| Rooms | Four rooms of the same house: kid's bedroom, kitchen, bathroom, living room (the biggest, 220 × 170); each with ramps to high ground, CTF bases, a central hill, bot-reachable everything (`docs/ROOMS.md`) |
| Bedroom | Detailed kid's bedroom: toy-plastic + printed-fabric shaders, road play-mat, posters/drawings/clock/growth chart (generated art), gathered curtains, garden through solid glass, mobile + glow stars, decals, sunbeam dust; see `docs/ART.md` |
| Trooper | Skinned green army man (waxy soft plastic): stride-matched walk/run/sprint, strafe, crouch, aim, recoil, reload, throw, hit/death, parachute; FPS viewmodel; see `docs/ANIMATION.md` |
| Toys | RC Tank, Prop Plane, Monster Racer, Glam Doll (Glam Blaster), Teddy Bear (Pillow Bazooka), Wind-up Robot, Knight, Wind-up Dino, Cymbal Monkey, Ninja, Pirate Captain — all possessable, skinned, animated faces, printed liveries |
| Modes | Team Battle, Free-for-all, Capture the Flag, King of the Toybox, Toy Takeover |
| Bots | Nav-mesh bots that fight, ride every toy type, play objectives; 4 skill levels |
| Local MP | 1–4 player split-screen (keyboard+mouse + controllers) |
| Online | Host/join by IP (ENet, port 24680), dedicated server (`--server`), bots fill slots, drop-in |
| Room editor | Place/move/rotate/delete furniture, toys, spawns, flags, hill; wallpapers; save/test/host |
| Audio | Generated music (menu/battle/victory), synthesized toy SFX, engines, footsteps, announcer |
| Menus | 3D diorama main menu, match setup, settings, online, pause — all gamepad navigable |
| Physics | ~117 physical props with realistic mass (books 2 kg, blocks 2.6–6 kg, chest 20 kg, crayons, piggy bank, trophy, cactus); hinged books fall open and flutter; weapons push by impulse, toys by momentum; breakable into debris |
| Effects | Particle fireballs, smoke, sparks, dust, splinters, paper; scorch marks; burning/smoking damaged toys; wrecks break into charred per-bone parts |
| Parachute | Eject from planes any time (ejection seat), parachute with opening delay + steering, fall damage |
| Story mode | "The Winding Key": 7-chapter campaign (en/fr), quests/dialogue/cutscenes/saves (3 slots), journal + compass, Dimmed enemies and bosses; chapter 1 polished, chapters 2-7 rough on single-room maps until the apartment lands; ~2 h built of 13.5 h designed (`docs/STORY.md` §11) |
| Perf | Colour-batched merging, one draw per book/skinned toy, shared shader variants; 60 s bots on High ~1.5 GB peak, ~136 fps; Low static+VRAM ~380 MB; `budget` scenario guards limits (`docs/PERFORMANCE.md`) |

**Known gaps / next:** CTF bot flag-running needs tuning · client-side prediction for online movement ·
Windows export + installer · LAN server browser · Blender-made hero models (portable
Blender 5.3 in `D:\tools`) · controller rumble · options for key rebinding.

## 1. The pitch

You are a **little green plastic soldier** dropped into a giant kid's room. Every toy in the room is
asleep — and you can **jump inside any of them and take control**: an RC tank, a propeller plane,
a monster-truck racer, a fashion doll, a teddy bear, a wind-up robot... Team battles, free-for-all,
capture the flag, king of the hill — with friends, online, split-screen, or against bots.

Original game, inspired by the *feel* of late-90s console toy shooters. Own name, own characters,
own art. No brands (a "Glam Doll", never a real doll brand).

## 2. Pillars (what we never compromise on)

1. **Possession is the hook.** Seeing a toy, running to it, diving in and suddenly playing a totally
   different game (driving, flying, brawling) — that loop must feel great in 2 seconds.
2. **Scale sells the fantasy.** You are 5 cm tall. A bed is a mountain, a book is a wall, a pencil a log.
3. **Cartoon, but modern.** Glossy plastic, soft shadows, warm window light, crisp textures on the
   room (wood, carpet, fabric). Bright, readable silhouettes and team colours.
4. **Couch + online + bots, same game.** Every player — keyboard, gamepad, bot, remote — drives a
   pawn through the same input interface. More players = more fun; bots fill every empty slot.
5. **Built for Switch from day one.** Gamepad-first controls, a strict performance budget, a
   low-spec rendering profile tested on PC.

## 3. Game design

### Players & possession
- Everyone spawns as a **Trooper** (green soldier, team-tinted). Trooper: rifle (hitscan), grenade, jump.
- Walk up to an unoccupied toy → `Possess` (E / gamepad Y). The trooper dives in, the toy wakes up
  with team-coloured eyes and a team ring.
- `Possess` again → eject. The toy goes back to sleep and **anyone** (even an enemy) can take it.
- Toy destroyed → you are ejected as a trooper (your trooper keeps its own health).
- Trooper dies → respawn at your base after 3 s. Destroyed toys respawn at their spawner after ~20 s.
- Camera: **third-person or first-person for every pawn**, toggled with `V` / gamepad R3.

### Toy roster
| Toy | Role | Primary | Secondary | Status |
|---|---|---|---|---|
| Trooper (green soldier) | base form, can possess | rifle | grenade | v1 |
| RC Tank | heavy armour | cannon shell (splash) | machine gun | v1 |
| Prop Plane | air superiority | twin guns | bombs | v1 |
| RC Monster Racer | speed / ramming | ram damage | nitro boost | v1 |
| Glam Doll | agile duelist | sparkle blaster | high-kick dash, double jump | v1 |
| Teddy Bear | tank on legs | big punch | ground slam (AOE) | v1 |
| Wind-up Robot | ranged support | laser eyes | hover jump | v1 |
| Wind-up Dino | bruiser | chomping bite | roar shockwave (knock-back, staggers fighters) | v1.1 |
| Knight | armoured duelist | 3-hit sword combo (bats props) | hold shield: frontal block, guard meter | v1.1 |
| Cymbal Monkey | crowd control | cymbal clash shockwave | scrambling dash (bowls enemies over) | v1.1 |
| Ninja | skirmisher | fans of throwing stars (refilling ammo) | dash / air vault, double-jump flip | v1.1 |
| Pirate Captain | gunslinger | cork flintlock (5 corks, re-cork) | cutlass slash | v1.1 |
| Toy Helicopter / Jack-in-the-box turret | extra | — | — | backlog |

### Modes
- **Free-for-all** — most knock-outs wins.
- **Team Battle** — Green Team vs Orange Team.
- **Capture the Flag** — flags on opposite sides of the room (no flying with the flag).
- **King of the Toybox** — hold the zone (e.g. on top of the bed) to score.
- **Toy Takeover** *(our own mode)* — teams score every second for every toy they currently control.

### Room customizer (before launching a match)
- Pick a room template (Bedroom, Playroom), wallpaper and floor style.
- Place / move / rotate / delete furniture and obstacles (bed, desk, bookshelf, block towers, book
  stacks, racing-track ramps...), toy spawners, team bases, flags and the hill zone.
- Match settings: mode, score/time limit, bot count and difficulty, teams, friendly fire.
- Save / load rooms (JSON). Then **Play Offline** or **Host Server**; joining clients receive the room
  layout from the host.

### Multiplayer
- **Local split-screen**: up to 4 players on one machine (1 keyboard+mouse + gamepads).
- **Online**: host (listen server) or dedicated headless server; up to 16 participants, bots fill slots.
- Bots can be on your team or against you; offline = same code with no remote peers.

## 4. Architecture (Godot 4.7, GDScript)

```
Participant (name, team, score)  ──owns──>  Controller  ──InputState──>  Pawn (current)
     Human (device N: KB/M or pad) | Bot (AI) | Remote (network)           Trooper | Tank | Plane | ...
```
- **InputState**: one struct (move, look, fire, alt, jump, possess, boost, camera toggle). Every pawn
  reads only this, so local players, bots and network players are interchangeable.
- **Server-authoritative simulation**: the host simulates every pawn; clients send InputState at
  tick rate and receive snapshots (20–30 Hz) which they interpolate. Camera look is applied locally
  for zero-latency aim. Offline play = host with no peers (one code path).
- **CameraRig** per local player (SubViewport for split-screen), FPS/TPS anchors per pawn.
- **GameMode** classes own spawning, scoring, win conditions and bot objectives.
- **MapData** (JSON) → **MapBuilder** builds room, props, spawners, nav mesh (baked at runtime).
- **Transport layer is abstract**: ENet on PC; Nintendo's networking (NEX/LDN) would plug in on Switch.

```
src/core  src/pawns  src/controllers  src/camera  src/combat  src/modes  src/map  src/net  src/ui  src/dev
assets/models (our .glb)  assets/textures  assets/audio  assets/third_party (Kenney etc.)
tools/blender (Python modelling scripts → .glb)  tools/sfx (sound synth)  tools/*.ps1 (run/screenshot)
```

## 5. Art & audio pipeline
- **Models**: CC0 first (Kenney, Quaternius, Poly Pizza CC0). Everything else I model in **Blender via
  Python scripts** kept in `tools/blender/` so every model is reproducible and editable.
  Toys are articulated (ball joints) → **procedural animation in code** (walk, aim, recoil, hit
  reactions). Cheap on Switch and it looks like a real action figure.
- **Textures**: CC0 PBR from Poly Haven / ambientCG for the room (wood floor, rug, wallpaper, fabric).
  Toys use glossy plastic materials (that *is* what toys look like).
- **Look**: warm window sun + soft shadows, SSAO, glow, filmic tonemap, dust motes, team-colour rims.
- **Music**: generated locally with ACE-Step (menu theme, battle themes, victory/defeat stingers).
- **SFX**: Kenney CC0 packs + a small Python synthesizer for toy-like pews, pops and engine loops.
- All third-party licences tracked in `docs/CREDITS.md`.

## 6. How I verify (not just code)
- `tools/shot.ps1 <scenario>` runs the game with a scripted **scenario** (spawn, possess a tank, fly
  the plane, split-screen...) that saves **screenshots** and a log, then quits. I read the images and
  fix what looks wrong.
- Headless **bot-vs-bot soak tests** at accelerated time to check that every mode finishes cleanly.
- **Network test**: one server + two client processes launched automatically, screenshot from a client.

## 7. Roadmap (one week, each day ends with a playable, screenshot-verified build)
| Day | Goal |
|---|---|
| 1 | Toolchain, screenshot harness, room greybox, Trooper (FPS/TPS, KB/M + gamepad), toon/plastic look |
| 2 | Possession system, Tank, Plane, Racer, combat (damage, explosions), HUD |
| 3 | Bots (nav mesh, combat, possessing toys, objectives), modes FFA/TDM/CTF/KOTH, match flow |
| 4 | Online multiplayer (host/join, dedicated server, LAN discovery), local split-screen |
| 5 | Room customizer + menus + lobby; Doll, Teddy, Robot |
| 6 | Art pass (Blender models, PBR room, lighting, VFX), music + SFX |
| 7 | Polish, Switch-profile performance pass, Windows export, docs |

## 8. Nintendo Switch strategy (honest version)
- A Switch build **cannot** be produced from this PC alone. It requires: (1) acceptance into the
  **Nintendo Developer Program** (developer.nintendo.com), (2) a Switch **dev kit**, (3) a licensed
  **Godot console port** — the open-source engine cannot ship console code, so we would use W4 Games'
  console offering or a porting studio (e.g. Lone Wolf Technology, Pineapple Works, RAWRLAB).
- Switch 1 builds also run on Switch 2 (backward compatibility).
- What we do *now* so the port is cheap later:
  - Gamepad-first input with Nintendo button layout support; no feature needs a mouse.
  - A **"Switch profile"** (Mobile renderer, 720p, no SSAO/volumetrics, lower shadow res) we test on PC.
  - Budget per view: ≤ ~200k triangles, ≤ ~400 draw calls, 30 fps with 4-way split-screen, 60 fps target single.
  - Networking behind an interface (online on Switch must use Nintendo's services; local wireless via LDN).
  - Save data, pause/suspend and account handling kept in one module (lotcheck requirements).
- Release path: **Windows first (itch.io / Steam)** → gather players & feedback → apply to Nintendo with
  a playable vertical slice → port.

## 9. Top risks
| Risk | Mitigation |
|---|---|
| Netcode feel over the internet | Server-authoritative + interpolation now; client-side prediction for the Trooper later |
| Vehicle/plane handling | Arcade physics written by hand (not realistic sim); tune with scenario screenshots + playtests |
| Art volume | Articulated toys built from scripted primitives; CC0 packs for props |
| Switch performance | Low-spec profile tested continuously, not at the end |
| Scope | Roster and modes locked per day; extras go to the backlog |
