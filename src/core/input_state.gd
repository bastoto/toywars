class_name InputState
extends RefCounted
## One frame of "what the controller wants". Every pawn reads only this,
## so a keyboard player, a gamepad player, a bot and a network player are interchangeable.

var move := Vector2.ZERO      ## x = strafe right, y = forward. Length <= 1.
var aim_yaw := 0.0            ## world yaw in radians (0 = looking toward -Z)
var aim_pitch := 0.0          ## radians, positive = looking up
var fire := false             ## primary held
var alt_fire := false         ## secondary held
var jump := false             ## held (jump / ascend / handbrake)
var crouch := false           ## held (descend / brake)
var sprint := false           ## held (sprint / boost)
var fps_view := false         ## controller is looking in first person (aim origin differs)
# Edge-triggered: true for exactly one physics tick.
var possess := false
var reload := false
var special := false


func aim_dir() -> Vector3:
	var cp := cos(aim_pitch)
	return Vector3(-sin(aim_yaw) * cp, sin(aim_pitch), -cos(aim_yaw) * cp)


func flat_forward() -> Vector3:
	return Vector3(-sin(aim_yaw), 0.0, -cos(aim_yaw))


func flat_right() -> Vector3:
	return Vector3(cos(aim_yaw), 0.0, -sin(aim_yaw))


## Move vector rotated into world space on the XZ plane, relative to the aim yaw.
func world_move() -> Vector3:
	return flat_right() * move.x + flat_forward() * move.y


func copy_from(o: InputState) -> void:
	move = o.move
	aim_yaw = o.aim_yaw
	aim_pitch = o.aim_pitch
	fire = o.fire
	alt_fire = o.alt_fire
	jump = o.jump
	crouch = o.crouch
	sprint = o.sprint
	fps_view = o.fps_view
	possess = o.possess
	reload = o.reload
	special = o.special


func clear_edges() -> void:
	possess = false
	reload = false
	special = false


# --- network packing (compact) ---------------------------------------------
const B_FIRE := 1
const B_ALT := 2
const B_JUMP := 4
const B_CROUCH := 8
const B_SPRINT := 16
const B_POSSESS := 32
const B_RELOAD := 64
const B_SPECIAL := 128
const B_FPS := 256


func pack() -> PackedFloat32Array:
	var bits := 0
	if fire: bits |= B_FIRE
	if alt_fire: bits |= B_ALT
	if jump: bits |= B_JUMP
	if crouch: bits |= B_CROUCH
	if sprint: bits |= B_SPRINT
	if possess: bits |= B_POSSESS
	if reload: bits |= B_RELOAD
	if special: bits |= B_SPECIAL
	if fps_view: bits |= B_FPS
	return PackedFloat32Array([move.x, move.y, aim_yaw, aim_pitch, float(bits)])


func unpack(a: PackedFloat32Array) -> void:
	if a.size() < 5:
		return
	move = Vector2(a[0], a[1]).limit_length(1.0)
	aim_yaw = a[2]
	aim_pitch = a[3]
	var bits := int(a[4])
	fire = bits & B_FIRE != 0
	alt_fire = bits & B_ALT != 0
	jump = bits & B_JUMP != 0
	crouch = bits & B_CROUCH != 0
	sprint = bits & B_SPRINT != 0
	fps_view = bits & B_FPS != 0
	# edges are OR-ed so a lost/merged packet never drops a press
	possess = possess or bits & B_POSSESS != 0
	reload = reload or bits & B_RELOAD != 0
	special = special or bits & B_SPECIAL != 0
