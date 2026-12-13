class_name Fx
extends RefCounted
## Cartoon visual effects. Every function is safe to call when no match is running.
## When hosting online, the match replicates these calls to clients (see Match.fx_event).

static var _spark_mat: ParticleProcessMaterial
static var _chip_mat: ParticleProcessMaterial
static var _spark_mesh: Mesh
static var _chip_mesh: Mesh
static var _puff_mesh: SphereMesh
static var _burst_mats := {}     ## colour+size -> shared burst process material
static var _fx_mats := {}        ## colour+blend -> shared unshaded effect material
static var _unit_box_mesh: BoxMesh
static var _spark_meshes := {}    ## colour -> unshaded spark sphere
const MAX_LIVE_FX := 220


## Shared unshaded effect material per colour (instances fade with GeometryInstance3D.transparency).
static func _fx_mat(c: Color, additive: bool) -> StandardMaterial3D:
	var key := "%s_%s" % [c.to_html(), additive]
	var m: StandardMaterial3D = _fx_mats.get(key)
	if m == null:
		m = Mats.fx(c, additive)
		_fx_mats[key] = m
	return m


static func _unit_box() -> BoxMesh:
	if _unit_box_mesh == null:
		_unit_box_mesh = BoxMesh.new()
		_unit_box_mesh.size = Vector3.ONE
	return _unit_box_mesh


## Drops every cached effect resource (called on quit so no GPU resource outlives the renderer).
static func clear_caches() -> void:
	_burst_mats.clear()
	_fx_mats.clear()
	_unit_box_mesh = null
	_spark_mat = null
	_chip_mat = null
	_spark_mesh = null
	_chip_mesh = null
	_spark_meshes.clear()
	_puff_mesh = null
	Particles.clear_caches()


static func _root() -> Node3D:
	if DisplayServer.get_name() == "headless":
		return null # dedicated server: replicate only, never build effect nodes
	var m := Game.match_node
	return m.fx_root if m else null


## Server: send to clients. Returns true when the caller must NOT render locally (we are a client:
## the server's copy of this effect will arrive over the network).
static func _replicate(kind: String, args: Array) -> bool:
	var m := Game.match_node
	if m and m.is_online():
		if Game.is_authority():
			m.broadcast_fx(kind, args)
			return false
		return true
	return false


static func play(kind: String, args: Array) -> void:
	match kind:
		"tracer": tracer(args[0], args[1], false, args[2], args[3])
		"proj": Game.match_node.spawn_cosmetic_projectile(args)
		"sfx": Sfx.play_remote(args)
		"sfx_ui": Sfx.play_ui(args[0], args[1], false)
		"sfx_own": Sfx.play_personal_remote(args)
		"impact": impact(args[0], args[1], args[2], false)
		"explosion": explosion(args[0], args[1], false)
		"muzzle": muzzle(args[0], args[1], args[2], false)
		"burst": burst(args[0], args[1], args[2], false)
		"prop_break": Game.match_node.client_break_prop(int(args[0]))
		"bark": Game.match_node.bark_remote(args)


static func tracer(from: Vector3, to: Vector3, replicate := true, color := Color(1.0, 0.92, 0.45, 0.85), width := 0.06) -> void:
	if replicate and _replicate("tracer", [from, to, color, width]):
		return
	if width < 0.1:
		Sfx.near_miss(from, to) # bullets (not lasers) whizz past a local listener
	var root := _root()
	if root == null or _over_budget(root):
		return
	var len := from.distance_to(to)
	if len < 0.5:
		return
	# one shared unit box + one shared material per colour; the fade uses the instance transparency,
	# so a tracer allocates no mesh/material (they used to be created and freed for every shot)
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_box()
	mi.material_override = _fx_mat(color, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var mid := (from + to) * 0.5
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(to - from, up) * Basis.from_scale(Vector3(width, width, len)), mid)
	var tw := mi.create_tween()
	tw.tween_property(mi, "transparency", 1.0, 0.08)
	tw.tween_callback(mi.queue_free)


static func muzzle(pos: Vector3, dir: Vector3, scale := 1.0, replicate := true) -> void:
	if replicate and _replicate("muzzle", [pos, dir, scale]):
		return
	var root := _root()
	if root == null or _over_budget(root):
		return
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	var s := MeshGen.sphere(0.18 * scale, _fx_mat(Color(1.0, 0.85, 0.35, 1.0), true), Vector3.ZERO, n, 8)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.scale = Vector3(1, 1, 2.2)
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	n.global_basis = Basis.looking_at(dir, up)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.4)
	light.light_energy = 3.0 * scale
	light.omni_range = 4.0 * scale
	light.shadow_enabled = false
	n.add_child(light)
	var tw := n.create_tween()
	tw.tween_property(s, "transparency", 1.0, 0.06)
	tw.parallel().tween_property(light, "light_energy", 0.0, 0.06)
	tw.tween_callback(n.queue_free)


static func impact(pos: Vector3, normal: Vector3, on_pawn := false, replicate := true) -> void:
	if replicate and _replicate("impact", [pos, normal, on_pawn]):
		return
	var root := _root()
	if root == null or _over_budget(root):
		return
	_ensure_particle_resources()
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = 8 if on_pawn else 6
	p.lifetime = 0.45
	p.process_material = _spark_mat if on_pawn else _chip_mat
	p.draw_pass_1 = _spark_mesh if on_pawn else _chip_mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	var up := Vector3.UP if absf(normal.y) < 0.98 else Vector3.RIGHT
	p.global_transform = Transform3D(Basis.looking_at(-normal, up), pos + normal * 0.05)
	p.emitting = true
	_free_after(p, p.lifetime + 0.3)


static func explosion(pos: Vector3, radius := 4.0, replicate := true) -> void:
	if replicate and _replicate("explosion", [pos, radius]):
		return
	var root := _root()
	if root == null:
		return
	# particle layers: fireball, rolling smoke, sparks, dust kicked off the floor
	Particles.fireball(pos, radius * 0.75)
	Particles.smoke(pos + Vector3.UP * radius * 0.25, radius * 0.6, 18, 3.4, 0.22)
	Particles.sparks(pos, Vector3.UP, int(clampf(radius * 6.0, 12.0, 40.0)), radius * 3.5)
	Particles.dust(pos, radius * 0.5, Color(0.75, 0.7, 0.62), 8)
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	# shockwave ring on the ground (shared material, faded per instance)
	var ring := MeshGen.torus(0.93, 1.0, _fx_mat(Color(1.0, 0.85, 0.6, 0.35), true), Vector3.ZERO, n)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(radius * 1.5, 0.2, radius * 1.5), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "transparency", 1.0, 0.25)
	# flash light
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 7.0
	light.omni_range = radius * 3.0
	n.add_child(light)
	tw.tween_property(light, "light_energy", 0.0, 0.4)
	tw.chain().tween_callback(n.queue_free).set_delay(0.2)
	Scorch.place(root, pos, radius) # soot mark on the surface the blast touched (pooled decals)
	if Game.match_node:
		Game.match_node.shake_at(pos, radius)

## Generic colourful particle burst (possession sparkle, pickups...).
static func burst(pos: Vector3, color: Color, size := 1.0, replicate := true) -> void:
	if replicate and _replicate("burst", [pos, color, size]):
		return
	var root := _root()
	if root == null or _over_budget(root):
		return
	_ensure_particle_resources()
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 16
	p.lifetime = 0.7
	size = snappedf(size, 0.1)
	var key := "%s_%.1f" % [color.to_html(), size]
	var pm: ParticleProcessMaterial = _burst_mats.get(key)
	if pm == null:
		pm = _spark_mat.duplicate()
		pm.color = color
		pm.initial_velocity_min = 3.0 * size
		pm.initial_velocity_max = 7.0 * size
		pm.spread = 180.0
		if _burst_mats.size() < 96:
			_burst_mats[key] = pm
	p.process_material = pm
	p.draw_pass_1 = _spark_mesh_for(color)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	_free_after(p, p.lifetime + 0.3)


static func _ensure_particle_resources() -> void:
	if _spark_mat != null:
		return
	_spark_mat = ParticleProcessMaterial.new()
	_spark_mat.direction = Vector3(0, 0, -1)
	_spark_mat.spread = 50.0
	_spark_mat.initial_velocity_min = 3.0
	_spark_mat.initial_velocity_max = 6.0
	_spark_mat.gravity = Vector3(0, -18, 0)
	_spark_mat.scale_min = 0.6
	_spark_mat.scale_max = 1.2
	_spark_mat.color = Color(1.0, 0.9, 0.4)
	var curve := CurveTexture.new()
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0))
	curve.curve = c
	_spark_mat.scale_curve = curve
	_chip_mat = _spark_mat.duplicate()
	_chip_mat.color = Color(0.85, 0.8, 0.7)
	_chip_mat.spread = 60.0
	_spark_mesh = _spark_mesh_for(_spark_mat.color)
	# impact chips: the shared lit matte shader (the colour used to come from a vertex-colour material)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 0.09)
	bm.material = Mats.matte(_chip_mat.color.linear_to_srgb(), 0.7)
	_chip_mesh = bm


## Unshaded spark sphere of one colour. Uses Mats.emissive's shader variant (energy 0 = plain unshaded
## colour) instead of a vertex-colour material of its own: one shader variant less. The colour was
## applied as linear vertex colour before, hence linear_to_srgb.
static func _spark_mesh_for(c: Color) -> Mesh:
	var key := c.to_html()
	if _spark_meshes.has(key):
		return _spark_meshes[key]
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = Mats.emissive(Color(c.linear_to_srgb(), 1.0), 0.0)
	if _spark_meshes.size() < 48:
		_spark_meshes[key] = sm
	return sm


## Frees a node after `sec` seconds. Tween is owned by the node, so it dies with it.
## (GPUParticles3D.finished is NOT reliable for one-shots — relying on it leaked every impact effect.)
static func _free_after(n: Node, sec: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(n.queue_free)


## Budget guard: skip purely cosmetic effects when too many are alive (keeps Switch/low-end safe).
static func _over_budget(root: Node) -> bool:
	return root.get_child_count() > (MAX_LIVE_FX if Settings.quality >= 1 else 110)