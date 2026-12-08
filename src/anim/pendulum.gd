class_name Pendulum
extends RefCounted
## Secondary motion for dangling or springy parts (ponytail, ears, antennas, a handbag).
## Each segment of a pivot chain swings toward the "effective gravity" felt at its attachment:
## gravity minus the attachment's acceleration. Run forward and a ponytail streams back, stop and it
## swings through, land and it bounces. Damped springs per segment give follow-through and overlap
## (the tip lags the root). `stiffness` blends toward the rest pose (0 = free pendulum, 1 = rigid);
## `gravity_w` < 0 for parts that stand up (antennas): they lean against acceleration instead.

var pivots: Array[Node3D] = []
var _rest: Array[Basis] = []
var _springs: Array[Spring3] = []
var stiffness := 0.3
var inertia := 1.0           ## how strongly acceleration bends the chain (1 = physical)
var gravity_w := 1.0         ## 1 = hangs, 0 = only reacts to acceleration
var max_angle := 1.2
var _prev_pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _init_done := false


func setup(chain: Array[Node3D], freq := 2.2, zeta := 0.25) -> Pendulum:
	pivots = chain
	for i in chain.size():
		_rest.append(chain[i].basis)
		_springs.append(Spring3.new(freq * (1.0 - 0.18 * i), zeta))
	return self


## attach: world transform of the chain's parent (where it hangs from).
func update(attach: Transform3D, dt: float) -> void:
	if dt <= 0.0 or pivots.is_empty():
		return
	var pos := attach.origin
	if not _init_done:
		_prev_pos = pos
		_init_done = true
	var v := (pos - _prev_pos) / dt
	_prev_pos = pos
	var a := (v - _vel) / dt
	_vel = v
	if a.length() > 400.0:
		a = Vector3.ZERO # teleport
	_acc = _acc.lerp(a, 1.0 - exp(-20.0 * dt))
	var goal := Vector3.ZERO
	if gravity_w > 0.0:
		# hanging: align with the felt gravity (gravity minus acceleration), like a real pendulum
		var g := Vector3.DOWN * 26.0 * gravity_w - _acc * inertia
		var gl := attach.basis.inverse() * g
		if gl.length() > 0.01:
			var dn := gl.normalized()
			goal.x = clampf(atan2(-dn.z, -dn.y), -max_angle, max_angle)
			goal.z = clampf(atan2(dn.x, -dn.y), -max_angle, max_angle)
	else:
		# standing (antenna, ears): the tip lags behind acceleration, proportionally
		var al := attach.basis.inverse() * _acc
		goal.x = clampf(-al.z * inertia * 0.02, -max_angle, max_angle)
		goal.z = clampf(al.x * inertia * 0.02, -max_angle, max_angle)
	goal *= (1.0 - stiffness)
	var acc_ang := Vector3.ZERO
	for i in pivots.size():
		var s := _springs[i]
		var x := s.step(goal - acc_ang, dt)
		acc_ang += x
		pivots[i].basis = Basis.from_euler(Vector3(x.x, 0.0, x.z)) * _rest[i]


## Add a sudden swing (a hit, a jump).
func kick(v: Vector3) -> void:
	for s in _springs:
		s.kick(v)
