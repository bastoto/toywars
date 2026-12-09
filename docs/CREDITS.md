# Credits & licences

Everything not listed here (code, procedural models, shaders, the remaining synthesized toy sound effects) was made
for this project and is generated from the source in `src/` and `tools/`.

| Asset | Source | Licence |
|---|---|---|
| Floor, fabric, fleece, oak, plaster textures (`assets/textures/*`) | [Poly Haven](https://polyhaven.com) — laminate_floor_02, knitted_fleece, fabric_pattern_05, oak_veneer_01, painted_plaster_wall, denim_fabric | CC0 |
| Material library textures (`assets/textures/*`) | [Poly Haven](https://polyhaven.com) — brick_4, herringbone_parquet, leather_white, velour_velvet, fabric_pattern_07 (fetched by `tools/fetch_textures.py`) | CC0 |
| Detail maps (`assets/textures/detail/`): plastic micro normal + fingerprint/scratch roughness, plush fur | Generated procedurally for this project by `tools/art/make_detail.py` | Project-owned |
| Impact, footstep, interface sounds; announcer voice (`assets/audio/sfx/hit*`, `punch*`, `step*`, `flag_*`, `ui_*`, `vo_*` …) | [Kenney](https://kenney.nl) — Impact Sounds, Interface Sounds, Voiceover Pack: Fighter | CC0 |
| Music (`assets/audio/music/*`): 27 tracks (menu, lobby, credits, two calm/battle sets per room, night sets, final-minute cues, results loops) and 11 stingers; list in `docs/AUDIO.md` | Generated locally with ACE-Step 1.5 (MIT-licensed code) from original tag prompts (`tools/music/prompts.json`), no references to existing music; looped, matched and mastered by `tools/music/build.py` | Project-owned (check the ACE-Step model licence before commercial release; disclose AI-generated music where stores ask) |
| Fonts (`assets/fonts/`): Lilita One (UI, toy lettering), Fredoka | [Google Fonts](https://fonts.google.com), licence texts in `assets/fonts/OFL-*.txt` | SIL Open Font License 1.1 |
| Printed art (`assets/textures/art/`): play-mat, posters, crayon drawings, clock, ruler, duvet, stickers | Drawn procedurally for this project by `tools/art/make_art.py` (original designs) | Project-owned |
| House art (`assets/textures/art/house_atlas.png`, `house_plaid.png`, `house_rug.png`): cereal boxes, labels, drawings, paintings, photos, TV cartoon, board games, rug, plaid | Drawn procedurally for this project by `tools/art/make_house_art.py` (original designs, invented brands) | Project-owned |
| Printed art (`assets/textures/art/`): play-mat, posters, crayon drawings, clock, ruler, duvet, stickers, packaging & labels (cereal, cartons, shampoo, toothpaste, toy box, crayon box) | Drawn procedurally for this project by `tools/art/make_art.py` (original designs and made-up product names, no real brands) | Project-owned |
| Room ambience (`assets/audio/ambience/`): birds, crickets, traffic, clocks, fridge, TV murmur, fire, drips, pipes, fan | Synthesized for this project by `tools/sfx/make_ambience.py` (original, no recordings) | Project-owned |
| Household object sounds (`assets/audio/sfx/fridge_*`, `tap_*`, `drain_gurgle`, `toaster_*`, `drawer_*`, `tv_*`, `remote_click`, `book_*`, `page_flip`, `item_collect`), including the four TV channel jingles | Synthesized for this project by `tools/sfx/make_interact_sfx.py` (original, no recordings or samples) | Project-owned |
| Apartment sounds (`assets/audio/sfx/door_creak`, `door_close`, `cat_flap`, `vent_pop`, `latch_click`, `phone_beep`, `cabinet_creak`) | Real recordings from [Freesound](https://freesound.org), trimmed by `tools/sfx/build_house_sfx.py`: JarredGibb "Door - Creak.wav" (219499), squareal "House Door Closing Interior" (237405), Dunk86 "Catflap.wav" (426421), Stereo Surgeon "Metal Sheet Hit" (262516), LordForklift "Satisfying Plastic Handle Unlock" (448393), Beetlemuse "Answering Machine BEEP 1" (671234) | CC0 |
| TV cartoons (Sunny Hills, Deep Blue, Star Hop, Night Lantern) | Drawn in code from flat shapes by `src/interact/objects/tv.gd` (original characters, no existing show) | Project-owned |
| Weapon, explosion, bullet-impact sounds (`assets/audio/sfx/rifle_trooper_*`, `tank_*`, `plane_gun_*`, `explo_*`, `imp_*` …) | Real recordings from [Freesound](https://freesound.org) (authors listed below) + Kenney Impact Sounds, designed by `tools/sfx/build_weapons.py` | CC0 |

Kenney packs kept for future use live in `assets/third_party/` (all CC0).

### Weapon, explosion and bullet sounds (real recordings)

`assets/audio/sfx/` rifle_trooper_\*, tank_\*, plane_gun_\*, bomb_release_\*, rocket_launch_\*, robot_\*, pirate_flintlock_\*,
pillow_launch_\*, grenade_throw_\*, rifle_reload, rifle_dry, explo_\*, bullet_whizz_\*, imp_\* are edited, layered and mixed
by `tools/sfx/build_weapons.py` from these Freesound recordings, **all CC0 1.0** (licence re-checked on each page with
`build_weapons.py --verify`), plus Kenney's Impact Sounds (CC0) for the surface impacts. Credit is not required by
CC0; we give it anyway. Per-file sources: `tools/sfx/sources.json`; designs: `docs/SFX.md`.

- **adeluc4**: [camera flash charge.wav](https://freesound.org/people/adeluc4/sounds/125326/)
- **AnthonyChan0**: [Civilian Stun Gun 1/10s zap](https://freesound.org/people/AnthonyChan0/sounds/264779/)
- **bowlingballout**: [PVC Rocket Cannon.wav](https://freesound.org/people/bowlingballout/sounds/151713/)
- **brunoboselli**: [Air (or steam) pressure release](https://freesound.org/people/brunoboselli/sounds/457294/)
- **craigsmith**: [R12-27-Falling Bombs Whistle.wav](https://freesound.org/people/craigsmith/sounds/479924/)
- **Daleonfire**: [Whizzby](https://freesound.org/people/Daleonfire/sounds/505238/)
- **Danjocross**: [Clean fast Swoosh.aiff](https://freesound.org/people/Danjocross/sounds/507466/)
- **Danwardvs**: [.30 Shell Bouncing](https://freesound.org/people/Danwardvs/sounds/205126/)
- **derplayer**: [firework_rocket_ignition.ogg](https://freesound.org/people/derplayer/sounds/587173/)
- **EpicWizard**: [SFX Metal Shed Door - Hits, Clangs, Rattle](https://freesound.org/people/EpicWizard/sounds/264889/)
- **follytowers**: [high-voltage-discharge-2.wav](https://freesound.org/people/follytowers/sounds/415962/)
- **GrayJoy**: [Brass bullet shell casing drop onto concrete, multiple takes](https://freesound.org/people/GrayJoy/sounds/210102/)
- **grobbd**: [firecracker](https://freesound.org/people/grobbd/sounds/263536/)
- **InMotionAudio**: [GUNArtl_69thFieldArtilleryGun01_InMotionAudio_FREESampleSunday.wav](https://freesound.org/people/InMotionAudio/sounds/702245/)
- **JoelAudio**: [ELECTRIC_ZAP_001.wav](https://freesound.org/people/JoelAudio/sounds/136542/)
- **Jon285**: [44_black_powder.wav](https://freesound.org/people/Jon285/sounds/34708/), [Cannon fire.wav](https://freesound.org/people/Jon285/sounds/106850/)
- **keng-wai-chane-chick-te**: [EXPLODE_FIRECRACKER.wav](https://freesound.org/people/keng-wai-chane-chick-te/sounds/462363/)
- **KenRT**: [Champagne Cork](https://freesound.org/people/KenRT/sounds/392624/)
- **Kinoton**: [Explosion, Medium Blast](https://freesound.org/people/Kinoton/sounds/516914/)
- **klangfabrik**: [50 CAL Machine Gun.wav](https://freesound.org/people/klangfabrik/sounds/249146/)
- **LampEight**: [Wood panel board debris clatter falling constant](https://freesound.org/people/LampEight/sounds/400643/)
- **loganzsound**: [Grenade with Pin Handling](https://freesound.org/people/loganzsound/sounds/876008/)
- **michael_grinnell**: [Electric zap.wav](https://freesound.org/people/michael_grinnell/sounds/512471/)
- **michorvath**: [AR15 rifle shot](https://freesound.org/people/michorvath/sounds/427596/)
- **mincedbeats**: [Cushion Impacts.wav](https://freesound.org/people/mincedbeats/sounds/593948/)
- **modusmogulus**: [Fly-by whiz SFX (subsonic)](https://freesound.org/people/modusmogulus/sounds/789222/)
- **N3pomuk**: [old flintlock primer gun clicking.flac](https://freesound.org/people/N3pomuk/sounds/656397/)
- **Nox_Sound**: [Foley_Stones_Falls_Debris_Stereo_DR05.wav](https://freesound.org/people/Nox_Sound/sounds/550342/), [Explosion_Debris_Short_Stereo.wav](https://freesound.org/people/Nox_Sound/sounds/560510/)
- **PorkMuncher**: [swoosh.wav](https://freesound.org/people/PorkMuncher/sounds/263595/)
- **qubodup**: [Rifle Shooting](https://freesound.org/people/qubodup/sounds/238916/), [Clean Machine Gun Burst](https://freesound.org/people/qubodup/sounds/482122/), [Machine Gun Burst](https://freesound.org/people/qubodup/sounds/482121/), [Excalibur Howitzer Shot](https://freesound.org/people/qubodup/sounds/175430/), [120mm Mortar Shell Shot 2](https://freesound.org/people/qubodup/sounds/854478/), [Tanks Shooting.flac](https://freesound.org/people/qubodup/sounds/189344/), [Launching Anti-Tank Missiles.flac](https://freesound.org/people/qubodup/sounds/184274/), [Explosion](https://freesound.org/people/qubodup/sounds/182429/), [Explosive.flac](https://freesound.org/people/qubodup/sounds/189778/), [Massive Explosion](https://freesound.org/people/qubodup/sounds/741175/), [Real Bullet Flyby Sound](https://freesound.org/people/qubodup/sounds/855248/)
- **RegoneFF**: [Camera with Flash Sound and then Charge (fast)](https://freesound.org/people/RegoneFF/sounds/456988/)
- **SamsterBirdies**: [Firecracker](https://freesound.org/people/SamsterBirdies/sounds/506982/)
- **serøutōnin--deprivəd**: [A rifle being dry fired once](https://freesound.org/people/serøutōnin--deprivəd/sounds/725402/), [An M16 Rifle being reloaded while empty; full sequence](https://freesound.org/people/serøutōnin--deprivəd/sounds/725397/)
- **sidohzen**: [Explosion with debris - authentic. 4kg TNT](https://freesound.org/people/sidohzen/sounds/165808/)
- **SuperPhat**: [Ar15-Real Recording.wav](https://freesound.org/people/SuperPhat/sounds/432366/)
- **unfa**: [Big Far Explosion](https://freesound.org/people/unfa/sounds/156500/)
