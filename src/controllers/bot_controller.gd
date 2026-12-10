class_name BotController
extends PawnController
## AI player. Produces the same InputState a human would, so bots use every pawn exactly like players.
## Thinks a few times per second (staggered), steers every physics tick.

const THINK_INTERVAL := 0.25
const SIGHT_RANGE := 70.0
const TOY_INTEREST_RANGE := 45.0

var skill := 0.5

var _think_t := 0.0
var _target: Pawn = null
var _target_seen_t := 0.0
var _last_seen_pos := Vector3.ZERO
var _goal := Vector3.ZERO
var _goal_kind := "roam"
var _goal_urgent := false
var _goal_carry := false ## carrying the flag: run, only shoot what's in the way
var _goal_toy: Pawn = null
var _path := PackedVector3Array()
var _path_i := 0
var _repath_t := 0.0
var _stuck_t := 0.0
var _unstuck_t := 0.0
var _last_pos := Vector3.ZERO
var _strafe := 1.0
var _strafe_t := 0.0
var _reaction := 0.0
var _aim_err := Vector2.ZERO
var _toy_time := 0.0
var _fly_wp := Vector3.ZERO
var _fly_wp_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# fixed match seed (benchmarks, e.g. sc_switchbench): every bot makes the same choices each run
	var match_seed := int(Game.match_node.config.get("seed", 0)) if Game.match_node else 0
	if match_seed != 0:
		_rng.seed = hash(match_seed * 7919 + (participant.id if participant else 0))
	else:
		_rng.randomize()
	_think_t = _rng.randf() * THINK_INTERVAL
	if participant:
		skill = participant.bot_skill


func _match() -> Match:
	return Game.match_node


# --- perception -------------------------------------------------------------------

func _is_enemy_pawn(me: Pawn, other: Pawn) -> bool:
	if other == null or other == me or not other.alive:
		return false
	var op := other.participant
	if op == null:
		return false # sleeping toys are not threats
	if op == participant:
		return false
	return Teams.are_enemies(participant.team, op.team, participant.id, op.id)


func _can_see(me: Pawn, other: Pawn) -> bool:
	var from := me.global_position + Vector3.UP * 1.6
	var to := other.global_position + Vector3.UP * 1.0
	if from.distance_to(to) > SIGHT_RANGE:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SOLID)
	return me.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _pick_target(me: Pawn) -> void:
	var best: Pawn = null
	var best_score := INF
	for n in me.get_tree().get_nodes_in_group("pawns"):
		var o := n as Pawn
		if not _is_enemy_pawn(me, o):
			continue
		var d := me.global_position.distance_to(o.global_position)
		if d > SIGHT_RANGE:
			continue
		if not _can_see(me, o):
			continue
		var s := d + (0.0 if o == _target else 8.0)
		if s < best_score:
			best_score = s
			best = o
	if best and best != _target:
		_reaction = lerpf(0.7, 0.15, skill) + _rng.randf() * 0.2
	if best:
		_target = best
		_target_seen_t = 0.0
		_last_seen_pos = best.global_position
	elif _target and (not is_instance_valid(_target) or not _target.alive):
		_target = null


# --- thinking -------------------------------------------------------------------

func _think(me: Pawn) -> void:
	var m := _match()
	if m == null:
		return
	_pick_target(me)
	var in_toy := me.is_toy
	if in_toy:
		_toy_time += THINK_INTERVAL
		# bail out of a dying toy
		var bail := 0.3 if me.kind == "plane" else 0.15
		if me.health_ratio() < bail and _rng.randf() < 0.35:
			_want_possess = true
		# planes and toys pick goals near targets / objectives
	# goal selection: urgent objective > free toy > objective > target > hunt > roam
	var obj: Dictionary = m.mode.bot_objective(participant) if m.mode else {}
	if not obj.is_empty() and obj.has("eject_near") and in_toy and me.global_position.distance_to(obj.pos) < float(obj.eject_near):
		_want_possess = true # hop out: objectives (flags) are taken on foot
	_goal_urgent = false
	_goal_carry = obj.get("carry", false)
	if not obj.is_empty() and obj.get("urgent", false):
		_set_goal(obj.pos, "objective")
		_goal_urgent = true
		return
	var far_from_fight := _target == null or me.global_position.distance_to(_target.global_position) > 25.0
	if not in_toy and me is Trooper and far_from_fight and m.mode.can_possess(participant, null):
		var toy := _find_toy(me)
		if toy:
			_goal_toy = toy
			_set_goal(toy.global_position, "toy")
			return
	if not obj.is_empty() and _target == null:
		_set_goal(obj.pos, "objective")
		return
	if _target:
		_set_goal(_target.global_position, "target")
		return
	if _target_seen_t < 4.0 and _last_seen_pos != Vector3.ZERO:
		_set_goal(_last_seen_pos, "hunt")
		return
	if _goal_kind != "roam" or me.global_position.distance_to(_goal) < 4.0 or _repath_t > 12.0:
		_set_goal(_roam_point(me), "roam")


func _find_toy(me: Pawn) -> Pawn:
	var m := _match()
	var best: Pawn = null
	var best_d := TOY_INTEREST_RANGE
	for n in me.get_tree().get_nodes_in_group("toys"):
		var t := n as Pawn
		if t == null or not t.alive or t.occupant != null:
			continue
		var d := me.global_position.distance_to(t.global_position)
		# somebody else (a teammate) is already heading there? spread out a bit
		if _toy_claimed(t):
			continue
		if d < best_d and absf(t.global_position.y - me.global_position.y) < 8.0:
			best = t
			best_d = d
	if best == null:
		return null
	# don't always go for toys: some bots like to stay on foot
	var desire := 0.55 + 0.35 * skill
	if hash(participant.id * 31 + int(m.elapsed / 20.0)) % 100 > int(desire * 100.0):
		return null
	return best


func _toy_claimed(t: Pawn) -> bool:
	var m := _match()
	for p in m.participants:
		if p != participant and p.is_bot and p.controller is BotController:
			var bc := p.controller as BotController
			if bc._goal_kind == "toy" and bc._goal_toy == t:
				return true
	return false


func _roam_point(me: Pawn) -> Vector3:
	var m := _match()
	for i in 6:
		var p := m.nav_random_point()
		if p.distance_to(me.global_position) > 20.0:
			return p
	return m.nav_random_point()


func _set_goal(pos: Vector3, kind: String) -> void:
	var changed := kind != _goal_kind or pos.distance_to(_goal) > 3.0
	_goal = pos
	_goal_kind = kind
	if kind != "toy":
		_goal_toy = null
	if changed or _repath_t > 2.0:
		_path = PackedVector3Array()
		_path_i = 0


func _ensure_path(me: Pawn) -> void:
	if not _path.is_empty() and _repath_t < 2.0:
		return
	_repath_t = 0.0
	_path = _match().nav_path(me.global_position, _goal)
	_path_i = 1 if _path.size() > 1 else 0


func _next_waypoint(me: Pawn, reach: float) -> Vector3:
	_ensure_path(me)
	if _path.is_empty():
		return _goal
	while _path_i < _path.size() - 1:
		var wp := _path[_path_i]
		var flat := Vector2(wp.x - me.global_position.x, wp.z - me.global_position.z)
		if flat.length() < reach:
			_path_i += 1
		else:
			break
	return _path[mini(_path_i, _path.size() - 1)]


# --- per tick -------------------------------------------------------------------

var _want_possess := false
var _chute_toggle := false


func fill_input(pawn: Pawn, out: InputState, delta: float) -> void:
	out.move = Vector2.ZERO
	out.fire = false
	out.alt_fire = false
	out.jump = false
	out.crouch = false
	out.sprint = false
	out.fps_view = false
	if Game.match_node == null or Game.match_node.is_over():
		out.aim_yaw = aim_yaw
		out.aim_pitch = aim_pitch
		return
	_think_t -= delta
	_repath_t += delta
	_target_seen_t += delta
	_reaction = maxf(_reaction - delta, 0.0)
	if _think_t <= 0.0:
		_think_t = THINK_INTERVAL
		_think(pawn)
	if _target and (not is_instance_valid(_target) or not _target.alive):
		_target = null
	_update_stuck(pawn, delta)
	match pawn.kind:
		"plane":
			_drive_plane(pawn, out, delta)
		"tank", "racer":
			_drive_vehicle(pawn, out, delta)
		_:
			_drive_walker(pawn, out, delta)
	if _want_possess:
		out.possess = true
		_want_possess = false
	out.aim_yaw = aim_yaw
	out.aim_pitch = aim_pitch


func _update_stuck(me: Pawn, delta: float) -> void:
	var moved := me.global_position.distance_to(_last_pos)
	_last_pos = me.global_position
	if moved < 1.5 * delta and _goal_kind != "target" and me.global_position.distance_to(_goal) > 2.5:
		_stuck_t += delta
	else:
		_stuck_t = maxf(_stuck_t - delta * 2.0, 0.0)
	if _stuck_t > 1.2:
		_unstuck_t = 0.9
		_stuck_t = 0.0
		_strafe = -_strafe
		if _rng.randf() < 0.3:
			_path = PackedVector3Array()
			_set_goal(_roam_point(me), "roam")
	_unstuck_t = maxf(_unstuck_t - delta, 0.0)


## Turn the aim smoothly toward a world point (with skill-based error).
func _aim_at(me: Pawn, point: Vector3, delta: float, from_offset := Vector3(0, 1.6, 0)) -> float:
	var from := me.global_position + from_offset
	var d := point - from
	if d.length() < 0.01:
		return PI
	var want_yaw := atan2(-d.x, -d.z)
	var want_pitch := atan2(d.y, Vector2(d.x, d.z).length())
	if _rng.randf() < delta * 2.0:
		var noise := lerpf(0.12, 0.025, skill)
		_aim_err = Vector2(_rng.randfn(0.0, noise), _rng.randfn(0.0, noise * 0.6))
	want_yaw += _aim_err.x
	want_pitch += _aim_err.y
	var turn := lerpf(2.5, 9.0, skill) * delta
	var dy := wrapf(want_yaw - aim_yaw, -PI, PI)
	aim_yaw += clampf(dy, -turn, turn)
	aim_pitch += clampf(want_pitch - aim_pitch, -turn, turn)
	aim_pitch = clampf(aim_pitch, me.pitch_limits.x, me.pitch_limits.y)
	return absf(wrapf(want_yaw - aim_yaw, -PI, PI)) + absf(want_pitch - aim_pitch)


func _target_point(me: Pawn, projectile_speed := 0.0) -> Vector3:
	var p := _target.global_position + Vector3.UP * (1.0 if not _target.is_toy else 1.2)
	if projectile_speed > 0.0:
		var t := me.global_position.distance_to(p) / projectile_speed
		p += _target.velocity * t * lerpf(0.3, 0.9, skill)
	return p


# --- walkers (trooper, doll, teddy, robot, fighter toys) -----------------------------

func _drive_walker(me: Pawn, out: InputState, delta: float) -> void:
	# falling from high up: pull the parachute (toggle so the press registers as a new press)
	if me is Trooper and ((me as Trooper).can_open_chute() and me.velocity.y < -14.0):
		_chute_toggle = not _chute_toggle
		out.jump = _chute_toggle
	var reach := 1.4
	var wp := _next_waypoint(me, reach)
	var to := wp - me.global_position
	to.y = 0.0
	var dist_goal := me.global_position.distance_to(_goal)
	var move_dir := to.normalized() if to.length() > 0.3 else Vector3.ZERO
	# toy reached: hop in
	if _goal_kind == "toy" and _goal_toy and is_instance_valid(_goal_toy):
		if me.global_position.distance_to(_goal_toy.global_position) < _goal_toy.possess_radius * 0.8:
			if me is Trooper:
				_want_possess = true
				_toy_time = 0.0
	var fighting := _target != null and _target_seen_t < 0.6
	if fighting and _goal_kind == "objective" and _goal_urgent and move_dir != Vector3.ZERO:
		# on a mission (flag run, flag carry): don't turn round to duel, only shoot what's ahead and keep sprinting
		var tdir := _target.global_position - me.global_position
		tdir.y = 0.0
		if tdir.length() > 0.1 and move_dir.angle_to(tdir.normalized()) > (0.8 if _goal_carry else 1.2):
			fighting = false
	if fighting:
		var tp := _target_point(me)
		if me.kind == "teddy":
			# Pillow Bazooka rounds arc: lead the target and aim above it
			var dd := me.global_position.distance_to(tp)
			var tt := dd / 34.0
			tp = _target_point(me, 34.0) + Vector3.UP * maxf(0.5 * 26.0 * 0.75 * tt * tt - dd * 0.06, 0.0)
		elif me.kind == "doll":
			tp = _target_point(me, 72.0)
		var err := _aim_at(me, tp, delta)
		var d := me.global_position.distance_to(_target.global_position)
		# keep a comfortable range and strafe
		_strafe_t -= delta
		if _strafe_t <= 0.0:
			_strafe_t = _rng.randf_range(0.6, 1.6)
			_strafe = -_strafe if _rng.randf() < 0.6 else _strafe
		var fwd := Vector3(-sin(aim_yaw), 0, -cos(aim_yaw))
		var right := Vector3(cos(aim_yaw), 0, -sin(aim_yaw))
		var approach := 0.0
		var br := me.bot_range
		var melee := br < 6.0
		if d > br * 1.5 + 3.0:
			approach = 1.0
		elif d < br * 0.5 and not melee:
			approach = -0.6
		elif melee:
			approach = 1.0 if d > br else 0.2
		var dir := fwd * approach + right * _strafe * 0.8
		if _goal_kind == "objective" and _goal_urgent:
			# on a mission (flag run, hill, chase): keep running, shoot on the move
			dir = move_dir + right * _strafe * 0.15
			out.sprint = move_dir.dot(fwd) > 0.3
		elif _goal_kind == "objective":
			dir = dir * 0.4 + move_dir
		out.move = Vector2(dir.dot(right), dir.dot(fwd)).limit_length(1.0)
		var in_reach := d < (6.0 if melee else SIGHT_RANGE * 0.9)
		if _reaction <= 0.0 and err < lerpf(0.12, 0.06, skill) * (3.0 if melee else 1.0) and in_reach:
			out.fire = true
		if me.has_method("bot_combat"):
			# toys with their own tactics (FighterToy: knight, dino, monkey, ninja...)
			me.call("bot_combat", self, out, _target, d, err, delta)
		elif me is Trooper and d > 8.0 and d < 26.0 and _rng.randf() < delta * 0.25 * skill:
			out.alt_fire = true
		elif me.kind == "doll":
			if d < 11.0 and _rng.randf() < delta * 0.8:
				out.alt_fire = true # high-kick dash
			elif d < 4.5 and _rng.randf() < delta * 1.5:
				out.special = true # handbag bonk
		elif me.kind == "teddy":
			if d < 5.5:
				out.fire = false # too close for the bazooka: punch instead
				out.alt_fire = err < 0.6
			if d < 7.0 and _rng.randf() < delta * 0.6:
				out.special = true # ground slam
		elif me.kind == "robot" and d < 12.0 and _rng.randf() < delta * 0.5:
			out.alt_fire = true # hover away
		if _rng.randf() < delta * 0.4:
			out.jump = true
		if me.has_method("bot_special") and _rng.randf() < delta * 0.5:
			out.special = true
	else:
		if move_dir != Vector3.ZERO:
			var look := wp + Vector3.UP * 1.6
			_aim_at(me, look, delta)
			var fwd := Vector3(-sin(aim_yaw), 0, -cos(aim_yaw))
			var right := Vector3(cos(aim_yaw), 0, -sin(aim_yaw))
			out.move = Vector2(move_dir.dot(right), move_dir.dot(fwd)).limit_length(1.0)
			out.sprint = dist_goal > (3.0 if _goal_urgent else 15.0)
		aim_pitch = lerpf(aim_pitch, 0.0, delta * 2.0)
	if _unstuck_t > 0.0:
		out.jump = true
		out.move = Vector2(_strafe, 0.6)


# --- ground vehicles (tank, racer) ----------------------------------------------------

func _drive_vehicle(me: Pawn, out: InputState, delta: float) -> void:
	var is_racer := me.kind == "racer"
	var fighting := _target != null and _target_seen_t < 0.8
	var goal := _goal
	if fighting and is_racer:
		goal = _target.global_position # ram!
	var wp := goal if (fighting and is_racer) else _next_waypoint(me, 4.0)
	var to := wp - me.global_position
	to.y = 0.0
	var fwd := -me.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var ang := fwd.signed_angle_to(to.normalized(), Vector3.UP) if to.length() > 0.5 else 0.0
	var steer := clampf(ang * 2.0, -1.0, 1.0)
	var throttle := 1.0 if absf(ang) < 1.3 else 0.35
	if to.length() < 6.0 and not (fighting and is_racer):
		throttle = 0.3
	if fighting and not is_racer:
		var d := me.global_position.distance_to(_target.global_position)
		if d < 25.0:
			throttle = 0.0
	out.move = Vector2(-steer, throttle)
	if _unstuck_t > 0.0:
		out.move = Vector2(_strafe, -1.0)
	out.sprint = is_racer and fighting and absf(ang) < 0.3
	# aim
	if fighting:
		var err := _aim_at(me, _target_point(me, 75.0 if not is_racer else 55.0), delta, me.tps_pivot * 0.7)
		if _reaction <= 0.0 and err < 0.12:
			out.fire = true
			if not is_racer:
				out.alt_fire = _target.kind == "trooper"
	else:
		_aim_at(me, me.global_position + fwd * 20.0 + Vector3.UP * 2.0, delta, me.tps_pivot * 0.7)
	# leave the toy after a while if it's getting boring
	if _toy_time > 60.0 and _target == null and _rng.randf() < delta * 0.05:
		_want_possess = true


# --- plane ------------------------------------------------------------------------

func _drive_plane(me: Pawn, out: InputState, delta: float) -> void:
	var m := _match()
	var size: Vector3 = m.info.get("size", Vector3(144, 92, 112))
	var pos := me.global_position
	var fighting := _target != null and _target_seen_t < 1.0
	var aim_point: Vector3
	_fly_wp_t -= delta
	if fighting:
		aim_point = _target_point(me, 300.0)
		# pull up after a strafing pass
		if pos.distance_to(_target.global_position) < 10.0:
			aim_point = pos - me.global_basis.z * 30.0 + Vector3.UP * 20.0
	else:
		if _fly_wp_t <= 0.0 or pos.distance_to(_fly_wp) < 12.0:
			_fly_wp_t = 6.0
			_fly_wp = Vector3(_rng.randf_range(-size.x * 0.38, size.x * 0.38), _rng.randf_range(30.0, size.y * 0.7), _rng.randf_range(-size.z * 0.38, size.z * 0.38))
		aim_point = _fly_wp
	# wall avoidance: look ahead along the velocity
	var vel := me.velocity
	if vel.length() > 1.0:
		var ahead := pos + vel.normalized() * 26.0
		var q := PhysicsRayQueryParameters3D.create(pos, ahead, Layers.SOLID)
		var hit := me.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			var n: Vector3 = hit.normal
			aim_point = pos + (vel.normalized().bounce(n) * 0.5 + n + Vector3.UP * 0.6).normalized() * 30.0
	# keep away from floor and ceiling
	if pos.y < 10.0:
		aim_point.y = maxf(aim_point.y, pos.y + 20.0)
	if pos.y > size.y - 12.0:
		aim_point.y = minf(aim_point.y, pos.y - 15.0)
	var err := _aim_at(me, aim_point, delta * 1.4, Vector3.ZERO)
	out.move = Vector2(0, 0.4)
	if fighting:
		var d := pos.distance_to(_target.global_position)
		if _reaction <= 0.0 and err < 0.2 and d < 90.0:
			out.fire = true
		var flat := Vector2(_target.global_position.x - pos.x, _target.global_position.z - pos.z).length()
		if flat < 6.0 and pos.y > _target.global_position.y + 6.0:
			out.alt_fire = true
	if _toy_time > 75.0 and _rng.randf() < delta * 0.05 and pos.y < 20.0:
		_want_possess = true
