# Lighting & ambience

How Toybox Takeover lights and sounds a room, and how a new room plugs in. Everything is built at
runtime from map data (no editor baking): `Lighting.build(room, size, parent)` in `src/map/lighting.gd`
(`MapBuilder._lighting` is a thin wrapper kept for the room editor and scenarios) and
`Ambience.build(map, size, parent)` in `src/core/ambience.gd` (matches only).

## What the research says (stylized real-time interiors)

- **Toy photography and "toy commercial" lighting** use a single strong key (window or sun), a soft fill
  from the opposite side and a rim/back light so small subjects separate from the floor; small practical
  lights inside the set (a lamp, a glowing window) sell the scale. Astro Bot's art team talks about giving
  the diorama "true tangibility"; the lighting reads like a real miniature set under real light.
- **Pixar-style key / fill / rim with colour scripting**: warm key against cool shadows (complementary
  temperature contrast), and a colour script that changes the palette per moment, here per time of day.
- **Godot 4 runtime GI options**: SDFGI (dynamic, Forward+ only, ~320 MB VRAM per viewport, already on High),
  VoxelGI and LightmapGI need baking (not in this code-only pipeline). The cheap classic substitute is a
  *bounce light*: an unshadowed light on the sunlit patch that lights the ceiling and the undersides.
- **God rays**: Godot's volumetric fog is Forward+ only. Fog *volumes* (global density 0) keep the haze
  where you want it; shadowed lights cut shafts into it. On Mobile / Switch the usual trick is additive
  "light cards" with soft edges, plus dust motes.
- **Grading**: AgX (Godot 4.4+, with contrast/white controls since 4.6) keeps saturated highlights from
  clipping; a 3D LUT in `Environment.adjustment_color_correction` grades after tonemapping on every renderer.

Sources: [Godot volumetric fog & fog volumes](https://docs.godotengine.org/en/stable/tutorials/3d/volumetric_fog.html),
[Fog volumes arrive in Godot 4](https://godotengine.org/article/fog-volumes-arrive-in-godot-4),
[Godot 4.6 release (AgX contrast/white, SSR rewrite)](https://godotengine.org/releases/4.6/),
[Environment class (colour correction LUT)](https://docs.godotengine.org/en/4.6/classes/class_environment.html),
[Calinou's 3D LUT demo](https://github.com/calinou/godot-3d-lut-demo),
[Lighting options for toy photography](https://toyphotographers.com/2025/02/05/lighting-options-for-toy-photography/),
[Three-point lighting](https://en.wikipedia.org/wiki/Three-point_lighting),
[Astro Bot Rescue Mission: inside the art (PlayStation Blog)](https://blog.playstation.com/2019/01/24/astro-bot-rescue-mission-inside-the-art-and-animation-of-japan-studios-ps-vr-hit/),
[Colour scripting (Blender Studio)](https://studio.blender.org/blog/color-scripting/).

## The rig (every room, every tier)

| Part | Node | What it does |
|---|---|---|
| Key | `Sun` DirectionalLight3D, shadowed | sun or moon through the north window; angle, colour, energy from the time of day |
| Fill | `WindowFill` SpotLight3D, no shadow | cool sky light from the window, falling off across the room (gives depth and modelling) |
| Bounce | `SunBounce` OmniLight3D, no shadow | warm light on the sunlit patch (computed from window + sun), lights the room back up; reduced when SDFGI is on |
| Lamps | `CeilingLamp`, `NightLight`, `Practical_*` | ceiling lamp (evening / living room), plug-in night-light (bedroom), practicals for TV / fireplace / fridge / lamp props |
| Desk lamp | in `PropCatalog._lamp` | energy x `Lighting.lamp_gain()` (dim by day, key light at night), bulb spill light, shade tilted at the desk |
| God rays | `SunShafts` | Mood key `rays`. Morning/afternoon: additive shaft cards (`light_shaft.gdshader`) on every tier, with no volumetric fog in the air (crisp beams, one per window pane, clear room). Golden hour/night on High: a FogVolume aligned with the beam (upper 60 %); on Low/Medium the cards |
| Dust | `DustMotes` GPUParticles3D | in the beam, every tier (50 / 80 / 110 motes), shares the effect billboard material |
| Grade | WorldEnvironment | AgX exposure + contrast, glow levels 2-5 (window and lamps bloom), 32^3 LUT: split toning, saturation, S-curve, player gamma baked in |
| Vignette | `MoodVignette` ColorRect per player view | subtle, strength per theme (canvas shader, no 3D variant) |
| Sky | `sky_backdrop.gdshader` | sun/moon disc placed along the light direction, horizon glow, stars, lit clouds (parameters only) |

## Moods = time of day x room theme

`Lighting.TIME[time_of_day]` sets the key, sky, ambient, fill, bounce, lamps and grade;
`Lighting.THEMES[theme]` adjusts it (lerp colours, scale energies) and adds the reverb and vignette.
A room can override any mood key with `room.mood = {key: value}`.

| Time (`time_of_day`) | Look |
|---|---|
| `morning` | crisp, near-white sun from the right, cool shadows, busy birds |
| `afternoon` (default) | warm sun patch, cool saturated shade, defined beams through each pane, clear air, calm birds + distant traffic |
| `golden` | low orange sun from the left reaching the far wall, purple shadows, ceiling lamp on |
| `night` | blue moonlight shaft, desk lamp pool, night-light, glowing ceiling stars, crickets |

| Theme | Adjustment |
|---|---|
| `bedroom` | reference |
| `kitchen` | brighter, slightly cool, whiter sun and highlights, fridge hum + tap drips + clock, tiled reverb |
| `bathroom` | brightest, white and neutral, low saturation, drips + pipes + fan, echoey reverb |
| `living_room` | cosy: warmer lower sun, warm highlights, ceiling lamp, TV glow, fire flicker, big clock, stronger vignette |

The match config key `time_of_day` (Custom Match / Local / Host: "Time of day" row) travels to online
clients with the rest of the config.

## How a room plugs in (rooms agent / room editor)

Read from the room dictionary; everything has a default:

- `room.theme`: `bedroom` | `kitchen` | `bathroom` | `living_room` (mood, practical defaults, ambience set, reverb).
- `room.window = {x, w, sill, top}`: the beam, shafts, fill light, bounce patch, sky disc and the bird emitter follow it.
  Optional `mullion_x` / `mullion_y` (0..1 across the opening, -1 = none) for the shaft-card bars.
- `room.size`: ranges, probe, fog length and reverb zone scale with it.
- Practical lights come from prop types by name (`fireplace`/`hearth`, `tv`/`television`, `fridge`/`refrigerator`,
  `floor_lamp`/`table_lamp`, `night_light`) placed with the prop's bounds, or explicitly:
  `room.lights = [{type: "tv"|"fire"|"fridge"|"lamp"|"night", pos: [x,y,z], rot: deg, color?, energy?, range?}]`.
- Ambience emitters snap to props by name (`fridge`, `sink`, `tap`/`faucet`, `bath`/`tub`/`shower`, `tv`, `fireplace`,
  `clock`, `toilet`) or `room.sounds = [{type, pos}]` (types = `Ambience.KINDS`); else sensible defaults.
- Optional: `room.ceiling_lamp`, `room.night_light`, `room.clock` positions; `room.time_of_day` forces a time.

The `light` scenario proves it with stand-ins: the bedroom map with the theme overridden, a bigger size and
a moved window (`LIGHT_STANDINS` in `src/dev/scenarios.gd`).

## Ambience

- Sounds are synthesized by `tools/sfx/make_ambience.py` (numpy + ffmpeg; original, no samples) into
  `assets/audio/ambience/`: room tone, garden birds (busy / calm), crickets, distant traffic, small and big
  clocks, fridge hum, wordless TV murmur, fireplace, bathroom fan; one-shots: drips, pipe gurgles.
  Loops are seamless (noise shaped over the whole loop in the frequency domain, events wrap around).
- `Ambience` node: one non-positional bed + AudioStreamPlayer3D emitters; one-shots re-arm a Timer
  (persistent players, nothing spawned). Bus `Ambience` (Settings `ambience_volume`, slider "Ambience" in Audio).
- Per-room reverb: an Area3D on physics layer 20 (`Ambience.ZONE_LAYER`) sends 3D sounds inside the room
  (ambience and SFX, `Sfx.play_at` sets `area_mask`) to the `RoomVerb` bus (AudioEffectReverb: size,
  damping and send per theme).

## Cost (measured 2026-12-08, 1280x720, RTX 3060, machine shared with other test games)

`budget` = 40 s bots match. "Before" = main 9acee07, same machine and session. Working set (ws) is noisy
(+-50-80 MB run to run); VRAM, static memory and shader counts are exact.

| Profile | Metric | Before | After |
|---|---|---|---|
| High | peak ws / static / VRAM | 1468 / 167 / 765 MB | 1414-1454 / 168-169 / 753-764 MB (5 runs) |
| | draws (peak) | 2205 | 1956-2235 |
| | distinct shader variants | 18 | 17-19 (no new lit variant; FogVolume and lights add none) |
| | after the afternoon fix (merged with anim2) | | ws 1434, VRAM 744, draws 2296, shaders 17, PASS (the shaft-card shader is now loaded on High in day moods, ~35-45 MB) |
| | `budget` | PASS | PASS (final run); `pipelines_late` swings 0-28 between runs in both, see below |
| Low / Switch | peak ws / static / VRAM | 880 / 145 / 246 MB | 938-965 / 145-147 / 248-250 MB (3 runs) |
| | shader variants | 16 | 17-18 (+1 unshaded shaft-card shader, ~10-15 MB) |
| | pipelines compiled | 194 | 204 |
| | `budget` | PASS | PASS (after the afternoon fix: ws 964, VRAM 251, shaders 17) |
| High, static views (`lightfps`) | mean frame time | 8.32 / 8.25 ms (new parts off) | 8.00 / 9.38 ms (on): ~+0.4 ms, ~5 % |
| High, `bots --dur=60` | fps (census mean, noisy) | ~70 | ~80 |
| Disk | ambience audio | - | 1.3 MB Ogg (18 files) |

- A room-wide **SpotLight3D** on the Mobile renderer compiled a second set of pipelines for every object it
  touched (+58 pipelines, ws 1088 MB, budget FAIL); the window fill is therefore an OmniLight3D.
- The desk-lamp spot casts shadows only at golden hour and night: aimed at the desk its shadow pass costs
  ~150 draws on High.
- `pipelines_late` (compilations in the last 15 s of `budget`) depends on when the first explosion / impact /
  wreck of the match happens (~20 pipelines, `churn` round 2 is all +0 on this branch); it read 18 on main,
  0, 12, 20, 28 and 28 on this branch. Exit leaks: +13 ObjectDB / +2 resources at quit = the two new scripts in
  the known script reference cycle (exit-only, no growth; bots census flat).
- Cost knobs: `--light_off=shafts+dust+fill+bounce+lamps+grade+fog+vignette+ambience` builds a room without
  those parts (dev only).

## Tuning notes (what we learned)

- Godot light attenuation at this scale (1 unit ~ 1 cm, rooms 100-220 units): with `omni/spot_attenuation` 1
  a lamp 25 units away delivers ~4 % of its energy, and the range window `(1-(d/r)^4)^2` kills light well
  before `range`. Practical lights use attenuation 0.3-0.5 and ranges ~2x the distance they must reach.
- Volumetric fog: a global density darkens the whole room (unlit fog absorbs); a beam-aligned FogVolume
  with density ~0.010 gives shafts without haze elsewhere. Looking along the beam accumulates ~2x the haze
  of a side view, hence the volume stops at ~60 % of the beam (the floor where toys fight stays clear).
- Shaft cards: eight additive planes; flat core with soft edges across each plane, dark mullion gaps (one beam
  per pane), fade-in over the first 30 % (all planes meet at the window opening), strong fade for planes seen
  edge-on (else they read as bright stripes). Clamp before `pow`: an interpolated UV a hair below 0 gave NaNs,
  which showed as white stripes with dotted black lines (and bloomed) on Forward+.
- Afternoon review (lead): a fog volume plus wide window bloom made the window half of the room milky. Day moods
  now use cards + clear air + tight glow (threshold 1.3, short glow radius), lower exposure and more saturation:
  saturation and contrast are at or above the old look in most gfx views.
- The bedroom desk lamp faced the wall (rot 200) with its shade 39 deg below the horizon: it now faces the
  desk and the shade points 70 deg down, so its pool lands on the desk.

## Grounding (contact shadows) — every tier

User report: objects on the floor looked like they floated. Diagnosis (`grounding` scenario, `--gaps`):

- **Real gaps were negligible.** A ray under ~16 bottom points of every prop and pawn (minimum gap) found
  nothing floating in the bedroom beyond mesh-vs-collider slop: ball facets 0.26 above the sphere collider,
  toy chest bevel 0.19. Larger readings were overhangs (rounded-box corners of stacked books / castle blocks)
  or wall-hung things. Waking every prop at match start to "settle" them changed nothing and was dropped.
  New rooms (rooms lane data): fruit bowl 0.92, shampoo 0.98, fruit 0.20 above their support.
- **The cause is perceptual: no contact darkening.** SSAO (High/Medium) had radius 2.2 and light affect 0.15,
  so in sunlight a block's base got almost nothing; Low (Mobile) has no SSAO and decals were off. Sun shadow
  bias 0.05 / normal bias 1.2 with a 320 shadow range also detached small contact shadows.

What grounds things now:

| Part | Where | What |
|---|---|---|
| `ContactShadows` (`src/map/contact_shadows.gd`) | every tier, any room (MapBuilder.build) | one projector per receiving surface: the floor plus furniture tops that props or toys rest on (found by raycast: desk, shelves, bed, counters, tub rim, sofa, table, TV stand...; up to 6), and on Mobile also rugs/mats. Each has a small occlusion map (0.34 units per texel, LA8): static colliders (walls, furniture feet) rasterised once with a tight and a wide blur; physics props (per collision shape: a chair is 4 leg spots, not a square) and pawns stamped every 2 physics frames with pre-blurred brushes over their oriented footprint, fading with height (a jumping toy's spot shrinks and fades). Nothing leaves a ghost when props move. |
| Forward+ (High/Medium) | Decal per surface | albedo darkening, fades up the first ~1.5 units of whatever stands on it (contact line on the object too). The decal atlas copies textures on assignment only, so the texture is re-assigned after each update. |
| Mobile (Low/Switch) | `contact_overlay.gdshader` film per surface | a multiply plane 0.025 above the surface. Decals made Mobile compile a decal variant of every object they touched (+33 pipelines, ~+100 MB). |
| Sun | `Lighting.build` | bias 0.03, normal bias 0.7, shadow range fitted to the room (1.5 x size, 180-340) for denser splits |
| SSAO | `Lighting.build`, `Settings._apply_env` | radius 1.5, intensity 2.4, power 1.6, detail 1.4, horizon 0.1, light affect 0.3 |

Cost (bedroom, measured): setup 45-130 ms once at map build; update 1.4-1.6 ms every 3rd physics frame (20 Hz,
~0.5 ms per frame on the test PC; was 7.2 ms before resting props were baked into a settled layer) with ~85 live
stamps (pawns + moving props); High: +28 MB VRAM (decal atlas), no new shader variant, budget PASS (ws 1419,
VRAM 777, draws 1998); Low: +1 small shader (the film), working set within run-to-run noise of the "off" runs
(off 884 / 936 MB, on 928 / 939 / 939 MB), budget PASS; static frame time on/off within noise.
`bots --dur=60`: no SCRIPT ERROR, flat census; `split --players=4` OK.

Settings keeps decals with meta `tt_keep` visible when the player turns decals off (they are part of the
lighting, not decoration). `--light_off=contact` builds the old look (no contact shadows, old bias and SSAO)
for comparisons. Proof: `shot.ps1 -Scenario grounding [-Low] [-Extra "--quality=1,--tod=...,--map=kitchen"]`
(bedroom: fixed cameras; other rooms: automatic toy-height views of floor and raised items), `--contactdump`
saves the occlusion maps.

## Graphics pass (gfx lane, 2026-12-10): leaks, Low parity, readable hall

Method: every room shot on High and Low (`gfx`, `rooms` at afternoon / golden / night, `toys`, `apartment`,
`house_hall`), then fixes in order of what the pictures showed. Tuning knob for such runs:
`--mood=key:value+key_x:multiplier` overrides any numeric mood key (`exposure`, `probe`, `fill_e_x:1.3`,
`sh_pancake`, `sh_blur`...), `--light_off=probe` builds a room without its reflection probe.

| Problem (seen in the shots) | Cause | Fix |
|---|---|---|
| **High / Medium: the floor around a toy-level camera was sunlit where it should be in shade**, and it changed with the view (kitchen and living room floors, under the bedroom toy chest) | the near shadow split lost the far wall / ceiling casters: the default 20-unit shadow pancake is far smaller than a room (found with `--mood=sh_pancake:200`, `sh_blur:0` also hid it) | `Lighting.make_sun`: `directional_shadow_pancake_size = 300` on Forward+ (Mobile did not leak). Floor views are now properly shaded: kitchen floor luma 0.47 -> 0.36, saturation 0.59 -> 0.66 |
| **Low: glossy floors read as a grey-green mirror from toy height** (kitchen checker, parquet, table tops), toys had a grey outline | Godot 4.7.2 Mobile: a probe's reflection is multiplied by 2 (`REFLECTION_MULTIPLIER`) and its ambient is not, and the reflection is blurred to the room's average colour; clearcoat + Fresnel make a floor ~60 % mirror at grazing angles | probe intensity x0.5 on Mobile (`probe_mobile`); the LOW shader variants are compiled with `MOBILE` on that renderer and damp clearcoat / specular of non-metals towards grazing angles (`surface.gdshader`, `toy_plastic.gdshader`; metals keep their reflections, sun glints stay). No new shader variant. Kitchen floor saturation 0.47 -> 0.56 (High 0.66), living room 0.53 -> 0.57 |
| **Low: the teddy rendered flat pale yellow** | `Mats.plush` roughness 1.0 without the detail maps: the engine's rim term `pow(1 - NdotV, (1 - roughness) * 16)` becomes 1 everywhere | roughness 0.7 on Low (what High gets from the detail roughness map) |
| **Bedroom, day: the window half read milky** (shaft cards over the play mat, white panelling near clipping; High luma 0.55-0.68) | wide additive cards + sky fill on near-white surfaces | bedroom `morning` / `afternoon`: exposure x0.93, fill x0.8, shafts x0.5; panelling `#e6dcc8` (was 0.97 0.95 0.90). gfx overview luma 0.55 -> 0.51, near-white pixels 3.3 % -> 1.2 % |
| **Low / Medium, golden hour and night: beams veiled half the room** | those moods are tuned for the High fog volume (`shaft` 1.25); as cards they are too strong | cards x0.6 when they stand in for the fog volume |
| **High: the hallway was near black** (60-70 % of the picture under 5 % luma; Medium and Low fine) | SDFGI replaces the ambient light and the probe ambient; a window-less box with two small lamps gets almost none | `GIFill`: one unshadowed omni (energy 1.2 x ambient) under the first ceiling lamp when SDFGI is on and the room has no window; the wall switch hides it with the lamps. `house_hall` luma 0.10-0.14 -> 0.14-0.23 (Medium 0.19-0.29) |
| **Low: stair-stepped edges** (0.75 render scale, FXAA only) | | Low preset: MSAA 2x + FXAA (MSAA alone left dotted bright edges) |

Not changed: the story's lighting states (curtains, switches, cold mood) go through the same mood keys and
`HouseLight`; `house_c4dark`, `house_cold` and `story_smoke --talkshots` were re-shot after the pass.
Cost: see docs/PERFORMANCE.md ("Graphics pass").

## Graphics pass 2 (gfx lane, 2026-12-10): Low ambient occlusion, readable dark living room

### 1. Ambient-occlusion stand-in on Low (the Mobile renderer has no SSAO)

No new shader variant, no new texture, no new draw call, no new node: three terms inside shaders and data
that already exist. `--light_off=ao` builds the old look.

| Where | How | Strength |
|---|---|---|
| Walls (`wallpaper.gdshader`, `#ifdef LOW`) | analytic occlusion of the room box: the wall darkens towards the floor, the ceiling and the room's vertical corners. `RoomMats.wall_ao` gives the material the room box in world space (`ao_rect`, `ao_height`; the room's place in the apartment is read from the shell's parents, so it is right for the quarter-turned rooms too). Door and window jambs get no corner term | floor 36 % over 16 units, ceiling 26 % over 12, corners 30 % over 14 |
| Floors, rugs, furniture tops (`ContactShadows._bake`, quality 0) | a third, wide layer in the occlusion map the contact film already draws: every static collider whose bottom is within 36 units of the surface (was 7 for the contact layers: beds, tables, sofas and chairs on legs now shade what is under them), blurred over ~11 units. Drawn in a padded frame where wall segments are extended outwards, so the blur sees a solid wall behind the floor's edge; doorways stay open (no dark band on thresholds) | alpha 0.62 x film 0.8: ~25 % at a wall's base, up to ~40 % under low furniture |
| Furniture and props (`surface.gdshader`), toys (`toy_plastic.gdshader`), `#ifdef LOW` | sides darken towards the floor they stand on (world y 0, 6 units), faces that look down (table and shelf undersides, bed base, a toy's belly) sit in their own shade | 30 % / 32 % (toys 28 %; they already had the floor term) |

Baked once per room at build time (the occlusion-map layer) or a few ALU instructions per fragment (the
shader terms): no texture fetch added. High and Medium are untouched (SSAO).

### 2. Curtains shut on High: the room keeps an ambient (`HouseShutFill`)

Same bug as the pass-1 hallway: SDFGI replaces the ambient light and the probe's. With the curtains shut the
sun is cut and the probe hidden, so a windowed room kept only its lamps. Ch.4's living room measured (mean
luma / share of pixels under 5 %): golden hour + curtains shut 0.066 / 75 %, night + cold 0.083 / 45 %,
against 0.189 / 1 % and 0.109 / 18 % on Low, which keeps its ambient.

`HouseLight._shut_fill`: one unshadowed omni per room with shut curtains when SDFGI is on, in the room's
ambient colour (blue in the cold beat), energy = 2.2 x the room's ambient energy (mood key `shut_fill`), no
specular, eased in as the curtains close. It follows the light switch like the ambient does (x0.7 lamp off).
Low and Medium never create it.

| `house_c4dark`, High | before: mean / under 5 % | after | Low (reference) |
|---|---|---|---|
| golden + curtains shut (player view) | 0.066 / 75 % | 0.161 / 13 % | 0.189 / 1 % |
| night + cold (player view) | 0.083 / 45 % | 0.163 / 16 % | 0.109 / 18 % |
| night + cold (room camera, same camera) | 0.134 / 12 % | 0.182 / 11 % | 0.183 / 4 % |

The beat still reads as night: the piano and the corners stay dark, the lamp shade and the fire are the
bright points. Every room with shut curtains on High gets the fill (it is the same bug), nothing else changes.
Cost: see docs/PERFORMANCE.md ("Graphics pass 2").
