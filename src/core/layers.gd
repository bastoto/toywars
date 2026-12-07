class_name Layers
extends RefCounted
## Physics and render layer bits used across the project.

# --- physics ---
const WORLD := 1          ## static room, furniture, props
const PAWNS := 2          ## troopers and toys
const TRIGGERS := 4       ## flags, zones, pickups
const DEBRIS := 8         ## cosmetic rigid bodies (break chunks, wreck parts)
const PROPS := 16         ## movable physics objects (books, blocks, chairs...)
## Everything solid that blocks bullets, cameras and line of sight.
const SOLID := WORLD | PROPS

# --- render (VisualInstance3D.layers) ---
const VIS_DEFAULT := 1
## Render layer used to hide a first-person pawn from its own local camera only.
static func vis_self(local_index: int) -> int:
	return 1 << (10 + local_index)

## Render layer for a local player's first-person viewmodel (only its own camera sees it).
static func vis_viewmodel(local_index: int) -> int:
	return 1 << (14 + local_index)

## Cull mask for local camera i: everything except its own hidden-self layer,
## plus its own viewmodel layer.
static func camera_mask(local_index: int) -> int:
	var mask := VIS_DEFAULT
	for i in 4:
		if i != local_index:
			mask |= vis_self(i)
	mask |= vis_viewmodel(local_index)
	return mask
