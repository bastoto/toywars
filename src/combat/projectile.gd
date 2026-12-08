class_name Projectile
extends Node3D
## Simulated projectile (shells, grenades, bombs, sparkles). Swept ray each tick, so it never tunnels.

var velocity := Vector3.ZERO
var gravity_scale := 0.0
var damage := 20.0
var splash_radius := 0.0       ## > 0 = explodes
var splash_damage := 0.0
var knockback := 10.0
var lifetime := 4.0
var fuse := -1.0               ## > 0 = explodes after this time even without hitting
var bounce := 0.0              ## 0..1 restitution for grenades
var attacker_id := -1
var shooter: Pawn = null
var visual: Node3D = null
var spin := Vector3.ZERO
var fx_scale := 1.0
var visual_kind := ""        ## for network replication (see ProjectileVisuals)
var blast_sound := ""        ## explosion sound family (Sfx.explosion; "" = by radius)
var cosmetic := false          ## client-side copy: no damage, no effects, just looks
var _age := 0.0
var _dead := false


func setup(from: Vector3, vel: Vector3, by: Pawn) -> Projectile:
	position = from
	velocity = vel
	shooter = by
	attacker_id = by.participant.id if by and by.participant else -1
	return self


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_age += delta
	velocity.y -= 26.0 * gravity_scale * delta
	var from := global_position
	var to := from + velocity * delta
	var space := get_world_3d().direct_space_state
	var excl: Array[RID] = []
	if cosmetic and _age < 0.12:
		global_position = to # don't hit the shooter's (lagged) body right at the muzzle
		return
	if is_instance_valid(shooter) and _age < 0.25:
		excl = shooter._exclude_rids()
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SOLID | Layers.PAWNS, excl)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit.collider
		if bounce > 0.0 and not (col is Pawn):
			var n: Vector3 = hit.normal
			velocity = velocity.bounce(n) * bounce
			global_position = (hit.position as Vector3) + n * 0.05
		else:
			_impact(hit.position, hit.normal, col)
			return
	else:
		global_position = to
	if velocity.length_squared() > 0.01 and visual and spin == Vector3.ZERO:
		var up := Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT
		visual.global_basis = Basis.looking_at(velocity.normalized(), up)
	elif visual:
		visual.rotate_x(spin.x * delta)
		visual.rotate_y(spin.y * delta)
	if fuse > 0.0 and _age >= fuse:
		_impact(global_position, Vector3.UP, null)
	elif _age >= lifetime:
		if splash_radius > 0.0:
			_impact(global_position, Vector3.UP, null)
		else:
			queue_free()


func _impact(pos: Vector3, normal: Vector3, col: Object) -> void:
	_dead = true
	if cosmetic:
		queue_free() # the server replicates the real impact/explosion
		return
	if col is Pawn and damage > 0.0 and Game.is_authority():
		Combat.deal(col as Pawn, damage, attacker_id, pos, velocity.normalized() * knockback * 0.5)
	elif col is PhysicsProp and Game.is_authority():
		(col as PhysicsProp).hit(damage, velocity.normalized() * damage * 0.6, pos, attacker_id)
	if splash_radius > 0.0:
		var at := pos + normal * 0.3
		if col is PhysicsProp:
			at = pos + velocity.normalized() * 1.2 # punches into the object, then detonates
		Combat.explode(Game.match_node, at, splash_radius, splash_damage, attacker_id, knockback, fx_scale, -1.0, true, blast_sound)
	else:
		Fx.impact(pos, normal, col is Pawn)
		if not (col is Pawn) and Game.is_authority():
			Sfx.surface(pos, col, normal, -5.0)
	queue_free()
