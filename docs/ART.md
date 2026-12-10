# Art direction & texturing pipeline

Goal: a cartoon toy world that still reads as *real objects*. Every surface should look like the
material it is — moulded plastic, painted wood, printed paper, cloth — with crisp silhouettes, rich
but soft lighting, and no texture noise that fights the cartoon shapes.

## What the research says (2024–2026 stylized PBR)

- **Stylized PBR, not flat colour.** Stylized games keep physically based shading and push the look
  through shapes, palettes and hand-authored masks, instead of dropping PBR. Epic's MetaHuman
  stylization guide keeps standard PBR conventions and uses AO, cavity and curvature maps to tune the look.
- **Curvature/edge masks carry the style.** Edge highlights and edge wear come from curvature masks
  and drive both colour and roughness. Hand-painted edge wear often doubles as roughness variation.
- **Vinyl and plastic toys need subsurface and backlight.** Pixar and RenderMan credit subsurface
  scattering as central to the vinyl-toy look. A fresnel rim that scales the direct light is the cheap
  real-time stand-in.
- **Triplanar with detail normals** avoids UV work on procedural meshes. Blend the detail normal with
  a reduced weight (a 50/50 average flattens it). Meshes without tangents need a synthesized tangent
  frame for normal maps to show.
- **Vertex colours as the base layer.** Blocking colours in vertex colours keeps one material per
  finish, which suits Switch draw-call budgets.

## What we do

| Technique | Where |
|---|---|
| `toy_plastic.gdshader`: colour from vertex colours (per-colour materials merge into one draw per finish), bevel highlight from a per-vertex edge mask baked by `MeshGen.rounded_box`/`lathe`/`extrude`; procedural relief, edge wear, fingerprints, scratches, dust and floor grime (see "Close-up detail" below), clearcoat, rim, backlight | all toys and props (`Mats.toy(colour, roughness, finish)`; finishes: gloss, satin, paint, matte, soft, metal, rubber, leaf, plush) |
| `surface.gdshader` (one variant): floors, varnished wood, fabrics (prints, weave, quilting, pile), printed paper (posters, books, packaging) and the material library below | floor, furniture wood, blocks, bed, rug, curtains, books, posters, labels (`Mats.surface()`, `Mats.fabric()`, `Mats.art()`, `Mats.books()`, `Mats.labels()`) |
| Wallpaper shader: stripes, pinstripes, stars with printed drop shadows; paper fibres, slightly raised glossier ink, strip seams that lift and don't quite line up, brush-painted wainscot, toy scuffs, grime above the skirting; patterns for other rooms | walls (`Mats.wallpaper_shader()`) |
| StandardMaterial3D toys (trooper, tank, plane, racer, robot, doll, teddy): `Mats.plastic_detail()` adds a micro normal (spark-erosion speckle, orange peel, fine scratches) and a fingerprint / smudge / scratch roughness map, triplanar; teddy fur = `Mats.plush()` (combed-strand normal, fuzzy rim) on the same variant | pawns built with `Mats.plastic/matte/metal` |
| Real geometry for detail that catches light: embossed block letters (`TextMesh`), bevelled extrusions (stars, hearts, pickets, headboards), lathes (lamp, cups, trophy), gathered cloth, tubes (springs, piping, handles) | everywhere |
| Generated 2D art (`tools/art/make_art.py`): posters, crayon drawings, play-mat, clock, ruler/track print, book covers and spines, liveries | atlas quads/discs (`ArtRegions`) |
| Other rooms of the house: library surfaces only (`Mats.surface` tile_checker, tile_hex, tile_mint, tile_wall, parquet, enamel, marble, steel, chrome, velvet, leather, brick, gingham, fabric), wallpaper `pattern` 1 paint over a coloured wainscot, house art atlas (`HouseArt`, printed like `Mats.art`); every surface in `RoomMats` (`docs/ROOMS.md`) | kitchen, bathroom, living room |
| Generated 2D art (`tools/art/make_art.py`): posters, crayon drawings, play-mat, clock, ruler/track print, book covers and spines, liveries; packaging & labels (`labels.png`: cereal, juice, milk, shampoo, toothpaste, toy box, crayon box, tissue print, stickers) | atlas quads/discs/boxes (`ArtRegions.R`, `.B`, `.L`) |
| Projected decals for scuffs, a crayon scribble, stickers (medium and high quality only) | floor, walls, door |
| Lighting & mood: window key + cool fill + warm bounce, practical lamps, god rays (fog volume on High, shaft cards on Low/Medium), dust, AgX + generated 3D LUT grade, vignette; four times of day x four room themes. See **docs/LIGHTING.md** | `Lighting.build` (`src/map/lighting.gd`) |

Rules of thumb:
- New props use `Mats.toy()` (merges for free) unless they need a texture.
- Anything that moves uses `PropCatalog.wood(tint, false)`, so the grain sticks to the object.
- Keep the per-body material count low: one textured material plus one or two finishes.
- Mesh cache keys hash their shape data, so a reused name can never return the wrong mesh.

## Close-up detail (texturing pass, 2026-12)

The camera is toy-sized: in close-ups it sits 2-5 cm (0.7-1.8 units) from a surface, where a 1-2K
texture is magnified 5-20x. So the detail that has to stay sharp is **procedural and band-limited**:
every noise octave or pattern is faded out by `th_band(freq, fw)` once it would be smaller than ~3
pixels (`fw` = scene units per pixel from `fwidth`), so it is crisp at macro range and never
shimmers far away. Normals are perturbed analytically (value noise with its gradient, Inigo Quilez)
in object space and transformed with `MODEL_NORMAL_MATRIX`, so no mesh tangents are needed.
Shared helpers: `src/core/shaders/tex_common.gdshaderinc` (hashes, value noise + gradient, grid and
hex cells, fingerprints, scratches).

| Layer | Toy plastic (`Mats.FINISHES`) | Surfaces (`Mats.SURFACES`) |
|---|---|---|
| Relief | two octaves of analytic noise described by data (`Mats.RELIEFS`): moulded orange peel, brush strokes on painted wood (along y on sides, along x on tops), brushed metal, pebbled rubber, plush fibres, waxy flow | glaze waviness, brushed steel, leather, carpet pile, plaster stipple, paper fibre (`Mats.SURFACE_RELIEFS`); wood grain lines + open pores; woven threads |
| Edge wear (MeshGen bevel mask in vertex alpha), in zones | gloss/satin: stress-whitened scuffs; **paint**: chips that show the pale primer/wood under the paint, with a darker paint rim; metal: polished edges | varnish rubbed off wood edges, white book corners, worn carton corners |
| Fingerprints, smudges, scratches | child-size prints with ridges at macro range (oily: hazier on gloss), smudges, fine scratches that catch the highlights | floor varnish scratches |
| Dust & grime | dust on up-facing surfaces (cleaner on rubbed edges), grime + scuffs in the lowest ~6 cm and on down-facing faces | dust on tops; **floors: dust along the skirting and in the corners** (`room_rect`), scuff marks, worn varnish in the busy middle |
| Large-scale variation | slow colour mottling | plank rows shuffled from the texture (no visible tiling) + per-board tone; per-tile jitter and tilt; quilted bedding (puffy stitched squares) |

Anti-tiling: the laminate is a strip of 8 plank rows; the shader gives every world row a random source
row and a random slide (`plank_uv`), sampled with `textureGrad` on the continuous UV so mip selection
stays seamless. Because planks keep their own joints there is no blending ghost (iq's offset-blend
technique 3 and hex-tiling would show double plank lines on such a structured texture).

Not done (on purpose): mould seams / sprue marks (merged props share one object space, a seam plane
would cut across everything), shell fur (one more variant + N draws per teddy), screen-space SSS for
the soft vinyl (needs the SSS pass). Object-space detail on **skinned** toys slides a little on moving
limbs (the skeleton deforms the vertices before the shader sees them); at these amplitudes it is hard
to notice. A rest-position vertex channel from `RigSkin` would fix it (anim lane).

## Close-range texel density (toy-level camera)

The camera lives 1-30 cm above the floor (trooper eye ~4.5 cm, TPS camera ~8 cm), so floors are seen
at grazing angles and furniture from a few centimetres. With a 72 degree vertical FOV at 1280x720 a
surface at distance d (units, 1 unit = 2.8 cm) covers **495 / d pixels per unit**: 139 px/u at 10 cm,
46 px/u at 30 cm, 460 px/u at 3 cm.

**Target:** >= 1 texel per pixel at 10 cm, i.e. >= 139 texels/unit, for every large surface the toy camera
touches, reached by the base map or by the tiled detail layer on top of it. Unique prints (rug, bedding,
books, labels) can't reach that inside the 2048-per-texture rule, so they get >= 45 texels/unit (1 texel/px
at 30 cm) where seen up close, plus an unsharp mask that keeps flat cartoon edges crisp when magnified.

| Surface | before (texels/unit) | after, High | after, Low | how |
|---|---|---|---|---|
| Laminate floor | 45 | base 61, detail 256 | base 31, detail 128 | 0.03 mapping, row shuffle, wood detail layer, crisp seams from the joint table |
| Oak furniture, blocks, trophy base | 31 | base 31, detail 205 | detail 102 | wood detail layer (faded out by 12-48 units) |
| Rug print | 32 | 64 (2 x 2 quadrants) | 32 | HD quadrants + sharpen; pile + weave normal 225 |
| Duvet / pillow print | 24 / 32 | 49 / 64 | 24 / 32 | `_hd` files + sharpen |
| Book covers / spines | 17-25 / 15-29 | 27-40 / 25-46 | 13-23 | atlas re-laid out at 1.6x + sharpen |
| Labels (crayon box), posters, ruler/track | 33 / 14 / 15-20 | same + sharpen | same | atlas size limit; posters are seen from further |
| Living-room rug print (120 x 84 units) | 8.5 | 34 (2 x 2 quadrants at 4x) | 8.5 | HD quadrants + sharpen; pile + weave normal |
| Parquet (living room) | 16 | base 45 (2K at 0.022), fine detail 410 | base 16 (1K), detail 205 | isotropic fine detail suits herringbone |
| Checker / hex / mint / subway tiles, terrazzo, lino, marble, enamel, plaster | procedural | unlimited + fine detail 512 | + 256 | glaze mottling + pinholes (`fine` detail), crisp grout |
| Toy plastic, painted wood, wallpaper | procedural | unlimited | unlimited | band-limited shader detail |
| StandardMaterial3D toys | 410+ | 410+ | (none) | plastic detail maps |

How it stays cheap far away: the detail textures are grey (0.5 = neutral) so their small mips fade to
nothing, and the shader also fades them out by view distance (`detail_fade`) and skips the procedural
micro layers once the pixel footprint hides them. HD prints are only loaded on Medium/High
(`Mats.hd()`); Low keeps the 1x files, a 1K laminate (`laminate_floor_02_1k`) and 512 detail maps.
Measured (budget, 2 runs): bedroom High texture memory 24.7 -> 33.3 MB, VRAM ~750 -> ~762 MB; bedroom Low
texture memory 24.1 -> 18.0 MB, VRAM ~252 -> ~248 MB; living room Low VRAM 266-267 -> 259 MB (tex 15.7),
living room High VRAM ~793 MB, tex 31.4 MB; working set within noise everywhere. Detail sets: `wood`
(grain + pores, directional) and `fine` (isotropic mottling + pinholes), 1024 on Medium/High, 512 on Low.
`velvet` now uses the velour normal/roughness only plus the tint (its dark-red photo albedo, desaturated,
made every tint near-black).

Why not stream textures by distance: Godot 4.7 has no texture streaming; a manual low/high swap per
surface means a disk read + a VRAM upload (a hitch) whenever a camera crosses a threshold, both copies
resident during the swap, and in one room every big surface is within ~2 m of some camera (4 split-screen
cameras at once), so the "far" state rarely holds. Mipmaps already make far sampling cheap; detail layers
give unlimited close detail for a fixed ~2 MB.

Filtering (src/core/settings.gd presets): anisotropic filtering 16x on Medium and High (was 4x) and 4x on
Low (was 2x): measured in-process A/B at toy-level views, +0.06 ms average on High (noise level). TAA stays
(it resolves the procedural micro detail and SDFGI noise) with an extra -0.5 texture mip bias (TAA already
applies -0.5): as crisp as SMAA at no cost; FSR2 at native resolution was as sharp but cost ~+1 ms.
Named presets are re-applied when settings load, so tuned presets reach existing configs.
Proof: `shot.ps1 -Scenario texclose [-Low] -Extra "--gpu"` (toy-height views, trooper and tank first person),
`--ab=aniso|aa|fsr2` for in-process GPU A/B.

## Material library

`Mats.surface(name, tint := Color.WHITE, opts := {}) -> Material` returns a cached `surface.gdshader`
material; `tint` multiplies the preset colour (so presets with a white base take any colour). `opts`
overrides any shader parameter, plus `world` (world-space mapping for large static boxes), `room`
(Vector3 room size centred on the origin: wall/corner dust on floors), `scale` (texture repeats per
unit), `planar` (top-down mapping for floors: cheaper, allows plank shuffling). All presets are ONE
shader variant; textures are only loaded by the presets that use them. 1 unit ~ 2.8 cm.

| Name | Intended use | Look | Textures (VRAM, BC-compressed + mips) |
|---|---|---|---|
| `laminate` | bedroom floor (default) | laminate photo, row-shuffled, per-board tone, lacquer, pores, scuffs, wall dust | laminate_floor_02 2K (~10.7 MB) |
| `hardwood` | hall / living room planks | procedural 15 cm boards (random joints) over oak grain, grooves, varnish | oak_veneer_01 1K (~2.7 MB, shared with `oak`) |
| `parquet` | living room floor | herringbone parquet photo, varnish, pores, scuffs | herringbone_parquet 1K (~2.7 MB) |
| `tile_floor` | kitchen / bathroom floor | 30 cm cream ceramic tiles, grey grout, bevels, per-tile tone + tilt | none |
| `tile_checker` | kitchen floor | 20 cm black/white checker, glossy | none |
| `tile_hex` | bathroom floor | 5 cm white hex mosaic | none |
| `terrazzo` | kitchen / hall floor | angular marble chips in two sizes, polished | none |
| `linoleum` | kitchen floor | mottled green lino, satin | none |
| `carpet` | living room / landing | pile fibres + tufts + mottling, soft sheen (tint any colour) | none |
| `tile_wall` | kitchen / bathroom walls | white subway tiles (running bond), glossy glaze | none |
| `tile_mint` | bathroom walls | 10 cm mint square tiles | none |
| `plaster` | painted walls, ceiling (tint any colour) | painted plaster, roller stipple | painted_plaster_wall normal 1K (~1.3 MB) |
| `brick` | fireplace, garden wall | red brick photo, mortar | brick_4 1K (~2.7 MB) |
| `marble` | countertops, bathroom | white marble, two families of warped veins, polished | none |
| `granite` | kitchen counters | dark granite grains (light + dark), polished | none |
| `steel` | sink, fridge, pans | brushed stainless (anisotropic streaks) | none |
| `chrome` | taps, handles, rails | mirror chrome | none |
| `enamel` | bathtub, sink, fridge | glossy white enamel, slight waviness | none |
| `ceramic` | cups, plates, vases (tint) | glazed ceramic | none |
| `rubber` | bath mat, door seals | pebbled matte rubber | none |
| `leather` | sofa, armchair (tint) | grain from leather_white maps, desaturated + tinted, worn edges | leather_white 1K (~2.7 MB) |
| `velvet` | sofa, cushions (tint) | velour normal/roughness, strong sheen | velour_velvet 1K (~2.7 MB) |
| `fabric` | upholstery, curtains (tint) | woven fabric, procedural threads at macro range | fabric_pattern_05 normal (shared) |
| `gingham` | tablecloth, kitchen curtains | red/white check photo + threads | fabric_pattern_07 1K (~2.7 MB) |
| `oak` | furniture wood (`PropCatalog.wood`) | oak grain, open pores, varnish coat, worn edges, dust | oak_veneer_01 1K |
| `cardboard` | boxes, packaging backs | mottled brown card, fibres, worn corners | none |
| `paper` | paper sheets, notes | paper fibres | none |
| `glass` | windows, bottles | `Mats.glass()`: transparent StandardMaterial3D, **+1 variant (~40 MB on High)** | none |

Related helpers: `Mats.fabric(tint, print, mapping, scale, plane, weave, weave_scale, sheen, extra)` with
`Mats.quilt(cell)` or `Mats.PILE` as `extra`; `Mats.labels(gloss)` + `ArtRegions.L` for packaging
(`MeshGen.uv_box(size, r, [L.side, L.side, L.cardboard, L.cardboard, L.front, L.front])`);
`Mats.label_decal()` for the die-cut stickers (alpha scissor, same variant as `Mats.decal()`);
wallpaper `pattern` uniform: 0 stripes + stars, 1 plain plaster, 2 polka dots, 3 gingham, 4 tiles up to
the rail (`wainscot = false` drops the panelling), with `color_a` / `color_b`.
Toy finishes for new props: `gloss` (hard plastic), `satin` (painted plastic, wax), `paint` (painted
wood furniture: brush strokes + chips), `matte`, `soft`, `metal`, `rubber`, `leaf`, `plush`.

### Costs (measured, `budget` scenario, 1280x720, RTX 3060, 2 runs each, warm driver cache)

| | main f21dd14 (anim2 + lighting) | tex merged on it |
|---|---|---|
| High: distinct draw shader variants | 17-19 | **16** |
| High: working set (BUDGET ws) | 1419 / 1397 MB | 1498 / 1477 MB (+~80) |
| High: static / VRAM / texture memory | 171 / 748 / 21.6 MB | 169-171 / 748-753 / 24.7 MB |
| Low: distinct draw shader variants | 16 | 16 (incl. 2 situational: chute, a billboard) |
| Low: working set | 931 / 882 MB | 967 / 979 MB (+~65) |
| Low: static / VRAM / texture memory | 149 / 250 / 21.6 MB | 149-151 / 252-258 / 24.1 MB |

Before the lighting merge (against 9acee07) the same comparison was High ws 1345/1429 -> 1315/1371 MB,
variants 17-18 -> 14; Low ws 894/886 -> 936/871 MB, variants 16-17 -> 14-15. Working set swings
+-50-80 MB between identical runs, so read it as "about +50-80 MB on Windows"; what a console pays
(static + VRAM) is +3-5 MB. GPU time (`--part=gpu`, full vs LOW variants swapped in at runtime): the
procedural layers cost ~1-1.5 ms per frame in wide views at 720p on High (measured while other
games shared the GPU), ~0.2 ms in close views; nothing on Low.

Variants removed: the fabric shader, the triplanar StandardMaterial3D (floor + oak), the textured
art/books StandardMaterial3D (all now `surface.gdshader`) and the teddy fur variant (`Mats.plush` shares
the plastic one). Added: `surface.gdshader` (one for all surfaces). The two big shaders cost more
driver memory each than a simple one (measured with `tex_cost`: toy ~75-150 MB, surface ~70-145 MB on
High the first time they compile; the **first run after a shader edit** compiles cold and reads
100-150 MB high, later runs hit the driver's pipeline cache: toy LOW ~20 MB, same as before).
Texture memory +3 MB in the bedroom (detail maps 512², labels atlas); library textures load only in
rooms that use them (~2.7 MB per 1K set). Low keeps maps, patterns and plank shuffling and drops the
procedural noise layers (`#define LOW`, `Mats.low_variant`); StandardMaterial3D toys get no detail maps
on Low. Frame-rate comparisons were not reliable on the shared test PC (three games running at once).

Swatch board: `shot.ps1 -Scenario tex -Extra "--part=swatch"` (every finish and preset on a tile, a
sphere and a cube, plus the packaging row); `--part=props` / `--part=toys` for macro close-ups in the
bedroom; `-Scenario tex_cost -Engine res://src/dev/empty.tscn -Extra "--shader=res://..."` measures one
shader's working-set cost.

## Low profile on the Mobile renderer (gfx lane, 2026-12-10)

`Mats.low_variant()` adds `#define MOBILE` next to `LOW` when the Mobile renderer runs. Under it
`surface.gdshader` and `toy_plastic.gdshader` damp clearcoat and specular of non-metals towards grazing
angles (and the toy rim x0.6): on Mobile a reflection probe is blurred to the room's average colour and comes
out twice as strong against its ambient as on Forward+, which turned every glossy floor seen from toy height
into a grey mirror and drew a grey outline around toys. Metals are untouched (they need the probe), sun
glints stay. `Mats.plush` uses roughness 0.7 when the detail maps are off (Low): 1.0 made the engine's rim
term constant and the teddy flat. Bedroom panelling is warm cream (`#e6dcc8`), not near-white. Before/after:
`shot.ps1 -Scenario rooms -Low -Extra "--rooms=kitchen+living_room,--views=floor+table"`, `-Scenario toys -Low`.

## Graphics pass 2: Low ambient occlusion in the shaders (gfx lane, 2026-12-10)

The LOW variants of `surface.gdshader`, `toy_plastic.gdshader` and `wallpaper.gdshader` carry a cheap
occlusion term each (the Mobile renderer has no SSAO): see docs/LIGHTING.md, "Graphics pass 2". For material
authors:

- `surface` / `toy`: nothing to set. Sides darken over the first 6 units above world y 0 (rooms' floors),
  down-facing faces by ~30 %. Albedo only: highlights and reflections are untouched.
- `wallpaper`: `ao_rect` (world xmin, zmin, xmax, zmax; 0 = off) and `ao_height`, set by
  `RoomMats.wall_ao(material, size, shell)` right after the material is made (`MapBuilder._house_shell`).
  A wallpaper material made elsewhere (room editor preview) simply has no occlusion.
- They are code inside the existing LOW variants: the shader count is unchanged (16 on Low).

## Sources
- [Inigo Quilez: texture repetition](https://iquilezles.org/articles/texturerepetition/) and [value noise derivatives](https://iquilezles.org/articles/morenoise/)
- [Mikkelsen 2022, Practical Real-Time Hex-Tiling (JCGT)](https://jcgt.org/published/0011/03/05/) (considered; row shuffling suits plank textures better)
- [Ben Golus: Normal Mapping for a Triplanar Shader (whiteout blend)](https://bgolus.medium.com/normal-mapping-for-a-triplanar-shader-10bf39dca05a)
- [Substance Painter: Metal Edge Wear / Paint Wear generators](https://experienceleague.adobe.com/en/docs/substance-3d-painter/using/effects/generators/metal-edge-wear) (edge-mask x noise, wear zones)
- [Pixar: imperfections and translucent plastic in Toy Story 4](https://www.cgw.com/Press-Center/In-Focus/2019/Toying-Around.aspx)
- [Godot spatial shader reference](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html)
- [MetaHuman stylized character texture & material editing (Epic)](https://dev.epicgames.com/documentation/metahuman/metahuman-stylized-character-texture-and-material-editing)
- [Crafting a stylized PBR dagger (80.lv)](https://80.lv/articles/001agt-crafting-a-stylized-pbr-dagger)
- [RenderMan and Funko Games](https://renderman.pixar.com/stories/renderman-and-funko-games)
- [Getting the world of Sprint Vector over the finish line (rim light as scaled direct light)](https://gamedeveloper.com/design/getting-the-world-of-quot-sprint-vector-quot-over-the-finish-line-by-kevin-andersen-survios-technical-artist-)
- [Triplanar normal mix shader + detail options (godotshaders)](https://godotshaders.com/shader/triplanar-normal-mix-shader-detail-option/)
- [Godot forum: adding a triplanar normal overlay](https://godotforums.org/d/39949-add-triplanar-normal-overlay/20)
- [Blender Studio: stylized character workflow](https://studio.blender.org/training/stylized-character-workflow/5d5c21508807bf9927c4621e)
