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
| Household object sounds (`assets/audio/sfx/fridge_*`, `microwave_*`, `toaster_*`, `tap_*`, `bath_run`, `drain_gurgle`, `drawer_*`, `kettle_*`, `radio_tune`, `oven_*`, `tv_on/off/static`, `remote_click_*`, `book_*`, `page_flip`, `chest_*`, `curtain_pull`, `switch_click_*`, `clock_wind`, `piano_1..8`, `toilet_*`, `plug_pull`, `washer_spin`, `fire_ignite`, `fire_out`, `puddle_slip`, `paper_unroll`, `kettle_whistle`, `key_click`, `key_wind`, `key_full`) | Real recordings from [Freesound](https://freesound.org) (authors listed below), cut, looped and loudness-matched by `tools/sfx/build_household.py` | CC0 |
| TV channel jingles (`tv_ch1..4`) and the item chime (`item_collect`) | Synthesized for this project by `tools/sfx/make_interact_sfx.py` (original music) | Project-owned |
| Apartment sounds (`assets/audio/sfx/door_creak`, `door_close`, `cat_flap`, `vent_pop`, `latch_click`, `phone_beep`, `cabinet_creak`, `radiator_valve`, `coat_rustle`, `shoe_shuffle`) | Real recordings from [Freesound](https://freesound.org), trimmed by `tools/sfx/build_house_sfx.py`: JarredGibb "Door - Creak.wav" (219499), squareal "House Door Closing Interior" (237405), Dunk86 "Catflap.wav" (426421), Stereo Surgeon "Metal Sheet Hit" (262516), LordForklift "Satisfying Plastic Handle Unlock" (448393), Beetlemuse "Answering Machine BEEP 1" (671234), wilhelmsqueek "radiator_ST.wav" (347390), pwausc1 "Jacket Rustling.wav" (118259), leonelmail "Tennis Shoes Drop Footwear" (429129) | CC0 |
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

### Household object sounds (real recordings)

`assets/audio/sfx/` household sounds are cut, looped and mixed by `tools/sfx/build_household.py` from these Freesound
recordings, **all CC0 1.0** (`build_household.py --verify` re-reads each page). Per-file sources: `tools/sfx/sources.json`
(section `household`).

- **0XMUSEX0**: [BathFill.wav](https://freesound.org/people/0XMUSEX0/sounds/168651/)
- **afectos.de.sonido**: [MECHClik_Plastic Button on off remote_SonicAgency.wav](https://freesound.org/people/afectos.de.sonido/sounds/615059/)
- **Breviceps**: [Wind-up sound](https://freesound.org/people/Breviceps/sounds/445966/)
- **buzbe20**: [book hits floor.wav](https://freesound.org/people/buzbe20/sounds/389757/)
- **Cloud-10**: [Turning the TV off](https://freesound.org/people/Cloud-10/sounds/648174/)
- **DapperDaniel**: [Curtains](https://freesound.org/people/DapperDaniel/sounds/180687/)
- **davidbain**: [Page Turn](https://freesound.org/people/davidbain/sounds/136778/), [FM Radio Tuning Sweep](https://freesound.org/people/davidbain/sounds/259706/)
- **edhutschek**: [Oven door](https://freesound.org/people/edhutschek/sounds/214355/)
- **f-r-a-g-i-l-e**: [Sixties TV Static](https://freesound.org/people/f-r-a-g-i-l-e/sounds/478760/)
- **FillSoko**: [Light Switch ON / OFF](https://freesound.org/people/FillSoko/sounds/257958/)
- **Fission9**: [CRT TV Switches On](https://freesound.org/people/Fission9/sounds/693860/)
- **Funky_Audio**: [TOONTwang_door stopper twangs_Funky Audio_FASS.wav](https://freesound.org/people/Funky_Audio/sounds/702997/)
- **HunteR4708**: [Gas Start](https://freesound.org/people/HunteR4708/sounds/256510/)
- **JarredGibb**: [Microwave Bleeps 01.wav](https://freesound.org/people/JarredGibb/sounds/219506/), [Match - Strike and Light 01.wav](https://freesound.org/people/JarredGibb/sounds/248237/)
- **jimbo555**: [Toilet Lid Close.wav](https://freesound.org/people/jimbo555/sounds/630491/)
- **ken788**: [Open_Fridge.wav](https://freesound.org/people/ken788/sounds/386772/), [Close_Fridge.wav](https://freesound.org/people/ken788/sounds/386740/)
- **keweldog**: [whistling teapot.wav](https://freesound.org/people/keweldog/sounds/181718/)
- **kforetek**: [Wood Chest Slid.3.wav](https://freesound.org/people/kforetek/sounds/146805/)
- **kijjaz**: [running water bubbles-02.aif](https://freesound.org/people/kijjaz/sounds/16740/)
- **Kinoton**: [Clock winding clicks](https://freesound.org/people/Kinoton/sounds/353108/)
- **kyles**: [tv channel change static blips](https://freesound.org/people/kyles/sounds/454259/)
- **LamaMakesMusic**: [Fridge_Filled_Open_Close_Bottles.wav](https://freesound.org/people/LamaMakesMusic/sounds/403527/)
- **Leafs67**: [Spin Cycle.wav](https://freesound.org/people/Leafs67/sounds/379347/)
- **LilMati**: [Page Turn 01](https://freesound.org/people/LilMati/sounds/397548/)
- **lorenzgillner**: [Toilet Flushing](https://freesound.org/people/lorenzgillner/sounds/274448/)
- **Manim8**: [Kettle_Switch_On](https://freesound.org/people/Manim8/sounds/469124/)
- **maphill**: [Kitchen Timer](https://freesound.org/people/maphill/sounds/204103/)
- **Meg**: [Manthey-F4.WAV](https://freesound.org/people/Meg/sounds/83134/)
- **NHumphrey**: [Refridgerator hum.wav](https://freesound.org/people/NHumphrey/sounds/200979/)
- **OwlStorm**: [Tap Water 1](https://freesound.org/people/OwlStorm/sounds/212177/)
- **patchytherat**: [puddle footsteps.wav](https://freesound.org/people/patchytherat/sounds/531566/)
- **pbharri**: [Toaster](https://freesound.org/people/pbharri/sounds/426370/)
- **qubodup**: [Electric Water Kettle Finale](https://freesound.org/people/qubodup/sounds/160691/)
- **Reitanna**: [microwave ding.wav](https://freesound.org/people/Reitanna/sounds/264152/)
- **ShadowSilhouette**: [toaster_up 01.wav](https://freesound.org/people/ShadowSilhouette/sounds/489739/)
- **spanrucker**: [toaster lever](https://freesound.org/people/spanrucker/sounds/272232/)
- **squareal**: [Cutlery Drawer Closing 01](https://freesound.org/people/squareal/sounds/237379/)
- **supersnd**: [Microwave running stopping](https://freesound.org/people/supersnd/sounds/400682/), [Microwave door open](https://freesound.org/people/supersnd/sounds/400687/)
- **swiftoid**: [Emptying the Bath Gurgle](https://freesound.org/people/swiftoid/sounds/184304/)
- **tenkism**: [windingOldAlarmClock.wav](https://freesound.org/people/tenkism/sounds/414260/)
- **The_Frisbee_of_Peace**: [Wooden Chest Open.wav](https://freesound.org/people/The_Frisbee_of_Peace/sounds/573654/)
- **txirimiri**: [Unrolling a toilet paper roll](https://freesound.org/people/txirimiri/sounds/185779/)
- **Vrymaa**: [Furniture - Drawers open & close](https://freesound.org/people/Vrymaa/sounds/802695/)
- **Zabuhailo**: [pulling out plugs from bath.wav](https://freesound.org/people/Zabuhailo/sounds/143619/)
