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
}

const BLOCK_COLORS := [
	Color(0.92, 0.25, 0.22), Color(0.2, 0.55, 0.95), Color(1.0, 0.8, 0.15),
	Color(0.3, 0.75, 0.35), Color(0.95, 0.5, 0.75), Color(0.6, 0.4, 0.9), Color(1.0, 0.55, 0.15),
]


static func wood(tint := Color(1, 1, 1)) -> Material:
	return Mats.textured(TEX + "oak_veneer_01/albedo.jpg", TEX + "oak_veneer_01/normal.jpg", TEX + "oak_veneer_01/rough.jpg", 0.03, tint)


static func painted(c: Color) -> Material:
	return Mats.plastic(c, 0.55)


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
		_:
			push_warning("Unknown prop type: " + type)
	return body


static var _editor := false


## Material, toughness and debris colour per movable prop type.
static func _prop_body(type: String, params: Dictionary, rng: RandomNumberGenerator) -> PhysicsProp:
	match type:
		"chair": return make_prop("plastic", 260.0, Color(0.35, 0.7, 0.95))
		"toy_chest": return make_prop("wood_hollow", 700.0, Color(0.9, 0.28, 0.25))
		"block":
			var sz: float = params.get("size", 6.0)
			return make_prop("wood", 320.0 * pow(sz / 6.0, 2.0), Color(0.8, 0.6, 0.4))
		"book": return make_book(60.0, Color(0.9, 0.3, 0.3))
		"ball": return make_prop("rubber", 55.0, Color(0.95, 0.3, 0.3))
		"pencil": return make_prop("wood", 45.0, Color(1.0, 0.8, 0.2))
		"lamp": return make_prop("plastic", 120.0, Color(0.25, 0.6, 0.95))
		"cup": return make_prop("plastic", 60.0, Color(0.95, 0.45, 0.6))
	return make_prop("wood", 100.0, Color(0.8, 0.6, 0.4))


## A book: a PhysicsProp that swaps to a hinged, flapping rig when knocked loose (see BookProp).
static func make_book(hp: float, color: Color) -> BookProp:
	var p := BookProp.new()
	p.setup("paper", hp, color)
	p.editor_mode = _editor
	return p


static func make_prop(kind: String, hp: float, color: Color) -> PhysicsProp:
	var p := PhysicsProp.new()
	p.setup(kind, hp, color)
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
	var frame := painted(Color(0.98, 0.96, 0.92))
	var w := wood(Color(1.0, 0.95, 0.9))
	solid(b, Vector3(36, 6, 70), Vector3(0, 7, 0), w, 0.8)
	for x in [-16.0, 16.0]:
		for z in [-33.0, 33.0]:
			MeshGen.cylinder(1.6, 4.0, w, Vector3(x, 2, z), b, -1.0, 12)
			cyl_collider(b, 1.6, 4.0, Vector3(x, 2, z))
	solid(b, Vector3(34, 7, 68), Vector3(0, 13.5, 0), Mats.matte(Color(0.97, 0.97, 1.0), 0.9), 2.5)
	var blanket := Mats.textured("", TEX + "fabric_pattern_05/normal.jpg", TEX + "fabric_pattern_05/rough.jpg", 0.06, Color(0.45, 0.72, 0.98))
	solid(b, Vector3(35.5, 1.6, 50), Vector3(0, 17.4, 9), blanket, 0.7)
	# blanket drape that reaches the floor on the +X side: a walkable ramp onto the bed
	var top := Vector3(17.5, 17.6, 0)
	var foot := Vector3(40, 0.3, 0)
	var mid := (top + foot) * 0.5
	var len := top.distance_to(foot)
	var ang := atan2(top.y - foot.y, foot.x - top.x)
	solid(b, Vector3(len, 1.4, 44), mid + Vector3(0, 0, 9), blanket, 0.6, Vector3(0, 0, -ang))
	var pillow := Mats.textured(TEX + "denim_fabric/albedo.jpg", TEX + "denim_fabric/normal.jpg", TEX + "denim_fabric/rough.jpg", 0.08, Color(1.0, 1.0, 1.0))
	solid(b, Vector3(26, 5, 13), Vector3(0, 19.5, -26), pillow, 2.4)
	solid(b, Vector3(38, 36, 3), Vector3(0, 18, -36.5), frame, 1.2)
	solid(b, Vector3(38, 22, 3), Vector3(0, 11, 36.5), frame, 1.2)
	# headboard decoration: star cut-out look
	MeshGen.sphere(4.0, Mats.plastic(Color(1.0, 0.82, 0.25)), Vector3(0, 28, -34.8), b, 16).scale = Vector3(1, 1, 0.25)


static func _desk(b: Node3D) -> void:
	var w := wood()
	solid(b, Vector3(50, 2.4, 24), Vector3(0, 27, 0), w, 0.8)
	for x in [-23.0, 23.0]:
		for z in [-10.5, 10.5]:
			solid(b, Vector3(2.4, 26, 2.4), Vector3(x, 13, z), w, 0.5)
	solid(b, Vector3(16, 10, 22), Vector3(15, 20.6, 0), painted(Color(0.95, 0.94, 0.9)), 0.8)
	MeshGen.sphere(0.9, Mats.metal(Color(0.85, 0.8, 0.6)), Vector3(15, 21, 11.2), b, 10)
	solid(b, Vector3(46, 2, 1.5), Vector3(0, 8, -10.5), w, 0.4)


static func _chair(b: Node3D) -> void:
	var w := painted(Color(0.35, 0.7, 0.95))
	solid(b, Vector3(16, 1.6, 16), Vector3(0, 15.2, 0), w, 0.7)
	for x in [-6.8, 6.8]:
		for z in [-6.8, 6.8]:
			solid(b, Vector3(1.6, 14.4, 1.6), Vector3(x, 7.2, z), w, 0.5)
	solid(b, Vector3(16, 16, 1.6), Vector3(0, 24, 7.2), w, 0.7)


static func _bookshelf(b: Node3D, rng: RandomNumberGenerator) -> void:
	var w := painted(Color(0.98, 0.97, 0.94))
	for x in [-20.0, 20.0]:
		solid(b, Vector3(1.6, 64, 12), Vector3(x, 32, 0), w, 0.5)
	solid(b, Vector3(40, 64, 1.0), Vector3(0, 32, -5.5), w, 0.3)
	for y in [0.8, 16.0, 32.0, 48.0, 63.2]:
		solid(b, Vector3(40, 1.6, 12), Vector3(0, y, 0), w, 0.4)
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
			var c: Color = BLOCK_COLORS[rng.randi() % BLOCK_COLORS.size()].lerp(Color(0.9, 0.88, 0.85), rng.randf() * 0.4)
			var book := make_book(30.0, c)
			book.position = Vector3(x + bw * 0.5, shelf_y + bh * 0.5 + 0.02, 0.5)
			solid(book, Vector3(bw, bh, bd), Vector3.ZERO, Mats.plastic(c, 0.7), 0.25)
			MeshGen.rbox(Vector3(bw - 0.3, bh - 0.4, bd + 0.05), 0.1, Mats.matte(Color(0.97, 0.95, 0.88)), Vector3(0, 0, -0.05), book)
			# hinge frame: spine faces out of the shelf (+Z), pages toward the back, covers on +-X
			book.setup_book(bd, bh, bw, Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(0, 0, bd * 0.5)))
			b.add_child(book)
			x += bw + 0.18


static func _static_books(b: Node3D, shelf_y: float, rng: RandomNumberGenerator) -> void:
	var x := -18.6
	while x < 17.0:
		var bw := rng.randf_range(1.5, 2.6)
		var bh := rng.randf_range(8.5, 12.5)
		var c: Color = BLOCK_COLORS[rng.randi() % BLOCK_COLORS.size()].lerp(Color(0.9, 0.88, 0.85), rng.randf() * 0.4)
		MeshGen.rbox(Vector3(bw, bh, rng.randf_range(7.5, 9.5)), 0.25, Mats.plastic(c, 0.7), Vector3(x + bw * 0.5, shelf_y + bh * 0.5, 0.5), b)
		x += bw + 0.18

static func _toy_chest(b: Node3D) -> void:
	var body_mat := painted(Color(0.9, 0.28, 0.25))
	var trim := painted(Color(1.0, 0.82, 0.25))
	solid(b, Vector3(34, 18, 18), Vector3(0, 9, 0), body_mat, 1.2)
	solid(b, Vector3(35.5, 2.6, 19.5), Vector3(0, 19.3, 0), trim, 1.0)
	for x in [-12.0, 0.0, 12.0]:
		MeshGen.rbox(Vector3(7, 7, 0.8), 1.5, trim, Vector3(x, 9, 9.1), b)
	MeshGen.sphere(1.6, Mats.plastic(Color(0.2, 0.55, 0.95)), Vector3(-12, 9, 9.6), b, 10).scale = Vector3(1, 1, 0.4)
	MeshGen.sphere(1.6, Mats.plastic(Color(0.3, 0.75, 0.35)), Vector3(0, 9, 9.6), b, 10).scale = Vector3(1, 1, 0.4)
	MeshGen.sphere(1.6, Mats.plastic(Color(0.6, 0.4, 0.9)), Vector3(12, 9, 9.6), b, 10).scale = Vector3(1, 1, 0.4)


static func _rug(b: Node3D, params: Dictionary) -> void:
	var s: Array = params.get("size", [64, 44])
	var w := float(s[0])
	var d := float(s[1])
	var h := 0.3
	var tint := Color(str(params.get("color", "#f2a3b3")))
	var m := Mats.textured("", TEX + "knitted_fleece/normal.jpg", TEX + "knitted_fleece/rough.jpg", 0.12, tint)
	var border := Mats.textured("", TEX + "knitted_fleece/normal.jpg", TEX + "knitted_fleece/rough.jpg", 0.12, Color(0.98, 0.96, 0.92))
	MeshGen.rbox(Vector3(w, h, d), h * 0.5, m, Vector3(0, h * 0.5, 0), b)
	MeshGen.rbox(Vector3(w - 6.0, h + 0.02, d - 6.0), h * 0.5, border, Vector3(0, h * 0.5 + 0.01, 0), b)
	MeshGen.rbox(Vector3(w - 8.0, h + 0.04, d - 8.0), h * 0.5, m, Vector3(0, h * 0.5 + 0.02, 0), b)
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
	var c: Color = BLOCK_COLORS[int(params.get("color", rng.randi() % BLOCK_COLORS.size())) % BLOCK_COLORS.size()]
	var m := wood(c.lerp(Color.WHITE, 0.1))
	solid(b, Vector3(sz, sz, sz), Vector3(0, sz * 0.5, 0), m, sz * 0.08)
	# raised letter-panel on each side
	var panel := Mats.plastic(Color(1, 1, 1).lerp(c, 0.15), 0.5)
	for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		var pmi := MeshGen.rbox(Vector3(sz * 0.62, sz * 0.62, 0.2), 0.08, panel, Vector3(0, sz * 0.5, 0) + d * sz * 0.5, b)
		pmi.basis = Basis.looking_at(d, Vector3.UP)
		var dot := MeshGen.sphere(sz * 0.18, Mats.plastic(c), Vector3(0, sz * 0.5, 0) + d * (sz * 0.5 + 0.1), b, 12)
		dot.scale = Vector3(1, 1, 1) - d.abs() * 0.8


static func _book(b: Node3D, rng: RandomNumberGenerator) -> void:
	var c: Color = BLOCK_COLORS[rng.randi() % BLOCK_COLORS.size()]
	var w := rng.randf_range(12, 16)
	var d := rng.randf_range(9, 11)
	var t := rng.randf_range(1.6, 2.6)
	solid(b, Vector3(w, t, d), Vector3(0, t * 0.5, 0), Mats.plastic(c, 0.6), 0.3)
	MeshGen.rbox(Vector3(w - 0.4, t * 0.8, d - 0.2), 0.1, Mats.matte(Color(0.97, 0.95, 0.88)), Vector3(0.6, t * 0.5, 0), b)
	if b is PhysicsProp:
		(b as PhysicsProp).debris_color = c
	if b is BookProp:
		# lying flat: spine on -X, front cover on top
		(b as BookProp).setup_book(w, d, t, Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3(-w * 0.5, t * 0.5, 0)))


static func _book_stack(b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> void:
	var n: int = int(params.get("count", 4))
	var y := 0.0
	for i in n:
		var c: Color = BLOCK_COLORS[rng.randi() % BLOCK_COLORS.size()]
		var w := rng.randf_range(12, 16)
		var d := rng.randf_range(9, 11)
		var t := rng.randf_range(1.6, 2.6)
		var book := make_book(60.0, c)
		book.position = Vector3(0, y + t * 0.5 + 0.01, 0)
		book.rotation = Vector3(0, rng.randf_range(-0.25, 0.25), 0)
		solid(book, Vector3(w, t, d), Vector3.ZERO, Mats.plastic(c, 0.6), 0.3)
		MeshGen.rbox(Vector3(w - 0.4, t * 0.8, d - 0.2), 0.1, Mats.matte(Color(0.97, 0.95, 0.88)), Vector3(0.6, 0, 0), book)
		book.setup_book(w, d, t, Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3(-w * 0.5, 0, 0)))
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
	if is_track:
		var orange := Mats.plastic(Color(1.0, 0.45, 0.08), 0.35)
		solid(b, Vector3(width, 0.8, l), mid, orange, 0.3, Vector3(-ang, 0, 0))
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
		# a flat landing at the top
		solid(b, Vector3(width, 0.8, 8), Vector3(0, height - 0.2, length + 3.8), orange, 0.3)
		solid(b, Vector3(width - 1, height - 0.6, 7), Vector3(0, (height - 0.6) * 0.5, length + 3.8), wood(Color(1, 0.85, 0.5)), 0.5)
	else:
		var ruler := Mats.plastic(Color(1.0, 0.85, 0.3), 0.45)
		solid(b, Vector3(width, 0.6, l), mid, ruler, 0.2, Vector3(-ang, 0, 0))
		# tick marks
		var tick := Mats.matte(Color(0.15, 0.15, 0.15))
		var n := int(l / 1.4)
		for i in n:
			var t := (float(i) + 0.5) / float(n)
			var p := slope * t + Vector3(width * 0.5 - (0.9 if i % 5 == 0 else 0.5), 0.31 * cos(ang), -0.31 * sin(ang))
			var tk := MeshGen.rbox(Vector3(1.6 if i % 5 == 0 else 0.9, 0.05, 0.12), 0.02, tick, p, b)
			tk.rotation.x = -ang


static func _ball(b: Node3D, params: Dictionary) -> void:
	var r: float = params.get("radius", 6.0)
	var colors := [Color(0.95, 0.25, 0.25), Color(1, 1, 1), Color(0.25, 0.55, 0.95), Color(1.0, 0.85, 0.2)]
	var center := Vector3(0, r, 0)
	MeshGen.sphere(r, Mats.plastic(colors[0], 0.3), center, b, 32)
	# beach-ball segments faked with thin slices
	for i in 3:
		var band := MeshGen.sphere(r * 1.005, Mats.plastic(colors[i + 1], 0.3), center, b, 32)
		band.scale = Vector3(0.28, 1, 1)
		band.rotation.y = float(i) * PI / 3.0
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	cs.shape = sh
	cs.position = center
	b.add_child(cs)


static func _pencil(b: Node3D, rng: RandomNumberGenerator) -> void:
	var c: Color = [Color(1.0, 0.8, 0.1), Color(0.2, 0.55, 0.95), Color(0.9, 0.25, 0.3)][rng.randi() % 3]
	var r := 0.9
	var body := MeshGen.cylinder(r, 22.0, Mats.plastic(c, 0.4), Vector3(0, r, 0), b, -1.0, 6)
	body.rotation.z = PI * 0.5
	var tip := MeshGen.cylinder(r, 3.5, wood(Color(1.0, 0.85, 0.7)), Vector3(12.75, r, 0), b, 0.25, 6)
	tip.rotation.z = -PI * 0.5
	var eraser := MeshGen.cylinder(r * 0.95, 2.4, Mats.plastic(Color(1.0, 0.6, 0.7), 0.7), Vector3(-12.2, r, 0), b, -1.0, 12)
	eraser.rotation.z = PI * 0.5
	var band := MeshGen.cylinder(r * 1.02, 1.0, Mats.metal(Color(0.8, 0.8, 0.75)), Vector3(-10.6, r, 0), b, -1.0, 12)
	band.rotation.z = PI * 0.5
	cyl_collider(b, r, 26.0, Vector3(0, r, 0), Vector3(0, 0, PI * 0.5))


static func _lamp(b: Node3D) -> void:
	var m := Mats.plastic(Color(0.25, 0.6, 0.95), 0.3)
	MeshGen.cylinder(5.0, 1.6, m, Vector3(0, 0.8, 0), b, 4.6, 24)
	cyl_collider(b, 5.0, 1.6, Vector3(0, 0.8, 0))
	var arm1 := MeshGen.cylinder(0.6, 18.0, m, Vector3(0, 9.6, -2.5), b, -1.0, 10)
	arm1.rotation.x = -0.28
	var arm2 := MeshGen.cylinder(0.6, 14.0, m, Vector3(0, 21, 1.5), b, -1.0, 10)
	arm2.rotation.x = 0.9
	var head := MeshGen.cylinder(2.0, 6.0, m, Vector3(0, 24.5, 7.5), b, 4.5, 20)
	head.rotation.x = 2.2
	var bulb := MeshGen.sphere(1.8, Mats.emissive(Color(1.0, 0.92, 0.7), 4.0), Vector3(0, 22.6, 9.0), b, 12)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := SpotLight3D.new()
	light.position = Vector3(0, 23, 8.5)
	light.rotation.x = -1.4
	light.light_color = Color(1.0, 0.85, 0.6)
	light.light_energy = 6.0
	light.spot_range = 42.0
	light.spot_angle = 40.0
	light.shadow_enabled = Settings.quality >= 1
	light.light_volumetric_fog_energy = 0.25
	b.add_child(light)


static func _cup(b: Node3D, rng: RandomNumberGenerator) -> void:
	var m := Mats.plastic(Color(0.95, 0.45, 0.6), 0.35)
	MeshGen.cylinder(3.2, 9.0, m, Vector3(0, 4.5, 0), b, 3.6, 24)
	cyl_collider(b, 3.4, 9.0, Vector3(0, 4.5, 0))
	for i in 4:
		var c: Color = [Color(1.0, 0.8, 0.1), Color(0.2, 0.55, 0.95), Color(0.3, 0.75, 0.35), Color(0.9, 0.25, 0.3)][i]
		var p := MeshGen.cylinder(0.55, 16.0, Mats.plastic(c, 0.4), Vector3(rng.randf_range(-1.5, 1.5), 11, rng.randf_range(-1.5, 1.5)), b, -1.0, 6)
		p.rotation = Vector3(rng.randf_range(-0.2, 0.2), 0, rng.randf_range(-0.2, 0.2))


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
		var c: Color = BLOCK_COLORS[rng.randi() % BLOCK_COLORS.size()]
		var blk := make_prop("wood", 300.0, c)
		blk.position = Vector3(cell.x * s, cell.y * s + s * 0.5 + 0.01, cell.z * s)
		solid(blk, Vector3(s, s, s) * 0.98, Vector3.ZERO, wood(c), s * 0.08)
		b.add_child(blk)
	for cell in [Vector3(-2, 2, -2), Vector3(2, 2, -2), Vector3(-2, 2, 2), Vector3(2, 2, 2)]:
		var roof := make_prop("plastic", 80.0, Color(0.9, 0.25, 0.25))
		roof.position = Vector3(cell.x * s, cell.y * s + s * 0.45 + 0.02, cell.z * s)
		var cone := MeshGen.cylinder(s * 0.55, s * 0.9, Mats.plastic(Color(0.9, 0.25, 0.25), 0.4), Vector3.ZERO, roof, 0.05, 4)
		cone.rotation.y = PI * 0.25
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = s * 0.45
		sh.height = s * 0.9
		cs.shape = sh
		roof.add_child(cs)
		b.add_child(roof)