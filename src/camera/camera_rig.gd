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
var _vm: Viewmodel                  ## first-person rifle + hands (troopers)
var _tvm: ToyViewmodel              ## first-person arms / weapon / barrel of a possessed toy
var _pivot_y := 0.0                 ## smoothed third-person pivot height (step-ups, landings)
var _pivot_vy := 0.0
var _last_pawn: Pawn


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
		_update_viewmodel(null, false, 0.0, 0.0, delta)
		return
	if participant == null or participant.controller == null:
		return
	var yaw := participant.controller.aim_yaw
	var pitch := participant.controller.aim_pitch
	var p := participant.pawn
	if p == null or not is_instance_valid(p):
		p = participant.trooper if participant.trooper and is_instance_valid(participant.trooper) else null
	if p != _last_pawn and _last_pawn and is_instance_valid(_last_pawn):
		_last_pawn.set_hidden_for_local(-1) # left a toy we drove in first person: show it again
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var fps := participant.camera_fps and p != null and p.alive
	if p == null:
		if not _have_pivot:
			return
		_place_tps(b, _pivot, 6.0, 0.0, delta)
	elif fps:
		var xf := p.get_global_transform_interpolated()
		var eye := xf * p.fps_anchor
		if p is Trooper:
			# subtle stride bob + landing dip (no roll: keeps motion sickness away)
			eye += Basis(Vector3.UP, yaw) * (p as Trooper).camera_bob()
		camera.global_transform = Transform3D(b, eye)
		p.set_hidden_for_local(local_index)
		_pivot = xf.origin + p.tps_pivot
		_have_pivot = true
		_dist = 0.5
	else:
		p.set_hidden_for_local(-1)
		var xf := p.get_global_transform_interpolated()
		var target_pivot := xf.origin + p.tps_pivot
		# soften vertical pops (step-ups, landings) with a quick critically damped follow
		if p != _last_pawn or absf(target_pivot.y - _pivot_y) > 6.0:
			_pivot_y = target_pivot.y
			_pivot_vy = 0.0
		var w := 18.0
		var j0 := _pivot_y - target_pivot.y
		var j1 := _pivot_vy + j0 * w
		var e := exp(-w * delta)
		_pivot_y = e * (j0 + j1 * delta) + target_pivot.y
		_pivot_vy = e * (_pivot_vy - j1 * w * delta)
		target_pivot.y = _pivot_y
		_pivot = target_pivot
		_have_pivot = true
		var dist := p.tps_distance if p.alive else p.tps_distance + 2.5
		_place_tps(b, _pivot, dist, p.tps_shoulder, delta)
	_last_pawn = p
	_update_viewmodel(p, fps, yaw, pitch, delta)
	# FOV kick when moving fast (vehicles), a touch when a trooper sprints
	var fov := base_fov
	if p and p.alive:
		var spd := p.velocity.length()
		fov += clampf((spd - 12.0) * 0.35, 0.0, 14.0)
		if p is Trooper:
			fov += clampf((Vector2(p.velocity.x, p.velocity.z).length() - 8.0) * 1.4, 0.0, 4.5)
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


## First-person rifle for a local trooper (hidden otherwise, and under a parachute); a possessed
## toy shows its own arms / weapon / barrel (ToyViewmodel).
func _update_viewmodel(p: Pawn, fps: bool, yaw: float, pitch: float, delta: float) -> void:
	var toy_fps := fps and p != null and p.is_toy and p.alive and p.has_method("vm_spec")
	if _tvm and (not toy_fps or not _tvm.valid_for(p)):
		_tvm.queue_free()
		_tvm = null
	if toy_fps and _tvm == null:
		_tvm = ToyViewmodel.new()
		camera.add_child(_tvm)
		if not _tvm.setup(p, Layers.vis_viewmodel(local_index)):
			_tvm.queue_free()
			_tvm = null
	if _tvm:
		_tvm.update_pose(camera.global_transform, yaw, pitch, delta)
	var tr := p as Trooper
	var show := fps and tr != null and tr.alive and tr.chute_state == Trooper.CHUTE_NONE
	if not show:
		if _vm:
			_vm.visible = false
		return
	if _vm == null:
		_vm = Viewmodel.new()
		camera.add_child(_vm)
		_vm.build(tr.tint_color, Layers.vis_viewmodel(local_index))
	_vm.visible = true
	_vm.set_color(tr.tint_color)
	_vm.update_pose(tr.anim_state(), yaw, pitch, delta)
