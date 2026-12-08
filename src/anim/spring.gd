class_name Spring
extends RefCounted
## Damped spring (second-order dynamics) for one float: overlap, follow-through and jiggle.
## freq = natural frequency in Hz, zeta = damping ratio (1 = critical, 0.3 = bouncy).
## Semi-implicit Euler, sub-stepped so it stays stable at any frame rate.

var x := 0.0
var v := 0.0
var freq := 4.0
var zeta := 0.5


func _init(f := 4.0, z := 0.5, start := 0.0) -> void:
	freq = f
	zeta = z
	x = start


func step(goal: float, dt: float) -> float:
	if dt <= 0.0:
		return x
	var w := TAU * freq
	var n := clampi(ceili(dt * w / 0.6), 1, 8)
	var h := dt / float(n)
	for i in n:
		v += (w * w * (goal - x) - 2.0 * zeta * w * v) * h
		x += v * h
	return x


## Instant velocity change (recoil kick, hit impulse).
func kick(dv: float) -> void:
	v += dv


func reset(value := 0.0) -> void:
	x = value
	v = 0.0
