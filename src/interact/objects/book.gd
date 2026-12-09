class_name BookInteract
extends Interactable
## A book on a shelf (living_room.book_<n>; later bedroom.book_<n>): pull it and it tips out of the shelf
## and falls (it is a real physics book); open it where it lies and it is laid open on its spine, the covers
## fall out flat and the pages flip through, showing what was hidden inside (a container).
## Funny: an empty book puffs a cloud of old dust, and a paper moth flutters out.
## State: {pulled: bool, open: bool, xf: [12 floats] while open (the laid-open pose, for clients)}.

var book: BookProp
var _moth_tween: Tween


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
			var land := _pull_out(actor)
			Interact.set_state(id, {"pulled": true, "lx": _pack(land)})
		"open":
			var xf := _laid_open(actor)
			Interact.set_state(id, {"pulled": true, "open": true, "xf": _pack(xf)})
		"close":
			Interact.set_state(id, {"open": false, "xf": []})
		_:
			return false
	return true


## Server: slide the book out of the shelf, then it topples out and lands flat on its back cover in front
## of the shelf (scripted: neighbours, shelf lips and the puller can't wedge it). Returns where it lands.
func _pull_out(actor: Pawn = null) -> Transform3D:
	var fb := book.global_basis * book.frame.basis
	var out := -fb.x
	out.y = 0.0
	out = out.normalized()
	var start := book.global_transform
	var slid := start
	slid.origin += out * (book.book_w * 0.9) + Vector3.UP * 0.05
	# landing: front cover up, top of the book pointing out, a little further out than its height
	var wy := out
	var wz := Vector3.UP
	var w := Basis(wy.cross(wz), wy, wz)
	var g := w * book.frame.basis.inverse()
	var spine_now := slid * book.frame.origin
	var c := spine_now + out * (book.book_h * 0.5 + 0.6)
	# never onto the puller (or anyone): slide the landing spot along the shelf, away from them
	var side := wy.cross(wz).normalized()
	var clear := book.book_h * 0.5 + book.book_w * 0.5 + 1.5
	for pw in get_tree().get_nodes_in_group("pawns"):
		var p := pw as Pawn
		if p == null or not p.alive or not p.visible:
			continue
		var rel := Vector3(p.global_position.x - c.x, 0, p.global_position.z - c.z)
		if rel.length() < clear:
			var away := -1.0 if rel.dot(side) > 0.0 else 1.0
			c += side * away * (clear - absf(rel.dot(side)) + 1.0)
			break
	var floor_y := 0.0
	var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 2.0, c + Vector3.DOWN * 60.0, Layers.WORLD)
	var hit := book.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		floor_y = (hit.position as Vector3).y
	# frame centre (spine + half the width) sits over c at half the thickness
	var centre_local := book.frame * Vector3(book.book_w * 0.5, 0, 0)
	var land := Transform3D(g, Vector3.ZERO)
	var cw := land * centre_local
	land.origin = Vector3(c.x, floor_y + book.book_t * 0.5 + 0.02, c.z) - cw
	var top := start * (book.frame * Vector3(0, book.book_h * 0.42, 0))
	Sfx.play_at("book_slide", top, 0.0)
	book.set("_crush_cd", 2.5) # a book pulled onto yourself is a gag, not damage
	book.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	book.freeze = true
	if book.has_meta(&"tt_batch"):
		WorldBatch.prop_moved(book)
	var t := book.create_tween()
	t.tween_property(book, "global_transform", slid, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_method(func(k: float) -> void: book.global_transform = slid.interpolate_with(land, k), 0.0, 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		Sfx.play_at("book_thud", land.origin, 0.0)
		InteractFx.dust(land * centre_local, Color(0.8, 0.74, 0.62), 6, 0.8)
		book.freeze = false
		book.sleeping = false)
	return land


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
	var spine := Vector3(c.x, floor_y + BookProp.COVER_T * 0.5 + 0.02, c.z)
	return Transform3D(g, spine - g * book.frame.origin)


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
	if bool(s.get("pulled", false)) and not bool(old.get("pulled", false)) and lxa.size() == 12:
		if not Game.is_authority():
			book.net_set(_unpack(lxa))  # clients glide to where the server's book lands
		elif instant:
			book.global_transform = _unpack(lxa)  # rebuilt room: the book is where it fell
	if open and xfa.size() == 12:
		var xf := _unpack(xfa)
		if Game.is_authority():
			book.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			book.freeze = true
			book.global_transform = xf
			book.linear_velocity = Vector3.ZERO
			book.angular_velocity = Vector3.ZERO
			if book.has_meta(&"tt_batch"):
				WorldBatch.prop_moved(book)
		else:
			book.net_set(xf)
	elif not open and was and Game.is_authority():
		book.freeze = false
		book.sleeping = false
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
