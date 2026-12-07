extends CharacterBody3D

const WALK_SPEED := 5.5
const SPRINT_SPEED := 9.0
const JUMP_VELOCITY := 5.5
const MOUSE_SENSITIVITY := 0.0025
const PITCH_MIN := -PI / 2 + 0.05
const PITCH_MAX := PI / 2 - 0.05
const VEHICLE_SEARCH_RANGE := 4.5

@export var max_health := 100
var health: int
var dead := false

var nearby_vehicle: Node = null
var current_vehicle: Node = null

signal damaged(remaining: int)
signal healed(remaining: int)
signal died

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var weapon: Node3D = $Head/Camera3D/WeaponHolder/Weapon
@onready var collision_shape: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	health = max_health
	add_to_group("characters")
	_setup_weapon_model()
	weapon.setup(self, camera)
	camera.make_current()


func _setup_weapon_model() -> void:
	var path: String = GameConfig.weapon_path
	var scene: PackedScene = load(path)
	if scene == null:
		return
	var model: Node = scene.instantiate()
	model.name = "Model"
	if model is Node3D:
		(model as Node3D).scale = Vector3.ONE * 1.3
	weapon.add_child(model)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mouse"):
		Input.mouse_mode = (
			Input.MOUSE_MODE_VISIBLE
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			else Input.MOUSE_MODE_CAPTURED
		)
		return
	if current_vehicle:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		head.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
		head.rotation.x = clamp(head.rotation.x, PITCH_MIN, PITCH_MAX)


func _physics_process(delta: float) -> void:
	if dead:
		return

	if current_vehicle:
		# Bus is driving us; track its position so weapons / shots originate there
		if is_instance_valid(current_vehicle):
			global_position = current_vehicle.global_position
		return

	nearby_vehicle = _find_nearest_vehicle(VEHICLE_SEARCH_RANGE)
	if nearby_vehicle and Input.is_action_just_pressed("interact"):
		_enter_vehicle(nearby_vehicle)
		return

	if not is_on_floor():
		velocity += get_gravity() * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	var speed := SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction.length() > 0.01:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)

	move_and_slide()


func _find_nearest_vehicle(range_m: float) -> Node:
	var best: Node = null
	var best_dist := range_m
	for v in get_tree().get_nodes_in_group("vehicles"):
		if not is_instance_valid(v):
			continue
		var dist: float = global_position.distance_to(v.global_position)
		if dist < best_dist:
			best_dist = dist
			best = v
	return best


func _enter_vehicle(vehicle: Node) -> void:
	current_vehicle = vehicle
	visible = false
	collision_shape.disabled = true
	remove_from_group("characters")
	vehicle.set_driver(self)


func exit_vehicle(exit_pos: Vector3) -> void:
	global_position = exit_pos
	visible = true
	collision_shape.disabled = false
	add_to_group("characters")
	camera.make_current()
	current_vehicle = null


func take_damage(amount: int) -> void:
	if dead or current_vehicle:
		return
	health = maxi(0, health - amount)
	damaged.emit(health)
	if health == 0:
		dead = true
		died.emit()


func heal(amount: int) -> void:
	if dead:
		return
	health = mini(max_health, health + amount)
	healed.emit(health)


func add_ammo(amount: int) -> void:
	if weapon and "reserve_ammo" in weapon:
		weapon.reserve_ammo += amount


func respawn_at(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	health = max_health
	dead = false
	healed.emit(health)
