class_name Debris
extends RefCounted
## Physical debris: chunks from broken props and parts flying off wrecked toys.
## Debris collides with the room and props but not with players, lives a few seconds,
## then shrinks away. A global budget keeps the count bounded (Switch-friendly).

const MAX_DEBRIS := 90
const LIFETIME := 7.0

static var _live: Array = []
static var _chunk_mats := {}
static var _phys_mat: PhysicsMaterial
static var _unit_chunk: Mesh


static func _root() -> Node3D:
	if DisplayServer.get_name() == "headless":
		return null
	var m := Game.match_node
	return m.fx_root if m else null


static func _track(b: RigidBody3D) -> void:
	_live = _live.filter(func(x: Variant) -> bool: return is_instance_valid(x))
	var cap := MAX_DEBRIS if Settings.quality >= 1 else 35 # low/Switch profile: fewer pieces
	while _live.size() >= cap:
		var old: Variant = _live.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()
	_live.append(b)


static func _chunk_mat(c: Color) -> Material:
	var key := c.to_html()
	if not _chunk_mats.has(key):
		_chunk_mats[key] = Mats.plastic(c, 0.6)
	return _chunk_mats[key]


## Breaks an object of `size` at `center`: physical chunks + material particles + dust.
static func shatter(center: Vector3, basis: Basis, size: Vector3, color: Color, kind: String, inherit_vel := Vector3.ZERO) -> void:
	var dust_col := color.lerp(Color(0.85, 0.82, 0.78), 0.5)
	var vol := size.x * size.y * size.z
	var big := clampf(pow(vol, 1.0 / 3.0), 1.0, 12.0)
	match kind:
		"paper":
			Particles.chips(center, "page", color, 22, 8.0)
			Particles.dust(center, big * 0.5, Color(0.95, 0.93, 0.88), 6)
		"rubber":
			Particles.chips(center, "shard", color, 14, 12.0)
			Particles.dust(center, big * 0.4, Color(1, 1, 1), 5)
		"plastic":
			Particles.chips(center, "shard", color, 18, 10.0)
			Particles.dust(center, big * 0.5, dust_col, 6)
		_:
			Particles.chips(center, "splinter", color.darkened(0.1), 20, 10.0)
			Particles.dust(center, big * 0.7, dust_col, 10)
	# physical chunks (not for paper/rubber, which just disintegrate)
	if kind == "paper" or kind == "rubber":
		return
	var n := clampi(int(big * 1.2), 3, 8)
	var piece := (size / 2.2).clamp(Vector3.ONE * 0.4, Vector3.ONE * 5.0)
	for i in n:
		var off := Vector3(randf_range(-0.5, 0.5) * size.x, randf_range(-0.5, 0.5) * size.y, randf_range(-0.5, 0.5) * size.z) * 0.6
		var s := piece * Vector3(randf_range(0.5, 1.0), randf_range(0.5, 1.0), randf_range(0.5, 1.0))
		# (speeds for gravity 26: the same hop as 3..8 units/s gave at 9.8)
		chunk(center + basis * off, basis, s, color, (off.normalized() + Vector3.UP * 0.8).normalized() * randf_range(4.8, 12.8) + inherit_vel * 0.5)


## One physical chunk (a box). Returns it (or null when effects are off).
static func chunk(pos: Vector3, basis: Basis, s: Vector3, color: Color, vel: Vector3, mesh: Mesh = null, mat: Material = null, life := LIFETIME) -> RigidBody3D:
	var root := _root()
	if root == null:
		return null
	var b := RigidBody3D.new()
	b.collision_layer = Layers.DEBRIS
	b.collision_mask = Layers.WORLD | Layers.PROPS
	b.mass = maxf(s.x * s.y * s.z * 0.006, 0.02)
	if _phys_mat == null:
		_phys_mat = PhysicsMaterial.new()
		_phys_mat.friction = 0.8
		_phys_mat.bounce = 0.25
	b.physics_material_override = _phys_mat
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = s.max(Vector3.ONE * 0.2)
	cs.shape = sh
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	if mesh:
		mi.mesh = mesh
		mi.material_override = mat
	else:
		# one shared unit chunk scaled per piece: random sizes used to create (and cache forever in
		# MeshGen) a new rounded-box mesh for every chunk -> unbounded memory growth during a match
		if _unit_chunk == null:
			_unit_chunk = MeshGen.rounded_box(Vector3.ONE, 0.15)
		mi.mesh = _unit_chunk
		mi.scale = s.max(Vector3.ONE * 0.2)
		mi.material_override = _chunk_mat(color)
	b.add_child(mi)
	root.add_child(b)
	b.global_transform = Transform3D(basis, pos)
	b.linear_velocity = vel
	b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	_track(b)
	var tw := b.create_tween()
	tw.tween_interval(life * randf_range(0.8, 1.2))
	tw.tween_property(mi, "scale", mi.scale * 0.01, 0.6)
	tw.tween_callback(b.queue_free)
	return b


static var _charred := {}


## Turns a visible mesh part into a physical piece of debris (used when toys are wrecked).
static var pieces := 0   ## dev: wreck pieces thrown this session (online checks)


static func mesh_piece(mi: MeshInstance3D, vel: Vector3, charred := true, life := LIFETIME) -> RigidBody3D:
	pieces += 1
	var root := _root()
	if root == null or mi.mesh == null:
		return null
	var xf := mi.global_transform
	var scl := xf.basis.get_scale()
	var aabb := mi.mesh.get_aabb()
	var size := (aabb.size * scl).max(Vector3.ONE * 0.25)
	var mat := mi.material_override
	if charred and mat is StandardMaterial3D:
		var key := mat.get_instance_id()
		if _charred.size() > 64:
			_charred.clear() # bounded cache (toys respawn with fresh materials)
		if not _charred.has(key):
			var dm: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
			dm.albedo_color = dm.albedo_color.darkened(0.72)
			dm.roughness = 0.9
			dm.clearcoat = 0.0
			dm.rim = 0.0
			dm.metallic_specular = 0.2
			# zero the amounts but keep the source's feature flags: the charred copy stays on the source's
			# shader variant (adding/removing features compiled a new variant at the first wreck)
			dm.emission_energy_multiplier = 0.0
			dm.backlight = Color.BLACK
			_charred[key] = dm
		mat = _charred[key]
	var b := chunk(xf * aabb.get_center(), xf.basis.orthonormalized(), size, Color.GRAY, vel, mi.mesh, mat, life)
	if b and b.get_child_count() > 1:
		var vis := b.get_child(1) as MeshInstance3D
		vis.position = -aabb.get_center() * scl
		vis.scale = scl
	return b


## Drops cached debris resources (called on quit).
static func clear_caches() -> void:
	_live.clear()
	_chunk_mats.clear()
	_charred.clear()
	_phys_mat = null
	_unit_chunk = null
