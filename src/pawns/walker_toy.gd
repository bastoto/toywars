class_name WalkerToy
extends Toy
## Base for toys that walk (doll, teddy, robot): character movement like the trooper, with per-toy
## speed and jumps. Animation: each toy builds a pivot rig in _build() and poses it in _pose(dt) with
## a Biped (legs), Face, Pendulum (dangly parts) and springs. See docs/ANIMATION.md.

@export var walk_speed := 8.0
@export var run_speed := 11.0
@export var jump_velocity := 10.0
@export var max_jumps := 1
@export var accel_ground := 60.0
@export var accel_air := 14.0
@export var step_height := 0.9

var _walk_phase := 0.0          ## legacy walk_cycle() clock (kept for older walker scripts)
var _was_on_floor := true
var _land_squash := 0.0
var _jumps_left := 1
var _jump_was_down := false
var _knock := Vector3.ZERO
var _bounce_t := 0.0            ## after a trampoline bounce: a jump pressed this late still counts as held
var _bounce_v := 0.0            ## ...and gives this upward speed

## The bed is a trampoline for a heavy toy (meta "trampoline" on the bed's body: PropCatalog._bed). Landing on
## the mattress throws it back up, a little lower each time; holding jump as it lands throws it higher each time.
const TRAMPOLINE_KINDS := ["teddy"]
const BOUNCE_KEEP := 0.55       ## jump not held: this much of the landing speed comes back (settles in 2-3 bounces)
const BOUNCE_MIN := 5.0         ## units/s: a softer bounce than this is just a landing
const BOUNCE_HELD := [0.9, 8.0, 18.0, 27.0]   ## held: landing speed x a + b, clamped to [c, d] (top 14 above the mattress)
const BOUNCE_GRACE := 0.18      ## s: jump pressed just after the bounce still counts as held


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
	_bounce_t = maxf(_bounce_t - delta, 0.0)
	if jump_pressed and _bounce_t > 0.0:
		velocity.y = maxf(velocity.y, _bounce_v) # pressed a moment late on the trampoline: still the big bounce
		_bounce_t = 0.0
	elif jump_pressed and (on_floor or _jumps_left > 0):
		velocity.y = maxf(velocity.y, jump_velocity) # (never slows a toy already flying up: a bounce, a launch)
		if not on_floor:
			_on_air_jump()
		_jumps_left -= 1
	elif not on_floor:
		velocity.y -= gravity * delta * _gravity_scale()
	elif velocity.y <= 0.0:
		velocity.y = -1.0 # (an ability may have just launched us: keep that upward velocity)
	velocity += _knock
	_knock = _knock.move_toward(Vector3.ZERO, 40.0 * delta)
	rotation.y = input.aim_yaw
	var fall := -velocity.y
	move_and_slide()
	push_props()
	if not on_floor and fall > BOUNCE_MIN and is_on_floor():
		_trampoline(fall)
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


## Just landed at `fall` units/s: on the bed's mattress, a heavy toy bounces (see TRAMPOLINE_KINDS).
func _trampoline(fall: float) -> void:
	if not (kind in TRAMPOLINE_KINDS):
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y < 0.7:
			continue
		var body := c.get_collider() as Node3D
		if body == null or not body.has_meta("trampoline"):
			continue
		var t: Dictionary = body.get_meta("trampoline")
		var lp := body.to_local(c.get_position())
		if lp.y < float(t.y) or absf(lp.x) > float(t.x) or absf(lp.z) > float(t.z):
			continue # the frame, the head or foot board: not the mattress
		var held := clampf(fall * BOUNCE_HELD[0] + BOUNCE_HELD[1], BOUNCE_HELD[2], BOUNCE_HELD[3])
		var up := held if input.jump else fall * BOUNCE_KEEP
		if up < BOUNCE_MIN:
			return
		velocity.y = up
		_bounce_v = held
		_bounce_t = 0.0 if input.jump else BOUNCE_GRACE
		_land_squash = 1.0
		Sfx.play_at("drawer_boing", global_position, -6.0 if up < 12.0 else -2.0)
		return


func _knockback_scale() -> float:
	return 0.6


func _on_air_jump() -> void:
	Fx.burst(global_position + Vector3.UP * 0.5, Color(1, 1, 1), 0.6)


## Shared animation helpers -------------------------------------------------------

var _prev_vy := 0.0
var _anim_t := 0.0
var _flinch := Spring3.new(4.5, 0.35)       ## upper-body hit flinch (x pitch, y yaw, z roll)
var _was_grounded := true
var _land_dip := Spring.new(4.0, 0.4)


## LEGACY (pre-Biped) helper, kept so older walker scripts still work: advances a simple sine walk
## clock _walk_phase; returns (swing amount 0..1, on_floor 0/1, horizontal speed). New toys should use
## a Biped in _pose() instead (see docs/ANIMATION.md, "How to add a new walking toy").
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


## A double jump happened this frame (vertical velocity jumped up while airborne). Works on clients.
func air_jump_detected() -> bool:
	var vy := velocity.y
	var jumped := not grounded() and vy - _prev_vy > jump_velocity * 0.5
	_prev_vy = vy
	return jumped


## Landing detection + upper-body dip spring; returns the dip value (negative = compressed).
func landing_dip(dt: float) -> float:
	var g := grounded()
	if g and not _was_grounded:
		_land_dip.kick(-3.0)
	_was_grounded = g
	return _land_dip.step(0.0, dt)


## Transform of a pivot in model space (walks the parents up to `model`).
func model_xf(n: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent() as Node3D
	while p and p != model:
		xf = p.transform * xf
		p = p.get_parent() as Node3D
	return xf


func _hit_react(amount: float, dir: Vector3) -> void:
	var k := clampf(amount / (max_health * 0.15), 0.15, 1.0)
	var d := dir if dir != Vector3.ZERO else Vector3(randf_range(-1, 1), 0, -1).normalized()
	_flinch.kick(Vector3(-d.z * 6.0, -d.x * 5.0, d.x * 4.0) * k)


## A limb pivot: Node3D at `pos` under `parent`, with a capsule hanging down (length, radius).
static func limb(parent: Node3D, pos: Vector3, length: float, radius: float, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	parent.add_child(pivot)
	MeshGen.capsule(radius, length + radius * 2.0, mat, Vector3(0, -length * 0.5, 0), pivot)
	return pivot


static func pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n
