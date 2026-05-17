extends CharacterBody3D

@export var max_health := 100
@export var walk_speed := 4.0
@export var strafe_speed := 3.5
@export var damage := 10
@export var detection_range := 26.0
@export var attack_distance := 14.0
@export var back_off_distance := 7.0
@export var perception_interval := 0.35
@export var spread_angle := 0.014

var health: int
var dead := false
var target: Node3D = null
var wander_dir := Vector3.ZERO
var wander_timer := 0.0
var strafe_dir := 1.0
var strafe_timer := 0.0
var fire_cooldown := 0.0
var perception_timer := 0.0
var fire_rate: float = 0.6

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var model_holder: Node3D = $ModelHolder
@onready var weapon_holder: Node3D = $WeaponHolder
@onready var muzzle: Node3D = $WeaponHolder/Muzzle
@onready var forward_ray: RayCast3D = $ForwardRay
@onready var fire_player: AudioStreamPlayer3D = $FirePlayer

const FIRE_SOUND := preload("res://assets/kenney_impact-sounds/Audio/impactPunch_heavy_000.ogg")
const IMPACT_SOUND := preload("res://assets/kenney_impact-sounds/Audio/impactPlate_light_000.ogg")

signal died(bot)


func _ready() -> void:
	health = max_health
	add_to_group("characters")
	add_to_group("bots")
	fire_player.stream = FIRE_SOUND
	fire_rate = randf_range(0.45, 0.85)
	fire_cooldown = randf_range(0.6, 2.0)
	strafe_timer = randf_range(0.5, 2.0)
	perception_timer = randf_range(0.0, perception_interval)
	_setup_visuals()
	_pick_new_wander_dir()


func _setup_visuals() -> void:
	var char_path: String = GameConfig.CHARACTER_PATHS[randi() % GameConfig.CHARACTER_PATHS.size()]
	var char_scene: PackedScene = load(char_path)
	if char_scene:
		var inst: Node = char_scene.instantiate()
		model_holder.add_child(inst)

	var weap_path: String = GameConfig.WEAPON_PATHS[randi() % GameConfig.WEAPON_PATHS.size()]
	var weap_scene: PackedScene = load(weap_path)
	if weap_scene:
		var inst: Node = weap_scene.instantiate()
		if inst is Node3D:
			(inst as Node3D).scale = Vector3.ONE * 0.55
		weapon_holder.add_child(inst)


func _physics_process(delta: float) -> void:
	if dead:
		return

	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	perception_timer -= delta
	wander_timer -= delta
	strafe_timer -= delta

	if perception_timer <= 0.0:
		perception_timer = perception_interval
		_scan_for_target()

	if target and is_instance_valid(target) and _target_alive(target):
		_engage(delta)
	else:
		target = null
		_wander()

	if not is_on_floor():
		velocity += get_gravity() * delta

	move_and_slide()


func _target_alive(node: Node) -> bool:
	if "dead" in node:
		return not node.dead
	return true


func _scan_for_target() -> void:
	var best: Node3D = null
	var best_dist := detection_range
	for c in get_tree().get_nodes_in_group("characters"):
		if c == self or not is_instance_valid(c):
			continue
		if not _target_alive(c):
			continue
		var dist: float = global_position.distance_to(c.global_position)
		if dist > detection_range:
			continue
		if not _has_los(c):
			continue
		if dist < best_dist:
			best_dist = dist
			best = c
	target = best


func _has_los(other: Node3D) -> bool:
	# Multi-point check: bot must see both chest AND legs of the target.
	# Prevents shooting through short cover (crates, barrels) where only the head pokes over.
	return _ray_visible(other, Vector3.UP * 0.9) and _ray_visible(other, Vector3.UP * 0.1)


func _ray_visible(other: Node3D, target_offset: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 1.1
	var to := other.global_position + target_offset
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var result := space.intersect_ray(query)
	if result.is_empty():
		return true
	return result.collider == other


func _engage(delta: float) -> void:
	var target_pos: Vector3 = target.global_position
	var to_target: Vector3 = target_pos - global_position
	to_target.y = 0
	var dist := to_target.length()
	var dir := to_target.normalized() if dist > 0.01 else Vector3.ZERO

	if dist > attack_distance:
		velocity.x = dir.x * walk_speed
		velocity.z = dir.z * walk_speed
	elif dist < back_off_distance:
		velocity.x = -dir.x * walk_speed * 0.7
		velocity.z = -dir.z * walk_speed * 0.7
	else:
		if strafe_timer <= 0.0:
			strafe_dir = -strafe_dir
			strafe_timer = randf_range(0.9, 2.4)
		var perp := Vector3(-dir.z, 0.0, dir.x) * strafe_dir
		velocity.x = perp.x * strafe_speed
		velocity.z = perp.z * strafe_speed

	var look_pos := Vector3(target_pos.x, global_position.y, target_pos.z)
	if not global_position.is_equal_approx(look_pos):
		look_at(look_pos, Vector3.UP)

	if fire_cooldown <= 0.0 and dist <= attack_distance and _has_los(target):
		_fire()


func _wander() -> void:
	if wander_timer <= 0.0 or _forward_blocked():
		_pick_new_wander_dir()
	velocity.x = wander_dir.x * walk_speed * 0.65
	velocity.z = wander_dir.z * walk_speed * 0.65

	if wander_dir.length_squared() > 0.01:
		var look_pos := global_position + wander_dir
		if not global_position.is_equal_approx(look_pos):
			look_at(look_pos, Vector3.UP)


func _pick_new_wander_dir() -> void:
	var angle := randf() * TAU
	wander_dir = Vector3(cos(angle), 0, sin(angle))
	wander_timer = randf_range(1.8, 4.0)


func _forward_blocked() -> bool:
	if forward_ray == null:
		return false
	forward_ray.force_raycast_update()
	return forward_ray.is_colliding()


func _fire() -> void:
	fire_cooldown = fire_rate + randf_range(-0.08, 0.12)
	fire_player.pitch_scale = randf_range(0.9, 1.1)
	fire_player.play()

	var space := get_world_3d().direct_space_state
	var from := muzzle.global_position
	var aim_dir := (target.global_position + Vector3.UP * 0.9 - from).normalized()
	# Apply spread (bots are noticeably less accurate than the player)
	var right := aim_dir.cross(Vector3.UP).normalized()
	var local_up := right.cross(aim_dir).normalized()
	aim_dir = aim_dir.rotated(right, randf_range(-spread_angle, spread_angle))
	aim_dir = aim_dir.rotated(local_up, randf_range(-spread_angle, spread_angle))
	var to: Vector3 = from + aim_dir * 60.0

	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var result := space.intersect_ray(query)
	var hit_point := to
	if not result.is_empty():
		hit_point = result.position
		var hit_normal: Vector3 = result.get("normal", Vector3.UP)
		var hit_thing = result.collider
		if hit_thing.has_method("take_damage"):
			hit_thing.take_damage(damage)
		_spawn_impact(hit_point, hit_normal)

	_spawn_tracer(from, hit_point)


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3) -> void:
	var distance: float = from_pos.distance_to(to_pos)
	if distance < 0.5:
		return
	var box := BoxMesh.new()
	box.size = Vector3(0.04, 0.04, distance)
	var tracer := MeshInstance3D.new()
	tracer.mesh = box

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.35, 0.35, 1)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.35, 0.35)
	mat.emission_energy_multiplier = 5.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tracer.material_override = mat

	get_tree().current_scene.add_child(tracer)
	tracer.global_position = (from_pos + to_pos) * 0.5
	var dir := (to_pos - from_pos).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) > 0.99:
		up = Vector3.RIGHT
	tracer.look_at(to_pos, up)

	var tw := tracer.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.08)
	tw.parallel().tween_property(mat, "emission_energy_multiplier", 0.0, 0.08)
	tw.tween_callback(tracer.queue_free)


func _spawn_impact(hit_position: Vector3, hit_normal: Vector3) -> void:
	var spawn_pos := hit_position + hit_normal * 0.08
	var sphere := SphereMesh.new()
	sphere.radius = 0.1
	sphere.height = 0.2
	sphere.radial_segments = 10
	sphere.rings = 5
	var impact := MeshInstance3D.new()
	impact.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.35, 0.2, 1)
	mat.emission_enabled = true
	mat.emission = Color(1, 0.35, 0.2)
	mat.emission_energy_multiplier = 6.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	impact.material_override = mat

	get_tree().current_scene.add_child(impact)
	impact.global_position = spawn_pos

	var tw := impact.create_tween()
	tw.set_parallel(true)
	tw.tween_property(impact, "scale", Vector3(2, 2, 2), 0.18)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.18)
	tw.chain().tween_callback(impact.queue_free)

	var audio := AudioStreamPlayer3D.new()
	audio.stream = IMPACT_SOUND
	audio.unit_size = 15.0
	audio.max_distance = 60.0
	audio.pitch_scale = randf_range(0.9, 1.1)
	get_tree().current_scene.add_child(audio)
	audio.global_position = hit_position
	audio.play()
	audio.finished.connect(audio.queue_free)


func take_damage(amount: int) -> void:
	if dead:
		return
	health = maxi(0, health - amount)
	if health == 0:
		_die()


func is_dead() -> bool:
	return dead


func _die() -> void:
	dead = true
	collision_shape.disabled = true
	died.emit(self)
	queue_free()
