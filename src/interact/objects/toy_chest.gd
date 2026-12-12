extends RefCounted
## The working toy chest (bedroom.toy_chest, living_room.toy_chest), built by the PropCatalog hook.

const OBJ := "res://src/interact/objects/"
const FILL_TOP := 17.0   ## top of the toy heap inside (the rim is at 18): an easy hop out for every walking toy (they jump ~1.7)


## The toy chest, working (replaces PropCatalog._toy_chest's still build): a hollow box with toys inside and
## a heavy lid on back hinges (only a heavy toy can lift it: teddy, tank, robot, dino). Container.
static func make(b: Node3D) -> bool:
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
	# the chest is full of toys: what shows from above when the lid is up is a solid fill 1.0 under the rim, and a
	# toy stands on exactly that (it was drawn up to 17.6 over a collider at 8: a toy that hopped in sank
	# out of sight and could not jump the 10 back out).
	var fill := Vector3(34 - t * 2.0 - 0.1, FILL_TOP - 1.6, 18 - t * 2.0 - 0.1)
	InteractFx.box(fill, 0.2, inside, Vector3(0, 1.6 + fill.y * 0.5, 0), b)
	PropCatalog.box_col(b, fill, Vector3(0, 1.6 + fill.y * 0.5, 0))
	for y in [4.5, 9.0, 13.5]:
		for s in [-1.0, 1.0]:
			InteractFx.box(Vector3(32.6, 0.32, 0.3), 0.12, groove, Vector3(0, y, s * 9.02), b)
			InteractFx.box(Vector3(0.3, 0.32, 16.6), 0.12, groove, Vector3(s * 17.02, y, 0), b)
	# toys sunk in the top of the heap: blocks and a ball, each solid (a toy climbs on them, not through them);
	# nothing higher than 17.6, under the shut lid (its underside is at 18)
	var cols := [Color(0.25, 0.55, 0.95), Color(1.0, 0.82, 0.2), Color(0.3, 0.78, 0.4)]
	for k in 4:
		var c := Vector3(-11.0 + k * 6.5, FILL_TOP - 1.0, -3.5 + (k % 3) * 3.0)
		var blk := InteractFx.box(Vector3(3.2, 3.2, 3.2), 0.4, Mats.toy(cols[k % 3], 0.35, "gloss"), c, b)
		blk.rotation = Vector3(0, 0.5 * k + 0.3, 0)
		PropCatalog.box_col(b, Vector3(3.2, 3.2, 3.2), c, blk.rotation)
	var ball := Vector3(11.5, FILL_TOP - 1.6, 2.5)
	MeshGen.sphere(2.4, Mats.toy(Color(0.95, 0.3, 0.3), 0.4, "gloss"), ball, b, 16)
	var bs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 2.4
	bs.shape = sph
	bs.position = ball
	b.add_child(bs)
	# brackets (static), side handles, front letters, as before
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			for y in [2.4, 15.6]:
				InteractFx.box(Vector3(1.6, 4.4, 1.6), 0.35, metal, Vector3(sx * 16.75, y, sz * 8.75), b)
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
	InteractFx.box(Vector3(30.5, 0.5, 14.5), 0.25, red, o + Vector3(0, 20.6, 0), p)
	var sun := o + Vector3(0, 21.0, 0)
	MeshGen.rcyl(3.2, 0.5, 0.2, PropCatalog.gloss(Color(1.0, 0.82, 0.2)), sun, p, 24)
	for ex in [-1.1, 1.1]:
		MeshGen.sphere(0.4, PropCatalog.gloss(Color(0.15, 0.1, 0.12), 0.2), sun + Vector3(ex, 0.3, -0.7), p, 8)
	for sx in [-10.0, 10.0]:
		var st := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 2.6, 1.15), 0.5, 0.18, "chest_lid_star"), PropCatalog.gloss(Color(0.3, 0.6, 1.0) if sx < 0.0 else Color(0.35, 0.8, 0.4)), o + Vector3(sx, 21.05, 0), p)
		st.rotation = Vector3(-PI * 0.5, sx * 0.03, 0)
	InteractFx.box(Vector3(8, 1.2, 1.2), 0.5, trim, o + Vector3(0, 18.4, 10.1), p)
	h.grab = o + Vector3(0, 18.6, 10.4)
	h.target_radius = 3.0
	# the lid's front edge is 18.6 up (the chest is 10 troopers tall): a heavy toy heaves it from the floor in
	# front, so count the reach from there (the living-room chest has no ramp up to its lid)
	h.reach = 19.0
	h.item_anchor = Node3D.new()
	h.item_anchor.position = Vector3(-4.0, FILL_TOP + 0.4, 0)   # (on the heap, where it can be seen and taken)
	h.clear_box = AABB(Vector3(-17.0, FILL_TOP - 1.0, -9.0), Vector3(34.0, 12.0, 18.0))   # a toy standing in it: the lid stays up
	b.add_child(h.item_anchor)
	h.finish([[Vector3(35.5, 2.6, 19.5), o + Vector3(0, 19.3, 0)]])
	for x in [-10.0, 10.0]:
		var hinge := MeshGen.rcyl(0.7, 4.0, 0.25, metal, Vector3(x, 18.0, -9.4), b, 10)
		hinge.rotation.z = PI * 0.5
	return true
