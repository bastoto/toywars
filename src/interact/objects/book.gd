class_name BookInteract
extends Interactable
## A book on a shelf (living_room.book_<n>; later bedroom.book_<n>): pull it and it slides out of the shelf,
## tips forward and drops in front of it (it is a real physics book); open it where it lies and it is laid open
## on its spine, the covers fall out flat and the pages flip through, showing what was hidden inside (a container).
## Funny: an empty book puffs a cloud of old dust, and a paper moth flutters out.
## State: {pulled: bool, open: bool, xf: [12 floats] while open (the laid-open pose, for clients),
##         lx: [12 floats] where the pulled book last came to rest (rebuilt rooms and saves put it back there)}.
##
## Physics (docs/PHYSICS.md): the slide out is a scripted move through PhysicsProp.begin_scripted (the book
## touches nothing: its neighbours and the shelf stay put), it is let go only once it is clear of everything
## solid, with a small tip-over speed, and from there the solver does the rest. Never move the book as a
## frozen KINEMATIC body: that swept through its neighbours and fired them across the room.

const SLIDE_TIME := 0.4            ## seconds to draw the book out of the shelf
const TIP_OUT := 2.0               ## units/s outward when it is let go (it lands within a book's height of the shelf)
const TIP_SPIN := 1.3              ## rad/s, top first

var book: BookProp
var _moth_tween: Tween
var _home := Transform3D()         ## the book's place in the shelf (in its parent's space)
var _thud := false                 ## a pulled book is falling: its first landing makes the thud


static func build(b: BookProp, lid: String) -> BookInteract:
	var bi := BookInteract.new()
	bi.book = b
	bi.local_id = lid
	bi.label = "Book"
	bi.name = "BookInteract"
	bi.phrases = {"pull": "Pull the book", "open": "Open the book", "close": "Close the book"}
	bi.container = true
	bi.reach = 6.0
	bi.target_radius = maxf(b.book_t * 0.6, 1.2)
	bi.priority = 0.2
	b.add_child(bi)
	bi._setup()
	return bi


func default_state() -> Dictionary:
	return {"pulled": false, "open": false}


func primary_verb() -> String:
	if bool(state.get("open", false)):
		return "close"
	return "open" if bool(state.get("pulled", false)) else "pull"


## In the shelf: the bottom of the spine (what a 5 cm soldier can grab). Out: the middle of the book.
func focus_global() -> Vector3:
	if not bool(state.get("pulled", false)):
		return book.global_transform * (book.frame * Vector3(0.0, -book.book_h * 0.3, 0.0))
	return book.global_transform * (book.frame * Vector3(book.book_w * 0.5, 0.0, 0.0))


## Out of the shelf a book lies or leans anywhere: what counts is being next to it (a tall leaning book's
## middle is high above a soldier).
func distance_to_actor(actor: Pawn) -> float:
	var c := focus_global()
	var a := actor.global_position + Vector3.UP * 0.9
	if not bool(state.get("pulled", false)):
		return a.distance_to(c)
	var dy := maxf(absf(c.y - a.y) - book.book_h * 0.5, 0.0)
	return Vector2(c.x - a.x, c.z - a.z).length() + dy


func perform(verb: String, actor: Pawn) -> bool:
	match verb:
		"pull":
			if _in_shelf():
				_pull_out(actor)
				Interact.set_state(id, {"pulled": true, "lx": []})   # (lx: set when it comes to rest)
			else:
				# already out (knocked off the shelf, or the story reset it where it lay): it is pulled, as it lies
				Interact.set_state(id, {"pulled": true, "lx": _pack(book.global_transform)})
		"open":
			var xf := _laid_open(actor)
			Interact.set_state(id, {"pulled": true, "open": true, "xf": _pack(xf)})
		"close":
			Interact.set_state(id, {"open": false, "xf": []})
		_:
			return false
	return true


## Whether the book still stands in its place on the shelf.
func _in_shelf() -> bool:
	var xf := book.transform
	return xf.origin.distance_to(_home.origin) < 0.4 and xf.basis.y.dot(_home.basis.y) > 0.98 and xf.basis.x.dot(_home.basis.x) > 0.98


## Server: draws the book straight out of the shelf between its neighbours (a scripted move: it touches
## nothing), and lets it go as soon as it is clear of everything solid. It tips forward, top first, and drops
## in front of the shelf as a real body: onto the floor, the books already lying there, or the puller's head.
func _pull_out(_actor: Pawn = null) -> void:
	var fb := book.global_basis * book.frame.basis
	var out := -fb.x
	out.y = 0.0
	out = out.normalized()
	var start := book.global_transform
	var slid := start
	slid.origin += out * _clear_distance(start, out)
	Sfx.play_at("book_slide", start * (book.frame * Vector3(0, book.book_h * 0.42, 0)), 0.0)
	book.set("_crush_cd", 3.0) # a book pulled onto yourself is a gag, not damage
	book.begin_scripted()
	_thud = true
	var t := book.create_tween()
	t.tween_property(book, "global_transform", slid, SLIDE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func() -> void:
		book.end_scripted(out * TIP_OUT, Vector3.UP.cross(out).normalized() * TIP_SPIN))


## How far the book must slide along `out` before it touches nothing solid any more: the shelf's boards and
## sides, its neighbours, whatever stands in front. (Pawns do not count: the book lands on them.)
func _clear_distance(start: Transform3D, out: Vector3) -> float:
	var cs: CollisionShape3D = null
	for c in book.get_children():
		if c is CollisionShape3D and not (c as CollisionShape3D).disabled and (c as CollisionShape3D).shape is BoxShape3D:
			cs = c
			break
	if cs == null or not book.is_inside_tree():
		return book.book_w + 1.5
	var box := BoxShape3D.new()
	# a hair smaller than the book (brushing a neighbour is not "blocked") and tested a little lower than it
	# stands: the board it rests on counts, so "clear" means its back end has left the shelf
	box.size = ((cs.shape as BoxShape3D).size - Vector3.ONE * 0.12).max(Vector3.ONE * 0.1)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.WORLD | Layers.PROPS
	q.exclude = [book.get_rid()]
	var space := book.get_world_3d().direct_space_state
	var d := book.book_w * 0.6
	while d <= book.book_w + 10.0:
		q.transform = Transform3D(start.basis, start.origin + out * d + Vector3.DOWN * 0.25) * cs.transform
		if space.intersect_shape(q, 1).is_empty():
			return d + 0.25
		d += 0.5
	return book.book_w + 1.5   # walled in: let it go just outside the shelf, the solver sorts it out


## Where a pulled book lies when nobody saw it land (the room left memory while it fell): flat on its back
## cover on the floor in front of its place in the shelf.
func _fallback_rest() -> Transform3D:
	var fb := book.global_basis * book.frame.basis
	var out := -fb.x
	out.y = 0.0
	out = out.normalized()
	var wy := out
	var wz := Vector3.UP
	var g := Basis(wy.cross(wz), wy, wz) * book.frame.basis.inverse()
	var c := book.global_transform * book.frame.origin + out * (book.book_w + book.book_h * 0.5 + 0.6)
	var floor_y := 0.0
	if book.is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 2.0, c + Vector3.DOWN * 80.0, Layers.WORLD)
		var hit := book.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			floor_y = (hit.position as Vector3).y
	var land := Transform3D(g, Vector3.ZERO)
	var cw := land * (book.frame * Vector3(book.book_w * 0.5, 0, 0))
	land.origin = Vector3(c.x, floor_y + book.book_t * 0.5 + 0.02, c.z) - cw
	return land


## Server: the falling book hits something for the first time: the thud.
func _on_book_hit(body: Node) -> void:
	if not _thud or body is Pawn:
		return
	_thud = false
	Sfx.play_at("book_thud", book.global_position, 0.0)
	InteractFx.dust(book.global_position, Color(0.8, 0.74, 0.62), 6, 0.8)


## Server: a pulled book came to rest: remember where (rebuilt rooms and saves put it back there).
func _on_book_sleep() -> void:
	if not Game.is_authority() or not is_instance_valid(book) or not book.is_inside_tree() or not book.sleeping or book.freeze:
		return
	if not bool(state.get("pulled", false)) or bool(state.get("open", false)):
		return
	_thud = false
	var xf := book.global_transform
	var lxa: Array = state.get("lx", [])
	if lxa.size() == 12:
		var was := _unpack(lxa)
		if was.origin.distance_to(xf.origin) < 0.05 and was.basis.y.dot(xf.basis.y) > 0.999 and was.basis.x.dot(xf.basis.x) > 0.999:
			return
	Interact.set_state.call_deferred(id, {"lx": _pack(xf)})   # (deferred: this runs while the physics server reports)


## The open pose: spine down on the floor under the book, fore-edges up, the spine across the actor's view
## (so the pages face them).
func _laid_open(actor: Pawn) -> Transform3D:
	var c := focus_global()
	var floor_y := c.y - book.book_w
	var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 0.5, c + Vector3.DOWN * 60.0, Layers.WORLD)
	var hit := book.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		floor_y = (hit.position as Vector3).y
	var side := Vector3.RIGHT
	if actor:
		var to := Vector3(c.x - actor.global_position.x, 0, c.z - actor.global_position.z)
		if to.length() > 0.1:
			side = to.normalized().cross(Vector3.UP).normalized()
	# world basis of the book frame: X (spine -> fore-edge) up, Y (along the spine) = side
	var wx := Vector3.UP
	var wy := side
	var wz := wx.cross(wy).normalized()
	var w := Basis(wx, wy, wz)
	var g := w * book.frame.basis.inverse()
	c = _free_spot(c, floor_y, side, wz)
	var spine := Vector3(c.x, floor_y + BookProp.COVER_T * 0.5 + 0.02, c.z)
	return Transform3D(g, spine - g * book.frame.origin)


## Where the open book fits on the floor: under where it lies if nothing is there, else the nearest clear
## spot around (a toy drags it clear of the pile to open it). Laid open inside other things, it pushed them.
func _free_spot(c: Vector3, floor_y: float, side: Vector3, across: Vector3) -> Vector3:
	if not book.is_inside_tree():
		return c
	var box := BoxShape3D.new()
	box.size = Vector3(book.book_h, maxf(book.book_t * 0.5, 0.4), book.book_w * 2.0)   # x along the spine, z across the open covers
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.collision_mask = Layers.WORLD | Layers.PROPS   # (not pawns: a toy standing there is lifted onto the pages)
	q.exclude = [book.get_rid()]
	var basis := Basis(side, Vector3.UP, across)
	var space := book.get_world_3d().direct_space_state
	var fq := PhysicsRayQueryParameters3D.new()
	fq.collision_mask = Layers.WORLD
	for ring: float in [0.0, 5.0, 10.0, 15.0]:
		for k in (1 if ring == 0.0 else 8):
			var a := TAU * float(k) / 8.0
			var at := c + Vector3(cos(a), 0, sin(a)) * ring
			# the same floor there (not across a ledge, not through a wall)
			fq.from = Vector3(at.x, floor_y + 1.5, at.z)
			fq.to = Vector3(at.x, floor_y - 0.5, at.z)
			var fh := space.intersect_ray(fq)
			if fh.is_empty() or absf((fh.position as Vector3).y - floor_y) > 0.3:
				continue
			q.transform = Transform3D(basis, Vector3(at.x, floor_y + 0.35 + box.size.y * 0.5, at.z))
			if space.intersect_shape(q, 1).is_empty():
				return at
	return c


static func _pack(xf: Transform3D) -> Array:
	var b := xf.basis
	return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, xf.origin.x, xf.origin.y, xf.origin.z]


static func _unpack(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	target_radius = maxf(book.book_t * 0.6, 1.2) if not bool(s.get("pulled", false)) else maxf(book.book_h * 0.35, 2.0)
	hold_time = 0.0 if bool(s.get("pulled", false)) else 0.45 # pulling a book out of a tight shelf: hold
	var open := bool(s.get("open", false))
	var was := bool(old.get("open", false))
	var xfa: Array = s.get("xf", [])
	var lxa: Array = s.get("lx", [])
	if bool(s.get("pulled", false)) and not bool(old.get("pulled", false)):
		if lxa.size() == 12:
			if not Game.is_authority():
				book.net_set(_unpack(lxa))  # clients: where the server's book lies
			elif instant:
				book.place_at_rest(_unpack(lxa))  # rebuilt room / loaded save: the book is where it came to rest
		elif instant and Game.is_authority() and not open and _in_shelf():
			book.place_at_rest(_fallback_rest())  # (saved while it was still falling)
	if open and xfa.size() == 12:
		var xf := _unpack(xfa)
		if Game.is_authority():
			book.hold_at(xf)   # frozen in the pose, still solid (a STATIC freeze: it jumps there, it does not sweep)
		else:
			book.net_set(xf)
	elif not open and was and Game.is_authority():
		book.release_hold()
	if instant or not is_inside_tree():
		if open:
			book.drive_open(true, true)
		return
	if open and not was:
		book.drive_open(true)
		var at := focus_global()
		InteractFx.sound("book_open", at)
		get_tree().create_timer(0.45).timeout.connect(func() -> void:
			if is_instance_valid(self):
				InteractFx.sound("page_flip", focus_global(), -2.0))
		if Interact.get_contents(id) == "":
			_dusty(at)
	elif was and not open:
		book.drive_open(false)
		InteractFx.sound("book_close", focus_global())


## A sleeping book is drawn from a merged chunk: detach it once so its own mesh can glow.
func _highlight(on: bool) -> void:
	if on and book.has_meta(&"tt_batch"):
		if book.has_meta(&"tt_batch"):
			WorldBatch.prop_moved(book)
	super._highlight(on)


func on_enabled(on: bool) -> void:
	if not on and bool(state.get("open", false)):
		book.drive_open(false, true)


## Funny: an empty book breathes out old dust and a paper moth.
func _dusty(at: Vector3) -> void:
	InteractFx.dust(at + Vector3.UP * 1.5, Color(0.8, 0.74, 0.62), 12, 1.2)
	if DisplayServer.get_name() == "headless":
		return
	var moth := Node3D.new()
	Game.match_node.fx_root.add_child(moth)
	moth.global_position = at + Vector3.UP * 1.0
	var wing := Mats.toy(Color(0.86, 0.8, 0.66), 0.8, "matte")
	for s in [-1.0, 1.0]:
		var w := Node3D.new()
		moth.add_child(w)
		var q := InteractFx.box(Vector3(0.7, 0.04, 0.5), 0.02, wing, Vector3(s * 0.38, 0, 0), w)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fl := moth.create_tween().set_loops(12)
		fl.tween_property(w, "rotation:z", s * 0.9, 0.08)
		fl.tween_property(w, "rotation:z", -s * 0.3, 0.08)
	InteractFx.box(Vector3(0.14, 0.12, 0.5), 0.05, Mats.toy(Color(0.55, 0.45, 0.35), 0.8, "matte"), Vector3.ZERO, moth).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	var t := moth.create_tween()
	t.tween_property(moth, "global_position", at + Vector3.UP * 5.0 + dir * 3.0, 0.9).set_trans(Tween.TRANS_SINE)
	t.tween_property(moth, "global_position", at + Vector3.UP * 9.0 + dir * 9.0 + dir.cross(Vector3.UP) * 3.0, 1.1).set_trans(Tween.TRANS_SINE)
	t.tween_property(moth, "scale", Vector3.ONE * 0.01, 0.3)
	t.tween_callback(moth.queue_free)


func _setup() -> void:
	# the revealed item sits on the pages over the spine (book frame +X is up when it lies open)
	item_anchor = Node3D.new()
	item_anchor.transform = book.frame * Transform3D(Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)), Vector3(book.book_t * 0.5 + 0.2, 0, 0))
	add_child(item_anchor)
	for c in book.get_children():
		if c is MeshInstance3D:
			highlight_meshes.append(c)
	_home = book.transform
	if not book.sleeping_state_changed.is_connected(_on_book_sleep):
		book.sleeping_state_changed.connect(_on_book_sleep)
		book.body_entered.connect(_on_book_hit)
