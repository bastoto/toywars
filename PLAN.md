# MyVideoGame — Project Plan

## Vision

A cartoonish online FPS where players embody **toys in a kid's bedroom**. Free-for-all deathmatch with toy guns and drivable toy vehicles (cars, tanks, planes, buses). CoD/CS-style first-person shooting feel, but the world is oversized because *you are 5cm tall*.

## Design Pillars

These are the things we don't compromise on, even when scope pressure hits:

1. **Scale is the hook.** A bed is a mountain. A LEGO brick is cover. A pencil is a bridge. Sell this at every turn.
2. **Cartoonish, not realistic.** Bright colors, readable silhouettes, low-poly. We win on charm, not fidelity.
3. **Vehicles create chaos.** Foot soldiers and vehicles must coexist — vehicles dominate open ground, foot soldiers dominate cover.
4. **Tight FPS feel.** Shooting must feel snappy. Aim, click, hit, feedback — under 50ms perceived latency.

## Tech Stack

| Layer | Choice | Why |
|---|---|---|
| Engine | Godot 4.6 | Free, code-friendly, .tscn files I can edit directly |
| Scripting | GDScript (primary), C# (later if needed) | Fast iteration; C# only for hot paths |
| Renderer | Forward+ (already set) | Best 3D quality on Windows |
| Physics | Jolt (already set) | Modern, fast, good for vehicles |
| Networking | Godot MultiplayerAPI + ENet | Built-in, free, battle-tested |
| Assets | Kenney.nl (CC0) | Matches cartoonish toy aesthetic perfectly |
| Animations | Mixamo (free) for humanoid; custom for vehicles | |
| Packaging | Godot export to .exe + Inno Setup installer | Free, gives a real Windows installer |

## Project Structure

```
assets/
  models/        # .glb files from Kenney etc.
  textures/
  sounds/
  music/
scenes/
  player/        # player, weapons (viewmodels)
  vehicles/      # car, tank, plane, bus
  world/         # the kid's room, props
  ui/            # HUD, menus
scripts/
  player/
  weapons/
  vehicles/
  systems/       # health, damage, score, spawning, match flow
  ui/
  network/       # multiplayer (Phase 5)
materials/
fonts/
PLAN.md          # this file
```

## Phased Roadmap

### Phase 1 — Core FPS Feel  *(current phase)*
**Goal:** A first-person toy soldier in a prototype kid's room, shooting a blaster at a target dummy. **No external assets yet — primitives only.**

- [ ] First-person character controller (WASD, mouse look, jump, sprint)
- [ ] Kid's-room-scaled prototype room (walls, floor, ceiling, oversized bed, dresser, window with sunlight, ceiling bulb)
- [ ] Blaster weapon (hitscan, crosshair, muzzle flash, fire rate)
- [ ] Target dummy (takes damage, flashes red, gets destroyed)
- [ ] HUD: crosshair, health, ammo

### Phase 2 — Combat Loop
**Goal:** It feels like a real shooter. Bots to fight. Score. Sounds.

- [ ] 3 weapons: blaster (rifle, hitscan), pistol, rocket launcher (projectile)
- [ ] Weapon switching (1/2/3 + scroll)
- [ ] Health/damage/death/respawn system
- [ ] Bot enemies (patrol → see → engage → die)
- [ ] Score tracker (kills/deaths)
- [ ] Particle effects (muzzle flash, impact, explosions)
- [ ] Sound effects (gunshots, hits, footsteps, ambience)

### Phase 3 — The Real Room (Assets)
**Goal:** Replace primitives with Kenney models. Lock in visual identity.

- [ ] Replace furniture primitives with Kenney Furniture Kit models
- [ ] Replace player capsule with Kenney Toy Pack character + animations
- [ ] Replace blaster primitive with Kenney Blaster Kit model
- [ ] Window light shaft + ceiling bulb point light (proper shadows, atmosphere)
- [ ] Floor/wall textures (carpet, wallpaper)
- [ ] Scattered cover props (LEGO bricks, blocks, marbles, books)

### Phase 4 — Vehicles
**Goal:** Drivable toy vehicles. Each is its own controller. Add them one at a time.

- [ ] 4a: Toy car (Godot `VehicleBody3D`) — accelerate, brake, steer, third-person camera
- [ ] 4b: Toy tank — drive + independent turret rotation + cannon shell projectile
- [ ] 4c: Toy plane — pitch/roll/yaw + machine gun
- [ ] 4d: Toy bus (same physics as car, bigger collision, can carry passengers)
- [ ] Enter/exit interaction (E key)
- [ ] Vehicle health and destruction
- [ ] Vehicle vs. player damage rules

### Phase 5 — Multiplayer (the hard part)
**Goal:** 4-8 players online in a free-for-all match.

**Architecture:** Server-authoritative. One player or a headless process is the authority. Clients send inputs, server validates and broadcasts state. Client-side prediction for movement feel.

- [ ] Networked player movement (`MultiplayerSynchronizer` for transform)
- [ ] Networked spawning (`MultiplayerSpawner`)
- [ ] Server-authoritative hit detection (anti-cheat hygiene)
- [ ] Client-side movement prediction + reconciliation
- [ ] Lobby system (host/join by IP first; matchmaking later)
- [ ] Score sync, kill feed
- [ ] Disconnect/reconnect handling
- [ ] Vehicle ownership/handoff over network

**Hosting options (decide later):**
- Steam P2P (free, requires shipping to Steam)
- Self-hosted VPS regions (~$5-10/month per region)
- Player-hosted dedicated servers (free, NAT punch-through hassles)

### Phase 6 — Polish & Ship
**Goal:** It feels like a real game you can install.

- [ ] Main menu (Play, Settings, Quit, Server Browser)
- [ ] Settings (mouse sens, volume, graphics quality, keybinds)
- [ ] Pause menu
- [ ] Match flow: countdown → match → end screen with scoreboard
- [ ] Music (toy box ambient + battle themes)
- [ ] Custom game icon
- [ ] Godot export to Windows .exe
- [ ] Inno Setup installer (.exe installer with Start menu shortcuts)
- [ ] (Optional) Steam release

## Asset Strategy

- **Primary source:** [Kenney.nl/assets](https://kenney.nl/assets) — CC0, no attribution required, matches our style exactly
- **Animations:** [Mixamo](https://mixamo.com) for humanoid character animations (free, requires Adobe account)
- **Audio:** [freesound.org](https://freesound.org) (mind the licenses), [Kenney Audio Pack](https://kenney.nl/assets?q=audio)
- **My role with assets:** I cannot generate or download binary assets. You drop `.glb` files in `assets/models/`, I wire them into scenes and write the gameplay code.
- **Placeholder discipline:** primitives are fine for prototyping. Don't pause development to hunt assets — finish the mechanic first, swap art later.

## Explicitly Out of Scope (for v1)

To keep this shippable, the following are **not** in v1:
- Team-based modes (FFA only)
- Character customization / skins
- Progression / unlockables / battle pass
- Voice chat
- Mobile or console ports
- Multiple maps (one room only; new maps in post-launch patches)
- In-app purchases
- Mod support

## Top Risks

| Risk | Severity | Mitigation |
|---|---|---|
| Multiplayer netcode takes 3x longer than estimated | High | Build full single-player bot mode first — game is playable even if netcode slips |
| Vehicle physics "feel" hard to tune | Medium | Start with Godot's `VehicleBody3D` defaults; copy proven values from open-source racing games |
| Scope creep ("just one more weapon") | High | Lock content per phase. New ideas go into a backlog, not the current phase |
| Performance with many entities | Medium | Profile early in Phase 2; lean on Jolt; cap players at 8 for v1 |
| Art bottleneck | Low | Kenney's library is huge; we adapt our design to what exists |
| Hosting costs at scale | Medium | Start P2P / player-hosted; only move to paid servers if there's player demand |

## How We Work

- I write the code (GDScript + .tscn scene files in text)
- You play-test in Godot and tell me what feels wrong
- For asset packs (Kenney etc.), you download and drop in `assets/`, I integrate
- Screenshots welcome when something looks off — I can read them
- We update this PLAN.md as the project evolves
