class_name ContactShadows
extends Node3D
## Contact shadows that ground everything on every tier (Low/Switch included), with no extra shader:
## one Decal per receiving surface (the floor, plus furniture tops that things rest on: desk, shelves,
## bed, sill... found automatically) projecting a small occlusion map.
##   - static occluders (walls, furniture feet, static props) are rasterised once from their collision
##     shapes and blurred twice (tight contact line + wide soft halo);
##   - physics props and pawns are stamped on top with pre-blurred brushes every update, sized from their
##     colliders and fading with height (a jumping toy's spot shrinks and fades), so nothing leaves a ghost.
## Mobile renders at most 8 decals per mesh, so per-object blob decals would not scale: one map per surface does.
## Generic: works for any room built by MapBuilder (map data needs nothing). See docs/LIGHTING.md.

const PX := 0.34              ## world units per texel
const MAX_TEX := 480          ## longest texture side
const NEAR_H := 7.0           ## occluders whose bottom is this far above a surface no longer darken it
const STRENGTH := 0.75        ## darkness right under a resting object
const MAX_SUPPORTS := 6
const UPDATE_EVERY := 3       ## physics frames between dynamic updates (20 Hz)
const BRUSH_PX := [2, 3, 4, 6, 8, 11, 15, 20, 27, 36]
const LEVELS := 4
## Low profile (no SSAO on the Mobile renderer): a third, much wider static layer in the same occlusion
## map = ambient occlusion of the surface. Walls and tall furniture shade a soft band around their base,
## and things standing on legs (beds, tables, sofas, chairs) shade what lies under them.
const AO_H := 36.0            ## occluders whose bottom is this far above a surface no longer shade it
const AO_PAD := 32            ## texels of margin around the map (the blur must see the walls behind the edge)
const AO_WALL := 0.62         ## layer alpha under / against an occluder that touches the surface
const AO_BLUR := 5            ## halvings: ~11 units of falloff at 0.34 units per texel

class Receiver:
	var y := 0.0
	var rect := Rect2()       ## xz
	var w := 1
	var h := 1
	var base: Image
	var layer: Image                ## base + every resting prop (rebuilt only when a prop starts / stops moving)
	var img: Image
	var dyn := false                ## had moving stamps in the last update (must be refreshed next time)
	var fresh := false              ## img re-copied from the layer during this update
	var tex: ImageTexture
	var decal: Decal
	var film: MeshInstance3D       ## Mobile renderer: multiply overlay instead of a decal
	var collider_id := 0

var props: Array = []          ## PhysicsProp
var pawn_root: Node
var _room: Node3D
var _size := Vector3.ONE
var _receivers: Array = []
var _bodies := {}               ## instance id -> [local center, local half extents, round]
var _brushes: Array = []        ## [size index][level] -> Image
var _frame := 0
var _ready_done := false
var stamps_last := 0            ## stamps drawn by the last update (scenario log)
var update_us := 0.0            ## smoothed cost of one update (scenario log)
var _mobile := false
var _last_xf := {}               ## prop instance id -> transform at the last update
var _moving := {}                ## prop instance id -> updates since it last moved
var _layer_dirty := true
var _layer_time := -10.0
const SETTLE_UPDATES := 8        ## a prop still for this many updates rejoins the settled layer
## perf (switch lane): pawns that stand still (most toys sleep all match) are stamped into the settled
## layer like resting props instead of live every update: same image, but an update then only redraws
## and re-uploads the surfaces with something actually moving on them.
var _pawn_xf := {}               ## pawn instance id -> [transform at the last update, updates still]
var _settled_pawns := {}         ## pawn instance id -> Pawn (still: belongs in the layer)
var _layer_pawns := {}           ## pawn instance id -> true: stamped in the current layer
static var _film_shader: Shader
## The apartment (src/map/house) streams rooms in while the game runs: their setup bakes one surface per
## physics frame instead of all at once (same result). Off everywhere else.
static var slice_setup := false
var _setting_up := false


## Adds the contact shadows of a built map (MapBuilder.build). `parent` holds Room and Props.
static func create(size: Vector3, parent: Node3D, phys: Array) -> ContactShadows:
	var cs := ContactShadows.new()
	cs.name = "ContactShadows"
	cs._size = size
	cs._room = parent
	cs.props = phys
	parent.add_child(cs)
	return cs


static var _no_dyn := "--contact_nodyn" in OS.get_cmdline_user_args()   ## dev: static contact maps only


func _physics_process(_dt: float) -> void:
	_frame += 1
	if not _ready_done:
		if _frame >= 3 and not _setting_up:   # colliders are in the physics space and props have settled a little
			_setting_up = true
			await _setup()
			_ready_done = true
		return
	if _frame % _update_every() == 0 and not _no_dyn:
		_update()


## perf (switch lane): 20 Hz; 15 Hz on the Low profile with 3-4 split-screen panes (quarter-size views,
## where the main thread is busiest).
func _update_every() -> int:
	var m := Game.match_node
	if Settings.quality == 0 and m != null and is_instance_valid(m) and m.views.size() >= 3:
		return UPDATE_EVERY + 1
	return UPDATE_EVERY


# --- setup ---------------------------------------------------------------------------------------------

func _setup() -> void:
	var t0 := Time.get_ticks_usec()
	_make_brushes()
	_mobile = Settings.is_mobile_renderer()
	if pawn_root == null:
		pawn_root = Game.match_node.pawns_root if Game.match_node != null else _room   # menu diorama: toys under the world
	var floor_rect := Rect2(-_size.x * 0.5, -_size.z * 0.5, _size.x, _size.z)
	var rx := _room.global_transform
	if not rx.is_equal_approx(Transform3D.IDENTITY):
		# a room of the connected apartment (offset / quarter turn): everything here works in world space,
		# so this node draws in world space and the floor rectangle turns with the room
		top_level = true
		global_transform = Transform3D.IDENTITY
		var a := rx * Vector3(floor_rect.position.x, 0, floor_rect.position.y)
		var b := rx * Vector3(floor_rect.end.x, 0, floor_rect.end.y)
		floor_rect = Rect2(Vector2(minf(a.x, b.x), minf(a.z, b.z)), Vector2(absf(a.x - b.x), absf(a.z - b.z)))
	var floor_r := _add_receiver(0.0, floor_rect, 0)
	if _mobile:
		_find_mats()   # the film lies on a surface; rugs / play mats need their own (decals project through them)
	_find_supports()
	# static occluders: every collision shape of static bodies under the room (walls, furniture)
	var shapes: Array = []
	_collect_static(_room, shapes)
	for r in _receivers:
		_bake(r, shapes)
		if slice_setup and is_inside_tree():
			await get_tree().physics_frame
			if not is_inside_tree():
				return
	for p in props:
		if is_instance_valid(p):
			_bodies[(p as Node).get_instance_id()] = _shape_bounds(p)
	_update()
	print("[contact] %d surfaces, %d static shapes, %d props, setup %d ms" % [_receivers.size(), shapes.size(), props.size(), (Time.get_ticks_usec() - t0) / 1000])
	if floor_r == null:
		push_warning("contact shadows: no floor")


func _add_receiver(y: float, rect: Rect2, collider_id: int) -> Receiver:
	var r := Receiver.new()
	r.y = y
	r.rect = rect.grow(1.0)
	r.collider_id = collider_id
	var scale := maxf(r.rect.size.x, r.rect.size.y) / float(MAX_TEX)
	var px := maxf(PX, scale)
	r.w = maxi(8, ceili(r.rect.size.x / px))
	r.h = maxi(8, ceili(r.rect.size.y / px))
	r.base = Image.create(r.w, r.h, false, Image.FORMAT_LA8)
	r.base.fill(Color(0, 0, 0, 0))
	r.layer = r.base.duplicate()
	r.img = r.base.duplicate()
	r.tex = ImageTexture.create_from_image(r.img)
	if _mobile:
		if _film_shader == null:
			_film_shader = load("res://src/map/contact_overlay.gdshader")
		var pm := PlaneMesh.new()
		pm.size = r.rect.size
		var mat := ShaderMaterial.new()
		mat.shader = _film_shader
		mat.set_shader_parameter("occ", r.tex)
		var mi := MeshInstance3D.new()
		mi.name = "ContactFilm%d" % _receivers.size()
		mi.mesh = pm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(r.rect.get_center().x, y + 0.025, r.rect.get_center().y)
		mi.set_meta("no_merge", true)
		add_child(mi)
		r.film = mi
		_receivers.append(r)
		return r
	var d := Decal.new()
	d.name = "Contact%d" % _receivers.size()
	d.texture_albedo = r.tex
	# centred on the surface: full strength there, fading up the first ~1.5 units of whatever stands on it
	d.size = Vector3(r.rect.size.x, 3.2, r.rect.size.y)
	d.position = Vector3(r.rect.get_center().x, y + 0.02, r.rect.get_center().y)
	d.upper_fade = 0.5
	d.lower_fade = 0.05
	d.normal_fade = 0.2
	d.albedo_mix = 1.0
	d.set_meta("tt_keep", true)   # Settings keeps it on even where decals are off (Low)
	add_child(d)
	r.decal = d
	_receivers.append(r)
	return r


## Flat static things lying on the floor (rugs, play mats): their tops become surfaces of their own.
func _find_mats() -> void:
	var shapes: Array = []
	_collect_static(_room, shapes)
	for cs: CollisionShape3D in shapes:
		var pts := _shape_corners(cs)
		var lo := INF
		var hi := -INF
		var rr := Rect2(Vector2(pts[0].x, pts[0].z), Vector2.ZERO)
		for p: Vector3 in pts:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
			rr = rr.expand(Vector2(p.x, p.z))
		if lo > -0.1 and lo < 0.2 and hi > 0.1 and hi < 0.8 and rr.size.x > 6.0 and rr.size.y > 6.0:
			_add_receiver(hi, rr.grow(-1.2), (cs.get_parent() as Object).get_instance_id())   # (grown back by 1)


## Furniture tops that physics props rest on (desk, shelves, bed, window sill...): one receiver each.
func _find_supports() -> void:
	var space := get_world_3d().direct_space_state
	var found := {}
	var things: Array = props.duplicate()
	if pawn_root:
		for c in pawn_root.get_children():
			if c is Pawn:
				things.append(c)
	for p in things:
		if not is_instance_valid(p):
			continue
		var b := _pawn_bounds(p) if p is Pawn else _world_bounds(p, _local_bounds(p))
		if b.bottom < 1.5:
			continue
		var q := PhysicsRayQueryParameters3D.create(Vector3(b.center.x, b.bottom + 0.5, b.center.z), Vector3(b.center.x, b.bottom - 4.0, b.center.z), Layers.WORLD)
		q.exclude = [(p as CollisionObject3D).get_rid()] if p is CollisionObject3D else []
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.85 or not (hit.collider is StaticBody3D):
			continue
		var key := "%d_%d" % [(hit.collider as Object).get_instance_id(), roundi((hit.position as Vector3).y * 4.0)]
		if not found.has(key):
			found[key] = {"y": (hit.position as Vector3).y, "rect": _shape_rect(hit.collider, hit.shape, (hit.position as Vector3).y), "n": 0, "id": (hit.collider as Object).get_instance_id()}
		found[key].n += 1
	var list := found.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.n > b.n)
	for s in list.slice(0, MAX_SUPPORTS):
		var rect: Rect2 = s.rect
		if rect.size.x > 0.5 and rect.size.y > 0.5:
			_add_receiver(float(s.y), rect, int(s.id))


## xz rectangle of the collision shape `shape_idx` of `body` (its top face, roughly).
func _shape_rect(body: Object, shape_idx: int, _y: float) -> Rect2:
	var co := body as CollisionObject3D
	var owner_id := co.shape_find_owner(shape_idx)
	var cs := co.shape_owner_get_owner(owner_id) as CollisionShape3D
	if cs == null:
		return Rect2()
	var pts := _shape_corners(cs)
	var r := Rect2(Vector2(pts[0].x, pts[0].z), Vector2.ZERO)
	for p: Vector3 in pts:
		r = r.expand(Vector2(p.x, p.z))
	return r


func _collect_static(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is CollisionShape3D and c.get_parent() is StaticBody3D and (c as CollisionShape3D).shape:
			out.append(c)
		elif not (c is RigidBody3D) and not (c is Pawn):
			_collect_static(c, out)


## World-space corners of a collision shape's box (box, cylinder, capsule, sphere, convex: their bounds).
func _shape_corners(cs: CollisionShape3D) -> Array:
	var s := cs.shape
	var e := Vector3.ONE
	var c := Vector3.ZERO
	if s is BoxShape3D:
		e = (s as BoxShape3D).size * 0.5
	elif s is CylinderShape3D:
		e = Vector3((s as CylinderShape3D).radius, (s as CylinderShape3D).height * 0.5, (s as CylinderShape3D).radius)
	elif s is CapsuleShape3D:
		e = Vector3((s as CapsuleShape3D).radius, (s as CapsuleShape3D).height * 0.5, (s as CapsuleShape3D).radius)
	elif s is SphereShape3D:
		e = Vector3.ONE * (s as SphereShape3D).radius
	elif s is ConvexPolygonShape3D:
		var pts := (s as ConvexPolygonShape3D).points
		if pts.is_empty():
			return [cs.global_position]
		var bb := AABB(pts[0], Vector3.ZERO)
		for p in pts:
			bb = bb.expand(p)
		e = bb.size * 0.5
		c = bb.get_center()
	else:
		return [cs.global_position]
	var xf := cs.global_transform
	var out: Array = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				out.append(xf * (c + Vector3(e.x * sx, e.y * sy, e.z * sz)))
	return out


# --- static bake -------------------------------------------------------------------------------------------

func _bake(r: Receiver, shapes: Array) -> void:
	var items: Array = []   # [weight, hull]
	var ao_on := Settings.quality == 0 and not Lighting.off("ao")
	var ao_items: Array = []   # [alpha, hull]
	var inner := r.rect.grow(-1.5)
	for cs_v in shapes:
		if not is_instance_valid(cs_v):
			continue   # (a sliced setup: something was freed between two surfaces)
		var cs := cs_v as CollisionShape3D
		var body := cs.get_parent() as CollisionObject3D
		if body and body.get_instance_id() == r.collider_id:
			continue   # the support itself
		var pts := _shape_corners(cs)
		var lo := INF
		var hi := -INF
		var flat := PackedVector2Array()
		for p: Vector3 in pts:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
			flat.append(Vector2(p.x, p.z))
		if hi <= r.y + 0.6 or hi - lo < 0.8:
			continue   # below or flush with the surface (the floor itself, the rug, the support's own top)
		if ao_on and lo <= r.y + AO_H:
			var ah := Geometry2D.convex_hull(flat)
			if ah.size() >= 3 and r.rect.grow(AO_PAD * PX).intersects(_poly_rect(ah)):
				var aw := AO_WALL * (1.0 - maxf(lo - r.y, 0.0) / AO_H) * (0.4 if cs.shape is ConvexPolygonShape3D else 1.0)
				var ar := _poly_rect(ah)
				if hi - r.y > 30.0 and not inner.intersects(ar):
					# a wall segment behind the surface's edge: solid all the way out (else the blur would mix
					# its thin footprint with the empty space behind it); doorways stay open
					var big := AO_PAD * PX * 2.0
					var c := ar.get_center()
					if c.x <= inner.position.x:
						ar = ar.grow_side(SIDE_LEFT, big)
					elif c.x >= inner.end.x:
						ar = ar.grow_side(SIDE_RIGHT, big)
					if c.y <= inner.position.y:
						ar = ar.grow_side(SIDE_TOP, big)
					elif c.y >= inner.end.y:
						ar = ar.grow_side(SIDE_BOTTOM, big)
					ah = PackedVector2Array([ar.position, Vector2(ar.end.x, ar.position.y), ar.end, Vector2(ar.position.x, ar.end.y)])
				ao_items.append([aw, ah])
		if lo > r.y + NEAR_H:
			continue
		var wgt := clampf(1.0 - maxf(lo - r.y, 0.0) / NEAR_H, 0.0, 1.0)
		wgt = wgt * wgt
		if cs.shape is ConvexPolygonShape3D:
			wgt *= 0.4   # ramps / slopes: their own low end lies inside the footprint
		var hull := Geometry2D.convex_hull(flat)
		if hull.size() < 3 or not r.rect.grow(4.0).intersects(_poly_rect(hull)):
			continue
		items.append([wgt, hull])
	items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var tight := Image.create(r.w, r.h, false, Image.FORMAT_LA8)
	tight.fill(Color(0, 0, 0, 0))
	var wide := tight.duplicate()
	for it in items:
		_fill_poly(tight, r, it[1], float(it[0]) * 0.75)
		_fill_poly(wide, r, it[1], float(it[0]) * 0.4)
	_blur(tight, 2)
	_blur(wide, 4)
	r.base = wide
	if ao_on and not ao_items.is_empty():
		# drawn in a padded copy of the surface's frame, blurred wide, cropped back
		var pad := Receiver.new()
		pad.w = r.w + AO_PAD * 2
		pad.h = r.h + AO_PAD * 2
		var ux := r.rect.size.x / float(r.w)
		var uy := r.rect.size.y / float(r.h)
		pad.rect = Rect2(r.rect.position - Vector2(ux, uy) * AO_PAD, Vector2(ux * pad.w, uy * pad.h))
		var amb := Image.create(pad.w, pad.h, false, Image.FORMAT_LA8)
		amb.fill(Color(0, 0, 0, 0))
		ao_items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for it in ao_items:
			_fill_poly(amb, pad, it[1], float(it[0]))
		_blur(amb, AO_BLUR)
		r.base.blend_rect(amb, Rect2i(AO_PAD, AO_PAD, r.w, r.h), Vector2i.ZERO)
	r.base.blend_rect(tight, Rect2i(0, 0, r.w, r.h), Vector2i.ZERO)


func _poly_rect(poly: PackedVector2Array) -> Rect2:
	var rr := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		rr = rr.expand(p)
	return rr


## Scanline fill of a convex polygon (world xz) into the receiver's image with alpha `a`.
func _fill_poly(img: Image, r: Receiver, poly: PackedVector2Array, a: float) -> void:
	var sx := float(r.w) / r.rect.size.x
	var sy := float(r.h) / r.rect.size.y
	var pts := PackedVector2Array()
	for p in poly:
		pts.append(Vector2((p.x - r.rect.position.x) * sx, (p.y - r.rect.position.y) * sy))
	var y0 := maxi(0, floori(_min_y(pts)))
	var y1 := mini(r.h - 1, ceili(_max_y(pts)))
	var col := Color(0, 0, 0, a)
	var n := pts.size()
	for yy in range(y0, y1 + 1):
		var fy := float(yy) + 0.5
		var xa := INF
		var xb := -INF
		for i in n:
			var p: Vector2 = pts[i]
			var q: Vector2 = pts[(i + 1) % n]
			if (p.y <= fy and q.y > fy) or (q.y <= fy and p.y > fy):
				var x := p.x + (fy - p.y) / (q.y - p.y) * (q.x - p.x)
				xa = minf(xa, x)
				xb = maxf(xb, x)
		if xa <= xb:
			var ia := maxi(0, roundi(xa))
			var ib := mini(r.w, roundi(xb))
			if ib > ia:
				img.fill_rect(Rect2i(ia, yy, ib - ia, 1), col)


func _min_y(pts: PackedVector2Array) -> float:
	var m := INF
	for p in pts:
		m = minf(m, p.y)
	return m


func _max_y(pts: PackedVector2Array) -> float:
	var m := -INF
	for p in pts:
		m = maxf(m, p.y)
	return m


## Cheap blur in C++: halve `steps` times (box filter), then scale back up (cubic).
func _blur(img: Image, steps: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for i in steps:
		if img.get_width() > 4 and img.get_height() > 4:
			img.shrink_x2()
	img.resize(w, h, Image.INTERPOLATE_CUBIC)


# --- dynamic stamps --------------------------------------------------------------------------------------

func _make_brushes() -> void:
	if not _brushes.is_empty():
		return
	for rp: int in BRUSH_PX:
		var levels: Array = []
		for lv in LEVELS:
			var a_max := STRENGTH * float(lv + 1) / LEVELS
			var d := rp * 2 + 1
			var img := Image.create(d, d, false, Image.FORMAT_LA8)
			for y in d:
				for x in d:
					var dist := Vector2(x - rp, y - rp).length() / float(rp)
					var a := a_max * (1.0 - smoothstep(0.55, 1.0, dist))
					img.set_pixel(x, y, Color(0, 0, 0, a))
			levels.append(img)
		_brushes.append(levels)


## Per collision shape bounds in the body's frame (a chair = 4 legs + a seat, each faded by its own height).
func _shape_bounds(n: Node3D) -> Array:
	var out: Array = []
	var inv := n.global_transform.affine_inverse()
	for c in n.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape:
			var cs := c as CollisionShape3D
			var pts := _shape_corners(cs)
			var bb := AABB(inv * (pts[0] as Vector3), Vector3.ZERO)
			for p: Vector3 in pts:
				bb = bb.expand(inv * p)
			out.append([bb.get_center(), bb.size * 0.5, cs.shape is SphereShape3D])
	if out.is_empty():
		out.append(_local_bounds(n))
	return out


## Collider bounds of a body in its own frame: [center, half extents, round].
func _local_bounds(n: Node3D) -> Array:
	var bb := AABB()
	var first := true
	var round := false
	for c in n.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape:
			var cs := c as CollisionShape3D
			var pts := _shape_corners(cs)
			round = round or cs.shape is SphereShape3D
			var inv := n.global_transform.affine_inverse()
			for p: Vector3 in pts:
				var lp: Vector3 = inv * p
				if first:
					bb = AABB(lp, Vector3.ZERO)
					first = false
				else:
					bb = bb.expand(lp)
	if first:
		bb = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	return [bb.get_center(), bb.size * 0.5, round]


func _world_bounds(n: Node3D, lb: Array) -> Dictionary:
	var xf := n.global_transform
	var c: Vector3 = xf * (lb[0] as Vector3)
	var e: Vector3 = lb[1]
	# half height in world y of the rotated box
	var b := xf.basis
	var hy := absf(b.x.y) * e.x + absf(b.y.y) * e.y + absf(b.z.y) * e.z
	var hx := absf(b.x.x) * e.x + absf(b.y.x) * e.y + absf(b.z.x) * e.z
	var hz := absf(b.x.z) * e.x + absf(b.y.z) * e.y + absf(b.z.z) * e.z
	# footprint along the body's own axes: the longest horizontal one and the next
	var axes := [[Vector2(b.x.x, b.x.z), e.x], [Vector2(b.y.x, b.y.z), e.y], [Vector2(b.z.x, b.z.z), e.z]]
	var best_i := 0
	var best_l := -1.0
	for i in 3:
		var l: float = (axes[i][0] as Vector2).length() * float(axes[i][1])
		if l > best_l:
			best_l = l
			best_i = i
	var short := 0.0
	for i in 3:
		if i != best_i:
			short = maxf(short, (axes[i][0] as Vector2).length() * float(axes[i][1]))
	var dir: Vector2 = (axes[best_i][0] as Vector2)
	dir = dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	return {"center": c, "bottom": c.y - hy, "hx": hx, "hz": hz, "round": lb[2], "dir": dir, "long": best_l, "short": maxf(short, 0.3)}


func _pawn_bounds(p: Pawn) -> Dictionary:
	if not _bodies.has(p.get_instance_id()):
		_bodies[p.get_instance_id()] = _local_bounds(p)
	var lb: Array = _bodies[p.get_instance_id()]
	var e: Vector3 = lb[1]
	var c := p.global_position
	var rr := maxf(e.x, e.z) * 0.85
	return {"center": c, "bottom": c.y, "hx": rr, "hz": rr, "round": true, "dir": Vector2.RIGHT, "long": rr, "short": rr}


## Per update: props that moved since the last update are "moving" (stamped live, left out of the settled
## layer so they leave no ghost); a prop still for SETTLE_UPDATES updates rejoins the layer, which is then
## rebuilt (at most every 0.4 s). Live stamps = pawns + moving props only; surfaces upload only on change.
func _update() -> void:
	var t0 := Time.get_ticks_usec()
	for p in props:
		if not is_instance_valid(p) or not p.is_inside_tree():
			continue
		var id := (p as Node).get_instance_id()
		var xf := (p as Node3D).global_transform
		var last: Variant = _last_xf.get(id)
		_last_xf[id] = xf
		# moved = more than 0.05 units or ~1.5 deg since the last update (physics jitter is not movement)
		var moved: bool = last == null or (last as Transform3D).origin.distance_squared_to(xf.origin) > 0.0025 				or (last as Transform3D).basis.x.dot(xf.basis.x) < 0.9997 or (last as Transform3D).basis.z.dot(xf.basis.z) < 0.9997
		if moved:
			if not _moving.has(id):
				_layer_dirty = true   # it leaves the layer
			_moving[id] = 0
		elif _moving.has(id):
			_moving[id] += 1
			if int(_moving[id]) >= SETTLE_UPDATES:
				_moving.erase(id)
				_layer_dirty = true   # it rejoins the layer
	var live_pawns: Array[Pawn] = []
	if pawn_root:
		var seen := {}
		for c in pawn_root.get_children():
			if not (c is Pawn) or not (c as Pawn).visible or not c.is_inside_tree():
				continue
			var pw := c as Pawn
			var pid := pw.get_instance_id()
			seen[pid] = true
			var pxf := pw.global_transform
			var rec: Array = _pawn_xf.get(pid, [pxf, 0])
			var still := (rec[0] as Transform3D).origin.distance_squared_to(pxf.origin) <= 0.0025 \
				and (rec[0] as Transform3D).basis.z.dot(pxf.basis.z) >= 0.9997
			rec = [pxf, (int(rec[1]) + 1) if still else 0]
			_pawn_xf[pid] = rec
			if not still and _settled_pawns.has(pid):
				_settled_pawns.erase(pid)
				if _layer_pawns.has(pid):
					_layer_dirty = true
					_layer_time = -10.0   # leave the layer now (no ghost while it drives off)
			elif still and int(rec[1]) >= SETTLE_UPDATES and not _settled_pawns.has(pid):
				_settled_pawns[pid] = pw
				_layer_dirty = true
			live_pawns.append(pw)
		for pid in _settled_pawns.keys():
			if not seen.has(pid):
				_settled_pawns.erase(pid)   # freed, hidden (inside a toy) or gone
		for pid in _layer_pawns:
			if not _settled_pawns.has(pid):
				_layer_dirty = true
				_layer_time = -10.0
		for pid in _pawn_xf.keys():
			if not seen.has(pid):
				_pawn_xf.erase(pid)
	var now := Time.get_ticks_msec() / 1000.0
	var rebuilt := false
	if _layer_dirty and now - _layer_time > 0.4:
		_layer_dirty = false
		_layer_time = now
		rebuilt = true
		for r: Receiver in _receivers:
			r.layer.copy_from(r.base)
		for p in props:
			if is_instance_valid(p) and p.is_inside_tree() and not _moving.has((p as Node).get_instance_id()):
				_stamp_body(p, true)
		_layer_pawns.clear()
		for pid in _settled_pawns:
			var sp: Pawn = _settled_pawns[pid]
			if is_instance_valid(sp):
				_stamp(_pawn_bounds(sp), true)
				_layer_pawns[pid] = true
	var was_dyn := {}
	for r: Receiver in _receivers:
		was_dyn[r] = r.dyn
		r.dyn = false
		r.fresh = false
	stamps_last = 0
	for id in _moving:
		var p: Variant = instance_from_id(id)
		if p is Node3D and is_instance_valid(p) and (p as Node).is_inside_tree():
			_stamp_body(p as Node3D, false)
	for pw in live_pawns:
		if not _layer_pawns.has(pw.get_instance_id()):
			_stamp(_pawn_bounds(pw))
	for r: Receiver in _receivers:
		if not r.fresh and (rebuilt or was_dyn[r]):
			r.img.copy_from(r.layer)   # clear last update's live stamps / show the rebuilt layer
			r.fresh = true
		if not r.fresh:
			continue   # nothing changed on this surface
		r.tex.update(r.img)
		if r.decal:
			# the decal atlas copies a texture when it is assigned, not when its content changes: re-assign
			r.decal.texture_albedo = null
			r.decal.texture_albedo = r.tex
	update_us = lerpf(update_us, float(Time.get_ticks_usec() - t0), 0.1) if update_us > 0.0 else float(Time.get_ticks_usec() - t0)


func _stamp_body(p: Node3D, to_layer: bool) -> void:
	var id := p.get_instance_id()
	if not _bodies.has(id):
		_bodies[id] = _shape_bounds(p)
	for lb: Array in _bodies[id]:
		_stamp(_world_bounds(p, lb), to_layer)


func _stamp(b: Dictionary, to_layer := false) -> void:
	var c: Vector3 = b.center
	var bottom: float = b.bottom
	# the highest surface under it
	var best: Receiver = null
	for r: Receiver in _receivers:
		if r.y <= bottom + 0.8 and r.rect.has_point(Vector2(c.x, c.z)) and (best == null or r.y > best.y):
			best = r
	if best == null:
		return
	var hx: float = b.hx
	var hz: float = b.hz
	var size := maxf(hx, hz)
	var h := maxf(bottom - best.y, 0.0)
	var fade := clampf(1.0 - h / maxf(NEAR_H * 0.5, size * 1.6), 0.0, 1.0)
	if fade <= 0.05:
		return
	var level := clampi(int(fade * LEVELS + 0.5) - 1, 0, LEVELS - 1)
	if not to_layer and not best.fresh:
		best.img.copy_from(best.layer)
		best.fresh = true
	var sx := float(best.w) / best.rect.size.x
	var sy := float(best.h) / best.rect.size.y
	var cx := (c.x - best.rect.position.x) * sx
	var cy := (c.z - best.rect.position.y) * sy
	# the oriented footprint as a grid of overlapping soft discs (a crayon becomes a soft line, a chest a
	# soft rounded rectangle), plus a halo that widens with height
	var short: float = b.short
	var long: float = b.long
	var dir: Vector2 = b.dir
	var perp := Vector2(-dir.y, dir.x)
	var rd := clampf(short * 0.9, 0.35, 5.0)
	var nl := clampi(ceili(long / rd), 1, 8)
	var ns := clampi(ceili(short / rd), 1, 3)
	var rad := rd * 1.45 + 0.45 + h * 0.3
	var bi := _brush_index(rad * sx)
	var brush: Image = _brushes[bi][level]
	var bh := brush.get_width() / 2
	var rect := Rect2i(0, 0, brush.get_width(), brush.get_height())
	for i in nl:
		var tl := 0.0 if nl == 1 else (float(i) / (nl - 1) - 0.5) * 2.0 * maxf(long - rd * 0.8, 0.0)
		for j in ns:
			var ts := 0.0 if ns == 1 else (float(j) / (ns - 1) - 0.5) * 2.0 * maxf(short - rd * 0.8, 0.0)
			var off := dir * tl + perp * ts
			(best.layer if to_layer else best.img).blend_rect(brush, rect, Vector2i(roundi(cx + off.x * sx) - bh, roundi(cy + off.y * sy) - bh))
			stamps_last += 1
	if not to_layer:
		best.dyn = true


func _brush_index(rad_px: float) -> int:
	for i in BRUSH_PX.size():
		if BRUSH_PX[i] >= rad_px:
			return i
	return BRUSH_PX.size() - 1


## Debug: the current occlusion maps as PNGs (black = occluded), for the grounding scenario.
func dump(dir: String) -> void:
	for i in _receivers.size():
		var r: Receiver = _receivers[i]
		var out := Image.create(r.w, r.h, false, Image.FORMAT_LA8)
		out.fill(Color(1, 1, 1, 1))
		out.blend_rect(r.img, Rect2i(0, 0, r.w, r.h), Vector2i.ZERO)
		out.save_png(dir.path_join("contact_map_%d_y%d.png" % [i, roundi(r.y)]))
