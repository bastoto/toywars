extends Toy
## RC Tank: slow, tough. Hull steers like a tank (W/S throttle, A/D turn), the turret follows your aim.
## Fire = cannon shell (splash). Alt = coaxial machine gun.
## Animation: rubber track belts made of individual links that travel around sprocket, road wheels
## and idler at each track's own speed (they counter-rotate when pivoting), per-wheel suspension,
## a sprung hull that squats / dives / rolls with acceleration and rocks back on each shot, recoiling
## barrel, whip antenna, and headlight eyes that sleep, wake, blink and look where you aim.

const MAX_SPEED := 10.0
const REVERSE_SPEED := 6.0
const ACCEL := 14.0
const TURN_RATE := 1.7
const TURRET_RATE := 2.6
const CANNON_RELOAD := 1.4
const MG_INTERVAL := 0.09

const TRACK_X := 1.75           ## track centre line (each side)
const WHEEL_R := 0.42
const WHEEL_Y := 0.5
const WHEEL_Z := [-2.0, -1.0, 0.0, 1.0, 2.0]
const SPROCKET := Vector3(0, 0.82, 2.7)    ## rear drive wheel (y, z used), radius below
const SPROCKET_R := 0.45
const IDLER := Vector3(0, 0.82, -2.7)
const IDLER_R := 0.4
const LINK_T := 0.12            ## link thickness
const LINKS := 30               ## links per side

var _body: Node3D
var _turret: Node3D
var _barrel_pivot: Node3D
var _barrel: Node3D
var _muzzle: Node3D
var _mg_muzzle: Node3D
var _antenna: Array[Node3D] = []
var _wheels: Array[Node3D] = []          ## 5 per side, left first
var _sprockets: Array[Node3D] = []
var _idlers: Array[Node3D] = []
var _rollers: Array[Node3D] = []
var _links: Array[Node3D] = []           ## LINKS per side, left first
var _turret_yaw := 0.0       ## local, relative to hull
var _turret_vis := 0.0
var _speed := 0.0
var _cannon_cd := 0.0
var _mg_cd := 0.0
var _since_fire := 10.0
var _knock := Vector3.ZERO
var _face := Face.new()

# animation state
var _travel := [0.0, 0.0]                ## distance travelled by each belt
var _wheel_off := PackedFloat32Array()   ## suspension offset per road wheel (10)
var _hull := Spring3.new(2.2, 0.32)      ## x pitch, z roll, y heave
var _barrel_kick := Spring.new(3.5, 0.45)
var _tur_s := Spring.new(4.5, 0.55)       ## visual turret yaw (follows the replicated one)
var _ant := Spring3.new(1.6, 0.12)       ## antenna tip sway (x, z)
var _prev_fwd_speed := 0.0
var _prev_yaw := 0.0
var _have_prev := false
var _net_fired := false
var _t := 0.0
var _path: Array = []                    ## belt path segments, see _build_path
var _path_len := 1.0


func _init() -> void:
	super._init()
	body_mass = 4.0
	engine_sound = "engine_tank"
	engine_top_speed = 12
	kind = "tank"
	has_radio = true
	display_name = "RC Tank"
	max_health = 420.0
	fps_anchor = Vector3(0, 3.4, -0.4)
	tps_pivot = Vector3(0, 4.2, 0)
	tps_distance = 10.5
	tps_shoulder = 0.0
	pitch_limits = Vector2(-0.45, 0.75)
	possess_radius = 4.8
	eject_height = 3.6
	ram_damage_scale = 1.2
	ram_min_speed = 7.0
	anim_size = 6.0


func _build() -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.4, 2.0, 6.2)
	col.shape = box
	col.position.y = 1.15
	add_child(col)
	var body := body_material(Color(0.42, 0.52, 0.3), 0.4)
	var rubber := Mats.plastic(Color(0.13, 0.13, 0.15), 0.75)
	var dark := Mats.plastic(Color(0.16, 0.16, 0.18), 0.6)
	var steel := Mats.metal(Color(0.7, 0.7, 0.72), 0.35)
	var team := team_material()
	var white := Mats.plastic(Color(0.96, 0.96, 0.94), 0.3)
	var pupil_mat := Mats.plastic(Color(0.04, 0.04, 0.05), 0.15)

	# --- running gear (unsprung): wheels, sprockets, idlers, rollers, belt links
	_build_path()
	for side in [-1.0, 1.0]:
		var x: float = side * TRACK_X
		for z: float in WHEEL_Z:
			var w := _pivot(model, Vector3(x, WHEEL_Y, z))
			MeshGen.cylinder(WHEEL_R, 0.78, dark, Vector3.ZERO, w, -1.0, 16).rotation.z = PI * 0.5
			var hub := MeshGen.cylinder(WHEEL_R * 0.62, 0.82, steel, Vector3.ZERO, w, -1.0, 12)
			hub.rotation.z = PI * 0.5
			for k in 3: # spokes, so the spin reads
				var sp := MeshGen.rbox(Vector3(0.84, 0.1, WHEEL_R * 1.1), 0.03, dark, Vector3.ZERO, w)
				sp.rotation.x = k * PI / 3.0
			_wheels.append(w)
		var spr := _pivot(model, Vector3(x, SPROCKET.y, SPROCKET.z))
		MeshGen.cylinder(SPROCKET_R * 0.85, 0.86, steel, Vector3.ZERO, spr, -1.0, 14).rotation.z = PI * 0.5
		for k in 8: # teeth
			var a := TAU * k / 8.0
			var tooth := MeshGen.rbox(Vector3(0.5, 0.16, 0.16), 0.04, steel, Vector3(0, cos(a), sin(a)) * SPROCKET_R * 0.92, spr)
			tooth.rotation.x = -a
		_sprockets.append(spr)
		var idl := _pivot(model, Vector3(x, IDLER.y, IDLER.z))
		MeshGen.cylinder(IDLER_R, 0.72, dark, Vector3.ZERO, idl, -1.0, 14).rotation.z = PI * 0.5
		MeshGen.cylinder(IDLER_R * 0.5, 0.78, steel, Vector3.ZERO, idl, -1.0, 10).rotation.z = PI * 0.5
		MeshGen.rbox(Vector3(0.8, 0.08, IDLER_R * 1.5), 0.02, steel, Vector3.ZERO, idl)
		_idlers.append(idl)
		for z in [-1.1, 1.1]:
			var rr := _pivot(model, Vector3(x, 1.18, z))
			MeshGen.cylinder(0.1, 0.5, steel, Vector3.ZERO, rr, -1.0, 8).rotation.z = PI * 0.5
			_rollers.append(rr)
		for j in LINKS:
			var l := _pivot(model, Vector3(x, 0.0, 0.0))
			MeshGen.rbox(Vector3(1.1, LINK_T, 0.44), 0.04, rubber, Vector3.ZERO, l)
			MeshGen.rbox(Vector3(1.14, 0.07, 0.1), 0.02, rubber, Vector3(0, -LINK_T * 0.5 - 0.02, 0), l) # grouser
			MeshGen.rbox(Vector3(0.12, 0.1, 0.18), 0.03, steel, Vector3(0, LINK_T * 0.5 + 0.03, 0), l) # guide horn
			_links.append(l)
	_wheel_off.resize(10)

	# --- sprung hull
	_body = _pivot(model, Vector3.ZERO)
	MeshGen.rbox(Vector3(3.4, 1.0, 6.0), 0.35, body, Vector3(0, 1.45, 0), _body)
	MeshGen.rbox(Vector3(3.0, 0.6, 2.2), 0.3, body, Vector3(0, 1.7, -2.4), _body).rotation.x = -0.35
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.32, 0.12, 6.5), 0.05, body, Vector3(side * TRACK_X, 1.55, 0), _body) # fenders
		MeshGen.rbox(Vector3(0.12, 0.34, 5.4), 0.05, body, Vector3(side * (TRACK_X + 0.62), 1.42, 0), _body) # skirts
	MeshGen.rbox(Vector3(3.5, 0.2, 0.8), 0.08, team, Vector3(0, 1.98, 2.3), _body) # team stripe
	MeshGen.rbox(Vector3(1.0, 0.25, 1.2), 0.1, dark, Vector3(-1.0, 2.0, 2.0), _body) # battery hatch
	MeshGen.cylinder(0.14, 0.3, dark, Vector3(1.0, 2.05, 2.6), _body, -1.0, 8) # exhaust
	# headlight eyes: lens (glows team colour awake), pupil, eyelid
	var lids: Array[Node3D] = []
	var pupils: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var sock := _pivot(_body, Vector3(side * 1.1, 1.75, -3.02))
		MeshGen.sphere(0.3, white, Vector3(0, 0, 0.02), sock, 14).scale = Vector3(1, 1, 0.55)
		MeshGen.sphere(0.21, eye_material(), Vector3(0, 0, -0.1), sock, 12).scale = Vector3(1, 1, 0.5)
		var pup := _pivot(sock, Vector3(0, 0, -0.19))
		MeshGen.sphere(0.09, pupil_mat, Vector3.ZERO, pup, 10).scale = Vector3(1, 1, 0.35)
		pupils.append(pup)
		var lid := _pivot(sock, Vector3(0, 0.33, 0.0))
		MeshGen.sphere(0.33, body, Vector3(0, -0.3, 0.0), lid, 14).scale = Vector3(1.04, 1.0, 0.68)
		lids.append(lid)
	# whip antenna: three springy segments
	var mount := _pivot(_body, Vector3(1.3, 2.05, 2.4))
	MeshGen.cylinder(0.1, 0.12, dark, Vector3.ZERO, mount, -1.0, 8)
	var parent := mount
	for k in 3:
		var seg := _pivot(parent, Vector3(0, 0.06 if k == 0 else 1.05, 0))
		MeshGen.cylinder(0.05 - k * 0.01, 1.1, steel, Vector3(0, 0.55, 0), seg, 0.04 - k * 0.01, 6)
		_antenna.append(seg)
		parent = seg
	MeshGen.sphere(0.14, Mats.plastic(Color(0.95, 0.2, 0.2)), Vector3(0, 1.12, 0), parent, 8)
	# turret
	_turret = _pivot(_body, Vector3(0, 1.95, 0.3))
	MeshGen.cylinder(1.45, 0.9, body, Vector3(0, 0.45, 0), _turret, 1.25, 20)
	MeshGen.rbox(Vector3(1.0, 0.5, 1.0), 0.2, body, Vector3(0.5, 1.05, 0.4), _turret) # commander hatch
	# printed army stars on the sloped turret sides, unit stencil on the hull rear
	Livery.add(_turret, "army_star", Vector2(0.72, 0.72), Vector3(1.37, 0.45, 0.1), Vector3(-0.218, PI * 0.5, 0))
	Livery.add(_turret, "army_star", Vector2(0.72, 0.72), Vector3(-1.37, 0.45, 0.1), Vector3(-0.218, -PI * 0.5, 0))
	Livery.add(_body, "stencil", Vector2(1.6, 0.6), Vector3(0, 1.45, 3.02))
	_barrel_pivot = _pivot(_turret, Vector3(0, 0.5, -1.0))
	MeshGen.rbox(Vector3(0.9, 0.6, 0.5), 0.18, body, Vector3(0, 0, -0.1), _barrel_pivot) # mantlet
	_barrel = _pivot(_barrel_pivot, Vector3.ZERO)
	var b := MeshGen.cylinder(0.2, 3.0, body, Vector3(0, 0, -1.5), _barrel, -1.0, 12)
	b.rotation.x = PI * 0.5
	var tip := MeshGen.cylinder(0.3, 0.5, dark, Vector3(0, 0, -3.0), _barrel, -1.0, 12)
	tip.rotation.x = PI * 0.5
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0, -3.4)
	_barrel.add_child(_muzzle)
	var mg := MeshGen.cylinder(0.07, 1.2, steel, Vector3(0.5, 0.1, -0.8), _barrel_pivot, -1.0, 8)
	mg.rotation.x = PI * 0.5
	_mg_muzzle = Node3D.new()
	_mg_muzzle.position = Vector3(0.5, 0.1, -1.5)
	_barrel_pivot.add_child(_mg_muzzle)
	_face.setup(lids, pupils)
	_face.lid_open = 0.08
	_face.pupil_range = Vector2(0.09, 0.07)
	_place_links() # rest pose (the room editor shows toys unanimated)


static func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


# --- belt path ------------------------------------------------------------------------------
# The belt centre line in the track's (y, z) plane: bottom run under the road wheels, a straight
# up to the sprocket, around it, the top run, around the idler, and back down. Segments are
# ["line", a, b, len] or ["arc", centre, radius, a0, a1, len] with cumulative lengths.

func _build_path() -> void:
	var yb := LINK_T * 0.5
	var bot_front := Vector2(WHEEL_Z[0], yb)       # (z, y)
	var bot_rear := Vector2(WHEEL_Z[4], yb)
	var cs := Vector2(SPROCKET.z, SPROCKET.y)
	var rs := SPROCKET_R + LINK_T * 0.5
	var ci := Vector2(IDLER.z, IDLER.y)
	var ri := IDLER_R + LINK_T * 0.5
	# tangent from the bottom-rear point onto the sprocket (belt wraps it on the outside)
	var ts := _tangent_point(bot_rear, cs, rs, 1.0)
	var ti := _tangent_point(bot_front, ci, ri, -1.0)
	var a_s0 := atan2(ts.y - cs.y, ts.x - cs.x)
	var a_s1 := PI * 0.5                           # top of the sprocket
	var a_i0 := PI * 0.5                           # top of the idler
	var a_i1 := atan2(ti.y - ci.y, ti.x - ci.x)
	if a_i1 < a_i0:
		a_i1 += TAU
	_path.clear()
	_add_line(bot_front, bot_rear)
	_add_line(bot_rear, ts)
	_add_arc(cs, rs, a_s0, a_s1)
	_add_line(Vector2(cs.x, cs.y + rs), Vector2(ci.x, ci.y + ri))
	_add_arc(ci, ri, a_i0, a_i1)
	_add_line(ti, bot_front)
	_path_len = 0.0
	for s in _path:
		_path_len += s[s.size() - 1]


## Tangent point on circle (c, r) seen from point p; dir picks the side (+1 rear, -1 front).
static func _tangent_point(p: Vector2, c: Vector2, r: float, dir: float) -> Vector2:
	var d := p - c
	var dist := d.length()
	var a := atan2(d.y, d.x)
	var off := acos(clampf(r / dist, -1.0, 1.0))
	var ang := a + off * dir
	return c + Vector2(cos(ang), sin(ang)) * r


func _add_line(a: Vector2, b: Vector2) -> void:
	_path.append(["line", a, b, a.distance_to(b)])


func _add_arc(c: Vector2, r: float, a0: float, a1: float) -> void:
	if a1 < a0:
		a1 += TAU
	_path.append(["arc", c, r, a0, a1, r * (a1 - a0)])


## Point (z, y) and tangent angle on the belt at distance s.
func _path_at(s: float) -> Vector3:
	s = fposmod(s, _path_len)
	for seg in _path:
		var l: float = seg[seg.size() - 1]
		if s <= l:
			if seg[0] == "line":
				var a: Vector2 = seg[1]
				var b: Vector2 = seg[2]
				var p := a.lerp(b, s / maxf(l, 0.0001))
				var d := b - a
				return Vector3(p.x, p.y, atan2(d.y, d.x))
			var c: Vector2 = seg[1]
			var r: float = seg[2]
			var ang: float = seg[3] + s / r
			return Vector3(c.x + cos(ang) * r, c.y + sin(ang) * r, ang + PI * 0.5)
		s -= l
	return Vector3.ZERO


# --- gameplay -------------------------------------------------------------------------------

func _simulate(delta: float) -> void:
	var on_floor := is_on_floor()
	var throttle := input.move.y
	var steer := -input.move.x
	var target := throttle * (MAX_SPEED if throttle >= 0.0 else REVERSE_SPEED)
	if participant and input.sprint:
		target *= 1.25
	_speed = move_toward(_speed, target, ACCEL * delta)
	rotation.y += steer * TURN_RATE * delta * (1.0 if _speed >= -0.1 else -1.0)
	var fwd := -global_basis.z
	velocity.x = fwd.x * _speed
	velocity.z = fwd.z * _speed
	if on_floor:
		velocity.y = -1.0
	else:
		velocity.y -= gravity * delta
	velocity += _knock
	_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
	move_and_slide()
	push_props()
	try_step_up(Vector3(velocity.x, 0, velocity.z), delta, 0.9)
	process_ram(absf(_speed))
	if global_position.y < -30.0:
		take_damage(9999.0, -1)
		return
	# turret tracks the aim (relative to hull)
	if participant:
		var want := wrapf(input.aim_yaw - rotation.y, -PI, PI)
		var diff := wrapf(want - _turret_yaw, -PI, PI)
		_turret_yaw += clampf(diff, -TURRET_RATE * delta, TURRET_RATE * delta)
	_cannon_cd -= delta
	_mg_cd -= delta
	_since_fire += delta
	if participant == null:
		return
	if input.fire and _cannon_cd <= 0.0:
		_cannon_cd = CANNON_RELOAD
		_fire_cannon()
	if input.alt_fire and _mg_cd <= 0.0:
		_mg_cd = MG_INTERVAL
		var m := _mg_muzzle.global_position
		var t := aim_target()
		Combat.hitscan(self, m, t, 6.0, 0.02, 350.0, 1.5, true, 2.0)
		Fx.muzzle(m, (t - m).normalized(), 0.5)
		Sfx.weapon("tank_mg", m, self)


func apply_knockback(v: Vector3) -> void:
	_knock += v * 0.25
	_hull.kick(Vector3(v.z, 0, -v.x) * 0.02)


func _fire_cannon() -> void:
	var m := _muzzle.global_position
	var target := aim_target()
	var dir := (target - m).normalized()
	# limit to where the barrel can actually point
	var barrel_dir := -_barrel.global_basis.z
	if dir.angle_to(barrel_dir) > 0.25:
		dir = barrel_dir
	var p := Projectile.new()
	p.visual_kind = "shell"
	p.setup(m, dir * 75.0, self)
	p.gravity_scale = 0.22
	p.damage = 45.0
	p.splash_radius = 6.5
	p.blast_sound = "explo_shell"
	p.splash_damage = 70.0
	p.knockback = 16.0
	p.lifetime = 4.0
	var vis := Node3D.new()
	p.add_child(vis)
	p.visual = vis
	var shell := MeshGen.capsule(0.22, 0.9, Mats.plastic(Color(0.9, 0.75, 0.3), 0.3), Vector3.ZERO, vis)
	shell.rotation.x = PI * 0.5
	var glow := MeshGen.sphere(0.25, Mats.emissive(Color(1.0, 0.6, 0.2), 3.0), Vector3(0, 0, 0.5), vis, 8)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.match_node.add_projectile(p)
	Fx.muzzle(m, dir, 2.2)
	Sfx.weapon("tank_cannon", m, self)
	_since_fire = 0.0
	_cannon_kick()
	if Game.match_node:
		Game.match_node.shake_at(m, 2.5)


func _cannon_kick() -> void:
	_barrel_kick.kick(-14.0)
	# the hull rocks back away from the barrel
	var yaw := _turret_yaw
	_hull.kick(Vector3(cos(yaw) * 1.6, 0.0, -sin(yaw) * 1.6))


func _hit_react(amount: float, dir: Vector3) -> void:
	var k := clampf(amount / 60.0, 0.1, 1.0)
	var d := dir if dir != Vector3.ZERO else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	_hull.kick(Vector3(d.z, 0.0, -d.x) * 1.2 * k)
	_face.hurt = minf(_face.hurt + k, 1.0)


# --- animation ------------------------------------------------------------------------------

func _animate(_delta: float) -> void:
	pass


func _pose(dt: float) -> void:
	if not alive:
		return
	_t += dt
	var near := anim_lod == AnimLod.NEAR
	var xf := get_global_transform_interpolated()
	# hull-relative motion (works on clients from replicated velocity + rotation)
	var fwd_speed := velocity.dot(-xf.basis.z)
	var yaw := atan2(xf.basis.z.x, xf.basis.z.z)
	if not _have_prev:
		_prev_yaw = yaw
		_prev_fwd_speed = fwd_speed
		_have_prev = true
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / maxf(dt, 0.001)
	_prev_yaw = yaw
	var accel := (fwd_speed - _prev_fwd_speed) / maxf(dt, 0.001)
	_prev_fwd_speed = fwd_speed
	# each belt runs at its own speed: pivoting turns them in opposite directions
	var half := TRACK_X
	var v_side := [fwd_speed - yaw_rate * half, fwd_speed + yaw_rate * half]
	for i in 2:
		_travel[i] += float(v_side[i]) * dt
	# suspension: each road wheel follows the ground under it (near only)
	var space := get_world_3d().direct_space_state if near else null
	for i in 10:
		var target := 0.0
		if space:
			var lp := Vector3(-TRACK_X if i < 5 else TRACK_X, 0.0, WHEEL_Z[i % 5])
			var from := xf * (lp + Vector3.UP * 1.2)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.8, Layers.SOLID, [get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				target = clampf((xf.affine_inverse() * (hit.position as Vector3)).y, -0.25, 0.35)
			else:
				target = -0.25 if grounded() else -0.12
		elif not grounded():
			target = -0.12
		_wheel_off[i] = AnimMath.damp(_wheel_off[i], target, 0.03, dt)
	# wheels, sprockets, idlers spin with their belt
	for i in 10:
		var side := 0 if i < 5 else 1
		var w := _wheels[i]
		w.position.y = WHEEL_Y + _wheel_off[i]
		w.rotation.x = -float(_travel[side]) / WHEEL_R
	for i in 2:
		_sprockets[i].rotation.x = -float(_travel[i]) / SPROCKET_R
		_idlers[i].rotation.x = -float(_travel[i]) / IDLER_R
		_rollers[i * 2].rotation.x = -float(_travel[i]) / 0.1
		_rollers[i * 2 + 1].rotation.x = -float(_travel[i]) / 0.1
	# belt links travel around the loop (the bottom run follows the suspended wheels)
	if anim_lod < AnimLod.FAR or _t < 0.2:
		_place_links()
	# hull: ground tilt from the suspension, squat/dive with acceleration, roll in turns, recoil rock
	var front := (_wheel_off[0] + _wheel_off[5]) * 0.5
	var rear := (_wheel_off[4] + _wheel_off[9]) * 0.5
	var left := 0.0
	var right := 0.0
	for k in 5:
		left += _wheel_off[k] / 5.0
		right += _wheel_off[k + 5] / 5.0
	var ground_pitch := atan2(front - rear, 4.0)
	var ground_roll := atan2(right - left, TRACK_X * 2.0)
	var goal := Vector3(clampf(accel * 0.012, -0.12, 0.12), (left + right) * 0.5, clampf(-fwd_speed * yaw_rate * 0.012, -0.08, 0.08))
	var h := _hull.step(goal, dt)
	var idle := 0.0
	if awake:
		idle = sin(_t * 37.0) * 0.006 + sin(_t * 23.0) * 0.004 # engine rumble
	else:
		idle = sin(_t * 1.6) * 0.03 - 0.05                     # asleep: slow breathing sag
	_body.position = Vector3(0, h.y + idle, 0)
	_body.rotation = Vector3(h.x + ground_pitch, 0.0, h.z + ground_roll)
	# turret (smoothed on clients, where the yaw arrives 20 times a second) + barrel recoil
	# the turret eases in and out of its slew and overshoots a touch when it stops (heavy, sprung)
	var tgt := _turret_vis + wrapf(_turret_yaw - _turret_vis, -PI, PI)
	_turret_vis = _tur_s.step(tgt, dt) if absf(tgt - _tur_s.x) < 1.2 else tgt
	if absf(tgt - _tur_s.x) >= 1.2:
		_tur_s.reset(tgt)
	_turret.rotation.y = _turret_vis
	var want_pitch := input.aim_pitch if participant else -0.08
	_barrel_pivot.rotation.x = AnimMath.damp(_barrel_pivot.rotation.x, clampf(want_pitch, -0.15, 0.6), 0.08, dt)
	if not Game.is_authority() and _net_fired:
		_net_fired = false
		_cannon_kick()
	var bk := _barrel_kick.step(0.0, dt)
	_barrel.position.z = clampf(-bk * 0.9, -0.1, 0.75)
	if input.alt_fire and participant:
		_barrel_pivot.position = Vector3(randf_range(-0.01, 0.01), 0.5 + randf_range(-0.01, 0.01), -1.0)
	else:
		_barrel_pivot.position = Vector3(0, 0.5, -1.0)
	# antenna whip: lags behind hull acceleration and turning, springs back
	if near:
		var sway := _ant.step(Vector3(clampf(accel * 0.04, -0.6, 0.6), 0.0, clampf(-fwd_speed * yaw_rate * 0.03, -0.5, 0.5)), dt)
		for k in _antenna.size():
			_antenna[k].rotation = Vector3(sway.x * (0.3 + 0.35 * k), 0.0, sway.z * (0.3 + 0.35 * k))
	# face
	if near:
		_face.awake = awake
		_face.focus = 1.0 if _since_fire < 0.6 or input.alt_fire else 0.0
		_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0)
		var look: Variant = null
		if awake:
			# the eyes follow the turret / aim
			look = Vector2(clampf(sin(_turret_vis) * -1.2, -1.0, 1.0), clampf(input.aim_pitch * 1.5, -1.0, 1.0))
		_face.update(dt, look)


func _place_links() -> void:
	var pitch_l := _path_len / float(LINKS)
	for i in 2:
		for j in LINKS:
			var p := _path_at(j * pitch_l + float(_travel[i]))
			var y := p.y
			if p.x >= WHEEL_Z[0] - 0.4 and p.x <= WHEEL_Z[4] + 0.4 and p.y < 0.3:
				y += _bottom_offset(i, p.x)
			var l := _links[i * LINKS + j]
			l.position = Vector3(l.position.x, y, p.x)
			l.rotation = Vector3(-p.z, 0.0, 0.0)


## Height offset of the bottom run at track position z: follows the nearest road wheels.
func _bottom_offset(side: int, z: float) -> float:
	var base := side * 5
	if z <= WHEEL_Z[0]:
		return _wheel_off[base]
	if z >= WHEEL_Z[4]:
		return _wheel_off[base + 4]
	var f := (z - WHEEL_Z[0]) / (WHEEL_Z[1] - WHEEL_Z[0])
	var k := clampi(int(f), 0, 3)
	return lerpf(_wheel_off[base + k], _wheel_off[base + k + 1], f - k)


func net_extra() -> Vector2:
	return Vector2(_turret_yaw, _barrel_pivot.rotation.x if _barrel_pivot else 0.0)


func apply_net_extra(v: Vector2, b: bool) -> void:
	_turret_yaw = v.x
	if b and not _net_fired_flag:
		_net_fired = true
	_net_fired_flag = b


var _net_fired_flag := false


## Replicated: "the cannon just fired" (drives recoil on clients).
func net_extra_bool() -> bool:
	return _since_fire < 0.15


func ammo_text() -> String:
	if _cannon_cd > 0.0:
		return "CANNON %d%%" % int((1.0 - _cannon_cd / CANNON_RELOAD) * 100.0)
	return "CANNON READY"


# --- death -------------------------------------------------------------------------------------

## Knocked out: the hull jumps, the turret pops off like a jack-in-the-box and the antenna whips away;
## the belts and wheels coast to a stop while it smokes.
func death_time() -> float:
	return 1.35


func death_face() -> Face:
	return _face


func _death_rig() -> Dictionary:
	var d := super._death_rig()
	d.lin = Vector3(velocity.x, 0.0, velocity.z) * 0.6 + Vector3.UP * 6.0
	d.ang = global_basis * Vector3(randf_range(-1.2, 1.2), randf_range(-0.8, 0.8), randf_range(-1.5, 1.5))
	d.mass = 4.0
	d.bounce = 0.3
	d.drops = [[_turret, Vector3.UP * 14.0 + global_basis * Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))]]
	if not _antenna.is_empty():
		d.drops.append([_antenna[0].get_parent(), Vector3.UP * 6.0 + global_basis.z * 4.0])
	return d


func _death_pose(dt: float, _t: float) -> void:
	# the belts coast down (no more drive)
	var fwd := velocity.dot(-global_basis.z)
	for i in 2:
		_travel[i] = float(_travel[i]) + fwd * dt * 0.3
	for i in 10:
		_wheels[i].rotation.x = -float(_travel[0 if i < 5 else 1]) / WHEEL_R
	if anim_lod == AnimLod.NEAR:
		_place_links()


## First person: which of our own parts the driver sees (see ToyViewmodel).
func vm_spec() -> Dictionary:
	return {"mode": "world", "parts": [[_barrel_pivot, 0.0]]}
