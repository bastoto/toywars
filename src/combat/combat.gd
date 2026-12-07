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
	return true


## Instant ray weapon fired from `muzzle` toward `target`. Returns the hit dictionary (may be empty).
static func hitscan(shooter: Pawn, muzzle: Vector3, target: Vector3, damage: float, spread := 0.0, max_range := 350.0, impulse := 1.5, tracer := true) -> Dictionary:
	var dir := (target - muzzle).normalized()
	if spread > 0.0:
		var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
		dir = (b * Vector3(randf_range(-spread, spread), randf_range(-spread, spread), -1.0)).normalized()
	var space := shooter.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * max_range, Layers.WORLD | Layers.PAWNS, shooter._exclude_rids())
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
		Fx.impact(end, hit.normal, hit_pawn)
	if tracer:
		Fx.tracer(muzzle, end)
	return hit


## Radial damage with falloff and line-of-sight check.
static func explode(world_node: Node3D, pos: Vector3, radius: float, damage: float, attacker_id: int, knockback := 12.0, fx_scale := 1.0) -> void:
	Fx.explosion(pos, radius * fx_scale)
	if not Game.is_authority():
		return
	Sfx.play_at("explosion", pos, 2.0 + radius * 0.3)
	var space := world_node.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, pos)
	params.collision_mask = Layers.PAWNS
	var results := space.intersect_shape(params, 32)
	var seen := {}
	for r in results:
		var p: Object = r.collider
		if not (p is Pawn) or seen.has(p):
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
