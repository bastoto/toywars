class_name Livery
extends RefCounted
## Printed toy decals (army stars, racing numbers, roundels, flames, stencils, patches) cut out of the
## art atlas. A decal is a thin quad parented to a rig pivot, so RigSkin bakes it into the toy's
## skinned mesh with its bone: one shared alpha-scissor material, i.e. one extra draw per toy at most.


static func material() -> StandardMaterial3D:
	return Mats.decal()


## Decal facing the quad's +Z after `rot`; mirror = flip left/right (flames pointing backwards).
static func add(parent: Node3D, region: String, size: Vector2, pos: Vector3, rot := Vector3.ZERO, mirror := false) -> MeshInstance3D:
	if not ArtRegions.R.has(region):
		return null
	var r: Rect2 = ArtRegions.R[region]
	if mirror:
		r = Rect2(Vector2(r.end.x, r.position.y), Vector2(-r.size.x, r.size.y))
	var mi := MeshGen.inst(MeshGen.atlas_quad(size, r), material(), pos, parent)
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The same decal on both sides of a part (+X and -X faces at +-x).
static func both_sides(parent: Node3D, region: String, size: Vector2, x: float, y: float, z: float, mirror_right := false) -> void:
	add(parent, region, size, Vector3(x, y, z), Vector3(0, PI * 0.5, 0), mirror_right)
	add(parent, region, size, Vector3(-x, y, z), Vector3(0, -PI * 0.5, 0))
