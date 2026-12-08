class_name Spring3
extends RefCounted
## Damped spring for a Vector3 (see Spring). Used for jiggle offsets, lean and secondary motion.

var x := Vector3.ZERO
var v := Vector3.ZERO
var freq := 4.0
var zeta := 0.5


func _init(f := 4.0, z := 0.5, start := Vector3.ZERO) -> void:
	freq = f
	zeta = z
	x = start


func step(goal: Vector3, dt: float) -> Vector3:
	if dt <= 0.0:
		return x
	var w := TAU * freq
	var n := clampi(ceili(dt * w / 0.6), 1, 8)
	var h := dt / float(n)
	for i in n:
		v += (w * w * (goal - x) - 2.0 * zeta * w * v) * h
		x += v * h
	return x


func kick(dv: Vector3) -> void:
	v += dv


func reset(value := Vector3.ZERO) -> void:
	x = value
	v = Vector3.ZERO
