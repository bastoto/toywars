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
const CAB_RAIL := 12.0                     ## drawers below it, doors above
const CAB_SHELVES := [32.0, 50.0]          ## shelf tops behind the cabinet doors
const STAIRS := Vector3(-32, 0, -23.5)     ## craft-stick staircase (tube centre), cabinet top = its top
const STAIR_R := 7.4                       ## outer end of the sticks
const STAIR_CORE := 1.6                    ## cardboard tube radius
const STAIR_RISE := 0.7                    ## under the trooper's 0.75 step-up
const IX := "res://src/interact/objects/"
const HALL_OBJ := "res://src/map/house/hall_objects.gd"
const RADIATOR := Vector3(-8, 0, -29.5)
const COAT_STAND := Vector3(58, 0, 21)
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
			{"type": "radiator", "pos": [RADIATOR.x, 0, RADIATOR.z], "rot": 0, "params": {"width": 30.0}},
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
			# on the hall table, east of the phone (its button is 5 away, reach 6): story climbs land here
			"hall_table_top": Vector3(TABLE.x + 7.5, TABLE_H + 0.2, TABLE.z),
			"light_switch": Transform3D(Basis(Vector3.UP, deg_to_rad(0.0)), Vector3(-62, 0, 27)),
			"spawn": Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(0, 0, 0)),
			"hall_cabinet_top": Vector3(CABINET.x + 8.0, CAB_SIZE.y, CABINET.z),
			"storage_box": Vector3(CABINET.x - 3.0, CAB_SIZE.y + 13.0, CABINET.z),
			"coat_stand": Vector3(44, 0, 6),   # (in front of the raincoat at the stand's foot)
			"shoe_rack": Vector3(0, 9.0, 27),
			"radiator_top": Vector3(-8, 22.4, -29.5),
			"runner_rug": Vector3(0, 0.3, 0),
			"stairs_base": Transform3D(Basis(Vector3.UP, deg_to_rad(135.0)), STAIRS + Vector3(7.5, 0, 7.5)),
			"stairs_top": Vector3(STAIRS.x - 5.0, CAB_SIZE.y, STAIRS.z),
			"radiator_valve": Vector3(RADIATOR.x + 16.6, 0, RADIATOR.z + 3.0),
			"coat_pocket": Vector3(COAT_STAND.x - 9.0, 0, COAT_STAND.z - 12.0),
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
	_stairs(shell)
	_coat_stand(shell, COAT_STAND)
	_shoe_rack(shell, Vector3(0, 0, hd - 6.0))
	# hallway.radiator_valve on the radiator's east end (the radiator itself is a library prop, map())
	if Interact.build_objects():
		load(HALL_OBJ).make(shell, "valve", Vector3(RADIATOR.x + 16.6, 0.4, RADIATOR.z + 0.6))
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


## Tall hall cabinet with the cardboard STORAGE box on top. A carcass (sides, back, top, plinth) around
## two drawers at the bottom (hallway.cabinet_1 west, hallway.cabinet_2 east: open, they are steps and
## containers) and two tall doors (hallway.cabinet_3 west, hallway.cabinet_4 east) in front of two shelves
## toys can stand on. Without Interact objects the drawers and doors are static fronts. The craft-stick
## staircase beside it (_stairs) is the walkable way up to the top.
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
	var soot := RoomMats.soot()
	var w := CAB_SIZE.x
	var hh := CAB_SIZE.y
	var d := CAB_SIZE.z
	var fz := d * 0.5                          # front plane
	var t := 1.2                               # board thickness
	var objs := Interact.build_objects()
	# carcass: plinth, sides, back, top, the rail between drawers and doors (all solid)
	var parts := [
		[Vector3(w - 1.0, 3.0, d - 1.0), Vector3(0, 1.5, -0.2), trim],
		[Vector3(t, hh - 3.0, d), Vector3(-w * 0.5 + t * 0.5, (hh - 3.0) * 0.5 + 3.0, 0), body],
		[Vector3(t, hh - 3.0, d), Vector3(w * 0.5 - t * 0.5, (hh - 3.0) * 0.5 + 3.0, 0), body],
		[Vector3(w, hh - 3.0, t), Vector3(0, (hh - 3.0) * 0.5 + 3.0, -fz + t * 0.5), body],
		[Vector3(w, 2.0, d), Vector3(0, hh - 2.4, 0), body],
		[Vector3(w, 1.4, d), Vector3(0, CAB_RAIL + 0.7, 0), body],
		[Vector3(w, 0.8, d), Vector3(0, 3.4, 0), body],
	]
	for pt in parts:
		MeshGen.rbox(pt[0], 0.4, pt[2], pt[1], b)
		PropCatalog.box_col(b, pt[0], pt[1])
	MeshGen.rbox(Vector3(w + 2.0, 1.4, d + 1.6), 0.5, trim, Vector3(0, hh - 0.7, 0.4), b)
	PropCatalog.box_col(b, Vector3(w + 2.0, 1.4, d + 1.6), Vector3(0, hh - 0.7, 0.4))
	# inside the doors: dark back, two shelves (walkable once a door is open)
	var iw := w - 2.0 * t
	MeshGen.rbox(Vector3(iw, hh - CAB_RAIL - 4.0, 0.2), 0.05, soot, Vector3(0, (hh + CAB_RAIL) * 0.5 - 1.0, -fz + t + 0.15), b)
	for sy in CAB_SHELVES:
		MeshGen.rbox(Vector3(iw, 0.9, d - t - 1.4), 0.2, body, Vector3(0, sy - 0.45, -0.1), b)
		PropCatalog.box_col(b, Vector3(iw, 0.9, d - t - 1.4), Vector3(0, sy - 0.45, -0.1))
	# drawers (y 3.8 .. CAB_RAIL): hallway.cabinet_1 / _2
	var dh := CAB_RAIL - 3.8 - 0.4
	var dy := 3.8 + dh * 0.5 + 0.2
	var dw := iw * 0.5 - 0.3
	for k in 2:
		var cx := (-0.25 + 0.5 * k) * iw
		if objs:
			var dr: Node3D = load(IX + "drawer.gd").build(b, "cabinet_%d" % (k + 1), Vector3(cx, dy, fz - 0.4), Vector3(dw, dh, d - t - 2.0), body, "stationery" if k == 0 else "none")
			dr.set("label", "Cabinet drawer")
		else:
			MeshGen.rbox(Vector3(dw, dh, 0.8), 0.35, body, Vector3(cx, dy, fz - 0.4), b)
			MeshGen.rbox(Vector3(dw * 0.38, 0.7, 0.7), 0.3, brass, Vector3(cx, dy, fz + 0.35), b)
			PropCatalog.box_col(b, Vector3(dw, dh, d - t), Vector3(cx, dy, -t * 0.5 + 0.1))
	# doors (CAB_RAIL + 1.4 .. hh - 3.4): hallway.cabinet_3 (hinged west) / _4 (hinged east)
	var y0 := CAB_RAIL + 1.6
	var y1 := hh - 3.6
	var door_h := y1 - y0
	var door_y := (y0 + y1) * 0.5
	var door_w := iw * 0.5 - 0.15
	for k in 2:
		var side := -1.0 if k == 0 else 1.0     # hinge side
		var cx := side * door_w * 0.5
		var hx := side * iw * 0.5
		var parent: Node3D = b
		var off := Vector3.ZERO
		var h: Node3D = null
		if objs:
			h = load(IX + "hinge.gd").make(b, "cabinet_%d" % (k + 3), "Hall cabinet", Vector3(hx, 0, fz), Vector3.UP, -1.7 if side < 0.0 else 1.7,
				{"open": "Open the cabinet", "close": "Close the cabinet"})
			h.container = true
			h.set("snd_open", "cabinet_creak")
			parent = h.get("leaf")
			off = Vector3(-hx, 0, -fz)
		MeshGen.rbox(Vector3(door_w, door_h, 0.8), 0.4, body, off + Vector3(cx, door_y, fz + 0.4), parent)
		MeshGen.rbox(Vector3(door_w - 4.4, door_h - 6.0, 0.5), 0.6, body, off + Vector3(cx, door_y, fz + 0.85), parent)
		var knob := off + Vector3(cx - side * (door_w * 0.5 - 1.8), CAB_SIZE.y * 0.5 + 2.0, fz + 1.3)
		MeshGen.sphere(0.8, brass, knob, parent, 10)
		if h:
			h.set("grab", knob)
			h.set("target_radius", 3.0)
			var anchor := Node3D.new()
			anchor.position = Vector3(cx, CAB_SHELVES[0] + 0.1, 0.5)
			b.add_child(anchor)
			h.set("item_anchor", anchor)
			h.call("finish", [[Vector3(door_w, door_h, 0.8), off + Vector3(cx, door_y, fz + 0.4)]])
		else:
			PropCatalog.box_col(b, Vector3(door_w, door_h, 0.8), Vector3(cx, door_y, fz + 0.4))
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


## The way up for walking toys: a kids' craft staircase, jumbo lolly sticks glued in a spiral into a
## wrapping-paper tube between the cabinet and the radiator. Every step rises STAIR_RISE (under a toy's
## step-up height, so no jumping), 16 steps a turn (11 units of head room), and the last one ends at the
## cabinet's top edge, pointing west. Static; the meshes batch by colour (WorldBatch).
static func _stairs(shell: Node3D) -> void:
	var b := StaticBody3D.new()
	b.name = "CraftStairs"
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = STAIRS
	shell.add_child(b)
	var top := CAB_SIZE.y
	# n steps of at most STAIR_RISE, and n = 11 mod 16 so the first step points south-east, into the open
	# hallway (the last one points west at the cabinet)
	var n := int(ceil(top / STAIR_RISE))
	while n % 16 != 11:
		n += 1
	var rise := top / float(n)
	var tube_mat := Mats.surface("cardboard")
	MeshGen.rcyl(STAIR_CORE, top + 1.0, 0.3, tube_mat, Vector3(0, (top + 1.0) * 0.5, 0), b, 20)
	PropCatalog.cyl_collider(b, STAIR_CORE, top + 1.0, Vector3(0, (top + 1.0) * 0.5, 0))
	MeshGen.rcyl(STAIR_CORE + 0.5, 0.6, 0.2, tube_mat, Vector3(0, top + 1.0, 0), b, 20)
	var cols := [Color("#e8c547"), Color("#e2574c"), Color("#4f9bd9"), Color("#5cb85c"), Color("#c77dd6")]
	var mats := []
	for c in cols:
		mats.append(Mats.toy(c, 0.7, "matte"))
	var length := STAIR_R - STAIR_CORE + 0.6
	var mid := (STAIR_R + STAIR_CORE) * 0.5
	var size := Vector3(length, 0.6, 3.4)
	# one mesh per colour and one trimesh collider for all the sticks (107 separate nodes + box shapes
	# cost ~2.5 MB static and 300 nodes)
	var tools := []
	for k in cols.size():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append(st)
	var faces := PackedVector3Array()
	for i in range(1, n + 1):
		# step n points west (-x) at the cabinet; earlier steps wind back clockwise seen from above
		var a := PI - float(n - i) * TAU / 16.0
		var dir := Vector3(cos(a), 0, -sin(a))
		var xf := Transform3D(Basis(Vector3.UP, a), dir * mid + Vector3(0, rise * i - 0.3, 0))
		_stick(tools[i % cols.size()], xf, size)
		_box_faces(faces, xf, size)
	var mm := ArrayMesh.new()
	for k in cols.size():
		(tools[k] as SurfaceTool).index()   # shared vertices: ~74 a stick instead of 216
		(tools[k] as SurfaceTool).generate_tangents()
		(tools[k] as SurfaceTool).commit(mm)
		mm.surface_set_material(k, mats[k])
	MeshGen.inst(mm, null, Vector3.ZERO, b).name = "Sticks"
	# the collider exists only while a pawn or a prop is near the staircase: the trimesh costs ~1 MB of
	# static memory (measured, Low), and most of the time nobody is on it. An Area3D around the tube
	# (radius STAIR_R + 4, full height) adds it on the first body in and frees it when the last one leaves.
	var zone := Area3D.new()
	zone.name = "StairsZone"
	zone.collision_layer = 0
	zone.collision_mask = Layers.PAWNS | Layers.PROPS
	zone.monitorable = false
	var zs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = STAIR_R + 4.0
	cyl.height = top + 8.0
	zs.shape = cyl
	zs.position = Vector3(0, (top + 8.0) * 0.5 - 2.0, 0)
	zone.add_child(zs)
	b.add_child(zone)
	var col_on := func(_body: Node) -> void:
		if b.get_node_or_null("SticksCol") == null:
			var cs := CollisionShape3D.new()
			cs.name = "SticksCol"
			var sh := ConcavePolygonShape3D.new()
			sh.set_faces(faces)
			sh.backface_collision = true   # one-sided tops: solid from either side, whatever the winding
			cs.shape = sh
			b.add_child.call_deferred(cs)   # (signals fire while the physics server flushes)
	var col_off := func(_body: Node) -> void:
		var cs := b.get_node_or_null("SticksCol")
		if cs and zone.get_overlapping_bodies().filter(func(o: Node) -> bool: return o != _body).is_empty():
			cs.name = "SticksColGone"
			cs.queue_free()
	zone.body_entered.connect(col_on)
	zone.body_exited.connect(col_off)


## A jumbo craft stick (rounded ends, flat) into `st`: length along x, width along z, placed by xf.
static func _stick(st: SurfaceTool, xf: Transform3D, size: Vector3) -> void:
	var hl := size.x * 0.5
	var r := size.z * 0.5
	var ht := size.y * 0.5
	var ring := PackedVector2Array()   # outline in x/z
	for e in [1.0, -1.0]:
		for j in 7:
			var t := -PI * 0.5 + PI * float(j) / 6.0
			ring.append(Vector2(e * (hl - r + r * cos(t)), -e * r * sin(t)))
	var nb := xf.basis.orthonormalized()
	var m := ring.size()
	var rim_n := func(q: Vector2) -> Vector3:   # smooth outward normal of the rim at q
		var cx := clampf(q.x, -(hl - r), hl - r)
		return nb * Vector3(q.x - cx, 0, q.y).normalized()
	for sgn in [1.0, -1.0]:   # caps: fans from the centre
		var nrm: Vector3 = nb * Vector3(0, sgn, 0)
		var cv := [xf * Vector3(0, sgn * ht, 0), nrm, Vector2.ZERO]
		for j in m:
			var p0 := ring[j]
			var p1 := ring[(j + 1) % m]
			MeshGen._tri(st, cv, [xf * Vector3(p0.x, sgn * ht, p0.y), nrm, p0 * 0.25], [xf * Vector3(p1.x, sgn * ht, p1.y), nrm, p1 * 0.25], nrm)
	for j in m:   # the rim
		var p0 := ring[j]
		var p1 := ring[(j + 1) % m]
		var n0: Vector3 = rim_n.call(p0)
		var n1: Vector3 = rim_n.call(p1)
		var u0 := float(j) / float(m) * 4.0
		var u1 := float(j + 1) / float(m) * 4.0
		var a0 := [xf * Vector3(p0.x, ht, p0.y), n0, Vector2(u0, 0)]
		var b0 := [xf * Vector3(p0.x, -ht, p0.y), n0, Vector2(u0, 0.6)]
		var a1 := [xf * Vector3(p1.x, ht, p1.y), n1, Vector2(u1, 0)]
		var b1 := [xf * Vector3(p1.x, -ht, p1.y), n1, Vector2(u1, 0.6)]
		MeshGen._tri(st, a0, b0, b1, n0 + n1)
		MeshGen._tri(st, a0, b1, a1, n0 + n1)


## The walkable top of a stick (2 triangles) + its outer end (2) for the trimesh collider: the toys only
## ever stand on the sticks (a full box each cost ~1 MB of static memory for the 107 of them).
static func _box_faces(out: PackedVector3Array, xf: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var c := [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
		Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z)]
	for f in [[0, 1, 2, 3], [1, 4, 5, 2]]:
		for k in [0, 1, 2, 0, 2, 3]:
			out.append(xf * (c[f[k]] as Vector3))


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
	# the kid's yellow raincoat dropped at the stand's foot, hood towards the wall: hallway.coat_pocket
	var rain := Mats.surface("fabric", Color.WHITE, {"tint": Color("#e3b23c")})
	var rc := Vector3(-9.0, 0, -4.0)
	var lump := MeshGen.inst(MeshGen.blob(Vector3(14.0, 2.4, 11.0), 2.6, 0.25), rain, rc + Vector3(0, 1.0, 0), b)
	lump.rotation.y = 0.35
	MeshGen.inst(MeshGen.blob(Vector3(5.0, 2.6, 5.0), 2.2, 0.3), rain, rc + Vector3(-5.5, 1.4, 4.0), b).rotation.y = 0.8 # hood
	MeshGen.rcyl(1.3, 9.0, 0.6, rain, rc + Vector3(5.0, 1.1, -3.5), b, 12).rotation = Vector3(0, 0.9, PI * 0.5) # a sleeve
	PropCatalog.box_col(b, Vector3(13.0, 2.2, 10.0), rc + Vector3(0, 1.1, 0), Vector3(0, 0.35, 0))
	if Interact.build_objects():
		var pk: Node3D = load(HALL_OBJ).make(b, "pocket", rc + Vector3(1.5, 2.3, 1.0))
		pk.rotation = Vector3(-PI * 0.5, 0.35, 0)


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
	if Interact.build_objects():
		load(HALL_OBJ).make(b, "rack", Vector3(15.8, 1.45, 0.4))   # hallway.shoe_rack: the red trainer
	else:
		MeshGen.rbox(Vector3(2.6, 2.4, 7.6), 1.0, Mats.toy(Color("#c0392b"), 0.5, "matte"), Vector3(15.8, 2.95, 0.4), b)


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
