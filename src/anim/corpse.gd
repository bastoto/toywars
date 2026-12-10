class_name Corpse
extends RefCounted
## "Ragdoll-lite" for dying pawns: ONE cosmetic Jolt RigidBody3D (a box roughly the size of the body,
## debris layer: collides with the room and props, never with players) carries the whole body, and the
## pawn's visual follows it. The limbs flop on top procedurally (see Limp), so a soldier tips over its
## boot edge, rolls off a book or is blasted across the room by a grenade with real collisions, for the
## cost of one physics body instead of a dozen jointed ones.
## Local on every peer (started from the replicated death), never sent over the network. The body
## frees itself with a timed tween even if its owner disappears first.

var body: RigidBody3D
var offset := Transform3D.IDENTITY    ## pawn origin in body space (pawn xf = body xf * offset)
var floor_y := 0.0                    ## ground height under the body (refreshed every few frames)
var impact := 0.0                     ## speed lost this frame (an impact), for squash / limb kicks
var speed := 0.0
var age := 0.0
var must_fall := false                ## a tall body must not end up standing: tip it over when it settles
var _settled := false
var asleep := false                   ## settled and frozen: nothing left to follow
var _prev_v := Vector3.ZERO
var _ray_t := 0.0
var _rid_excl: Array[RID] = []

static var _phys := {}                ## bounce -> PhysicsMaterial (shared)
static var _shapes := {}
static var spawned := 0               ## dev: corpses started this session (online checks)              ## size key -> BoxShape3D (shared, bounded by the pawn kinds)


## Starts a corpse for `pawn`: a box of `size` whose centre sits at `center` (pawn local space).
## Returns null on a headless server or without a match (nothing to show).
## capsule: a rounded body (bipeds) that can't balance on its end; else a box (vehicles).
static func spawn(pawn: Node3D, size: Vector3, center: Vector3, lin: Vector3, ang: Vector3, mass := 1.0, bounce := 0.2, life := 6.0, capsule := false) -> Corpse:
	if DisplayServer.get_name() == "headless":
		return null
	var m := Game.match_node
	if m == null or not is_instance_valid(m) or m.fx_root == null:
		return null
	var c := Corpse.new()
	spawned += 1
	var b := RigidBody3D.new()
	b.collision_layer = Layers.DEBRIS
	b.collision_mask = Layers.WORLD | Layers.PROPS
	b.mass = mass
	b.continuous_cd = lin.length() > 9.0 # only blasts are fast enough to tunnel
	b.angular_damp = 0.6
	var bk := snappedf(bounce, 0.05)
	if not _phys.has(bk):
		var pm := PhysicsMaterial.new()
		pm.friction = 0.85
		pm.bounce = bk
		_phys[bk] = pm
	b.physics_material_override = _phys[bk]
	var key := "%s%.2f_%.2f_%.2f" % ["c" if capsule else "b", size.x, size.y, size.z]
	if not _shapes.has(key):
		if capsule:
			var cap := CapsuleShape3D.new()
			cap.radius = minf(size.x, size.z) * 0.5
			cap.height = maxf(size.y, cap.radius * 2.0 + 0.01)
			_shapes[key] = cap
		else:
			var sh := BoxShape3D.new()
			sh.size = size
			_shapes[key] = sh
	var cs := CollisionShape3D.new()
	cs.shape = _shapes[key]
	b.add_child(cs)
	m.fx_root.add_child(b)
	var pxf := pawn.global_transform
	b.global_transform = Transform3D(pxf.basis.orthonormalized(), pxf * center)
	if capsule:
		# tipping over the feet, not spinning about the middle: the centre moves with the rotation
		lin += ang.cross(pxf.basis.y.normalized() * size.y * 0.45)
	b.linear_velocity = lin
	b.angular_velocity = ang
	b.reset_physics_interpolation()
	c.body = b
	c.must_fall = capsule
	c.offset = Transform3D(Basis.IDENTITY, -center)
	c.floor_y = pxf.origin.y
	c._prev_v = lin
	var tw := b.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(b.queue_free)
	return c


func valid() -> bool:
	return body != null and is_instance_valid(body) and body.is_inside_tree()


## Where the pawn's origin is now (render-interpolated).
func pawn_xf() -> Transform3D:
	if not valid():
		return Transform3D.IDENTITY
	return body.get_global_transform_interpolated() * offset


## Call once per pose: measures impacts (sudden loss of speed) and refreshes the floor height.
func tick(dt: float) -> void:
	impact = 0.0
	if not valid() or dt <= 0.0:
		return
	age += dt
	var v := body.linear_velocity
	speed = v.length()
	var lost := _prev_v.length() - speed
	if lost > 1.5 and (_prev_v - v).length() > 2.0:
		impact = lost
	_prev_v = v
	if age > 0.45 and speed < 1.2 and body.angular_velocity.length() < 1.5:
		var up := body.global_basis.y.normalized()
		if must_fall and absf(up.y) > 0.75:
			# settled standing up (or on its head): tip it over
			var axis := up.cross(Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))).normalized()
			body.angular_velocity += axis * 2.5
			body.sleeping = false
		elif not _settled and age > 0.7:
			_settled = true
			body.angular_damp = 5.0 # lying: no rolling around like a log
		elif _settled and age > 1.6 and speed < 0.15:
			asleep = true
			body.freeze = true      # at rest: stop simulating it (and stop moving the pawn)
	_ray_t -= dt
	if _ray_t <= 0.0:
		_ray_t = 0.15
		var from := body.global_position
		var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, from + Vector3.DOWN * 30.0, Layers.SOLID)
		var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			floor_y = (hit.position as Vector3).y


## Extra spin / push (a wind-up toy finally tipping over).
func push(lin: Vector3, ang: Vector3) -> void:
	if valid():
		body.linear_velocity += lin
		body.angular_velocity += ang
		body.sleeping = false


func free_body() -> void:
	if valid():
		body.queue_free()
	body = null


static func clear_caches() -> void:
	_phys.clear()
	_shapes.clear()
