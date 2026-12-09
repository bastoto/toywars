extends RefCounted
## Frames of the small passages between rooms (apartment, docs/HOUSE.md): the kitchen <-> living-room cat
## flap and the bathroom <-> kitchen floor vent. HouseShell.doorway hands a non-door opening over here.
## Doorway frame: x along the wall, y up, z out of the room (the room is z < 0); the opening runs from the
## room's inner face (z = 0) to the other room's (z = gap). The owner side (data.owner) builds the object:
## kitchen.cat_flap (cat_flap.gd) and bathroom.vent (vent.gd), or a still version with objects off.

const HOUSE_DIR := "res://src/map/house/"


static func build(root: Node3D, kind: String, w: float, h: float, t: float, data: Dictionary) -> void:
	var owner := bool(data.get("owner", false))
	match kind:
		"cat_flap":
			_flap_frame(root, w, h, t)
			if owner:
				if Interact.build_objects():
					load(HOUSE_DIR + "cat_flap.gd").make(root, w, h)
				else:
					_still_flap(root, w, h)
		"vent":
			_vent_frame(root, w, h, t)
			if owner:
				_duct(root, w, h, float(data.get("gap", 22.0)))
				if Interact.build_objects():
					load(HOUSE_DIR + "vent.gd").make(root, w, h)
				else:
					_still_grille(root, w, h, 0.0)
			else:
				# the far end's grille hangs off one screw (it pops out from inside)
				var g := _still_grille(root, w, h, 0.0)
				g.position = Vector3(w * 0.5 - 0.6, 0.6, -0.6)
				g.rotation = Vector3(0.0, 0.0, -1.25)


## White plastic cat-flap surround on the wall face and a tunnel lining through this room's wall.
static func _flap_frame(root: Node3D, w: float, h: float, t: float) -> void:
	var plastic := Mats.toy(Color(0.93, 0.92, 0.88), 0.4, "satin")
	var b := 1.6
	MeshGen.rbox(Vector3(w + b * 2.0, b, 1.0), 0.5, plastic, Vector3(0, h + b * 0.5, -0.4), root)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(b, h + b, 1.0), 0.5, plastic, Vector3(s * (w * 0.5 + b * 0.5), (h + b) * 0.5, -0.4), root)
	MeshGen.rbox(Vector3(w + b * 2.0, 0.5, 1.4), 0.2, plastic, Vector3(0, 0.25, -0.3), root)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.5, h, t), 0.1, plastic, Vector3(s * (w * 0.5 - 0.25), h * 0.5, t * 0.5), root)
	MeshGen.rbox(Vector3(w, 0.5, t), 0.1, plastic, Vector3(0, h - 0.25, t * 0.5), root)


static func _still_flap(root: Node3D, w: float, h: float) -> void:
	var smoke := Mats.toy(Color(0.55, 0.62, 0.68), 0.25, "gloss")
	MeshGen.rbox(Vector3(w - 1.0, h - 1.0, 0.4), 0.2, smoke, Vector3(0, h * 0.5, 0.6), root)


## Brushed-metal register frame on the wall face.
static func _vent_frame(root: Node3D, w: float, h: float, t: float) -> void:
	var metal := Mats.toy(Color(0.78, 0.79, 0.8), 0.35, "metal")
	var b := 1.4
	MeshGen.rbox(Vector3(w + b * 2.0, b, 0.8), 0.3, metal, Vector3(0, h + b * 0.5, -0.3), root)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(b, h + b, 0.8), 0.3, metal, Vector3(s * (w * 0.5 + b * 0.5), (h + b) * 0.5, -0.3), root)


## The duct across the void between the two rooms: galvanised floor, sides and roof (solid, walkable).
static func _duct(root: Node3D, w: float, h: float, gap: float) -> void:
	var metal := Mats.toy(Color(0.62, 0.64, 0.66), 0.45, "metal")
	var b := StaticBody3D.new()
	b.name = "Duct"
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	root.add_child(b)
	var zc := gap * 0.5
	var parts := [[Vector3(w + 1.0, 0.5, gap), Vector3(0, -0.25, zc)], [Vector3(w + 1.0, 0.5, gap), Vector3(0, h + 0.25, zc)]]
	for s in [-1.0, 1.0]:
		parts.append([Vector3(0.5, h, gap), Vector3(s * (w * 0.5 + 0.25), h * 0.5, zc)])
	for p in parts:
		MeshGen.rbox(p[0], 0.1, metal, p[1], b)
		PropCatalog.box_col(b, p[0], p[1])
	# seams every 6 units, a little dust
	var k := 1
	while k * 6.0 < gap:
		MeshGen.rbox(Vector3(w + 1.2, 0.2, 0.3), 0.05, Mats.toy(Color(0.5, 0.52, 0.54), 0.5, "metal"), Vector3(0, 0.05, k * 6.0), b)
		k += 1


## A slatted grille (z = 0: flush with the frame). Returns its node.
static func _still_grille(root: Node3D, w: float, h: float, z: float) -> Node3D:
	var g := Node3D.new()
	g.name = "Grille"
	g.position = Vector3(0, 0, z)
	root.add_child(g)
	grille_mesh(g, w, h)
	return g


static func grille_mesh(g: Node3D, w: float, h: float) -> void:
	var metal := Mats.toy(Color(0.86, 0.87, 0.88), 0.35, "metal")
	MeshGen.rbox(Vector3(w, 0.5, 0.5), 0.15, metal, Vector3(0, 0.25, 0), g)
	MeshGen.rbox(Vector3(w, 0.5, 0.5), 0.15, metal, Vector3(0, h - 0.25, 0), g)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.5, h, 0.5), 0.15, metal, Vector3(s * (w * 0.5 - 0.25), h * 0.5, 0), g)
	var n := int(h / 1.2)
	for i in n:
		var slat := MeshGen.rbox(Vector3(w - 0.8, 0.22, 0.9), 0.08, metal, Vector3(0, 0.9 + i * (h - 1.6) / maxf(n - 1, 1), 0), g)
		slat.rotation.x = 0.6
