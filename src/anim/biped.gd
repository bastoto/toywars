class_name Biped
extends RefCounted
## Procedural two-legged locomotion for code-built rigs (trooper, doll, teddy).
##
## * Distance-driven cycle ("stride wheel"): the gait phase advances by distance travelled / stride
##   length, so the cadence always matches the ground speed.
## * World-space foot planting: a foot in stance is pinned to the floor point where it landed and
##   swing feet fly to a predicted landing point (under the hip at mid-stance). No foot sliding when
##   accelerating, turning or strafing.
## * Speed-blended gaits: walk (double support, heel strike, pendulum bob), run (flight phase, heel
##   kick, spring-mass dip at mid-stance), sprint (longer bounds, higher knees, more lean).
## * Idle: feet stay planted while the body turns; when a foot drifts too far from its neutral spot
##   (turning in place, being nudged) it takes a quick corrective step.
## * Analytic two-bone IK for hip -> knee -> ankle, knees pointing along the lower-body heading,
##   feet kept level with heel-off / toe-off rolls.
## The lower body heads toward the movement direction (strafe / backpedal); `torso_yaw` tells the
## caller how much to counter-rotate the spine so the chest keeps facing the aim.

# --- rig -----------------------------------------------------------------------------------
var pelvis: Node3D
var thighs: Array[Node3D] = []
var shins: Array[Node3D] = []
var feet: Array[Node3D] = []
var len_a := 0.4                 ## hip -> knee
var len_b := 0.4                 ## knee -> ankle
var leg := 0.85                  ## total leg length (hip height above the ankle when straight)
var pelvis_rest := Vector3.ZERO
var hip_rest: Array[Vector3] = []
var ankle_height := 0.06         ## ankle above the floor with the foot flat
var toe_length := 0.16           ## ankle -> toe, for heel-off rolls
var stance_width := 0.02         ## extra lateral foot offset beyond the hip joint
var knee_out := 0.12             ## knees splay outward (0 = straight forward)

# --- gait tuning (walk, run, sprint) ----------------------------------------------------------
var walk_speed := 2.6
var run_speed := 7.5
var sprint_speed := 11.0
var duty := Vector3(0.62, 0.33, 0.25)        ## fraction of the cycle a foot is on the ground
var contact := Vector3(0.95, 1.15, 1.3)      ## stance sweep length, in leg lengths
var lift := Vector3(0.14, 0.34, 0.5)         ## swing foot lift, in leg lengths
var bob := Vector3(0.012, 0.07, 0.09)        ## pelvis dip at mid-stance, in leg lengths
var crouch_run := Vector3(0.0, 0.05, 0.09)   ## pelvis lowered while running, in leg lengths
var sway := Vector3(0.05, 0.02, 0.015)       ## pelvis side sway toward the stance foot, in leg lengths
var hip_twist := Vector3(0.09, 0.16, 0.2)    ## pelvis yaw with the stride (radians)
var hip_roll := Vector3(0.05, 0.06, 0.05)    ## pelvis drop on the swing side (radians)
var lean := Vector3(0.03, 0.14, 0.3)         ## forward lean of the upper body (radians)
var max_lower_yaw := 1.0                     ## lower body turn toward strafe direction (radians)
var step_threshold := 0.24                   ## idle: re-step when a foot drifts this far (leg lengths)

# --- per-frame inputs -------------------------------------------------------------------------
var crouch := 0.0                ## 0..1
var extra_offset := Vector3.ZERO ## additive pelvis offset (idle weight shift), legs still reach
var air_spread := 0.0            ## 0..1 skydiver spread (free fall)
var space: PhysicsDirectSpaceState3D = null   ## for ground rays at touchdown (null = flat ground)
var exclude: Array[RID] = []

# --- outputs ----------------------------------------------------------------------------------
var speed := 0.0
var run_w := 0.0                 ## 0 walk .. 1 run
var sprint_w := 0.0              ## 0 run .. 1 sprint
var moving := 0.0                ## 0 idle .. 1 locomotion (smoothed)
var phase := 0.0                 ## 0..1, left foot touches down at 0
var torso_yaw := 0.0             ## add to the spine's yaw to keep the chest on the aim
var lean_fwd := 0.0              ## upper body forward lean suggestion (radians)
var lean_side := 0.0             ## lean into turns (radians, + = right side down)
var step_event := -1             ## foot index that touched down this update (-1 none)
var airborne := false
var land_impact := 0.0           ## 0..1 landing compression (decays)
var lower_yaw := 0.0             ## lower body heading relative to the body (radians)

# --- state ------------------------------------------------------------------------------------
var _foot_w: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _swing: Array[bool] = [false, false]
var _swing_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _fix_t: Array[float] = [-1.0, -1.0]      ## corrective step progress (-1 = none)
var _fix_to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _foot_yaw: Array[float] = [0.0, 0.0]     ## world yaw of each planted foot
var _inited := false
var _still_t := 1.0
var _sw_m0: Array[float] = [0.0, 0.0]
var _sw_l0: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _sw_y0: Array[float] = [0.0, 0.0]
var _air_local: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _air_lead := -1
var _land_y: Array[float] = [0.0, 0.0]
var _prev_yaw := 0.0
var _vel_s := Vector3.ZERO
var _accel := Vector3.ZERO
var _pelvis_y := 0.0
var _pelvis_vy := 0.0
var _air_t := 0.0
var _space_xf := Transform3D.IDENTITY
var _gn := Vector3.UP                          ## normal of the last ground ray hit
var _foot_n: Array[Vector3] = [Vector3.UP, Vector3.UP]   ## ground normal under each planted foot
var _lean_s := Spring.new(2.3, 0.5)            ## forward lean (overshoots on starts and stops)
var _bank_s := Spring.new(1.9, 0.55)           ## side lean / banking into turns


func setup(p_pelvis: Node3D, p_thighs: Array[Node3D], p_shins: Array[Node3D], p_feet: Array[Node3D]) -> void:
	pelvis = p_pelvis
	thighs = p_thighs
	shins = p_shins
	feet = p_feet
	pelvis_rest = pelvis.position
	hip_rest.clear()
	for t in thighs:
		hip_rest.append(t.position)
	len_a = shins[0].position.length()
	len_b = feet[0].position.length() if feet.size() > 0 and feet[0] else len_a
	leg = len_a + len_b
	_pelvis_y = pelvis_rest.y


func _mix(v: Vector3) -> float:
	return lerpf(lerpf(v.x, v.y, run_w), v.z, sprint_w)


## space_xf: world transform of the pelvis's parent space (use the interpolated pawn transform).
## vel: world velocity. Poses pelvis, thighs, shins and feet.
func update(space_xf: Transform3D, vel: Vector3, grounded: bool, dt: float) -> void:
	step_event = -1
	_space_xf = space_xf
	var inv := space_xf.affine_inverse()
	var body_yaw := atan2(space_xf.basis.z.x, space_xf.basis.z.z)
	if not _inited:
		_inited = true
		_prev_yaw = body_yaw
		for i in 2:
			_foot_w[i] = _neutral_world(i, space_xf)
			_foot_yaw[i] = body_yaw
	# a teleport / respawn / big network correction: re-plant everything
	var hip_w := space_xf * pelvis_rest
	if _foot_w[0].distance_to(hip_w) > leg * 1.7 or _foot_w[1].distance_to(hip_w) > leg * 1.7:
		for i in 2:
			_foot_w[i] = _neutral_world(i, space_xf)
			_swing[i] = false
			_fix_t[i] = -1.0
	var dyaw := wrapf(body_yaw - _prev_yaw, -PI, PI)
	_prev_yaw = body_yaw
	# velocity in body space, smoothed acceleration for lean
	var vel_h := Vector3(vel.x, 0.0, vel.z)
	var v_loc := space_xf.basis.inverse() * vel_h
	v_loc.y = 0.0
	if dt > 0.0:
		var acc := (vel_h - _vel_s) / maxf(dt, 0.001)
		_accel = AnimMath.damp_v3(_accel, acc, 0.12, dt)
	_vel_s = vel_h
	speed = v_loc.length()
	run_w = AnimMath.damp(run_w, AnimMath.band(speed, walk_speed * 1.05, run_speed * 0.8), 0.12, dt)
	sprint_w = AnimMath.damp(sprint_w, AnimMath.band(speed, run_speed * 1.1, sprint_speed * 0.95), 0.15, dt)
	var want_move := AnimMath.band(speed, 0.25, 1.2) if grounded else 0.0
	moving = AnimMath.damp(moving, want_move, 0.08, dt)

	# lower body heading: toward the movement direction, mirrored when backpedalling
	var ly := 0.0
	if speed > 0.6:
		var a := atan2(-v_loc.x, -v_loc.z)        # 0 = forward, + = left
		if absf(a) > PI * 0.5 + 0.2:
			a = wrapf(a - PI, -PI, PI)            # backward: face the mirrored direction
		ly = clampf(a, -max_lower_yaw, max_lower_yaw)
		lower_yaw = AnimMath.damp_angle(lower_yaw, ly, 0.1, dt)
	else:
		# idle: the lower body stays where it was while the upper body turns with the aim
		lower_yaw = clampf(wrapf(lower_yaw - dyaw, -PI, PI), -1.1, 1.1)
		lower_yaw = AnimMath.damp_angle(lower_yaw, 0.0, 0.45, dt)

	# airborne ---------------------------------------------------------------------------
	if not grounded:
		if not airborne:
			# takeoff: the swinging leg leads (knee up), the other trails
			_air_lead = 0 if _swing[0] else (1 if _swing[1] else -1)
			for i in 2:
				_air_local[i] = inv * _foot_w[i]
		_air_t += dt
		airborne = true
		_air_pose(space_xf, vel, dt)
		_apply(space_xf, inv, dt, grounded)
		return
	if airborne:
		airborne = false
		land_impact = clampf(_air_t * 2.2, 0.35, 1.0)
		for i in 2:
			_swing[i] = false
			_fix_t[i] = -1.0
			_foot_w[i] = _ground(_foot_w[i] + Vector3.UP * 0.01, space_xf)
			_foot_n[i] = _gn
			_foot_yaw[i] = body_yaw + lower_yaw
		step_event = 0
	_air_t = 0.0
	land_impact = move_toward(land_impact, 0.0, dt * 3.0)

	var d := _mix(duty)
	var c := _mix(contact) * leg * lerpf(0.4, 1.0, AnimMath.band(speed, 0.2, walk_speed)) * (1.0 - crouch * 0.25)
	var stride := c / d
	var rate := speed / maxf(stride, 0.01)
	var locomote := speed > 0.35
	if locomote:
		if _still_t > 0.15:
			phase = d - 0.01 # start walking: the left foot lifts first, the right is planted
		_still_t = 0.0
		phase = fposmod(phase + rate * dt, 1.0)
	else:
		_still_t += dt
	var lower_basis := Basis(Vector3.UP, body_yaw + lower_yaw)
	var dir := vel_h / speed if speed > 0.3 else lower_basis * Vector3.FORWARD
	var t_swing := (1.0 - d) / maxf(rate, 0.01)
	for i in 2:
		var p := fposmod(phase + 0.5 * i, 1.0)
		var in_swing := locomote and p >= d
		var side := -1.0 if i == 0 else 1.0
		var neutral := space_xf.origin + lower_basis * Vector3(side * (absf(hip_rest[i].x) + stance_width), 0.0, 0.0)
		if _fix_t[i] >= 0.0:
			# idle corrective step
			_fix_t[i] += dt / 0.2
			var s := minf(_fix_t[i], 1.0)
			var to := _fix_to[i]
			var pos := _swing_from[i].lerp(to, AnimMath.smoother01(s))
			pos.y += sin(s * PI) * leg * 0.1
			_foot_w[i] = pos
			if _fix_t[i] >= 1.0:
				_fix_t[i] = -1.0
				_foot_w[i] = to
				step_event = i
			continue
		if not locomote and _swing[i]:
			# stopped mid-stride: finish this step as a corrective step to the neutral stance
			_swing[i] = false
			_fix_t[i] = 0.0
			_swing_from[i] = _foot_w[i]
			_fix_to[i] = _ground(_neutral_world(i, space_xf, lower_basis), space_xf)
			_foot_n[i] = _gn
			_foot_yaw[i] = body_yaw + lower_yaw
			continue
		if in_swing and not _swing[i]:
			# liftoff: remember where the foot leaves from, relative to its hip
			var r0 := _foot_w[i] - neutral
			r0.y = 0.0
			_sw_m0[i] = r0.dot(dir)
			_sw_l0[i] = r0 - dir * _sw_m0[i]
			_sw_y0[i] = _foot_w[i].y
			var t_left := (1.0 - p) / maxf(rate, 0.01)
			_land_y[i] = _ground(neutral + vel_h * t_left + dir * c * 0.5, space_xf).y
		elif not in_swing and _swing[i]:
			# touchdown
			_foot_w[i] = _ground(_foot_w[i], space_xf)
			_foot_n[i] = _gn
			_foot_yaw[i] = body_yaw + lower_yaw
			step_event = i
		_swing[i] = in_swing
		if in_swing:
			var s := (p - d) / (1.0 - d)
			# Hermite swing relative to the hip: leaves and lands with the foot's ground speed matched
			# (velocity-continuous). For running that is the heel kick after toe-off and the "pawing"
			# back before touchdown; for walking a gentle arc.
			var m0: float = _sw_m0[i]
			var m1 := c * 0.5
			var tan := -minf(speed * t_swing, c * 1.6)
			var s2 := s * s
			var s3 := s2 * s
			var along := (2.0 * s3 - 3.0 * s2 + 1.0) * m0 + (-2.0 * s3 + 3.0 * s2) * m1 + (s3 - 2.0 * s2 + s) * tan + (s3 - s2) * tan
			var lift_h := _mix(lift) * leg * (1.0 - crouch * 0.4)
			var peak := lerpf(0.45, 0.4, run_w)
			var bump := sin(PI * pow(s, log(0.5) / log(peak)))
			var gy := lerpf(_sw_y0[i], _land_y[i], AnimMath.smooth01(s))
			var pos := neutral + dir * along + _sw_l0[i] * (1.0 - AnimMath.smooth01(s))
			pos.y = gy + bump * lift_h
			_foot_w[i] = pos
	# idle: corrective steps toward the neutral stance (one foot at a time)
	if not locomote:
		for i in 2:
			var other := 1 - i
			if _fix_t[i] >= 0.0 or _fix_t[other] >= 0.0 or _swing[i]:
				continue
			var n := _neutral_world(i, space_xf, lower_basis)
			var drift := Vector2(_foot_w[i].x - n.x, _foot_w[i].z - n.z).length()
			var yaw_drift := absf(wrapf(_foot_yaw[i] - (body_yaw + lower_yaw), -PI, PI))
			# step when a foot drifts too far; after standing a moment, tidy up smaller offsets too
			var settle := _still_t > 0.8 and absf(lower_yaw) < 0.1
			if drift > step_threshold * leg or yaw_drift > 0.55 or (settle and (drift > leg * 0.07 or yaw_drift > 0.22)):
				_fix_t[i] = 0.0
				_swing_from[i] = _foot_w[i]
				_fix_to[i] = _ground(n, space_xf)
				_foot_n[i] = _gn
				_foot_yaw[i] = body_yaw + lower_yaw
				break
	_apply(space_xf, inv, dt, grounded)


func _neutral_world(i: int, space_xf: Transform3D, lower_basis := Basis.IDENTITY) -> Vector3:
	var side := -1.0 if i == 0 else 1.0
	var b := lower_basis
	if lower_basis == Basis.IDENTITY:
		b = Basis(Vector3.UP, atan2(space_xf.basis.z.x, space_xf.basis.z.z))
	# crouched: a staggered stance (left foot forward, right back) instead of feet together
	var stagger := crouch * leg * (-0.28 if i == 0 else 0.18)
	var p := space_xf.origin + b * Vector3(side * (absf(hip_rest[i].x) + stance_width + crouch * leg * 0.06), 0.0, stagger)
	return p


func _ground(p: Vector3, space_xf: Transform3D) -> Vector3:
	var base_y := space_xf.origin.y
	_gn = Vector3.UP
	if space == null:
		p.y = base_y
		return p
	var from := Vector3(p.x, base_y + leg * 0.6, p.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * leg * 1.3, Layers.SOLID, exclude)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		p.y = base_y
	else:
		p.y = (hit.position as Vector3).y
		_gn = hit.normal
	return p


func _air_pose(space_xf: Transform3D, vel: Vector3, dt: float) -> void:
	# poses relative to the body: a running jump keeps the stride (lead knee up, trail leg back),
	# a standing jump tucks both knees at the top; falling legs extend to reach for the floor.
	var lv := space_xf.basis.inverse() * vel
	var rising := clampf(lv.y / 8.0, -1.0, 1.0)
	var run := clampf(Vector2(lv.x, lv.z).length() / run_speed, 0.0, 1.0)
	var apex := 1.0 - absf(rising)
	var falling := clampf(-rising * 1.5, 0.0, 1.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var foot_y := pelvis_rest.y - leg - ankle_height
		var y := foot_y
		var z := 0.0
		var lead := _air_lead == i or (_air_lead < 0 and i == 0)
		# standing jump: symmetric tuck
		var tuck_y := leg * 0.42 * apex
		var tuck_z := -leg * 0.08 * apex
		# running jump: split stride
		var run_y := leg * (0.45 if lead else 0.18)
		var run_z := -leg * (0.32 if lead else -0.42)
		y += lerpf(tuck_y, run_y, run)
		z += lerpf(tuck_z, run_z, run)
		# falling: both legs come down and slightly forward to meet the floor
		y = lerpf(y, foot_y + leg * 0.06, falling)
		z = lerpf(z, -leg * (0.12 if lead else -0.02), falling)
		var target := Vector3(side * (absf(hip_rest[i].x) + stance_width * 0.5 + air_spread * leg * 0.3), y, z)
		target += Vector3(0.0, leg * 0.3, leg * 0.35) * air_spread
		_air_local[i] = _air_local[i].lerp(target, 1.0 - exp(-12.0 * dt))
		_foot_w[i] = space_xf * _air_local[i]
		_swing[i] = false


## Pose pelvis + legs from the foot world positions.
func _apply(space_xf: Transform3D, inv: Transform3D, dt: float, grounded: bool) -> void:
	var d := _mix(duty)
	# pelvis offsets
	var drop := 0.0
	var sway_x := 0.0
	for i in 2:
		if not _swing[i] and grounded and moving > 0.05:
			var p := fposmod(phase + 0.5 * i, 1.0)
			var st := clampf(p / d, 0.0, 1.0)
			var k := sin(PI * st)
			drop = maxf(drop, k)
			sway_x += (-1.0 if i == 0 else 1.0) * k
	var target_y := pelvis_rest.y
	target_y -= (_mix(bob) * drop + _mix(crouch_run)) * leg * moving
	target_y -= crouch * leg * 0.32
	target_y -= land_impact * leg * 0.22
	# legs must reach the planted feet
	var twist := -cos(TAU * phase) * _mix(hip_twist) * moving
	var roll := sin(TAU * phase) * _mix(hip_roll) * moving
	var pel_basis := Basis.from_euler(Vector3(0.0, lower_yaw + twist, roll))
	var feet_local: Array[Vector3] = [inv * _foot_w[0], inv * _foot_w[1]]
	var max_y := 99.0
	if grounded:
		for i in 2:
			if _swing[i] and moving > 0.5:
				continue
			var hip := Vector3(pelvis_rest.x, 0.0, pelvis_rest.z) + pel_basis * hip_rest[i]
			var ankle := feet_local[i] + Vector3.UP * ankle_height
			var dxz := Vector2(ankle.x - hip.x, ankle.z - hip.z).length()
			var reach := leg * 0.985
			var h := ankle.y + sqrt(maxf(reach * reach - dxz * dxz, 0.0)) - (hip.y)
			max_y = minf(max_y, h)
	target_y = minf(target_y, max_y)
	# critically damped follow (exact solution: stable at any update rate)
	var w := 26.0
	var j0 := _pelvis_y - target_y
	var j1 := _pelvis_vy + j0 * w
	var e := exp(-w * dt)
	_pelvis_y = e * (j0 + j1 * dt) + target_y
	_pelvis_vy = e * (_pelvis_vy - j1 * w * dt)
	if grounded:
		_pelvis_y = minf(_pelvis_y, max_y)
	var sx := sway_x * _mix(sway) * leg * moving
	pelvis.position = Vector3(pelvis_rest.x + sx, _pelvis_y, pelvis_rest.z) + extra_offset
	pelvis.basis = pel_basis
	torso_yaw = -(lower_yaw + twist * 0.8)
	# upper body lean
	var acc_loc := space_xf.basis.inverse() * _accel
	# lean into acceleration (sprung: a start throws the body forward, a stop rocks it back and settles)
	# and bank into turns (the turn's centripetal acceleration, like a runner on a curve)
	var lf := (_mix(lean) * moving + clampf(-acc_loc.z * 0.016, -0.2, 0.24)) * (1.0 if grounded else 0.4)
	lean_fwd = _lean_s.step(lf, dt)
	lean_side = _bank_s.step(clampf(acc_loc.x * 0.014, -0.32, 0.32) * (0.4 + 0.6 * moving), dt)
	# legs
	var pel_xf := Transform3D(pel_basis, pelvis.position)
	var lower_fwd := Basis(Vector3.UP, lower_yaw) * Vector3.FORWARD
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hip := pel_xf * hip_rest[i]
		var planted := grounded and not _swing[i]
		var n_loc := Vector3.UP
		if planted and _foot_n[i].y < 0.999:
			n_loc = (space_xf.basis.inverse() * _foot_n[i]).normalized()
			if n_loc.angle_to(Vector3.UP) > 0.55:
				n_loc = Vector3.UP.slerp(n_loc, 0.55 / n_loc.angle_to(Vector3.UP))
		var ankle := feet_local[i] + n_loc * ankle_height
		# foot roll: heel-off at the end of stance, toe-down in early swing, toe-up before landing
		var pitch := 0.0
		var p := fposmod(phase + 0.5 * i, 1.0)
		if grounded and moving > 0.05:
			if not _swing[i]:
				var st := p / d
				var heel_off := AnimMath.band(st, 0.55, 1.0) * lerpf(0.6, 0.9, run_w)
				pitch = -heel_off
				ankle += Vector3.UP * sin(heel_off) * toe_length
				if st < 0.15:
					pitch += (1.0 - st / 0.15) * 0.25 * (1.0 - run_w)
			else:
				var s := (p - d) / (1.0 - d)
				pitch = lerpf(-0.7 - run_w * 0.3, 0.2 * (1.0 - run_w), AnimMath.smooth01(s))
			pitch *= moving
		elif not grounded:
			pitch = -0.35
		var pole := (lower_fwd + Vector3(side * knee_out, 0.15, 0.0)).normalized()
		var knee := AnimMath.two_bone_mid(hip, ankle, pole, len_a, len_b)
		var reach_dir := (ankle - knee)
		var end := knee + reach_dir.normalized() * len_b
		var thigh_b := AnimMath.limb_basis(knee - hip, pole)
		var shin_b := AnimMath.limb_basis(end - knee, pole)
		thighs[i].basis = pel_basis.inverse() * thigh_b
		shins[i].basis = thigh_b.inverse() * shin_b
		if feet.size() > i and feet[i]:
			var fyaw := wrapf(_foot_yaw[i] - atan2(space_xf.basis.z.x, space_xf.basis.z.z), -PI, PI) if not _swing[i] and grounded else lower_yaw
			var foot_b := Basis(Vector3.UP, fyaw) * Basis(Vector3.RIGHT, pitch)
			if n_loc != Vector3.UP:
				foot_b = Basis(Quaternion(Vector3.UP, n_loc)) * foot_b   # sole flat on the slope
			feet[i].basis = shin_b.inverse() * foot_b


## Swing amount for arm i (left = 0) opposite to the legs: -1..1.
func arm_swing(i: int) -> float:
	return -cos(TAU * (phase + 0.5 * i)) * moving


## World position of a foot (for dust puffs, footstep sounds).
func foot_world(i: int) -> Vector3:
	return _foot_w[i]


## Forget planted positions (after a teleport).
func reset() -> void:
	_inited = false
