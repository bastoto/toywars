class_name Combat
extends RefCounted
## Damage rules, hitscan and explosions. Runs on the authority only; visuals go through Fx.


static func can_damage(attacker_id: int, victim: Pawn) -> bool:
	if victim == null or not victim.alive:
		return false
	var m := Game.match_node
	if m == null:
		return true
	if attacker_id < 0:
		return true # world / falls
	var victim_owner := victim.participant
	if victim_owner == null and victim.occupant == null:
		return true # idle toys can always be damaged
	var vid := victim_owner.id if victim_owner else -2
	if vid == attacker_id:
		return victim.is_toy # you can wreck your own toy, but not shoot yourself
	var attacker: Participant = m.get_participant(attacker_id)
	if attacker == null:
		return true
	if Teams.are_enemies(attacker.team, victim.team, attacker.id, vid):
		return true
	return m.config.get("friendly_fire", false)


static func deal(victim: Pawn, damage: float, attacker_id: int, point: Vector3, impulse := Vector3.ZERO) -> bool:
	if not can_damage(attacker_id, victim):
		return false
	victim.take_damage(damage, attacker_id, point, impulse)
	if impulse != Vector3.ZERO:
		victim.apply_knockback(impulse)
		victim._rest_n = 0   # (a resting toy simulates again: a knock without damage must still move it)
	return true


## Instant ray weapon fired from `muzzle` toward `target`. Returns the hit dictionary (may be empty).
## prop_impulse: momentum (kg*units/s) a bullet gives to physics props (realistic weights: a rifle
## round only nudges a 2 kg book, a big gun can tip it off a shelf).
static func hitscan(shooter: Pawn, muzzle: Vector3, target: Vector3, damage: float, spread := 0.0, max_range := 350.0, impulse := 1.5, tracer := true, prop_impulse := 1.2) -> Dictionary:
	var dir := (target - muzzle).normalized()
	if spread > 0.0:
		var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
		dir = (b * Vector3(randf_range(-spread, spread), randf_range(-spread, spread), -1.0)).normalized()
	var space := shooter.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * max_range, Layers.SOLID | Layers.PAWNS, shooter._exclude_rids())
	var hit := space.intersect_ray(q)
	var end := muzzle + dir * max_range
	var attacker_id := shooter.participant.id if shooter.participant else -1
	if not hit.is_empty():
		end = hit.position
		var col: Object = hit.collider
		var hit_pawn := col is Pawn
		if hit_pawn:
			if deal(col as Pawn, damage, attacker_id, end, dir * impulse):
				Sfx.play_at("hit", end, -6.0, 0.15)
		elif col is PhysicsProp:
			(col as PhysicsProp).hit(damage, dir * prop_impulse, end, attacker_id)
		Fx.impact(end, hit.normal, hit_pawn)
		if tracer and not hit_pawn:
			Sfx.surface(end, col, hit.normal, -3.0)
	if tracer:
		Fx.tracer(muzzle, end)
	if Game.match_node:
		Game.match_node.bark_near_miss(shooter, muzzle, end, hit.get("collider"))
	return hit


## Radial damage with falloff and line-of-sight check.
## prop_impulse < 0 = automatic: 3 * radius^2 kg*units/s at the centre (a tank shell throws
## a 2.6 kg wooden block, a rifle never could). What a prop makes of it is bounded by PhysicsProp.kick():
## at most MAX_KICK units/s per hit, whatever its weight (docs/PHYSICS.md).
static func explode(world_node: Node3D, pos: Vector3, radius: float, damage: float, attacker_id: int, knockback := 12.0, fx_scale := 1.0, prop_impulse := -1.0, show_fx := true, sound := "") -> void:
	if show_fx: # (wrecked toys: damage now, their own local explosion when they break apart)
		Fx.explosion(pos, radius * fx_scale)
	if not Game.is_authority():
		return
	if show_fx:
		Sfx.explosion(pos, radius * fx_scale, sound) # sound: the weapon's blast family (Projectile.blast_sound)
	var space := world_node.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, pos)
	params.collision_mask = Layers.PAWNS | Layers.PROPS
	var results := space.intersect_shape(params, 64)
	var seen := {}
	var j0 := prop_impulse if prop_impulse >= 0.0 else 3.0 * radius * radius
	for r in results:
		var p: Object = r.collider
		if seen.has(p):
			continue
		if p is PhysicsProp:
			seen[p] = true
			var prop := p as PhysicsProp
			var pc := prop.global_transform * prop.center_of_mass
			var fo := clampf(1.0 - pos.distance_to(pc) / (radius * 1.15), 0.0, 1.0)
			if fo > 0.0:
				var pd := (pc - pos).normalized()
				# push from slightly below the centre so things tumble and lift
				var push := (pd + Vector3.UP * 0.7 + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))).normalized() * j0 * fo
				prop.hit(damage * 0.7 * fo * fo, push, pc - pd * 0.3 + Vector3.DOWN * 0.3, attacker_id)
				if is_instance_valid(prop) and not prop.broken:
					prop.twist(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * j0 * fo * 0.6)   # (bounded: PhysicsProp.MAX_TWIST)
			continue
		if not (p is Pawn):
			continue
		seen[p] = true
		var pawn := p as Pawn
		var center := pawn.global_position + Vector3.UP * 0.8
		var dist := pos.distance_to(center)
		var falloff := clampf(1.0 - dist / radius, 0.0, 1.0)
		if falloff <= 0.0:
			continue
		# line of sight from the blast to the target (world only)
		var los := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.2, center, Layers.WORLD)
		if not space.intersect_ray(los).is_empty():
			falloff *= 0.35
		var dir := (center - pos).normalized()
		deal(pawn, damage * (0.35 + 0.65 * falloff), attacker_id, center, (dir + Vector3.UP * 0.6).normalized() * knockback * falloff)
