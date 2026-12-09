extends Node3D
## Versus (objects on): a tap left running overflows and a slippery puddle spreads on the floor in front
## of the sink. Whoever runs into it skids on along their way (server: a knockback along the run, a
## squelch); it dries up a while after the tap is turned off. The tap owns it: {puddle: bool} in its state.

const RADIUS := 10.0
const SLIP := 16.0                  ## extra speed along the run when skidding in
const COOLDOWN := 1.4

var _disc: MeshInstance3D
var _area: Area3D
var _tween: Tween
var _cool := {}                     ## pawn instance id -> time it may skid again

static var _mesh: CylinderMesh
static var _mat: StandardMaterial3D


## A puddle node on the floor below `at` (world), child of `parent` (kept hidden until set_wet).
static func make(parent: Node3D, at: Vector3) -> Node3D:
	var p: Node3D = load("res://src/interact/objects/puddle.gd").new()
	p.name = "Puddle"
	parent.add_child(p)
	p.global_position = at
	p._build()
	return p


func _build() -> void:
	if _mesh == null:
		_mesh = CylinderMesh.new()
		_mesh.top_radius = 1.0
		_mesh.bottom_radius = 1.0
		_mesh.height = 0.06
		_mesh.radial_segments = 20
		_mesh.rings = 1
		_mat = StandardMaterial3D.new()
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.albedo_color = Color(0.3, 0.55, 0.85, 0.32)
		_mat.roughness = 0.04
		_mat.metallic = 0.35
		_mat.metallic_specular = 0.9
		_mat.rim_enabled = true
		_mat.rim = 0.6
	_disc = MeshInstance3D.new()
	_disc.mesh = _mesh
	_disc.material_override = _mat
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc.position = Vector3(0, 0.05, 0)
	_disc.visible = false
	add_child(_disc)


func set_wet(wet: bool, instant: bool) -> void:
	if _tween:
		_tween.kill()
	var to := Vector3(RADIUS, 1.0, RADIUS * 0.8) if wet else Vector3(0.1, 1.0, 0.1)
	if wet:
		_disc.visible = true
	if instant or not is_inside_tree():
		_disc.scale = to
		_disc.visible = wet
	else:
		if wet:
			_disc.scale = Vector3(0.1, 1.0, 0.1)
		_tween = create_tween()
		_tween.tween_property(_disc, "scale", to, 2.5 if wet else 4.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if not wet:
			_tween.tween_callback(func() -> void: _disc.visible = false)
	_set_area(wet and Game.is_authority())


func _set_area(on: bool) -> void:
	if on and _area == null and is_inside_tree():
		_area = Area3D.new()
		_area.collision_layer = 0
		_area.collision_mask = Layers.PAWNS
		_area.monitorable = false
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = RADIUS * 0.9
		sh.height = 3.0
		cs.shape = sh
		cs.position = Vector3(0, 1.5, 0)
		_area.add_child(cs)
		add_child(_area)
		_area.body_entered.connect(_on_enter)
	elif not on and _area:
		_area.queue_free()
		_area = null


## Server: a pawn running into the puddle skids on along its run.
func _on_enter(body: Node) -> void:
	var pw := body as Pawn
	if pw == null or not pw.alive:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var key := pw.get_instance_id()
	if now < float(_cool.get(key, 0.0)):
		return
	var hv := Vector3(pw.velocity.x, 0, pw.velocity.z)
	if hv.length() < 3.0 or not pw.is_on_floor():
		return
	_cool[key] = now + COOLDOWN
	pw.apply_knockback(hv.normalized() * SLIP + Vector3.UP * 2.5)
	Sfx.play_at("puddle_slip", pw.global_position, 0.0)
