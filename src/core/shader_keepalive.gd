class_name ShaderKeepAlive
extends RefCounted
## Keeps one material of every shader variant seen on screen alive for the whole session.
##
## The engine frees a shader as soon as the last material using it is freed. On a scene change
## (menu -> match -> menu ...) every material that only lived in the old scene dies, so the same
## shaders were compiled again a moment later in the new scene: pipeline compilations every match,
## a hitch, and ~20 MB of GPU-driver heap growth per menu/match cycle. Holding one material per
## variant (a few dozen small objects) keeps the compiled shaders for the session.
## Settings scans the tree after every scene change; see docs/PERFORMANCE.md.

const MAX := 160
static var _keep := {}      ## shader key -> one material using it


static func scan(root: Node) -> void:
	if root == null or DisplayServer.get_name() == "headless":
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children(true):
			stack.append(c)
		if not (n is GeometryInstance3D):
			continue
		var g := n as GeometryInstance3D
		_add(g.material_override)
		_add(g.material_overlay)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh:
				for s in mi.mesh.get_surface_count():
					_add(mi.mesh.surface_get_material(s))
			for s in mi.get_surface_override_material_count():
				_add(mi.get_surface_override_material(s))
		elif n is GPUParticles3D:
			var mesh := (n as GPUParticles3D).draw_pass_1
			if mesh:
				for s in mesh.get_surface_count():
					_add(mesh.surface_get_material(s))


static func count() -> int:
	return _keep.size()


static func clear() -> void:
	_keep.clear()


static func _add(m: Material) -> void:
	if m == null or _keep.size() >= MAX:
		return
	var key := ""
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		key = "s%d" % (sm.shader.get_instance_id() if sm.shader else 0)
	elif m is BaseMaterial3D:
		key = "b" + std_key(m as BaseMaterial3D)
	if key != "" and not _keep.has(key):
		_keep[key] = m
	if m.next_pass:
		_add(m.next_pass)


## Approximate shader key of a BaseMaterial3D: the engine compiles one shader per distinct set of these
## flags (colours and amounts don't matter). Each distinct lit one costs ~35-45 MB of driver memory on
## High (SDFGI/TAA variants), ~10-15 MB on Medium/Low.
static func std_key(m: BaseMaterial3D) -> String:
	var tex := ""
	for slot in BaseMaterial3D.TEXTURE_MAX:
		tex += "1" if m.get_texture(slot) else "0"
	var feats := ""
	for f in BaseMaterial3D.FEATURE_MAX:
		feats += "1" if m.get_feature(f) else "0"
	var flags := ""
	for f in BaseMaterial3D.FLAG_MAX:
		flags += "1" if m.get_flag(f) else "0"
	return "t%d b%d c%d d%d s%d df%d sp%d bb%d tf%d px%d dfm%d %s %s %s" % [m.transparency, m.blend_mode, m.cull_mode, m.depth_draw_mode, m.shading_mode,
		m.diffuse_mode, m.specular_mode, m.billboard_mode, m.texture_filter, int(m.proximity_fade_enabled), m.distance_fade_mode, feats, flags, tex]
