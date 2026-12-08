class_name MapBuilder
extends RefCounted
## Turns a map dictionary (see MapLibrary) into nodes: room shell, window light, environment, props.

const TEX := "res://assets/textures/"
const WALL_T := 4.0


static func v3(a: Variant, fallback := Vector3.ZERO) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	if a is Vector3:
		return a
	return fallback


## Builds everything under `parent`. Returns {spawns: [{team, xform}], toys: [{type, xform}], flags, hill, size}.
static func build(map: Dictionary, parent: Node3D) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var room: Dictionary = map.get("room", {})
	var size := v3(room.get("size", [144, 92, 112]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map.get("name", "room"))
	_room(room, size, parent)
	MeshMerge.merge(parent.get_child(parent.get_child_count() - 1) as Node3D)
	_lighting(room, size, parent)
	var phys: Array = []
	var props := Node3D.new()
	props.name = "Props"
	parent.add_child(props)
	for p in map.get("props", []):
		var body := PropCatalog.build(str(p.get("type", "block")), p.get("params", {}), rng)
		body.position = v3(p.get("pos"))
		body.rotation.y = deg_to_rad(float(p.get("rot", 0.0)))
		MeshMerge.merge(body)
		_merge_bodies(body)
		props.add_child(body)
		_collect_props(body, phys)
	for i in phys.size():
		(phys[i] as PhysicsProp).prop_id = i # same order on every machine -> stable network ids
	print("[map] '%s' built in %d ms (%d physics props)" % [map.get("name", "?"), (Time.get_ticks_usec() - t0) / 1000, phys.size()])
	var info := {"spawns": [], "toys": [], "flags": [], "hill": {}, "size": size, "props": phys}
	for s in map.get("spawns", []):
		info.spawns.append({"team": int(s.get("team", -1)), "xform": _xform(s)})
	for t in map.get("toys", []):
		info.toys.append({"type": str(t.get("type")), "xform": _xform(t)})
	for f in map.get("flags", []):
		info.flags.append({"team": int(f.get("team", 0)), "pos": v3(f.get("pos"))})
	var hill: Dictionary = map.get("hill", {})
	if not hill.is_empty():
		info.hill = {"pos": v3(hill.get("pos")), "radius": float(hill.get("radius", 10.0))}
	return info


static func _merge_bodies(n: Node) -> void:
	for c in n.get_children():
		if c is PhysicsProp:
			MeshMerge.merge(c as Node3D)
		_merge_bodies(c)
	if n is PhysicsProp and n.get_parent() == null:
		MeshMerge.merge(n as Node3D)


static func _collect_props(n: Node, out: Array) -> void:
	if n is PhysicsProp:
		out.append(n)
	for c in n.get_children():
		_collect_props(c, out)


## Room type: "bedroom" (default), and the other rooms of the same house. Decor and lighting mood key off it.
static func theme_of(room: Dictionary) -> String:
	return str(room.get("theme", "bedroom"))


## The main (sun) window on the north (-Z) wall: centre x, width w, sill and top heights.
## A room overrides any of them with room.window = {x, w, sill, top}.
static func window_of(room: Dictionary) -> Dictionary:
	var wnd: Dictionary = room.get("window", {})
	return {"x": float(wnd.get("x", 4.0)), "w": float(wnd.get("w", 46.0)),
		"sill": float(wnd.get("sill", 32.0)), "top": float(wnd.get("top", 74.0))}


static func _xform(d: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(d.get("rot", 0.0)))), v3(d.get("pos")))


static func _static_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, r := 0.2, cast := true) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Layers.WORLD
	b.collision_mask = 0
	b.position = pos
	parent.add_child(b)
	var mi := MeshGen.rbox(size, r, mat, Vector3.ZERO, b)
	if not cast:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	return b


## Where the (decorative) door is: south wall, centred at x. A room overrides it with room.door = {x}.
static func door_of(room: Dictionary) -> Dictionary:
	var dr: Dictionary = room.get("door", {})
	return {"x": float(dr.get("x", 44.0))}


## Room shell = the house (same in every room: floor, walls with the north window, frame, sill, glass
## collider, curtains, garden and sky, ceiling, mouldings, door) + the decor of the room's theme.
static func _room(room: Dictionary, size: Vector3, parent: Node3D) -> void:
	var shell := Node3D.new()
	shell.name = "Room"
	parent.add_child(shell)
	var theme := theme_of(room)
	_house_shell(room, size, shell)
	if theme == "bedroom":
		_bedroom_decor(size, shell)
	else:
		HouseProps.decor(theme, room, size, shell) # src/map/rooms/*
	if Settings.quality >= 2:
		_dust_motes(shell)


static func _house_shell(room: Dictionary, size: Vector3, shell: Node3D) -> void:
	var theme := theme_of(room)
	var w := size.x
	var h := size.y
	var d := size.z
	var hw := w * 0.5
	var hd := d * 0.5
	# floor
	var floor_mat := RoomMats.floor(theme)
	_static_box(shell, Vector3(w + WALL_T * 2, 4, d + WALL_T * 2), Vector3(0, -2, 0), floor_mat, 0.1)
	# wallpaper / paint / tiles
	var wp := RoomMats.walls(theme, room)
	var t := WALL_T
	# south, west, east walls (full)
	_static_box(shell, Vector3(w + t * 2, h, t), Vector3(0, h * 0.5, hd + t * 0.5), wp, 0.05)
	_static_box(shell, Vector3(t, h, d), Vector3(-hw - t * 0.5, h * 0.5, 0), wp, 0.05)
	_static_box(shell, Vector3(t, h, d), Vector3(hw + t * 0.5, h * 0.5, 0), wp, 0.05)
	# north wall with a window opening (room.window overrides, see window_of)
	var wnd := window_of(room)
	var win_w: float = wnd.w
	var win_x: float = wnd.x
	var sill: float = wnd.sill
	var win_top: float = wnd.top
	var zN := -hd - t * 0.5
	var left_w := (win_x - win_w * 0.5) - (-hw - t)
	var right_w := (hw + t) - (win_x + win_w * 0.5)
	_static_box(shell, Vector3(left_w, h, t), Vector3(-hw - t + left_w * 0.5, h * 0.5, zN), wp, 0.05)
	_static_box(shell, Vector3(right_w, h, t), Vector3(hw + t - right_w * 0.5, h * 0.5, zN), wp, 0.05)
	_static_box(shell, Vector3(win_w, sill, t), Vector3(win_x, sill * 0.5, zN), wp, 0.05)
	_static_box(shell, Vector3(win_w, h - win_top, t), Vector3(win_x, (h + win_top) * 0.5, zN), wp, 0.05)
	# window frame, sill ledge, mullions, glass
	var white := RoomMats.window_frame()
	_static_box(shell, Vector3(win_w + 6, 1.6, 7), Vector3(win_x, sill + 0.8, -hd + 1.0), white, 0.5)
	MeshGen.rbox(Vector3(win_w + 4, 2.2, 1.2), 0.4, white, Vector3(win_x, sill - 1.1, -hd + 0.4), shell)
	for fx in [-1.0, 1.0]:
		_static_box(shell, Vector3(2.0, win_top - sill, 2.0), Vector3(win_x + fx * (win_w * 0.5 - 1.0), (sill + win_top) * 0.5, -hd - 1.0), white, 0.5)
		MeshGen.rbox(Vector3(2.6, win_top - sill + 2.6, 0.9), 0.35, white, Vector3(win_x + fx * (win_w * 0.5 + 1.0), (sill + win_top) * 0.5, -hd + 0.25), shell)
	_static_box(shell, Vector3(win_w, 2.0, 2.0), Vector3(win_x, win_top - 1.0, -hd - 1.0), white, 0.5)
	MeshGen.rbox(Vector3(win_w + 4.6, 2.6, 0.9), 0.35, white, Vector3(win_x, win_top + 1.0, -hd + 0.25), shell)
	MeshGen.rbox(Vector3(1.4, win_top - sill, 1.4), 0.4, white, Vector3(win_x, (sill + win_top) * 0.5, -hd - 2.0), shell)
	MeshGen.rbox(Vector3(win_w, 1.4, 1.4), 0.4, white, Vector3(win_x, (sill + win_top) * 0.5, -hd - 2.0), shell)
	# the glass is solid: planes and grenades stay in the room
	# (collider only: a visible glass pane was one more transparent shader variant, ~40 MB on High)
	var pane := StaticBody3D.new()
	pane.collision_layer = Layers.WORLD
	pane.collision_mask = 0
	pane.position = Vector3(win_x, (sill + win_top) * 0.5, -hd - 2.8)
	var pane_cs := CollisionShape3D.new()
	var pane_box := BoxShape3D.new()
	pane_box.size = Vector3(win_w - 2.0, win_top - sill - 1.0, 0.4)
	pane_cs.shape = pane_box
	pane.add_child(pane_cs)
	shell.add_child(pane)
	# curtains: draped cloth with folds, tie-backs, rod with ball finials
	# (room.curtains = {w, off} narrows them beside wall cabinets; defaults = the bedroom's)
	var curtain := RoomMats.curtain(theme)
	var cur: Dictionary = room.get("curtains", {})
	var cw: float = cur.get("w", 13.0)
	var coff: float = cur.get("off", 6.5)
	var ch := win_top - sill + 22.0
	for fx in [-1.0, 1.0]:
		var cx: float = win_x + fx * (win_w * 0.5 + coff)
		var c := MeshGen.inst(MeshGen.cloth(cw, ch, 4.5 * cw / 13.0, 0.8, 0.3, 0.42, 0.5, fx), curtain, Vector3(cx, sill - 10.0, -hd + 2.4), shell)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var tie := MeshGen.rbox(Vector3(7.4, 1.3, 4.4), 0.6, RoomMats.curtain_tie(theme), Vector3(cx + fx * 3.25 * cw / 13.0, sill - 10.0 + ch * 0.42, -hd + 2.4), shell)
		tie.rotation.z = fx * 0.12
	var brass := RoomMats.brass()
	MeshGen.cylinder(0.7, win_w + (coff + 10.5) * 2.0, brass, Vector3(win_x, win_top + 12, -hd + 1.8), shell).rotation.z = PI * 0.5
	for fx in [-1.0, 1.0]:
		MeshGen.sphere(1.5, brass, Vector3(win_x + fx * (win_w * 0.5 + coff + 11.1), win_top + 12, -hd + 1.8), shell, 14)
		MeshGen.rbox(Vector3(1.0, 1.0, 2.4), 0.3, brass, Vector3(win_x + fx * (win_w * 0.5 + coff + 7.5), win_top + 12, -hd + 0.8), shell)
	# sky backdrop seen through the window
	var sky := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(560, 300)
	sky.mesh = quad
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://src/map/sky_backdrop.gdshader")
	sky.material_override = sky_mat
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.position = Vector3(win_x, sill + 60, -hd - 170)
	shell.add_child(sky)
	# the same garden for every room of the house, seen from where this room's window is
	var garden: Dictionary = room.get("garden", {})
	_garden(shell, float(garden.get("x", win_x)), hd)
	# ceiling
	_static_box(shell, Vector3(w + t * 2, t, d + t * 2), Vector3(0, h + t * 0.5, 0), RoomMats.ceiling(), 0.05)
	# skirting boards with a rounded top bead, chair rail, crown moulding (one batched material)
	var base := RoomMats.trim()
	var door_x: float = door_of(room).x
	var runs := [ # [length, centre, axis-is-x, inward normal]
		[w, Vector3(0, 0, hd), true, Vector3(0, 0, -1)],
		[d, Vector3(-hw, 0, 0), false, Vector3(1, 0, 0)],
		[d, Vector3(hw, 0, 0), false, Vector3(-1, 0, 0)],
		[w, Vector3(0, 0, -hd), true, Vector3(0, 0, 1)],
	]
	for r in runs:
		var len: float = r[0]
		var c: Vector3 = r[1]
		var along_x: bool = r[2]
		var n: Vector3 = r[3]
		var sz := func(thick: float, tall: float) -> Vector3:
			return Vector3(len, tall, thick) if along_x else Vector3(thick, tall, len)
		if not (along_x and n.z > 0.0):
			MeshGen.rbox(sz.call(1.0, 4.6), 0.3, base, c + n * 0.5 + Vector3(0, 2.3, 0), shell)
			MeshGen.rbox(sz.call(1.5, 0.9), 0.4, base, c + n * 0.6 + Vector3(0, 4.6, 0), shell)
		if not (along_x and n.z < 0.0): # the south wall rail is split around the door below
			MeshGen.rbox(sz.call(1.2, 1.6), 0.5, base, c + n * 0.6 + Vector3(0, 30.0, 0), shell)
		MeshGen.rbox(sz.call(2.2, 2.6), 0.9, base, c + n * 1.1 + Vector3(0, h - 1.3, 0), shell)
	MeshGen.rbox(Vector3(door_x - 18.0 + hw, 1.6, 1.2), 0.5, base, Vector3((-hw + door_x - 18.0) * 0.5, 30.0, hd - 0.6), shell)
	MeshGen.rbox(Vector3(hw - door_x - 18.0, 1.6, 1.2), 0.5, base, Vector3((hw + door_x + 18.0) * 0.5, 30.0, hd - 0.6), shell)
	# north wall skirting stops at the window wall sections
	MeshGen.rbox(Vector3(win_x - win_w * 0.5 + hw, 4.6, 1.0), 0.3, base, Vector3((-hw + win_x - win_w * 0.5) * 0.5, 2.3, -hd + 0.5), shell)
	MeshGen.rbox(Vector3(hw - win_x - win_w * 0.5, 4.6, 1.0), 0.3, base, Vector3((hw + win_x + win_w * 0.5) * 0.5, 2.3, -hd + 0.5), shell)
	MeshGen.rbox(Vector3(win_w, 4.6, 1.0), 0.3, base, Vector3(win_x, 2.3, -hd + 0.5), shell)
	# door (south wall, decorative): casing, raised panels, lever handle, hinges
	var door := RoomMats.door()
	MeshGen.rbox(Vector3(30, 72, 1.2), 0.4, door, Vector3(door_x, 36, hd - 0.4), shell)
	for py in [20.0, 52.0]:
		MeshGen.rbox(Vector3(22, 26, 0.6), 0.6, door, Vector3(door_x, py, hd - 1.1), shell)
		MeshGen.rbox(Vector3(19, 23, 0.5), 0.8, door, Vector3(door_x, py, hd - 1.4), shell)
	for cx in [door_x - 16.4, door_x + 16.4]:
		MeshGen.rbox(Vector3(3.2, 75, 1.6), 0.5, base, Vector3(cx, 37.5, hd - 0.6), shell)
	MeshGen.rbox(Vector3(36, 3.2, 1.6), 0.5, base, Vector3(door_x, 73.6, hd - 0.6), shell)
	MeshGen.rcyl(1.3, 0.8, 0.3, brass, Vector3(door_x - 11.0, 36, hd - 1.3), shell, 14).rotation.x = PI * 0.5
	var lever := MeshGen.rbox(Vector3(5.0, 1.0, 1.0), 0.45, brass, Vector3(door_x - 9.0, 36, hd - 2.2), shell)
	lever.rotation.z = -0.06
	MeshGen.rbox(Vector3(1.6, 4.5, 0.4), 0.2, brass, Vector3(door_x - 11.0, 30.5, hd - 1.0), shell)
	for hy in [12.0, 60.0]:
		MeshGen.rcyl(0.6, 4.0, 0.2, brass, Vector3(door_x + 14.6, hy, hd - 1.0), shell, 10)
	# light switch beside the door + a socket near the west corner
	MeshGen.rbox(Vector3(3.0, 4.6, 0.4), 0.3, base, Vector3(door_x + 20.5, 38, hd - 0.2), shell)
	MeshGen.rbox(Vector3(1.0, 1.8, 0.6), 0.25, base, Vector3(door_x + 20.5, 38.4, hd - 0.5), shell)
	MeshGen.rbox(Vector3(3.6, 3.6, 0.4), 0.3, base, Vector3(-hw + 12.0, 9, hd - 0.2), shell)
	for ox in [-0.7, 0.7]:
		MeshGen.rbox(Vector3(0.3, 0.9, 0.3), 0.1, Mats.toy(Color(0.2, 0.2, 0.22), 0.6, "matte"), Vector3(-hw + 12.0 + ox, 9, hd - 0.42), shell)


## The kid's bedroom: posters, taped drawings, growth chart, clock, dome lamp, glow stars, mobile, decals.
static func _bedroom_decor(size: Vector3, shell: Node3D) -> void:
	var h := size.y
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var brass := RoomMats.brass()
	# wall art from the generated atlas: framed posters, taped drawings, growth chart, clock
	_framed(shell, "poster_space", Vector3(-hw + 0.6, 56, 4), Vector3(0, PI * 0.5, 0), 34.0, Color(0.25, 0.5, 0.95))
	_framed(shell, "poster_dino", Vector3(-12, 56, hd - 0.6), Vector3(0, PI, 0), 30.0, Color(0.3, 0.75, 0.4))
	_framed(shell, "poster_abc", Vector3(52, 58, -hd + 0.6), Vector3.ZERO, 20.0, Color(1.0, 0.6, 0.2))
	_taped(shell, "drawing_tank", Vector3(46, 40, -hd + 0.25), Vector3(0, 0, 0.05), 10.0)
	_taped(shell, "drawing_house", Vector3(60, 39, -hd + 0.25), Vector3(0, 0, -0.07), 10.0)
	_taped(shell, "drawing_rainbow", Vector3(-hw + 0.25, 40, 30), Vector3(0, PI * 0.5, 0.06), 11.0)
	var chart := MeshGen.inst(MeshGen.atlas_quad(Vector2(6, 48), ArtRegions.R["growth"]), Mats.art(0.5, true), Vector3(20, 28, hd - 0.25), shell)
	chart.rotation.y = PI
	_clock(shell, Vector3(44, 83, hd - 0.4), PI)
	# ceiling lamp
	MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(7.5, 0), Vector2(7.6, 0.4), Vector2(6.8, 2.4), Vector2(4.5, 3.6), Vector2(0, 4.0)]), 32, "ceiling_dome"), Mats.emissive(Color(1.0, 0.97, 0.9), 1.2), Vector3(0, h - 4.0, 6), shell).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MeshGen.rcyl(8.2, 0.8, 0.3, brass, Vector3(0, h - 0.3, 6), shell, 32)
	_ceiling_decor(shell, h)
	if Settings.quality >= 1:
		_decals(shell, hw, hd)


## Red wall clock (atlas face, hands), facing the room. rot_y = PI on the south wall.
static func _clock(parent: Node3D, pos: Vector3, rot_y: float) -> void:
	var clock := Node3D.new()
	clock.position = pos
	clock.rotation.y = rot_y
	parent.add_child(clock)
	MeshGen.inst(MeshGen.lathe(MeshGen.rounded_cyl_profile(6.2, 1.6, 0.7), 32, "clock_rim"), Mats.toy(Color(0.95, 0.35, 0.3), 0.3, "gloss"), Vector3(0, 0, -0.4), clock).rotation.x = PI * 0.5
	MeshGen.inst(MeshGen.atlas_disc(5.4, ArtRegions.R["clock"]), Mats.art(0.4, true), Vector3(0, 0, 0.45), clock)
	var hands := Mats.toy(Color(0.15, 0.15, 0.2), 0.4, "gloss")
	MeshGen.rbox(Vector3(0.45, 3.2, 0.15), 0.1, hands, Vector3(0.8, 1.2, 0.6), clock).rotation.z = -0.6
	MeshGen.rbox(Vector3(0.35, 4.4, 0.15), 0.1, hands, Vector3(-1.1, -1.6, 0.7), clock).rotation.z = 2.5
	MeshGen.sphere(0.45, hands, Vector3(0, 0, 0.75), clock, 8)


## What the window looks out on: lawn, white picket fence, a big leafy tree (its shadow dapples the
## room floor through the window), bushes and flowers. Decorative, no collision.
static func _garden(shell: Node3D, win_x: float, hd: float) -> void:
	var z0 := -hd - 4.0
	var grass := Mats.toy(Color(0.42, 0.72, 0.32), 0.9, "matte")
	MeshGen.rbox(Vector3(420, 4, 190), 1.0, grass, Vector3(win_x, -2.0, z0 - 95.0), shell)
	var white := Mats.toy(Color(0.97, 0.96, 0.92), 0.5, "satin")
	var picket := MeshGen.extrude(PackedVector2Array([Vector2(-1.3, 0), Vector2(1.3, 0), Vector2(1.3, 20), Vector2(0, 23), Vector2(-1.3, 20)]), 1.0, 0.25, "picket")
	var fz := z0 - 34.0
	var x := win_x - 120.0
	while x < win_x + 120.0:
		MeshGen.inst(picket, white, Vector3(x, 0, fz), shell)
		x += 4.4
	for ry in [7.0, 16.0]:
		MeshGen.rbox(Vector3(240, 1.6, 0.8), 0.3, white, Vector3(win_x, ry, fz - 0.9), shell)
	var leaf := Mats.toy(Color(0.3, 0.62, 0.26), 0.6, "leaf")
	var leaf2 := Mats.toy(Color(0.4, 0.7, 0.3), 0.6, "leaf")
	var bark := Mats.toy(Color(0.45, 0.31, 0.2), 0.85, "matte")
	# the tree
	var tp := Vector3(win_x + 20.0, 0, z0 - 68.0) # just beside the sun's path: only its edge dapples the beam
	MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(7.5, 0), Vector2(5.0, 6), Vector2(4.2, 40), Vector2(3.4, 75), Vector2(0, 78)]), 14, "tree_trunk"), bark, tp, shell)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 9:
		var a := TAU * float(i) / 9.0
		var r := 14.0 + rng.randf() * 10.0
		var c := tp + Vector3(cos(a) * r * 0.9, 78.0 + rng.randf_range(-10, 16), sin(a) * r * 0.6)
		var sz := Vector3.ONE * rng.randf_range(22, 32)
		MeshGen.inst(MeshGen.blob(sz, 2.2, 0.0, 16), leaf if i % 2 == 0 else leaf2, c, shell)
	MeshGen.inst(MeshGen.blob(Vector3(36, 30, 34), 2.2, 0.0, 18), leaf2, tp + Vector3(0, 96, 0), shell)
	# bushes with flowers along the fence
	var flower_cols := [Color(1.0, 0.45, 0.6), Color(1.0, 0.85, 0.25), Color(0.75, 0.5, 1.0), Color(1, 1, 1)]
	for i in 7:
		var bp := Vector3(win_x - 70.0 + float(i) * 24.0 + rng.randf_range(-5, 5), 4.0, fz + 8.0)
		MeshGen.inst(MeshGen.blob(Vector3(16, 12, 10) * rng.randf_range(0.8, 1.2), 2.4, 0.0, 14), leaf if i % 2 else leaf2, bp, shell)
		for k in 4:
			MeshGen.sphere(0.9, Mats.toy(flower_cols[(i + k) % 4], 0.4, "gloss"), bp + Vector3(rng.randf_range(-6, 6), rng.randf_range(2, 6), 4.5), shell, 8)


## A few slow dust motes floating in the window's sunbeam (one static emitter, High quality only).
static func _dust_motes(shell: Node3D) -> void:
	var sun_dir := Vector3(0.28, -0.52, 0.81).normalized()
	var p := GPUParticles3D.new()
	p.name = "DustMotes"
	p.amount = 90
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.fixed_fps = 30
	p.position = Vector3(4, 53, -56) + sun_dir * 52.0
	p.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26, 20, 26)
	pm.direction = Vector3(0.3, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0, -0.03, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	pm.scale_min = 0.07
	pm.scale_max = 0.14
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(0.55, 0.52, 0.45, 0), Color(0.55, 0.52, 0.45, 0.8), Color(0.55, 0.52, 0.45, 0.8), Color(0.55, 0.52, 0.45, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	# shares the effect system's soft additive billboard (no extra shader variant)
	p.draw_pass_1 = Particles._quad(true)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(p)


## Glow-in-the-dark stars on the ceiling and a slowly turning space mobile above the play-mat.
static func _ceiling_decor(shell: Node3D, h: float) -> void:
	var glow := Mats.emissive(Color(0.92, 1.0, 0.78), 0.55)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in 16:
		var p := Vector3(rng.randf_range(-62, 62), h - 0.25, rng.randf_range(-48, 48))
		if p.distance_to(Vector3(0, h, 6)) < 14.0 or p.distance_to(Vector3(6, h, 6)) < 10.0:
			continue
		var s := rng.randf_range(1.2, 2.6)
		var st := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, s, s * 0.45), 0.3, 0.08, "ceil_star_%d" % i), glow, p, shell)
		st.rotation = Vector3(PI * 0.5, rng.randf_range(0, TAU), 0)
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# mobile: hook, crossed rods, strings, planets / moon / star / rocket
	var hook := Vector3(-20, h, 10)
	var white := Mats.toy(Color(0.97, 0.96, 0.92), 0.4, "satin")
	MeshGen.rcyl(1.4, 0.8, 0.3, white, hook - Vector3(0, 0.4, 0), shell, 14)
	MeshGen.cylinder(0.08, 10.0, white, hook - Vector3(0, 5.0, 0), shell, -1.0, 4)
	var spin := Node3D.new()
	spin.name = "Mobile"
	spin.set_meta("no_merge", true)
	spin.position = hook - Vector3(0, 10.0, 0)
	shell.add_child(spin)
	for a in [0.0, PI * 0.5]:
		var rod := MeshGen.rcyl(0.35, 22.0, 0.15, PropCatalog.wood(Color(1, 0.92, 0.8), false), Vector3.ZERO, spin, 10)
		rod.rotation = Vector3(0, a, PI * 0.5)
	var items := [
		["planet", Vector3(11, 0, 0), 7.0, Color(0.95, 0.55, 0.3)],
		["moon", Vector3(-11, 0, 0), 9.0, Color(1.0, 0.92, 0.55)],
		["star", Vector3(0, 0, 11), 6.0, Color(1.0, 0.82, 0.2)],
		["rocket", Vector3(0, 0, -11), 8.0, Color(0.95, 0.3, 0.28)],
	]
	for it in items:
		var at: Vector3 = it[1]
		var drop: float = it[2]
		var c: Color = it[3]
		MeshGen.cylinder(0.05, drop, white, at - Vector3(0, drop * 0.5, 0), spin, -1.0, 4)
		var o := at - Vector3(0, drop + 2.2, 0)
		match it[0]:
			"planet":
				MeshGen.sphere(2.2, Mats.toy(c, 0.3, "gloss"), o, spin, 20)
				var ring := MeshGen.torus(2.9, 3.5, Mats.toy(Color(0.98, 0.85, 0.5), 0.3, "gloss"), o, spin)
				ring.rotation.x = 0.4
				ring.scale = Vector3(1, 0.25, 1)
			"moon":
				var pts := PackedVector2Array()
				for k in 25:
					var t := PI * 0.5 + PI * float(k) / 24.0
					pts.append(Vector2(cos(t), sin(t)) * 2.6)
				for k in 25:
					var t := PI * 1.5 - PI * float(k) / 24.0
					pts.append(Vector2(cos(t) * 1.5 - 0.9, sin(t) * 2.2))
				MeshGen.inst(MeshGen.extrude(pts, 0.8, 0.25, "mobile_moon"), Mats.toy(c, 0.3, "gloss"), o, spin)
			"star":
				MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 2.4, 1.05), 0.8, 0.25, "mobile_star"), Mats.toy(c, 0.3, "gloss"), o, spin)
			"rocket":
				MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, -2.6), Vector2(1.1, -2.4), Vector2(1.2, 0.8), Vector2(0.8, 2.2), Vector2(0, 3.2)]), 16, "mobile_rocket"), Mats.toy(Color(0.96, 0.96, 0.98), 0.3, "gloss"), o, spin)
				MeshGen.sphere(0.55, Mats.toy(Color(0.35, 0.75, 1.0), 0.2, "gloss"), o + Vector3(0, 0.6, 1.0), spin, 10)
				for k in 3:
					var fin := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(0, 0), Vector2(1.6, -0.6), Vector2(0, 2.0)]), 0.25, 0.08, "mobile_fin"), Mats.toy(c, 0.3, "gloss"), Vector3.ZERO, spin)
					fin.transform = Transform3D(Basis(Vector3.UP, TAU * k / 3.0), o + Basis(Vector3.UP, TAU * k / 3.0) * Vector3(1.0, -2.4, 0))
	# merged per material, then turned slowly forever (cosmetic; tween dies with the node)
	MeshMerge.merge(spin)
	if spin.is_inside_tree():
		var tw := spin.create_tween().set_loops()
		tw.tween_property(spin, "rotation:y", TAU, 60.0).as_relative()


## Framed print from the art atlas. width = picture width; frame colour = accent.
static func _framed(parent: Node3D, region: String, pos: Vector3, rot: Vector3, width: float, accent: Color) -> void:
	var r: Rect2 = ArtRegions.R[region]
	var hgt := width / (r.size.x / r.size.y)
	var root := Node3D.new()
	root.position = pos
	root.rotation = rot
	parent.add_child(root)
	var frame := Mats.toy(accent, 0.35, "gloss")
	var t := 1.6
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(width + t * 2.0, t, 1.2), 0.5, frame, Vector3(0, s * (hgt + t) * 0.5, 0.3), root)
		MeshGen.rbox(Vector3(t, hgt, 1.2), 0.5, frame, Vector3(s * (width + t) * 0.5, 0, 0.3), root)
	MeshGen.rbox(Vector3(width + 0.4, hgt + 0.4, 0.3), 0.1, Mats.toy(Color(0.97, 0.97, 0.95), 0.6, "matte"), Vector3(0, 0, 0.1), root)
	MeshGen.inst(MeshGen.atlas_quad(Vector2(width, hgt), r), Mats.art(0.35, true), Vector3(0, 0, 0.3), root)


## Paper drawing stuck to the wall with two strips of tape.
static func _taped(parent: Node3D, region: String, pos: Vector3, rot: Vector3, width: float) -> void:
	var r: Rect2 = ArtRegions.R[region]
	var hgt := width / (r.size.x / r.size.y)
	var root := Node3D.new()
	root.position = pos
	root.rotation = rot
	parent.add_child(root)
	MeshGen.inst(MeshGen.atlas_quad(Vector2(width, hgt), r), Mats.art(0.85), Vector3(0, 0, 0.02), root)
	var tape := Mats.toy(Color(0.98, 0.95, 0.75), 0.5, "matte")
	for s in [-1.0, 1.0]:
		var tp := MeshGen.rbox(Vector3(3.0, 1.0, 0.06), 0.02, tape, Vector3(s * width * 0.42, hgt * 0.5, 0.06), root)
		tp.rotation.z = s * 0.5


## Floor scuffs, a crayon scribble on the wall and stickers (projected decals; not on the low profile).
static func _decals(parent: Node3D, hw: float, hd: float) -> void:
	var A := "res://assets/textures/art/"
	var defs := [ # texture, position, rotation, size
		["decal_scuff.png", Vector3(-6, 0, -22), Vector3(0, 0.4, 0), Vector3(22, 2, 22)],
		["decal_scuff.png", Vector3(40, 0, 18), Vector3(0, 2.1, 0), Vector3(26, 2, 26)],
		["decal_scuff.png", Vector3(-40, 0, -40), Vector3(0, 1.2, 0), Vector3(20, 2, 20)],
		["decal_scribble.png", Vector3(-hw, 12, 32), Vector3(0, 0, -PI * 0.5), Vector3(14, 2, 14)],
		["decal_star.png", Vector3(44, 62, hd - 1.4), Vector3(-PI * 0.5, 0, 0), Vector3(5, 2, 5)],
		["decal_heart.png", Vector3(50, 48, hd - 1.4), Vector3(-PI * 0.5, 0, 0.3), Vector3(4, 2, 4)],
		["decal_bolt.png", Vector3(38, 10, hd - 1.4), Vector3(-PI * 0.5, 0, -0.2), Vector3(4, 2, 4)],
	]
	for dd in defs:
		var p: String = A + dd[0]
		if not ResourceLoader.exists(p):
			continue
		var dc := Decal.new()
		dc.texture_albedo = load(p)
		dc.position = dd[1]
		dc.rotation = dd[2]
		dc.size = dd[3]
		dc.cull_mask = 1
		dc.upper_fade = 0.2
		dc.lower_fade = 0.2
		parent.add_child(dc)


static func _lighting(room: Dictionary, size: Vector3, parent: Node3D) -> void:
	var _theme := theme_of(room)
	var q: int = Settings.quality
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	var dir := Vector3(0.28, -0.52, 0.81).normalized()
	sun.basis = Basis.looking_at(dir, Vector3.UP)
	sun.light_color = Color(1.0, 0.92, 0.78)
	sun.light_energy = 2.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 320.0
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 0.8
	sun.light_volumetric_fog_energy = 1.4
	parent.add_child(sun)

	# soft interior fill (no shadows): a big warm bounce from the floor and a cool one from the ceiling
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, size.y * 0.75, 6)
	fill.omni_range = size.x * 1.1
	fill.omni_attenuation = 0.6
	fill.light_energy = 0.55
	fill.light_color = Color(1.0, 0.94, 0.86)
	fill.light_specular = 0.15
	fill.shadow_enabled = false
	parent.add_child(fill)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.86, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.8, 0.88)
	env.ambient_light_energy = 0.75 if q >= 2 else 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.02
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.08
	if q >= 1:
		env.ssao_enabled = true
		env.ssao_radius = 2.5
		env.ssao_intensity = 1.6
		env.ssao_power = 1.3
	if q >= 2:
		env.ssil_enabled = true
		env.ssil_radius = 8.0
		env.ssil_intensity = 0.8
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0015
		env.volumetric_fog_albedo = Color(1.0, 0.97, 0.92)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 260.0
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.ssr_enabled = false # tried: barely visible on the laminate, not worth the cost
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 3 # 3 cover the whole room from anywhere (cell 0.6 -> 307 units); the 4th only covered outside: -72 MB VRAM per viewport, same image (perf)
		env.sdfgi_min_cell_size = 0.6
		env.sdfgi_bounce_feedback = 0.6
		env.sdfgi_energy = 1.2
		env.sdfgi_normal_bias = 1.1
		env.sdfgi_probe_bias = 1.1
	we.environment = env
	parent.add_child(we)

	# Reflection probe so glossy plastic and the floor pick up the room.
	var probe := ReflectionProbe.new()
	probe.size = size + Vector3(2, 2, 2)
	probe.position = Vector3(0, size.y * 0.5, 0)
	probe.origin_offset = Vector3(0, -size.y * 0.3, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.intensity = 0.7
	parent.add_child(probe)
