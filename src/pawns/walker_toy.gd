class_name WalkerToy
extends Toy
## Base for toys that walk (doll, teddy, robot): character movement like the trooper,
## with per-toy speed, jumps and a procedural walk cycle driven by _walk_phase.

@export var walk_speed := 8.0
@export var run_speed := 11.0
@export var jump_velocity := 10.0
@export var max_jumps := 1
@export var accel_ground := 60.0
@export var accel_air := 14.0
@export var step_height := 0.9

var _walk_phase := 0.0
var _jumps_left := 1
var _jump_was_down := false
var _was_on_floor := true
var _land_squash := 0.0
var _knock := Vector3.ZERO


func _simulate(delta: float) -> void:
	var on_floor := is_on_floor()
	if participant == null:
		# asleep: stand still, settle on the floor
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
		velocity.y = -1.0 if on_floor else velocity.y - gravity * delta
		velocity += _knock
		_knock = _knock.move_toward(Vector3.ZERO, 40.0 * delta)
		move_and_slide()
		push_props()
		return
	var wish := input.world_move()
	var speed := run_speed if input.sprint and input.move.y > 0.3 else walk_speed
	speed *= _speed_scale()
	var hv := Vector3(velocity.x, 0, velocity.z)
	hv = hv.move_toward(wish * speed, (accel_ground if on_floor else accel_air) * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	if on_floor:
		_jumps_left = max_jumps
	var jump_pressed := input.jump and not _jump_was_down
	_jump_was_down = input.jump
	if jump_pressed and (on_floor or _jumps_left > 0):
		velocity.y = jump_velocity
		if not on_floor:
			_on_air_jump()
		_jumps_left -= 1
	elif not on_floor:
		velocity.y -= gravity * delta * _gravity_scale()
	else:
		velocity.y = -1.0
	velocity += _knock
	_knock = _knock.move_toward(Vector3.ZERO, 40.0 * delta)
	rotation.y = input.aim_yaw
	move_and_slide()
	push_props()
	try_step_up(wish * speed, delta, step_height)
	process_ram(Vector3(velocity.x, 0, velocity.z).length())
	if global_position.y < -30.0:
		take_damage(9999.0, -1)
		return
	_abilities(delta)


func apply_knockback(v: Vector3) -> void:
	_knock += v * _knockback_scale()


## Overrides -------------------------------------------------------------------

func _abilities(_delta: float) -> void:
	pass


func _speed_scale() -> float:
	return 1.0


func _gravity_scale() -> float:
	return 1.0


func _knockback_scale() -> float:
	return 0.6


func _on_air_jump() -> void:
	Fx.burst(global_position + Vector3.UP * 0.5, Color(1, 1, 1), 0.6)


## Shared animation helpers -------------------------------------------------------

## Advances the walk cycle; returns (swing amount 0..1, on_floor, horizontal speed).
func walk_cycle(delta: float, cadence := 1.0) -> Vector3:
	var on_floor := grounded()
	var hv := Vector3(velocity.x, 0, velocity.z)
	var spd := hv.length()
	if on_floor:
		var before := _walk_phase
		_walk_phase += delta * (3.5 + spd * 1.0) * cadence
		if spd > 2.0 and int(before / PI) != int(_walk_phase / PI):
			Sfx.play_at("step", global_position, -8.0, 0.1, 50.0, false)
	if on_floor and not _was_on_floor:
		_land_squash = 1.0
	_was_on_floor = on_floor
	_land_squash = move_toward(_land_squash, 0.0, delta * 5.0)
	return Vector3(clampf(spd / maxf(walk_speed, 0.1), 0.0, 1.0), 1.0 if on_floor else 0.0, spd)


## A limb pivot: Node3D at `pos` under `parent`, with a capsule hanging down (length, radius).
static func limb(parent: Node3D, pos: Vector3, length: float, radius: float, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	MeshGen.capsule(radius, length + radius * 2.0, mat, Vector3(0, -length * 0.5, 0), pivot)
	return pivot
