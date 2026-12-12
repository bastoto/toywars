class_name PropCatalog
extends RefCounted
## Builds furniture and obstacles. Units: 1 unit ~ 2.8 cm in the real world (a 1.8-unit trooper is ~5 cm).
## Every prop is a StaticBody3D on the WORLD layer with its own meshes and box colliders.
## Local orientation convention: a prop's "front" faces +Z, its back -Z.

const TEX := "res://assets/textures/"

## Catalogue shown in the room editor: type -> [label, default params]
const CATALOG := {
	"bed": ["Bed", {}],
	"desk": ["Desk", {}],
	"chair": ["Chair", {}],
	"bookshelf": ["Bookshelf", {}],
	"toy_chest": ["Toy Chest", {}],
	"rug": ["Rug", {"size": [64, 44]}],
	"block": ["Toy Block", {"size": 6.0}],
	"book": ["Book", {}],
	"book_stack": ["Book Stack", {"count": 4}],
	"ramp": ["Ruler Ramp", {"length": 30.0, "height": 12.0}],
	"track": ["Race Track Ramp", {"length": 50.0, "height": 18.0}],
	"ball": ["Ball", {"radius": 6.0}],
	"pencil": ["Pencil", {}],
	"lamp": ["Desk Lamp", {}],
	"cup": ["Pencil Cup", {}],
	"castle": ["Block Castle", {}],
	"crayon": ["Crayon", {}],
	"crayon_box": ["Crayon Box", {}],
	"piggy": ["Piggy Bank", {}],
	"trophy": ["Trophy", {}],
	"plant": ["Potted Cactus", {}],
}

const ART := "res://assets/textures/art/"
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

const BLOCK_COLORS := [
	Color(0.92, 0.25, 0.22), Color(0.2, 0.55, 0.95), Color(1.0, 0.8, 0.15),
	Color(0.3, 0.75, 0.35), Color(0.95, 0.5, 0.75), Color(0.6, 0.4, 0.9), Color(1.0, 0.55, 0.15),
]


## Varnished oak (Mats.surface "oak": grain, open pores, varnish coat, worn edges, dust), mapped in
## object space so the grain sticks to things that move.
static func wood(tint := Color(1, 1, 1), world := false) -> Material:
	return Mats.surface("oak", tint, {"world": true} if world else {})


## Painted wood: brush strokes, chipped edges showing the wood (colour-batched "paint" finish).
static func painted(c: Color) -> Material:
	return Mats.toy(c, 0.5, "paint")


static func gloss(c: Color, rough := 0.32) -> Material:
	return Mats.toy(c, rough, "gloss")


static func mesh(b: Node3D, m: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshGen.inst(m, mat, pos, b)
	mi.rotation = rot
	mi.scale = scl
	return mi


static func box_col(b: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	cs.rotation = rot
	b.add_child(cs)


## Rectangle (x in [-w/2, w/2], y in [0, h]) with rounded top corners rt and bottom corners rb.
static func rrect_poly(w: float, h: float, rt: float, rb := 0.0, steps := 6) -> PackedVector2Array:
	var p := PackedVector2Array()
	var corners := [[Vector2(w * 0.5 - rb, rb), -PI * 0.5, rb], [Vector2(w * 0.5 - rt, h - rt), 0.0, rt],
		[Vector2(-w * 0.5 + rt, h - rt), PI * 0.5, rt], [Vector2(-w * 0.5 + rb, rb), PI, rb]]
	for c in corners:
		var r: float = c[2]
		if r <= 0.001:
			p.append(c[0] + Vector2(signf(c[0].x) * 0.0, 0))
			continue
		for i in steps + 1:
			var a: float = c[1] + PI * 0.5 * float(i) / steps
			p.append(c[0] + Vector2(cos(a), sin(a)) * r)
	return p


## A coil spring between a and c, offset sideways (desk lamp).
static func spring(b: Node3D, a: Vector3, c: Vector3, side: Vector3, coils: int, radius: float, mat: Material) -> void:
	var axis := c - a
	var t := axis.normalized()
	var u := side.normalized()
	var v := t.cross(u).normalized()
	var pts := PackedVector3Array()
	var n := coils * 10
	for i in n + 1:
		var f := float(i) / n
		var ang := f * coils * TAU
		pts.append(a + axis * f + (u * cos(ang) + v * sin(ang)) * radius)
	MeshGen.inst(MeshGen.tube(pts, radius * 0.18, 5), mat, Vector3.ZERO, b)


## Editor label and default params of any prop type (PropCatalog or the house rooms' HouseProps).
static func label_of(type: String) -> String:
	return str(CATALOG.get(type, HouseProps.CATALOG.get(type, [type]))[0])


static func defaults_of(type: String) -> Dictionary:
	return (CATALOG.get(type, HouseProps.CATALOG.get(type, ["", {}]))[1] as Dictionary).duplicate(true)


## Props that stay fixed (furniture you can climb on, level geometry). Everything else is physical.
const STATIC_TYPES := ["bed", "desk", "bookshelf", "rug", "ramp", "track"]


## Builds a prop. Static furniture -> StaticBody3D; movable things -> PhysicsProp (RigidBody3D);
## piles (book stack, castle) -> Node3D holding several PhysicsProps.
## editor = true freezes every physics body (room editor).
static func build(type: String, params := {}, rng: RandomNumberGenerator = null, editor := false) -> Node3D:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = hash(type + str(params))
	_editor = editor
	if HouseProps.handles(type): # kitchen, bathroom and living-room props (src/map/rooms/)
		return HouseProps.build(type, params, rng)
	var body: Node3D
	if type in STATIC_TYPES:
		var sb := StaticBody3D.new()
		sb.collision_layer = Layers.WORLD
		sb.collision_mask = 0
		body = sb
	elif type in ["book_stack", "castle"]:
		body = Node3D.new()
	else:
		body = _prop_body(type, params, rng)
	body.name = type.capitalize().replace(" ", "")
	body.set_meta("prop_type", type)
	match type:
		"bed": _bed(body)
		"desk": _desk(body)
		"chair": _chair(body)
		"bookshelf": _bookshelf(body, rng)
		"toy_chest": _toy_chest(body)
		"rug": _rug(body, params)
		"block": _block(body, params, rng)
		"book": _book(body, rng)
		"book_stack": _book_stack(body, params, rng)
		"ramp": _ramp(body, params, false)
		"track": _ramp(body, params, true)
		"ball": _ball(body, params)
		"pencil": _pencil(body, rng)
		"lamp": _lamp(body)
		"cup": _cup(body, rng)
		"castle": _castle(body, rng)
		"crayon": _crayon(body, rng)
		"crayon_box": _crayon_box(body)
		"piggy": _piggy(body)
		"trophy": _trophy(body)
		"plant": _plant(body)
		_:
			push_warning("Unknown prop type: " + type)
	return body


static var _editor := false


## Material, toughness and debris colour per movable prop type.
static func _prop_body(type: String, params: Dictionary, rng: RandomNumberGenerator) -> PhysicsProp:
	match type:
		"chair": return make_prop("plastic", 260.0, Color(0.35, 0.7, 0.95))
		"toy_chest": return make_prop("wood_hollow", 700.0, Color(0.9, 0.28, 0.25), {"mass": 14.0})   # a real chest: a 4 kg tank cannot shove it
		"block":
			var sz: float = params.get("size", 6.0)
			return make_prop("wood", 320.0 * pow(sz / 6.0, 2.0), Color(0.8, 0.6, 0.4))
		"book": return make_book(60.0, Color(0.9, 0.3, 0.3))
		"ball": return make_prop("rubber", 55.0, Color(0.95, 0.3, 0.3))
		"pencil": return make_prop("wood", 45.0, Color(1.0, 0.8, 0.2), {"mass": 0.3})
		"lamp": return make_prop("plastic", 120.0, Color(0.25, 0.6, 0.95), {"mass": 1.6})   # weighted base
		"cup": return make_prop("plastic", 60.0, Color(0.95, 0.45, 0.6))
		"crayon": return make_prop("plastic", 20.0, Color(0.9, 0.3, 0.3), {"phys": "dense"})   # solid wax
		"crayon_box": return make_prop("paper", 40.0, Color(0.3, 0.7, 0.35), {"phys": "wood_hollow"})   # a card box, not a book
		"piggy": return make_prop("plastic", 70.0, Color(1.0, 0.62, 0.72))
		"trophy": return make_prop("metal", 220.0, Color(1.0, 0.8, 0.3), {"mass": 2.5})   # a hollow cup on a wooden base
		"plant": return make_prop("plastic", 50.0, Color(0.85, 0.45, 0.3))
	return make_prop("wood", 100.0, Color(0.8, 0.6, 0.4))


## A book: a PhysicsProp that swaps to a hinged, flapping rig when knocked loose (see BookProp).
static func make_book(hp: float, color: Color) -> BookProp:
	var p := BookProp.new()
	p.setup("paper", hp, color)
	p.editor_mode = _editor
	return p


## Atlas rectangles for a book's faces in its canonical frame (+X fore-edge, +Y top, +Z front cover),
## in MeshGen.uv_box order [+X, -X, +Y, -Y, +Z, -Z]. design = one of ArtRegions.BOOK_COUNT covers.
static func book_faces(design: int) -> Array:
	var cover: Rect2 = ArtRegions.B["cover_%d" % design]
	var spine: Rect2 = ArtRegions.B["spine_%d" % design]
	return [ArtRegions.B["pages_v"], spine, ArtRegions.B["pages"], ArtRegions.B["pages"], cover, book_plain(design)]


## A few texels of plain cover colour (inside the border, before the printed frame line).
static func book_plain(design: int) -> Rect2:
	var cover: Rect2 = ArtRegions.B["cover_%d" % design]
	return Rect2(cover.position + cover.size * 0.02, cover.size * 0.02)


## The closed book as ONE mesh (cover art, spine title, page edges), placed through the book's
## canonical frame (origin at the spine centre).
static func book_mesh(b: Node3D, w: float, h: float, t: float, design: int, frame: Transform3D) -> MeshInstance3D:
	var mi := MeshGen.inst(MeshGen.uv_box(Vector3(w, h, t), minf(0.25, t * 0.2), book_faces(design)), Mats.books(), Vector3.ZERO, b)
	mi.transform = frame * Transform3D(Basis.IDENTITY, Vector3(w * 0.5, 0, 0))
	return mi


## opts: {"mass": kg, "phys": physical material} when volume x the kind's density is not the truth
## (PhysicsProp.setup, docs/PHYSICS.md "How to add a prop").
static func make_prop(kind: String, hp: float, color: Color, opts := {}) -> PhysicsProp:
	var p := PhysicsProp.new()
	p.setup(kind, hp, color, opts)
	p.editor_mode = _editor
	return p

## Mesh + matching box collider.
static func solid(body: Node3D, size: Vector3, pos: Vector3, mat: Material, r := 0.6, rot := Vector3.ZERO, collide := true) -> MeshInstance3D:
	var mi := MeshGen.rbox(size, r, mat, pos, body)
	mi.rotation = rot
	if collide:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		cs.position = pos
		cs.rotation = rot
		body.add_child(cs)
	return mi


static func cyl_collider(body: Node3D, radius: float, height: float, pos: Vector3, rot := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = pos
	cs.rotation = rot
	body.add_child(cs)


# --- furniture ------------------------------------------------------------------

static func _bed(b: Node3D) -> void:
	var white := painted(Color(0.97, 0.95, 0.91))
	var accent := painted(Color(0.55, 0.78, 0.98))
	var gold := gloss(Color(1.0, 0.8, 0.25))
	# frame + turned legs
	solid(b, Vector3(36, 6, 70), Vector3(0, 7, 0), white, 0.8)
	for x in [-16.0, 16.0]:
		for z in [-33.0, 33.0]:
			MeshGen.rcyl(1.7, 4.4, 0.6, white, Vector3(x, 2.2, z), b, 16)
			cyl_collider(b, 1.6, 4.0, Vector3(x, 2, z))
	for x in [-18.05, 18.05]:
		MeshGen.rbox(Vector3(0.5, 1.3, 63), 0.2, accent, Vector3(x, 7.4, 0), b)
	for z in [-35.05, 35.05]:
		MeshGen.rbox(Vector3(33, 1.3, 0.5), 0.2, accent, Vector3(0, 7.4, z), b)
	# mattress: quilted cover + piping along the top edge
	var mattress := Mats.fabric(Color(0.97, 0.97, 1.0), "", 1, 0.04, Vector2.ONE, "fabric_pattern_05", 0.2, 0.25, Mats.quilt(4.0))
	solid(b, Vector3(34, 7, 68), Vector3(0, 13.5, 0), mattress, 2.5)
	# the mattress top is a trampoline for a heavy toy (WalkerToy._trampoline): landings above y 15.5 inside
	# the frame bounce; the draped duvet (x > 17) and the head / foot boards (|z| > 34) do not
	b.set_meta("trampoline", {"y": 15.5, "x": 17.0, "z": 34.0})
	var pip := PackedVector3Array()
	for c in [Vector3(16.4, 16.2, 33.4), Vector3(16.4, 16.2, -33.4), Vector3(-16.4, 16.2, -33.4), Vector3(-16.4, 16.2, 33.4), Vector3(16.4, 16.2, 33.4)]:
		pip.append(c)
	MeshGen.inst(MeshGen.tube(pip, 0.32, 6, "bed_piping"), accent, Vector3.ZERO, b)
	# duvet (printed rockets & stars), folded sheet at the head end, drape down the +X side
	var duvet := Mats.fabric(Color(1, 1, 1), ART + "duvet.png", 1, 1.0 / 42.0, Vector2.ONE, "fabric_pattern_05", 0.16, 0.45, Mats.quilt(7.0))
	var sheet := Mats.fabric(Color(0.98, 0.98, 1.0), "", 1, 0.04, Vector2.ONE, "fabric_pattern_05", 0.2, 0.3)
	solid(b, Vector3(35.6, 2.0, 50), Vector3(0, 17.5, 9), duvet, 0.9)
	solid(b, Vector3(35.9, 2.4, 5.5), Vector3(0, 17.8, -15.6), sheet, 1.1, Vector3.ZERO, false)
	# blanket drape that reaches the floor on the +X side: a walkable ramp onto the bed
	var top := Vector3(17.5, 17.6, 0)
	var foot := Vector3(40, 0.3, 0)
	var mid := (top + foot) * 0.5
	var len := top.distance_to(foot)
	var ang := atan2(top.y - foot.y, foot.x - top.x)
	# (38 wide, not 44: its foot end reached into the toy chest, which was pushed out of it at every start)
	solid(b, Vector3(len, 1.4, 38), mid + Vector3(0, 0, 6), duvet, 0.6, Vector3(0, 0, -ang))
	# puffy pillow with a striped case
	var pillow := Mats.fabric(Color(1, 1, 1), ART + "pillow.png", 1, 1.0 / 16.0, Vector2.ONE, "fabric_pattern_05", 0.2, 0.4)
	mesh(b, MeshGen.blob(Vector3(26, 7.0, 13.5), 4.0, 0.55, 28), pillow, Vector3(0, 19.6, -26))
	box_col(b, Vector3(26, 5, 13), Vector3(0, 19.5, -26))
	# headboard + footboard: arched panels, inset colour panel, bedposts with ball finials
	for end in [[-36.5, 36.0, 1.0], [36.5, 22.0, 1.0]]:
		var z: float = end[0]
		var h: float = end[1]
		var facing: float = end[2]
		mesh(b, MeshGen.extrude(rrect_poly(36, h, 8.0), 3.0, 0.7, "bedboard_%d" % int(h)), white, Vector3(0, 0, z))
		box_col(b, Vector3(40.2, h + 2.0, 3), Vector3(0, (h + 2.0) * 0.5, z))   # as wide and tall as its posts
		mesh(b, MeshGen.extrude(rrect_poly(27, h - 10.0, 5.5, 2.0), 0.7, 0.3, "bedinset_%d" % int(h)), accent, Vector3(0, 5.0, z + facing * 1.6))
		for x in [-18.6, 18.6]:
			MeshGen.rcyl(1.5, h + 2.0, 0.5, white, Vector3(x, (h + 2.0) * 0.5, z), b, 16)
			MeshGen.sphere(2.1, gold, Vector3(x, h + 3.4, z), b, 16)
		if h > 30.0:
			mesh(b, MeshGen.extrude(MeshGen.star_poly(5, 5.2, 2.3), 1.2, 0.35, "bed_star"), gold, Vector3(0, 21.5, z + 2.2))
			for sx in [-8.0, 8.0]:
				mesh(b, MeshGen.extrude(MeshGen.star_poly(5, 2.2, 1.0), 0.8, 0.25, "bed_star_s"), gloss(Color(1.0, 0.95, 0.75)), Vector3(sx, 25.5, z + 2.0))
		else:
			mesh(b, MeshGen.extrude(MeshGen.heart_poly(6.0), 1.0, 0.3, "bed_heart"), gloss(Color(1.0, 0.45, 0.6)), Vector3(0, 11.5, z + 2.3))


## Interact lane hook: household objects (src/interact/objects/bedroom.gd), only in a match with objects on;
## loaded on first use. Returns what the hook returns (true = it built the working version).
static func _ix(fn: String, args: Array) -> bool:
	if not Interact.build_objects():
		return false
	var r: Variant = load("res://src/interact/objects/%s.gd" % ("toy_chest" if fn == "toy_chest" else "bedroom")).callv(fn if fn != "toy_chest" else "make", args)
	return r == true


static func _desk(b: Node3D) -> void:
	var w := wood()
	var white := painted(Color(0.97, 0.95, 0.91))
	var mint := painted(Color(0.6, 0.86, 0.76))
	var knob := gloss(Color(1.0, 0.55, 0.2))
	solid(b, Vector3(50, 2.4, 24), Vector3(0, 27, 0), w, 0.8)
	MeshGen.rbox(Vector3(49.0, 1.0, 23.0), 0.3, white, Vector3(0, 25.5, 0), b)
	for x in [-23.0, 23.0]:
		for z in [-10.5, 10.5]:
			MeshGen.rcyl(1.25, 25.6, 0.45, white, Vector3(x, 13.0, z), b, 16)
			MeshGen.rcyl(1.45, 0.9, 0.35, Mats.toy(Color(0.25, 0.25, 0.28), 0.6, "rubber"), Vector3(x, 0.45, z), b, 16)
			box_col(b, Vector3(2.4, 26, 2.4), Vector3(x, 13, z))
	# drawer unit with two drawers
	solid(b, Vector3(16, 10, 22), Vector3(15, 20.6, 0), mint, 0.8)
	if not _ix("desk", [b]): # interact lane: working drawers + walkie-talkie
		for y in [23.0, 18.2]:
			MeshGen.rbox(Vector3(14.2, 4.0, 0.8), 0.35, white, Vector3(15, y, 11.1), b)
			MeshGen.sphere(0.95, knob, Vector3(15, y, 11.9), b, 12)
	solid(b, Vector3(46, 2, 1.5), Vector3(0, 8, -10.5), white, 0.4)
	# a drawing and blank sheets lying on the desk
	var paper := painted(Color(0.98, 0.97, 0.93))
	MeshGen.rbox(Vector3(15.0, 0.08, 11.0), 0.03, paper, Vector3(-11, 28.24, 1.5), b).rotation.y = -0.35
	mesh(b, MeshGen.atlas_quad(Vector2(14, 10.5), ArtRegions.R["drawing_rainbow"]), Mats.art(0.85), Vector3(-10, 28.31, 2.5), Vector3(-PI * 0.5, 0.22, 0))


static func _chair(b: Node3D) -> void:
	var w := painted(Color(0.35, 0.7, 0.95))
	var leg := painted(Color(0.97, 0.95, 0.91))
	solid(b, Vector3(16, 1.6, 16), Vector3(0, 15.2, 0), w, 0.7)
	for x in [-6.8, 6.8]:
		for z in [-6.8, 6.8]:
			MeshGen.rcyl(0.85, 14.4, 0.3, leg, Vector3(x, 7.2, z), b, 12)
			box_col(b, Vector3(1.6, 14.4, 1.6), Vector3(x, 7.2, z))
	# backrest: posts, rounded top rail, a slat and a heart
	for x in [-6.8, 6.8]:
		MeshGen.rcyl(0.8, 16.5, 0.3, w, Vector3(x, 23.6, 7.2), b, 12)
	mesh(b, MeshGen.extrude(rrect_poly(16, 6, 2.8, 1.0), 1.6, 0.5, "chair_rail"), w, Vector3(0, 26.6, 7.2))
	MeshGen.rbox(Vector3(13, 1.6, 1.2), 0.5, w, Vector3(0, 21, 7.2), b)
	box_col(b, Vector3(16, 16, 1.6), Vector3(0, 24, 7.2))
	for side in [-1.0, 1.0]:
		mesh(b, MeshGen.extrude(MeshGen.heart_poly(3.4), 0.5, 0.18, "chair_heart"), gloss(Color(1.0, 0.82, 0.25)), Vector3(0, 29.6, 7.2 + side * 0.95), Vector3(0, 0.0 if side > 0.0 else PI, 0))


static func _bookshelf(b: Node3D, rng: RandomNumberGenerator) -> void:
	var w := painted(Color(0.98, 0.97, 0.94))
	for x in [-20.0, 20.0]:
		solid(b, Vector3(1.6, 64, 12), Vector3(x, 32, 0), w, 0.5)
	solid(b, Vector3(40, 64, 1.0), Vector3(0, 32, -5.5), painted(Color(0.74, 0.87, 0.96)), 0.3)
	for y in [0.8, 16.0, 32.0, 48.0, 63.2]:
		solid(b, Vector3(40, 1.6, 12), Vector3(0, y, 0), w, 0.4)
	# crown moulding, plinth, scalloped top trim
	solid(b, Vector3(43.5, 2.2, 13.6), Vector3(0, 64.9, 0.3), w, 0.8)
	MeshGen.rbox(Vector3(41.5, 1.0, 12.8), 0.4, painted(Color(0.55, 0.78, 0.98)), Vector3(0, 63.6, 0.4), b)
	MeshGen.rbox(Vector3(41.6, 3.0, 1.0), 0.4, w, Vector3(0, 1.5, 5.8), b)
	var shelves := [1.6, 16.8, 32.8, 48.8]
	if Settings.quality == 0:
		shelves = [1.6, 16.8] # low profile: fewer physical books (upper shelves stay decorative)
		for y in [32.8, 48.8]:
			_static_books(b, y, rng)
	for shelf_y in shelves:
		var x := -18.6
		while x < 17.0:
			var bw := rng.randf_range(1.5, 2.6)
			var bh := rng.randf_range(8.5, 12.5)
			var bd := rng.randf_range(7.5, 9.5)
			var design := rng.randi() % ArtRegions.BOOK_COUNT
			var book := make_book(30.0, ArtRegions.BOOK_COLORS[design])
			book.position = Vector3(x + bw * 0.5, shelf_y + bh * 0.5 + 0.02, 0.5)
			# hinge frame: spine faces out of the shelf (+Z), pages toward the back, covers on +-X
			var fr := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(0, 0, bd * 0.5))
			book_mesh(book, bd, bh, bw, design, fr)
			box_col(book, Vector3(bw, bh, bd), Vector3.ZERO)
			book.setup_book(bd, bh, bw, fr, design)
			b.add_child(book)
			_ix("book", [b, book]) # interact lane: bedroom.book_<n>
			x += bw + 0.18


static func _static_books(b: Node3D, shelf_y: float, rng: RandomNumberGenerator) -> void:
	var x := -18.6
	var still: Array = []
	while x < 17.0:
		var bw := rng.randf_range(1.5, 2.6)
		var bh := rng.randf_range(8.5, 12.5)
		var bd := rng.randf_range(7.5, 9.5)
		var design := rng.randi() % ArtRegions.BOOK_COUNT
		book_mesh(b, bd, bh, bw, design, Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(x + bw * 0.5, shelf_y + bh * 0.5, 0.5 + bd * 0.5)))
		still.append([x, bw, bh, bd])
		x += bw + 0.18
	book_row_colliders(b, still, shelf_y, 0.5, true)


## Colliders for a row of books that are only drawn (the upper shelves on the Low profile, the bookcase
## without working objects): every solid thing blocks a toy, but a box per book would cost ~17 nodes a shelf.
## The row is cut into runs of 5 books; each run is one box as tall as its shortest book and as deep as its
## shallowest one (never bigger than what is drawn). books: [x, width, height, depth]; z: where their backs
## stand, or their middle when z_is_centre (the bedroom shelf centres its books).
static func book_row_colliders(b: Node3D, books: Array, shelf_y: float, z: float, z_is_centre := false) -> void:
	var i := 0
	while i < books.size():
		var j := mini(i + 5, books.size())
		var x0: float = books[i][0]
		var x1: float = float(books[j - 1][0]) + float(books[j - 1][1])
		var h := 1.0e9
		var d := 1.0e9
		for k in range(i, j):
			h = minf(h, float(books[k][2]))
			d = minf(d, float(books[k][3]))
		box_col(b, Vector3(x1 - x0, h, d), Vector3((x0 + x1) * 0.5, shelf_y + h * 0.5, z if z_is_centre else z + d * 0.5))
		i = j

static func _toy_chest(b: Node3D) -> void:
	if _ix("toy_chest", [b]): # interact lane: hollow chest with a heavy hinged lid
		return
	var red := painted(Color(0.88, 0.27, 0.24))
	var groove := painted(Color(0.68, 0.17, 0.15))
	var trim := painted(Color(1.0, 0.82, 0.25))
	var metal := Mats.toy(Color(0.82, 0.8, 0.76), 0.3, "metal")
	solid(b, Vector3(34, 18, 18), Vector3(0, 9, 0), red, 1.2)
	# plank grooves all round
	for y in [4.5, 9.0, 13.5]:
		for s in [-1.0, 1.0]:
			MeshGen.rbox(Vector3(32.6, 0.32, 0.3), 0.12, groove, Vector3(0, y, s * 9.02), b)
			MeshGen.rbox(Vector3(0.3, 0.32, 16.6), 0.12, groove, Vector3(s * 17.02, y, 0), b)
	# lid with an inset panel and a front lip
	solid(b, Vector3(35.5, 2.6, 19.5), Vector3(0, 19.3, 0), trim, 1.0)
	MeshGen.rbox(Vector3(30.5, 0.5, 14.5), 0.25, red, Vector3(0, 20.6, 0), b)
	# lid art: a smiling sun between two stars
	var sun := Vector3(0, 21.0, 0)
	MeshGen.rcyl(3.2, 0.5, 0.2, gloss(Color(1.0, 0.82, 0.2)), sun, b, 24)
	for k in 10:
		var ray := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(-0.6, 0), Vector2(0.6, 0), Vector2(0, 1.6)]), 0.4, 0.12, "chest_ray"), gloss(Color(1.0, 0.82, 0.2)), Vector3.ZERO, b)
		var ra := TAU * float(k) / 10.0
		ray.transform = Transform3D(Basis(Vector3.UP, -ra) * Basis(Vector3.RIGHT, -PI * 0.5), sun + Vector3(cos(ra), 0, sin(ra)) * 3.4)
	for ex in [-1.1, 1.1]:
		MeshGen.sphere(0.4, gloss(Color(0.15, 0.1, 0.12), 0.2), sun + Vector3(ex, 0.3, -0.7), b, 8)
	var smile := PackedVector3Array()
	for k in 9:
		var t := PI * (0.15 + 0.7 * float(k) / 8.0)
		smile.append(sun + Vector3(cos(t) * 1.6, 0.32, sin(t) * 1.4 - 0.1))
	MeshGen.inst(MeshGen.tube(smile, 0.18, 5, "chest_smile"), gloss(Color(0.15, 0.1, 0.12), 0.2), Vector3.ZERO, b)
	for sx in [-10.0, 10.0]:
		var st := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 2.6, 1.15), 0.5, 0.18, "chest_lid_star"), gloss(Color(0.3, 0.6, 1.0) if sx < 0.0 else Color(0.35, 0.8, 0.4)), Vector3(sx, 21.05, 0), b)
		st.rotation = Vector3(-PI * 0.5, sx * 0.03, 0)
	MeshGen.rbox(Vector3(8, 1.2, 1.2), 0.5, trim, Vector3(0, 18.4, 10.1), b)
	# metal corner brackets with rivets, back hinges
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			for y in [2.4, 15.6]:
				MeshGen.rbox(Vector3(1.6, 4.4, 1.6), 0.35, metal, Vector3(sx * 16.75, y, sz * 8.75), b)
				MeshGen.sphere(0.28, metal, Vector3(sx * 16.75, y + 1.0, sz * 9.6), b, 8)
				MeshGen.sphere(0.28, metal, Vector3(sx * 16.75, y - 1.0, sz * 9.6), b, 8)
	for x in [-10.0, 10.0]:
		var hinge := MeshGen.rcyl(0.7, 4.0, 0.25, metal, Vector3(x, 18.0, -9.4), b, 10)
		hinge.rotation.z = PI * 0.5
	# rope-style side handles
	for sx in [-1.0, 1.0]:
		var loop := PackedVector3Array()
		for i in 13:
			var a := PI * float(i) / 12.0
			loop.append(Vector3(sx * (17.2 + sin(a) * 1.6), 13.0 - sin(a) * 0.8, -3.0 + 6.0 * float(i) / 12.0))
		MeshGen.inst(MeshGen.tube(loop, 0.45, 6, "chest_handle_%d" % int(sx)), Mats.toy(Color(0.95, 0.85, 0.6), 0.7, "matte"), Vector3.ZERO, b)
	# front: chunky "TOYS" letters, stars and a heart
	var letter_cols := [Color(0.25, 0.55, 0.95), Color(0.3, 0.78, 0.4), Color(1.0, 0.82, 0.2), Color(0.62, 0.42, 0.92)]
	var word := "TOYS"
	for i in word.length():
		var lm := mesh(b, MeshGen.text_mesh(word[i], 4.6, 0.6), gloss(letter_cols[i]), Vector3(-7.2 + i * 4.8, 12.0, 9.35))
		lm.rotation.z = 0.12 if i % 2 == 0 else -0.1
	for sx in [-12.5, 12.5]:
		mesh(b, MeshGen.extrude(MeshGen.star_poly(5, 2.8, 1.25), 0.7, 0.25, "chest_star"), gloss(Color(1.0, 0.85, 0.25)), Vector3(sx, 5.6, 9.3))
	mesh(b, MeshGen.extrude(MeshGen.heart_poly(4.2), 0.7, 0.25, "chest_heart"), gloss(Color(1.0, 0.5, 0.68)), Vector3(0, 5.2, 9.3))


static func _rug(b: Node3D, params: Dictionary) -> void:
	var s: Array = params.get("size", [64, 44])
	var w := float(s[0])
	var d := float(s[1])
	var h := 0.3
	var m: Material
	if str(params.get("print", "playmat")) == "playmat":
		m = Mats.fabric(Color(1, 1, 1), ART + "playmat.png", 0, 0.04, Vector2(w, d), "knitted_fleece", 0.22, 0.3, Mats.PILE)
	else:
		m = Mats.fabric(Color(str(params.get("color", "#f2a3b3"))), "", 1, 0.04, Vector2.ONE, "knitted_fleece", 0.22, 0.4, Mats.PILE)
	MeshGen.rbox(Vector3(w, h, d), h * 0.5, m, Vector3(0, h * 0.5, 0), b)
	# soft bound edge
	var e := PackedVector3Array()
	var r := 2.4
	var hw := w * 0.5 - 0.35
	var hd := d * 0.5 - 0.35
	for c in [[Vector2(hw - r, hd - r), 0.0], [Vector2(-hw + r, hd - r), PI * 0.5], [Vector2(-hw + r, -hd + r), PI], [Vector2(hw - r, -hd + r), PI * 1.5]]:
		for i in 5:
			var a: float = c[1] + PI * 0.5 * float(i) / 4.0
			var p: Vector2 = c[0] + Vector2(cos(a), sin(a)) * r
			e.append(Vector3(p.x, h * 0.5, p.y))
	e.append(e[0])
	MeshGen.inst(MeshGen.tube(e, 0.42, 6, "rug_edge_%d_%d" % [int(w), int(d)]), Mats.fabric(Color(0.23, 0.42, 0.82), "", 1, 0.04, Vector2.ONE, "knitted_fleece", 0.3, 0.4), Vector3.ZERO, b)
	# bevelled collider so walkers and wheels roll onto it
	var bev := 1.2
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = PackedVector3Array([
		Vector3(-w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, d * 0.5), Vector3(-w * 0.5, 0, d * 0.5),
		Vector3(-w * 0.5 + bev, h, -d * 0.5 + bev), Vector3(w * 0.5 - bev, h, -d * 0.5 + bev),
		Vector3(w * 0.5 - bev, h, d * 0.5 - bev), Vector3(-w * 0.5 + bev, h, d * 0.5 - bev),
	])
	cs.shape = sh
	b.add_child(cs)

static func _block(b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> void:
	var sz: float = params.get("size", 6.0)
	var ci := int(params.get("color", rng.randi() % BLOCK_COLORS.size())) % BLOCK_COLORS.size()
	block_model(b, sz, ci, rng, Vector3(0, sz * 0.5, 0), true)


## Alphabet block: wooden cube (grain sticks to it), a raised painted panel on each side with an
## embossed glossy letter, and a little star on top.
static func block_model(b: Node3D, sz: float, ci: int, rng: RandomNumberGenerator, center: Vector3, collide: bool) -> void:
	var c: Color = BLOCK_COLORS[ci]
	solid(b, Vector3(sz, sz, sz), center, wood(c.lerp(Color.WHITE, 0.1), false), sz * 0.08, Vector3.ZERO, collide)
	var panel := painted(Color(1, 0.99, 0.95).lerp(c, 0.12))
	var letter := gloss(BLOCK_COLORS[(ci + 3) % BLOCK_COLORS.size()].darkened(0.05))
	var lsz := sz * 0.52
	for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var pmi := MeshGen.rbox(Vector3(sz * 0.76, sz * 0.76, 0.18), 0.08, panel, center + d * (sz * 0.5 + 0.02), b)
		pmi.basis = Basis.looking_at(d, Vector3.UP)
		var lm := MeshGen.inst(MeshGen.text_mesh(LETTERS[rng.randi() % LETTERS.length()], lsz, sz * 0.07), letter, center + d * (sz * 0.5 + 0.1 + sz * 0.035), b)
		lm.basis = Basis.looking_at(-d, Vector3.UP)
	var star := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, sz * 0.24, sz * 0.11), sz * 0.05, sz * 0.015, "blk_star_%.2f" % sz), letter, center + Vector3(0, sz * 0.5 + sz * 0.025, 0), b)
	star.rotation.x = -PI * 0.5


static func _book(b: Node3D, rng: RandomNumberGenerator) -> void:
	var design := rng.randi() % ArtRegions.BOOK_COUNT
	var w := rng.randf_range(12, 16)
	var d := rng.randf_range(9, 11)
	var t := rng.randf_range(1.6, 2.6)
	# lying flat: spine on -X, front cover on top
	var fr := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3(-w * 0.5, t * 0.5, 0))
	book_mesh(b, w, d, t, design, fr)
	box_col(b, Vector3(w, t, d), Vector3(0, t * 0.5, 0))
	if b is PhysicsProp:
		(b as PhysicsProp).debris_color = ArtRegions.BOOK_COLORS[design]
	if b is BookProp:
		(b as BookProp).setup_book(w, d, t, fr, design)


static func _book_stack(b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> void:
	var n: int = int(params.get("count", 4))
	var y := 0.0
	for i in n:
		var design := rng.randi() % ArtRegions.BOOK_COUNT
		var w := rng.randf_range(12, 16)
		var d := rng.randf_range(9, 11)
		var t := rng.randf_range(1.6, 2.6)
		var book := make_book(60.0, ArtRegions.BOOK_COLORS[design])
		book.position = Vector3(0, y + t * 0.5 + 0.01, 0)
		book.rotation = Vector3(0, rng.randf_range(-0.25, 0.25), 0)
		var fr := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3(-w * 0.5, 0, 0))
		book_mesh(book, w, d, t, design, fr)
		box_col(book, Vector3(w, t, d), Vector3.ZERO)
		book.setup_book(w, d, t, fr, design)
		b.add_child(book)
		y += t + 0.02

## Ramp rising along +Z from the origin: length (horizontal) and height.
static func _ramp(b: Node3D, params: Dictionary, is_track: bool) -> void:
	var length: float = params.get("length", 30.0)
	var height: float = params.get("height", 12.0)
	var width: float = params.get("width", 9.0 if is_track else 5.0)
	var slope := Vector3(0, height, length)
	var l := slope.length()
	var ang := atan2(height, length)
	var mid := slope * 0.5
	var up := Vector3(0, cos(ang), -sin(ang)) # surface normal of the slope
	if is_track:
		var orange := gloss(Color(1.0, 0.45, 0.08), 0.3)
		solid(b, Vector3(width, 0.8, l), mid, orange, 0.3, Vector3(-ang, 0, 0))
		_print_strip(b, "track", Vector2(l, width - 0.4), mid + up * 0.42, Vector3(-ang, 0, 0))
		for side in [-1.0, 1.0]:
			var rail := MeshGen.rbox(Vector3(0.7, 1.6, l), 0.3, orange, mid + Vector3(side * width * 0.5, 0.8 * cos(ang), -0.8 * sin(ang)), b)
			rail.rotation.x = -ang
		# support pillars (toy blocks)
		var steps := int(length / 12.0)
		for i in range(1, steps + 1):
			var z := length * float(i) / float(steps + 1)
			var y := height * z / length
			if y > 2.0:
				solid(b, Vector3(4, y - 0.4, 4), Vector3(0, (y - 0.4) * 0.5, z), wood(BLOCK_COLORS[i % BLOCK_COLORS.size()]), 0.4)
				MeshGen.rbox(Vector3(4.3, 0.5, 4.3), 0.2, painted(Color(1, 0.98, 0.94)), Vector3(0, y - 0.65, z), b)
		# a flat landing at the top, with a chequered finish line
		solid(b, Vector3(width, 0.8, 8), Vector3(0, height - 0.2, length + 3.8), orange, 0.3)
		solid(b, Vector3(width - 1, height - 0.6, 7), Vector3(0, (height - 0.6) * 0.5, length + 3.8), wood(Color(1, 0.85, 0.5)), 0.5)
	else:
		var ruler := gloss(Color(1.0, 0.84, 0.3), 0.35)
		solid(b, Vector3(width, 0.6, l), mid, ruler, 0.2, Vector3(-ang, 0, 0))
		_print_strip(b, "ruler", Vector2(l - 0.4, width - 0.3), mid + up * 0.31, Vector3(-ang, 0, 0))


## Lays a printed atlas strip (ruler markings, race lanes) along a surface; long axis = local Z.
## The strip keeps its printed aspect ratio: only as much of it is used as fits.
static func _print_strip(b: Node3D, region: String, size: Vector2, pos: Vector3, rot: Vector3) -> void:
	var r: Rect2 = ArtRegions.R[region]
	var tex_aspect := (r.size.x * 2048.0) / (r.size.y * 2048.0)
	var want := size.x / size.y
	var use := r
	if want < tex_aspect:
		use = Rect2(r.position, Vector2(r.size.x * want / tex_aspect, r.size.y))
	var q := MeshGen.inst(MeshGen.atlas_quad(Vector2(size.x, size.y), use), Mats.art(0.45, true), pos, b)
	# quad faces +Z with its long side on X: turn it to lie on the surface along local Z
	q.basis = Basis.from_euler(rot) * Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)


static func _ball(b: Node3D, params: Dictionary) -> void:
	var r: float = params.get("radius", 6.0)
	var colors := [Color(0.95, 0.24, 0.22), Color(1, 1, 1), Color(0.2, 0.52, 0.95), Color(1.0, 0.82, 0.18), Color(1, 1, 1), Color(0.28, 0.76, 0.38)]
	var center := Vector3(0, r, 0)
	var ball := mesh(b, MeshGen.beach_ball(r, colors), Mats.toy(Color.WHITE, 0.22, "gloss"), center)
	ball.rotation.z = 0.5
	var valve := MeshGen.rcyl(r * 0.07, r * 0.08, r * 0.025, painted(Color(1, 1, 1)), Vector3.ZERO, b, 10)
	valve.position = center + Basis(Vector3.BACK, 0.5) * Vector3(0, r * 1.0, 0)
	valve.rotation.z = 0.5
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	cs.shape = sh
	cs.position = center
	b.add_child(cs)


static func _pencil(b: Node3D, rng: RandomNumberGenerator) -> void:
	var c: Color = [Color(1.0, 0.8, 0.1), Color(0.2, 0.55, 0.95), Color(0.9, 0.25, 0.3)][rng.randi() % 3]
	pencil_model(b, c, 0.9, 22.0, Vector3(0, 0.9 * 0.866, 0), Basis(Vector3.UP, PI * 0.5))
	# hexagonal hull: a pencil rests on a flat face instead of rolling away forever
	var pts := PackedVector3Array()
	for v in MeshGen.hex_poly(0.9):
		pts.append(Vector3(-13.6, v.y + 0.9 * 0.866, v.x))
		pts.append(Vector3(10.6, v.y + 0.9 * 0.866, v.x))
	pts.append(Vector3(14.8, 0.9 * 0.866, 0))
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	var hs := CollisionShape3D.new()
	hs.shape = hull
	b.add_child(hs)


## Hexagonal pencil along local +Z of `basis` (body length len): lacquered body with a printed band,
## sharpened wood cone + graphite, metal ferrule with ridges, rubber eraser.
static func pencil_model(b: Node3D, c: Color, r: float, len: float, at: Vector3, basis: Basis) -> void:
	var parts: Array = []
	parts.append([MeshGen.extrude(MeshGen.hex_poly(r), len, r * 0.07, "pencil_hex_%.2f_%.1f" % [r, len]), gloss(c, 0.3), Vector3.ZERO, Basis.IDENTITY])
	parts.append([MeshGen.extrude(MeshGen.hex_poly(r * 1.01), len * 0.06, r * 0.03, "pencil_band_%.2f_%.1f" % [r, len]), gloss(c.darkened(0.35), 0.3), Vector3(0, 0, -len * 0.3), Basis.IDENTITY])
	var cone := CylinderMesh.new()
	cone.top_radius = r * 0.28
	cone.bottom_radius = r * 0.98
	cone.height = r * 3.9
	cone.radial_segments = 6
	cone.rings = 1
	parts.append([cone, Mats.toy(Color(0.93, 0.78, 0.58), 0.75, "matte"), Vector3(0, 0, len * 0.5 + r * 1.95), Basis(Vector3.RIGHT, PI * 0.5)])
	var lead := CylinderMesh.new()
	lead.top_radius = 0.02
	lead.bottom_radius = r * 0.29
	lead.height = r * 0.8
	lead.radial_segments = 6
	lead.rings = 1
	parts.append([lead, Mats.toy(Color(0.2, 0.2, 0.22), 0.4, "metal"), Vector3(0, 0, len * 0.5 + r * 4.3), Basis(Vector3.RIGHT, PI * 0.5)])
	var metal := Mats.toy(Color(0.85, 0.82, 0.72), 0.3, "metal")
	parts.append([MeshGen.lathe(MeshGen.rounded_cyl_profile(r * 1.03, r * 1.4, r * 0.12), 14, "ferrule_%.2f" % r), metal, Vector3(0, 0, -len * 0.5 - r * 0.6), Basis(Vector3.RIGHT, PI * 0.5)])
	parts.append([MeshGen.lathe(MeshGen.rounded_cyl_profile(r * 0.95, r * 2.4, r * 0.4), 14, "eraser_%.2f" % r), Mats.toy(Color(1.0, 0.58, 0.66), 0.7, "rubber"), Vector3(0, 0, -len * 0.5 - r * 2.3), Basis(Vector3.RIGHT, PI * 0.5)])
	for p in parts:
		var mi := MeshGen.inst(p[0], p[1], Vector3.ZERO, b)
		mi.transform = Transform3D(basis * (p[3] as Basis), at + basis * (p[2] as Vector3))


## Shade tilt from straight up (rad): 2.8 = 70 deg below the horizon, so the pool of light lands on the desk.
const LAMP_TILT := 2.8


static func _lamp(b: Node3D) -> void:
	var m := gloss(Color(0.25, 0.6, 0.95), 0.28)
	var metal := Mats.toy(Color(0.84, 0.84, 0.86), 0.28, "metal")
	# domed base
	mesh(b, MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(5.0, 0), Vector2(5.15, 0.5), Vector2(4.9, 1.2), Vector2(3.4, 1.9), Vector2(1.6, 2.4), Vector2(1.2, 2.6), Vector2(0, 2.6)]), 28, "lamp_base"), m)
	cyl_collider(b, 5.0, 1.6, Vector3(0, 0.8, 0))
	MeshGen.rcyl(0.7, 0.5, 0.2, metal, Vector3(2.8, 2.0, 2.0), b, 10) # switch
	# two arms with joints and springs
	var a0 := Vector3(0, 2.4, 0)
	var a1 := Vector3(0, 18.2, -4.6)
	var a2 := Vector3(0, 24.6, 6.4)
	for seg in [[a0, a1], [a1, a2]]:
		var p: Vector3 = seg[0]
		var q: Vector3 = seg[1]
		var arm := MeshGen.rcyl(0.55, p.distance_to(q), 0.2, m, (p + q) * 0.5, b, 10)
		arm.basis = Basis(Quaternion(Vector3.UP, (q - p).normalized()))
		box_col(b, Vector3(1.3, p.distance_to(q), 1.3), (p + q) * 0.5, arm.basis.get_euler())   # the arms are solid
		spring(b, p.lerp(q, 0.18), p.lerp(q, 0.62), Vector3(1, 0, 0), 9, 0.55, metal)
	for j in [a0, a1, a2]:
		var knob := MeshGen.rcyl(1.05, 1.9, 0.35, metal, j, b, 14)
		knob.rotation.z = PI * 0.5
	# shade (outer + inner wall) aiming down-forward, warm bulb inside
	var shade := mesh(b, MeshGen.lathe(PackedVector2Array([Vector2(0, -0.6), Vector2(1.3, -0.6), Vector2(1.7, 0.2), Vector2(4.0, 5.2), Vector2(4.55, 5.9), Vector2(4.25, 6.0), Vector2(3.6, 5.2), Vector2(1.4, 0.6), Vector2(0, 0.6)]), 28, "lamp_shade"), m, a2)
	shade.rotation.x = LAMP_TILT
	cyl_collider(b, 3.6, 6.4, a2 + Basis(Vector3.RIGHT, LAMP_TILT) * Vector3(0, 2.7, 0), Vector3(LAMP_TILT, 0, 0))   # and so is the shade
	if b is RigidBody3D:
		# a weighted base: the centre of mass sits low in it (from the shapes alone it would be up in the shade,
		# and the lamp would stand on the edge of falling over)
		(b as RigidBody3D).center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		(b as RigidBody3D).center_of_mass = Vector3(0, 1.6, 0.4)
	var bulb := MeshGen.sphere(1.7, Mats.emissive(Color(1.0, 0.92, 0.7), 4.0), a2 + Basis(Vector3.RIGHT, LAMP_TILT) * Vector3(0, 3.0, 0), b, 12)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := SpotLight3D.new()
	var aim := Basis(Vector3.RIGHT, LAMP_TILT) * Vector3.UP
	light.position = a2 + aim * 2.2
	light.basis = Basis.looking_at(aim, Vector3.UP)
	light.light_color = Color(1.0, 0.85, 0.6)
	light.light_energy = 7.0 * Lighting.lamp_gain() # dimmer by day, a key light at night (room mood)
	light.spot_range = 42.0
	light.spot_attenuation = 0.3 # (mood) a readable pool of lamp light at toy scale
	light.spot_angle = 40.0
	# shadows only when the lamp matters (golden hour, night): by day it is dim and its shadow pass cost ~150 draws
	light.shadow_enabled = Settings.quality >= 1 and Lighting.lamp_gain() >= 1.0
	light.light_volumetric_fog_energy = 0.25
	b.add_child(light)
	# warm spill from the bulb all around the head (no shadow): the lamp reads as "on" whichever way it faces
	var spill := OmniLight3D.new()
	spill.position = a2 + aim * 1.0
	spill.light_color = Color(1.0, 0.8, 0.55)
	spill.light_energy = 1.4 * Lighting.lamp_gain()
	spill.omni_range = 46.0
	spill.omni_attenuation = 0.5
	spill.light_specular = 0.2
	spill.light_volumetric_fog_energy = 0.0
	b.add_child(spill)
	_ix("desk_lamp", [b, [light, spill, bulb]]) # interact lane: bedroom.desk_lamp


static func _cup(b: Node3D, rng: RandomNumberGenerator) -> void:
	var m := Mats.surface("ceramic", Color(0.97, 0.5, 0.64)) # glazed ceramic, chipped glaze on the rim
	# hollow cup: outer wall, rolled rim, inner wall, floor
	mesh(b, MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(3.0, 0), Vector2(3.25, 0.25), Vector2(3.6, 8.6), Vector2(3.75, 9.0), Vector2(3.5, 9.25), Vector2(3.25, 9.0), Vector2(2.95, 1.0), Vector2(0, 1.0)]), 28, "pencil_cup"), m)
	cyl_collider(b, 3.4, 9.0, Vector3(0, 4.5, 0))
	mesh(b, MeshGen.extrude(MeshGen.star_poly(5, 1.4, 0.65), 0.3, 0.1, "cup_star"), gloss(Color(1.0, 0.85, 0.25)), Vector3(0, 4.8, 3.45), Vector3(0.04, 0, 0))
	for i in 4:
		var c: Color = [Color(1.0, 0.8, 0.1), Color(0.2, 0.55, 0.95), Color(0.3, 0.75, 0.35), Color(0.9, 0.25, 0.3)][i]
		var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0, TAU), rng.randf_range(-0.22, 0.22)))
		pencil_model(b, c, 0.5, 13.0, Vector3(rng.randf_range(-1.3, 1.3), 8.5, rng.randf_range(-1.3, 1.3)), tilt * Basis(Vector3.RIGHT, -PI * 0.5))


static func _castle(b: Node3D, rng: RandomNumberGenerator) -> void:
	# a small fort of toy blocks; every block is a real physics body (blast it apart!)
	var s := 6.0
	var layout := [
		Vector3(-2, 0, -2), Vector3(-1, 0, -2), Vector3(1, 0, -2), Vector3(2, 0, -2),
		Vector3(-2, 0, -1), Vector3(2, 0, -1), Vector3(-2, 0, 1), Vector3(2, 0, 1),
		Vector3(-2, 0, 2), Vector3(-1, 0, 2), Vector3(1, 0, 2), Vector3(2, 0, 2),
		Vector3(-2, 1, -2), Vector3(2, 1, -2), Vector3(-2, 1, 2), Vector3(2, 1, 2),
	]
	for cell in layout:
		var ci := rng.randi() % BLOCK_COLORS.size()
		var blk := make_prop("wood", 300.0, BLOCK_COLORS[ci])
		blk.position = Vector3(cell.x * s, cell.y * s + s * 0.5 + 0.01, cell.z * s)
		block_model(blk, s * 0.98, ci, rng, Vector3.ZERO, true)
		b.add_child(blk)
	var ti := 0
	for cell in [Vector3(-2, 2, -2), Vector3(2, 2, -2), Vector3(-2, 2, 2), Vector3(2, 2, 2)]:
		var roof := make_prop("plastic", 80.0, Color(0.9, 0.25, 0.25))
		roof.position = Vector3(cell.x * s, cell.y * s + s * 0.45 + 0.02, cell.z * s)
		var rc: Color = [Color(0.92, 0.25, 0.25), Color(0.25, 0.5, 0.95)][ti % 2]
		var cone := MeshGen.cylinder(s * 0.55, s * 0.9, gloss(rc, 0.3), Vector3.ZERO, roof, 0.05, 4)
		cone.rotation.y = PI * 0.25
		MeshGen.rbox(Vector3(s * 0.84, s * 0.1, s * 0.84), s * 0.04, gloss(Color(1.0, 0.85, 0.25)), Vector3(0, -s * 0.43, 0), roof).rotation.y = 0.0
		# pennant on a little pole
		MeshGen.rcyl(0.12, 3.2, 0.05, painted(Color(0.95, 0.95, 0.95)), Vector3(0, s * 0.45 + 1.4, 0), roof, 6)
		var flag := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(0, 0), Vector2(2.4, 0.55), Vector2(0, 1.1)]), 0.08, 0.02, "pennant"), gloss([Color(1.0, 0.85, 0.2), Color(0.3, 0.78, 0.4)][ti % 2]), Vector3(0.1, s * 0.45 + 1.8, 0), roof)
		flag.rotation.y = rng.randf_range(-0.6, 0.6)
		ti += 1
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = s * 0.45
		sh.height = s * 0.9
		cs.shape = sh
		roof.add_child(cs)
		b.add_child(roof)

# --- small desk & shelf things (all physical) -------------------------------------------------

const CRAYON_COLORS := [Color(0.92, 0.2, 0.2), Color(0.2, 0.5, 0.95), Color(0.98, 0.8, 0.1), Color(0.25, 0.72, 0.3), Color(0.65, 0.35, 0.85), Color(1.0, 0.5, 0.1)]


static func crayon_model(b: Node3D, c: Color, at: Vector3, basis: Basis, len := 9.0, r := 0.55) -> void:
	var wax := Mats.toy(c, 0.55, "satin")
	var paper := Mats.toy(c.lerp(Color.WHITE, 0.25), 0.8, "matte")
	var dark := Mats.toy(c.darkened(0.45), 0.8, "matte")
	var parts := [
		[MeshGen.lathe(MeshGen.rounded_cyl_profile(r, len * 0.72, r * 0.15), 14, "crayon_body_%.2f_%.2f" % [r, len]), paper, Vector3(0, 0, -len * 0.1)],
		[MeshGen.lathe(MeshGen.rounded_cyl_profile(r * 1.02, len * 0.05, r * 0.1), 14, "crayon_ring_%.2f_%.2f" % [r, len]), dark, Vector3(0, 0, len * 0.18)],
		[MeshGen.lathe(MeshGen.rounded_cyl_profile(r * 1.02, len * 0.05, r * 0.1), 14, "crayon_ring_%.2f_%.2f" % [r, len]), dark, Vector3(0, 0, -len * 0.36)],
		[MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(r * 0.96, 0), Vector2(r * 0.96, len * 0.12), Vector2(r * 0.35, len * 0.25), Vector2(r * 0.15, len * 0.27), Vector2(0, len * 0.27)]), 14, "crayon_tip_%.2f_%.2f" % [r, len]), wax, Vector3(0, 0, len * 0.26)],
		[MeshGen.lathe(MeshGen.rounded_cyl_profile(r * 0.96, len * 0.06, r * 0.3), 14, "crayon_end_%.2f_%.2f" % [r, len]), wax, Vector3(0, 0, -len * 0.49)],
	]
	for p in parts:
		var mi := MeshGen.inst(p[0], p[1], Vector3.ZERO, b)
		mi.transform = Transform3D(basis * Basis(Vector3.RIGHT, PI * 0.5), at + basis * (p[2] as Vector3))


static func _crayon(b: Node3D, rng: RandomNumberGenerator) -> void:
	var c: Color = CRAYON_COLORS[rng.randi() % CRAYON_COLORS.size()]
	var r := 0.55
	crayon_model(b, c, Vector3(0, r, 0), Basis(Vector3.UP, PI * 0.5))
	cyl_collider(b, r, 9.0, Vector3(0, r, 0), Vector3(0, 0, PI * 0.5))
	if b is PhysicsProp:
		(b as PhysicsProp).debris_color = c


static func _crayon_box(b: Node3D) -> void:
	# printed card box (labels atlas): front/back art, sides, plain card top and bottom
	var L := ArtRegions.L
	var faces := [L["crayon_box_side"], L["crayon_box_side"], L["cardboard"], L["cardboard"], L["crayon_box"], L["crayon_box"]]
	MeshGen.inst(MeshGen.uv_box(Vector3(9.0, 6.0, 3.4), 0.18, faces), Mats.labels(), Vector3(0, 3.0, 0), b)
	box_col(b, Vector3(9.0, 6.0, 3.4), Vector3(0, 3.0, 0))
	for i in 6:
		crayon_model(b, CRAYON_COLORS[i], Vector3(-3.5 + i * 1.4, 7.0 + (i % 2) * 0.6, 0.0), Basis(Vector3.RIGHT, -PI * 0.5), 6.0, 0.55)


static func _piggy(b: Node3D) -> void:
	var pink := gloss(Color(1.0, 0.6, 0.72), 0.25)
	var dark := gloss(Color(0.85, 0.4, 0.55), 0.3)
	var body_c := Vector3(0, 5.2, 0)
	mesh(b, MeshGen.blob(Vector3(11, 8.6, 8.4), 2.3, 0.0, 28), pink, body_c)
	var snout := MeshGen.rcyl(1.6, 1.6, 0.5, pink, body_c + Vector3(5.6, 0.2, 0), b, 16)
	snout.rotation.z = PI * 0.5
	for z in [-0.55, 0.55]:
		MeshGen.sphere(0.32, dark, body_c + Vector3(6.45, 0.25, z), b, 8)
	for z in [-2.0, 2.0]:
		MeshGen.sphere(0.55, gloss(Color(0.1, 0.1, 0.12), 0.15), body_c + Vector3(4.3, 1.6, z), b, 10)
		var ear := mesh(b, MeshGen.extrude(PackedVector2Array([Vector2(-1.2, 0), Vector2(1.2, 0), Vector2(0, 2.0)]), 0.4, 0.15, "pig_ear"), pink, body_c + Vector3(2.6, 3.6, z * 1.1))
		ear.rotation = Vector3(0, PI * 0.5, z * 0.15)
	for x in [-3.0, 3.0]:
		for z in [-2.4, 2.4]:
			MeshGen.rcyl(1.1, 2.4, 0.4, pink, Vector3(x, 1.2, z), b, 12)
	MeshGen.rbox(Vector3(3.2, 0.3, 0.5), 0.12, Mats.toy(Color(0.15, 0.1, 0.12), 0.6, "matte"), body_c + Vector3(-0.5, 4.25, 0), b)
	var tail := PackedVector3Array()
	for i in 16:
		var a := float(i) / 15.0 * TAU * 1.5
		tail.append(body_c + Vector3(-5.5 - float(i) * 0.06, 0.6 + sin(a) * 0.45, cos(a) * 0.45))
	MeshGen.inst(MeshGen.tube(tail, 0.18, 5, "pig_tail"), pink, Vector3.ZERO, b)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 4.2
	cap.height = 12.0
	cs.shape = cap
	cs.position = body_c
	cs.rotation.z = PI * 0.5
	b.add_child(cs)
	box_col(b, Vector3(8.2, 1.4, 6.0), Vector3(0, 0.7, 0)) # legs


static func _trophy(b: Node3D) -> void:
	var gold := Mats.toy(Color(1.0, 0.78, 0.3), 0.22, "metal")
	var base := wood(Color(0.55, 0.35, 0.22), false)
	solid(b, Vector3(6, 2.0, 6), Vector3(0, 1.0, 0), base, 0.4)
	MeshGen.rbox(Vector3(4.6, 1.4, 4.6), 0.35, base, Vector3(0, 2.7, 0), b)
	box_col(b, Vector3(4.6, 1.4, 4.6), Vector3(0, 2.7, 0))
	mesh(b, MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(1.6, 0), Vector2(1.7, 0.3), Vector2(0.6, 1.0), Vector2(0.45, 3.0), Vector2(0.9, 3.4), Vector2(0.5, 3.7), Vector2(1.2, 4.3), Vector2(3.0, 6.2), Vector2(3.4, 8.8), Vector2(3.55, 9.1), Vector2(3.2, 9.2), Vector2(2.9, 8.8), Vector2(0, 6.8)]), 28, "trophy_cup"), gold, Vector3(0, 3.4, 0))
	cyl_collider(b, 3.0, 9.2, Vector3(0, 8.0, 0))
	for s in [-1.0, 1.0]:
		var arc := PackedVector3Array()
		for i in 11:
			var a := PI * float(i) / 10.0
			arc.append(Vector3(s * (3.1 + sin(a) * 1.9), 3.4 + 8.0 - float(i) * 0.33 - sin(a) * 0.6, 0))
		MeshGen.inst(MeshGen.tube(arc, 0.32, 6, "trophy_handle_%d" % int(s)), gold, Vector3.ZERO, b)
	mesh(b, MeshGen.extrude(MeshGen.star_poly(5, 1.5, 0.7), 0.4, 0.12, "trophy_star"), gold, Vector3(0, 8.0, 2.95), Vector3(-0.12, 0, 0))
	mesh(b, MeshGen.text_mesh("#1", 1.0, 0.1), gloss(Color(0.95, 0.95, 0.9)), Vector3(0, 1.0, 3.06))


static func _plant(b: Node3D) -> void:
	var pot := Mats.toy(Color(0.86, 0.47, 0.3), 0.75, "matte")
	mesh(b, MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(2.6, 0), Vector2(2.75, 0.3), Vector2(3.3, 4.6), Vector2(3.75, 4.7), Vector2(3.8, 5.6), Vector2(3.4, 5.7), Vector2(3.0, 5.2), Vector2(0, 5.2)]), 24, "plant_pot"), pot)
	cyl_collider(b, 3.4, 5.6, Vector3(0, 2.8, 0))
	MeshGen.rcyl(3.0, 0.4, 0.15, Mats.toy(Color(0.35, 0.24, 0.16), 0.95, "matte"), Vector3(0, 5.2, 0), b, 20)
	var green := Mats.toy(Color(0.32, 0.68, 0.32), 0.55, "satin")
	MeshGen.capsule(1.5, 8.0, green, Vector3(0, 9.0, 0), b)
	var arm := MeshGen.capsule(0.8, 3.8, green, Vector3(1.8, 9.8, 0), b)
	arm.rotation.z = -0.5
	var arm2 := MeshGen.capsule(0.7, 3.2, green, Vector3(-1.6, 8.6, 0.3), b)
	arm2.rotation.z = 0.55
	var flower := Mats.toy(Color(1.0, 0.45, 0.65), 0.4, "gloss")
	for i in 5:
		var a := TAU * float(i) / 5.0
		MeshGen.sphere(0.45, flower, Vector3(cos(a) * 0.5, 13.2, sin(a) * 0.5), b, 8)
	MeshGen.sphere(0.35, gloss(Color(1.0, 0.85, 0.2)), Vector3(0, 13.35, 0), b, 8)
	cyl_collider(b, 1.5, 8.0, Vector3(0, 9.0, 0))