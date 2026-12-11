class_name KitchenRoom
extends RefCounted
## Household objects (interact lane) are loaded on first use only: a room that never builds one (or a
## match with objects off) never compiles their scripts (static memory, docs/INTERACTION.md).
const IX := "res://src/interact/objects/"
## The kitchen of the house: decor (tiled backsplash, herbs on the sill, clock, calendar, pendant lamp)
## and its props (counter run with sink + stove, wall cabinets, cooker hood, fridge, table, chairs, high
## chair, dog bed, cereal, cans, canisters, mugs, fruit, pots, rolling pin, milk, pet bowls, bin...).
## Brands are invented (Star Puffs, Choco Rockets, Honey Loops, Tom's Tomato Soup, Moo Milk).

const SOFT := "soft"


# --- decor ------------------------------------------------------------------------------------------

static func decor(room: Dictionary, size: Vector3, shell: Node3D) -> void:
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	if Interact.build_objects(): # kitchen.light_switch: a pull cord by the door
		load(IX + "light_switch.gd").make(shell, "light_switch", Vector3(MapBuilder.door_of(room).x - 16.0, 0, hd), PI)
	var h := size.y
	# subway-tile backsplash panels on the north wall: room.backsplash = [[x0, x1, y0, y1], ...]
	for r in room.get("backsplash", []):
		var x0 := float(r[0])
		var x1 := float(r[1])
		var y0 := float(r[2])
		var y1 := float(r[3])
		MeshGen.rbox(Vector3(x1 - x0, y1 - y0, 0.5), 0.05, RoomMats.backsplash(), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, -hd + 0.25), shell)
	# herbs in pots on the window sill
	var wnd := MapBuilder.window_of(room)
	var leaf := RoomMats.leaf()
	var pot := Mats.toy(Color(0.86, 0.47, 0.3), 0.75, "matte")
	for k in 3:
		var p := Vector3(float(wnd.x) - 12.0 + k * 12.0, float(wnd.sill) + 1.6, -hd + 1.6)
		HouseProps.lathe(shell, [Vector2(0, 0), Vector2(1.6, 0), Vector2(2.1, 3.2), Vector2(2.4, 3.3), Vector2(2.4, 3.9), Vector2(0, 3.9)], pot, p, "herb_pot")
		for j in 5:
			var a := TAU * float(j) / 5.0 + k
			var lf := MeshGen.inst(MeshGen.blob(Vector3(1.6, 2.6, 0.5), 2.2, 0.0, 10), leaf, p + Vector3(cos(a) * 0.9, 5.2 + (j % 2) * 0.8, sin(a) * 0.6), shell)
			lf.rotation = Vector3(0.3 * sin(a), -a, 0.35 * cos(a))
	# wall clock (west wall) and a calendar (south wall)
	MapBuilder._clock(shell, Vector3(-hw + 0.4, 66, 4), PI * 0.5)
	HouseProps.label_quad(shell, "calendar", 13.0, Vector3(-34, 50, hd - 0.3), Vector3(0, PI, 0.02), 0.7, false)
	MeshGen.sphere(0.4, RoomMats.brass(), Vector3(-34, 59.6, hd - 0.5), shell, 8)
	# pendant lamps: room.lamps = [[x, z], ...]
	for lp in room.get("lamps", []):
		pendant(shell, Vector3(float(lp[0]), h, float(lp[1])), 24.0, Color(0.9, 0.3, 0.27), false) # light: Lighting (room.ceiling_lamp)
	if Settings.quality >= 1:
		_decal(shell, "decal_scuff.png", Vector3(-6, 0, 30), Vector3(0, 0.7, 0), Vector3(22, 2, 22))
		_decal(shell, "decal_scuff.png", Vector3(52, 0, 14), Vector3(0, 2.0, 0), Vector3(18, 2, 18))
		_decal(shell, "decal_scribble.png", Vector3(-hw, 11, 36), Vector3(0, 0, -PI * 0.5), Vector3(13, 2, 13))


## Enamel dome pendant on a cord, with a glowing bulb (and a soft practical light when `light`).
static func pendant(shell: Node3D, ceiling: Vector3, drop: float, col: Color, light: bool) -> void:
	var black := Mats.toy(Color(0.15, 0.15, 0.17), 0.5, "matte")
	MeshGen.rcyl(1.6, 0.8, 0.3, RoomMats.brass(), ceiling - Vector3(0, 0.4, 0), shell, 16)
	MeshGen.cylinder(0.12, drop, black, ceiling - Vector3(0, drop * 0.5, 0), shell, -1.0, 6)
	var p := ceiling - Vector3(0, drop + 5.2, 0)
	var shade := Mats.toy(col, 0.25, "gloss")
	var prof := [Vector2(6.2, 0), Vector2(6.0, 0.5), Vector2(4.8, 2.4), Vector2(2.8, 4.2), Vector2(1.2, 5.0), Vector2(0, 5.2)]
	HouseProps.lathe(shell, prof, shade, p, "pendant_out", 28)
	var inner: Array = []
	for i in range(prof.size() - 1, -1, -1):
		inner.append(prof[i] * Vector2(0.94, 0.94))
	HouseProps.lathe(shell, inner, Mats.toy(Color(0.98, 0.97, 0.94), 0.4, "gloss"), p, "pendant_in", 28)
	var bulb := MeshGen.sphere(1.5, Mats.emissive(Color(1.0, 0.93, 0.75), 3.0), p + Vector3(0, 1.0, 0), shell, 12)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if light:
		var l := OmniLight3D.new()
		l.position = p - Vector3(0, 2.0, 0)
		l.omni_range = 36.0
		l.omni_attenuation = 1.2
		l.light_energy = 0.7
		l.light_color = Color(1.0, 0.86, 0.66)
		l.shadow_enabled = false
		l.light_specular = 0.2
		shell.add_child(l)


static func _decal(parent: Node3D, tex: String, pos: Vector3, rot: Vector3, size: Vector3) -> void:
	var p := "res://assets/textures/art/" + tex
	if not ResourceLoader.exists(p):
		return
	var dc := Decal.new()
	dc.texture_albedo = load(p)
	dc.position = pos
	dc.rotation = rot
	dc.size = size
	dc.cull_mask = 1
	dc.upper_fade = 0.2
	dc.lower_fade = 0.2
	parent.add_child(dc)


# --- props -------------------------------------------------------------------------------------------

static func build(type: String, b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> bool:
	match type:
		"counter": _counter(b, params)
		"wall_cabinet": _wall_cabinet(b, params)
		"range_hood": _range_hood(b, params)
		"fridge": _fridge(b)
		"kitchen_table": _table(b)
		"high_chair": _high_chair(b)
		"dog_bed": _dog_bed(b)
		"kchair": _kchair(b, params, rng)
		"cereal": _cereal(b, int(params.get("brand", rng.randi() % 3)))
		"cereal_stack": _cereal_stack(b, params, rng)
		"can": _can(b)
		"can_stack": _can_stack(b)
		"canister": _canister(b, int(params.get("label", 0)))
		"mug": _mug(b, rng)
		"fruit": _fruit(b, str(params.get("kind", ["apple", "orange", "pear"][rng.randi() % 3])))
		"fruit_bowl": _fruit_bowl(b, rng)
		"pot": _pot(b)
		"rolling_pin": _rolling_pin(b)
		"milk": _milk(b)
		"pet_bowl": _pet_bowl(b, bool(params.get("water", false)))
		"trash_bin": _trash_bin(b)
		"toaster": _toaster(b)
		"kettle": _kettle(b)
		"utensil_crock": _utensil_crock(b)
		"microwave": _microwave(b)
		"radio": radio(b, str(params.get("track", "current")))
		_: return false
	return true


## Base cabinet run: plinth, doors + drawers, butcher-block top; optional sink (brimming with suds,
## gooseneck tap) at local x params.sink and stove (hob, knobs, oven with a window) at params.stove.
static func _counter(b: Node3D, params: Dictionary) -> void:
	var L: float = params.get("length", 80.0)
	var D := 22.0
	var H := 33.0
	var cab := RoomMats.cabinet()
	var chrome := RoomMats.chrome()
	var steel := RoomMats.steel()
	var kick := Mats.toy(Color(0.3, 0.31, 0.33), 0.6, "matte")
	var has_sink := params.has("sink")
	var has_stove := params.has("stove")
	var sx: float = params.get("sink", 0.0)
	var tx: float = params.get("stove", 0.0)
	var tw := 22.0
	MeshGen.rbox(Vector3(L - 0.4, 3.0, D - 4.0), 0.3, kick, Vector3(0, 1.5, -2.0), b)
	MeshGen.rbox(Vector3(L, H - 5.4, D - 1.6), 0.4, cab, Vector3(0, 3.0 + (H - 5.4) * 0.5, -0.8), b)
	MeshGen.rbox(Vector3(L + 1.0, 2.4, D + 1.4), 0.5, RoomMats.worktop(), Vector3(0, H - 1.2, 0.2), b)
	PropCatalog.box_col(b, Vector3(L + 1.0, H, D + 1.4), Vector3(0, H * 0.5, 0.2))
	var fz := -0.8 + (D - 1.6) * 0.5 + 0.4
	var drawer_y := H - 2.4 - 2.9
	var door_h := H - 2.4 - 5.6 - 4.4
	var door_y := 3.4 + door_h * 0.5
	# fronts: modules of ~20 on each side of the stove
	var spans: Array = [[-L * 0.5, L * 0.5]]
	if has_stove:
		spans = [[-L * 0.5, tx - tw * 0.5], [tx + tw * 0.5, L * 0.5]]
	var mi := 0
	# drawers that open (kitchen.drawer_<n>, numbered left to right): params.open_drawers, default the
	# second and third ones on the sink counter (left of the sink): src/interact/objects/drawer.gd. Story ch.2
	# needs two: the battery (drawer_3, right by the sink) and Seven's key (drawer_2) are separate finds.
	var open_drawers: Array = params.get("open_drawers", [2, 3] if has_sink else []) if Interact.build_objects() else []
	for sp in spans:
		var x0: float = sp[0]
		var x1: float = sp[1]
		if x1 - x0 < 4.0:
			continue
		var n := maxi(1, int(round((x1 - x0) / 19.0)))
		var mw := (x1 - x0) / n
		for i in n:
			var cx := x0 + mw * (i + 0.5)
			if (mi + 1) in open_drawers or float(mi + 1) in open_drawers:
				load(IX + "drawer.gd").build(b, "drawer_%d" % (mi + 1), Vector3(cx, drawer_y, fz), Vector3(mw - 1.0, 4.4, minf(D - 5.0, 16.0)), cab)
			else:
				MeshGen.rbox(Vector3(mw - 1.0, 4.4, 0.8), 0.35, cab, Vector3(cx, drawer_y, fz), b)
				MeshGen.rbox(Vector3(mw * 0.38, 0.7, 0.7), 0.3, chrome, Vector3(cx, drawer_y, fz + 0.75), b)
			var side := 1.0 if mi % 2 == 0 else -1.0
			var door_parent: Node3D = b
			var door_off := Vector3.ZERO
			var cup: Node3D = null
			if Interact.build_objects():
				# kitchen.cupboard_<n>: the door under drawer n swings open on the side away from its handle
				var px := cx - side * (mw - 1.0) * 0.5
				cup = load(IX + "hinge.gd").make(b, "cupboard_%d" % (mi + 1), "Cupboard", Vector3(px, 0, fz), Vector3.UP, -1.6 * side, {"open": "Open the cupboard", "close": "Close the cupboard"})
				cup.container = true
				door_parent = cup.leaf
				door_off = Vector3(-px, 0, -fz)
				MeshGen.rbox(Vector3(mw - 1.6, door_h - 0.6, 0.2), 0.1, RoomMats.soot(), Vector3(cx, door_y, fz - 0.32), b) # the dark inside
				MeshGen.rbox(Vector3(mw - 1.8, 0.4, 0.3), 0.1, cab, Vector3(cx, door_y - 1.0, fz - 0.2), b)
			MeshGen.rbox(Vector3(mw - 1.0, door_h, 0.8), 0.35, cab, door_off + Vector3(cx, door_y, fz), door_parent)
			MeshGen.rbox(Vector3(mw - 5.0, door_h - 4.6, 0.5), 0.7, cab, door_off + Vector3(cx, door_y, fz + 0.45), door_parent)
			MeshGen.rbox(Vector3(0.7, 6.0, 0.7), 0.3, chrome, door_off + Vector3(cx + side * (mw * 0.5 - 2.4), door_y + door_h * 0.5 - 5.0, fz + 0.8), door_parent)
			if cup:
				cup.grab = door_off + Vector3(cx + side * (mw * 0.5 - 2.4), door_y - door_h * 0.5 + 2.0, fz + 0.8)
				cup.target_radius = 2.6
				cup.item_anchor = Node3D.new()
				cup.item_anchor.position = Vector3(cx, door_y - door_h * 0.5 + 1.0, fz - 0.1)
				b.add_child(cup.item_anchor)
				cup.finish([[Vector3(mw - 1.0, door_h, 0.8), door_off + Vector3(cx, door_y, fz)]])
			mi += 1
	if has_sink:
		# a shallow steel basin standing proud of the worktop (rim 1.6 high: its water fills: TapInteract)
		var rh := 1.6
		var ry := H + rh * 0.5
		for s in [-1.0, 1.0]:
			MeshGen.rbox(Vector3(20.0, rh, 1.3), 0.3, steel, Vector3(sx, ry, 0.4 + s * 6.6), b)
			PropCatalog.box_col(b, Vector3(20.0, rh, 1.3), Vector3(sx, ry, 0.4 + s * 6.6))
			MeshGen.rbox(Vector3(1.3, rh, 14.0), 0.3, steel, Vector3(sx + s * 9.4, ry, 0.4), b)
			PropCatalog.box_col(b, Vector3(1.3, rh, 14.0), Vector3(sx + s * 9.4, ry, 0.4))
		MeshGen.rbox(Vector3(18.0, 0.25, 12.0), 0.1, steel, Vector3(sx, H + 0.06, 0.4), b)
		MeshGen.rcyl(0.9, 0.12, 0.05, RoomMats.soot(), Vector3(sx + 3.0, H + 0.2, 2.6), b, 16) # drain
		var plate := MeshGen.rcyl(3.6, 0.35, 0.15, RoomMats.porcelain(), Vector3(sx - 4.6, H + 1.2, -1.0), b, 24)
		plate.rotation = Vector3(0.5, 0.2, 0.15)
		MeshGen.rbox(Vector3(3.0, 1.2, 2.0), 0.4, Mats.toy(Color(0.95, 0.8, 0.25), 0.8, "matte"), Vector3(sx + 6.0, H + 0.8, 4.0), b) # sponge
		# gooseneck tap with two knobs
		var tz := -D * 0.5 + 2.8
		MeshGen.rcyl(1.1, 1.4, 0.4, chrome, Vector3(sx, H + 0.7, tz), b, 14)
		var pts := PackedVector3Array()
		for i in 7:
			pts.append(Vector3(sx, H + 1.0 + i * 1.5, tz))
		for j in range(1, 11):
			var a := PI * float(j) / 10.0
			pts.append(Vector3(sx, H + 10.0 + 3.0 * sin(a), tz + 3.0 - 3.0 * cos(a)))
		pts.append(Vector3(sx, H + 8.8, tz + 6.0))
		MeshGen.inst(MeshGen.tube(pts, 0.5, 8, "kitchen_tap"), chrome, Vector3.ZERO, b)
		PropCatalog.box_col(b, Vector3(2.4, 11.0, 2.4), Vector3(sx, H + 5.5, tz))
		# hot / cold knobs, the running water and the basin level: kitchen.tap (still knobs when objects are off)
		if not Interact.build_objects():
			for s in [-1.0, 1.0]:
				MeshGen.rcyl(0.8, 1.6, 0.3, chrome, Vector3(sx + s * 4.0, H + 0.8, tz), b, 12)
				MeshGen.sphere(0.45, Mats.toy(Color(0.9, 0.25, 0.22) if s < 0.0 else Color(0.2, 0.5, 0.95), 0.3, "gloss"), Vector3(sx + s * 4.0, H + 1.8, tz), b, 8)
		else:
			load(IX + "tap.gd").build(b, "tap", Vector3(sx, H, tz), Vector3(sx, H + 8.4, tz + 6.0), Vector3(sx, H + 0.2, 0.4), Vector2(17.4, 11.4), 1.2)
	if has_stove:
		var hob := RoomMats.black_glass()
		MeshGen.rbox(Vector3(tw - 0.4, 0.5, D - 3.0), 0.2, hob, Vector3(tx, H + 0.2, -0.3), b)
		PropCatalog.box_col(b, Vector3(tw - 0.4, 0.5, D - 3.0), Vector3(tx, H + 0.2, -0.3)) # top 33.45
		var ring := Mats.toy(Color(0.25, 0.25, 0.27), 0.4, "metal")
		for bx in [-5.0, 5.0]:
			for bz in [-5.0, 4.0]:
				MeshGen.torus(1.7, 2.7, ring, Vector3(tx + bx, H + 0.5, bz), b)
				MeshGen.rcyl(1.1, 0.5, 0.2, ring, Vector3(tx + bx, H + 0.6, bz), b, 14)
		MeshGen.rbox(Vector3(tw - 1.0, 4.4, 0.8), 0.3, steel, Vector3(tx, drawer_y, fz), b)
		for k in 4:
			var kb := MeshGen.rcyl(0.9, 0.9, 0.3, Mats.toy(Color(0.15, 0.15, 0.17), 0.4, "gloss"), Vector3(tx - 7.5 + k * 5.0, drawer_y, fz + 0.9), b, 14)
			kb.rotation.x = PI * 0.5
		var oh := door_h
		var od: Node3D = b
		var oo := Vector3.ZERO
		var oven: Node3D = null
		if Interact.build_objects():
			# kitchen.oven: the door drops open on its bottom hinge; kitchen.oven_light (a knob) lights it inside
			var piv := Vector3(tx, door_y - oh * 0.5, fz + 0.45)
			oven = load(IX + "hinge.gd").make(b, "oven", "Oven", piv, Vector3.RIGHT, 1.45, {"open": "Open the oven", "close": "Close the oven"})
			oven.snd_open = "oven_open"
			oven.snd_close = "oven_close"
			oven.container = true
			od = oven.leaf
			oo = -piv
			var inside := Node3D.new()
			b.add_child(inside)
			MeshGen.rbox(Vector3(tw - 2.4, oh - 1.4, 0.3), 0.1, RoomMats.soot(), Vector3(tx, door_y, fz - 0.4), b)
			MeshGen.rbox(Vector3(tw - 3.0, 0.3, 0.6), 0.1, chrome, Vector3(tx, door_y - 1.0, fz - 0.1), b) # rack edge
			var glow := MeshGen.rbox(Vector3(tw - 4.0, oh - 4.0, 0.2), 0.1, Mats.emissive(Color(1.0, 0.62, 0.25), 0.8), Vector3(tx, door_y, fz - 0.2), inside)
			glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var ol := OmniLight3D.new()
			ol.position = Vector3(tx, door_y + 2.0, fz + 6.0)
			ol.light_color = Color(1.0, 0.7, 0.4)
			ol.light_energy = 2.4
			ol.omni_range = 46.0
			ol.omni_attenuation = 0.7
			ol.shadow_enabled = false
			inside.add_child(ol)
			var knob: Node3D = load(IX + "toggle.gd").make(b, "oven_light", "Oven light", Vector3(tx + 7.5, drawer_y, fz + 0.9), "Turn on the oven light", "Turn off the oven light")
			knob.target_id = "oven"
			knob.state_key = "light"
			knob.on_nodes = [inside]
			knob.focus = Vector3.ZERO
			# the knob sits under the worktop lip, 28 up: a toy reaches it leaning over from the counter top
			# (7.9 away; the tray ramp in front hides it from below). Story ch.2 / ch.5 need it.
			knob.reach = 9.0
			knob.knob = Node3D.new()
			knob.add_child(knob.knob)
			var kb2 := MeshGen.rcyl(1.0, 1.0, 0.3, Mats.toy(Color(0.95, 0.55, 0.2), 0.4, "gloss"), Vector3(0, 0, 0.1), knob.knob, 14)
			kb2.rotation.x = PI * 0.5
			knob.knob_turn = Vector3(0, 0, -PI * 0.5)
			knob.finish()
		MeshGen.rbox(Vector3(tw - 1.0, oh, 0.9), 0.4, steel, oo + Vector3(tx, door_y, fz), od)
		MeshGen.rbox(Vector3(tw - 6.0, oh - 9.0, 0.4), 0.4, hob, oo + Vector3(tx, door_y - 1.2, fz + 0.5), od)
		var hb := MeshGen.rcyl(0.5, tw - 4.0, 0.2, chrome, oo + Vector3(tx, door_y + oh * 0.5 - 2.2, fz + 1.7), od, 10)
		hb.rotation.z = PI * 0.5
		for s in [-1.0, 1.0]:
			MeshGen.rbox(Vector3(0.6, 0.6, 1.4), 0.2, chrome, oo + Vector3(tx + s * (tw * 0.5 - 3.0), door_y + oh * 0.5 - 2.2, fz + 1.0), od)
		if oven:
			oven.grab = oo + Vector3(tx, door_y + oh * 0.5 - 2.2, fz + 1.7)
			oven.target_radius = 3.0
			oven.reach = 8.0
			oven.item_anchor = Node3D.new()
			oven.item_anchor.position = Vector3(tx, door_y - 0.6, fz - 0.2)
			b.add_child(oven.item_anchor)
			oven.finish([[Vector3(tw - 1.0, oh, 0.9), oo + Vector3(tx, door_y, fz)]])
		# tea towel hanging over the oven handle
		var towel := RoomMats.gingham()
		MeshGen.rbox(Vector3(6.0, 9.0, 0.45), 0.2, towel, Vector3(tx + 4.0, door_y + oh * 0.5 - 6.6, fz + 2.3), b)
		MeshGen.rbox(Vector3(6.0, 4.0, 0.45), 0.2, towel, Vector3(tx + 4.0, door_y + oh * 0.5 - 4.2, fz + 1.2), b)


## Wall cabinets (hung: pos.y = their underside), with an under-cabinet light strip.
static func _wall_cabinet(b: Node3D, params: Dictionary) -> void:
	var L: float = params.get("length", 40.0)
	var H: float = params.get("height", 24.0)
	var D := 12.0
	var cab := RoomMats.cabinet()
	var chrome := RoomMats.chrome()
	PropCatalog.solid(b, Vector3(L, H, D - 0.8), Vector3(0, H * 0.5, -0.4), cab, 0.4)
	MeshGen.rbox(Vector3(L + 1.0, 1.4, D + 0.6), 0.5, cab, Vector3(0, H + 0.4, 0.2), b)
	PropCatalog.box_col(b, Vector3(L + 1.0, 1.4, D + 0.6), Vector3(0, H + 0.4, 0.2))   # the cornice: toys stand on it, not in it
	var n := maxi(1, int(round(L / 18.0)))
	var mw := L / n
	var fz := D * 0.5 - 0.4
	for i in n:
		var cx := -L * 0.5 + mw * (i + 0.5)
		MeshGen.rbox(Vector3(mw - 1.0, H - 1.6, 0.8), 0.35, cab, Vector3(cx, H * 0.5, fz), b)
		MeshGen.rbox(Vector3(mw - 5.0, H - 6.0, 0.5), 0.7, cab, Vector3(cx, H * 0.5, fz + 0.45), b)
		var side := 1.0 if i % 2 == 0 else -1.0
		MeshGen.rbox(Vector3(0.7, 5.0, 0.7), 0.3, chrome, Vector3(cx + side * (mw * 0.5 - 2.4), 4.2, fz + 0.8), b)
	var strip := MeshGen.rbox(Vector3(L - 4.0, 0.3, 1.2), 0.1, Mats.emissive(Color(1.0, 0.93, 0.78), 1.4), Vector3(0, -0.15, D * 0.5 - 2.6), b)
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Chimney cooker hood (pos.y = underside) with a light over the hob. params.flue = chimney height.
static func _range_hood(b: Node3D, params: Dictionary) -> void:
	var W := 24.0
	var steel := RoomMats.steel()
	PropCatalog.solid(b, Vector3(W, 2.6, 13.0), Vector3(0, 1.3, 0.5), steel, 0.6)
	var taper := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(-W * 0.5, 0), Vector2(W * 0.5, 0), Vector2(5.0, 7.0), Vector2(-5.0, 7.0)]), 10.0, 0.4, "hood_taper"), steel, Vector3(0, 2.6, -1.5), b)
	taper.rotation = Vector3.ZERO
	var flue: float = params.get("flue", 26.0)
	MeshGen.rbox(Vector3(9.0, flue, 8.0), 0.3, steel, Vector3(0, 9.6 + flue * 0.5, -2.5), b)
	# the taper (two steps) and the chimney are solid: a plane does not fly through the hood
	PropCatalog.box_col(b, Vector3(W * 0.8, 3.5, 10.0), Vector3(0, 4.35, -1.5))
	PropCatalog.box_col(b, Vector3(W * 0.5, 3.5, 10.0), Vector3(0, 7.85, -1.5))
	PropCatalog.box_col(b, Vector3(9.0, flue, 8.0), Vector3(0, 9.6 + flue * 0.5, -2.5))
	var lamp := MeshGen.rbox(Vector3(W - 6.0, 0.25, 5.0), 0.1, Mats.emissive(Color(1.0, 0.93, 0.78), 1.6), Vector3(0, -0.1, 1.5), b)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MeshGen.rbox(Vector3(W - 2.0, 0.6, 0.8), 0.2, Mats.toy(Color(0.2, 0.2, 0.22), 0.5, "matte"), Vector3(0, 1.3, 7.05), b)


## Retro fridge-freezer covered in magnets, a shopping list and three kid drawings. The fresh-food door
## opens onto a lit, walkable interior (kitchen.fridge: src/interact/objects/fridge.gd); the cabinet is
## hollow behind it (back, sides, floor and the freezer block are the colliders).
static func _fridge(b: Node3D) -> void:
	if not Interact.build_objects():
		_fridge_closed(b)
		return
	var W := 24.0
	var H := 64.0
	var D := 24.0
	var enamel := RoomMats.fridge_enamel()
	var chrome := RoomMats.chrome()
	var t := 1.2
	var cy := 1.0 + (H - 2.0) * 0.5
	PropCatalog.solid(b, Vector3(W, H - 2.0, t), Vector3(0, cy, -D * 0.5 + t * 0.5), enamel, 0.6)
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(t, H - 2.0, D - 1.0), Vector3(s * (W * 0.5 - t * 0.5), cy, -0.5), enamel, 0.6)
	PropCatalog.solid(b, Vector3(W, 2.2, D - 1.0), Vector3(0, 2.1, -0.5), enamel, 0.4)
	PropCatalog.solid(b, Vector3(W, H - 1.0 - 44.2, D - 1.0), Vector3(0, 44.2 + (H - 45.2) * 0.5, -0.5), enamel, 1.6)
	MeshGen.rbox(Vector3(W - 3.0, 2.0, D - 4.0), 0.4, Mats.toy(Color(0.3, 0.31, 0.33), 0.6, "matte"), Vector3(0, 1.0, -1.0), b)
	var fz := -0.5 + (D - 1.0) * 0.5
	MeshGen.rbox(Vector3(W - 1.6, 0.4, 0.3), 0.1, RoomMats.soot(), Vector3(0, 45.0, fz + 0.05), b)
	# the freezer door (kitchen.freezer): frosty compartment behind it
	var fh: Node3D = load(IX + "hinge.gd").make(b, "freezer", "Freezer", Vector3(-W * 0.5 + 0.3, 0, fz), Vector3.UP, -1.75, {"open": "Open the freezer", "close": "Close the freezer"})
	fh.snd_open = "fridge_open"
	fh.snd_close = "fridge_close"
	fh.container = true
	var fl: Node3D = fh.leaf
	var xo := W * 0.5 - 0.3
	MeshGen.rbox(Vector3(W - 2.6, H - 47.6, 0.6), 1.6, enamel, Vector3(xo, 45.6 + (H - 47.6) * 0.5, 0.15), fl)
	var hy := 54.0
	var hl := 8.0
	MeshGen.rcyl(0.6, hl, 0.25, chrome, Vector3(W - 3.3, hy, 1.8), fl, 10)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.0, 1.0, 1.6), 0.3, chrome, Vector3(W - 3.3, hy + s * (hl * 0.5 - 0.6), 0.9), fl)
	MeshGen.inst(MeshGen.text_mesh("FROSTY", 1.4, 0.15), chrome, Vector3(-4.0 + xo, 61.0, 0.5), fl)
	var q := HouseProps.label_quad(fl, "fridge_drawing_2", 12.0, Vector3(-1.0 + xo, 53.0, 0.5), Vector3(0, 0, 0.03), 0.75, false)
	var r: Rect2 = HouseArt.R["fridge_drawing_2"]
	var qh := 12.0 * (r.size.y / r.size.x) * HouseArt.ASPECT
	MeshGen.sphere(0.6, Mats.toy(Color(0.35, 0.8, 0.4), 0.3, "gloss"), q.position + Vector3(0, qh * 0.5 - 0.8, 0.25), fl, 10).scale = Vector3(1, 1, 0.5)
	# the grab point is the door's top edge: the freezer starts 44 up, so the only toy that can open it is one
	# on the fridge top, pulling the door from above (3 away). The handle (hy) is out of every toy's reach.
	fh.grab = Vector3(W - 3.3, H - 2.2, 1.8)
	fh.target_radius = 3.0
	fh.reach = 9.0
	fh.finish([[Vector3(W - 2.6, H - 47.6, 1.0), Vector3(xo, 45.6 + (H - 47.6) * 0.5, 0.15)]])
	# the frosty inside: a shallow compartment cut into the freezer block's face
	var frost := Mats.toy(Color(0.78, 0.88, 0.95), 0.3, "satin")
	MeshGen.rbox(Vector3(W - 3.0, H - 48.0, 0.4), 0.2, frost, Vector3(0, 45.6 + (H - 47.6) * 0.5, fz - 0.2), b)
	MeshGen.rbox(Vector3(6.0, 1.2, 4.0), 0.3, Mats.toy(Color(0.6, 0.85, 0.95), 0.1, "gloss"), Vector3(-5.0, 47.4, fz - 1.8), b)
	MeshGen.rbox(Vector3(5.0, 3.6, 3.6), 0.6, Mats.toy(Color(0.95, 0.8, 0.85), 0.4, "satin"), Vector3(4.5, 48.6, fz - 1.6), b)
	fh.item_anchor = Node3D.new()
	fh.item_anchor.position = Vector3(0, 46.0, fz + 0.8)
	b.add_child(fh.item_anchor)
	# the fresh-food door, interior and shelves
	load(IX + "fridge.gd").build(b, W, H, D, fz)
	# a box of cereal and a fruit basket on top (out of reach: plane perch)
	var top := H - 1.0 # top of the fridge body
	HouseProps.label_box(b, Vector3(7.6, 10.8, 2.8), HouseArt.cereal_faces(1), Vector3(-5.0, top + 5.4, -3.0))
	var basket := RoomMats.wicker()
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.0, 0), Vector2(5.2, 3.4), Vector2(5.5, 3.6), Vector2(4.9, 3.6), Vector2(3.8, 0.6), Vector2(0, 0.6)], basket, Vector3(5.0, top, 3.0), "fridge_basket")
	for k in 3:
		MeshGen.sphere(1.5, Mats.toy([Color(0.95, 0.55, 0.15), Color(0.9, 0.22, 0.2), Color(0.6, 0.8, 0.25)][k], 0.5, "satin"), Vector3(4.0 + k * 1.4, top + 2.0 + (k % 2) * 0.8, 2.4 + (k - 1) * 1.6), b, 12)


## The fridge as a still prop (objects off): one closed body, as before the interact lane.
static func _fridge_closed(b: Node3D) -> void:
	var W := 24.0
	var H := 64.0
	var D := 24.0
	var enamel := RoomMats.fridge_enamel()
	var chrome := RoomMats.chrome()
	PropCatalog.solid(b, Vector3(W, H - 2.0, D - 1.0), Vector3(0, 1.0 + (H - 2.0) * 0.5, -0.5), enamel, 2.6)
	MeshGen.rbox(Vector3(W - 3.0, 2.0, D - 4.0), 0.4, Mats.toy(Color(0.3, 0.31, 0.33), 0.6, "matte"), Vector3(0, 1.0, -1.0), b)
	var fz := -0.5 + (D - 1.0) * 0.5
	MeshGen.rbox(Vector3(W - 1.6, 0.4, 0.3), 0.1, RoomMats.soot(), Vector3(0, 45.0, fz + 0.05), b)
	MeshGen.rbox(Vector3(W - 2.6, H - 47.6, 0.6), 1.6, enamel, Vector3(0, 45.6 + (H - 47.6) * 0.5, fz + 0.15), b)
	MeshGen.rbox(Vector3(W - 2.6, 41.6, 0.6), 1.6, enamel, Vector3(0, 3.2 + 20.8, fz + 0.15), b)
	for hd in [[54.0, 8.0], [36.0, 14.0]]:
		var hy: float = hd[0]
		var hl: float = hd[1]
		MeshGen.rcyl(0.6, hl, 0.25, chrome, Vector3(W * 0.5 - 3.0, hy, fz + 1.8), b, 10)
		for s in [-1.0, 1.0]:
			MeshGen.rbox(Vector3(1.0, 1.0, 1.6), 0.3, chrome, Vector3(W * 0.5 - 3.0, hy + s * (hl * 0.5 - 0.6), fz + 0.9), b)
	MeshGen.inst(MeshGen.text_mesh("FROSTY", 1.4, 0.15), chrome, Vector3(-4.0, 61.0, fz + 0.5), b)
	# magnets: letters, a star, fruit
	var letters := [["A", Color(0.92, 0.25, 0.22), Vector3(6.0, 25.0, 0)], ["B", Color(0.2, 0.5, 0.95), Vector3(8.2, 22.5, 0)],
		["C", Color(1.0, 0.78, 0.15), Vector3(5.2, 19.0, 0)], ["Z", Color(0.3, 0.75, 0.35), Vector3(-7.0, 12.0, 0)], ["!", Color(0.95, 0.5, 0.75), Vector3(-4.6, 11.0, 0)]]
	for l in letters:
		var lm := MeshGen.inst(MeshGen.text_mesh(l[0], 2.6, 0.6), Mats.toy(l[1], 0.3, "gloss"), l[2] + Vector3(0, 0, fz + 0.75), b)
		lm.rotation.z = (float(l[2].x) - 6.0) * 0.08
	var star := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 1.4, 0.65), 0.5, 0.15, "magnet_star"), Mats.toy(Color(1.0, 0.82, 0.2), 0.3, "gloss"), Vector3(-6.0, 39.6, fz + 0.75), b)
	star.rotation.z = 0.2
	var apple := MeshGen.sphere(0.9, Mats.toy(Color(0.9, 0.2, 0.2), 0.3, "gloss"), Vector3(6.6, 33.8, fz + 0.55), b, 12)
	apple.scale = Vector3(1, 1, 0.5)
	# the drawings and a shopping list (held by round magnets)
	var dots := [Color(0.95, 0.3, 0.3), Color(0.25, 0.6, 0.95), Color(0.35, 0.8, 0.4), Color(1.0, 0.75, 0.2)]
	var arts := [["fridge_drawing_0", Vector3(-4.2, 33.0, 0), 0.06, 11.0], ["fridge_drawing_1", Vector3(3.4, 9.0, 0), -0.05, 10.0],
		["fridge_drawing_2", Vector3(-1.0, 53.0, 0), 0.03, 12.0], ["shopping_list", Vector3(6.2, 13.6, 0), -0.08, 5.0]]
	var di := 0
	for a in arts:
		var w: float = a[3]
		var q := HouseProps.label_quad(b, a[0], w, a[1] + Vector3(0, 0, fz + 0.5), Vector3(0, 0, a[2]), 0.75, false)
		var r: Rect2 = HouseArt.R[a[0]]
		var qh := w * (r.size.y / r.size.x) * HouseArt.ASPECT
		MeshGen.sphere(0.6, Mats.toy(dots[di % 4], 0.3, "gloss"), q.position + Vector3(0, qh * 0.5 - 0.8, 0.25), b, 10).scale = Vector3(1, 1, 0.5)
		di += 1
	# a box of cereal and a fruit basket on top (out of reach: plane perch)
	var top := H - 1.0 # top of the fridge body
	HouseProps.label_box(b, Vector3(7.6, 10.8, 2.8), HouseArt.cereal_faces(1), Vector3(-5.0, top + 5.4, -3.0))
	var basket := RoomMats.wicker()
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.0, 0), Vector2(5.2, 3.4), Vector2(5.5, 3.6), Vector2(4.9, 3.6), Vector2(3.8, 0.6), Vector2(0, 0.6)], basket, Vector3(5.0, top, 3.0), "fridge_basket")
	for k in 3:
		MeshGen.sphere(1.5, Mats.toy([Color(0.95, 0.55, 0.15), Color(0.9, 0.22, 0.2), Color(0.6, 0.8, 0.25)][k], 0.5, "satin"), Vector3(4.0 + k * 1.4, top + 2.0 + (k % 2) * 0.8, 2.4 + (k - 1) * 1.6), b, 12)


## Kitchen table (oak top, turned legs) with a gingham runner. Top at 27.
static func _table(b: Node3D) -> void:
	var W := 48.0
	var D := 30.0
	var H := 27.0
	var wd := RoomMats.table_wood()
	var paint := RoomMats.table_legs()
	PropCatalog.solid(b, Vector3(W, 2.0, D), Vector3(0, H - 1.0, 0), wd, 0.8)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(W - 6.0, 3.0, 1.0), 0.3, paint, Vector3(0, H - 3.5, s * (D * 0.5 - 3.2)), b)
		MeshGen.rbox(Vector3(1.0, 3.0, D - 6.0), 0.3, paint, Vector3(s * (W * 0.5 - 3.2), H - 3.5, 0), b)
	var leg := [Vector2(0, 0), Vector2(1.2, 0), Vector2(1.0, 4.0), Vector2(1.5, 7.5), Vector2(1.0, 11.0), Vector2(1.1, 18.0), Vector2(1.7, 19.0), Vector2(1.7, H - 2.0), Vector2(0, H - 2.0)]
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var p := Vector3(x * (W * 0.5 - 3.6), 0, z * (D * 0.5 - 3.6))
			HouseProps.lathe(b, leg, paint, p, "ktable_leg", 16)
			PropCatalog.box_col(b, Vector3(2.8, H - 2.0, 2.8), p + Vector3(0, (H - 2.0) * 0.5, 0))
	MeshGen.rbox(Vector3(W - 8.0, 0.12, 11.0), 0.05, RoomMats.gingham(), Vector3(0, H + 0.06, 0), b)


## Baby high chair (static): splayed legs, seat at 21, red tray.
static func _high_chair(b: Node3D) -> void:
	var white := Mats.toy(Color(0.97, 0.96, 0.93), 0.4, "satin")
	var red := Mats.toy(Color(0.9, 0.3, 0.27), 0.3, "gloss")
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var a := Vector3(x * 7.5, 0, z * 7.5)
			var c := Vector3(x * 4.6, 20.5, z * 4.2)
			var lg := MeshGen.rcyl(0.7, a.distance_to(c), 0.3, white, (a + c) * 0.5, b, 10)
			lg.basis = Basis(Quaternion(Vector3.UP, (c - a).normalized()))
			PropCatalog.box_col(b, Vector3(1.4, 20.0, 1.4), (a + c) * 0.5)
	PropCatalog.solid(b, Vector3(11.0, 1.6, 10.0), Vector3(0, 21.0, 0), white, 0.6)
	MeshGen.rbox(Vector3(9.0, 1.0, 3.0), 0.4, white, Vector3(0, 10.0, 6.0), b)
	PropCatalog.solid(b, Vector3(11.0, 13.0, 1.4), Vector3(0, 28.0, -4.6), white, 0.6)
	MeshGen.inst(MeshGen.extrude(MeshGen.heart_poly(4.0), 0.5, 0.15, "hc_heart"), red, Vector3(0, 30.0, -3.8), b)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.0, 1.0, 10.0), 0.4, white, Vector3(s * 5.6, 26.0, 1.0), b)
	PropCatalog.solid(b, Vector3(15.0, 1.2, 8.0), Vector3(0, 27.6, 8.0), red, 0.5)
	MeshGen.rbox(Vector3(15.0, 1.0, 0.8), 0.35, red, Vector3(0, 28.4, 11.6), b)
	MeshGen.rcyl(1.6, 1.4, 0.3, Mats.toy(Color(1.0, 0.85, 0.3), 0.3, "gloss"), Vector3(3.0, 28.9, 8.0), b, 16)


## Round dog bed: plush bolster, cushion, and a bone.
static func _dog_bed(b: Node3D) -> void:
	var bolster := RoomMats.cushion(Color(0.56, 0.44, 0.76))
	var pad := RoomMats.cushion(Color(0.96, 0.86, 0.66))
	HouseProps.lathe(b, [Vector2(13.6, 0), Vector2(14.6, 0.8), Vector2(14.9, 3.2), Vector2(14.3, 5.6), Vector2(12.9, 6.9), Vector2(11.1, 7.0), Vector2(9.6, 5.8), Vector2(9.0, 3.6), Vector2(9.4, 2.2)], bolster, Vector3.ZERO, "dogbed_ring", 32)
	MeshGen.rcyl(9.6, 2.6, 1.0, pad, Vector3(0, 1.3, 0), b, 32)
	PropCatalog.cyl_collider(b, 9.4, 2.6, Vector3(0, 1.3, 0))
	for k in 10:
		var a := TAU * float(k) / 10.0
		PropCatalog.box_col(b, Vector3(5.8, 6.6, 5.2), Vector3(cos(a) * 11.9, 3.3, sin(a) * 11.9), Vector3(0, -a, 0))
	var bone := Mats.toy(Color(0.97, 0.95, 0.88), 0.5, "satin")
	var bn := Node3D.new()
	bn.position = Vector3(2.0, 3.2, 1.5)
	bn.rotation.y = 0.6
	b.add_child(bn)
	MeshGen.rbox(Vector3(4.6, 1.0, 1.0), 0.45, bone, Vector3.ZERO, bn)
	for x in [-2.4, 2.4]:
		for z in [-0.5, 0.5]:
			MeshGen.sphere(0.65, bone, Vector3(x, 0, z), bn, 10)
	MeshGen.inst(MeshGen.text_mesh("REX", 1.6, 0.3), Mats.toy(Color(1.0, 0.82, 0.25), 0.3, "gloss"), Vector3(0, 5.2, 14.6), b)


# --- movable kitchen things ------------------------------------------------------------------------------

## Painted kitchen chair with a spindle back (back at -Z) and a gingham seat pad.
static func _kchair(b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> void:
	var c := Color(str(params.get("color", RoomMats.chair_paint(rng.randi() % 2).to_html(false))))
	var paint := Mats.toy(c, 0.45, "paint")
	PropCatalog.solid(b, Vector3(15.0, 1.6, 15.0), Vector3(0, 15.2, 0), paint, 0.7)
	for x in [-6.2, 6.2]:
		for z in [-6.2, 6.2]:
			MeshGen.rcyl(0.8, 14.4, 0.3, paint, Vector3(x, 7.2, z), b, 10)
			PropCatalog.box_col(b, Vector3(1.6, 14.4, 1.6), Vector3(x, 7.2, z))
	for x in [-6.2, 6.2]:
		MeshGen.rcyl(0.75, 15.0, 0.3, paint, Vector3(x, 23.0, -6.4), b, 10)
	for x in [-3.0, 0.0, 3.0]:
		MeshGen.rcyl(0.45, 11.0, 0.2, paint, Vector3(x, 22.0, -6.4), b, 8)
	PropCatalog.mesh(b, MeshGen.extrude(PropCatalog.rrect_poly(15.0, 4.0, 1.8, 0.6), 1.4, 0.45, "kchair_rail"), paint, Vector3(0, 27.0, -6.4))
	PropCatalog.box_col(b, Vector3(14.0, 15.0, 1.4), Vector3(0, 23.5, -6.4))
	MeshGen.inst(MeshGen.blob(Vector3(13.0, 1.4, 13.0), 3.0, 0.3, 16), RoomMats.gingham(), Vector3(0, 16.5, 0.3), b)
	PropCatalog.box_col(b, Vector3(12.4, 1.2, 12.4), Vector3(0, 16.6, 0.3))   # the seat pad: a toy sits on it, not in it


static func _cereal(b: Node3D, brand: int) -> void:
	var sz := Vector3(7.6, 10.8, 2.8)
	HouseProps.label_box(b, sz, HouseArt.cereal_faces(brand), Vector3(0, sz.y * 0.5, 0))
	PropCatalog.box_col(b, sz, Vector3(0, sz.y * 0.5, 0))
	if b is PhysicsProp:
		(b as PhysicsProp).debris_color = [Color(0.95, 0.75, 0.2), Color(0.55, 0.35, 0.25), Color(0.95, 0.6, 0.2)][brand % 3]


static func _cereal_stack(b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> void:
	var n := int(params.get("count", 3))
	for i in n:
		var box := PropCatalog.make_prop("wood_hollow", 40.0, Color(0.95, 0.75, 0.3))
		box.position = Vector3(-float(n - 1) * 4.0 + i * 8.0, 0.01, rng.randf_range(-0.4, 0.4))
		box.rotation.y = rng.randf_range(-0.12, 0.12)
		_cereal(box, (i + int(params.get("brand", 0))) % 3)
		b.add_child(box)


## Tom's Tomato Soup: steel can with a wrapped label.
static func _can(b: Node3D) -> void:
	var r := 1.3
	var h := 3.7
	var steel := RoomMats.steel()
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(r - 0.1, 0), Vector2(r, 0.15), Vector2(r, h - 0.15), Vector2(r - 0.1, h), Vector2(r - 0.15, h - 0.12), Vector2(0, h - 0.12)], steel, Vector3.ZERO, "soup_can", 20)
	MeshGen.inst(HouseProps.label_cyl(r + 0.02, h * 0.78, HouseArt.R["soup_label"], TAU, 24), RoomMats.art(0.4, true), Vector3(0, h * 0.5, 0), b)
	PropCatalog.cyl_collider(b, r, h, Vector3(0, h * 0.5, 0))


static func _can_stack(b: Node3D) -> void:
	var r := 1.3
	var h := 3.7
	for row in 3:
		for i in 3 - row:
			var can := PropCatalog.make_prop("plastic", 90.0, Color(0.85, 0.25, 0.2), {"phys": "dense"})
			can.position = Vector3((i - (2 - row) * 0.5) * (r * 2.0 + 0.1), row * (h + 0.02) + 0.01, 0)
			can.rotation.y = 0.4 * i + row
			_can(can)
			b.add_child(can)


## FLOUR / SUGAR / COOKIES tins with embossed labels.
static func _canister(b: Node3D, label: int) -> void:
	var cols := [Color(0.9, 0.32, 0.28), Color(0.3, 0.68, 0.72), Color(1.0, 0.78, 0.25)]
	var words := ["FLOUR", "SUGAR", "COOKIES"]
	var tin := Mats.toy(cols[label % 3], 0.3, "gloss")
	var r := 2.6
	var h := 7.0 - label * 0.8
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(r - 0.2, 0), Vector2(r, 0.2), Vector2(r, h), Vector2(0, h)], tin, Vector3.ZERO, "canister_%d" % label, 24)
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(r + 0.15, 0), Vector2(r + 0.2, 0.9), Vector2(r - 0.4, 1.2), Vector2(0, 1.2)], Mats.toy(Color(0.95, 0.94, 0.9), 0.3, "gloss"), Vector3(0, h, 0), "canister_lid", 24)
	MeshGen.sphere(0.6, RoomMats.chrome(), Vector3(0, h + 1.4, 0), b, 10)
	MeshGen.inst(MeshGen.text_mesh(words[label % 3], 0.95 if label < 2 else 0.8, 0.12), Mats.toy(Color(0.98, 0.97, 0.94), 0.3, "gloss"), Vector3(0, h * 0.55, r + 0.05), b)
	PropCatalog.cyl_collider(b, r, h + 1.2, Vector3(0, (h + 1.2) * 0.5, 0))


static func _mug(b: Node3D, rng: RandomNumberGenerator) -> void:
	var cols := [Color(0.95, 0.4, 0.45), Color(0.3, 0.6, 0.95), Color(1.0, 0.82, 0.3), Color(0.97, 0.96, 0.93), Color(0.4, 0.78, 0.5)]
	var c: Color = cols[rng.randi() % cols.size()]
	var m := Mats.toy(c, 0.25, "gloss")
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.2, 0), Vector2(1.35, 0.2), Vector2(1.4, 3.3), Vector2(1.25, 3.4), Vector2(1.15, 0.6), Vector2(0, 0.6)], m, Vector3.ZERO, "mug", 20)
	MeshGen.rcyl(1.17, 0.2, 0.05, Mats.toy(Color(0.4, 0.22, 0.12), 0.2, "gloss"), Vector3(0, 2.7, 0), b, 16)
	var hp := PackedVector3Array()
	for i in 9:
		var a := -PI * 0.5 + PI * float(i) / 8.0
		hp.append(Vector3(1.35 + cos(a) * 0.9, 1.7 + sin(a) * 1.0, 0))
	MeshGen.inst(MeshGen.tube(hp, 0.22, 6, "mug_handle"), m, Vector3.ZERO, b)
	MeshGen.inst(MeshGen.extrude(MeshGen.heart_poly(1.0), 0.1, 0.03, "mug_heart"), Mats.toy(Color(1, 1, 1) if c != Color(0.97, 0.96, 0.93) else Color(0.95, 0.3, 0.4), 0.3, "gloss"), Vector3(0, 1.8, 1.4), b)
	PropCatalog.cyl_collider(b, 1.4, 3.4, Vector3(0, 1.7, 0))


static func _fruit(b: Node3D, kind: String) -> void:
	match kind:
		"orange":
			var o := MeshGen.sphere(1.5, Mats.toy(Color(1.0, 0.56, 0.12), 0.55, "satin"), Vector3(0, 1.5, 0), b, 16)
			o.scale = Vector3(1, 0.95, 1)
			MeshGen.sphere(0.25, Mats.toy(Color(0.4, 0.55, 0.2), 0.6, "matte"), Vector3(0, 2.92, 0), b, 6)
			_sphere_col(b, 1.5, Vector3(0, 1.5, 0))
		"pear":
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.1, 0.2), Vector2(1.5, 1.2), Vector2(1.2, 2.4), Vector2(0.7, 3.4), Vector2(0.45, 3.9), Vector2(0, 4.0)], Mats.toy(Color(0.72, 0.82, 0.25), 0.45, "satin"), Vector3.ZERO, "pear", 16)
			MeshGen.rcyl(0.12, 1.0, 0.04, Mats.toy(Color(0.4, 0.28, 0.15), 0.7, "matte"), Vector3(0.1, 4.3, 0), b, 6)
			_sphere_col(b, 1.4, Vector3(0, 1.4, 0))
		_:
			var red := Mats.toy(Color(0.88, 0.16, 0.16), 0.3, "gloss")
			HouseProps.lathe(b, [Vector2(0, 0.25), Vector2(0.7, 0.05), Vector2(1.4, 0.5), Vector2(1.6, 1.4), Vector2(1.4, 2.4), Vector2(0.8, 2.85), Vector2(0.3, 2.6), Vector2(0, 2.5)], red, Vector3.ZERO, "apple", 18)
			MeshGen.rcyl(0.12, 1.0, 0.04, Mats.toy(Color(0.4, 0.28, 0.15), 0.7, "matte"), Vector3(0.05, 2.9, 0), b, 6)
			var lf := MeshGen.inst(MeshGen.blob(Vector3(1.2, 0.2, 0.6), 2.0, 0.0, 8), RoomMats.leaf(), Vector3(0.5, 3.1, 0), b)
			lf.rotation.z = 0.4
			_sphere_col(b, 1.5, Vector3(0, 1.45, 0))


static func _sphere_col(b: Node3D, r: float, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	cs.shape = sh
	cs.position = pos
	b.add_child(cs)


## A ceramic bowl (ring colliders so the fruit sits inside) with apples, oranges and a pear.
static func _fruit_bowl(b: Node3D, rng: RandomNumberGenerator) -> void:
	var bowl := PropCatalog.make_prop("plastic", 90.0, Color(0.3, 0.6, 0.85))
	var glaze := Mats.toy(Color(0.3, 0.6, 0.85), 0.2, "gloss")
	HouseProps.lathe(bowl, [Vector2(0, 0), Vector2(3.2, 0), Vector2(3.4, 0.4), Vector2(5.6, 2.6), Vector2(6.0, 3.2), Vector2(5.6, 3.3), Vector2(3.4, 1.2), Vector2(0, 1.0)], glaze, Vector3.ZERO, "fruit_bowl", 28)
	PropCatalog.cyl_collider(bowl, 3.4, 1.0, Vector3(0, 0.5, 0))
	for k in 8:
		var a := TAU * float(k) / 8.0
		PropCatalog.box_col(bowl, Vector3(2.6, 2.4, 1.0), Vector3(cos(a) * 4.8, 1.9, sin(a) * 4.8), Vector3(0.5, -a + PI * 0.5, 0) * Vector3(0, 1, 0))
	b.add_child(bowl)
	var kinds := ["apple", "orange", "apple", "pear"]
	var spots := [Vector3(-1.6, 1.1, -1.0), Vector3(1.7, 1.1, -0.6), Vector3(0.2, 1.1, 1.9), Vector3(0.0, 3.4, 0.0)]
	for i in 4:
		var f := PropCatalog.make_prop("rubber", 30.0, Color(0.9, 0.3, 0.25), {"phys": "dense"})
		f.position = spots[i]
		f.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		_fruit(f, kinds[i])
		b.add_child(f)


static func _pot(b: Node3D) -> void:
	var steel := RoomMats.steel()
	var black := Mats.toy(Color(0.15, 0.15, 0.17), 0.4, "gloss")
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(3.8, 0), Vector2(4.1, 0.3), Vector2(4.1, 4.6), Vector2(4.4, 4.8), Vector2(3.9, 4.9), Vector2(0, 4.9)], steel, Vector3.ZERO, "pot_body", 28)
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.3, 0), Vector2(4.2, 0.3), Vector2(2.4, 1.2), Vector2(0, 1.4)], steel, Vector3(0, 4.9, 0), "pot_lid", 28)
	MeshGen.sphere(0.8, black, Vector3(0, 6.6, 0), b, 10).scale = Vector3(1, 0.6, 1)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(2.4, 0.8, 1.4), 0.35, black, Vector3(s * 5.0, 4.0, 0), b)
	PropCatalog.cyl_collider(b, 4.1, 6.3, Vector3(0, 3.15, 0))   # up to the top of the lid


static func _rolling_pin(b: Node3D) -> void:
	var wd := PropCatalog.wood(Color(1.0, 0.9, 0.7), false)
	var roll := MeshGen.rcyl(1.1, 10.0, 0.3, wd, Vector3(0, 1.1, 0), b, 16)
	roll.rotation.z = PI * 0.5
	for s in [-1.0, 1.0]:
		var hd := MeshGen.rcyl(0.5, 3.4, 0.2, Mats.toy(Color(0.9, 0.3, 0.27), 0.4, "gloss"), Vector3(s * 6.6, 1.1, 0), b, 10)
		hd.rotation.z = PI * 0.5
	PropCatalog.cyl_collider(b, 1.1, 13.0, Vector3(0, 1.1, 0), Vector3(0, 0, PI * 0.5))


## Moo Milk carton: printed sides and a gable top.
static func _milk(b: Node3D) -> void:
	var w := 3.6
	var h := 9.0
	HouseProps.label_box(b, Vector3(w, h, w), [HouseArt.R["milk_side"], HouseArt.R["milk_side"], HouseArt.R["milk_top"], HouseArt.R["milk_top"], HouseArt.R["milk_front"], HouseArt.R["milk_front"]], Vector3(0, h * 0.5, 0), 0.1)
	var white := Mats.toy(Color(0.97, 0.97, 0.98), 0.4, "satin")
	var gable := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(-w * 0.5, 0), Vector2(w * 0.5, 0), Vector2(0, 1.6)]), w, 0.05, "milk_gable"), white, Vector3(0, h, 0), b)
	gable.rotation.y = PI * 0.5
	MeshGen.rbox(Vector3(0.3, 0.6, w), 0.1, white, Vector3(0, h + 1.8, 0), b)
	MeshGen.rcyl(0.5, 0.5, 0.15, Mats.toy(Color(0.25, 0.5, 0.95), 0.3, "gloss"), Vector3(0.9, h + 0.9, 0.6), b, 10).rotation.x = 0.5
	PropCatalog.box_col(b, Vector3(w, h + 1.6, w), Vector3(0, (h + 1.6) * 0.5, 0))


static func _pet_bowl(b: Node3D, water: bool) -> void:
	var steel := RoomMats.steel()
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.2, 0), Vector2(4.4, 0.3), Vector2(3.4, 2.0), Vector2(3.1, 2.1), Vector2(2.6, 0.5), Vector2(0, 0.4)], steel, Vector3.ZERO, "pet_bowl", 24)
	if water:
		MeshGen.rcyl(2.85, 0.2, 0.05, RoomMats.bath_water(), Vector3(0, 1.5, 0), b, 20)
	else:
		var kib := Mats.toy(Color(0.55, 0.34, 0.2), 0.7, "matte")
		for k in 14:
			var a := float(k) * 2.4
			var rr := 0.4 + fmod(float(k) * 0.37, 1.0) * 2.0
			MeshGen.sphere(0.45, kib, Vector3(cos(a) * rr, 1.2 + (k % 3) * 0.25, sin(a) * rr), b, 6)
	MeshGen.inst(MeshGen.text_mesh("WOOF" if not water else "SLURP", 0.7, 0.1), Mats.toy(Color(0.9, 0.3, 0.27), 0.3, "gloss"), Vector3(0, 1.0, 3.95), b).rotation.x = -0.6
	PropCatalog.cyl_collider(b, 4.0, 2.0, Vector3(0, 1.0, 0))


static func _trash_bin(b: Node3D) -> void:
	var steel := RoomMats.steel()
	var black := Mats.toy(Color(0.15, 0.15, 0.17), 0.5, "matte")
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(3.8, 0), Vector2(4.2, 0.6), Vector2(4.2, 13.4), Vector2(0, 13.4)], steel, Vector3.ZERO, "pedal_bin", 28)
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.4, 0), Vector2(4.3, 0.6), Vector2(2.8, 1.8), Vector2(0, 2.1)], steel, Vector3(0, 13.4, 0), "pedal_bin_lid", 28)
	MeshGen.rcyl(4.25, 1.2, 0.3, black, Vector3(0, 0.6, 0), b, 28)
	MeshGen.rbox(Vector3(3.0, 0.6, 2.2), 0.25, black, Vector3(0, 0.5, 4.6), b)
	PropCatalog.cyl_collider(b, 4.2, 15.0, Vector3(0, 7.5, 0))


static func _toaster(b: Node3D) -> void:
	var red := Mats.toy(Color(0.9, 0.3, 0.27), 0.25, "gloss")
	PropCatalog.solid(b, Vector3(8.4, 5.8, 4.8), Vector3(0, 2.9 + 0.4, 0), red, 1.6)
	PropCatalog.box_col(b, Vector3(6.6, 0.4, 1.0), Vector3(0, 0.2, 0)) # the feet: rests on them
	var chrome := RoomMats.chrome()
	for x in [-1.8, 1.8]:
		MeshGen.rbox(Vector3(3.0, 0.3, 1.0), 0.12, RoomMats.soot(), Vector3(x, 6.35, 0), b)
	# lever, toast and the glowing slots: kitchen.toaster (src/interact/objects/toaster.gd); still when objects are off
	if Interact.build_objects():
		load(IX + "toaster.gd").build(b)
	else:
		MeshGen.rbox(Vector3(2.6, 3.0, 0.5), 0.6, Mats.toy(Color(0.86, 0.62, 0.32), 0.8, "matte"), Vector3(-1.8, 7.2, 0), b)
		MeshGen.rbox(Vector3(0.6, 1.4, 0.7), 0.25, chrome, Vector3(4.4, 4.6, 0), b)
	for x in [-3.0, 3.0]:
		MeshGen.rcyl(0.5, 0.4, 0.15, Mats.toy(Color(0.15, 0.15, 0.17), 0.5, "matte"), Vector3(x, 0.2, 0), b, 10)
	MeshGen.rbox(Vector3(6.0, 0.4, 0.2), 0.1, chrome, Vector3(0, 2.0, 2.45), b)


## Microwave on the worktop (kitchen.microwave + kitchen.microwave_dial when objects are on).
static func _microwave(b: Node3D) -> void:
	if Interact.build_objects():
		load(IX + "appliances.gd").make_microwave(b, "microwave")
		return
	var shell := Mats.toy(Color(0.86, 0.85, 0.82), 0.35, "satin")
	PropCatalog.solid(b, Vector3(18.0, 11.0, 12.0), Vector3(0, 5.5, 0), shell, 0.5)
	MeshGen.rbox(Vector3(9.6, 7.4, 0.3), 0.2, Mats.toy(Color(0.1, 0.12, 0.14), 0.05, "gloss"), Vector3(-2.8, 5.5, 6.05), b)
	MeshGen.rbox(Vector3(3.4, 9.0, 0.3), 0.2, Mats.toy(Color(0.14, 0.14, 0.16), 0.2, "gloss"), Vector3(6.2, 5.5, 6.05), b)
	MeshGen.rcyl(1.3, 0.8, 0.3, Mats.toy(Color(0.9, 0.9, 0.92), 0.3, "gloss"), Vector3(6.2, 2.8, 6.4), b, 16).rotation.x = PI * 0.5


## A retro radio (kitchen.radio / living_room.radio when objects are on: it plays `track`).
static func radio(b: Node3D, track: String) -> void:
	if Interact.build_objects():
		load(IX + "radio.gd").make(b, "radio", Vector3.ZERO, 0.0, track)
		return
	MeshGen.rbox(Vector3(11.0, 6.6, 4.6), 1.2, Mats.toy(Color(0.62, 0.38, 0.22), 0.4, "paint"), Vector3(0, 3.3, 0), b)
	PropCatalog.box_col(b, Vector3(11.0, 6.6, 4.6), Vector3(0, 3.3, 0))
	MeshGen.rbox(Vector3(5.6, 4.6, 0.3), 0.6, Mats.toy(Color(0.93, 0.86, 0.7), 0.5, "satin"), Vector3(-2.2, 3.3, 2.35), b)


static func _kettle(b: Node3D) -> void:
	var teal := Mats.toy(Color(0.35, 0.72, 0.78), 0.2, "gloss")
	var black := Mats.toy(Color(0.15, 0.15, 0.17), 0.4, "gloss")
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(2.8, 0), Vector2(3.3, 0.6), Vector2(3.4, 2.8), Vector2(2.6, 5.4), Vector2(1.4, 6.0), Vector2(0, 6.1)], teal, Vector3.ZERO, "kettle", 24)
	MeshGen.sphere(0.7, black, Vector3(0, 6.4, 0), b, 10)
	var sp := PackedVector3Array([Vector3(2.6, 2.2, 0), Vector3(3.9, 3.0, 0), Vector3(4.7, 4.3, 0), Vector3(5.1, 5.0, 0)])
	MeshGen.inst(MeshGen.tube(sp, 0.55, 8, "kettle_spout"), teal, Vector3.ZERO, b)
	var hp := PackedVector3Array()
	for i in 9:
		var a := PI * float(i) / 8.0
		hp.append(Vector3(-cos(a) * 2.2, 6.0 + sin(a) * 2.0, 0))
	MeshGen.inst(MeshGen.tube(hp, 0.4, 6, "kettle_handle"), black, Vector3.ZERO, b)
	PropCatalog.cyl_collider(b, 3.2, 6.2, Vector3(0, 3.1, 0))
	if Interact.build_objects():
		# kitchen.kettle: the switch on its base; it boils, steams from the spout, and clicks off by itself
		var k: Node3D = load(IX + "toggle.gd").make(b, "kettle", "Kettle", Vector3.ZERO, "Boil the kettle", "Switch off the kettle")
		k.focus = Vector3(-2.6, 1.0, 1.6)
		k.target_radius = 2.0
		k.loop_name = "kettle_boil"
		k.loop_db = -8.0
		k.snd_on = "kettle_click"
		k.snd_off = "kettle_click"
		k.steam_at = Vector3(5.2, 5.6, 0)
		k.auto_off = 9.0
		k.done_snd = "kettle_whistle"
		k.knob = Node3D.new()
		k.knob.position = Vector3(-2.6, 1.0, 1.6)
		k.add_child(k.knob)
		MeshGen.rbox(Vector3(1.2, 0.8, 0.8), 0.3, Mats.toy(Color(0.95, 0.3, 0.25), 0.3, "gloss"), Vector3.ZERO, k.knob)
		var lamp := MeshGen.sphere(0.35, Mats.emissive(Color(1.0, 0.3, 0.15), 2.0), Vector3(-2.6, 2.0, 2.2), k, 8)
		k.on_nodes = [lamp]
		k.knob_dip = Vector3(0, -0.35, 0)
		k.finish()


## Ceramic crock of wooden spoons, a spatula and a whisk.
static func _utensil_crock(b: Node3D) -> void:
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(2.0, 0), Vector2(2.4, 0.4), Vector2(2.5, 5.2), Vector2(2.7, 5.6), Vector2(2.3, 5.7), Vector2(2.1, 1.0), Vector2(0, 1.0)], Mats.toy(Color(0.96, 0.93, 0.85), 0.3, "gloss"), Vector3.ZERO, "utensil_crock", 20)
	MeshGen.torus(2.42, 2.6, Mats.toy(Color(0.3, 0.6, 0.7), 0.3, "gloss"), Vector3(0, 3.0, 0), b)
	var wd := PropCatalog.wood(Color(1.0, 0.88, 0.66), false)
	var tools := [[Vector3(-0.8, 0, 0.2), Vector3(-0.25, 0, 0.15), "spoon"], [Vector3(0.7, 0, -0.4), Vector3(0.2, 0, -0.2), "spatula"], [Vector3(0.1, 0, 0.9), Vector3(0.05, 0, 0.3), "whisk"]]
	for t in tools:
		var tilt := Basis.from_euler(t[1])
		var base: Vector3 = t[0] + Vector3(0, 1.0, 0)
		var handle := MeshGen.rcyl(0.28, 9.0, 0.1, wd, base + tilt * Vector3(0, 4.5, 0), b, 8)
		handle.basis = tilt
		var tip := base + tilt * Vector3(0, 9.6, 0)
		match str(t[2]):
			"spoon":
				var bowl := MeshGen.inst(MeshGen.blob(Vector3(1.6, 2.4, 0.6), 2.2, 0.0, 10), wd, tip, b)
				bowl.basis = tilt
			"spatula":
				var blade := MeshGen.rbox(Vector3(2.0, 2.6, 0.3), 0.15, wd, tip, b)
				blade.basis = tilt
			_:
				for k in 4:
					var loop := MeshGen.torus(0.75, 0.85, RoomMats.chrome(), tip + tilt * Vector3(0, 0.6, 0), b)
					loop.basis = tilt * Basis(Vector3.UP, PI * 0.25 * k) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.0, 1.0, 1.6))
	PropCatalog.cyl_collider(b, 2.5, 5.7, Vector3(0, 2.85, 0))
