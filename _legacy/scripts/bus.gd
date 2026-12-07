extends CharacterBody3D

@export var max_forward_speed := 8.0
@export var max_reverse_speed := 3.5
@export var acceleration := 2.2
@export var braking := 4.5
@export var coast_decel := 1.2
@export var turn_speed := 0.8
@export var ram_damage := 9999
@export var entry_cooldown_seconds := 0.25

const MOUSE_SENSITIVITY := 0.0025
const PITCH_MIN := -PI / 2 + 0.15
const PITCH_MAX := PI / 4
const DEFAULT_PITCH := -0.78
const DEFAULT_YAW := 0.0

var driver: Node = null
var current_speed := 0.0
var camera_yaw := DEFAULT_YAW
var camera_pitch := DEFAULT_PITCH
var _entry_cooldown := 0.0

@onready var driver_seat: Node3D = $DriverSeat
@onready var driver_camera: Camera3D = $DriverSeat/Camera3D
@onready var exit_point: Node3D = $ExitPoint
@onready var engine_sound: AudioStreamPlayer3D = $EngineSound


func _ready() -> void:
	add_to_group("vehicles")
	driver_camera.current = false
	_apply_camera_rotation()


func set_driver(p: Node) -> void:
	driver = p
	camera_yaw = DEFAULT_YAW
	camera_pitch = DEFAULT_PITCH
	_apply_camera_rotation()
	driver_camera.make_current()
	_entry_cooldown = entry_cooldown_seconds
	if engine_sound and engine_sound.stream:
		engine_sound.play()


func unset_driver() -> void:
	driver = null
	if engine_sound:
		engine_sound.stop()


func get_exit_position() -> Vector3:
	return exit_point.global_position


func _unhandled_input(event: InputEvent) -> void:
	if driver == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_yaw -= event.relative.x * MOUSE_SENSITIVITY
		camera_pitch -= event.relative.y * MOUSE_SENSITIVITY
		camera_pitch = clampf(camera_pitch, PITCH_MIN, PITCH_MAX)
		_apply_camera_rotation()


func _apply_camera_rotation() -> void:
	driver_camera.rotation = Vector3(camera_pitch, camera_yaw, 0)


func _physics_process(delta: float) -> void:
	_entry_cooldown = maxf(0.0, _entry_cooldown - delta)

	if driver:
		_handle_driving(delta)
	else:
		current_speed = move_toward(current_speed, 0.0, coast_decel * delta)

	if not is_on_floor():
		velocity.y += get_gravity().y * delta
	else:
		velocity.y = 0.0

	var forward := -transform.basis.z
	velocity.x = forward.x * current_speed
	velocity.z = forward.z * current_speed

	if engine_sound and engine_sound.playing:
		var pitch_target: float = 0.7 + 0.6 * (absf(current_speed) / max_forward_speed)
		engine_sound.pitch_scale = clampf(pitch_target, 0.7, 1.3)

	move_and_slide()

	if absf(current_speed) > 1.0:
		_check_ram_kills()


func _handle_driving(delta: float) -> void:
	if _entry_cooldown > 0.0:
		return

	if Input.is_action_just_pressed("interact"):
		_exit_request()
		return

	var throttle := 0.0
	if Input.is_action_pressed("move_forward"):
		throttle += 1.0
	if Input.is_action_pressed("move_back"):
		throttle -= 1.0

	var target_speed := 0.0
	if throttle > 0.01:
		target_speed = max_forward_speed
	elif throttle < -0.01:
		target_speed = -max_reverse_speed

	var rate := acceleration
	if signf(target_speed) != signf(current_speed) and absf(current_speed) > 0.1:
		rate = braking
	elif absf(target_speed) < absf(current_speed):
		rate = braking
	current_speed = move_toward(current_speed, target_speed, rate * delta)

	var steer := 0.0
	if Input.is_action_pressed("move_left"):
		steer += 1.0
	if Input.is_action_pressed("move_right"):
		steer -= 1.0

	if absf(current_speed) > 0.2:
		var speed_factor: float = clampf(absf(current_speed) / max_forward_speed, 0.3, 1.0)
		var dir_factor: float = signf(current_speed)
		rotate_y(steer * turn_speed * delta * speed_factor * dir_factor)


func _exit_request() -> void:
	if driver and driver.has_method("exit_vehicle"):
		driver.exit_vehicle(exit_point.global_position)
		unset_driver()


func _check_ram_kills() -> void:
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		if col == null:
			continue
		var body = col.get_collider()
		if body == null or body == driver:
			continue
		if body.has_method("take_damage"):
			body.take_damage(ram_damage)


func take_damage(_amount: int) -> void:
	pass
