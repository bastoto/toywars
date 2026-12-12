class_name PhysicsProp
extends RigidBody3D
## A movable, breakable object with a realistic weight (books, blocks, chairs, cups...).
## Mass comes from its collision volume x material density (or an explicit mass), so a big wooden block is
## heavy and a beach ball is light. Weapons push it with impulses (momentum), toys shove it by momentum
## transfer, and enough damage shatters it into physical debris + particles.
##
## The physics policy of the whole game lives here (docs/PHYSICS.md): materials, damping, speed limits, and the
## only ways a script may push, move, freeze or let go of a prop:
##   hit() / kick() / twist()        momentum in, bounded speed out (weapons, blasts, melee)
##   shove()                         a pawn running into it
##   begin_scripted() / end_scripted()   a scripted move (a book sliding out of its shelf): it touches nothing
##   hold_at() / release_hold()      frozen in a pose (a book laid open), still solid
##   place_at_rest()                 put somewhere, asleep (a rebuilt room, a loaded save)
## Never set freeze, velocities or the transform of a prop from anywhere else: a frozen KINEMATIC body that is
## moved sweeps through the room at distance / tick and fires whatever it touches at up to the engine's limit.
##
## Units: 1 unit ~ 2.8 cm, so 1 unit^3 ~ 22 cm^3. Densities below are kg per unit^3. Gravity is 26 units/s^2
## for everything (project setting), the same as the pawns'.

const DENSITY := {
	"wood": 0.012,        ## solid wood (blocks, pencils)  ~0.55 g/cm3
	"wood_hollow": 0.0016, ## boxes and chests made of panels, cardboard boxes
	"paper": 0.011,       ## books ~0.5 g/cm3 average with covers
	"plastic": 0.0035,    ## hollow moulded plastic, glazed ceramic (chair, cup)
	"rubber": 0.0004,     ## inflatable ball, hollow rubber duck
	"metal": 0.02,
	"dense": 0.02,        ## small solid or full things: crayon wax, soap, fruit, a full can or mug
	"soft": 0.003,        ## cushions, folded towels, toilet rolls
}
## Two touching bodies combine as friction = min(a, b) and bounce = a + b (Godot's rule, Jolt follows it), and
## static geometry is friction 1, bounce 0. Two props add their bounce up: keep every value small.
const FRICTION := {"wood": 0.6, "wood_hollow": 0.6, "paper": 0.8, "plastic": 0.5, "rubber": 0.8, "metal": 0.45, "dense": 0.6, "soft": 0.9}
const BOUNCE := {"wood": 0.05, "wood_hollow": 0.04, "paper": 0.0, "plastic": 0.08, "rubber": 0.3, "metal": 0.04, "dense": 0.04, "soft": 0.0}
## Air drag (1/s). Light, big things lose speed faster.
const LIN_DAMP := {"rubber": 0.25, "soft": 0.3, "paper": 0.15}
const LIN_DAMP_DEFAULT := 0.1
## Spin drag (1/s). Physics engines have no rolling resistance: round things get more, or a kicked can rolls
## across the whole room.
const ANG_DAMP := {"rubber": 0.5, "soft": 2.0}
const ANG_DAMP_DEFAULT := 1.0
const ROLL_DAMP := 0.8

const MIN_MASS := 0.05            ## kg: nothing lighter (a 30 g prop got 40 units/s from one rifle bullet)
const MAX_MASS := 400.0
const MIN_KICK := 0.12            ## units/s: a hit that would add less does not even wake the prop
const MAX_KICK := 26.0            ## units/s one hit can add (a blast lifts a crayon ~13 units, not through the ceiling)
const MAX_KICKED_SPEED := 36.0    ## units/s repeated hits can bring a prop up to
const MAX_TWIST := 7.0            ## rad/s one hit can add
const MAX_SHOVE := 14.0           ## units/s a pawn can bring a prop up to by running into it
const MAX_RELEASE := 8.0          ## units/s a scripted move may hand over when it lets go
const MAX_RELEASE_SPIN := 3.0     ## rad/s
const CCD_BELOW := 2.4            ## props thinner than this get continuous collision (cheap in Jolt: only when fast)
const SLEEP_POLL := 10            ## physics frames between two looks at whether the engine put the prop to sleep
## kind -> the break look / sound of another kind
const BREAK_AS := {"dense": "plastic", "soft": "paper"}

var kind := "wood"
var phys := ""                    ## physical material when it is not `kind` (kind also picks the break look and sound)
var mass_kg := 0.0                ## > 0: this mass instead of volume x density
var max_hp := 100.0
var hp := 100.0
var debris_color := Color(0.75, 0.55, 0.35)
var prop_id := -1
var broken := false
var last_attacker := -1
var editor_mode := false
var scripted := false             ## in a scripted move (frozen, no collisions); still replicated to clients
var held := false                 ## frozen in a pose (hold_at)
var _net_xf := Transform3D()
var _net_has := false
var _crush_cd := 0.0
var push_resist := 1.0            ## what a pawn must overcome to shove it: mass x friction (round things roll: 15 % of that)
var _gyr2 := 1.0                  ## rough radius of gyration squared (units^2), for twist()
var _layer := 0
var _mask := 0


## kind: material key; hp: damage needed to break it; color: debris colour.
## opts: {"mass": kg, "phys": physical material} when the shape's volume x the kind's density is not the truth.
func setup(p_kind: String, p_hp: float, p_color: Color, opts := {}) -> PhysicsProp:
	kind = p_kind
	max_hp = p_hp
	hp = p_hp
	debris_color = p_color
	mass_kg = float(opts.get("mass", 0.0))
	phys = str(opts.get("phys", ""))
	return self


func material() -> String:
	return phys if phys != "" else kind


func _ready() -> void:
	add_to_group("props")
	collision_layer = Layers.PROPS
	collision_mask = Layers.WORLD | Layers.PROPS | Layers.PAWNS
	var mat := material()
	var pm := PhysicsMaterial.new()
	pm.friction = FRICTION.get(mat, 0.6)
	pm.bounce = BOUNCE.get(mat, 0.05)
	physics_material_override = pm
	mass = mass_kg if mass_kg > 0.0 else clampf(_volume() * float(DENSITY.get(mat, 0.01)), MIN_MASS, MAX_MASS)
	var box := _shape_bounds()
	var rolls := _round()
	_gyr2 = maxf(box.size.length_squared() / 18.0, 0.05)
	push_resist = mass * pm.friction * (0.15 if rolls else 1.0)
	linear_damp = LIN_DAMP.get(mat, LIN_DAMP_DEFAULT)
	angular_damp = float(ANG_DAMP.get(mat, ANG_DAMP_DEFAULT)) + (ROLL_DAMP if mat != "rubber" and rolls else 0.0)
	continuous_cd = minf(box.size.x, minf(box.size.y, box.size.z)) < CCD_BELOW
	can_sleep = true
	if editor_mode:
		freeze = true
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		return
	if not Game.is_authority():
		# network client: the server owns the physics, we just follow its transforms
		freeze = true
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		return
	# built at rest: asleep until something touches it (a room that left memory with this prop still moving
	# marks it, see House._restore_props)
	sleeping = not has_meta(&"tt_wake")
	# perf: a sleeping prop needs no _physics_process (100+ props, most of them asleep all match)
	sleeping_state_changed.connect(_on_sleep_state)
	_on_sleep_state()   # (built asleep: no per-tick callback until something wakes it)
	if mass > 0.4:
		contact_monitor = true
		max_contacts_reported = 2
		body_entered.connect(_on_body_entered)


## Total volume of the collision shapes (units^3).
func _volume() -> float:
	var v := 0.0
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape:
			var s: Shape3D = (c as CollisionShape3D).shape
			if s is BoxShape3D:
				var b := (s as BoxShape3D).size
				v += b.x * b.y * b.z
			elif s is CylinderShape3D:
				var cy := s as CylinderShape3D
				v += PI * cy.radius * cy.radius * cy.height
			elif s is SphereShape3D:
				var r := (s as SphereShape3D).radius
				v += 4.0 / 3.0 * PI * r * r * r
			elif s is CapsuleShape3D:
				var cp := s as CapsuleShape3D
				v += PI * cp.radius * cp.radius * cp.height
			elif s is ConvexPolygonShape3D:
				var pts := (s as ConvexPolygonShape3D).points
				if pts.size() > 0:
					var bb := AABB(pts[0], Vector3.ZERO)
					for p in pts:
						bb = bb.expand(p)
					v += bb.size.x * bb.size.y * bb.size.z * 0.65 # hull fills ~2/3 of its box
	return maxf(v, 1.0)


## A shape that rolls (sphere, cylinder, capsule).
func _round() -> bool:
	for c in get_children():
		if c is CollisionShape3D:
			var s := (c as CollisionShape3D).shape
			if s is SphereShape3D or s is CylinderShape3D or s is CapsuleShape3D:
				return true
	return false


## Bounding box of the enabled collision shapes, in body space.
func _shape_bounds() -> AABB:
	var box := AABB()
	var first := true
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null and not (c as CollisionShape3D).disabled:
			var cs := c as CollisionShape3D
			var s := cs.shape
			var local := AABB(Vector3.ONE * -0.5, Vector3.ONE)
			if s is BoxShape3D:
				local = AABB((s as BoxShape3D).size * -0.5, (s as BoxShape3D).size)
			elif s is CylinderShape3D:
				var ce := Vector3((s as CylinderShape3D).radius * 2.0, (s as CylinderShape3D).height, (s as CylinderShape3D).radius * 2.0)
				local = AABB(ce * -0.5, ce)
			elif s is SphereShape3D:
				var se := Vector3.ONE * (s as SphereShape3D).radius * 2.0
				local = AABB(se * -0.5, se)
			elif s is CapsuleShape3D:
				var pe := Vector3((s as CapsuleShape3D).radius * 2.0, (s as CapsuleShape3D).height, (s as CapsuleShape3D).radius * 2.0)
				local = AABB(pe * -0.5, pe)
			elif s is ConvexPolygonShape3D:
				var pts := (s as ConvexPolygonShape3D).points
				if pts.size() > 0:
					local = AABB(pts[0], Vector3.ZERO)
					for p in pts:
						local = local.expand(p)
			var b := cs.transform * local
			box = b if first else box.merge(b)
			first = false
	return box if not first else AABB(Vector3.ONE * -0.5, Vector3.ONE)


func _on_sleep_state() -> void:
	set_physics_process(not sleeping or not _can_idle())


## Whether the prop can skip _physics_process while asleep (BookProp: not while its leaves settle).
func _can_idle() -> bool:
	return true


func _physics_process(delta: float) -> void:
	_crush_cd -= delta
	if not Game.is_authority():
		if _net_has and not editor_mode:
			global_transform = global_transform.interpolate_with(_net_xf, 1.0 - exp(-18.0 * delta))
		return
	if global_position.y < -40.0:
		queue_free()
		return
	if sleeping or freeze:
		return
	# the engine's own sleep is not always reported back (a body that falls asleep keeps `sleeping` false,
	# with zero velocity: measured on whole piles). Ask it now and then: an unreported sleeper kept its
	# per-tick callback, its place in every network update and never recorded where it came to rest.
	# (Never put props to sleep by hand to "help" a pile settle: a body slept by a script is woken by its
	# neighbours on the next tick with a fresh sleep timer, and a pile handled that way never sleeps. Measured.)
	if (Engine.get_physics_frames() + prop_id) % SLEEP_POLL == 0 and PhysicsServer3D.body_get_state(get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING):
		rest()
		return
	# nothing leaves faster than a hit can make it, whatever threw it (a toy landing on the rim of a tilted
	# crock squeezes it out like a tiddlywink: a kinematic body pushes with unlimited force). Falls are free.
	var v := linear_velocity
	var hv2 := v.x * v.x + v.z * v.z
	if hv2 > MAX_KICKED_SPEED * MAX_KICKED_SPEED * 1.1 or v.y > MAX_KICKED_SPEED * 1.05:
		var k := minf(MAX_KICKED_SPEED / sqrt(maxf(hv2, 0.0001)), 1.0)
		linear_velocity = Vector3(v.x * k, minf(v.y, MAX_KICKED_SPEED), v.z * k)


## Wakes the prop / puts it to sleep from a script. `sleeping` set from a script emits no
## sleeping_state_changed (the engine only emits it for changes of its own): these do, so the per-tick
## callback, the batch (WorldBatch) and the book's rest pose all follow.
func wake() -> void:
	if sleeping:
		sleeping = false
		sleeping_state_changed.emit()
	set_physics_process(true)


func rest() -> void:
	if not sleeping:
		sleeping = true
		sleeping_state_changed.emit()
	_on_sleep_state()


## Weapons call this: impulse in kg*units/s (applied at `point`), damage in hit points.
func hit(damage: float, impulse: Vector3, point: Vector3, attacker_id := -1) -> void:
	if broken or not Game.is_authority():
		return
	if attacker_id >= 0:
		last_attacker = attacker_id
	if impulse != Vector3.ZERO:
		kick(impulse, point)
	if damage > 0.0:
		hp -= damage
		if hp <= 0.0:
			shatter()


## Momentum in, bounded speed out: one hit adds at most MAX_KICK units/s, repeated hits never bring the prop
## above MAX_KICKED_SPEED, and a hit too weak to matter does not wake it. Heavy props are untouched by the
## limits (a rifle round still only nudges a 2 kg book); they stop light ones leaving the room.
func kick(impulse: Vector3, point: Vector3) -> void:
	if freeze or broken or not Game.is_authority():
		return
	var dv := impulse / mass
	var n := dv.length()
	if n < MIN_KICK:
		return
	if n > MAX_KICK:
		dv *= MAX_KICK / n
	var v0 := Vector3.ZERO if sleeping else linear_velocity
	var v1 := (v0 + dv).limit_length(maxf(MAX_KICKED_SPEED, v0.length()))
	dv = v1 - v0
	if dv.length_squared() < 1.0e-6:
		return
	wake()
	apply_impulse(dv * mass, point - global_position)


## A turning push (blasts tumble what they throw): torque impulse in kg*units^2/s, at most MAX_TWIST rad/s.
func twist(torque_impulse: Vector3) -> void:
	if freeze or broken or not Game.is_authority():
		return
	var inertia := mass * _gyr2
	var dw := torque_impulse / inertia
	var n := dw.length()
	if n < 0.05:
		return
	if n > MAX_TWIST:
		dw *= MAX_TWIST / n
	wake()
	apply_torque_impulse(dw * inertia)


## A pawn runs into the prop: brings it up to `speed` along `n` (unit vector), never above MAX_SHOVE.
func shove(n: Vector3, speed: float, at: Vector3) -> void:
	if freeze or broken or not Game.is_authority():
		return
	var dv := minf(speed, MAX_SHOVE) - (0.0 if sleeping else linear_velocity.dot(n))
	if dv <= 0.05:
		return
	wake()
	apply_impulse(n * dv * mass, at - global_position)


# --- scripted moves, holds, placement ----------------------------------------------------------------------

## Server: starts a scripted move (a tween on global_transform). The prop is frozen as a STATIC body with no
## collision layer or mask: it pushes nothing and nothing pushes it, whatever it passes through.
func begin_scripted() -> void:
	if scripted or not Game.is_authority():
		return
	scripted = true
	_layer = collision_layer
	_mask = collision_mask
	collision_layer = 0
	collision_mask = 0
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	held = false
	if has_meta(&"tt_batch"):
		WorldBatch.prop_moved(self)


## Server: ends a scripted move where the prop is now. It becomes a real body again with the given (small)
## velocities and nothing left over from the script. Let go only where it overlaps nothing solid.
func end_scripted(lin := Vector3.ZERO, ang := Vector3.ZERO) -> void:
	if not scripted:
		return
	scripted = false
	collision_layer = _layer
	collision_mask = _mask
	freeze = false
	linear_velocity = lin.limit_length(MAX_RELEASE)
	angular_velocity = ang.limit_length(MAX_RELEASE_SPIN)
	wake()


## Server: freezes the prop in a pose (a book laid open). STATIC freeze: it jumps there, it does not sweep,
## and it stays solid (pawns stand on it, bullets hit it). Props it now overlaps are woken, so the solver
## moves them out gently instead of leaving them inside it.
func hold_at(xf: Transform3D) -> void:
	if not Game.is_authority():
		return
	if scripted:
		end_scripted()
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	held = true
	global_transform = xf
	if has_meta(&"tt_batch"):
		WorldBatch.prop_moved(self)
	if is_node_ready():
		wake_overlapping()   # (not while a rebuilt room restores it: everything there is being placed at rest)


## Server: lets a held prop go, at rest (gravity takes it from there).
func release_hold() -> void:
	if not held:
		return
	held = false
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	wake()


## Server: puts the prop somewhere at rest and asleep (a rebuilt room, a loaded save).
func place_at_rest(xf: Transform3D) -> void:
	if not Game.is_authority():
		return
	global_transform = xf
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	rest()
	if has_meta(&"tt_batch"):
		WorldBatch.prop_moved(self)


## Server, once a freshly built room is in the world: props built sunk into what they stand on (a stack laid
## across the edge of a rug, a block on a mat) are lifted clear of it. Left sunk, they popped out the first
## time something woke them. In build order, so a pile is seated from the bottom up.
static func seat_all(props: Array) -> void:
	for v in props:
		if v != null and is_instance_valid(v) and v is PhysicsProp:
			(v as PhysicsProp)._seat()


func _seat() -> void:
	if not Game.is_authority() or freeze or broken or editor_mode or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if not _sunk(space, 0.0) or not _sunk(space, 0.05):
		return   # standing on things, or a hair into them: fine as built
	var hi := 0.0
	for lift: float in [0.2, 0.4, 0.7]:
		if not _sunk(space, lift):
			hi = lift
			break
	if hi == 0.0:
		return   # not something a lift clears (built inside furniture: a placement to fix in the map)
	var lo := 0.05
	for i in 4:   # the smallest lift that clears it (to ~0.01): it rests on the rug, it does not hover over it
		var mid := (lo + hi) * 0.5
		if _sunk(space, mid):
			lo = mid
		else:
			hi = mid
	global_position += Vector3.UP * hi
	if has_meta(&"tt_batch"):
		WorldBatch.prop_moved(self)


## Whether the prop, raised by `lift`, is inside something solid (each shape tested 0.02 smaller all round).
func _sunk(space: PhysicsDirectSpaceState3D, lift: float) -> bool:
	for c in get_children():
		if not (c is CollisionShape3D) or (c as CollisionShape3D).shape == null or (c as CollisionShape3D).disabled:
			continue
		var sh := (c as CollisionShape3D).shape
		var thin := 1.0
		if sh is BoxShape3D:
			var bs := (sh as BoxShape3D).size
			thin = minf(bs.x, minf(bs.y, bs.z))
		elif sh is CylinderShape3D:
			thin = minf((sh as CylinderShape3D).radius * 2.0, (sh as CylinderShape3D).height)
		elif sh is SphereShape3D:
			thin = (sh as SphereShape3D).radius * 2.0
		elif sh is CapsuleShape3D:
			thin = (sh as CapsuleShape3D).radius * 2.0
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = sh
		var xf := (c as CollisionShape3D).global_transform
		xf.origin += Vector3.UP * lift
		q.transform = xf.scaled_local(Vector3.ONE * clampf(1.0 - 0.04 / maxf(thin, 0.3), 0.85, 0.996))
		q.collision_mask = Layers.WORLD | Layers.PROPS
		q.exclude = [get_rid()]
		if not space.intersect_shape(q, 1).is_empty():
			return true
	return false


## Wakes the props touching or overlapping this one right now (after a script put it somewhere, or took
## away what they rested on). shapes: the CollisionShape3D children to test (default: the enabled ones).
func wake_overlapping(shapes: Array = []) -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	for c in (get_children() if shapes.is_empty() else shapes):
		if not (c is CollisionShape3D) or (c as CollisionShape3D).shape == null or ((c as CollisionShape3D).disabled and shapes.is_empty()):
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = (c as CollisionShape3D).shape
		q.transform = (c as CollisionShape3D).global_transform
		q.collision_mask = Layers.PROPS
		q.exclude = [get_rid()]
		q.margin = 0.25
		for hit_d: Dictionary in space.intersect_shape(q, 8):
			var o: Object = hit_d.collider
			if o is PhysicsProp and not (o as PhysicsProp).freeze:
				(o as PhysicsProp).wake()


## Falling heavy things hurt whoever they land on.
func _on_body_entered(body: Node) -> void:
	if not (body is Pawn) or _crush_cd > 0.0:
		return
	var pw := body as Pawn
	var rel := linear_velocity - pw.velocity
	var momentum := rel.length() * mass
	# (thresholds follow the gravity: things fall 1.6x faster than when this was tuned at 9.8)
	if rel.length() > 11.5 and momentum > 16.0:
		_crush_cd = 0.4
		var dmg := minf(momentum * 0.55, 60.0)
		Combat.deal(pw, dmg, last_attacker, global_position, rel.normalized() * minf(momentum * 0.2, 18.0))
		Sfx.play_at("hit", global_position, 0.0)


## Breaks into debris. On the server it also tells clients (they play the same effect locally).
func shatter() -> void:
	if broken:
		return
	broken = true
	if Game.is_authority() and Game.match_node and Game.match_node.is_online():
		Game.match_node.broadcast_fx("prop_break", [prop_id])
	shatter_local()
	if Game.match_node:
		Game.match_node.unregister_prop(self)
	queue_free()


func shatter_local() -> void:
	var aabb := _local_aabb()
	var center := global_transform * aabb.get_center()
	var look: String = BREAK_AS.get(kind, kind)
	Debris.shatter(center, global_basis, aabb.size, debris_color, look, linear_velocity)
	Sfx.play_at("break_" + ("wood" if look.begins_with("wood") else look), center, 0.0, 0.1, 120.0, false)


func _local_aabb() -> AABB:
	var box := AABB()
	var first := true
	for c in get_children():
		if c is CollisionShape3D:
			var cs := c as CollisionShape3D
			if cs.disabled:
				continue
			var r: float = 1.0
			var ext := Vector3.ONE
			if cs.shape is BoxShape3D:
				ext = (cs.shape as BoxShape3D).size
			elif cs.shape is CylinderShape3D:
				r = (cs.shape as CylinderShape3D).radius
				ext = Vector3(r * 2, (cs.shape as CylinderShape3D).height, r * 2)
			elif cs.shape is SphereShape3D:
				r = (cs.shape as SphereShape3D).radius
				ext = Vector3.ONE * r * 2
			var b := AABB(cs.position - ext * 0.5, ext)
			box = b if first else box.merge(b)
			first = false
	return box


## Client: latest transform from the server.
func net_set(xf: Transform3D) -> void:
	if has_meta(&"tt_batch") and not xf.is_equal_approx(global_transform):
		WorldBatch.prop_moved(self) # perf: drawn from a merged chunk until it first moves
	_net_xf = xf
	if not _net_has:
		_net_has = true
		global_transform = xf
