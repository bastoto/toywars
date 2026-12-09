class_name HallwayRoom
extends RefCounted
## The hallway: the apartment's hub (story bible §4), a door to every room. Long runner rug, coat stand,
## shoe rack, radiator and the tall hall cabinet with the STORAGE box on top (the antagonist's lair).
## Same house look as the other rooms (ceiling 92, skirting, chair rail, crown moulding, door frames);
## no window, two ceiling lamps. Surfaces reuse library presets (no new texture set, no new shader).
## Local frame like every room: floor y = 0, x in [-80, 80], z in [-32, 32]; north = -z.

const SIZE := Vector3(160, 92, 64)
const PAINT := "#8a7896"       ## dusty lavender above the chair rail
const WAINSCOT := "#47506e"    ## slate-navy panelling below it
const CABINET := Vector3(-56, 0, -24.5)   ## hall cabinet (front faces +z), 30 wide, 70 tall, 14 deep
const CAB_SIZE := Vector3(30, 70, 14)
const TABLE := Vector3(36, 0, 26)          ## hall table with the landline phone (against the south wall)
const TABLE_H := 24.0


## The hallway map data (a room of the apartment; Apartment adds the openings and the markers).
static func map() -> Dictionary:
	return {
		"name": "Hallway",
		"room": {"size": [SIZE.x, SIZE.y, SIZE.z], "theme": "hallway", "floor": "parquet", "window": {"none": true},
			"ceiling_lamps": [[-56, 84, 0], [0, 84, 0], [56, 84, 0]]},
		"props": [
			{"type": "rug", "pos": [0, 0, 0], "rot": 0, "params": {"size": [104, 22], "print": "plain", "color": "#a8433a"}},
			{"type": "radiator", "pos": [-8, 0, -29.5], "rot": 0, "params": {"width": 30.0}},
			{"type": "ball", "pos": [22, 0, 18], "rot": 0, "params": {"radius": 5.0}},
			{"type": "block", "pos": [-30, 0, 14], "rot": 20, "params": {"size": 6.0, "color": 2}},
			{"type": "block", "pos": [-24, 0, 18], "rot": -15, "params": {"size": 5.0, "color": 4}},
			{"type": "book_stack", "pos": [64, 0, -24], "rot": 15, "params": {"count": 3}},
		],
		"toys": [
			{"type": "racer", "pos": [10, 0, -6], "rot": 90},
			{"type": "racer", "pos": [-12, 0, 6], "rot": -90},
			{"type": "tank", "pos": [52, 0, 12], "rot": -90},
		],
		"spawns": [
			{"team": -1, "pos": [0, 0, 0], "rot": 90},
			{"team": -1, "pos": [-20, 0, -10], "rot": 90},
			{"team": -1, "pos": [20, 0, 10], "rot": -90},
			{"team": -1, "pos": [40, 0, -12], "rot": -90},
		],
		# story bible §13 names first (start, arrivals facing into the hallway, cabinet, phone), then extras
		"markers": {
			"start": Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(0, 0, 0)),
			"from_bedroom": Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(-68, 0, -8)),
			"from_kitchen": Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(68, 0, -8)),
			"from_bathroom": Transform3D(Basis(Vector3.UP, deg_to_rad(180.0)), Vector3(36, 0, -20)),
			"from_living": Transform3D(Basis(Vector3.UP, deg_to_rad(0.0)), Vector3(-40, 0, 20)),
			"cabinet_base": Transform3D(Basis(Vector3.UP, deg_to_rad(0.0)), Vector3(CABINET.x, 0, CABINET.z + CAB_SIZE.z * 0.5 + 6.0)),
			"cabinet_top": Vector3(CABINET.x + 9.0, CAB_SIZE.y, CABINET.z),
			"phone": Transform3D(Basis(Vector3.UP, deg_to_rad(180.0)), TABLE + Vector3(0, TABLE_H, 0)),
			"light_switch": Transform3D(Basis(Vector3.UP, deg_to_rad(0.0)), Vector3(-62, 0, 27)),
			"spawn": Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(0, 0, 0)),
			"hall_cabinet_top": Vector3(CABINET.x + 8.0, CAB_SIZE.y, CABINET.z),
			"storage_box": Vector3(CABINET.x - 3.0, CAB_SIZE.y + 13.0, CABINET.z),
			"coat_stand": Vector3(50, 0, 12),
			"shoe_rack": Vector3(0, 9.0, 27),
			"radiator_top": Vector3(-8, 22.4, -29.5),
			"runner_rug": Vector3(0, 0.3, 0),
		},
	}


static func floor_mat(size: Vector3) -> Material:
	return Mats.surface("parquet", Color(0.78, 0.66, 0.58), {"room": size})


## Paint: the wallpaper shader in its plain-paint pattern, like the kitchen and the living room.
static func walls_mat() -> ShaderMaterial:
	var wp := ShaderMaterial.new()
	wp.shader = Mats.wallpaper_shader()
	wp.set_shader_parameter("color_a", Color(PAINT))
	wp.set_shader_parameter("color_b", Color(PAINT))
	if ResourceLoader.exists(RoomMats.TEX + "painted_plaster_wall/normal.jpg"):
		wp.set_shader_parameter("plaster_normal", load(RoomMats.TEX + "painted_plaster_wall/normal.jpg"))
	wp.set_shader_parameter("pattern", 1)
	wp.set_shader_parameter("wainscot_color", Color(WAINSCOT))
	return wp


## Wall-attached things and the big furniture (static): hall cabinet + STORAGE box, coat stand, shoe rack,
## ceiling lamps, framed pictures, a key board and a mirror strip.
static func decor(_room: Dictionary, size: Vector3, shell: Node3D) -> void:
	var h := size.y
	var hd := size.z * 0.5
	_cabinet(shell)
	_coat_stand(shell, Vector3(58, 0, 21))
	_shoe_rack(shell, Vector3(0, 0, hd - 6.0))
	_hall_table(shell)
	# hallway.light_switch: the interact lane's pull-cord wall switch (switches the three ceiling lamps),
	# on the south wall beside the living-room door (west of it: the door leaf swings east)
	if Interact.build_objects():
		load("res://src/interact/objects/bedroom.gd").switch_cord(shell, "light_switch", Vector3(-62, 0, hd), PI)
	var brass := RoomMats.brass()
	for lx in [-56.0, 0.0, 56.0]:
		var dome := MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(6.5, 0), Vector2(6.6, 0.4), Vector2(5.8, 2.2), Vector2(3.8, 3.2), Vector2(0, 3.6)]), 28, "hall_dome"),
			Mats.emissive(Color(1.0, 0.95, 0.85), 1.2), Vector3(lx, h - 3.6, 0), shell)
		dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		MeshGen.rcyl(7.2, 0.8, 0.3, brass, Vector3(lx, h - 0.3, 0), shell, 28)
	# pictures along the long walls (kids' drawings and a framed print)
	MapBuilder._framed(shell, "drawing_house", Vector3(-24, 52, -hd + 0.6), Vector3.ZERO, 14.0, Color(0.85, 0.55, 0.3))
	MapBuilder._framed(shell, "drawing_rainbow", Vector3(-2, 50, hd - 0.6), Vector3(0, PI, 0), 14.0, Color(0.3, 0.55, 0.8))
	MapBuilder._framed(shell, "poster_space", Vector3(16, 54, hd - 0.6), Vector3(0, PI, 0), 16.0, Color(0.75, 0.3, 0.35))
	MapBuilder._taped(shell, "drawing_tank", Vector3(-70, 40, -hd + 0.25), Vector3(0, 0, 0.06), 9.0)
	# key board by the kitchen end: a little wooden plank with brass hooks
	var wood := PropCatalog.wood(Color(0.75, 0.55, 0.38))
	MeshGen.rbox(Vector3(14, 4, 1.0), 0.4, wood, Vector3(66, 46, -hd + 0.5), shell)
	for i in 4:
		MeshGen.rcyl(0.35, 1.6, 0.1, brass, Vector3(61 + i * 3.3, 45, -hd + 1.6), shell, 8).rotation.x = PI * 0.5


## Tall hall cabinet (two doors, plinth, top) with the cardboard STORAGE box on top. Solid and walkable.
static func _cabinet(shell: Node3D) -> void:
	var b := StaticBody3D.new()
	b.name = "HallCabinet"
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = CABINET
	shell.add_child(b)
	var body := RoomMats.door("kitchen")       # deep teal paint (shared preset)
	var trim := RoomMats.trim()
	var brass := RoomMats.brass()
	var w := CAB_SIZE.x
	var hh := CAB_SIZE.y
	var d := CAB_SIZE.z
	MeshGen.rbox(Vector3(w, hh - 3.0, d), 0.6, body, Vector3(0, (hh - 3.0) * 0.5 + 3.0, 0), b)
	MeshGen.rbox(Vector3(w - 1.0, 3.0, d - 1.0), 0.3, trim, Vector3(0, 1.5, -0.2), b)
	MeshGen.rbox(Vector3(w + 2.0, 1.4, d + 1.6), 0.5, trim, Vector3(0, hh - 0.7, 0.4), b)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(w * 0.5 - 2.2, hh - 12.0, 0.6), 0.5, body, Vector3(s * w * 0.25, (hh - 12.0) * 0.5 + 6.0, d * 0.5 + 0.2), b)
		MeshGen.rbox(Vector3(w * 0.5 - 5.0, hh - 18.0, 0.4), 0.6, body, Vector3(s * w * 0.25, (hh - 12.0) * 0.5 + 6.0, d * 0.5 + 0.55), b)
		MeshGen.sphere(0.8, brass, Vector3(s * 1.8, hh * 0.5 + 2.0, d * 0.5 + 1.1), b, 10)
	PropCatalog.box_col(b, Vector3(w, hh, d), Vector3(0, hh * 0.5, 0))
	# the STORAGE box: a taped cardboard box, flaps slightly open
	var card := Mats.surface("cardboard")
	var bx := Vector3(-3.0, hh, 0)
	MeshGen.rbox(Vector3(20, 12, 12), 0.3, card, bx + Vector3(0, 6.0, 0), b)
	MeshGen.rbox(Vector3(20.2, 0.4, 2.6), 0.1, Mats.toy(Color(0.86, 0.72, 0.45), 0.6, "matte"), bx + Vector3(0, 12.1, 0), b)
	for s in [-1.0, 1.0]:
		var flap := MeshGen.rbox(Vector3(20, 0.3, 5.6), 0.1, card, bx + Vector3(0, 12.6, s * 4.0), b)
		flap.rotation.x = s * 0.35
	MeshGen.rbox(Vector3(12, 3.6, 0.2), 0.1, Mats.toy(Color(0.95, 0.93, 0.86), 0.7, "matte"), bx + Vector3(0, 6.5, 6.1), b)
	PropCatalog.box_col(b, Vector3(20, 12, 12), bx + Vector3(0, 6.0, 0))


## Wooden coat stand: weighted base, pole, crown of pegs, a coat and a scarf hanging from it.
static func _coat_stand(shell: Node3D, at: Vector3) -> void:
	var b := StaticBody3D.new()
	b.name = "CoatStand"
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = at
	shell.add_child(b)
	var wood := PropCatalog.wood(Color(0.55, 0.36, 0.24))
	MeshGen.rcyl(6.0, 1.6, 0.6, wood, Vector3(0, 0.8, 0), b, 20)
	MeshGen.rcyl(0.9, 64.0, 0.3, wood, Vector3(0, 33.0, 0), b, 12)
	MeshGen.sphere(1.6, wood, Vector3(0, 65.5, 0), b, 12)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		var peg := MeshGen.rcyl(0.45, 6.0, 0.2, wood, Vector3(cos(a) * 2.4, 60.0, sin(a) * 2.4), b, 8)
		peg.rotation = Vector3(0, -a, PI * 0.5 - 0.5)
	var coat := MeshGen.inst(MeshGen.cloth(13.0, 30.0, 4.5, 0.8, 0.3, 0.42, 0.5, 1.0), Mats.surface("fabric", Color.WHITE, {"tint": Color("#b5473a")}), Vector3(3.5, 30.0, 1.0), b)
	coat.rotation.y = 0.6
	var scarf := MeshGen.inst(MeshGen.cloth(5.0, 22.0, 2.0, 0.6, 0.3, 0.4, 0.5, -1.0), Mats.surface("fabric", Color.WHITE, {"tint": Color("#d99440")}), Vector3(-3.0, 38.0, -1.5), b)
	scarf.rotation.y = -0.9
	PropCatalog.cyl_collider(b, 1.2, 66.0, Vector3(0, 33.0, 0))
	PropCatalog.cyl_collider(b, 6.0, 1.6, Vector3(0, 0.8, 0))


## Low two-shelf shoe rack against the south wall with a few pairs of shoes (static).
static func _shoe_rack(shell: Node3D, at: Vector3) -> void:
	var b := StaticBody3D.new()
	b.name = "ShoeRack"
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = at
	shell.add_child(b)
	var wood := PropCatalog.wood(Color(0.82, 0.62, 0.42))
	for y in [1.0, 8.6]:
		MeshGen.rbox(Vector3(40, 0.9, 10), 0.3, wood, Vector3(0, y, 0), b)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.2, 9.4, 10), 0.3, wood, Vector3(s * 19.4, 4.7, 0), b)
	var cols := [Color("#c0392b"), Color("#2f6fc0"), Color("#e9a23b"), Color("#3a8a4a"), Color("#7a3fa0")]
	var i := 0
	for row in [[1.5, [-13.0, -2.0, 9.0]], [9.1, [-12.0, 2.0, 13.0]]]:
		for x in row[1]:
			var c: Color = cols[i % cols.size()]
			i += 1
			for s in [-1.4, 1.4]:
				var shoe := MeshGen.rbox(Vector3(2.6, 2.4, 7.6), 1.0, Mats.toy(c, 0.5, "matte"), Vector3(x + s, row[0] + 1.2, 0.4), b)
				shoe.rotation.y = s * 0.04
				MeshGen.rbox(Vector3(2.7, 0.6, 7.8), 0.25, Mats.toy(Color(0.95, 0.94, 0.9), 0.6, "matte"), Vector3(x + s, row[0] + 0.3, 0.4), b)
	PropCatalog.box_col(b, Vector3(40, 9.4, 10), Vector3(0, 4.7, 0))


## Small hall table (against the south wall) with the landline: hallway.phone (phone.gd) when objects are on.
static func _hall_table(shell: Node3D) -> void:
	var b := StaticBody3D.new()
	b.name = "HallTable"
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = TABLE
	shell.add_child(b)
	var wood := PropCatalog.wood(Color(0.62, 0.42, 0.28))
	var w := 18.0
	var d := 9.0
	MeshGen.rbox(Vector3(w, 1.2, d), 0.4, wood, Vector3(0, TABLE_H - 0.6, 0), b)
	MeshGen.rbox(Vector3(w - 2.0, 3.0, d - 1.5), 0.3, wood, Vector3(0, TABLE_H - 2.6, -0.2), b)
	MeshGen.sphere(0.45, RoomMats.brass(), Vector3(0, TABLE_H - 2.6, d * 0.5 - 0.8), b, 8)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			MeshGen.rcyl(0.55, TABLE_H - 1.2, 0.2, wood, Vector3(sx * (w * 0.5 - 1.2), (TABLE_H - 1.2) * 0.5, sz * (d * 0.5 - 1.0)), b, 10)
	PropCatalog.box_col(b, Vector3(w, 1.2, d), Vector3(0, TABLE_H - 0.6, 0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			PropCatalog.cyl_collider(b, 0.55, TABLE_H - 1.2, Vector3(sx * (w * 0.5 - 1.2), (TABLE_H - 1.2) * 0.5, sz * (d * 0.5 - 1.0)))
	var top := Vector3(1.0, TABLE_H, 0)
	if Interact.build_objects():
		var ph: Node3D = load("res://src/map/house/phone.gd").make(b, top)
		ph.rotation.y = PI   # faces the hallway (-z)
	else:
		MeshGen.rbox(Vector3(9.0, 1.6, 6.0), 0.5, Mats.toy(Color(0.16, 0.17, 0.2), 0.4, "satin"), top + Vector3(0, 0.8, 0), b)
	PropCatalog.box_col(b, Vector3(10, 2.0, 7), top + Vector3(0, 1.0, 0))
