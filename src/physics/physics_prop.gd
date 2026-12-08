class_name PhysicsProp
extends RigidBody3D
## A movable, breakable object with a realistic weight (books, blocks, chairs, cups...).
## Mass comes from its collision volume x material density, so a big wooden block is heavy and a
## beach ball is light. Weapons push it with impulses (momentum), toys shove it by momentum transfer,
## and enough damage shatters it into physical debris + particles.
##
## Units: 1 unit ~ 2.8 cm, so 1 unit^3 ~ 22 cm^3. Densities below are kg per unit^3.

const DENSITY := {
	"wood": 0.012,        ## solid wood (blocks, pencils)  ~0.55 g/cm3
	"wood_hollow": 0.0016, ## boxes and chests made of panels
	"paper": 0.011,       ## books ~0.5 g/cm3 average with covers
	"plastic": 0.0035,    ## hollow moulded plastic (chair, cup)
	"rubber": 0.0004,     ## inflatable ball
	"metal": 0.02,
}
const FRICTION := {"wood": 0.7, "wood_hollow": 0.7, "paper": 0.8, "plastic": 0.45, "rubber": 0.9, "metal": 0.4}
const BOUNCE := {"wood": 0.15, "wood_hollow": 0.1, "paper": 0.0, "plastic": 0.25, "rubber": 0.8, "metal": 0.1}

var kind := "wood"
var max_hp := 100.0
var hp := 100.0
var debris_color := Color(0.75, 0.55, 0.35)
var prop_id := -1
var broken := false
var last_attacker := -1
var editor_mode := false
var _net_xf := Transform3D()
var _net_has := false
var _crush_cd := 0.0


## kind: material key; hp: damage needed to break it; color: debris colour.
func setup(p_kind: String, p_hp: float, p_color: Color) -> PhysicsProp:
	kind = p_kind
	max_hp = p_hp
	hp = p_hp
	debris_color = p_color
	return self


func _ready() -> void:
	add_to_group("props")
	collision_layer = Layers.PROPS
	collision_mask = Layers.WORLD | Layers.PROPS | Layers.PAWNS
	var pm := PhysicsMaterial.new()
	pm.friction = FRICTION.get(kind, 0.6)
	pm.bounce = BOUNCE.get(kind, 0.1)
	physics_material_override = pm
	mass = clampf(_volume() * float(DENSITY.get(kind, 0.01)), 0.03, 400.0)
	linear_damp = 0.05
	angular_damp = 0.4 if kind != "rubber" else 0.2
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
	sleeping = true
	# perf: a sleeping prop needs no _physics_process (100+ props, most of them asleep all match)
	sleeping_state_changed.connect(_on_sleep_state)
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


func _on_sleep_state() -> void:
	set_physics_process(not sleeping or not _can_idle())


## Whether the prop can skip _physics_process while asleep (BookProp: not while its leaves settle).
func _can_idle() -> bool:
	return true


func _physics_process(delta: float) -> void:
	_crush_cd -= delta
	if not Game.is_authority() and _net_has and not editor_mode:
		global_transform = global_transform.interpolate_with(_net_xf, 1.0 - exp(-18.0 * delta))
	elif global_position.y < -40.0 and Game.is_authority():
		queue_free()


## Weapons call this: impulse in kg*units/s (applied at `point`), damage in hit points.
func hit(damage: float, impulse: Vector3, point: Vector3, attacker_id := -1) -> void:
	if broken or not Game.is_authority():
		return
	if attacker_id >= 0:
		last_attacker = attacker_id
	if impulse != Vector3.ZERO:
		sleeping = false
		apply_impulse(impulse, point - global_position)
	if damage > 0.0:
		hp -= damage
		if hp <= 0.0:
			shatter()


## Falling heavy things hurt whoever they land on.
func _on_body_entered(body: Node) -> void:
	if not (body is Pawn) or _crush_cd > 0.0:
		return
	var pw := body as Pawn
	var rel := linear_velocity - pw.velocity
	var momentum := rel.length() * mass
	if rel.length() > 7.0 and momentum > 10.0:
		_crush_cd = 0.4
		var dmg := momentum * 0.9
		Combat.deal(pw, dmg, last_attacker, global_position, rel.normalized() * minf(momentum * 0.3, 18.0))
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
	Debris.shatter(center, global_basis, aabb.size, debris_color, kind, linear_velocity)
	Sfx.play_at("break_" + ("wood" if kind.begins_with("wood") else kind), center, 0.0, 0.1, 120.0, false)


func _local_aabb() -> AABB:
	var box := AABB()
	var first := true
	for c in get_children():
		if c is CollisionShape3D:
			var cs := c as CollisionShape3D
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
