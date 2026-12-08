class_name FighterTrail
extends MeshInstance3D
## Fading ribbon swept by a blade or claw: feed it (base, tip) world points every render frame while
## striking; it draws a triangle strip whose alpha fades with age. One ImmediateMesh per toy, rebuilt
## only while samples are alive (so an idle toy costs nothing). Local cosmetic, never replicated.

const LIFE := 0.15

var _pts: Array = []        ## [base, tip, age]
var _im := ImmediateMesh.new()
var _mat: StandardMaterial3D
var _was_drawing := false


func _init(color: Color) -> void:
	mesh = _im
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = Mats.fx(color, true)
	_mat.vertex_color_use_as_albedo = true
	material_override = _mat
	set_meta("no_skin", true)
	visible = false


func add(base: Vector3, tip: Vector3) -> void:
	_pts.push_back([base, tip, 0.0])
	if _pts.size() > 24:
		_pts.pop_front()


func clear() -> void:
	_pts.clear()


func tick(dt: float) -> void:
	for p in _pts:
		p[2] += dt
	while not _pts.is_empty() and float(_pts[0][2]) > LIFE:
		_pts.pop_front()
	if _pts.size() < 2:
		if _was_drawing:
			_im.clear_surfaces()
			_was_drawing = false
		visible = false
		return
	visible = true
	_was_drawing = true
	global_transform = Transform3D.IDENTITY
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p in _pts:
		var a := clampf(1.0 - float(p[2]) / LIFE, 0.0, 1.0)
		var base: Vector3 = p[0]
		var tip: Vector3 = p[1]
		_im.surface_set_color(Color(1, 1, 1, 0.0))
		_im.surface_add_vertex(base.lerp(tip, 0.35))
		_im.surface_set_color(Color(1, 1, 1, a * a))
		_im.surface_add_vertex(tip)
	_im.surface_end()
