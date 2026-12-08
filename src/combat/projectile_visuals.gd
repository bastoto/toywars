class_name ProjectileVisuals
extends RefCounted
## Builds the look of a projectile by name (used for network clients' cosmetic copies).


static func make(kind: String) -> Node3D:
	var vis := Node3D.new()
	match kind:
		"grenade":
			MeshGen.sphere(0.16, Mats.plastic(Color(0.25, 0.35, 0.2)), Vector3.ZERO, vis, 10).scale = Vector3(1, 1.25, 1)
		"shell":
			var shell := MeshGen.capsule(0.22, 0.9, Mats.plastic(Color(0.9, 0.75, 0.3), 0.3), Vector3.ZERO, vis)
			shell.rotation.x = PI * 0.5
			_glow(vis, Color(1.0, 0.6, 0.2), 0.25, Vector3(0, 0, 0.5))
		"bomb":
			var bomb := MeshGen.capsule(0.3, 1.2, Mats.plastic(Color(0.2, 0.2, 0.22), 0.4), Vector3.ZERO, vis)
			bomb.rotation.x = PI * 0.5
		"rocket":
			var r := MeshGen.cylinder(0.14, 0.9, Mats.plastic(Color(0.95, 0.25, 0.25)), Vector3.ZERO, vis, -1.0, 8)
			r.rotation.x = PI * 0.5
			_glow(vis, Color(1.0, 0.7, 0.2), 0.2, Vector3(0, 0, 0.55))
		"sparkle":
			_glow(vis, Color(1.0, 0.45, 0.85), 0.28, Vector3.ZERO)
			_glow(vis, Color(1.0, 0.95, 0.6), 0.16, Vector3(0, 0, 0.45))
		"star":
			# ninja throwing star: flat four-point shuriken with a hole, spinning (Projectile.spin)
			var st := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(4, 0.46, 0.14), 0.07, 0.025, "proj_star"), Mats.toy(Color(0.84, 0.87, 0.93), 0.18, "metal"), Vector3.ZERO, vis)
			st.rotation.x = PI * 0.5
			st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var hole := MeshGen.cylinder(0.07, 0.09, Mats.toy(Color(0.15, 0.15, 0.18), 0.3, "gloss"), Vector3.ZERO, vis, -1.0, 8)
			hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"cork":
			# pirate popgun cork on its string
			var ck := MeshGen.cylinder(0.2, 0.36, Mats.toy(Color(0.78, 0.6, 0.38), 0.7, "matte"), Vector3.ZERO, vis, 0.16, 12)
			ck.rotation.x = PI * 0.5
			ck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_:
			_glow(vis, Color(1, 1, 1), 0.2, Vector3.ZERO)
	return vis


static func _glow(parent: Node3D, c: Color, r: float, pos: Vector3) -> void:
	var s := MeshGen.sphere(r, Mats.emissive(c, 3.0), pos, parent, 8)
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
