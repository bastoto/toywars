class_name BookProp
extends PhysicsProp
## A book that falls open. At rest it is a cheap static mesh (cover box + page block). When it is
## knocked loose it swaps to a hinged rig: spine, two covers (each carrying half the page block) and
## a few loose sheets, all hinged at the spine. Every leaf is a 1-DOF hinge driven by:
##   gravity and inertia felt in the book's frame (g - a, plus centrifugal from its spin),
##   air drag on the leaf (so covers flap and sheets flutter while it tumbles),
##   a weak binding spring, damping, hinge limits (sheets stay between the covers)
##   and the floor (leaves can't sink through it).
## So a book flips open in flight and lands open or closed depending on how it hits the floor.
## Only moving books simulate; at rest they freeze (and go back to the static mesh when shut).
## Clients derive the same motion from the replicated transforms (no extra network traffic).
##
## Canonical book frame (`frame`, in prop space): origin at the spine centre, +X spine -> fore-edge
## (book_w), +Y along the spine (book_h), +Z through the thickness (front cover at +book_t/2).
##
## Interaction (src/interact/objects/book.gd): drive_open() poses the leaves (covers flat, pages
## fanned, flipping through) and holds them while the book is open; the hinge simulation resumes when
## it is closed again.
##
## Collision follows what is drawn (docs/PHYSICS.md): one box while the book is shut or tumbling, and a slab
## per cover (with its half of the pages) while it lies open, laid open by a toy or fallen open and at
## rest. A toy stands on the open pages; it does not wade through them. A book that comes to rest open
## against anything else (in a pile, against furniture) shuts instead: its covers would lie inside its
## neighbours, and slabs appearing there kept a whole pile awake and pushing.

var book_w := 10.0
var book_h := 10.0
var book_t := 2.0
var frame := Transform3D()
var design := 0                        ## cover design (ArtRegions.B cover_N / spine_N)
var cover_mat: Material
var page_mat: Material

const COVER_T := 0.22
const G := 26.0
const OPEN_MAX := PI + 0.12

var _rig: Node3D
var _leaves: Array[Node3D] = []        ## 0 back cover, 1 front cover, 2.. sheets
var _ang := PackedFloat32Array()        ## signed leaf angle: + opens toward the front cover side
var _vel := PackedFloat32Array()
var _static: Array[MeshInstance3D] = []
var _active := false
var _shown := false
var _rest_t := 0.0
var _prev_xf := Transform3D()
var _have_prev := false
var _v := Vector3.ZERO
var _w := Vector3.ZERO
var _a := Vector3.ZERO
var _floor_y := -1.0e9
var _floor_t := 0.0
var _t := 0.0
var _seed := 0.0
var _driven := false                   ## leaves posed by drive_open (no hinge simulation)
var _drive_tween: Tween
var _swap_t := 0.0                     ## time left before a collider swap may be followed by a new tumble
var _box: CollisionShape3D             ## the closed book: the only collider while it is shut
var _slabs: Array[CollisionShape3D] = []   ## open: one slab per cover (made the first time a book lies open)
var _open_col := false


## Called by the prop catalogue after the static meshes are added.
func setup_book(w: float, h: float, t: float, p_frame: Transform3D, p_design := 0) -> BookProp:
	book_w = w
	book_h = h
	book_t = t
	frame = p_frame
	design = p_design
	return self


func _ready() -> void:
	super._ready()
	_seed = randf() * 100.0
	for c in get_children():
		if c is MeshInstance3D:
			_static.append(c)
		elif c is CollisionShape3D and _box == null:
			_box = c
	if cover_mat == null and _static.size() > 0:
		cover_mat = _static[0].material_override
	if page_mat == null and _static.size() > 1:
		page_mat = _static[1].material_override
	if page_mat == null:
		page_mat = Mats.books() # page blocks and sheets are printed from the same book atlas


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if editor_mode or broken or delta <= 0.0 or _driven:
		return
	if not _active and Game.is_authority() and sleeping:
		return
	var xf := global_transform
	if not _have_prev:
		_prev_xf = xf
		_have_prev = true
	if not _active and not Game.is_authority():
		# client: cheap test before any maths (most books never move)
		if xf.origin.distance_squared_to(_prev_xf.origin) < 0.000001 and xf.basis.is_equal_approx(_prev_xf.basis):
			return
	# body motion: exact on the server, from the (interpolated) transforms on clients
	var v: Vector3
	var w: Vector3
	if Game.is_authority():
		v = linear_velocity
		w = angular_velocity
	else:
		v = (xf.origin - _prev_xf.origin) / delta
		var dq := xf.basis.get_rotation_quaternion() * _prev_xf.basis.get_rotation_quaternion().inverse()
		w = dq.get_axis() * dq.get_angle() / delta if dq.get_angle() > 0.0001 else Vector3.ZERO
		v = _v.lerp(v, 0.5)
		w = _w.lerp(w, 0.5)
	_prev_xf = xf
	var acc := (v - _v) / delta
	_a = _a.lerp(acc.limit_length(300.0), 1.0 - exp(-25.0 * delta))
	_v = v
	_w = w
	var moving := v.length() > 1.2 or w.length() > 1.2
	_swap_t = maxf(_swap_t - delta, 0.0)
	if not _active:
		if not moving or _swap_t > 0.0:
			return   # (just after a collider swap: a nudge from the solver is not a new tumble)
		_activate()
	_t += delta
	_rest_t = 0.0 if moving else _rest_t + delta
	_simulate(delta)
	# settle: freeze when the body is at rest and every leaf has stopped (staggered by prop id: a whole shelf
	# blasted at once comes to rest at once, and every book deciding on the same tick cost 60-80 ms)
	if _rest_t > 1.0 and (Engine.get_physics_frames() + prop_id) % 6 == 0:
		var still := true
		for i in _vel.size():
			if absf(_vel[i]) > 0.06:
				still = false
				break
		if still:
			_active = false
			if sleeping and Game.is_authority():
				set_physics_process(false) # perf: asleep and settled (see PhysicsProp._on_sleep_state)
			var shut := true
			for i in _ang.size():
				if absf(_ang[i]) > 0.04:
					shut = false
					break
			if shut:
				_show_rig(false)
				_set_open_collider(false)
			elif not _open_col:
				_fit_slabs(_ang)
				if _leaves_fit():
					_set_open_collider(true)   # it came to rest open, on its own: solid where the covers lie
				else:
					drive_open(false)          # in a pile or against something: it shuts (drawn = simulated)


## Shot to pieces while it still holds an item (story key item, collectible): the item drops out where
## the book was, ready to take (otherwise breaking it would destroy the item: ch1 button eye soft-lock).
## Runs on every peer (contents are synced), so each one shows the same "<book>.item" pickup.
func shatter_local() -> void:
	super.shatter_local()
	var bi := get_node_or_null("BookInteract")
	if bi == null or get_parent() == null:
		return
	var cid := str(bi.get("id"))
	var item := Interact.get_contents(cid)
	if item == "":
		return
	var at := global_transform * _local_aabb().get_center()
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 80.0)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at = (hit.position as Vector3) + Vector3.UP * 0.3
	if Game.is_authority():
		Interact.item_revealed.emit(cid, item) # the story hands items over on reveal (as when opened)
	var it: Node3D = load("res://src/interact/interact_item.gd").make(cid, item)
	get_parent().add_child(it)
	it.global_position = at


func _can_idle() -> bool:
	return not _active


## Opens (covers out flat to both sides, pages fanned, the sheets flipping through one after another) or
## closes the book on its spine. Cosmetic: every peer calls it from the book's interact state.
func drive_open(open: bool, instant := false) -> void:
	if _rig == null:
		_build_rig()
	_show_rig(true)
	_active = false
	_driven = true
	if _drive_tween:
		_drive_tween.kill()
	var n := _leaves.size()
	var start := _ang.duplicate()
	var target := PackedFloat32Array()
	target.resize(n)
	if open:
		target[0] = -(PI * 0.5 - 0.07)
		target[1] = PI * 0.5 - 0.07
		# the pages settle almost flat on both sides (a slight fan), clear of the middle
		for i in range(2, n):
			var k := i - 2
			target[i] = (1.0 if k % 2 == 1 else -1.0) * (PI * 0.5 - 0.16 - 0.1 * (k / 2))
		_fit_slabs(target)   # solid where the covers will lie, from the start
	_set_open_collider(open)
	if instant:
		_ang = target
		_vel.fill(0.0)
		_pose_leaves()
		if not open:
			_driven = false
			_show_rig(false)
		return
	var dur := 1.1 if open else 0.45
	_drive_tween = create_tween()
	_drive_tween.tween_method(func(k: float) -> void:
		for i in n:
			var a := start[i]
			var b := target[i]
			var u := k
			if open and i >= 2:
				# pages flip one after another: from the back cover's side over to their place
				var d := 0.25 + 0.18 * (i - 2)
				u = clampf((k * dur - d) / 0.4, 0.0, 1.0)
				a = target[0] + 0.05
			elif open:
				u = clampf(k * dur / 0.45, 0.0, 1.0)
			_ang[i] = lerpf(a, b, 1.0 - pow(1.0 - u, 3.0))
		_pose_leaves(), 0.0, 1.0, dur)
	if not open:
		_drive_tween.tween_callback(func() -> void:
			_driven = false
			_vel.fill(0.0)
			_show_rig(false))


func _pose_leaves() -> void:
	for i in _leaves.size():
		_leaves[i].rotation = Vector3(0.0, -_ang[i], 0.0)


func _activate() -> void:
	_active = true
	_rest_t = 0.0
	if _rig == null:
		_build_rig()
	_show_rig(true)
	_set_open_collider(false)   # tumbling: one box (the covers flap, the body is the shut book)


## Places the two cover slabs for the given leaf angles (prop space, through the book frame).
func _fit_slabs(angles: PackedFloat32Array) -> void:
	if angles.size() < 2:
		return
	if _slabs.is_empty():
		for i in 2:
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(book_w, book_h, maxf(book_t * 0.5, 0.2))
			cs.shape = sh
			cs.disabled = true
			if is_inside_tree() and not is_node_ready():
				add_child.call_deferred(cs)   # (a rebuilt room restores an open book while its nodes get ready)
			else:
				add_child(cs)
			_slabs.append(cs)
	var page_t := maxf(book_t * 0.5 - COVER_T, 0.05)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		# the leaf: hinged on the spine at +-(half thickness), turned by its angle; the slab is the cover
		# plus its half of the page block, which sits on the inner side of the cover
		var leaf := Transform3D(Basis(Vector3.UP, -angles[i]), Vector3(0.0, 0.0, side * (book_t * 0.5 - COVER_T * 0.5)))
		_slabs[i].transform = frame * leaf * Transform3D(Basis.IDENTITY, Vector3(book_w * 0.5, 0.0, -side * page_t * 0.5))


## Whether the open covers can become solid where they lie (after _fit_slabs): nothing else is there, and
## nothing rests on the shut book. Tested a little above the ground it lies on, a hair smaller.
func _leaves_fit() -> bool:
	if not is_inside_tree() or _slabs.is_empty():
		return false
	var cb := _closed_box()
	if cb == null:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.exclude = [get_rid()]
	q.collision_mask = Layers.WORLD | Layers.PROPS
	for cs in _slabs:
		q.shape = cs.shape
		var xf := global_transform * cs.transform
		xf.origin += Vector3.UP * 0.2
		q.transform = xf.scaled_local(Vector3.ONE * 0.94)
		if not space.intersect_shape(q, 1).is_empty():
			return false
	# something lying on the shut book (the cover could not really have swung open under it)
	q.collision_mask = Layers.PROPS
	q.shape = cb.shape
	var bxf := global_transform * cb.transform
	bxf.origin += Vector3.UP * 0.25
	q.transform = bxf
	return space.intersect_shape(q, 1).is_empty()


func _closed_box() -> CollisionShape3D:
	if _box == null:
		for c in get_children():
			if c is CollisionShape3D and not _slabs.has(c):
				_box = c
				break
	return _box


## One box (shut) or the two cover slabs (open). Deferred: this may run while the physics server reports.
func _set_open_collider(on: bool) -> void:
	if on == _open_col or _closed_box() == null or (on and _slabs.is_empty()):
		return
	_open_col = on
	_swap_t = 0.5
	if not on and Game.is_authority() and is_inside_tree() and is_node_ready() and not freeze:
		wake_overlapping(_slabs)   # what lay on the open pages must not stay hanging in the air
	_box.set_deferred("disabled", on)
	for cs in _slabs:
		cs.set_deferred("disabled", not on)


func _show_rig(on: bool) -> void:
	_shown = on
	if _rig:
		_rig.visible = on
	for m in _static:
		m.visible = not on


func _build_rig() -> void:
	_rig = Node3D.new()
	_rig.transform = frame
	if is_inside_tree() and not is_node_ready():
		add_child.call_deferred(_rig)   # (house lane: a room added in one go restores an open book while its nodes are still getting ready)
	else:
		add_child(_rig)
	var ct := COVER_T
	var page_t := maxf(book_t * 0.5 - ct, 0.05)
	var pw := book_w - 0.35
	var ph := book_h - 0.45
	# printed faces from the book atlas: [+X, -X, +Y, -Y, +Z, -Z] (canonical frame)
	var art := Mats.books()
	var plain := PropCatalog.book_plain(design)
	var cover_r: Rect2 = ArtRegions.B["cover_%d" % design]
	var edge_h: Rect2 = ArtRegions.B["pages"]
	var edge_v: Rect2 = ArtRegions.B["pages_v"]
	var page_r: Rect2 = ArtRegions.B["page"]
	# spine (title on its outer -X face)
	MeshGen.inst(MeshGen.uv_box(Vector3(ct, book_h, book_t), 0.08, [plain, ArtRegions.B["spine_%d" % design], plain, plain, plain, plain]), art, Vector3(ct * 0.5, 0, 0), _rig)
	# covers, each carrying half of the page block (front art outside, a printed page inside)
	for side in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(0, 0, side * (book_t * 0.5 - ct * 0.5))
		_rig.add_child(leaf)
		var cf := [plain, plain, plain, plain, cover_r if side > 0.0 else page_r, page_r if side > 0.0 else plain]
		MeshGen.inst(MeshGen.uv_box(Vector3(book_w, book_h, ct), 0.08, cf), art, Vector3(book_w * 0.5, 0, 0), leaf)
		MeshGen.inst(MeshGen.uv_box(Vector3(pw, ph, page_t), 0.06, [edge_v, edge_v, edge_h, edge_h, page_r, page_r]), art, Vector3(pw * 0.5 + 0.12, 0, -side * (ct * 0.5 + page_t * 0.5)), leaf)
		_leaves.append(leaf)
	# loose sheets fanning from the spine
	var sheets := 3 if Settings.quality >= 1 else 1
	for k in sheets:
		var leaf := Node3D.new()
		leaf.position = Vector3(ct, 0, (float(k) - (sheets - 1) * 0.5) * 0.05)
		_rig.add_child(leaf)
		var sheet := MeshGen.inst(MeshGen.uv_box(Vector3(pw - 0.1, ph - 0.1, 0.05), 0.02, [edge_v, edge_v, edge_h, edge_h, page_r, page_r]), art, Vector3((pw - 0.1) * 0.5, 0, 0), leaf)
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_leaves.append(leaf)
	_ang.resize(_leaves.size())
	_ang.fill(0.0)
	_vel.resize(_leaves.size())
	_vel.fill(0.0)


func _simulate(delta: float) -> void:
	var steps := 2
	var h := delta / steps
	var bw := global_basis * frame.basis
	var origin := global_transform * frame.origin
	var gdir := Vector3.DOWN * G
	# floor under the book (a ray now and then while it moves)
	_floor_t -= delta
	if _floor_t <= 0.0:
		_floor_t = 0.1
		var q := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 2.0, origin + Vector3.DOWN * 40.0, Layers.SOLID, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		_floor_y = (hit.position as Vector3).y if not hit.is_empty() else -1.0e9
	var airspeed := _v.length()
	var n := _leaves.size()
	var center := origin + bw * Vector3(book_w * 0.5, 0.0, 0.0)   # roughly the centre of mass
	for s in steps:
		for i in n:
			var psi := _ang[i]
			var d := Vector3(cos(psi), 0.0, sin(psi))
			var tan := Vector3(-sin(psi), 0.0, cos(psi))
			var tw := bw * tan
			var leaf_com := origin + bw * (_leaves[i].position + d * book_w * 0.5)
			var r := leaf_com - center
			var is_sheet := i >= 2
			# gravity + inertia + centrifugal (from the book's spin about its centre), felt by the leaf
			var felt := gdir - _a - _w.cross(_w.cross(r))
			var acc := 1.5 / book_w * felt.dot(tw)
			# air drag on the plate (light sheets feel it far more than covers)
			var v_air := -(_v + _w.cross(r)) - tw * _vel[i] * book_w * 0.5
			var vn := v_air.dot(tw)
			acc += (1.8 if is_sheet else 0.3) * vn * absf(vn) / book_w
			# loose binding spring + damping
			acc += -(0.8 if not is_sheet else 0.6) * psi - (1.2 if not is_sheet else 2.0) * _vel[i]
			if is_sheet:
				acc += AnimMath.noise1(_t * 7.0, _seed + i * 3.1) * airspeed * 1.4 # flutter
			_vel[i] += acc * h
			_ang[i] += _vel[i] * h
		_limits()
		_ground(bw, origin)
	for i in n:
		_leaves[i].rotation = Vector3(0.0, -_ang[i], 0.0)


## Hinge limits: covers open up to ~190 degrees each way, sheets stay between the covers.
func _limits() -> void:
	# back cover: [-OPEN_MAX, 0]; front cover: [0, OPEN_MAX]
	if _ang[0] > 0.0:
		_ang[0] = 0.0
		_vel[0] = -_vel[0] * 0.2 if _vel[0] > 0.0 else _vel[0]
	elif _ang[0] < -OPEN_MAX:
		_ang[0] = -OPEN_MAX
		_vel[0] = maxf(_vel[0], 0.0) * 0.2
	if _ang[1] < 0.0:
		_ang[1] = 0.0
		_vel[1] = -_vel[1] * 0.2 if _vel[1] < 0.0 else _vel[1]
	elif _ang[1] > OPEN_MAX:
		_ang[1] = OPEN_MAX
		_vel[1] = minf(_vel[1], 0.0) * 0.2
	var lo := _ang[0] + 0.03
	var hi := _ang[1] - 0.03
	for i in range(2, _ang.size()):
		if hi <= lo:
			_ang[i] = (_ang[0] + _ang[1]) * 0.5
			_vel[i] = (_vel[0] + _vel[1]) * 0.5
		elif _ang[i] < lo:
			_ang[i] = lo
			_vel[i] = maxf(_vel[i], _vel[0])
		elif _ang[i] > hi:
			_ang[i] = hi
			_vel[i] = minf(_vel[i], _vel[1])


## Leaves can't swing through the floor: a Newton step pulls the lowest free corner back up.
func _ground(bw: Basis, origin: Vector3) -> void:
	if _floor_y < -1.0e8:
		return
	for i in _ang.size():
		var psi := _ang[i]
		var d := Vector3(cos(psi), 0.0, sin(psi))
		var hinge := origin + bw * _leaves[i].position
		var tip := hinge + bw * (d * book_w)
		var y := minf((tip + bw.y * book_h * 0.5).y, (tip - bw.y * book_h * 0.5).y)
		var floor_y := _floor_y + 0.06
		if y < floor_y:
			var dy := (bw * Vector3(-sin(psi), 0.0, cos(psi)) * book_w).y
			if absf(dy) > 0.05:
				_ang[i] += clampf((floor_y - y) / dy, -0.3, 0.3)
			_vel[i] *= -0.15
