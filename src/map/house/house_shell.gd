class_name HouseShell
extends RefCounted
## Shell pieces of the connected apartment. MapBuilder._house_shell hands over to these when a room has
## real door openings (room.openings, see MapBuilder.openings_of): skirting and chair rail split around
## the openings, door frames with jamb linings and a threshold, ajar door leaves, and the window-less
## north wall of the hallway. The single-room versus maps never come here (their shell is unchanged).
##
## Doorway frame (local): x along the wall, y up, z out of the room (into the wall). The interior is z < 0.

const HOUSE_DIR := "res://src/map/house/"
const CASE_HALF := 18.0   ## casing outer half-width: skirting and chair rail stop here (as around the old door)


## Hallway: plain north wall (split at its openings), ceiling, then trims and doors.
static func no_window(room: Dictionary, size: Vector3, shell: Node3D, holes: Dictionary, wp: Material) -> void:
	var w := size.x
	var h := size.y
	var d := size.z
	var t := MapBuilder.WALL_T
	if holes.has("n"):
		MapBuilder._holed_wall(shell, true, w + t * 2, h, t, Vector3(0, 0, -d * 0.5 - t * 0.5), holes.n, wp)
	else:
		MapBuilder._static_box(shell, Vector3(w + t * 2, h, t), Vector3(0, h * 0.5, -d * 0.5 - t * 0.5), wp, 0.05)
	MapBuilder._static_box(shell, Vector3(w + t * 2, t, d + t * 2), Vector3(0, h + t * 0.5, 0), RoomMats.ceiling(), 0.05)
	trims_and_doors(room, size, shell, holes, {})


## Skirting with its bead, chair rail (both stop at the door casings) and crown moulding on the four walls,
## then a frame per opening, the light switch and a socket.
static func trims_and_doors(room: Dictionary, size: Vector3, shell: Node3D, holes: Dictionary, _wnd: Dictionary) -> void:
	var h := size.y
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var base := RoomMats.trim()
	var runs := [ # [wall, length, centre, axis-is-x, inward normal]
		["s", size.x, Vector3(0, 0, hd), true, Vector3(0, 0, -1)],
		["w", size.z, Vector3(-hw, 0, 0), false, Vector3(1, 0, 0)],
		["e", size.z, Vector3(hw, 0, 0), false, Vector3(-1, 0, 0)],
		["n", size.x, Vector3(0, 0, -hd), true, Vector3(0, 0, 1)],
	]
	for r in runs:
		var wid: String = r[0]
		var len: float = r[1]
		var c: Vector3 = r[2]
		var along_x: bool = r[3]
		var n: Vector3 = r[4]
		var axis := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
		var sz := func(thick: float, tall: float, l: float) -> Vector3:
			return Vector3(l, tall, thick) if along_x else Vector3(thick, tall, l)
		var cuts: Array = []        # skirting: every opening (doors: at the casing; cat flap / vent: at its frame)
		var rail_cuts: Array = []   # chair rail: only openings that reach it (doors)
		for hole: Dictionary in holes.get(wid, []):
			var half := CASE_HALF if float(hole.h) > 30.0 else float(hole.w) * 0.5 + 2.4
			cuts.append([float(hole.at) - half, float(hole.at) + half])
			if float(hole.h) > 30.0:
				rail_cuts.append([float(hole.at) - half, float(hole.at) + half])
		for seg in _segments(-len * 0.5, len * 0.5, cuts):
			var l: float = float(seg[1]) - float(seg[0])
			var at: Vector3 = c + axis * ((float(seg[0]) + float(seg[1])) * 0.5)
			MeshGen.rbox(sz.call(1.0, 4.6, l), 0.3, base, at + n * 0.5 + Vector3(0, 2.3, 0), shell)
			MeshGen.rbox(sz.call(1.5, 0.9, l), 0.4, base, at + n * 0.6 + Vector3(0, 4.6, 0), shell)
		for seg in _segments(-len * 0.5, len * 0.5, rail_cuts):
			var l: float = float(seg[1]) - float(seg[0])
			var at: Vector3 = c + axis * ((float(seg[0]) + float(seg[1])) * 0.5)
			MeshGen.rbox(sz.call(1.2, 1.6, l), 0.5, base, at + n * 0.6 + Vector3(0, 30.0, 0), shell)
		MeshGen.rbox(sz.call(2.2, 2.6, len), 0.9, base, c + n * 1.1 + Vector3(0, h - 1.3, 0), shell)
	for wid: String in holes:
		for hole: Dictionary in holes[wid]:
			doorway(shell, size, wid, hole, base)
	# light switch beside the first door that wants one, socket low on the same wall
	for wid: String in holes:
		for hole: Dictionary in holes[wid]:
			if not bool((hole.data as Dictionary).get("switch", true)):
				continue
			var f := frame_of(size, wid, float(hole.at))
			var sw := Node3D.new()
			sw.transform = f
			shell.add_child(sw)
			MeshGen.rbox(Vector3(3.0, 4.6, 0.4), 0.3, base, Vector3(float(hole.w) * 0.5 + 5.5, 38, -0.2), sw)
			MeshGen.rbox(Vector3(1.0, 1.8, 0.6), 0.25, base, Vector3(float(hole.w) * 0.5 + 5.5, 38.4, -0.5), sw)
			return


## [from, to] pieces of [a, b] outside the cut intervals.
static func _segments(a: float, b: float, cuts: Array) -> Array:
	var list := cuts.duplicate()
	list.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var out: Array = []
	var cur := a
	for c in list:
		var lo := clampf(float(c[0]), a, b)
		var hi := clampf(float(c[1]), a, b)
		if lo - cur > 0.5:
			out.append([cur, lo])
		cur = maxf(cur, hi)
	if b - cur > 0.5:
		out.append([cur, b])
	return out


## Room-local frame of an opening: origin on the wall's inner face at floor level, x along the wall,
## z out of the room.
static func frame_of(size: Vector3, wid: String, at: float) -> Transform3D:
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	match wid:
		"s":
			return Transform3D(Basis(Vector3(1, 0, 0), Vector3.UP, Vector3(0, 0, 1)), Vector3(at, 0, hd))
		"n":
			return Transform3D(Basis(Vector3(-1, 0, 0), Vector3.UP, Vector3(0, 0, -1)), Vector3(at, 0, -hd))
		"w":
			return Transform3D(Basis(Vector3(0, 0, 1), Vector3.UP, Vector3(-1, 0, 0)), Vector3(-hw, 0, at))
	return Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)), Vector3(hw, 0, at))


## Door frame (casing on the room face, jamb and head linings through this room's wall), and if the opening
## carries one, the door leaf standing ajar into this room (data.leaf = the theme whose paint it wears,
## data.hinge = +1 / -1 side, data.ajar = degrees) and the threshold saddle across both walls.
static func doorway(shell: Node3D, size: Vector3, wid: String, hole: Dictionary, base: Material) -> void:
	var t := MapBuilder.WALL_T
	var ow := float(hole.w)
	var oh := float(hole.h)
	var half := ow * 0.5
	var data: Dictionary = hole.data
	var root := Node3D.new()
	root.name = "Doorway_%s" % wid
	root.transform = frame_of(size, wid, float(hole.at))
	shell.add_child(root)
	var kind := str(data.get("kind", "door"))
	if kind != "door":
		load(HOUSE_DIR + "passages.gd").build(root, kind, ow, oh, t, data)
		return
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(3.2, oh + 3.0, 1.6), 0.5, base, Vector3(s * (half + 1.4), (oh + 3.0) * 0.5, -0.6), root)
		MeshGen.rbox(Vector3(0.8, oh, t), 0.1, base, Vector3(s * (half - 0.4), oh * 0.5, t * 0.5), root)
	MeshGen.rbox(Vector3(ow + 6.0, 3.2, 1.6), 0.5, base, Vector3(0, oh + 1.6, -0.6), root)
	MeshGen.rbox(Vector3(ow, 0.8, t), 0.1, base, Vector3(0, oh - 0.4, t * 0.5), root)
	if bool(data.get("threshold", false)):
		MeshGen.rbox(Vector3(ow - 1.6, 0.3, t * 2.0 + 1.0), 0.12, RoomMats.door("living_room"), Vector3(0, 0.15, t), root)
	var leaf_theme := str(data.get("leaf", ""))
	if leaf_theme != "":
		if data.has("door_id") and Interact.build_objects():   # story / objects on: a working door (door_interact.gd)
			load(HOUSE_DIR + "door_interact.gd").make(root, str(data.door_id), ow, oh, leaf_theme, float(data.get("hinge", 1.0)),
				float(data.get("ajar", 62.0)), bool(data.get("open", true)), bool(data.get("crawl", true)))
		else:
			_leaf(root, ow, oh, leaf_theme, float(data.get("hinge", 1.0)), float(data.get("ajar", 62.0)))


## The house door (same panels, lever and hinges as the old decorative one), hinged at x = side * half and
## swung `ajar` degrees into the room. Solid: toys walk round it.
static func _leaf(root: Node3D, ow: float, oh: float, theme: String, side: float, ajar: float) -> void:
	var lw := ow - 1.8
	var lh := oh - 0.8
	var door := RoomMats.door(theme)
	var brass := RoomMats.brass()
	var leaf := StaticBody3D.new()
	leaf.name = "DoorLeaf"
	leaf.collision_layer = Layers.WORLD
	leaf.collision_mask = 0
	leaf.position = Vector3(side * (ow * 0.5 - 0.9), 0.4, -0.9)
	leaf.rotation.y = -side * deg_to_rad(ajar)
	root.add_child(leaf)
	var cx := -side * lw * 0.5
	MeshGen.rbox(Vector3(lw, lh, 1.2), 0.4, door, Vector3(cx, lh * 0.5, 0), leaf)
	for f in [-1.0, 1.0]:
		for py in [lh * 0.28, lh * 0.72]:
			MeshGen.rbox(Vector3(lw * 0.73, lh * 0.36, 0.6), 0.6, door, Vector3(cx, py, f * 0.7), leaf)
			MeshGen.rbox(Vector3(lw * 0.63, lh * 0.32, 0.5), 0.8, door, Vector3(cx, py, f * 1.0), leaf)
		var hx := -side * (lw - 4.0)
		MeshGen.rcyl(1.3, 0.8, 0.3, brass, Vector3(hx, lh * 0.5, f * 0.9), leaf, 14).rotation.x = PI * 0.5
		var lever := MeshGen.rbox(Vector3(5.0, 1.0, 1.0), 0.45, brass, Vector3(hx + side * 2.0, lh * 0.5, f * 1.8), leaf)
		lever.rotation.z = -0.06
	for hy in [12.0, lh - 12.0]:
		MeshGen.rcyl(0.6, 4.0, 0.2, brass, Vector3(side * 0.2, hy, 0), leaf, 10)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(lw, lh, 1.4)
	cs.shape = box
	cs.position = Vector3(cx, lh * 0.5, 0)
	leaf.add_child(cs)
