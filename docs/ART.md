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
| `toy_plastic.gdshader`: colour from vertex colours (per-colour materials merge into one draw per finish), bevel highlight from a per-vertex edge mask baked by `MeshGen.rounded_box`/`lathe`/`extrude`, object-space micro-noise (EDM mould finish) on roughness, clearcoat, rim, backlight | all toys and props (`Mats.toy(colour, roughness, finish)`; finishes: gloss, satin, matte, soft, metal, rubber, leaf) |
| `fabric.gdshader`: printed fabric (play-mat fitted to the rug, tiled duvet/pillow prints), triplanar weave normals with a synthesized tangent frame, sheen rim, crease darkening | rug, bed, curtains |
| Wallpaper shader: stripes, pinstripes, stars with printed drop shadows, paper seams and grain, plaster normal | walls |
| Real geometry for detail that catches light: embossed block letters (`TextMesh`), bevelled extrusions (stars, hearts, pickets, headboards), lathes (lamp, cups, trophy), gathered cloth, tubes (springs, piping, handles) | everywhere |
| Generated 2D art (`tools/art/make_art.py`): posters, crayon drawings, play-mat, clock, ruler/track print, book covers and spines, liveries | atlas quads/discs (`ArtRegions`) |
| Other rooms of the house: generated checker lino, octagon-and-dot tiles, subway backsplash and basketweave parquet (`Mats.textured`, same variant as the laminate), wallpaper shader plain-paint / glazed-tile modes, house art atlas for labels and pictures; every surface in `RoomMats` (`docs/ROOMS.md`) | kitchen, bathroom, living room |
| Projected decals for scuffs, a crayon scribble, stickers (medium and high quality only) | floor, walls, door |
| Lighting & mood: window key + cool fill + warm bounce, practical lamps, god rays (fog volume on High, shaft cards on Low/Medium), dust, AgX + generated 3D LUT grade, vignette; four times of day x four room themes. See **docs/LIGHTING.md** | `Lighting.build` (`src/map/lighting.gd`) |

Rules of thumb:
- New props use `Mats.toy()` (merges for free) unless they need a texture.
- Anything that moves uses `PropCatalog.wood(tint, false)`, so the grain sticks to the object.
- Keep the per-body material count low: one textured material plus one or two finishes.
- Mesh cache keys hash their shape data, so a reused name can never return the wrong mesh.

## Sources
- [MetaHuman stylized character texture & material editing (Epic)](https://dev.epicgames.com/documentation/metahuman/metahuman-stylized-character-texture-and-material-editing)
- [Crafting a stylized PBR dagger (80.lv)](https://80.lv/articles/001agt-crafting-a-stylized-pbr-dagger)
- [RenderMan and Funko Games](https://renderman.pixar.com/stories/renderman-and-funko-games)
- [Getting the world of Sprint Vector over the finish line (rim light as scaled direct light)](https://gamedeveloper.com/design/getting-the-world-of-quot-sprint-vector-quot-over-the-finish-line-by-kevin-andersen-survios-technical-artist-)
- [Triplanar normal mix shader + detail options (godotshaders)](https://godotshaders.com/shader/triplanar-normal-mix-shader-detail-option/)
- [Godot forum: adding a triplanar normal overlay](https://godotforums.org/d/39949-add-triplanar-normal-overlay/20)
- [Blender Studio: stylized character workflow](https://studio.blender.org/training/stylized-character-workflow/5d5c21508807bf9927c4621e)
