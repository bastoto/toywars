class_name ToyProjectile
extends Projectile
## A projectile with a soft "toy" impact instead of a fireball: glitter bolts, foam pillows.
## Splash damage falls off with distance (no line-of-sight test: it's a puff of foam), the impact
## shows a coloured burst (replicated to clients like every Fx) and a toy sound.
## Clients get the usual cosmetic copy (Projectile + ProjectileVisuals by visual_kind).

var burst_color := Color(1, 1, 1)
var burst_size := 1.0
var impact_sound := "hit"
var prop_push := 6.0                ## impulse on physics props in the splash (kg*units/s at the centre)


func _impact(pos: Vector3, normal: Vector3, col: Object) -> void:
	_dead = true
	if cosmetic:
		queue_free()
		return
	var push_dir := velocity.normalized()
	if Game.is_authority():
		if col is Pawn and damage > 0.0:
			Combat.deal(col as Pawn, damage, attacker_id, pos, push_dir * knockback * 0.5)
		elif col is PhysicsProp:
			(col as PhysicsProp).hit(damage * 0.5, push_dir * prop_push, pos, attacker_id)
		if splash_radius > 0.0:
			_soft_splash(pos + normal * 0.3, col)
	Fx.burst(pos + normal * 0.25, burst_color, burst_size)
	Sfx.play_at(impact_sound, pos, -2.0, 0.15)
	queue_free()


func _soft_splash(at: Vector3, direct: Object) -> void:
	var world := Game.match_node
	if world == null:
		return
	var shape := SphereShape3D.new()
	shape.radius = splash_radius
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.transform = Transform3D(Basis.IDENTITY, at)
	params.collision_mask = Layers.PAWNS | Layers.PROPS
	var seen := {}
	for r in world.get_world_3d().direct_space_state.intersect_shape(params, 24):
		var o: Object = r.collider
		if seen.has(o) or o == direct:
			continue
		seen[o] = true
		if o is Pawn:
			var pw := o as Pawn
			var c := pw.global_position + Vector3.UP * 0.8
			var f := clampf(1.0 - at.distance_to(c) / splash_radius, 0.0, 1.0)
			if f > 0.0:
				Combat.deal(pw, splash_damage * (0.4 + 0.6 * f), attacker_id, c, ((c - at).normalized() + Vector3.UP * 0.5).normalized() * knockback * f)
		elif o is PhysicsProp:
			var pp := o as PhysicsProp
			var f2 := clampf(1.0 - at.distance_to(pp.global_position) / (splash_radius * 1.2), 0.0, 1.0)
			if f2 > 0.0:
				pp.hit(splash_damage * 0.3 * f2, ((pp.global_position - at).normalized() + Vector3.UP * 0.6).normalized() * prop_push * f2, pp.global_position, attacker_id)
