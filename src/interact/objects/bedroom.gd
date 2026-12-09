extends RefCounted
## Bedroom household objects (story chapter 1 and 7, docs/STORY.md §12). Built by small hooks in
## PropCatalog (bookshelf, desk, toy chest, desk lamp) and MapBuilder._bedroom_decor, only when the match
## has objects on (Interact.build_objects()); otherwise the room keeps its still props.
##   bedroom.book_<n> (all bookshelf books, bottom shelf first, left to right), bedroom.toy_chest (heavy lid),
##   bedroom.drawer_1/2 (desk), bedroom.walkie_talkie (on the desk), bedroom.desk_lamp,
##   bedroom.light_switch (pull cord by the door), bedroom.night_light (the moon socket), bedroom.clock
##   (a wind-up alarm clock on the floor).

const OBJ := "res://src/interact/objects/"


## A bookshelf book (PropCatalog._bookshelf): bedroom.book_<n>, numbered across the shelf in build order.
static func book(shelf: Node3D, b: Node3D) -> void:
	var n: int = int(shelf.get_meta("ix_books", 0)) + 1
	shelf.set_meta("ix_books", n)
	load(OBJ + "book.gd").build(b, "book_%d" % n)


## Desk (PropCatalog._desk): two working drawers and the walkie-talkie. Returns true (static fronts skipped).
static func desk(b: Node3D) -> bool:
	var white := PropCatalog.painted(Color(0.97, 0.95, 0.91))
	var dr: Script = load(OBJ + "drawer.gd")
	dr.build(b, "drawer_1", Vector3(15, 23.0, 11.1), Vector3(14.2, 4.0, 15.0), white, "stationery")
	dr.build(b, "drawer_2", Vector3(15, 18.2, 11.1), Vector3(14.2, 4.0, 15.0), white, "none")
	load(OBJ + "pickup.gd").make(b, "walkie_talkie", "Walkie-talkie", Vector3(-9.0, 28.3, -6.5), "walkie", 0.4)
	return true


## Desk lamp (PropCatalog._lamp, a physics prop): its spot, spill and bulb switch with the toggle on its base.
static func desk_lamp(b: Node3D, nodes: Array) -> void:
	var t: Node3D = load(OBJ + "toggle.gd").make(b, "desk_lamp", "Desk lamp", Vector3.ZERO, "Turn on the lamp", "Turn off the lamp")
	t.default_on = true
	t.focus = Vector3(2.8, 2.2, 2.0)
	t.target_radius = 1.4
	t.reach = 5.0
	t.on_nodes = nodes
	t.knob = Node3D.new()
	t.knob.position = Vector3(2.8, 2.0, 2.0)
	t.add_child(t.knob)
	MeshGen.rcyl(0.75, 0.6, 0.2, Mats.toy(Color(0.84, 0.84, 0.86), 0.28, "metal"), Vector3.ZERO, t.knob, 10)
	t.knob_dip = Vector3(0, -0.25, 0)
	t.finish()
	for n in nodes:
		(n as Node3D).visible = true


## The toy chest, working (replaces PropCatalog._toy_chest's still build): a hollow box with toys inside and
## a heavy lid on back hinges (only a heavy toy can lift it: teddy, tank, robot, dino). Container.
static func toy_chest(b: Node3D) -> bool:
	var red := PropCatalog.painted(Color(0.88, 0.27, 0.24))
	var groove := PropCatalog.painted(Color(0.68, 0.17, 0.15))
	var trim := PropCatalog.painted(Color(1.0, 0.82, 0.25))
	var inside := PropCatalog.painted(Color(0.42, 0.2, 0.16))
	var metal := Mats.toy(Color(0.82, 0.8, 0.76), 0.3, "metal")
	var t := 1.4
	# walls + floor (hollow)
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(34, 18, t), Vector3(0, 9, s * (9.0 - t * 0.5)), red, 0.6)
		PropCatalog.solid(b, Vector3(t, 18, 18 - t * 2.0), Vector3(s * (17.0 - t * 0.5), 9, 0), red, 0.6)
	PropCatalog.solid(b, Vector3(34, 1.6, 18), Vector3(0, 0.8, 0), red, 0.4)
	MeshGen.rbox(Vector3(34 - t * 2.0 - 0.1, 16.0, 18 - t * 2.0 - 0.1), 0.2, inside, Vector3(0, 9.6, 0), b).scale = Vector3(1, 1, 1)
	for y in [4.5, 9.0, 13.5]:
		for s in [-1.0, 1.0]:
			MeshGen.rbox(Vector3(32.6, 0.32, 0.3), 0.12, groove, Vector3(0, y, s * 9.02), b)
			MeshGen.rbox(Vector3(0.3, 0.32, 16.6), 0.12, groove, Vector3(s * 17.02, y, 0), b)
	# toys heaped inside: blocks, a ball, a xylophone
	var cols := [Color(0.25, 0.55, 0.95), Color(0.3, 0.78, 0.4), Color(1.0, 0.82, 0.2), Color(0.62, 0.42, 0.92), Color(0.95, 0.45, 0.3)]
	for k in 9:
		var blk := MeshGen.rbox(Vector3(4.2, 4.2, 4.2), 0.5, Mats.toy(cols[k % 5], 0.35, "gloss"), Vector3(-12.0 + (k % 5) * 6.0, 3.8 + (k / 5) * 4.0, -3.0 + (k % 3) * 3.0), b)
		blk.rotation = Vector3(0.2 * k, 0.5 * k, 0.1 * k)
	MeshGen.sphere(4.0, Mats.toy(Color(0.95, 0.3, 0.3), 0.4, "gloss"), Vector3(10.0, 6.0, 2.0), b, 16)
	for k in 6:
		MeshGen.rbox(Vector3(1.4, 0.6, 7.0 - k * 0.6), 0.2, Mats.toy(cols[k % 5], 0.3, "gloss"), Vector3(-6.0 + k * 1.8, 12.6, -1.0), b)
	# brackets (static), side handles, front letters, as before
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			for y in [2.4, 15.6]:
				MeshGen.rbox(Vector3(1.6, 4.4, 1.6), 0.35, metal, Vector3(sx * 16.75, y, sz * 8.75), b)
	for sx in [-1.0, 1.0]:
		var loop := PackedVector3Array()
		for i in 13:
			var a := PI * float(i) / 12.0
			loop.append(Vector3(sx * (17.2 + sin(a) * 1.6), 13.0 - sin(a) * 0.8, -3.0 + 6.0 * float(i) / 12.0))
		MeshGen.inst(MeshGen.tube(loop, 0.45, 6, "chest_handle_%d" % int(sx)), Mats.toy(Color(0.95, 0.85, 0.6), 0.7, "matte"), Vector3.ZERO, b)
	var letter_cols := [Color(0.25, 0.55, 0.95), Color(0.3, 0.78, 0.4), Color(1.0, 0.82, 0.2), Color(0.62, 0.42, 0.92)]
	var word := "TOYS"
	for i in word.length():
		var lm := PropCatalog.mesh(b, MeshGen.text_mesh(word[i], 4.6, 0.6), PropCatalog.gloss(letter_cols[i]), Vector3(-7.2 + i * 4.8, 12.0, 9.35))
		lm.rotation.z = 0.12 if i % 2 == 0 else -0.1
	PropCatalog.mesh(b, MeshGen.extrude(MeshGen.heart_poly(4.2), 0.7, 0.25, "chest_heart"), PropCatalog.gloss(Color(1.0, 0.5, 0.68)), Vector3(0, 5.2, 9.3))
	# the lid: hinged at the back top edge, swings up and back
	var pivot := Vector3(0, 18.0, -9.4)
	var h: Node3D = load(OBJ + "hinge.gd").make(b, "toy_chest", "Toy chest", pivot, Vector3.RIGHT, -1.95, {"open": "Lift the lid", "close": "Close the lid"})
	h.snd_open = "chest_open"
	h.snd_close = "chest_close"
	h.open_time = 0.8
	h.requires = ["teddy", "tank", "robot", "dino"]
	h.requires_text = "Needs a heavy toy"
	h.container = true
	var p: Node3D = h.leaf
	var o := -pivot
	PropCatalog.mesh(p, MeshGen.rounded_box(Vector3(35.5, 2.6, 19.5), 1.0), trim, o + Vector3(0, 19.3, 0))
	MeshGen.rbox(Vector3(30.5, 0.5, 14.5), 0.25, red, o + Vector3(0, 20.6, 0), p)
	var sun := o + Vector3(0, 21.0, 0)
	MeshGen.rcyl(3.2, 0.5, 0.2, PropCatalog.gloss(Color(1.0, 0.82, 0.2)), sun, p, 24)
	for ex in [-1.1, 1.1]:
		MeshGen.sphere(0.4, PropCatalog.gloss(Color(0.15, 0.1, 0.12), 0.2), sun + Vector3(ex, 0.3, -0.7), p, 8)
	for sx in [-10.0, 10.0]:
		var st := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 2.6, 1.15), 0.5, 0.18, "chest_lid_star"), PropCatalog.gloss(Color(0.3, 0.6, 1.0) if sx < 0.0 else Color(0.35, 0.8, 0.4)), o + Vector3(sx, 21.05, 0), p)
		st.rotation = Vector3(-PI * 0.5, sx * 0.03, 0)
	MeshGen.rbox(Vector3(8, 1.2, 1.2), 0.5, trim, o + Vector3(0, 18.4, 10.1), p)
	h.grab = o + Vector3(0, 18.6, 10.4)
	h.target_radius = 3.0
	h.reach = 8.0
	h.item_anchor = Node3D.new()
	h.item_anchor.position = Vector3(-4.0, 14.0, 0)
	b.add_child(h.item_anchor)
	h.finish([[Vector3(35.5, 2.6, 19.5), o + Vector3(0, 19.3, 0)]])
	for x in [-10.0, 10.0]:
		var hinge := MeshGen.rcyl(0.7, 4.0, 0.25, metal, Vector3(x, 18.0, -9.4), b, 10)
		hinge.rotation.z = PI * 0.5
	return true


## Room-level objects (MapBuilder._bedroom_decor): the light switch by the door, the night-light socket, an alarm clock.
static func room(shell: Node3D, size: Vector3, door_x: float) -> void:
	var hd := size.z * 0.5
	var b := Node3D.new()
	b.name = "BedroomObjects"
	shell.add_child(b)
	switch_cord(b, "light_switch", Vector3(door_x - 16.0, 0, hd), PI)
	var nl: Node3D = load(OBJ + "press.gd").make(b, "night_light", "Night light", Vector3(-60, 9, hd - 1.2), "use", "Look at the night light")
	nl.target_radius = 2.2
	nl.snd = "switch_click"
	nl.finish()
	alarm_clock(b, "clock", Vector3(14, 0, hd - 5.0), PI)


## A wall light switch with a long pull cord a soldier can reach (bedroom / bathroom / kitchen light_switch).
## `wall` = the point on the wall at floor level, `rot` = facing into the room.
static func switch_cord(b: Node3D, lid: String, wall: Vector3, rot: float) -> Node3D:
	var root := Node3D.new()
	root.position = wall
	root.rotation.y = rot
	b.add_child(root)
	var plate := Mats.toy(Color(0.96, 0.94, 0.9), 0.4, "satin")
	MeshGen.rbox(Vector3(4.0, 6.0, 0.6), 0.3, plate, Vector3(0, 40.0, 0.3), root)
	MeshGen.rbox(Vector3(1.4, 2.4, 0.6), 0.3, Mats.toy(Color(0.9, 0.88, 0.84), 0.3, "gloss"), Vector3(0, 40.0, 0.8), root)
	MeshGen.cylinder(0.12, 35.0, Mats.toy(Color(0.95, 0.92, 0.85), 0.7, "matte"), Vector3(0, 21.5, 1.3), root, -1.0, 5).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var t: Node3D = load(OBJ + "toggle.gd").make(root, lid, "Light switch", Vector3.ZERO, "Pull the cord (light on)", "Pull the cord (light off)")
	t.room_light = true
	t.focus = Vector3(0, 3.8, 1.3)
	t.target_radius = 1.6
	t.knob = Node3D.new()
	t.knob.position = Vector3(0, 3.8, 1.3)
	t.add_child(t.knob)
	MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, -1.0), Vector2(0.6, -0.8), Vector2(0.75, 0.2), Vector2(0.3, 0.9), Vector2(0, 1.0)]), 12, "cord_pull"), Mats.toy(Color(0.95, 0.7, 0.2), 0.3, "gloss"), Vector3.ZERO, t.knob)
	t.knob_dip = Vector3(0, -0.8, 0)
	t.finish()
	return t


## A twin-bell wind-up alarm clock: use = wind it (the key turns, it ticks and does a little hop).
static func alarm_clock(b: Node3D, lid: String, at: Vector3, rot: float) -> void:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = rot
	root.set_meta("no_merge", true) # it hops: keep it out of the shell merge / static batching
	b.add_child(root)
	var red := Mats.toy(Color(0.88, 0.25, 0.22), 0.3, "gloss")
	var brass := Mats.toy(Color(0.86, 0.66, 0.28), 0.25, "metal")
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	root.add_child(body)
	var case := MeshGen.rcyl(4.2, 3.0, 0.8, red, Vector3(0, 5.2, 0), root, 28)
	case.rotation.x = PI * 0.5
	MeshGen.inst(MeshGen.atlas_disc(3.5, ArtRegions.R["clock"]), Mats.art(0.4, true), Vector3(0, 5.2, 1.55), root)
	for s in [-1.0, 1.0]:
		MeshGen.sphere(1.6, brass, Vector3(s * 2.6, 9.0, -0.2), root, 16).scale = Vector3(1, 0.7, 1)
		var leg := MeshGen.rcyl(0.35, 2.2, 0.1, brass, Vector3(s * 2.4, 1.0, 0), root, 8)
		leg.rotation.z = s * 0.35
	PropCatalog.box_col(body, Vector3(8.0, 8.6, 3.2), Vector3(0, 5.0, 0))
	var p: Node3D = load(OBJ + "press.gd").make(root, lid, "Alarm clock", Vector3.ZERO, "use", "Wind the clock")
	p.snd = "clock_wind"
	p.focus = Vector3(0, 5.2, -1.8)
	p.target_radius = 2.6
	p.cooldown = 1.6
	p.cap = Node3D.new()
	p.cap.position = Vector3(0, 5.2, -1.8)
	p.add_child(p.cap)
	MeshGen.rcyl(0.25, 1.0, 0.05, brass, Vector3(0, 0, -0.4), p.cap, 8).rotation.x = PI * 0.5
	MeshGen.rbox(Vector3(2.0, 1.2, 0.2), 0.1, brass, Vector3(0, 0, -0.95), p.cap)
	p.dip = Vector3.ZERO
	p.turn = Vector3(0, 0, PI * 0.9)
	# the funny part: once wound it ticks and hops about on its legs
	p.effect = func(n: Node3D) -> void:
		var tw := n.create_tween()
		for k in 5:
			tw.tween_property(root, "position:y", at.y + 0.6, 0.08).set_delay(0.25 if k == 0 else 0.05)
			tw.tween_property(root, "position:y", at.y, 0.1)
		InteractFx.sound("toaster_tick", n.focus_global(), -6.0)
	p.finish()
