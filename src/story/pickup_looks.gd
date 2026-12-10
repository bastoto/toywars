class_name PickupLooks
extends RefCounted
## Small procedural models for pickups and collectibles (shared meshes, library materials only).


static func build(look: String, parent: Node3D) -> void:
	match look:
		"button":
			var brown := Mats.toy(Color(0.32, 0.2, 0.13), 0.25, "gloss")
			var b := MeshGen.rcyl(0.45, 0.16, 0.06, brown, Vector3.ZERO, parent, 20)
			b.rotation.x = PI * 0.5
			for k in 4:
				var a := TAU * k / 4.0 + PI * 0.25
				MeshGen.rcyl(0.07, 0.2, 0.02, Mats.toy(Color(0.1, 0.06, 0.04), 0.5, "matte"), Vector3(cos(a) * 0.15, sin(a) * 0.15, 0), parent, 8).rotation.x = PI * 0.5
		"soldier":
			var g := Mats.toy(Color(0.33, 0.6, 0.25), 0.45, "satin")
			MeshGen.rcyl(0.32, 0.08, 0.03, g, Vector3(0, -0.45, 0), parent, 14)
			MeshGen.capsule(0.13, 0.5, g, Vector3(-0.07, -0.18, 0), parent)
			MeshGen.capsule(0.13, 0.5, g, Vector3(0.07, -0.18, 0), parent)
			MeshGen.capsule(0.17, 0.45, g, Vector3(0, 0.15, 0), parent)
			MeshGen.sphere(0.13, g, Vector3(0, 0.47, 0), parent, 12)
			MeshGen.sphere(0.15, g, Vector3(0, 0.53, 0), parent, 12).scale = Vector3(1.05, 0.55, 1.05)
			MeshGen.cylinder(0.035, 0.55, g, Vector3(0.18, 0.2, 0.12), parent, -1.0, 6).rotation.x = 0.5
		"gear":
			var brass := Mats.toy(Color(0.86, 0.66, 0.3), 0.25, "metal")
			var gm := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(10, 0.48, 0.38), 0.14, 0.03, "pickup_gear"), brass, Vector3.ZERO, parent)
			gm.rotation.x = 0.0
			MeshGen.rcyl(0.14, 0.22, 0.04, Mats.toy(Color(0.55, 0.4, 0.2), 0.4, "metal"), Vector3(0, 0, 0.04), parent, 12).rotation.x = PI * 0.5
		"page": # a folded journal page, cream paper with ink lines
			var paper := Mats.toy(Color(0.96, 0.92, 0.8), 0.6, "matte")
			MeshGen.rbox(Vector3(0.9, 0.05, 1.1), 0.02, paper, Vector3.ZERO, parent).rotation.z = 0.15
			for k in 3:
				MeshGen.rbox(Vector3(0.6, 0.06, 0.04), 0.01, Mats.toy(Color(0.25, 0.25, 0.45), 0.5, "matte"), Vector3(0.0, 0.01, -0.3 + k * 0.25), parent)
		"sticker":
			var star := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 0.5, 0.22), 0.06, 0.02, "pickup_star"), Mats.toy(Color(1.0, 0.45, 0.6), 0.3, "gloss"), Vector3.ZERO, parent)
			star.rotation.z = 0.2
		"key":
			var brass2 := Mats.toy(Color(0.9, 0.72, 0.32), 0.2, "metal")
			MeshGen.cylinder(0.07, 0.7, brass2, Vector3(0, -0.1, 0), parent, -1.0, 8)
			for s in [-1.0, 1.0]:
				var w := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(0, -0.18), Vector2(0.38, -0.26), Vector2(0.42, 0.22), Vector2(0, 0.16)]), 0.08, 0.03, "pickup_key_wing"), brass2, Vector3(0, 0.35, 0), parent)
				w.scale = Vector3(s, 1, 1)
		"battery":
			MeshGen.cylinder(0.22, 0.75, Mats.toy(Color(0.15, 0.15, 0.17), 0.35, "gloss"), Vector3.ZERO, parent, -1.0, 16)
			MeshGen.cylinder(0.225, 0.25, Mats.toy(Color(0.95, 0.65, 0.15), 0.3, "gloss"), Vector3(0, 0.22, 0), parent, -1.0, 16)
			MeshGen.cylinder(0.08, 0.1, Mats.toy(Color(0.8, 0.8, 0.82), 0.25, "metal"), Vector3(0, 0.42, 0), parent, -1.0, 8)
		"thread":
			MeshGen.cylinder(0.3, 0.5, Mats.toy(Color(0.85, 0.25, 0.3), 0.7, "matte"), Vector3.ZERO, parent, -1.0, 14)
			MeshGen.cylinder(0.38, 0.07, PropCatalog.wood(), Vector3(0, 0.28, 0), parent, -1.0, 14)
			MeshGen.cylinder(0.38, 0.07, PropCatalog.wood(), Vector3(0, -0.28, 0), parent, -1.0, 14)
		"walkie":
			# a kid's toy walkie-talkie, ~13 cm: yellow body, grille, antenna, a red talk button
			var y := Mats.toy(Color(1.0, 0.78, 0.2), 0.35, "gloss")
			var blk := Mats.toy(Color(0.14, 0.14, 0.16), 0.4, "gloss")
			MeshGen.rbox(Vector3(2.4, 4.2, 1.3), 0.5, y, Vector3(0, 2.1, 0), parent)
			MeshGen.rbox(Vector3(1.8, 1.6, 0.2), 0.2, blk, Vector3(0, 2.8, 0.62), parent)
			for k in 4:
				MeshGen.rbox(Vector3(1.4, 0.12, 0.1), 0.04, y, Vector3(0, 2.3 + k * 0.35, 0.72), parent)
			MeshGen.rcyl(0.35, 0.25, 0.08, Mats.toy(Color(0.9, 0.2, 0.2), 0.3, "gloss"), Vector3(0, 1.2, 0.68), parent, 12).rotation.x = PI * 0.5
			MeshGen.cylinder(0.12, 2.4, blk, Vector3(0.75, 5.3, 0), parent, 0.08, 8)
			MeshGen.sphere(0.2, blk, Vector3(0.75, 6.5, 0), parent, 8)
		"star":
			MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 0.5, 0.22), 0.16, 0.05, "pickup_star_big"), Mats.emissive(Color(1.0, 0.85, 0.35), 1.4), Vector3.ZERO, parent)
		_:
			MeshGen.sphere(0.32, Mats.emissive(Color(1.0, 0.85, 0.45), 1.2), Vector3.ZERO, parent, 14)
