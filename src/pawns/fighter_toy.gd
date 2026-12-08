class_name FighterToy
extends WalkerToy
## Base for the brawler action figures (knight, wind-up dino, cymbal monkey, ninja, pirate).
##
## Animation: each toy builds a pivot rig in _build() (baked into one skinned mesh by RigSkin) and
## poses it every render frame in _pose(): a Biped for the legs, a Face for the eyes, springs for hit
## flinches and follow-through, two-bone IK for the arms (reach()).
##
## Combat plumbing shared by every fighter:
##  * Moves: one-shot actions (swing, bite, clap, throw) on the `act` channel and movement tricks
##    (dash, flip, vault) on the `mv` channel. Starting one bumps a counter that is replicated in
##    net_extra(), so every peer plays the same anticipation -> strike -> follow-through from its own
##    clock (act_t / mv_t). The server alone decides hits (at the strike frame) and damage.
##  * fstate: up to 5 continuous per-toy state bits (blocking...) + the shared "staggered" bit.
##  * hud_val: one float with the toy's HUD state (ammo, cooldown), so clients show the real thing.
##  * melee_arc() / shockwave(): server sweeps that hurt enemy pawns and knock physics props.
##  * Toy plastic (Mats.toy finishes) that flashes on hits and takes the team colour (tmat/tteam).
##  * FighterFx: local cosmetic effects driven by the replicated moves (rings, puffs, flashes).

const ST_STUN := 32                 ## fstate bit: staggered (no attacks, wobbly)

# --- replicated move state ------------------------------------------------------------------
var act := 0                        ## one-shot move being played (per-toy ids 1..15, 0 = none)
var act_t := 99.0                   ## seconds since it started (advanced on every peer)
var act_seq := 0                    ## start counter: a new value means the move (re)started
var mv := 0                         ## movement trick (per-toy ids 1..7, 0 = none)
var mv_t := 99.0
var mv_seq := 0
var fstate := 0                     ## continuous state bits (per toy, + ST_STUN)
var hud_val := 0.0                  ## HUD state (see each toy's ammo_text)
var stun_t := 0.0                   ## server: staggered for this long

# --- animation ------------------------------------------------------------------------------
var ft_legs := Biped.new()
var ft_face := Face.new()
var ft_hit := Spring3.new(4.5, 0.35)        ## upper-body flinch (x pitch, y yaw, z roll)
var ft_land := Spring.new(4.0, 0.42)         ## landing dip (negative = compressed)
var ft_t := 0.0                              ## animation clock
var ft_breath := 0.0
var ft_root: Node3D                          ## whole-body pivot (flips, death, stagger wobble)
var ft_awake_t := 99.0                       ## seconds since a player jumped in
var ft_hurt_t := 99.0                        ## seconds since we last took damage (bots react to it)

var _ft_mats: Array[ShaderMaterial] = []
var _ft_hp := -1.0
var _ft_grounded := true
var _ft_net_seen := false
var _ft_exclude: Array[RID] = []
var _ft_dash_t := 0.0
var _ft_dash_v := Vector3.ZERO
var _ft_dash_hit := {}


func _ready() -> void:
	super._ready()
	_ft_exclude = [get_rid()]
	_ft_hp = health


# --- materials --------------------------------------------------------------------------------

## Toy plastic with a finish (gloss, satin, matte, soft, metal, rubber). flash = brightens on hits
## (gives this toy its own copy of the material); otherwise the shared cached material is used.
func tmat(c: Color, rough := 0.4, finish := "gloss", flash := true) -> ShaderMaterial:
	var shared := Mats.toy(c, rough, finish)
	if not flash:
		return shared
	var m := shared.duplicate() as ShaderMaterial
	m.set_meta("ft_base", c)
	_ft_mats.append(m)
	return m


## Team-coloured plastic: `idle` while asleep, the controlling team's colour when possessed.
func tteam(rough := 0.35, finish := "gloss", idle := Color(0.85, 0.85, 0.85)) -> ShaderMaterial:
	var m := tmat(idle, rough, finish)
	m.set_meta("ft_team", true)
	return m


func _ft_refresh_mats() -> void:
	if not alive:
		return # wrecked: the debris keeps the charred plastic
	var flashing := _flash_time > 0.0
	for m in _ft_mats:
		var c: Color = m.get_meta("ft_base")
		if m.has_meta("ft_team") and awake:
			c = tint_color
		if flashing:
			c = c.lerp(Color(1.0, 0.97, 0.9), 0.55)
		m.set_shader_parameter("albedo", c)


func _update_awake() -> void:
	var was := awake
	super._update_awake()
	if awake and not was:
		ft_awake_t = 0.0
	_ft_refresh_mats()


## The first seconds after jumping in: show the controls instead of the ammo line.
func ft_awake_hint() -> bool:
	return ft_awake_t < 4.5


## "[LMB]" on keyboard+mouse, "[ZR]" on a gamepad (for the HUD hint).
func ft_key(kb: String, pad: String) -> String:
	var p := participant
	return "[%s]" % (kb if p == null or p.device < 0 else pad)


func _update_flash() -> void:
	super._update_flash()
	_ft_refresh_mats()


## Wrecked: the death throes play in our own colours (see Toy), then our plastic chars as the toy
## breaks apart (the debris pieces share these materials; Debris only chars StandardMaterial3D parts).
func _on_destroyed() -> void:
	_flash_time = -1.0
	super._on_destroyed()


func _break_up() -> void:
	for m in _ft_mats:
		var c: Color = m.get_meta("ft_base")
		if m.has_meta("ft_team"):
			c = tint_color
		m.set_shader_parameter("albedo", c.darkened(0.7))
		m.set_shader_parameter("clearcoat_amount", 0.0)
	super._break_up()


func death_face() -> Face:
	return ft_face


# --- rig helpers ------------------------------------------------------------------------------

## A pivot node (becomes a bone when it carries geometry).
static func pv(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n


## A marker that is NOT a bone (muzzles, blade tips): a pivot without geometry.
static func marker(parent: Node3D, pos: Vector3) -> Node3D:
	return pv(parent, pos)


## Model-space transform of a pivot (walks up to `model`).
func ft_mxf(n: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent() as Node3D
	while p and p != model:
		xf = p.transform * xf
		p = p.get_parent() as Node3D
	return xf


## Two-bone arm IK in model space. `parent_m` = model transform of the arm's parent (chest).
## The upper arm `ua` hangs along -Y; fa.position / hand.position give the bone lengths.
## pole = direction the elbow points; hand_b = wanted model-space basis of the hand.
func reach(ua: Node3D, fa: Node3D, hand: Node3D, parent_m: Transform3D, wrist: Vector3, hand_b: Basis, pole: Vector3) -> void:
	var a := fa.position.length()
	var b := hand.position.length()
	var sh := parent_m * ua.position
	var elbow := AnimMath.two_bone_mid(sh, wrist, pole, a, b)
	var end := elbow + (wrist - elbow).normalized() * b
	var ua_b := AnimMath.limb_basis(elbow - sh, -pole)
	var fa_b := AnimMath.limb_basis(end - elbow, -pole)
	ua.basis = parent_m.basis.inverse() * ua_b
	fa.basis = ua_b.inverse() * fa_b
	hand.basis = fa_b.inverse() * hand_b.orthonormalized()


## Basis whose -Z points along `dir` (a blade, a muzzle) with +Y toward `up`.
static func aim_b(dir: Vector3, up := Vector3.UP) -> Basis:
	return AnimMath.look_basis(dir, up)


## Direction from yaw (+ = to the right of forward) and pitch (+ = up), model space.
static func yp(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


## Point on a cylinder around the chest: angle from forward (+ = right), height, radius.
static func cyl(c: Vector3, ang: float, h: float, r: float) -> Vector3:
	return c + Vector3(sin(ang) * r, h, -cos(ang) * r)


## Keyframe blend: k in 0..1 between a and b with smoothstep (vectors) — helper for swing paths.
static func kv(a: Vector3, b: Vector3, k: float) -> Vector3:
	return a.lerp(b, AnimMath.smooth01(k))


## Samples a keyframe track at time t: keys = [[t, v0, v1, ...], ...] sorted by time, values
## eased between keys (smoothstep). Before the first key the first key's values are returned.
static func sample(keys: Array, t: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var first: Array = keys[0]
	out.resize(first.size() - 1)
	if t <= float(first[0]):
		for i in out.size():
			out[i] = float(first[i + 1])
		return out
	for k in range(1, keys.size()):
		var b: Array = keys[k]
		if t <= float(b[0]) or k == keys.size() - 1:
			var a: Array = keys[k - 1]
			var u := AnimMath.smooth01((t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
			for i in out.size():
				out[i] = lerpf(float(a[i + 1]), float(b[i + 1]), u)
			return out
	return out


# --- moves ------------------------------------------------------------------------------------

## Server: start a one-shot move (replicated).
func start_act(id: int) -> void:
	act = id
	act_t = 0.0
	act_seq = (act_seq + 1) % 64
	_on_act(id)


## Server: start a movement trick (replicated).
func start_mv(id: int) -> void:
	mv = id
	mv_t = 0.0
	mv_seq = (mv_seq + 1) % 32
	_on_mv(id)


## Every peer, when a move starts (cosmetics: puffs, rings...). Override.
func _on_act(_id: int) -> void:
	pass


func _on_mv(_id: int) -> void:
	pass


## Seconds a move lasts (it is cleared afterwards). Override.
func _act_len(_id: int) -> float:
	return 0.5


func _mv_len(_id: int) -> float:
	return 0.5


## HUD value packing for clients. Override both (default: hud_val as is).
func _hud_pack() -> float:
	return hud_val


func _hud_unpack(v: float) -> void:
	hud_val = v


func net_extra() -> Vector2:
	var bits := act | (act_seq << 4) | (mv << 10) | (mv_seq << 13) | ((fstate & 63) << 18)
	return Vector2(float(bits), _hud_pack())


func apply_net_extra(v: Vector2, _b: bool) -> void:
	var bits := int(v.x)
	var a := bits & 15
	var aseq := (bits >> 4) & 63
	var m := (bits >> 10) & 7
	var mseq := (bits >> 13) & 31
	fstate = (bits >> 18) & 63
	if not _ft_net_seen:
		# first snapshot: adopt the counters without replaying old moves
		_ft_net_seen = true
		act_seq = aseq
		mv_seq = mseq
	if aseq != act_seq:
		act_seq = aseq
		act = a
		act_t = 0.0
		_on_act(a)
	if mseq != mv_seq:
		mv_seq = mseq
		mv = m
		mv_t = 0.0
		_on_mv(m)
	if fstate & ST_STUN != 0:
		act = 0
	_hud_unpack(v.y)


## Staggered (no attacks, slowed): roars, guard breaks. Server only.
func stagger(t: float) -> void:
	if not Game.is_authority() or not alive:
		return
	stun_t = maxf(stun_t, t)
	act = 0
	fstate |= ST_STUN


func stunned() -> bool:
	return fstate & ST_STUN != 0


func _animate(delta: float) -> void:
	if not alive:
		return
	act_t += delta
	mv_t += delta
	ft_awake_t += delta
	ft_hurt_t += delta
	if act != 0 and act_t > _act_len(act):
		act = 0
	if mv != 0 and mv_t > _mv_len(mv):
		mv = 0
	if Game.is_authority():
		stun_t = maxf(stun_t - delta, 0.0)
		if stun_t > 0.0:
			fstate |= ST_STUN
		else:
			fstate &= ~ST_STUN
	elif _ft_hp >= 0.0 and health < _ft_hp - 0.5:
		_hit_react(_ft_hp - health, Vector3.ZERO) # clients: flinch from the replicated health
		hit_squash(_ft_hp - health, Vector3.ZERO)
	_ft_hp = health


# --- server combat helpers -------------------------------------------------------------------

func attacker_id() -> int:
	return participant.id if participant else -1


## Server: sweep a sector (centre, flat forward, reach, half angle) for enemy pawns and physics props.
## Pawns take `damage` and are knocked along the swing (knock) and up (lift); props get `prop_push`
## kg*units/s. stagger_t > 0 also staggers fighter toys. Returns the pawns hit.
func melee_arc(center: Vector3, fwd: Vector3, reach_r: float, half_angle: float, damage: float, knock: float, lift: float, prop_push: float, stagger_t := 0.0, side_push := Vector3.ZERO) -> Array[Pawn]:
	var out: Array[Pawn] = []
	if not Game.is_authority() or not is_inside_tree():
		return out
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = reach_r
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = Layers.PAWNS | Layers.PROPS
	params.exclude = _exclude_rids()
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var aid := attacker_id()
	var seen := {}
	for r in space.intersect_shape(params, 32):
		var o: Object = r.collider
		if o == null or seen.has(o) or o == self:
			continue
		seen[o] = true
		var tp: Vector3
		var big := 0.0
		if o is Pawn:
			var pw := o as Pawn
			tp = pw.global_position + Vector3.UP * minf(pw.tps_pivot.y * 0.4, 2.5)
			big = 1.2
		elif o is PhysicsProp:
			var pr := o as PhysicsProp
			tp = pr.global_transform * pr.center_of_mass
			big = 2.0
		else:
			continue
		var to := tp - center
		var flat := Vector3(to.x, 0.0, to.z)
		# inside the sector (or practically touching us)
		if flat.length() > big and f.angle_to(flat.normalized()) > half_angle:
			continue
		# no hitting through walls
		var los := PhysicsRayQueryParameters3D.create(center, tp, Layers.WORLD, _exclude_rids())
		var block := space.intersect_ray(los)
		if not block.is_empty() and block.collider != o:
			continue
		var dir := flat.normalized() if flat.length() > 0.2 else f
		dir = (dir + side_push).normalized()
		if o is Pawn:
			var v := o as Pawn
			if Combat.deal(v, damage, aid, tp, dir * knock + Vector3.UP * lift):
				out.append(v)
				Fx.impact(tp - dir * 0.6, -dir, true)
				# hit-stop: both bodies hold the impact for a few frames (heavier blows hold longer)
				var hs := clampf(0.035 + damage * 0.0012, 0.04, 0.09)
				hit_stop(hs)
				v.hit_stop(hs * 0.9)
				if stagger_t > 0.0 and v is FighterToy:
					(v as FighterToy).stagger(stagger_t)
		else:
			(o as PhysicsProp).hit(damage * 0.6, (dir + Vector3.UP * 0.45).normalized() * prop_push, tp - dir * 0.3, aid)
	return out


## Server: radial blast in a cone (half_angle PI = all around): damage falls off with distance
## down to `min_frac` of `damage` at the edge.
func shockwave(center: Vector3, fwd: Vector3, radius: float, half_angle: float, damage: float, knock: float, lift: float, prop_push: float, stagger_t := 0.0, min_frac := 0.4) -> Array[Pawn]:
	var out: Array[Pawn] = []
	if not Game.is_authority() or not is_inside_tree():
		return out
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, center)
	params.collision_mask = Layers.PAWNS | Layers.PROPS
	params.exclude = _exclude_rids()
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var aid := attacker_id()
	var seen := {}
	for r in space.intersect_shape(params, 48):
		var o: Object = r.collider
		if o == null or seen.has(o) or o == self:
			continue
		seen[o] = true
		var tp: Vector3
		if o is Pawn:
			tp = (o as Pawn).global_position + Vector3.UP * 1.0
		elif o is PhysicsProp:
			tp = (o as PhysicsProp).global_transform * (o as PhysicsProp).center_of_mass
		else:
			continue
		var to := tp - center
		var flat := Vector3(to.x, 0.0, to.z)
		if half_angle < PI and flat.length() > 1.5 and f.angle_to(flat.normalized()) > half_angle:
			continue
		var fo := clampf(1.0 - to.length() / (radius * 1.1), 0.0, 1.0)
		if fo <= 0.0:
			continue
		var dir := flat.normalized() if flat.length() > 0.2 else f
		var los := PhysicsRayQueryParameters3D.create(center, tp, Layers.WORLD, _exclude_rids())
		var block := space.intersect_ray(los)
		if not block.is_empty() and block.collider != o:
			fo *= 0.3
		if o is Pawn:
			var v := o as Pawn
			if Combat.deal(v, damage * (min_frac + (1.0 - min_frac) * fo), aid, tp, dir * knock * (0.4 + 0.6 * fo) + Vector3.UP * lift * (0.5 + 0.5 * fo)):
				out.append(v)
				if stagger_t > 0.0 and v is FighterToy:
					(v as FighterToy).stagger(stagger_t * (0.5 + 0.5 * fo))
		else:
			var prop := o as PhysicsProp
			prop.hit(damage * 0.4 * fo, (dir + Vector3.UP * 0.6).normalized() * prop_push * fo, tp - dir * 0.3, aid)
	return out


## Server: dash along `vel` for `time` seconds (velocity is held; pawns we run into get _on_dash_hit).
func dash_start(vel: Vector3, time: float) -> void:
	_ft_dash_t = time
	_ft_dash_v = vel
	_ft_dash_hit.clear()
	if vel.y > 0.0:
		velocity.y = vel.y


func dashing() -> bool:
	return _ft_dash_t > 0.0


## Server, from _abilities: keeps the dash going. Returns true while dashing.
func dash_tick(delta: float) -> bool:
	if _ft_dash_t <= 0.0:
		return false
	_ft_dash_t -= delta
	velocity.x = _ft_dash_v.x
	velocity.z = _ft_dash_v.z
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var o := c.get_collider()
		if o and not _ft_dash_hit.has(o) and (o is Pawn or o is PhysicsProp):
			_ft_dash_hit[o] = true
			_on_dash_hit(o, c.get_position())
	if _ft_dash_t <= 0.0:
		velocity.x *= 0.35
		velocity.z *= 0.35
	return true


## Server: the dash ran into a pawn or prop. Override.
func _on_dash_hit(_o: Object, _at: Vector3) -> void:
	pass


# --- animation helpers ------------------------------------------------------------------------

## Legs (Biped) + landing spring + footsteps. Call first in _pose.
func pose_legs(dt: float, xf: Transform3D, near: bool, ground_ok := true) -> void:
	ft_legs.space = get_world_3d().direct_space_state if near else null
	ft_legs.exclude = _ft_exclude
	var g := grounded()
	ft_legs.update(xf, velocity, g and ground_ok, dt)
	if g and not _ft_grounded:
		ft_land.kick(-2.6 - clampf(-velocity.y * 0.05, 0.0, 2.0))
		if near:
			_on_land()
	_ft_grounded = g
	ft_land.step(0.0, dt)
	if ft_legs.step_event >= 0 and near and Vector2(velocity.x, velocity.z).length() > 1.2:
		_on_step(ft_legs.step_event, ft_legs.foot_world(ft_legs.step_event))


## Local footstep (sound, dust). Override for heavy feet.
func _on_step(_foot: int, at: Vector3) -> void:
	Sfx.play_at("step", at, -9.0, 0.12, 50.0, false)


func _on_land() -> void:
	pass


## Face: awake, focus, health; gaze toward the aim (or free when calm).
func pose_face(dt: float, focus: float, look: Variant = null) -> void:
	ft_face.awake = awake
	ft_face.focus = clampf(focus, 0.0, 1.0)
	ft_face.tired = clampf(1.0 - health_ratio() * 2.0, 0.0, 1.0)
	ft_face.update(dt, look)


func _hit_react(amount: float, dir: Vector3) -> void:
	ft_hurt_t = 0.0
	var k := clampf(amount / (max_health * 0.12), 0.2, 1.0)
	var d := dir if dir != Vector3.ZERO else Vector3(randf_range(-1, 1), 0, -1).normalized()
	ft_hit.kick(Vector3(-d.z * 10.0 - 3.0, -d.x * 9.0, d.x * 7.0) * k)
	ft_face.hurt = minf(ft_face.hurt + 0.5 + k * 0.5, 1.0)


## Breathing offset (small, slower when calm). Advance once per pose.
func breath(dt: float, rate := 0.3, amp := 0.015) -> float:
	ft_breath += dt * TAU * rate
	return sin(ft_breath) * amp


# --- bots -------------------------------------------------------------------------------------

## Called by BotController while fighting with this toy, after it set movement and the default fire
## decision: adjust `out` (fire, alt_fire, special, jump, sprint, move). Override per toy.
func bot_combat(_bot: Node, _out: InputState, _target: Pawn, _dist: float, _aim_err: float, _delta: float) -> void:
	pass


## The bot has reacted to its target (its reaction delay is over): may attack.
static func bot_ready(bot: Node) -> bool:
	return float(bot.get("_reaction")) <= 0.0


## True when `p` is a ranged threat (bots block / dodge against these).
static func is_ranged(p: Pawn) -> bool:
	if p == null:
		return false
	return p.bot_range > 8.0
