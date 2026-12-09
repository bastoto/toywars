class_name Scorch
extends RefCounted
## Soot marks left where explosions hit a surface: a projected Decal aligned to the surface below or
## beside the blast, fading out after a while. Pooled (oldest mark reused), medium/high quality only.
## Purely cosmetic: every peer places its own from the replicated explosion effect.

const MAX_MARKS := 16
const LIFETIME := 28.0
const TEX := "res://assets/textures/art/decal_scorch.png"

static var _marks: Array[Decal] = []
static var _tex: Texture2D = null


static func place(root: Node3D, pos: Vector3, radius: float) -> void:
	if Settings.quality < 1 or root == null or not root.is_inside_tree():
		return
	if _tex == null:
		if not ResourceLoader.exists(TEX):
			return
		_tex = load(TEX)
	# find the surface the blast touched: straight down first, then the four horizontal directions
	var space := root.get_world_3d().direct_space_state
	var reach := radius * 1.1
	var hit := {}
	for dir in [Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var q := PhysicsRayQueryParameters3D.create(pos, pos + dir * reach, Layers.WORLD)
		var h := space.intersect_ray(q)
		if not h.is_empty():
			hit = h
			break
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	var p: Vector3 = hit.position
	# drop marks freed with the previous match (the typed filter lambda errored on freed objects)
	var alive: Array[Decal] = []
	for i in _marks.size():
		var d: Variant = _marks[i]
		if is_instance_valid(d):
			alive.append(d)
	_marks = alive
	var dc: Decal
	if _marks.size() >= MAX_MARKS:
		dc = _marks.pop_front()
		for t in dc.get_meta("tweens", []):
			if (t as Tween).is_valid():
				(t as Tween).kill()
	else:
		dc = Decal.new()
		dc.texture_albedo = _tex
		dc.normal_fade = 0.45
		dc.upper_fade = 0.3
		dc.lower_fade = 0.3
		dc.cull_mask = Layers.VIS_WORLD   # (house lane: the apartment's rooms sit on their own render layers)
		root.add_child(dc)
	var s := clampf(radius * 1.7, 3.0, 22.0)
	dc.size = Vector3(s, 2.0, s)
	# Decal projects along its local -Y: point -Y into the surface, random spin around the normal
	var up := n.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.y) > 0.9 else Vector3.UP).normalized()
	var basis := Basis(side, up, side.cross(up)).orthonormalized()
	dc.global_transform = Transform3D(basis * Basis(Vector3.UP, randf() * TAU), p + up * 0.2)
	dc.modulate = Color(1, 1, 1, 0.95)
	var tw := dc.create_tween()
	tw.tween_interval(LIFETIME)
	tw.tween_property(dc, "modulate:a", 0.0, 4.0)
	tw.tween_callback(func() -> void:
		_marks.erase(dc)
		dc.queue_free())
	dc.set_meta("tweens", [tw])
	_marks.append(dc)
