class_name Face
extends RefCounted
## Procedural face for toys with eyes: blinks, gaze (saccades + look-at), expressions.
##
## * Blinks: ~15-20 per minute at random (gamma-like) intervals, ~180 ms (fast close, slower open),
##   sometimes double; a blink also accompanies big gaze shifts, like real eyes.
## * Gaze: the eyes jump (saccade) to the look target and hold, with tiny fixational jitter; an
##   idle toy glances around on its own every second or two.
## * Expressions: asleep (lids shut, slow breathing droop), awake/possessed (alert, wide on wake-up),
##   focused (narrowed while attacking), hurt (squint, brows up), low health (droopy).
## Parts are optional Node3D pivots; each is posed relative to its rest transform:
##   lids   - scale.y from `lid_open` to 1.0 (the lid mesh hangs down from the pivot)
##   pupils - position offset within `pupil_range` (local x/y)
##   brows  - rotation.z (anger tilts inner ends down) + position.y (surprise)
##   mouth  - scale (open)

var lids: Array[Node3D] = []
var pupils: Array[Node3D] = []
var brows: Array[Node3D] = []
var mouth: Node3D
var lid_open := 0.12
var pupil_range := Vector2(0.06, 0.04)
var brow_lift := 0.04

# inputs (set every update)
var awake := false
var focus := 0.0            ## 0..1 attacking / aiming hard
var hurt := 0.0             ## 0..1 recent damage (decays on its own)
var tired := 0.0            ## 0..1 low health
var talk := 0.0             ## 0..1 mouth open (shout)
var dazed := 0.0            ## 0..1 knocked out: droopy lids, pupils circling in opposite directions
var mood := 0.0             ## -1 sad/defeated .. +1 happy/cheering (brows, lids, mouth)
var voice := 0.0            ## 0..1 mouth driven by a spoken bark (src/core/barks.gd sets it from Pawn.speaking_level())

var _rest := {}             ## node -> Transform3D
var _blink_t := -1.0
var _next_blink := 1.5
var _double := false
var _open := Spring.new(7.0, 0.55, 0.0)
var _gaze := Vector2.ZERO
var _gaze_goal := Vector2.ZERO
var _next_saccade := 0.5
var _brow := Spring.new(5.0, 0.6, 0.0)
var _surprise := 0.0
var _was_awake := false
var _t := 0.0
var _seed := 0.0


func setup(p_lids: Array[Node3D], p_pupils: Array[Node3D], p_brows: Array[Node3D] = [], p_mouth: Node3D = null) -> void:
	lids = p_lids
	pupils = p_pupils
	brows = p_brows
	mouth = p_mouth
	for n in lids + pupils + brows:
		_rest[n] = n.transform
	if mouth:
		_rest[mouth] = mouth.transform
	_seed = randf() * 100.0
	_next_blink = randf_range(0.5, 3.0)


## look: desired gaze direction in head space mapped to -1..1 (x right, y up), or null for "free".
func update(dt: float, look: Variant = null) -> void:
	_t += dt
	if awake and not _was_awake:
		_surprise = 1.0          # waking up: eyes pop open wide
		_open.kick(14.0)
	_was_awake = awake
	_surprise = move_toward(_surprise, 0.0, dt * 1.6)
	hurt = move_toward(hurt, 0.0, dt * 2.5)
	# gaze
	_next_saccade -= dt
	if look is Vector2:
		var lv := (look as Vector2).clamp(Vector2(-1, -1), Vector2(1, 1))
		if lv.distance_to(_gaze_goal) > 0.12 or _next_saccade <= 0.0:
			if lv.distance_to(_gaze_goal) > 0.6:
				_start_blink()
			_gaze_goal = lv + Vector2(randf_range(-0.05, 0.05), randf_range(-0.04, 0.04))
			_next_saccade = randf_range(0.3, 1.2)
	elif _next_saccade <= 0.0:
		_gaze_goal = Vector2(randf_range(-0.8, 0.8), randf_range(-0.35, 0.3)) if randf() < 0.65 else Vector2.ZERO
		_next_saccade = randf_range(0.8, 2.6)
	if not awake:
		_gaze_goal = Vector2(0, -0.3)
	# saccades are fast: close 90% of the gap in ~40 ms
	_gaze = _gaze.lerp(_gaze_goal, 1.0 - exp(-55.0 * dt))
	# blinks
	if awake:
		_next_blink -= dt
		if _next_blink <= 0.0:
			_start_blink()
	var blink := 0.0
	if _blink_t >= 0.0:
		_blink_t += dt
		var dur := 0.19
		var k := _blink_t / dur
		blink = AnimMath.smooth01(k / 0.4) if k < 0.4 else 1.0 - AnimMath.smooth01((k - 0.4) / 0.6)
		if k >= 1.0:
			_blink_t = -1.0
			if _double:
				_double = false
				_blink_t = 0.0
	# openness target: 1 = fully open
	var open_goal := 0.0
	if awake:
		open_goal = 1.0 - focus * 0.25 - hurt * 0.55 - tired * 0.3 + _surprise * 0.25 - dazed * 0.45 			- absf(mood) * 0.15
	else:
		open_goal = 0.0
	var openness := _open.step(open_goal, dt)
	openness = clampf(openness * (1.0 - blink), -0.05, 1.3)
	for n in lids:
		var r: Transform3D = _rest[n]
		var closed := 1.0 - clampf(openness, 0.0, 1.0)
		n.transform = r
		n.scale = r.basis.get_scale() * Vector3(1.0, lerpf(lid_open, 1.0, closed), 1.0)
	for i in pupils.size():
		var n := pupils[i]
		var r: Transform3D = _rest[n]
		var jitter := Vector2(AnimMath.noise1(_t * 3.0, _seed + i), AnimMath.noise1(_t * 3.0, _seed + 7 + i)) * 0.04
		var g := (_gaze + jitter).clamp(Vector2(-1, -1), Vector2(1, 1))
		if dazed > 0.0:
			# cartoon knock-out: each pupil circles, in opposite directions
			var ph := _t * 9.0 * (1.0 if i % 2 == 0 else -1.0)
			g = g.lerp(Vector2(cos(ph), sin(ph)) * 0.75, dazed)
		var dilate := 1.0 + _surprise * 0.25 - focus * 0.12
		n.position = r.origin + Vector3(g.x * pupil_range.x, g.y * pupil_range.y, 0.0)
		n.scale = r.basis.get_scale() * dilate
	# brows: anger (focus) tilts them in, hurt/surprise lifts them
	var brow_goal := focus * 1.0 - hurt * 0.8 - dazed * 0.6 - maxf(-mood, 0.0) * 0.9 + maxf(mood, 0.0) * 0.2
	var b := _brow.step(brow_goal, dt)
	for i in brows.size():
		var n := brows[i]
		var r: Transform3D = _rest[n]
		var side := -1.0 if n.position.x < 0.0 else 1.0
		n.transform = r
		n.rotate_object_local(Vector3.BACK, side * b * 0.35)
		n.position = r.origin + Vector3(0, (_surprise + hurt * 0.6 - focus * 0.3 + dazed * 0.5 + mood * 0.5) * brow_lift + (0.0 if awake else -brow_lift * 0.5), 0)
	if mouth:
		var r: Transform3D = _rest[mouth]
		var open_m := clampf(talk + voice + hurt * 0.7 + _surprise * 0.5 + dazed * 0.35 + maxf(mood, 0.0) * 0.45, 0.0, 1.0)
		mouth.transform = r
		mouth.scale = r.basis.get_scale() * Vector3(1.0 - open_m * 0.25, 1.0 + open_m * 2.2, 1.0)


func _start_blink() -> void:
	if _blink_t >= 0.0:
		return
	_blink_t = 0.0
	_double = randf() < 0.15
	# ~17 blinks a minute on average, never two in a row too quickly
	_next_blink = clampf(randf_range(0.0, 1.0) + randf_range(0.0, 1.0) + randf_range(0.0, 1.0) + randf_range(0.0, 1.0), 0.4, 4.0) * 1.8


## Map a world point to a gaze vector for a head (local -Z forward).
static func gaze_to(head_xf: Transform3D, point: Vector3, yaw_range := 0.9, pitch_range := 0.6) -> Vector2:
	var l := head_xf.affine_inverse() * point
	var yaw := atan2(l.x, -l.z)
	var pitch := atan2(l.y, Vector2(l.x, l.z).length())
	return Vector2(clampf(yaw / yaw_range, -1.0, 1.0), clampf(pitch / pitch_range, -1.0, 1.0))
