class_name CameraRig
extends Node3D
## One per local player. First-person or third-person view of the participant's current pawn.

var participant: Participant
var local_index := 0
var camera: Camera3D
var base_fov := 72.0
## Dev/cinematics: when enabled the camera sits at override_xform.
var override_enabled := false
var override_xform := Transform3D()

var _dist := 4.0
var _shake := 0.0
var _pivot := Vector3.ZERO
var _have_pivot := false
var _fps_blend := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.fov = base_fov
	camera.near = 0.05
	camera.far = 900.0
	camera.cull_mask = Layers.camera_mask(local_index)
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.current = true


func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.2)


func _process(delta: float) -> void:
	if override_enabled:
		camera.global_transform = override_xform
		return
	if participant == null or participant.controller == null:
		return
	var yaw := participant.controller.aim_yaw
	var pitch := participant.controller.aim_pitch
	var p := participant.pawn
	if p == null or not is_instance_valid(p):
		p = participant.trooper if participant.trooper and is_instance_valid(participant.trooper) else null
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var fps := participant.camera_fps and p != null and p.alive
	if p == null:
		if not _have_pivot:
			return
		_place_tps(b, _pivot, 6.0, 0.0, delta)
	elif fps:
		var xf := p.get_global_transform_interpolated()
		camera.global_transform = Transform3D(b, xf * p.fps_anchor)
		p.set_hidden_for_local(local_index)
		_pivot = xf.origin + p.tps_pivot
		_have_pivot = true
		_dist = 0.5
	else:
		p.set_hidden_for_local(-1)
		var xf := p.get_global_transform_interpolated()
		var target_pivot := xf.origin + p.tps_pivot
		_pivot = target_pivot
		_have_pivot = true
		var dist := p.tps_distance if p.alive else p.tps_distance + 2.5
		_place_tps(b, _pivot, dist, p.tps_shoulder, delta)
	# FOV kick when moving fast (vehicles)
	var fov := base_fov
	if p and p.alive:
		var spd := p.velocity.length()
		fov += clampf((spd - 12.0) * 0.35, 0.0, 14.0)
	camera.fov = lerpf(camera.fov, fov, 1.0 - exp(-4.0 * delta))
	if _shake > 0.0:
		_shake = move_toward(_shake, 0.0, delta * 2.2)
		var s := _shake * _shake
		camera.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.25 * s
		camera.rotate_object_local(Vector3.FORWARD, randf_range(-1, 1) * 0.04 * s)


func _place_tps(b: Basis, pivot: Vector3, want_dist: float, shoulder: float, delta: float) -> void:
	var dir := b * Vector3(shoulder / maxf(want_dist, 0.01), 0.0, 1.0)
	dir = dir.normalized()
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pivot, pivot + dir * (want_dist + 0.4), Layers.SOLID)
	var hit := space.intersect_ray(q)
	var allowed := want_dist
	if not hit.is_empty():
		allowed = maxf(0.4, pivot.distance_to(hit.position) - 0.4)
	if allowed < _dist:
		_dist = allowed
	else:
		_dist = lerpf(_dist, allowed, 1.0 - exp(-5.0 * delta))
	camera.global_transform = Transform3D(b, pivot + dir * _dist)
