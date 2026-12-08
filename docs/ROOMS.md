# Rooms of the house

Four built-in maps, all rooms of the same house: same ceiling height (92), the same skirting, chair rail
and crown moulding, the same window on the north wall looking onto the same garden (seen from where
each window is), the same door. 1 unit ≈ 2.8 cm; the trooper is 1.8 units tall.

| Room | Size (w × h × d) | Theme | Hill | Flags (Green / Orange) |
|---|---|---|---|---|
| Kid's Bedroom | 144 × 92 × 112 | `bedroom` | play-mat rug | north-west / south-east floor |
| Kitchen | 160 × 92 × 124 | `kitchen` | on the kitchen table (27) | west / east floor |
| Bathroom | 112 × 92 × 92 | `bathroom` | bath mat, mid-room | south-west / east floor |
| Living Room | 220 × 92 × 170 | `living_room` | on the coffee table (16) | fireplace hearth / in front of the TV |

## Layouts and routes

**Kitchen.** The counter run along the north wall (sink under the window, hob + oven, cooker hood) is a
long high lane at 33, reached by a race-track ramp from the west and a baking-tray ramp from the east;
the fridge (magnets, drawings, a plane perch on top) closes it at the east. The table in the middle is
the hill: a meter-stick ramp from the west and a chopping-board ramp from the east; four chairs and a
high chair give cover, the dog bed and pet bowls sit in the green corner.

**Bathroom** (smaller than the bedroom, tight and vertical). The tub along the north wall is full of
bubbly water you wade in (the floor is 0.6 under the surface); a towel drapes from the floor onto its rim
and a sloped end inside leads back up. A plank leads onto the closed toilet lid (16); a second towel
reaches the vanity top (30). Toilet-roll pyramids, ducks, shampoo and soap are all physical.

**Living room** (the biggest). Open parquet for tanks, racers and three planes. The sofa: a cushion ramp
onto the seat (16), a storybook bridge from the seat to the coffee table, and a plaid throw draped over
the arm up to the back ridge (30, a sniper lane). The coffee table is the hill: game-board ramp from the
east, songbook ramp from the north. A race track reaches the TV-stand ledge (18); songbooks lead onto
the piano bench and up to the key ledge (27). Fireplace with glowing embers, bookcase, toy chest.

Every built-in room passes `shot.ps1 -Scenario navcheck`: from every spawn, the bots' nav mesh reaches
the hill, both flag bases and every toy.

## Code

| What | Where |
|---|---|
| Map data (props, toys, spawns, flags, hill, room.theme/window/door/garden, spectator spot) | `src/map/map_library.gd` |
| House shell (generic) + bedroom decor; `door_of(room)` | `src/map/map_builder.gd` (`_room`, `_house_shell`, `_bedroom_decor`) |
| Per-theme decor and props | `src/map/rooms/kitchen.gd`, `bathroom.gd`, `living_room.gd` |
| Registry (labels, static/pile/physics lists, preview footprints), shared ramps/drapes/labels, node compaction | `src/map/rooms/house_props.gd` (hooked from `PropCatalog.build`) |
| Every room surface material, one function each | `src/map/rooms/room_mats.gd` |
| Printed art regions (generated) | `src/map/rooms/house_art.gd` ← `tools/art/make_house_art.py` |

Adding a room: give it a theme, a decor function and its props in a new `src/map/rooms/<theme>.gd`,
dispatch it from `HouseProps.decor/build`, add its surfaces to `RoomMats`, its map to `MapLibrary`
(`BUILTIN`, `NAMES`, `get_map`) and its name to `tools/i18n/make_csv.py`. Then run `navcheck`, `rooms`,
`bots -Extra "--map=<room>,--mode=ctf"` and `budget` (High and `-Low`).

Rules that kept the rooms cheap: no new shader variant (Mats.toy finishes, Mats.textured with
albedo + normal + roughness, Mats.fabric, the wallpaper shader's new uniforms, an atlas material with
Mats.art's feature set); `HouseProps.compact` merges each prop per material and frees the emptied
parts (a detailed sofa would otherwise cost hundreds of nodes); decor that never moves is static and
merged with the shell; only things worth knocking over are physics props.

## Scenarios

| Command | What |
|---|---|
| `shot.ps1 -Scenario rooms [-Extra "--rooms=kitchen,--views=top+table"]` | showcase: two overviews, a top-down plan, gameplay-height views, hero props per room |
| `shot.ps1 -Scenario navcheck [-Extra "--rooms=bathroom,--probe=x:y:z,--paths=a:b:c>d:e:f"]` | nav reachability from every spawn |
| `shot.ps1 -Scenario roomdiff -Headless` | the bedroom shell compared with the pre-refactor builder (`shots/old_map_builder.gd`) |
| `shot.ps1 -Scenario buildtime -Headless` | map build time per room, cold and warm |
| any match scenario `-Extra "--map=living_room"` | `bots`, `budget`, `split`, `perf`, … on that room |
| `nettest.ps1 -Port 24705 -Map kitchen` | dedicated server on a given room |
