class_name MapBuilder
extends RefCounted
## Turns a map dictionary (see MapLibrary) into nodes: room shell, window light, environment, props.

const TEX := "res://assets/textures/"
const WALL_T := 4.0


static func v3(a: Variant, fallback := Vector3.ZERO) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	if a is Vector3:
		return a
	return fallback


## Builds everything under `parent`. Returns {spawns: [{team, xform}], toys: [{type, xform}], flags, hill, size}.
static func build(map: Dictionary, parent: Node3D) -> Dictionary:
	var room: Dictionary = map.get("room", {})
	var size := v3(room.get("size", [144, 92, 112]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map.get("name", "room"))
	_room(room, size, parent)
	MeshMerge.merge(parent.get_child(parent.get_child_count() - 1) as Node3D)
	_lighting(size, parent)
	var phys: Array = []
	var props := Node3D.new()
	props.name = "Props"
	parent.add_child(props)
	for p in map.get("props", []):
		var body := PropCatalog.build(str(p.get("type", "block")), p.get("params", {}), rng)
		body.position = v3(p.get("pos"))
		body.rotation.y = deg_to_rad(float(p.get("rot", 0.0)))
		MeshMerge.merge(body)
		_merge_bodies(body)
		props.add_child(body)
		_collect_props(body, phys)
	for i in phys.size():
		(phys[i] as PhysicsProp).prop_id = i # same order on every machine -> stable network ids
	var info := {"spawns": [], "toys": [], "flags": [], "hill": {}, "size": size, "props": phys}
	for s in map.get("spawns", []):
		info.spawns.append({"team": int(s.get("team", -1)), "xform": _xform(s)})
	for t in map.get("toys", []):
		info.toys.append({"type": str(t.get("type")), "xform": _xform(t)})
	for f in map.get("flags", []):
		info.flags.append({"team": int(f.get("team", 0)), "pos": v3(f.get("pos"))})
	var hill: Dictionary = map.get("hill", {})
	if not hill.is_empty():
		info.hill = {"pos": v3(hill.get("pos")), "radius": float(hill.get("radius", 10.0))}
	return info


static func _merge_bodies(n: Node) -> void:
	for c in n.get_children():
		if c is PhysicsProp:
			MeshMerge.merge(c as Node3D)
		_merge_bodies(c)
	if n is PhysicsProp and n.get_parent() == null:
		MeshMerge.merge(n as Node3D)


static func _collect_props(n: Node, out: Array) -> void:
	if n is PhysicsProp:
		out.append(n)
	for c in n.get_children():
		_collect_props(c, out)


static func _xform(d: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(d.get("rot", 0.0)))), v3(d.get("pos")))


static func _static_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, r := 0.2, cast := true) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = pos
	parent.add_child(b)
	var mi := MeshGen.rbox(size, r, mat, Vector3.ZERO, b)
	if not cast:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	return b


static func _room(room: Dictionary, size: Vector3, parent: Node3D) -> void:
	var shell := Node3D.new()
	shell.name = "Room"
	parent.add_child(shell)
	var w := size.x
	var h := size.y
	var d := size.z
	var hw := w * 0.5
	var hd := d * 0.5
	# floor
	var floor_mat := Mats.textured(TEX + "laminate_floor_02/albedo.jpg", TEX + "laminate_floor_02/normal.jpg", TEX + "laminate_floor_02/rough.jpg", 0.022)
	_static_box(shell, Vector3(w + WALL_T * 2, 4, d + WALL_T * 2), Vector3(0, -2, 0), floor_mat, 0.1)
	# wallpaper
	var wp := ShaderMaterial.new()
	wp.shader = load("res://src/map/wallpaper.gdshader")
	var cols: Array = room.get("wallpaper", ["#9ecbee", "#b3dbf5"])
	wp.set_shader_parameter("color_a", Color(str(cols[0])))
	wp.set_shader_parameter("color_b", Color(str(cols[1])))
	if ResourceLoader.exists(TEX + "painted_plaster_wall/normal.jpg"):
		wp.set_shader_parameter("plaster_normal", load(TEX + "painted_plaster_wall/normal.jpg"))
	var t := WALL_T
	# south, west, east walls (full)
	_static_box(shell, Vector3(w + t * 2, h, t), Vector3(0, h * 0.5, hd + t * 0.5), wp, 0.05)
	_static_box(shell, Vector3(t, h, d), Vector3(-hw - t * 0.5, h * 0.5, 0), wp, 0.05)
	_static_box(shell, Vector3(t, h, d), Vector3(hw + t * 0.5, h * 0.5, 0), wp, 0.05)
	# north wall with a window opening
	var win_w := 46.0
	var win_x := 4.0
	var sill := 32.0
	var win_top := 74.0
	var zN := -hd - t * 0.5
	var left_w := (win_x - win_w * 0.5) - (-hw - t)
	var right_w := (hw + t) - (win_x + win_w * 0.5)
	_static_box(shell, Vector3(left_w, h, t), Vector3(-hw - t + left_w * 0.5, h * 0.5, zN), wp, 0.05)
	_static_box(shell, Vector3(right_w, h, t), Vector3(hw + t - right_w * 0.5, h * 0.5, zN), wp, 0.05)
	_static_box(shell, Vector3(win_w, sill, t), Vector3(win_x, sill * 0.5, zN), wp, 0.05)
	_static_box(shell, Vector3(win_w, h - win_top, t), Vector3(win_x, (h + win_top) * 0.5, zN), wp, 0.05)
	# window frame, sill ledge, mullions
	var white := Mats.plastic(Color(0.98, 0.98, 0.96), 0.45)
	_static_box(shell, Vector3(win_w + 6, 1.6, 7), Vector3(win_x, sill + 0.8, -hd + 1.0), white, 0.5)
	for fx in [-1.0, 1.0]:
		_static_box(shell, Vector3(2.0, win_top - sill, 2.0), Vector3(win_x + fx * (win_w * 0.5 - 1.0), (sill + win_top) * 0.5, -hd - 1.0), white, 0.5)
	_static_box(shell, Vector3(win_w, 2.0, 2.0), Vector3(win_x, win_top - 1.0, -hd - 1.0), white, 0.5)
	MeshGen.rbox(Vector3(1.4, win_top - sill, 1.4), 0.4, white, Vector3(win_x, (sill + win_top) * 0.5, -hd - 2.0), shell)
	MeshGen.rbox(Vector3(win_w, 1.4, 1.4), 0.4, white, Vector3(win_x, (sill + win_top) * 0.5, -hd - 2.0), shell)
	# curtains (soft fabric, no collision)
	var curtain := Mats.textured(TEX + "denim_fabric/albedo.jpg", TEX + "denim_fabric/normal.jpg", TEX + "denim_fabric/rough.jpg", 0.06, Color(1.0, 0.75, 0.55))
	for fx in [-1.0, 1.0]:
		var c := MeshGen.rbox(Vector3(9, win_top - sill + 18, 2.4), 1.0, curtain, Vector3(win_x + fx * (win_w * 0.5 + 6.0), (sill + win_top) * 0.5 + 6.0, -hd + 1.6), shell)
		c.scale = Vector3(1, 1, 1)
	MeshGen.cylinder(0.7, win_w + 34, Mats.metal(Color(0.85, 0.75, 0.5)), Vector3(win_x, win_top + 12, -hd + 1.8), shell).rotation.z = PI * 0.5
	# sky backdrop seen through the window
	var sky := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(240, 140)
	sky.mesh = quad
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://src/map/sky_backdrop.gdshader")
	sky.material_override = sky_mat
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.position = Vector3(win_x, sill + 20, -hd - 60)
	shell.add_child(sky)
	# ceiling
	_static_box(shell, Vector3(w + t * 2, t, d + t * 2), Vector3(0, h + t * 0.5, 0), Mats.matte(Color(0.97, 0.97, 0.95)), 0.05)
	# baseboards
	var base := Mats.plastic(Color(0.98, 0.97, 0.94), 0.5)
	MeshGen.rbox(Vector3(w, 3.5, 1.0), 0.3, base, Vector3(0, 1.75, hd - 0.5), shell)
	MeshGen.rbox(Vector3(1.0, 3.5, d), 0.3, base, Vector3(-hw + 0.5, 1.75, 0), shell)
	MeshGen.rbox(Vector3(1.0, 3.5, d), 0.3, base, Vector3(hw - 0.5, 1.75, 0), shell)
	MeshGen.rbox(Vector3(win_x - win_w * 0.5 + hw, 3.5, 1.0), 0.3, base, Vector3((-hw + win_x - win_w * 0.5) * 0.5, 1.75, -hd + 0.5), shell)
	MeshGen.rbox(Vector3(hw - win_x - win_w * 0.5, 3.5, 1.0), 0.3, base, Vector3((hw + win_x + win_w * 0.5) * 0.5, 1.75, -hd + 0.5), shell)
	MeshGen.rbox(Vector3(win_w, 3.5, 1.0), 0.3, base, Vector3(win_x, 1.75, -hd + 0.5), shell)
	# door (south wall, decorative)
	var door := Mats.plastic(Color(0.96, 0.95, 0.92), 0.5)
	MeshGen.rbox(Vector3(30, 72, 1.2), 0.4, door, Vector3(44, 36, hd - 0.4), shell)
	for py in [20.0, 52.0]:
		MeshGen.rbox(Vector3(22, 26, 0.6), 0.6, door, Vector3(44, py, hd - 1.1), shell)
	MeshGen.sphere(1.4, Mats.metal(Color(0.85, 0.75, 0.45)), Vector3(33, 36, hd - 1.8), shell, 12)
	# posters / frames on the walls
	_poster(shell, Vector3(-hw + 0.3, 56, 6), Vector3(0, PI * 0.5, 0), Vector2(26, 34), Color(1.0, 0.85, 0.3))
	_poster(shell, Vector3(-10, 58, hd - 0.3), Vector3(0, PI, 0), Vector2(30, 22), Color(0.4, 0.8, 0.5))


static func _poster(parent: Node3D, pos: Vector3, rot: Vector3, sz: Vector2, accent: Color) -> void:
	var frame := MeshGen.rbox(Vector3(sz.x + 2, sz.y + 2, 0.8), 0.3, Mats.plastic(Color(0.98, 0.98, 0.98), 0.4), pos, parent)
	frame.rotation = rot
	var inner := MeshGen.rbox(Vector3(sz.x, sz.y, 0.4), 0.1, Mats.matte(accent.lerp(Color.WHITE, 0.5)), Vector3.ZERO, frame)
	inner.position.z = 0.3
	MeshGen.sphere(sz.x * 0.22, Mats.matte(accent), Vector3(0, sz.y * 0.12, 0.45), frame, 16).scale = Vector3(1, 1, 0.05)
	MeshGen.rbox(Vector3(sz.x * 0.7, sz.y * 0.12, 0.2), 0.1, Mats.matte(accent.darkened(0.3)), Vector3(0, -sz.y * 0.3, 0.55), frame)


static func _lighting(size: Vector3, parent: Node3D) -> void:
	var q: int = Settings.quality
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	var dir := Vector3(0.28, -0.52, 0.81).normalized()
	sun.basis = Basis.looking_at(dir, Vector3.UP)
	sun.light_color = Color(1.0, 0.92, 0.78)
	sun.light_energy = 2.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 320.0
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 0.8
	sun.light_volumetric_fog_energy = 1.4
	parent.add_child(sun)

	# soft interior fill (no shadows): a big warm bounce from the floor and a cool one from the ceiling
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, size.y * 0.75, 6)
	fill.omni_range = size.x * 1.1
	fill.omni_attenuation = 0.6
	fill.light_energy = 0.55
	fill.light_color = Color(1.0, 0.94, 0.86)
	fill.light_specular = 0.15
	fill.shadow_enabled = false
	parent.add_child(fill)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.86, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.8, 0.88)
	env.ambient_light_energy = 0.75 if q >= 2 else 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	if q >= 1:
		env.ssao_enabled = true
		env.ssao_radius = 2.5
		env.ssao_intensity = 1.6
		env.ssao_power = 1.3
	if q >= 2:
		env.ssil_enabled = true
		env.ssil_radius = 8.0
		env.ssil_intensity = 0.8
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0025
		env.volumetric_fog_albedo = Color(1.0, 0.97, 0.92)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 260.0
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.ssr_enabled = false
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.6
		env.sdfgi_bounce_feedback = 0.6
		env.sdfgi_energy = 1.2
		env.sdfgi_normal_bias = 1.1
		env.sdfgi_probe_bias = 1.1
	we.environment = env
	parent.add_child(we)

	# Reflection probe so glossy plastic and the floor pick up the room.
	var probe := ReflectionProbe.new()
	probe.size = size + Vector3(2, 2, 2)
	probe.position = Vector3(0, size.y * 0.5, 0)
	probe.origin_offset = Vector3(0, -size.y * 0.3, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.7
	parent.add_child(probe)
