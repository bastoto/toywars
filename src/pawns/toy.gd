class_name Toy
extends Pawn
## Base for every possessable toy. Asleep (dim eyes, floating "z") until a trooper jumps in.

@export var eject_height := 3.0
@export var ram_damage_scale := 0.0     ## > 0: hitting enemies at speed hurts them
@export var ram_min_speed := 10.0
## Looping engine sound (sfx name) and the speed that maps to full pitch.
@export var engine_sound := ""
@export var engine_top_speed := 25.0

var _engine: AudioStreamPlayer3D

var awake := false
var _eye_mats: Array[StandardMaterial3D] = []
var _team_mats: Array[StandardMaterial3D] = []
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _zzz: Label3D
var _zzz_t := 0.0
var _ram_cd := {}
var base_color := Color(0.6, 0.6, 0.6)


func _init() -> void:
	is_toy = true


func _ready() -> void:
	super._ready()
	_ring_mat = Mats.fx(Color(1, 1, 1, 0.55))
	_ring = MeshGen.torus(possess_radius * 0.55, possess_radius * 0.62, _ring_mat, Vector3(0, 0.15, 0), self)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_zzz = Label3D.new()
	_zzz.text = "z Z"
	_zzz.font_size = 96
	_zzz.pixel_size = 0.012
	_zzz.outline_size = 18
	_zzz.modulate = Color(1, 1, 1, 0.9)
	_zzz.outline_modulate = Color(0.2, 0.25, 0.45, 0.8)
	_zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_zzz.no_depth_test = false
	_zzz.position = Vector3(0, eject_height + 0.8, 0)
	var f := UiTheme.font()
	if f:
		_zzz.font = f
	add_child(_zzz)
	_update_awake()
	if engine_sound != "" and DisplayServer.get_name() != "headless":
		var list := Sfx.streams_for(engine_sound)
		if not list.is_empty():
			_engine = AudioStreamPlayer3D.new()
			_engine.stream = list[0]
			_engine.bus = "SFX"
			_engine.unit_size = 10.0
			_engine.max_distance = 90.0
			_engine.volume_db = -60.0
			_engine.position.y = 1.0
			add_child(_engine)
			_engine.play()


## Eye/headlight material (glows in team colour when possessed).
func eye_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.15, 0.15, 0.18)
	m.roughness = 0.2
	m.metallic_specular = 0.9
	_eye_mats.append(m)
	return m


## Accent material recoloured with the controlling team (stripes, flags).
func team_material(rough := 0.35) -> StandardMaterial3D:
	var m := Mats.plastic(Color(0.85, 0.85, 0.85), rough, true)
	_team_mats.append(m)
	register_flash_material(m)
	return m


## Main body material that flashes when hit.
func body_material(c: Color, rough := 0.35) -> StandardMaterial3D:
	var m := Mats.plastic(c, rough, true)
	register_flash_material(m)
	return m


func _on_control_changed() -> void:
	_update_awake()


func _update_awake() -> void:
	awake = participant != null
	var c := tint_color if awake else Color(0.85, 0.85, 0.85)
	for m in _team_mats:
		m.albedo_color = c
	for m in _eye_mats:
		m.emission_enabled = awake
		m.emission = tint_color
		m.emission_energy_multiplier = 3.0
		m.albedo_color = tint_color if awake else Color(0.15, 0.15, 0.18)
	if _ring:
		_ring.visible = awake
		_ring_mat.albedo_color = Color(tint_color, 0.55)
	if _zzz:
		_zzz.visible = not awake and alive


func _apply_tint() -> void:
	_update_awake()


func _update_flash() -> void:
	super._update_flash()
	if _flash_time <= 0.0:
		_update_awake()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _engine:
		var spd := velocity.length()
		var target_db := -10.0 + clampf(spd / engine_top_speed, 0.0, 1.0) * 6.0 if awake and alive else -60.0
		_engine.volume_db = lerpf(_engine.volume_db, target_db, 1.0 - exp(-6.0 * delta))
		_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.8 + clampf(spd / engine_top_speed, 0.0, 1.5) * 0.7, 1.0 - exp(-8.0 * delta))
	if _zzz and _zzz.visible:
		_zzz_t += delta
		_zzz.position.y = eject_height + 0.8 + sin(_zzz_t * 2.0) * 0.25
		_zzz.modulate.a = 0.6 + 0.3 * sin(_zzz_t * 3.0)
	for k in _ram_cd.keys():
		_ram_cd[k] -= delta
		if _ram_cd[k] <= 0.0:
			_ram_cd.erase(k)


## Call after move_and_slide(): damages enemies we drove into.
func process_ram(speed: float) -> void:
	if ram_damage_scale <= 0.0 or speed < ram_min_speed or participant == null:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var other := c.get_collider()
		if other is Pawn and other != self and not _ram_cd.has(other):
			var v := other as Pawn
			var dmg := (speed - ram_min_speed * 0.5) * ram_damage_scale
			if Combat.deal(v, dmg, participant.id, c.get_position(), velocity.normalized() * speed * 0.6 + Vector3.UP * 6.0):
				_ram_cd[other] = 0.6
				Fx.impact(c.get_position(), c.get_normal(), true)
				Sfx.play_at("ram", c.get_position())


func eject_position() -> Vector3:
	var base := global_position + Vector3.UP * eject_height
	var space := get_world_3d().direct_space_state
	# prefer straight up; if blocked, try the sides
	for off in [Vector3.ZERO, global_basis.x * 4.0, -global_basis.x * 4.0, global_basis.z * 5.0]:
		var p: Vector3 = base + off
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.0, p + Vector3.UP * 1.8, Layers.WORLD)
		if space.intersect_ray(q).is_empty():
			return p
	return base


func _on_destroyed() -> void:
	collision_layer = 0
	collision_mask = 0
	if _zzz:
		_zzz.visible = false
	if _ring:
		_ring.visible = false
	Combat.explode(Game.match_node, global_position + Vector3.UP * 1.0, 6.0, 30.0, last_attacker_id, 10.0, 1.2)
	Sfx.play_at("toy_wreck", global_position)
	# cartoon wreck: parts pop off and tumble, then everything shrinks away
	var tw := create_tween()
	tw.set_parallel(true)
	var parts := model.get_children()
	for c in parts:
		if c is Node3D:
			var n := c as Node3D
			var dir := Vector3(randf_range(-1, 1), randf_range(0.6, 1.6), randf_range(-1, 1)).normalized()
			var dist := randf_range(2.0, 5.0)
			tw.tween_property(n, "position", n.position + dir * dist, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(n, "rotation", n.rotation + Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3)), 0.6)
			tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.4).set_delay(1.2)
	for m in _team_mats:
		m.albedo_color = Color(0.25, 0.22, 0.2)
	tw.chain().tween_callback(queue_free).set_delay(1.8)


func ammo_text() -> String:
	return ""
