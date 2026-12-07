class_name Particles
extends RefCounted
## Particle engine: GPU particle systems built in code (soft billboards with colour/size ramps).
## Every one-shot system frees itself on a timer (never rely on the `finished` signal).
## All functions are cosmetic and local: callers decide about network replication.

static var _soft_tex: Texture2D
static var _quad_soft_add: QuadMesh
static var _quad_soft_alpha: QuadMesh
static var _quad_shaded: QuadMesh
static var _streak: QuadMesh
static var _chip_cache := {}


static func _root() -> Node3D:
	if DisplayServer.get_name() == "headless":
		return null
	var m := Game.match_node
	return m.fx_root if m else null


## Puffy cloud sprite generated in code: dense centre, noisy billowing edge.
static func _soft_texture() -> Texture2D:
	if _soft_tex == null:
		var n := 96
		var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.06
		noise.fractal_octaves = 3
		for y in n:
			for x in n:
				var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5) / (n * 0.5)
				var r := d.length()
				var nz := noise.get_noise_2d(x, y) * 0.5 + 0.5
				var edge := 0.62 + 0.3 * nz
				var a := clampf((edge - r) / 0.38, 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a)
				var shade := 0.82 + 0.18 * nz
				img.set_pixel(x, y, Color(shade, shade, shade, a))
		img.generate_mipmaps()
		_soft_tex = ImageTexture.create_from_image(img)
	return _soft_tex

## Billboard quad with a soft round texture. additive = fire/sparks, else smoke/dust.
static func _quad(additive: bool, shaded := false) -> QuadMesh:
	if additive and _quad_soft_add:
		return _quad_soft_add
	if not additive and not shaded and _quad_soft_alpha:
		return _quad_soft_alpha
	if shaded and _quad_shaded:
		return _quad_shaded
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true # ramp colours are written in sRGB: keeps fire saturated
	m.albedo_texture = _soft_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	elif not shaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.roughness = 1.0
		m.metallic_specular = 0.1
	m.proximity_fade_enabled = not additive
	m.proximity_fade_distance = 0.8
	q.material = m
	if additive:
		_quad_soft_add = q
	elif shaded:
		_quad_shaded = q
	else:
		_quad_soft_alpha = q
	return q


static func _streak_mesh() -> QuadMesh:
	if _streak == null:
		_streak = QuadMesh.new()
		_streak.size = Vector2(0.08, 0.6)
		var m := StandardMaterial3D.new()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_streak.material = m
	return _streak


## Small solid pieces (splinters, shards, pages) for mesh particles.
static func _chip(kind: String) -> Mesh:
	if _chip_cache.has(kind):
		return _chip_cache[kind]
	var m: Mesh
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		"splinter":
			var b := BoxMesh.new()
			b.size = Vector3(0.12, 0.12, 0.7)
			m = b
		"page":
			var q := QuadMesh.new()
			q.size = Vector2(0.9, 1.2)
			m = q
			mat.roughness = 0.9
		_:
			var b := BoxMesh.new()
			b.size = Vector3(0.3, 0.08, 0.3)
			m = b
			mat.roughness = 0.35
	m.surface_set_material(0, mat)
	_chip_cache[kind] = m
	return m


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var ct := CurveTexture.new()
	ct.curve = c
	return ct


static func _ramp(cols: Array) -> GradientTexture1D:
	var offs := PackedFloat32Array()
	var pc := PackedColorArray()
	for i in cols.size():
		offs.append(float(i) / float(maxi(cols.size() - 1, 1)))
		pc.append(cols[i])
	var g := Gradient.new()
	g.offsets = offs
	g.colors = pc
	var gt := GradientTexture1D.new()
	gt.gradient = g
	return gt

## Generic emitter. Returns the system (already added and emitting) or null.
static func emit(pos: Vector3, amount: int, lifetime: float, mesh: Mesh, pm: ParticleProcessMaterial, one_shot := true, explosive := 0.95) -> GPUParticles3D:
	var root := _root()
	if root == null:
		return null
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = explosive if one_shot else 0.0
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	p.local_coords = false
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	if one_shot:
		Fx._free_after(p, lifetime + 0.5)
	return p


static func _pm(dir := Vector3.UP, spread := 180.0, v := Vector2(2, 5), grav := Vector3(0, -9, 0), scale := Vector2(1, 1)) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = v.x
	pm.initial_velocity_max = v.y
	pm.gravity = grav
	pm.scale_min = scale.x
	pm.scale_max = scale.y
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	return pm


# --- effects ------------------------------------------------------------------------------

static func fireball(pos: Vector3, size: float) -> void:
	# flame puffs: over-bright colours (>1) so the glow/bloom picks them up
	var pm := _pm(Vector3.UP, 180.0, Vector2(size * 1.5, size * 3.5), Vector3(0, 5, 0), Vector2(size * 1.0, size * 1.8))
	pm.damping_min = size * 3.0
	pm.damping_max = size * 4.5
	pm.scale_curve = _curve([Vector2(0, 0.35), Vector2(0.18, 1.0), Vector2(1, 0.8)])
	pm.color_ramp = _ramp([Color(1.9, 1.15, 0.35, 1), Color(1.5, 0.55, 0.08, 1), Color(1.0, 0.22, 0.04, 0.95), Color(0.35, 0.1, 0.05, 0.85), Color(0.12, 0.1, 0.1, 0.0)])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.35
	emit(pos, 28, 0.9, _quad(false), pm)
	var core := _pm(Vector3.UP, 180.0, Vector2(0.5, size * 1.5), Vector3.ZERO, Vector2(size * 1.6, size * 2.4))
	core.scale_curve = _curve([Vector2(0, 0.6), Vector2(0.3, 1.0), Vector2(1, 0.3)])
	core.color_ramp = _ramp([Color(3.0, 2.2, 1.0, 1.0), Color(1.6, 0.6, 0.1, 0.0)])
	emit(pos, 6, 0.22, _quad(true), core)

static func smoke(pos: Vector3, size: float, amount := 14, life := 2.6, dark := 0.45) -> void:
	var pm := _pm(Vector3.UP, 70.0, Vector2(size * 0.4, size * 1.2), Vector3(0, size * 0.9, 0), Vector2(size * 0.9, size * 1.7))
	pm.damping_min = 1.5
	pm.damping_max = 2.5
	pm.scale_curve = _curve([Vector2(0, 0.35), Vector2(0.4, 1.0), Vector2(1, 1.4)])
	var c := Color(dark, dark, dark * 1.02)
	pm.color_ramp = _ramp([Color(c, 0.0), Color(c, 0.9), Color(c.lightened(0.15), 0.7), Color(c.lightened(0.35), 0.0)])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.45
	pm.scale_curve = _curve([Vector2(0, 0.5), Vector2(0.3, 1.2), Vector2(1, 2.0)])
	emit(pos, amount, life, _quad(false, true), pm, true, 0.8)


static func sparks(pos: Vector3, normal: Vector3, amount := 24, speed := 14.0) -> void:
	var pm := _pm(normal, 75.0, Vector2(speed * 0.4, speed), Vector3(0, -30, 0), Vector2(0.6, 1.2))
	pm.particle_flag_align_y = true
	pm.color_ramp = _ramp([Color(1, 1, 0.8, 1), Color(1, 0.7, 0.2, 1), Color(1, 0.4, 0.1, 0)])
	emit(pos, amount, 0.5, _streak_mesh(), pm)


static func dust(pos: Vector3, size: float, color: Color, amount := 10) -> void:
	var pm := _pm(Vector3.UP, 85.0, Vector2(size * 0.8, size * 2.0), Vector3(0, -1.5, 0), Vector2(size * 0.6, size * 1.2))
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.scale_curve = _curve([Vector2(0, 0.5), Vector2(1, 1.3)])
	pm.color_ramp = _ramp([Color(color, 0.55), Color(color.lightened(0.2), 0.25), Color(color.lightened(0.3), 0.0)])
	emit(pos, amount, 1.2, _quad(false, true), pm)


## Material chips flying out of a break: "splinter" (wood), "page" (paper), "shard" (plastic).
static func chips(pos: Vector3, kind: String, color: Color, amount := 16, speed := 9.0) -> void:
	var pm := _pm(Vector3.UP, 120.0, Vector2(speed * 0.4, speed), Vector3(0, -22, 0), Vector2(0.7, 1.3))
	pm.angular_velocity_min = -720.0
	pm.angular_velocity_max = 720.0
	pm.particle_flag_rotate_y = true
	pm.color = color
	pm.scale_curve = _curve([Vector2(0, 1), Vector2(0.8, 1), Vector2(1, 0)])
	if kind == "page":
		pm.gravity = Vector3(0, -4, 0)   # paper flutters down slowly
		pm.damping_min = 3.0
		pm.damping_max = 6.0
		pm.color = Color(0.97, 0.95, 0.88)
		pm.turbulence_enabled = true
		pm.turbulence_noise_strength = 2.0
		pm.turbulence_influence_min = 0.1
		pm.turbulence_influence_max = 0.3
	emit(pos, amount, 2.6 if kind == "page" else 1.4, _chip(kind), pm)


## Continuous emitters (attach to a damaged toy or leave on a wreck). Caller frees them.
static func smoke_trail(parent: Node3D, offset: Vector3, size: float, dark := 0.25) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless":
		return null
	var pm := _pm(Vector3.UP, 20.0, Vector2(size * 0.8, size * 1.6), Vector3(0, size * 1.2, 0), Vector2(size * 0.7, size * 1.3))
	pm.damping_min = 0.5
	pm.damping_max = 1.0
	pm.scale_curve = _curve([Vector2(0, 0.3), Vector2(1, 1.6)])
	var c := Color(dark, dark, dark)
	pm.color_ramp = _ramp([Color(c, 0.0), Color(c, 0.55), Color(c.lightened(0.3), 0.0)])
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 2.2
	p.process_material = pm
	p.draw_pass_1 = _quad(false, true)
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 40, 40))
	p.position = offset
	parent.add_child(p)
	return p


static func fire(parent: Node3D, offset: Vector3, size: float) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless":
		return null
	var pm := _pm(Vector3.UP, 25.0, Vector2(size * 0.8, size * 2.0), Vector3(0, size * 2.5, 0), Vector2(size * 0.6, size * 1.1))
	pm.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.1)])
	pm.color_ramp = _ramp([Color(1, 0.95, 0.6, 0.9), Color(1, 0.55, 0.15, 0.8), Color(0.8, 0.2, 0.05, 0.0)])
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.4
	var p := GPUParticles3D.new()
	p.amount = 20
	p.lifetime = 0.6
	p.process_material = pm
	p.draw_pass_1 = _quad(true)
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = offset
	parent.add_child(p)
	return p
