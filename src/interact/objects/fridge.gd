class_name FridgeInteract
extends Interactable
## kitchen.fridge: the fresh-food door of the retro fridge. Hinged on the left (front +Z), it swings open
## 110 degrees with a little overshoot; the cabinet behind it is hollow, with a lit interior, a crisper
## and two glass shelves you can stand on, door bins with bottles, and food. Cold mist rolls out when it
## opens. Funny: leave it open and it starts beeping at you (the door alarm).
## State: {open: bool}. Container: contents show on the middle shelf.
##
## Toy scale: the handle is a skyscraper away, so a trooper pulls the bottom corner of the door seal.

const OPEN_ANGLE := -1.92          ## radians about the hinge (opens toward +Z, swinging to the left)
const ALARM_AFTER := 20.0          ## seconds open before the door alarm beeps

var W := 24.0
var H := 64.0
var D := 24.0
var fz := 11.0                     ## front face of the cabinet (fridge local)
var door: Node3D                   ## hinge pivot (rotates)
var interior: Node3D               ## liner, shelves' glass, food: only drawn while the door is open
var light: OmniLight3D
var _tween: Tween
var _alarm: Timer
var _alarm_rounds := 0
var _hum: AudioStreamPlayer3D


## Builds the door, interior and shelf colliders into the fridge body `b` (a StaticBody3D, front +Z).
static func build(b: Node3D, w: float, h: float, d: float, front_z: float) -> FridgeInteract:
	var f := FridgeInteract.new()
	f.W = w
	f.H = h
	f.D = d
	f.fz = front_z
	f.local_id = "fridge"
	f.label = "Fridge"
	f.phrases = {"open": "Open the fridge", "close": "Close the fridge"}
	f.reach = 7.0
	f.target_radius = 3.2
	f.container = true
	f.name = "FridgeInteract"
	b.add_child(f)
	f._build(b)
	return f


func default_state() -> Dictionary:
	return {"open": false}


func primary_verb() -> String:
	return "close" if bool(state.get("open", false)) else "open"


func perform(verb: String, _actor: Pawn) -> bool:
	match verb:
		"open":
			Interact.set_state(id, {"open": true})
			Interact.schedule_auto_close(id)
		"close":
			Interact.set_state(id, {"open": false})
		_:
			return false
	return true


## The bottom corner of the door's free edge (what a 5 cm soldier can grab), following the door.
func focus_global() -> Vector3:
	return door.global_transform * Vector3(W - 1.6, 3.8, 1.0)


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var open := bool(s.get("open", false))
	var was := bool(old.get("open", false))
	var target := OPEN_ANGLE if open else 0.0
	if _tween:
		_tween.kill()
	if instant or not is_inside_tree():
		door.rotation.y = target
		_set_inside(open)
		return
	if open == was and is_equal_approx(door.rotation.y, target):
		return
	var at := global_transform * Vector3(0, 6.0, fz + 2.0)
	if open:
		_set_inside(true)
		_tween = create_tween()
		_tween.tween_property(door, "rotation:y", target, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		InteractFx.sound("fridge_open", at)
		InteractFx.mist(global_transform * Vector3(0, 7.0, fz + 1.5), global_basis.z, W - 4.0)
		_start_alarm()
	else:
		_tween = create_tween()
		_tween.tween_property(door, "rotation:y", target, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_callback(func() -> void:
			_set_inside(false)
			InteractFx.sound("fridge_close", at))
		_stop_alarm()


func on_enabled(on: bool) -> void:
	if not on:
		_stop_alarm()


## Interior visuals + light only while open (closed fridge: zero extra draws).
func _set_inside(on: bool) -> void:
	if on and interior.get_child_count() == 0:
		_build_interior()
	interior.visible = on
	light.visible = on
	if on and _hum == null:
		_hum = InteractFx.loop(interior, "fridge_hum", -14.0, 5.0, 60.0)
		if _hum:
			_hum.position = Vector3(0, 20, -6)
	elif not on and _hum:
		InteractFx.stop_loop(_hum, 0.2)
		_hum = null


func _start_alarm() -> void:
	_stop_alarm()
	_alarm = Timer.new()
	_alarm.wait_time = ALARM_AFTER
	_alarm.one_shot = false
	add_child(_alarm)
	_alarm_rounds = 0
	_alarm.timeout.connect(_on_alarm)
	_alarm.start()


func _stop_alarm() -> void:
	if _alarm:
		_alarm.queue_free()
		_alarm = null


func _on_alarm() -> void:
	_alarm_rounds += 1
	InteractFx.sound("fridge_alarm", global_transform * Vector3(0, 46.0, fz + 1.0), -2.0, 0.0)
	_alarm.wait_time = 9.0
	if _alarm_rounds >= 4:
		_stop_alarm()


# --- building ---------------------------------------------------------------------------------------

func _build(b: Node3D) -> void:
	var liner := Mats.toy(Color(0.66, 0.78, 0.84), 0.35, "satin")
	var chrome := RoomMats.chrome()
	var x0 := -W * 0.5 + 1.2
	var x1 := W * 0.5 - 1.2
	var iw := x1 - x0
	var zb := -10.8               # inside of the back wall
	var zf := fz - 3.6             # shelves stop short of the door bins
	var y0 := 3.2
	var y1 := 44.2
	var sd := zf - zb
	var szc := (zf + zb) * 0.5
	interior = Node3D.new()
	interior.name = "Interior"
	add_child(interior)
	interior.visible = false
	# shelf colliders now (walkable when open); their looks with the rest of the inside on first opening
	for top in [11.0, 21.4, 31.8]:
		PropCatalog.box_col(b, Vector3(iw, 0.7, sd), Vector3(0, top - 0.35, szc))
	# the door
	door = Node3D.new()
	door.name = "Door"
	door.position = Vector3(-W * 0.5 + 0.3, 0, fz)
	add_child(door)
	_build_door(door, liner, chrome)
	# contents sit at the front of the middle shelf
	item_anchor = Node3D.new()
	item_anchor.position = Vector3(2.0, 21.4 + 0.3, zf - 3.0)
	add_child(item_anchor)
	# interior light (only while open)
	light = OmniLight3D.new()
	light.position = Vector3(0, y1 - 3.0, zb + 6.0)
	light.light_color = Color(0.8, 0.92, 1.0)
	light.omni_range = 34.0
	light.omni_attenuation = 0.8
	light.light_energy = 3.2
	light.shadow_enabled = false
	light.light_specular = 0.25
	add_child(light)
	light.visible = false


## The inside (liner, crisper, wire shelves, food): built the first time the door opens, so a fridge that
## stays shut (versus without objects) costs no extra meshes or memory.
func _build_interior() -> void:
	var liner := Mats.toy(Color(0.66, 0.78, 0.84), 0.35, "satin")
	var glass := Mats.toy(Color(0.42, 0.7, 0.74), 0.04, "gloss")
	var chrome := RoomMats.chrome()
	var x0 := -W * 0.5 + 1.2
	var x1 := W * 0.5 - 1.2
	var iw := x1 - x0
	var zb := -10.8
	var zf := fz - 3.6
	var y0 := 3.2
	var y1 := 44.2
	var sd := zf - zb
	var szc := (zf + zb) * 0.5
	# liner (the inside walls a door opening shows), crisper, glass shelves
	InteractFx.box(Vector3(iw, y1 - y0, 0.3), 0.1, liner, Vector3(0, (y0 + y1) * 0.5, zb + 0.15), interior)
	for s in [-1.0, 1.0]:
		InteractFx.box(Vector3(0.3, y1 - y0, fz - zb), 0.1, liner, Vector3(s * (iw * 0.5 - 0.15), (y0 + y1) * 0.5, (zb + fz) * 0.5), interior)
	InteractFx.box(Vector3(iw, 0.3, fz - zb), 0.1, liner, Vector3(0, y1 - 0.15, (zb + fz) * 0.5), interior)
	InteractFx.box(Vector3(iw, 0.3, fz - zb), 0.1, liner, Vector3(0, y0 + 0.15, (zb + fz) * 0.5), interior)
	var bulb := InteractFx.box(Vector3(4.0, 0.6, 1.6), 0.3, Mats.emissive(Color(1.0, 0.97, 0.9), 2.0), Vector3(0, y1 - 0.5, zb + 4.0), interior)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# crisper: two drawers of veg under a glass cover (cover top = 11.0)
	var crisp := Mats.toy(Color(0.62, 0.82, 0.7), 0.1, "gloss")
	for s in [-1.0, 1.0]:
		var cx: float = s * iw * 0.25
		InteractFx.box(Vector3(iw * 0.5 - 0.6, 6.6, 0.4), 0.15, crisp, Vector3(cx, y0 + 3.6, zf - 0.2), interior)
		InteractFx.box(Vector3(iw * 0.5 - 1.6, 1.2, 0.5), 0.2, chrome, Vector3(cx, y0 + 5.6, zf + 0.1), interior)
	var carrot := Mats.toy(Color(0.95, 0.5, 0.12), 0.5, "satin")
	for k in 4:
		var c := MeshGen.cylinder(0.55, 7.0, carrot, Vector3(-6.0 + k * 1.3, y0 + 1.6 + (k % 2) * 0.8, -3.0 + k * 0.6), interior, 0.05, 8)
		c.rotation = Vector3(PI * 0.5, 0.3 * k, 0)
	var lettuce := Mats.toy(Color(0.45, 0.75, 0.3), 0.55, "satin")
	MeshGen.inst(MeshGen.blob(Vector3(6.4, 4.6, 6.4), 2.0, 0.35, 14), lettuce, Vector3(5.0, y0 + 2.6, -2.0), interior)
	_shelf(interior, glass, chrome, iw, sd, szc, 11.0, 0.6, true)
	_shelf(interior, glass, chrome, iw, sd, szc, 21.4, 0.5)
	_shelf(interior, glass, chrome, iw, sd, szc, 31.8, 0.5)
	_food(interior)
	var merged := Interactable.merge_part(interior)
	for mi in merged:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Wire rack shelf (see-through from toy level) with a chrome front edge (its collider is part of the
## fridge body: _build). The lowest one is the crisper's solid cover.
func _shelf(parent: Node3D, glass: Material, chrome: Material, iw: float, sd: float, szc: float, top: float, th: float, solid := false) -> void:
	if solid:
		InteractFx.box(Vector3(iw - 0.2, th, sd), 0.1, glass, Vector3(0, top - th * 0.5, szc), parent)
	else:
		var wire := RoomMats.chrome()
		var n := int(iw / 1.5)
		for i in n + 1:
			InteractFx.box(Vector3(0.22, 0.22, sd - 0.4), 0.08, wire, Vector3(-iw * 0.5 + 0.4 + (iw - 0.8) * i / n, top - 0.11, szc), parent)
		for z in [szc - sd * 0.5 + 0.4, szc, szc + sd * 0.5 - 0.4]:
			InteractFx.box(Vector3(iw - 0.4, 0.3, 0.3), 0.1, wire, Vector3(0, top - 0.3, z), parent)
	InteractFx.box(Vector3(iw - 0.2, 0.7, 0.5), 0.2, chrome, Vector3(0, top - 0.2, szc + sd * 0.5), parent)


## What's in the fridge (invented labels only).
func _food(p: Node3D) -> void:
	# shelf 1 (top 11.0): a wobbly red jelly, a cheese wedge, a jar of pickles
	var jelly := Mats.toy(Color(0.86, 0.16, 0.22), 0.12, "gloss")
	HouseProps.lathe(p, [Vector2(0, 0), Vector2(2.6, 0), Vector2(2.9, 1.2), Vector2(2.2, 3.2), Vector2(2.4, 3.6), Vector2(1.0, 4.4), Vector2(0, 4.5)], jelly, Vector3(-5.5, 11.15, -4.0), "fridge_jelly", 20)
	MeshGen.rcyl(3.4, 0.35, 0.1, RoomMats.porcelain(), Vector3(-5.5, 11.15, -4.0), p, 24)
	var cheese := Mats.toy(Color(1.0, 0.8, 0.28), 0.55, "satin")
	var wedge := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(0, 0), Vector2(5.0, 0), Vector2(0, 2.6)]), 3.2, 0.2, "fridge_cheese"), cheese, Vector3(1.0, 11.0, -1.0), p)
	wedge.rotation.y = 0.4
	var jar := Mats.toy(Color(0.5, 0.66, 0.36), 0.15, "gloss")
	HouseProps.lathe(p, [Vector2(0, 0), Vector2(1.7, 0), Vector2(1.8, 4.4), Vector2(1.4, 4.8), Vector2(0, 4.8)], jar, Vector3(6.5, 11.0, -6.0), "fridge_jar", 18)
	MeshGen.rcyl(1.5, 0.8, 0.2, Mats.toy(Color(0.9, 0.3, 0.25), 0.3, "gloss"), Vector3(6.5, 16.2, -6.0), p, 18)
	# shelf 2 (top 21.4): milk, a box of eggs, butter
	var milk := Node3D.new()
	milk.position = Vector3(-7.0, 21.4, -5.0)
	milk.rotation.y = 0.3
	p.add_child(milk)
	KitchenRoom._milk(milk)
	for c in milk.get_children():
		if c is CollisionShape3D:
			c.free()
	var carton := Mats.toy(Color(0.72, 0.6, 0.45), 0.8, "matte")
	InteractFx.box(Vector3(7.0, 1.6, 4.0), 0.3, carton, Vector3(1.0, 22.2, -5.0), p)
	var egg := Mats.toy(Color(0.93, 0.85, 0.7), 0.5, "satin")
	for i in 6:
		var e := MeshGen.sphere(0.85, egg, Vector3(-1.6 + (i % 3) * 2.4, 23.4, -6.0 + (i / 3) * 2.0), p, 12)
		e.scale = Vector3(1, 1.25, 1)
	InteractFx.box(Vector3(4.6, 1.8, 3.0), 0.4, Mats.toy(Color(0.96, 0.86, 0.45), 0.4, "satin"), Vector3(7.0, 22.3, -6.5), p)
	# shelf 3 (top 31.8): leftovers under a lid, sausages, half a lemon
	var bowl := Mats.toy(Color(0.3, 0.55, 0.85), 0.25, "gloss")
	HouseProps.lathe(p, [Vector2(0, 0), Vector2(2.4, 0), Vector2(3.6, 2.6), Vector2(3.8, 2.8), Vector2(0, 2.8)], bowl, Vector3(-4.5, 31.8, -4.0), "fridge_bowl", 20)
	HouseProps.lathe(p, [Vector2(0, 0), Vector2(3.9, 0), Vector2(3.4, 0.8), Vector2(0, 1.0)], Mats.toy(Color(0.85, 0.88, 0.9), 0.2, "gloss"), Vector3(-4.5, 34.6, -4.0), "fridge_lid", 20)
	var sausage := Mats.toy(Color(0.75, 0.35, 0.25), 0.45, "satin")
	for k in 3:
		var sg := MeshGen.capsule(0.55, 4.2, sausage, Vector3(3.0 + k * 1.2, 32.4, -2.0 - k * 0.4), p)
		sg.rotation = Vector3(0, 0.3, PI * 0.5)
	var lemon := MeshGen.sphere(1.5, Mats.toy(Color(1.0, 0.86, 0.2), 0.45, "satin"), Vector3(7.5, 33.0, -7.0), p, 14)
	lemon.scale = Vector3(1.0, 0.8, 1.3)


func _build_door(pv: Node3D, liner: Material, chrome: Material) -> void:
	var enamel := RoomMats.fridge_enamel()
	var xo := W * 0.5 - 0.3       # fridge-local x -> door-local x
	var dh := 41.6
	var dy := 3.2 + dh * 0.5
	# outer panel (same front as the old one-piece fridge), gasket, inner liner
	InteractFx.box(Vector3(W - 2.6, dh, 0.6), 1.6, enamel, Vector3(xo, dy, 0.15), pv)
	InteractFx.box(Vector3(W - 3.2, dh - 1.0, 0.5), 0.3, Mats.toy(Color(0.22, 0.23, 0.25), 0.7, "matte"), Vector3(xo, dy, -0.3), pv)
	InteractFx.box(Vector3(W - 4.4, dh - 3.0, 0.4), 0.3, liner, Vector3(xo, dy, -0.6), pv)
	# door bins with bottles and jars
	var bin := Mats.toy(Color(0.6, 0.78, 0.86), 0.08, "gloss")
	for by in [7.0, 19.0, 31.0]:
		InteractFx.box(Vector3(W - 5.0, 0.4, 3.0), 0.1, bin, Vector3(xo, by, -2.1), pv)
		InteractFx.box(Vector3(W - 5.0, 3.0, 0.35), 0.12, bin, Vector3(xo, by + 1.3, -3.45), pv)
	var bottles := [[3.5, 7.0, Color(0.85, 0.15, 0.15), 1.1, 6.0], [7.4, 7.0, Color(0.95, 0.55, 0.12), 1.3, 7.5], [15.0, 7.0, Color(0.45, 0.68, 0.32), 1.0, 5.0],
		[4.0, 19.0, Color(0.85, 0.82, 0.72), 1.4, 8.5], [10.5, 19.0, Color(0.36, 0.56, 0.86), 1.2, 7.0], [17.0, 19.0, Color(0.6, 0.3, 0.55), 1.0, 5.4],
		[5.0, 31.0, Color(0.95, 0.75, 0.2), 1.0, 4.6], [12.0, 31.0, Color(0.85, 0.15, 0.15), 1.1, 5.2]]
	for bt in bottles:
		var r: float = bt[3]
		var hgt: float = bt[4]
		HouseProps.lathe(pv, [Vector2(0, 0), Vector2(r, 0), Vector2(r, hgt * 0.62), Vector2(r * 0.45, hgt * 0.85), Vector2(r * 0.4, hgt), Vector2(0, hgt)],
			Mats.toy(bt[2], 0.15, "gloss"), Vector3(float(bt[0]) + 0.5, float(bt[1]) + 0.2, -1.9), "fridge_bottle_%d" % int(hgt * 10), 14)
	# handle (top of the door) and the magnets, drawings and shopping list of the old fridge front
	for hd in [[36.0, 14.0]]:
		var hy: float = hd[0]
		var hl: float = hd[1]
		MeshGen.rcyl(0.6, hl, 0.25, chrome, Vector3(W - 3.3, hy, 1.8), pv, 10)
		for s in [-1.0, 1.0]:
			InteractFx.box(Vector3(1.0, 1.0, 1.6), 0.3, chrome, Vector3(W - 3.3, hy + s * (hl * 0.5 - 0.6), 0.9), pv)
	var letters := [["A", Color(0.92, 0.25, 0.22), Vector3(6.0, 25.0, 0)], ["B", Color(0.2, 0.5, 0.95), Vector3(8.2, 22.5, 0)],
		["C", Color(1.0, 0.78, 0.15), Vector3(5.2, 19.0, 0)], ["Z", Color(0.3, 0.75, 0.35), Vector3(-7.0, 12.0, 0)], ["!", Color(0.95, 0.5, 0.75), Vector3(-4.6, 11.0, 0)]]
	for l in letters:
		var lm := MeshGen.inst(MeshGen.text_mesh(l[0], 2.6, 0.6), Mats.toy(l[1], 0.3, "gloss"), l[2] + Vector3(xo, 0, 0.75), pv)
		lm.rotation.z = (float(l[2].x) - 6.0) * 0.08
	var star := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 1.4, 0.65), 0.5, 0.15, "magnet_star"), Mats.toy(Color(1.0, 0.82, 0.2), 0.3, "gloss"), Vector3(-6.0 + xo, 39.6, 0.75), pv)
	star.rotation.z = 0.2
	var apple := MeshGen.sphere(0.9, Mats.toy(Color(0.9, 0.2, 0.2), 0.3, "gloss"), Vector3(6.6 + xo, 33.8, 0.55), pv, 12)
	apple.scale = Vector3(1, 1, 0.5)
	var dots := [Color(0.95, 0.3, 0.3), Color(0.25, 0.6, 0.95), Color(0.35, 0.8, 0.4), Color(1.0, 0.75, 0.2)]
	var arts := [["fridge_drawing_0", Vector3(-4.2, 33.0, 0), 0.06, 11.0], ["fridge_drawing_1", Vector3(3.4, 9.0, 0), -0.05, 10.0], ["shopping_list", Vector3(6.2, 13.6, 0), -0.08, 5.0]]
	var di := 0
	for a in arts:
		var w: float = a[3]
		var q := HouseProps.label_quad(pv, a[0], w, a[1] + Vector3(xo, 0, 0.5), Vector3(0, 0, a[2]), 0.75, false)
		var r: Rect2 = HouseArt.R[a[0]]
		var qh := w * (r.size.y / r.size.x) * HouseArt.ASPECT
		MeshGen.sphere(0.6, Mats.toy(dots[di % 4], 0.3, "gloss"), q.position + Vector3(0, qh * 0.5 - 0.8, 0.25), pv, 10).scale = Vector3(1, 1, 0.5)
		di += 1
	# collider: the panel and the bin floors (toys can ride the door bins)
	var body := Interactable.moving_body(pv, Vector3(W - 2.6, dh, 1.0), Vector3(xo, dy, 0.0))
	for by in [7.0, 19.0, 31.0]:
		Interactable.add_box(body, Vector3(W - 5.0, 0.4, 3.0), Vector3(xo, by, -2.1))
		Interactable.add_box(body, Vector3(W - 5.0, 3.0, 0.35), Vector3(xo, by + 1.3, -3.45))
	bodies.append(body)
	var merged := Interactable.merge_part(pv)
	for mi in merged:
		if mi.material_override == enamel:
			highlight_meshes.append(mi)
	if highlight_meshes.is_empty():
		highlight_meshes.append_array(merged)
