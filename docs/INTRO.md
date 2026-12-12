# Toybox Takeover — Team intro (pre-match cinematic)

Before every **team** match (Team Battle, Capture the Flag, King of the Toybox, Toy Takeover) the game shows
the two teams, Counter-Strike style: five Green toys on a stage strike a pose while the camera moves around
them, then five Orange toys, then a **VS** card, then the usual "*mode* — FIGHT!". About 9.6 s, skippable.
Not in story mode, not in free-for-all (no teams; KOTH's free-for-all variant included).

## Files

| File | What |
|---|---|
| `src/intro/team_intro.gd` (`TeamIntro`) | The director: stage, camera moves, lineups, UI (letterbox, team title, VS card), skip, timing |
| `src/intro/intro_cast.gd` (`IntroCast`) | One toy of a lineup + **the per-kind table** (`KINDS`): pivots, accessory, pose beats, slot width |
| `src/core/match.gd` | The hold (`intro_hold`), held-back views, online sync (`net_state` "intro"), lazy load of the intro |
| `src/ui/hud.gd` | "Get ready!" while the hold lasts (online player who skipped) |
| `src/core/game.gd` | `default_config().intro = true` |
| `src/dev/intro_scenarios.gd` | Dev scenarios (`intro`, `intro_kinds`, `intro_mem`, `intro_net`) |
| `tools/i18n/fr_intro.py` | French strings (imported by `make_csv.py`) |

## How it works

**Timeline** (`TeamIntro`): `SHOT_LEN` 3.9 s Green lineup, 3.9 s Orange lineup, `VS_LEN` 1.8 s VS card =
`LENGTH` 9.6 s. Each shot: fade from black / white cut, letterbox bars, the team name slides in with the
toys' names. The lineup stands like a team photo (back row half behind the front, `SLOT_Z`, `PACK`); the
camera starts just above the heads looking slightly down, with the lineup's width filling the frame, orbits
from 0.5 rad to one side to the other and pushes in to the hero from the knees up (FOV 40 -> 34, a little
hand-held drift). The VS card shows each team's hero behind its name: the centre of the last frame of that
team's shot (its hero close-up), read back once from the stage viewport (`_capture_hero`, a half-screen
texture freed with the intro; a team skipped before its shot keeps the plain team colour). The toys start their beats one
after the other, left to right (0.17 s apart).

**Stage**: its own `World3D` in a `SubViewport` (rendered at physical pixels like a `PlayerView`): a dark,
team-tinted background with fog, a round platform in the team colour, a few giant blocks in the dark, key
(shadowed per Settings) + team-coloured rim + spot. Nothing touches the match world, its physics, groups or
network. Settings' tier tuning of environments is skipped for it (no SDFGI / volumetric fog on the stage).

**Toys**: real toy pawns (`ToyRegistry.create`), so the shared baked rig, faces and the toy's own pose code are
reused. Each one: out of the `pawns` / `toys` groups, physics off, no collisions (one kinematic step puts it on
the stage floor so the legs pose as standing), engine sound freed, woken up by a stand-in `Participant` in the
team colour (tteam parts, glowing eyes, awake face), possession ring hidden. `IntroCast.tick()` calls the toy's
`_pose()` every frame, layers a head look-around + turn to the camera on the head pivot (restored right after
the bone sync, so the pose code never integrates it), then `_squash()` and `rig.sync()`.

**Sample** (`IntroCast.pick_kinds`): characters (the kinds with a head: teddy, doll, robot, dino, knight,
monkey, ninja, pirate) placed on the current map (`Match.info.toys`), shuffled, 5 per team; Orange takes the
kinds Green did not use first. **At most one vehicle** (tank / racer / plane) per lineup, and only when the map
has fewer than 5 character kinds; it stands in a back corner. Fewer than 3 character kinds on the map -> topped
up with other characters; never all the same. Slot 0 (front centre, the close-up, the VS picture) is always a
character. Dev: config `intro_kinds = [[5 kinds], [5 kinds]]` forces them.

**Team look**: the team colour in use (`Teams.color_of`, i.e. the colour-blind palette when it is on) on the
toy's own team parts **plus an accessory per kind**: scarf + knot (teddy), headband + bow (doll), head stripe
(robot), neck collar (dino), neck scarf (knight), fez (monkey), headband over its own (ninja), sash (pirate),
pennant on an antenna (tank, plane, racer). Accessories hang on a `BoneAttachment3D` of the pivot's bone, so
they follow squash, hops and every pose.

**Skip**: any key, mouse button or pad button (after 0.5 s): first press -> the VS card (0.9 s left), second
press -> the fight.

**The hold** (`Match`): while `intro_hold > 0` the authority freezes the match: `pawns_root` and
`controllers_root` are `PROCESS_MODE_DISABLED` (no pawn simulation, no bots, no human input), the match clock
(`time_left`, `elapsed`) and `mode.tick` do not run, respawns wait. Nobody loses time: the clock starts at
the full time limit when the hold ends; "FIGHT!" (`elapsed < 2.5`) and `vo_fight` come then.
* Offline: the hold lasts exactly as long as the cinematic (skip = earlier start).
* Online: the server holds a fixed `TeamIntro.LENGTH` (wall of physics time) and replicates it in `net_state`
  ("intro"). A client that arrives with more than 2.5 s left plays the cinematic from the matching offset;
  when the server's hold ends, a client still in its cinematic ends it at once. A player who skips (host or
  client) sees the frozen match with "Get ready!" until the hold ends. The cinematic itself is never
  replicated (local, cosmetic); sounds are local players, never `Sfx` replication.
* Local split-screen: `add_view()` is held while the intro plays, so it runs once full-screen; the views are
  created under the opaque VS card (warm when it fades) and the panes split.
* Dedicated server: holds too (clients that join see the rest); `--intro=0` turns it off.
* Dev scenarios start without it (`dev.start_match` sets `intro = false` unless the scenario sets it or
  `--intro=1` is given), so every existing test is unchanged.

## Tuning

**Per kind** (`IntroCast.KINDS`): everything a new model needs is there, in pivot space (the units of the toy's
`_build()`), looked up by property name on the pawn; a missing pivot or property is skipped, never an error.
* `"head"`: the pivot that glances and turns to the camera (`null` for vehicles).
* `"width"`: slot width on the stage; `"turn"`: extra yaw (the plane shows its profile).
* `"acc"`: accessory shapes, each `[type, pivot, ...]`: `ring` (torus: pos, rot, radius, tube, scale),
  `ball`, `box`, `tail` (hanging capsule), `fez`, `pennant` (pole + waving flag). Look at the result with
  `shot.ps1 -Scenario intro_kinds` (front and back close-up of every kind, clock frozen mid-pose).
* `"beats"`: `[t, op, args]` after the toy's cue: `pitch` (raise the weapon), `yaw`, `fire dur`, `in field v`
  (any `InputState` field: the plane's `sprint` revs the prop, the racer's `sprint` + `move` lights the nitro),
  `act id` / `mv id` (FighterToy moves: knight chop 3 / swing 1, dino roar 2, monkey clap 1, ninja flip mv 3 and
  throw 1, pirate shot mv 1 and slash 1), `set prop v` (teddy `_shots_new` = bazooka recoil, `_punch_new` =
  punch, doll `_cast` = blaster recoil, tank `_turret_yaw`), `call method` (tank `_cannon_kick`), `kick prop v`
  (a spring, racer `_body`), `hop v`, `cheer` (`end_pose(true)`: hops + happy face), `sfx name db`.

**Shots** (`TeamIntro`): `SHOT_LEN`, `VS_LEN`, `VS_SKIPPED`, `SLOT_ORDER` / `SLOT_Z` / `GAP` (formation),
`_camera()` (orbit angles, radii, heights, FOV), `_build_stage()` (lights, colours), cues in `_build_lineup()`.

**Toy builder hooks**: none. No toy file (`src/pawns/toys/*.gd`, `trooper.gd`, `rig_skin.gd`, `biped.gd`,
`face.gd`) was edited. The intro relies on these existing names (all in the table or in `IntroCast`):
pivots `_head`, `_neck` (dino), `_torso` (pirate), `_turret` (tank), `_body` (plane), `_body_node` (racer);
`Toy._ring`, `Toy._engine`; FighterToy `act`/`act_t`/`act_seq`, `mv`/`mv_t`/`mv_seq`, `ft_awake_t`,
`_act_len()`, `_mv_len()`; the beat properties listed above; `Pawn._pose()`, `_squash()`, `rig`,
`anim_lod`, `input`, `end_pose()`, `squash_kick()`, `set_participant()`. If the chars lane renames one, the
matching accessory or beat silently drops out: update the table (`intro_kinds` shows it).

**Shared code touched** (small hooks): `match.gd` (hold, held views, net_state "intro", lazy load),
`hud.gd` ("Get ready!"), `game.gd` (default), `dev.gd` (`--intro`), `net.gd` (`--intro=0`,
`--intro_hold=N` for tests), `tools/nettest.ps1` (`-ServerExtra`), `scenarios.gd` (delegates).

## Text and audio

Strings: "Press any button to skip", "VS" (new, `fr_intro.py`), team / toy / mode names and "Get ready!"
(existing keys). Labels call `tr()` themselves (`auto_translate` off).
Audio, all existing files: `whoosh` at each cut, `possess` on the Orange reveal, `slam` + `vo_ready` on the VS
card, `vo_fight` when the hold ends, the music director's usual `start` sting under the first shot, and one
sound per kind for the two front toys (pillow launch, sparkle, laser, roar, sword swing, cymbal, ninja dash,
star throw, flintlock, cannon...). They are played by `TeamIntro.play_sound()` (own `AudioStreamPlayer`s, SFX
or Voice bus): the streams are freed with the intro instead of staying in the `Sfx` cache.

## Costs (measured)

| | Low (Mobile, `-Low`) | High |
|---|---|---|
| Draw calls during a lineup | 40-46 (match: ~440-550) | 175-200 (match: ~1800) |
| VRAM during a lineup | ~240 MB (match: ~245-251) | ~395 MB (match: ~750) |
| Static memory during the lineups | 166 MB (match after: 175, same run) | 177-180 MB (match: 188-190) |
| Left behind after the intro (`intro_mem`) | +0.4 MB static (toy construction), 0 from stage / fonts / sounds | |

The views do not exist during the lineups (the match world is not rendered), so the cinematic is far cheaper
than gameplay; the peak is the match itself. `budget -Low` (gated, 40 s, before = main 220596d):

| run | ws / static / VRAM / draws | result |
|---|---|---|
| main 220596d | 939.6 / 169.1 / 244.7 / 574 | PASS |
| intro branch, intro off (`budget -Low`) | 918.7 / 169.3 / 243.6 / 597 | PASS |
| intro branch, intro on (`budget -Low -Extra "--intro=1"`) | 944.1 / 169.4 / 243.2 / 553 | PASS |

Memory rules learned here (worth keeping for any new UI):
* **Every new (font size, outline) pair keeps a glyph cache for the whole session** (~0.7 MB each on Low; the
  first version used 13 new pairs = +9 MB static, failing `budget -Low`). The intro reuses the HUD's pairs
  (46/10, 22/5, 17/4, 30/6) scaled up; only the VS word has its own size (120), and `_drop_font_sizes()`
  removes that cache when the intro ends.
* `MeshGen` / `Mats` / `Sfx` caches live for the session: one-off content builds its own meshes
  (`TorusMesh.new()`...), materials (`Mats._toy_mat`) and players instead.
* The intro scripts are loaded only by a team match that wants them (`Match.INTRO_SCRIPT`).

## Dev scenarios

* `shot.ps1 -Scenario intro [-Low] [-Extra "--mode=ctf,--players=2"]`: stills of every shot, VS card and the
  fight start; checks no views / no clock during the lineups, full time limit at the start, intro freed, bots
  moving; then a second match skipped with a pad button (-> VS) and Space (-> fight). Ends `INTRO CHECK OK`.
* `shot.ps1 -Scenario intro_kinds`: front + back close-up of every kind with its accessory (frozen mid-pose),
  and a wide still of a forced worst case (tank + plane in one lineup) for the framing.
* Video: `shot.ps1 -Scenario intro -OutName intro_video -Engine "--write-movie <abs>.avi --fixed-fps 30"
  -Extra "--video=1,--mode=ctf"` (Movie Maker writes the mixed audio too), then ffmpeg to H.264/AAC MP4.
* `shot.ps1 -Scenario intro_mem -Low`: static memory and caches before / during / after an intro.
* `tools/nettest.ps1 -Scenario intro_net -Mode ctf -ServerExtra "--intro_hold=24"`: a client joins a dedicated
  server during its hold, plays the rest of the cinematic in step, starts with the server.

## Reusing the accessory in normal play (not enabled)

`IntroCast._build_accessory()` works on any toy pawn (it only needs the rig): a `BoneAttachment3D` and 1-3
meshes per toy, i.e. +1-3 draws per possessed toy (accessory materials are per toy). It could be shown when a
team possesses a toy (Toy `_update_awake`) and hidden when it sleeps. Not done: it would touch the toy files
the chars lane is reworking, and it needs a draw-call check on Low (22 toys on a map).

## Known gaps

* The music is the director's normal match start (start sting, then the calm bed): no dedicated intro track.
* Lineups are on an abstract stage, not in the map itself (robust framing on every map; the map is not seen).
* The VS pictures are frozen frames (no motion on the card).
* Offsets of a few accessories were set from code and two screenshot passes; the doll's headband, the knight's
  scarf and the plane's pennant deserve a look in motion (`intro_kinds`).
* A host who skips online waits on the frozen match ("Get ready!"); clients joining with < 2.5 s of hold left
  skip the cinematic.
