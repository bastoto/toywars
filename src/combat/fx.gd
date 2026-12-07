class_name Fx
extends RefCounted
## Cartoon visual effects. Every function is safe to call when no match is running.
## When hosting online, the match replicates these calls to clients (see Match.fx_event).

static var _spark_mat: ParticleProcessMaterial
static var _chip_mat: ParticleProcessMaterial
static var _spark_mesh: Mesh
static var _chip_mesh: Mesh
static var _puff_mesh: SphereMesh
const MAX_LIVE_FX := 220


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
		"sfx": Sfx.play_at(args[0], args[1], args[2], 0.08, 120.0, false)
		"sfx_ui": Sfx.play_ui(args[0], args[1], false)
		"impact": impact(args[0], args[1], args[2], false)
		"explosion": explosion(args[0], args[1], false)
		"muzzle": muzzle(args[0], args[1], args[2], false)
		"burst": burst(args[0], args[1], args[2], false)


static func tracer(from: Vector3, to: Vector3, replicate := true, color := Color(1.0, 0.92, 0.45, 0.85), width := 0.06) -> void:
	if replicate and _replicate("tracer", [from, to, color, width]):
		return
	var root := _root()
	if root == null or _over_budget(root):
		return
	var len := from.distance_to(to)
	if len < 0.5:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, len)
	mi.mesh = bm
	var mat := Mats.fx(color, true)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var mid := (from + to) * 0.5
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(to - from, up), mid)
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.08)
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
	var mat := Mats.fx(Color(1.0, 0.85, 0.35, 1.0), true)
	var s := MeshGen.sphere(0.18 * scale, mat, Vector3.ZERO, n, 8)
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
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.06)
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
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	# fireball core
	var core_mat := Mats.fx(Color(1.0, 0.75, 0.25, 1.0))
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.55, 0.1)
	core_mat.emission_energy_multiplier = 3.0
	var core := MeshGen.sphere(1.0, core_mat, Vector3.ZERO, n, 16)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.scale = Vector3.ONE * 0.1
	var tw := n.create_tween()
	tw.set_parallel(true)
	tw.tween_property(core, "scale", Vector3.ONE * radius * 0.55, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(core_mat, "albedo_color:a", 0.0, 0.25).set_delay(0.1)
	# cartoon smoke puffs
	if _puff_mesh == null:
		_puff_mesh = SphereMesh.new()
		_puff_mesh.radius = 1.0
		_puff_mesh.height = 2.0
		_puff_mesh.radial_segments = 12
		_puff_mesh.rings = 6
	var puffs := 7
	for i in puffs:
		var a := TAU * float(i) / float(puffs) + randf() * 0.5
		var dir := Vector3(cos(a), randf_range(0.2, 0.9), sin(a)).normalized()
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.92, 0.9, 0.88, 1.0).lerp(Color(0.55, 0.52, 0.5), randf() * 0.6)
		pm.roughness = 1.0
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var puff := MeshInstance3D.new()
		puff.mesh = _puff_mesh
		puff.material_override = pm
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(puff)
		puff.scale = Vector3.ONE * radius * 0.15
		var target := dir * radius * randf_range(0.45, 0.75)
		var size := radius * randf_range(0.22, 0.35)
		tw.tween_property(puff, "position", target, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3.ONE * size, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(puff, "scale", Vector3.ONE * 0.01, 0.5).set_delay(0.45)
		tw.tween_property(pm, "albedo_color:a", 0.0, 0.4).set_delay(0.55)
	# flash light
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 6.0
	light.omni_range = radius * 3.0
	n.add_child(light)
	tw.tween_property(light, "light_energy", 0.0, 0.35)
	tw.chain().tween_callback(n.queue_free).set_delay(0.6)
	burst(pos, Color(1.0, 0.8, 0.3), radius * 0.5, false)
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
	var pm: ParticleProcessMaterial = _spark_mat.duplicate()
	pm.color = color
	pm.initial_velocity_min = 3.0 * size
	pm.initial_velocity_max = 7.0 * size
	pm.spread = 180.0
	p.process_material = pm
	p.draw_pass_1 = _spark_mesh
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
	var sm := SphereMesh.new()
	sm.radius = 0.06
	sm.height = 0.12
	sm.radial_segments = 6
	sm.rings = 3
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.vertex_color_use_as_albedo = true
	smat.albedo_color = Color(1, 1, 1)
	sm.material = smat
	_spark_mesh = sm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 0.09)
	var bmat := StandardMaterial3D.new()
	bmat.vertex_color_use_as_albedo = true
	bmat.roughness = 0.7
	bm.material = bmat
	_chip_mesh = bm


## Frees a node after `sec` seconds. Tween is owned by the node, so it dies with it.
## (GPUParticles3D.finished is NOT reliable for one-shots — relying on it leaked every impact effect.)
static func _free_after(n: Node, sec: float) -> void:
	var tw := n.create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(n.queue_free)


## Budget guard: skip purely cosmetic effects when too many are alive (keeps Switch/low-end safe).
static func _over_budget(root: Node) -> bool:
	return root.get_child_count() > MAX_LIVE_FX