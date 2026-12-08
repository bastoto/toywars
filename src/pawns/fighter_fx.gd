class_name FighterFx
extends RefCounted
## Local-only cosmetic effects for the fighter toys. Every peer plays them from the replicated move
## state (a move starting, a strike frame), so the server never has to send them. All of them free
## themselves with timed tweens and respect an effect budget (halved on the Low profile).


static func _root() -> Node3D:
	if DisplayServer.get_name() == "headless":
		return null
	var m := Game.match_node
	if m == null or not is_instance_valid(m) or m.fx_root == null:
		return null
	if m.fx_root.get_child_count() > (200 if Settings.quality >= 1 else 100):
		return null
	return m.fx_root


static func _free_after(n: Node, sec: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(n.queue_free)


## Expanding, fading ring (shockwave). normal = ring axis (UP = flat on the floor).
static func ring(pos: Vector3, normal: Vector3, radius: float, color: Color, dur := 0.35, thick := 0.08) -> void:
	var root := _root()
	if root == null:
		return
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	var up := normal.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	n.global_basis = Basis(side, up, side.cross(up)).orthonormalized()
	var mat := Mats.fx(color, true)
	var mi := MeshGen.torus(1.0 - thick, 1.0, mat, Vector3.ZERO, n)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(0.15, 0.6, 0.15) * maxf(radius * 0.2, 0.2)
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0 + radius * 0.06, radius), dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_free_after(n, dur + 0.05)


## Bright flash ball + short light (cymbal clash, sword clang).
static func flash(pos: Vector3, color: Color, size := 1.0, light := true) -> void:
	var root := _root()
	if root == null:
		return
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	var mat := Mats.fx(Color(color, 0.9), true)
	var s := MeshGen.sphere(0.5 * size, mat, Vector3.ZERO, n, 10)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector3.ONE * 2.2, 0.14)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.14)
	if light and Settings.quality >= 1:
		var l := OmniLight3D.new()
		l.light_color = color
		l.light_energy = 4.0 * size
		l.omni_range = 5.0 * size
		l.shadow_enabled = false
		n.add_child(l)
		tw.tween_property(l, "light_energy", 0.0, 0.16)
	_free_after(n, 0.2)


## Little cloud (ninja vanish, monkey skid). Uses the shared particle engine (local).
static func puff(pos: Vector3, size := 1.0, dark := 0.55, amount := 8) -> void:
	if _root() == null:
		return
	Particles.smoke(pos, size, amount if Settings.quality >= 1 else maxi(amount / 2, 3), 0.9, dark)


## Floor dust kicked up by a heavy step or a slam.
static func dust(pos: Vector3, size := 1.0, amount := 6) -> void:
	if _root() == null or Settings.quality < 1:
		return
	Particles.dust(pos, size, Color(0.82, 0.77, 0.68), amount)


## Speed streak (dash): a stretched fading box from `from` to `to`.
static func streak(from: Vector3, to: Vector3, color: Color, width := 0.5) -> void:
	var root := _root()
	if root == null or from.distance_to(to) < 0.5:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width * 0.15, from.distance_to(to))
	mi.mesh = bm
	var mat := Mats.fx(Color(color, 0.45), true)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(to - from, up), (from + to) * 0.5)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.25)
	_free_after(mi, 0.3)


## Camera shake for local views near `pos` (roars, stomps).
static func shake(pos: Vector3, radius: float) -> void:
	var m := Game.match_node
	if m and is_instance_valid(m) and DisplayServer.get_name() != "headless":
		m.shake_at(pos, radius)
