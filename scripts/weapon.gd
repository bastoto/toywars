extends Node3D

@export var damage := 10
@export var fire_rate := 0.12
@export var clip_size := 15
@export var reserve_clips := 2
@export var max_range := 200.0
@export var muzzle_flash_duration := 0.08
@export var reload_duration := 1.0
@export var tracer_lifetime := 0.08
@export var impact_lifetime := 0.18
@export var spread_angle := 0.005
@export var recoil_pitch_kick := 0.09
@export var recoil_yaw_jitter := 0.025
@export var recoil_pushback := 0.04
@export var recoil_recover := 9.0

var ammo: int
var reserve_ammo: int
var player: CharacterBody3D
var camera: Camera3D

var _cooldown := 0.0
var _flash_timer := 0.0
var _reloading := false
var _rest_position: Vector3
var _rest_rotation: Vector3
var _recoil_rot: Vector3 = Vector3.ZERO
var _recoil_pos: Vector3 = Vector3.ZERO

const FIRE_SOUND := preload("res://assets/kenney_impact-sounds/Audio/impactPunch_heavy_000.ogg")
const RELOAD_SOUND := preload("res://assets/kenney_interface-sounds/Audio/click_002.ogg")
const IMPACT_SOUND := preload("res://assets/kenney_impact-sounds/Audio/impactPlate_light_000.ogg")

const BULLET_HOLE_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, blend_mix, cull_disabled;

uniform float life : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 uv_c = UV - vec2(0.5);
	float dist = length(uv_c);
	if (dist > 0.5) { discard; }

	float hole_mask = 1.0 - smoothstep(0.08, 0.16, dist);
	float ring_mask = (1.0 - smoothstep(0.30, 0.42, dist)) - (1.0 - smoothstep(0.16, 0.22, dist));
	ring_mask = max(0.0, ring_mask);
	float burn_mask = 1.0 - smoothstep(0.22, 0.42, dist);

	vec3 hole_color = vec3(0.015, 0.012, 0.012);
	vec3 burn_color = vec3(0.13, 0.07, 0.04);
	vec3 crack_color = vec3(0.05, 0.04, 0.03);

	vec3 col = mix(burn_color, hole_color, hole_mask);
	col = mix(col, crack_color, ring_mask * 0.6);

	float alpha = max(burn_mask, ring_mask);
	ALBEDO = col;
	ALPHA = alpha * life;
}
"""

static var _bullet_hole_shader: Shader

@onready var muzzle: Node3D = $Muzzle
@onready var flash: MeshInstance3D = $Muzzle/Flash
@onready var fire_player: AudioStreamPlayer = $FirePlayer
@onready var reload_player: AudioStreamPlayer = $ReloadPlayer


func _ready() -> void:
	ammo = clip_size
	reserve_ammo = clip_size * reserve_clips
	flash.visible = false
	_rest_position = position
	_rest_rotation = rotation
	fire_player.stream = FIRE_SOUND
	reload_player.stream = RELOAD_SOUND


func setup(p_player: CharacterBody3D, p_camera: Camera3D) -> void:
	player = p_player
	camera = p_camera


func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			flash.visible = false

	if not _reloading:
		_recoil_rot = _recoil_rot.lerp(Vector3.ZERO, delta * recoil_recover)
		_recoil_pos = _recoil_pos.lerp(Vector3.ZERO, delta * (recoil_recover + 2.0))
		rotation = _rest_rotation + _recoil_rot
		position = _rest_position + _recoil_pos

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if _reloading:
		return
	if player and "dead" in player and player.dead:
		return

	if Input.is_action_pressed("fire") and _cooldown <= 0.0 and ammo > 0:
		_fire()
	elif Input.is_action_just_pressed("reload"):
		_start_reload()


func _fire() -> void:
	_cooldown = fire_rate
	ammo -= 1
	_show_muzzle_flash()
	fire_player.pitch_scale = randf_range(0.92, 1.08)
	fire_player.play()

	var space := camera.get_world_3d().direct_space_state
	var from := camera.global_position
	var cam_basis := camera.global_transform.basis
	var dir := -cam_basis.z
	# Slight imperfect aim
	dir = dir.rotated(cam_basis.x, randf_range(-spread_angle, spread_angle))
	dir = dir.rotated(cam_basis.y, randf_range(-spread_angle, spread_angle))
	var to := from + dir * max_range
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [player.get_rid()]

	var result := space.intersect_ray(query)
	var hit_point := to
	if result and result.has("collider"):
		hit_point = result.position
		var hit_normal: Vector3 = result.get("normal", -dir)
		var target = result.collider
		if target.has_method("take_damage"):
			target.take_damage(damage)
		_spawn_impact(hit_point, hit_normal)

	_spawn_tracer(muzzle.global_position, hit_point)

	# Kick the gun back and up; horizontal jitter for repeated fire
	_recoil_rot.x += recoil_pitch_kick
	_recoil_rot.y += randf_range(-recoil_yaw_jitter, recoil_yaw_jitter)
	_recoil_pos.z += recoil_pushback


func _start_reload() -> void:
	if _reloading or ammo == clip_size or reserve_ammo == 0:
		return
	_reloading = true
	reload_player.play()

	var tilt_down := Vector3(_rest_rotation.x - PI / 3.0, _rest_rotation.y, _rest_rotation.z)
	var drop_pos := _rest_position + Vector3(0, -0.18, 0.08)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "rotation", tilt_down, reload_duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position", drop_pos, reload_duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(self, "rotation", _rest_rotation, reload_duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "position", _rest_position, reload_duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	await tween.finished

	var needed := clip_size - ammo
	var taken := mini(needed, reserve_ammo)
	ammo += taken
	reserve_ammo -= taken
	_reloading = false


func _show_muzzle_flash() -> void:
	flash.visible = true
	flash.scale = Vector3.ONE * randf_range(0.9, 1.4)
	flash.rotation.z = randf() * TAU
	_flash_timer = muzzle_flash_duration


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var distance := from.distance_to(to)
	if distance < 0.5:
		return

	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.05, 0.05, distance)

	var tracer := MeshInstance3D.new()
	tracer.mesh = box_mesh

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.85, 0.35, 1)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.85, 0.35)
	mat.emission_energy_multiplier = 6.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tracer.material_override = mat

	get_tree().current_scene.add_child(tracer)
	tracer.global_position = (from + to) * 0.5

	var dir := (to - from).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.99:
		up = Vector3.RIGHT
	tracer.look_at(to, up)

	var tween := tracer.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, tracer_lifetime)
	tween.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, tracer_lifetime)
	tween.tween_callback(tracer.queue_free)


func _spawn_impact(hit_position: Vector3, hit_normal: Vector3) -> void:
	var spawn_pos := hit_position + hit_normal * 0.08

	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	sphere.radial_segments = 14
	sphere.rings = 7

	var impact := MeshInstance3D.new()
	impact.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.45, 0.12, 1)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.55, 0.18)
	mat.emission_energy_multiplier = 5.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	impact.material_override = mat

	get_tree().current_scene.add_child(impact)
	impact.global_position = spawn_pos

	var tween := impact.create_tween()
	tween.set_parallel(true)
	tween.tween_property(impact, "scale", Vector3(2.0, 2.0, 2.0), impact_lifetime).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, impact_lifetime).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(impact.queue_free)

	_spawn_decal(hit_position, hit_normal)

	var audio := AudioStreamPlayer3D.new()
	audio.stream = IMPACT_SOUND
	audio.unit_size = 15.0
	audio.max_distance = 80.0
	audio.pitch_scale = randf_range(0.9, 1.1)
	get_tree().current_scene.add_child(audio)
	audio.global_position = hit_position
	audio.play()
	audio.finished.connect(audio.queue_free)


func _spawn_decal(hit_position: Vector3, hit_normal: Vector3) -> void:
	if _bullet_hole_shader == null:
		_bullet_hole_shader = Shader.new()
		_bullet_hole_shader.code = BULLET_HOLE_SHADER_CODE

	var plane := PlaneMesh.new()
	plane.size = Vector2(0.22, 0.22)

	var decal := MeshInstance3D.new()
	decal.mesh = plane

	var mat := ShaderMaterial.new()
	mat.shader = _bullet_hole_shader
	mat.set_shader_parameter("life", 1.0)
	decal.material_override = mat

	get_tree().current_scene.add_child(decal)
	decal.global_position = hit_position + hit_normal * 0.012

	var up := Vector3.UP
	if absf(hit_normal.dot(up)) > 0.99:
		up = Vector3.RIGHT
	decal.look_at(decal.global_position + hit_normal, up)
	decal.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	decal.rotate_object_local(Vector3.UP, randf() * TAU)

	var tween := decal.create_tween()
	tween.tween_interval(5.0)
	tween.tween_property(mat, "shader_parameter/life", 0.0, 1.2)
	tween.tween_callback(decal.queue_free)
