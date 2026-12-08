class_name AnimMath
extends RefCounted
## Small, allocation-free helpers for procedural animation: frame-rate independent damping,
## easing curves, analytic two-bone IK and limb orientation.


## Exponential approach toward `b`, framerate independent. `halflife` = seconds to close half the gap.
static func damp(a: float, b: float, halflife: float, dt: float) -> float:
	return lerpf(a, b, 1.0 - pow(2.0, -dt / maxf(halflife, 0.0001)))


static func damp_v3(a: Vector3, b: Vector3, halflife: float, dt: float) -> Vector3:
	return a.lerp(b, 1.0 - pow(2.0, -dt / maxf(halflife, 0.0001)))


static func damp_angle(a: float, b: float, halflife: float, dt: float) -> float:
	return lerp_angle(a, b, 1.0 - pow(2.0, -dt / maxf(halflife, 0.0001)))


## Cubic smoothstep on 0..1 (clamped).
static func smooth01(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Quintic smootherstep on 0..1 (zero velocity AND acceleration at both ends).
static func smoother01(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## 0 below a, 1 above b, smooth in between.
static func band(x: float, a: float, b: float) -> float:
	return smooth01((x - a) / maxf(b - a, 0.0001))


## Fast-in, overshooting settle (anticipation / pop), t in 0..1.
static func back_out(t: float, s := 1.7) -> float:
	t = clampf(t, 0.0, 1.0) - 1.0
	return t * t * ((s + 1.0) * t + s) + 1.0


## Two-bone IK: position of the middle joint (knee/elbow) for a chain root -> mid -> end with
## segment lengths a, b reaching toward `target`. `pole` = direction the middle joint bends toward.
## All points in the same space. The reached end point is root + dir * clamped distance.
static func two_bone_mid(root: Vector3, target: Vector3, pole: Vector3, a: float, b: float) -> Vector3:
	var d := target - root
	var len := d.length()
	var dir := d / len if len > 0.00001 else Vector3.DOWN
	var dist := clampf(len, absf(a - b) + 0.001, (a + b) * 0.9995)
	var cos_a := clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var perp := pole - dir * pole.dot(dir)
	if perp.length_squared() < 0.0000001:
		perp = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.FORWARD)
	perp = perp.normalized()
	return root + (dir * cos_a + perp * sin_a) * a


## Basis for a limb segment modelled hanging along local -Y: local -Y points along `down`,
## local -Z points as close as possible to `front`.
static func limb_basis(down: Vector3, front: Vector3) -> Basis:
	var y := -down.normalized()
	var z := -front
	var x := y.cross(z)
	if x.length_squared() < 0.0000001:
		x = y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT)
	x = x.normalized()
	z = x.cross(y).normalized()
	return Basis(x, y, z)


## Basis that keeps local -Z along `fwd` and local +Y as close as possible to `up`.
static func look_basis(fwd: Vector3, up: Vector3) -> Basis:
	var z := -fwd.normalized()
	var x := up.cross(z)
	if x.length_squared() < 0.0000001:
		x = Vector3.UP.cross(z) if absf(z.y) < 0.99 else Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)


## Local basis for a child whose parent has (orthonormal, possibly scaled) basis `parent`
## so that the child ends up with `world` (both expressed in the same space).
static func to_local(parent: Basis, world: Basis) -> Basis:
	return parent.inverse() * world


## Rotation of `v` around Y by angle.
static func rot_y(v: Vector3, a: float) -> Vector3:
	var c := cos(a)
	var s := sin(a)
	return Vector3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c)


## Deterministic pseudo-noise in -1..1 (smooth 1D value noise), for idle sway and flutter.
static func noise1(x: float, seed := 0.0) -> float:
	var i := floorf(x)
	var f := x - i
	var a := _hash(i + seed * 17.13)
	var b := _hash(i + 1.0 + seed * 17.13)
	var u := f * f * (3.0 - 2.0 * f)
	return lerpf(a, b, u)


static func _hash(n: float) -> float:
	var s := sin(n * 127.1 + 311.7) * 43758.5453
	return (s - floorf(s)) * 2.0 - 1.0
