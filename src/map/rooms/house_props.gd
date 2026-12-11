class_name HouseProps
extends RefCounted
## Furniture and props of the other rooms of the house (kitchen, bathroom, living room) and the
## per-theme room decor. Hooked into PropCatalog.build (and the editor's labels) and RoomPreview.
## Same conventions as PropCatalog: a prop's front faces +Z, 1 unit ~ 2.8 cm, static furniture is a
## StaticBody3D on the WORLD layer (walkable, baked into the bots' nav mesh), small things are
## PhysicsProps, piles are a Node3D holding several PhysicsProps.

## type -> [label, default params]   (editor palette names and defaults)
const CATALOG := {
	# shared
	"board_ramp": ["Board Ramp", {"length": 30.0, "height": 16.0, "width": 8.0, "style": "plank"}],
	"drape": ["Draped Cloth Ramp", {"length": 24.0, "height": 20.0, "width": 16.0}],
	# kitchen
	"counter": ["Kitchen Counter", {"length": 80.0}],
	"wall_cabinet": ["Wall Cabinets", {"length": 40.0}],
	"range_hood": ["Cooker Hood", {}],
	"fridge": ["Fridge", {}],
	"kitchen_table": ["Kitchen Table", {}],
	"high_chair": ["High Chair", {}],
	"dog_bed": ["Dog Bed", {}],
	"kchair": ["Kitchen Chair", {}],
	"cereal": ["Cereal Box", {"brand": 0}],
	"cereal_stack": ["Cereal Boxes", {"count": 3}],
	"can": ["Soup Can", {}],
	"can_stack": ["Can Pyramid", {}],
	"canister": ["Canister", {"label": 0}],
	"mug": ["Mug", {}],
	"fruit": ["Fruit", {"kind": "apple"}],
	"fruit_bowl": ["Fruit Bowl", {}],
	"pot": ["Cooking Pot", {}],
	"rolling_pin": ["Rolling Pin", {}],
	"milk": ["Milk Carton", {}],
	"pet_bowl": ["Pet Bowl", {"water": false}],
	"trash_bin": ["Pedal Bin", {}],
	"toaster": ["Toaster", {}],
	"kettle": ["Kettle", {}],
	"utensil_crock": ["Utensil Crock", {}],
	"microwave": ["Microwave", {}],
	"radio": ["Radio", {}],
	"washing_machine": ["Washing Machine", {}],
	# bathroom
	"bathtub": ["Bathtub", {}],
	"toilet": ["Toilet", {}],
	"vanity": ["Vanity Sink", {}],
	"towel_rail": ["Towel Rail", {"width": 24.0}],
	"laundry_basket": ["Laundry Basket", {}],
	"bath_scale": ["Bathroom Scale", {}],
	"bath_mat": ["Bath Mat", {"size": [30, 20], "color": "#8fd0d8"}],
	"wall_shelf": ["Wall Shelf", {"width": 26.0}],
	"tp_roll": ["Toilet Roll", {}],
	"tp_stack": ["Toilet Roll Pyramid", {"rows": 3}],
	"shampoo": ["Shampoo Bottle", {"kind": 0}],
	"soap": ["Soap Bar", {}],
	"toothbrush_cup": ["Toothbrush Cup", {}],
	"duck": ["Rubber Duck", {"size": 1.0}],
	"towel_stack": ["Folded Towels", {}],
	"toilet_brush": ["Toilet Brush", {}],
	# living room
	"sofa": ["Sofa", {}],
	"armchair": ["Armchair", {}],
	"coffee_table": ["Coffee Table", {}],
	"tv_stand": ["TV + Stand", {}],
	"fireplace": ["Fireplace", {}],
	"bookcase": ["Bookcase", {}],
	"piano": ["Upright Piano", {}],
	"piano_bench": ["Piano Bench", {}],
	"floor_lamp": ["Floor Lamp", {}],
	"big_plant": ["Big Plant", {}],
	"radiator": ["Radiator", {"width": 40.0}],
	"big_rug": ["Living Room Rug", {"size": [120, 84]}],
	"cushion": ["Cushion", {"color": "#f2c14e"}],
	"game_box": ["Board Game", {"kind": 0}],
	"game_stack": ["Board Game Stack", {"count": 3}],
	"brick": ["Building Brick", {"color": 0}],
	"brick_tower": ["Brick Tower", {"levels": 5}],
	"remote": ["TV Remote", {}],
	"vase": ["Flower Vase", {}],
}

## Fixed furniture (static bodies, walkable, part of the nav mesh).
const STATIC_TYPES := ["board_ramp", "drape", "counter", "wall_cabinet", "range_hood", "fridge", "kitchen_table",
	"high_chair", "dog_bed", "bathtub", "toilet", "vanity", "towel_rail", "laundry_basket", "bath_scale", "bath_mat",
	"wall_shelf", "sofa", "armchair", "coffee_table", "tv_stand", "fireplace", "bookcase", "piano", "piano_bench",
	"floor_lamp", "big_plant", "radiator", "big_rug", "microwave", "radio", "washing_machine"]
## Groups of physics props.
const PILE_TYPES := ["cereal_stack", "can_stack", "fruit_bowl", "tp_stack", "game_stack", "brick_tower"]

## Movable props: [material kind, toughness, debris colour, {mass / phys overrides}] (see PhysicsProp.DENSITY and
## docs/PHYSICS.md). kind picks the break look and sound; "phys" is the physical material when that differs
## (a full can is "dense", a cushion is "soft"), "mass" an explicit weight in kg.
const PHYS := {
	"kchair": ["wood_hollow", 260.0, Color(0.95, 0.85, 0.6), {"mass": 3.5}],
	"cereal": ["wood_hollow", 40.0, Color(0.95, 0.75, 0.3)],
	"can": ["plastic", 90.0, Color(0.8, 0.8, 0.82), {"phys": "dense"}],
	"canister": ["plastic", 80.0, Color(0.95, 0.45, 0.4)],
	"mug": ["plastic", 50.0, Color(0.95, 0.95, 0.9), {"phys": "dense"}],
	"fruit": ["rubber", 30.0, Color(0.9, 0.3, 0.25), {"phys": "dense"}],
	"pot": ["plastic", 160.0, Color(0.8, 0.8, 0.82)],
	"rolling_pin": ["wood", 80.0, Color(0.9, 0.75, 0.5)],
	"milk": ["wood_hollow", 40.0, Color(0.95, 0.95, 0.98), {"mass": 0.5}],
	"pet_bowl": ["plastic", 80.0, Color(0.85, 0.3, 0.3)],
	"trash_bin": ["plastic", 200.0, Color(0.8, 0.8, 0.82)],
	"toaster": ["plastic", 120.0, Color(0.9, 0.4, 0.35), {"mass": 1.2}],
	"kettle": ["plastic", 90.0, Color(0.4, 0.7, 0.85)],
	"utensil_crock": ["plastic", 70.0, Color(0.95, 0.9, 0.8)],
	"tp_roll": ["plastic", 25.0, Color(0.98, 0.98, 0.96), {"phys": "soft"}],
	"shampoo": ["plastic", 45.0, Color(0.95, 0.5, 0.7)],
	"soap": ["rubber", 20.0, Color(1.0, 0.7, 0.75), {"phys": "dense"}],
	"toothbrush_cup": ["plastic", 40.0, Color(0.5, 0.8, 0.9)],
	"duck": ["rubber", 35.0, Color(1.0, 0.85, 0.2)],
	"towel_stack": ["paper", 60.0, Color(0.6, 0.85, 0.9), {"phys": "soft"}],
	"toilet_brush": ["plastic", 40.0, Color(0.95, 0.95, 0.95)],
	"cushion": ["rubber", 60.0, Color(0.95, 0.75, 0.3), {"phys": "soft"}],
	"game_box": ["wood_hollow", 50.0, Color(0.3, 0.55, 0.9)],
	"brick": ["plastic", 70.0, Color(0.9, 0.25, 0.22)],
	"remote": ["plastic", 40.0, Color(0.2, 0.2, 0.22)],
	"vase": ["plastic", 40.0, Color(0.4, 0.65, 0.85)],
}

## Room preview footprints (x, z) and colours.
const FOOT := {
	"counter": Vector2(80, 22), "wall_cabinet": Vector2(40, 12), "range_hood": Vector2(22, 12), "fridge": Vector2(24, 24),
	"kitchen_table": Vector2(48, 30), "high_chair": Vector2(14, 14), "dog_bed": Vector2(26, 26), "kchair": Vector2(14, 14),
	"bathtub": Vector2(62, 28), "toilet": Vector2(15, 26), "vanity": Vector2(30, 17), "laundry_basket": Vector2(16, 16),
	"bath_scale": Vector2(11, 12), "sofa": Vector2(80, 32), "armchair": Vector2(34, 30), "coffee_table": Vector2(44, 28),
	"tv_stand": Vector2(56, 14), "fireplace": Vector2(56, 16), "bookcase": Vector2(50, 13), "piano": Vector2(54, 22),
	"piano_bench": Vector2(30, 12), "floor_lamp": Vector2(9, 9), "big_plant": Vector2(16, 16), "radiator": Vector2(40, 5),
	"trash_bin": Vector2(9, 9), "tp_stack": Vector2(12, 12), "game_stack": Vector2(20, 14), "brick_tower": Vector2(12, 12),
	"cereal_stack": Vector2(9, 4), "can_stack": Vector2(12, 5), "fruit_bowl": Vector2(10, 10),
	"microwave": Vector2(18, 12), "radio": Vector2(11, 5), "washing_machine": Vector2(18, 18),
}


static func handles(type: String) -> bool:
	return CATALOG.has(type)


## Footprint + colour for the match-setup preview (null = not a house prop).
static func preview(type: String, params: Dictionary) -> Array:
	if type == "board_ramp" or type == "drape":
		return [Vector2(float(params.get("width", 8.0)), float(params.get("length", 30.0))), Color(0.95, 0.6, 0.3)]
	if type == "bath_mat" or type == "big_rug":
		var s: Array = params.get("size", [120, 84] if type == "big_rug" else [30, 20])
		var c := Color(str(params.get("color", "#d9895b" if type == "big_rug" else "#8fd0d8")))
		c.a = 0.55
		return [Vector2(float(s[0]), float(s[1])), c]
	if not FOOT.has(type):
		return []
	var col := Color(0.62, 0.55, 0.78)
	if type in STATIC_TYPES:
		col = Color(0.72, 0.55, 0.4)
	if type in ["sofa", "armchair", "bathtub", "toilet", "vanity"]:
		col = Color(0.55, 0.65, 0.95)
	return [FOOT[type], col]


## Builds a house prop (PropCatalog.build has already set the editor flag).
static func build(type: String, params: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var body: Node3D
	if type in STATIC_TYPES:
		var sb := StaticBody3D.new()
		sb.collision_layer = Layers.WORLD
		sb.collision_mask = 0
		body = sb
	elif type in PILE_TYPES:
		body = Node3D.new()
	else:
		var ph: Array = PHYS.get(type, ["wood", 100.0, Color(0.8, 0.6, 0.4)])
		body = PropCatalog.make_prop(ph[0], ph[1], ph[2], ph[3] if ph.size() > 3 else {})
	body.name = type.capitalize().replace(" ", "")
	body.set_meta("prop_type", type)
	match type:
		"board_ramp": board_ramp(body, params)
		"drape": drape_ramp(body, params)
		_:
			if not (KitchenRoom.build(type, body, params, rng) or BathroomRoom.build(type, body, params, rng) or LivingRoom.build(type, body, params, rng)):
				push_warning("Unknown house prop: " + type)
	compact(body)
	return body


## Per-theme room decor (wall-attached details that are not editor props).
static func decor(theme: String, room: Dictionary, size: Vector3, shell: Node3D) -> void:
	match theme:
		"kitchen": KitchenRoom.decor(room, size, shell)
		"bathroom": BathroomRoom.decor(room, size, shell)
		"living_room": LivingRoom.decor(room, size, shell)


# --- node economy ---------------------------------------------------------------------------------

## Merges a prop's meshes per material and frees the emptied parts (MeshMerge keeps them as empty
## nodes). Detailed furniture would otherwise cost hundreds of nodes each (node budget).
static func compact(root: Node3D) -> void:
	MeshMerge.merge(root)
	_free_empty(root)
	for c in root.get_children():
		if c is PhysicsProp:
			MeshMerge.merge(c as Node3D)
			_free_empty(c)


static func _free_empty(n: Node) -> void:
	for c in n.get_children():
		if c is RigidBody3D:
			continue
		_free_empty(c)
		if c is MeshInstance3D and (c as MeshInstance3D).mesh == null and c.get_child_count() == 0:
			n.remove_child(c)
			c.free()


# --- shared builders --------------------------------------------------------------------------------

## Walkable ramp rising along +Z from the origin: its top surface runs from (0, 0, 0) to
## (0, height, length), so it rests flush on the ledge it leans against.
## style: plank | tray (baking sheet) | cutting (chopping board) | towel | cushion | gameboard | brush | book
static func board_ramp(b: Node3D, params: Dictionary) -> void:
	var length: float = params.get("length", 30.0)
	var height: float = params.get("height", 16.0)
	var width: float = params.get("width", 8.0)
	var style := str(params.get("style", "plank"))
	var thick: float = {"tray": 0.7, "cutting": 1.3, "towel": 1.3, "cushion": 3.4, "gameboard": 0.7, "brush": 1.0, "book": 2.2}.get(style, 0.9)
	var slope := Vector3(0, height, length)
	var l := slope.length()
	var ang := atan2(height, length)
	var up := Vector3(0, cos(ang), -sin(ang))
	var dir := slope / l
	var rot := Vector3(-ang, 0, 0)
	var mid := slope * 0.5 - up * (thick * 0.5)
	var basis := Basis.from_euler(rot)
	var on_top := func(t: float, lift: float) -> Vector3: # point on the top surface, t in 0..1 along the slope
		return dir * l * t + up * lift
	match style:
		"tray":
			var steel := RoomMats.steel()
			PropCatalog.solid(b, Vector3(width, thick, l), mid, steel, 0.3, rot)
			for s in [-1.0, 1.0]:
				var rim := MeshGen.rbox(Vector3(0.7, 1.1, l), 0.3, steel, mid + Vector3(s * (width * 0.5 - 0.35), 0, 0) + up * (thick * 0.5 + 0.4), b)
				rim.basis = basis
			var end_rim := MeshGen.rbox(Vector3(width, 1.1, 0.7), 0.3, steel, on_top.call(1.0, 0.4) - dir * 0.35, b)
			end_rim.basis = basis
			# a few baked cookies left on it
			var cookie := Mats.toy(Color(0.85, 0.6, 0.32), 0.7, "matte")
			for k in 3:
				var cp: Vector3 = on_top.call(0.78 + 0.07 * k, 0.35) + Vector3((float(k) - 1.0) * width * 0.25, 0, 0)
				var ck := MeshGen.rcyl(1.1, 0.5, 0.2, cookie, cp, b, 14)
				ck.basis = basis
		"cutting":
			var wd := PropCatalog.wood(Color(1.0, 0.88, 0.68), false)
			var poly := PropCatalog.rrect_poly(width, l, width * 0.3, width * 0.12)
			var slab := PropCatalog.mesh(b, MeshGen.extrude(poly, thick, 0.35, "cut_board_%d_%d" % [int(width), int(l)]), wd)
			slab.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), mid - dir * l * 0.5)
			PropCatalog.box_col(b, Vector3(width, thick, l), mid, rot)
			var hole := MeshGen.rbox(Vector3(width * 0.36, 0.2, 1.4), 0.1, RoomMats.soot(), on_top.call(0.93, 0.02), b)
			hole.basis = basis
		"towel":
			var c := Color(str(params.get("color", "#7fc8d8")))
			var t := RoomMats.towel(c)
			PropCatalog.solid(b, Vector3(width, thick, l + 1.0), mid + dir * 0.5, t, 0.6, rot)
			for k in [0.12, 0.2]:
				var band := MeshGen.rbox(Vector3(width + 0.06, thick + 0.06, 1.0), 0.3, RoomMats.towel(c.lightened(0.45)), mid + dir * l * (k - 0.5), b)
				band.basis = basis
			# the fold over the top edge
			var lip := MeshGen.rbox(Vector3(width, 2.6, 2.4), 1.0, t, on_top.call(1.0, -0.6) + dir * 0.4, b)
			lip.basis = basis
		"cushion":
			var c := Color(str(params.get("color", "#e9a23b")))
			var cm := MeshGen.inst(MeshGen.blob(Vector3(width, thick, l), 2.6, 0.35, 22), RoomMats.cushion(c), mid, b)
			cm.basis = basis
			PropCatalog.box_col(b, Vector3(width * 0.94, thick * 0.6, l * 0.96), mid + up * (thick * 0.2), rot)
		"gameboard":
			var edge := Mats.toy(Color(0.2, 0.42, 0.85), 0.4, "gloss")
			PropCatalog.solid(b, Vector3(width, thick, l), mid, edge, 0.2, rot)
			var q := MeshGen.inst(MeshGen.atlas_quad(Vector2(width - 0.6, l - 0.6), HouseArt.R["gameboard"]), RoomMats.art(0.35, true), on_top.call(0.5, 0.04), b)
			q.basis = basis * Basis(Vector3.RIGHT, -PI * 0.5)
		"brush":
			var wd := PropCatalog.wood(Color(0.98, 0.85, 0.62), false)
			PropCatalog.solid(b, Vector3(width, thick, l), mid, wd, 0.45, rot)
			var head := MeshGen.rbox(Vector3(width + 2.0, 2.4, 9.0), 1.0, wd, on_top.call(1.0, -1.3) - dir * 3.0, b)
			head.basis = basis
			var bristle := Mats.toy(Color(0.96, 0.92, 0.82), 0.8, "matte")
			var br := MeshGen.rbox(Vector3(width + 1.4, 2.0, 8.2), 0.6, bristle, on_top.call(1.0, -3.2) - dir * 3.0, b)
			br.basis = basis
		"book":
			var cover := Mats.toy(Color(str(params.get("color", "#2f6fc0"))), 0.5, "satin")
			PropCatalog.solid(b, Vector3(width, thick, l), mid, cover, 0.4, rot)
			var pages := MeshGen.rbox(Vector3(width - 0.8, thick - 0.6, l - 0.6), 0.1, Mats.toy(Color(0.98, 0.96, 0.88), 0.8, "matte"), mid + Vector3(0.45, 0, 0), b)
			pages.basis = basis
			var title := MeshGen.rbox(Vector3(width * 0.5, 0.1, l * 0.2), 0.05, Mats.toy(Color(1.0, 0.85, 0.3), 0.3, "gloss"), on_top.call(0.6, 0.06), b)
			title.basis = basis
		_:
			var c := Color(str(params.get("color", "#f2d27a")))
			PropCatalog.solid(b, Vector3(width, thick, l), mid, Mats.toy(c, 0.5, "satin"), 0.3, rot)


## A cloth draped from a ledge down to the floor (bed-style blanket ramp), rising along +Z:
## params length (run), height, width, color. Walkable.
static func drape_ramp(b: Node3D, params: Dictionary) -> void:
	var length: float = params.get("length", 24.0)
	var height: float = params.get("height", 20.0)
	var width: float = params.get("width", 16.0)
	var mat := RoomMats.towel(Color(str(params.get("color", "#f08a8a"))))
	drape(b, Vector3(0, height, length), Vector3(0, 0.3, 0), width, 1.4, mat)


## Walkable slab between two points on a plane x = const (top surface along the line).
static func drape(b: Node3D, top: Vector3, foot: Vector3, width: float, thick: float, mat: Material) -> void:
	var d := top - foot
	var l := d.length()
	var ang := atan2(d.y, Vector2(d.x, d.z).length())
	var yaw := atan2(d.x, d.z)
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -ang)
	var up := basis * Vector3.UP
	var mid := (top + foot) * 0.5 - up * (thick * 0.5)
	var mi := MeshGen.rbox(Vector3(width, thick, l + 2.0), thick * 0.45, mat, mid, b)
	mi.basis = basis
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(width, thick, l + 2.0)
	cs.shape = sh
	cs.position = mid
	cs.basis = basis
	b.add_child(cs)
	# rolled hem at the foot
	var hem := MeshGen.rcyl(thick * 0.7, width, thick * 0.3, mat, foot + Vector3(0, thick * 0.3, 0), b, 10)
	hem.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, PI * 0.5)


# --- printed things -----------------------------------------------------------------------------

## Box whose six faces map onto house-atlas regions [+X, -X, +Y, -Y, +Z, -Z] (one mesh, one draw).
static func label_box(b: Node3D, size: Vector3, faces: Array, pos := Vector3.ZERO, r := 0.15, rough := 0.5) -> MeshInstance3D:
	return MeshGen.inst(MeshGen.uv_box(size, r, faces), RoomMats.art(rough, true), pos, b)


## Printed quad (facing +Z) from the house atlas, sized to keep the region's aspect from `width`.
static func label_quad(b: Node3D, region: String, width: float, pos: Vector3, rot := Vector3.ZERO, rough := 0.5, gloss := true) -> MeshInstance3D:
	var r: Rect2 = HouseArt.R[region]
	var h := width * (r.size.y / r.size.x) * HouseArt.ASPECT
	var mi := MeshGen.inst(MeshGen.atlas_quad(Vector2(width, h), r), RoomMats.art(rough, gloss), pos, b)
	mi.rotation = rot
	return mi


## Cylindrical label (cans, bottles, jars) wrapping `arc` radians around +Z, mapped to an atlas region.
static func label_cyl(r: float, h: float, region: Rect2, arc := TAU, segs := 24) -> ArrayMesh:
	var ck := "hl_cyl_%.3f_%.3f_%.3f_%s_%d" % [r, h, arc, str(region), segs]
	var __hit: Variant = MeshGen._cget(ck)
	if __hit != null:
		return __hit
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in segs + 1:
		var f := float(j) / segs
		var a := -arc * 0.5 + arc * f
		var n := Vector3(sin(a), 0, cos(a))
		var u := region.position.x + region.size.x * f
		for k in 2:
			st.set_normal(n)
			st.set_uv(Vector2(u, region.end.y if k == 0 else region.position.y))
			st.set_color(Color.WHITE)
			st.add_vertex(n * r + Vector3(0, -h * 0.5 if k == 0 else h * 0.5, 0))
	for j in segs:
		var b0 := j * 2
		var t0 := b0 + 1
		var b1 := b0 + 2
		var t1 := b0 + 3
		for i in [t0, t1, b1, t0, b1, b0]:
			st.add_index(i)
	var m := st.commit()
	MeshGen._cput(ck, m)
	return m


## Generic chunky lathe from (radius, y) pairs (shorthand).
static func lathe(b: Node3D, pts: Array, mat: Material, pos := Vector3.ZERO, key := "", segs := 24) -> MeshInstance3D:
	var p := PackedVector2Array()
	for v in pts:
		p.append(v)
	return MeshGen.inst(MeshGen.lathe(p, segs, key), mat, pos, b)
