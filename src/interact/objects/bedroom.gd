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




## Room-level objects (MapBuilder._bedroom_decor): the light switch by the door, the night-light socket, an alarm clock.
static func room(shell: Node3D, size: Vector3, door_x: float) -> void:
	var hd := size.z * 0.5
	var b := Node3D.new()
	b.name = "BedroomObjects"
	shell.add_child(b)
	load(OBJ + "light_switch.gd").make(b, "light_switch", Vector3(door_x - 16.0, 0, hd), PI)
	var nl: Node3D = load(OBJ + "press.gd").make(b, "night_light", "Night light", Vector3(-60, 9, hd - 1.2), "use", "Look at the night light")
	nl.target_radius = 2.2
	nl.reach = 11.0 # the socket sits 9 up the wall: "look at it" must work from the floor (a toy can't climb there)
	nl.snd = "switch_click"
	nl.finish()
	alarm_clock(b, "clock", Vector3(14, 0, hd - 5.0), PI)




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
	InteractFx.box(Vector3(2.0, 1.2, 0.2), 0.1, brass, Vector3(0, 0, -0.95), p.cap)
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


## Kept for callers outside the lane (the house lane's hallway.light_switch): the switch lives in light_switch.gd.
static func switch_cord(b: Node3D, lid: String, wall: Vector3, rot: float) -> Node3D:
	return load(OBJ + "light_switch.gd").make(b, lid, wall, rot)
