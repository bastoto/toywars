class_name BathroomRoom
extends RefCounted
## Household objects (interact lane) are loaded on first use only, when the match has them on.
const IX := "res://src/interact/objects/"
## The bathroom of the house: decor (ceiling light, framed print, bathrobe on the door) and its props
## (bathtub full of bubbly water with a sloped end, toilet with a roll stand, vanity with a mirror,
## towel rails, laundry basket, scale, bath mat, wall shelf, toilet-roll pyramids, shampoo, soap,
## toothbrush cup, rubber ducks, folded towels, toilet brush). Brands are invented (Bubbly, Fizzy, Suds).


# --- decor ------------------------------------------------------------------------------------------

static func decor(room: Dictionary, size: Vector3, shell: Node3D) -> void:
	if Interact.build_objects(): # bathroom.light_switch: a pull cord by the door
		load(IX + "light_switch.gd").make(shell, "light_switch", Vector3(MapBuilder.door_of(room).x - 16.0, 0, size.z * 0.5), PI)
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var h := size.y
	# glazed teal tiles up to the chair rail on every wall (gap at the door): readable mid-dark walls
	var tiles := RoomMats.wall_tiles("bathroom")
	var door_x: float = MapBuilder.door_of(room).x
	var ty := 14.6
	var th := 29.2
	MeshGen.rbox(Vector3(size.x, th, 0.3), 0.05, tiles, Vector3(0, ty, -hd + 0.15), shell)
	MeshGen.rbox(Vector3(0.3, th, size.z), 0.05, tiles, Vector3(-hw + 0.15, ty, 0), shell)
	MeshGen.rbox(Vector3(0.3, th, size.z), 0.05, tiles, Vector3(hw - 0.15, ty, 0), shell)
	var dl := door_x - 18.0 + hw
	var dr := hw - door_x - 18.0
	MeshGen.rbox(Vector3(dl, th, 0.3), 0.05, tiles, Vector3(-hw + dl * 0.5, ty, hd - 0.15), shell)
	MeshGen.rbox(Vector3(dr, th, 0.3), 0.05, tiles, Vector3(hw - dr * 0.5, ty, hd - 0.15), shell)
	# round flush ceiling light
	var white := Mats.toy(Color(0.98, 0.98, 0.97), 0.3, "gloss")
	MeshGen.rcyl(8.4, 1.0, 0.4, white, Vector3(0, h - 0.5, 0), shell, 32)
	var glow := MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(7.2, 0), Vector2(7.0, 0.8), Vector2(5.0, 1.8), Vector2(0, 2.2)]), 28, "bath_ceiling_light"), Mats.emissive(Color(1.0, 0.98, 0.94), 1.2), Vector3(0, h - 1.0, 0), shell)
	glow.rotation.x = PI
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a framed print of a sailing duck over the tub, and one by the door
	_framed(shell, "bath_print", Vector3(-hw + 0.6, 58, -6), Vector3(0, PI * 0.5, 0), 16.0, Color(0.95, 0.75, 0.25))
	_framed(shell, "bath_print_fish", Vector3(hw - 0.6, 60, 18), Vector3(0, -PI * 0.5, 0), 13.0, Color(0.3, 0.62, 0.9))
	# bathrobe hanging on a hook on the door
	var robe := RoomMats.towel(Color("#d9607c"))
	MeshGen.rbox(Vector3(1.2, 1.2, 2.4), 0.4, RoomMats.chrome(), Vector3(door_x + 6.0, 58.0, hd - 2.2), shell)
	var cl := MeshGen.inst(MeshGen.cloth(13.0, 30.0, 3.5, 0.7, 0.5, 0.82, 0.35, 0.0, 24, 16), robe, Vector3(door_x + 6.0, 27.6, hd - 3.6), shell)
	cl.rotation.y = PI
	MeshGen.rbox(Vector3(12.0, 1.6, 1.6), 0.7, robe, Vector3(door_x + 6.0, 44.0, hd - 3.2), shell)
	if Settings.quality >= 1:
		KitchenRoom._decal(shell, "decal_scuff.png", Vector3(14, 0, 26), Vector3(0, 1.1, 0), Vector3(16, 2, 16))
		KitchenRoom._decal(shell, "decal_star.png", Vector3(-hw, 12, -6), Vector3(0, 0, -PI * 0.5), Vector3(5, 2, 5))


static func _framed(parent: Node3D, region: String, pos: Vector3, rot: Vector3, width: float, accent: Color) -> void:
	var r: Rect2 = HouseArt.R[region]
	var hgt := width * (r.size.y / r.size.x) * HouseArt.ASPECT
	var root := Node3D.new()
	root.position = pos
	root.rotation = rot
	parent.add_child(root)
	var frame := Mats.toy(accent, 0.35, "gloss")
	var t := 1.4
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(width + t * 2.0, t, 1.0), 0.45, frame, Vector3(0, s * (hgt + t) * 0.5, 0.3), root)
		MeshGen.rbox(Vector3(t, hgt, 1.0), 0.45, frame, Vector3(s * (width + t) * 0.5, 0, 0.3), root)
	MeshGen.inst(MeshGen.atlas_quad(Vector2(width, hgt), r), RoomMats.art(0.35, true), Vector3(0, 0, 0.25), root)


# --- props -------------------------------------------------------------------------------------------

static func build(type: String, b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> bool:
	match type:
		"washing_machine": _washer(b)
		"bathtub": _bathtub(b, params)
		"toilet": _toilet(b)
		"vanity": _vanity(b)
		"towel_rail": _towel_rail(b, params)
		"laundry_basket": _laundry_basket(b)
		"bath_scale": _scale(b)
		"bath_mat": _bath_mat(b, params)
		"wall_shelf": _wall_shelf(b, params)
		"tp_roll": _tp_roll(b)
		"tp_stack": _tp_stack(b, params)
		"shampoo": _shampoo(b, int(params.get("kind", rng.randi() % 3)))
		"soap": _soap(b)
		"toothbrush_cup": _toothbrush_cup(b)
		"duck": _duck(b, float(params.get("size", 1.0)))
		"towel_stack": _towel_stack(b, rng)
		"toilet_brush": _toilet_brush(b)
		_: return false
	return true


## Bathtub (back at -Z against the wall): enamel walls with a walkable rim, opaque bubbly water you wade
## in (floor 0.6 under the surface), a sloped end at -X to climb out, chrome spout and taps at +X.
static func _bathtub(b: Node3D, params: Dictionary) -> void:
	var L: float = params.get("length", 62.0)
	var D: float = params.get("depth", 28.0)
	var H := 20.0
	var wl: float = params.get("water", 12.0)
	var t := 3.0
	var enamel := RoomMats.porcelain()
	# walls (their tops are the rim) + rolled rim caps
	PropCatalog.solid(b, Vector3(L, H, t), Vector3(0, H * 0.5, D * 0.5 - t * 0.5), enamel, 1.0)
	PropCatalog.solid(b, Vector3(L, H, t), Vector3(0, H * 0.5, -D * 0.5 + t * 0.5), enamel, 1.0)
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(t, H, D - t * 2.0 + 0.2), Vector3(s * (L * 0.5 - t * 0.5), H * 0.5, 0), enamel, 1.0)
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(L + 0.6, 1.4, t + 0.8), Vector3(0, H - 0.3, s * (D * 0.5 - t * 0.5)), enamel, 0.65)
		PropCatalog.solid(b, Vector3(t + 0.8, 1.4, D), Vector3(s * (L * 0.5 - t * 0.5), H - 0.3, 0), enamel, 0.65) # rim top 20.4
	# painted outer panels (front apron, the +X end) + plinth: the tub reads as a coloured block
	var panel := RoomMats.tub_panel()
	MeshGen.rbox(Vector3(L - 1.2, H - 2.2, 0.5), 0.3, panel, Vector3(0, (H - 2.2) * 0.5 + 0.6, D * 0.5 + 0.2), b)
	MeshGen.rbox(Vector3(0.5, H - 2.2, D - 1.2), 0.3, panel, Vector3(L * 0.5 + 0.2, (H - 2.2) * 0.5 + 0.6, 0), b)
	MeshGen.rbox(Vector3(L - 8.0, H - 7.0, 0.3), 0.6, Mats.toy(Color("#b57d2c"), 0.4, "paint"), Vector3(0, H * 0.5 - 0.4, D * 0.5 + 0.5), b)
	MeshGen.rbox(Vector3(L - 1.0, 1.6, 0.6), 0.3, Mats.toy(Color(0.82, 0.86, 0.88), 0.4, "satin"), Vector3(0, 0.8, D * 0.5 - 0.1), b)
	# water: wade-able floor 0.6 under the surface
	var inner := Vector2(L - t * 2.0, D - t * 2.0)
	var working := Interact.build_objects()
	if not working:
		PropCatalog.box_col(b, Vector3(inner.x, wl - 0.6, inner.y), Vector3(0, (wl - 0.6) * 0.5, 0))
		MeshGen.rbox(Vector3(inner.x + 0.2, 0.5, inner.y + 0.2), 0.2, RoomMats.bath_water(), Vector3(0, wl - 0.25, 0), b)
	else:
		MeshGen.rbox(Vector3(inner.x, 0.4, inner.y), 0.1, RoomMats.porcelain(), Vector3(0, 1.8, 0), b) # the tub bottom (empty bath)
	# sloped end inside at -X: from the water floor up to the rim
	var run := 10.0
	var foot := Vector3(-L * 0.5 + t + run, wl - 0.6, 0)
	var top := Vector3(-L * 0.5 + t, H, 0) # meets the end wall's top at its inner face (nav: no step)
	var d := top - foot
	var ang := atan2(d.y, -d.x)
	var mid := (top + foot) * 0.5 + Vector3(-sin(ang), -cos(ang), 0) * 0.8
	PropCatalog.solid(b, Vector3(d.length() + 1.0, 1.6, inner.y + 0.2), mid, enamel, 0.6, Vector3(0, 0, -ang))
	# bubbles piled up toward the tap end
	var foam := RoomMats.soap_foam()
	var spots := [[8.0, -5.0, 1.3], [14.0, 3.0, 1.5], [20.0, -3.5, 1.1], [3.0, 5.0, 0.9], [-4.0, -6.0, 0.8], [24.0, 5.5, 1.0], [10.0, 7.0, 0.8], [-10.0, 4.0, 0.7], [18.0, -7.5, 0.9]]
	if not working:
		for f in spots:
			var fs: float = f[2]
			MeshGen.inst(MeshGen.blob(Vector3(7.0, 3.2, 6.0) * fs, 2.2, 0.0, 14), foam, Vector3(float(f[0]), wl + fs * 0.7, float(f[1])), b)
		for k in 10:
			MeshGen.sphere(0.4 + 0.15 * (k % 3), foam, Vector3(-14.0 + k * 3.6, wl + 2.2 + (k % 2) * 1.4, (k % 3) * 3.0 - 3.0), b, 8)
	# spout + taps on the +X deck, overflow plate
	var chrome := RoomMats.chrome()
	var sx := L * 0.5 - t * 0.5
	var pts := PackedVector3Array([Vector3(sx, H + 0.4, 0), Vector3(sx, H + 3.2, 0), Vector3(sx - 1.0, H + 4.6, 0), Vector3(sx - 3.2, H + 4.6, 0), Vector3(sx - 4.0, H + 3.6, 0)])
	MeshGen.inst(MeshGen.tube(pts, 0.75, 10, "tub_spout"), chrome, Vector3.ZERO, b)
	if working:
		# bathroom.tap_bath (the level rises / falls: {on, water}) and bathroom.plug (the chain over the rim)
		load(IX + "bath.gd").build(b, "tap_bath", Vector3(sx - 4.0, H + 3.4, 0), [Vector3(sx, H, -4.6), Vector3(sx, H, 4.6)], inner, 2.0, wl, spots)
		load(IX + "bath.gd").build_plug(b, "plug", Vector3(L * 0.5 - t - 1.2, H + 0.4, -6.0))
	else:
		for s in [-1.0, 1.0]:
			MeshGen.rcyl(0.9, 1.8, 0.3, chrome, Vector3(sx, H + 1.0, s * 4.6), b, 12)
			var cross := MeshGen.rbox(Vector3(2.8, 0.5, 0.6), 0.2, chrome, Vector3(sx, H + 2.1, s * 4.6), b)
			cross.rotation.y = 0.6
			MeshGen.sphere(0.35, Mats.toy(Color(0.9, 0.25, 0.22) if s < 0.0 else Color(0.2, 0.5, 0.95), 0.3, "gloss"), Vector3(sx, H + 2.5, s * 4.6), b, 8)
	MeshGen.rcyl(1.3, 0.3, 0.1, chrome, Vector3(L * 0.5 - t - 0.1, H - 4.0, 0), b, 16).rotation.z = PI * 0.5


## Washing machine (front +Z): bathroom.washing_machine (+ _dial), only when objects are on.
static func _washer(b: Node3D) -> void:
	# only with objects on (story, versus opt-in): the versus bathroom stays as it was (spawns, flags, nav)
	if Interact.build_objects():
		load(IX + "appliances.gd").make_washer(b, "washing_machine")


## Toilet (front +Z, tank at -Z) with a closed lid (step at 16) and a toilet-roll stand at +X.
static func _toilet(b: Node3D) -> void:
	var p := RoomMats.porcelain()
	var chrome := RoomMats.chrome()
	var bowl := HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.0, 0), Vector2(4.2, 0.4), Vector2(3.4, 3.6), Vector2(3.8, 7.6), Vector2(5.2, 12.0), Vector2(5.6, 13.8), Vector2(5.3, 14.3), Vector2(0, 14.3)], p, Vector3(0, 0, 2.2), "toilet_bowl", 28)
	bowl.scale = Vector3(1.0, 1.0, 1.4)
	var lid_poly := PackedVector2Array()
	for i in 32:
		var a := TAU * float(i) / 32.0
		lid_poly.append(Vector2(cos(a) * 5.8, sin(a) * 7.6 + (1.2 if sin(a) > 0.0 else 0.0) * sin(a)))
	var seat := MeshGen.inst(MeshGen.extrude(lid_poly, 0.8, 0.3, "toilet_seat"), Mats.toy(Color(0.95, 0.95, 0.94), 0.3, "gloss"), Vector3(0, 14.7, 2.6), b)
	seat.rotation.x = -PI * 0.5
	var lid := MeshGen.inst(MeshGen.extrude(lid_poly, 1.1, 0.45, "toilet_lid"), Mats.toy(Color(0.97, 0.97, 0.96), 0.22, "gloss"), Vector3(0, 15.6, 2.4), b)
	lid.rotation.x = -PI * 0.5
	lid.scale = Vector3(0.97, 0.97, 1.0)
	var lid_h: Node3D = null
	if Interact.build_objects():
		# bathroom.toilet_lid: hinged at the back, lifts up against the tank (the seat stays down)
		lid_h = load(IX + "hinge.gd").make(b, "toilet_lid", "Toilet lid", Vector3(0, 16.2, -5.0), Vector3.RIGHT, -1.45, {"open": "Lift the lid", "close": "Close the lid"})
		lid_h.snd_open = "toilet_lid"
		lid_h.snd_close = "toilet_lid"
		lid_h.reach = 10.0
		lid_h.target_radius = 3.0
		b.remove_child(lid)
		lid_h.leaf.add_child(lid)
		lid.position -= lid_h.position
		lid_h.grab = Vector3(0, 0.2, 14.6)
		lid_h.finish()
	MeshGen.rbox(Vector3(7.0, 1.4, 1.6), 0.5, p, Vector3(0, 15.2, -5.6), b)
	PropCatalog.box_col(b, Vector3(11.6, 16.1, 16.4), Vector3(0, 8.05, 2.4))
	# tank, lid, flush button
	PropCatalog.solid(b, Vector3(15.0, 13.0, 6.4), Vector3(0, 21.5, -9.6), p, 1.2)
	PropCatalog.solid(b, Vector3(16.0, 1.2, 7.2), Vector3(0, 28.6, -9.6), p, 0.5)
	MeshGen.rcyl(1.3, 0.5, 0.2, chrome, Vector3(0, 29.3, -9.6), b, 16)
	if Interact.build_objects():
		# bathroom.toilet: the flush lever on the tank (whoosh, swirl; whoever stands on the lid gets a rumble)
		var fl: Node3D = load(IX + "press.gd").make(b, "toilet", "Toilet", Vector3(-5.0, 26.0, -6.2), "press", "Flush")
		fl.snd = "toilet_flush"
		fl.cooldown = 3.5
		fl.reach = 12.0
		fl.target_radius = 2.4
		fl.cap = Node3D.new()
		fl.add_child(fl.cap)
		MeshGen.rbox(Vector3(4.0, 0.9, 1.0), 0.35, chrome, Vector3(1.6, 0, 0.6), fl.cap)
		MeshGen.rcyl(0.7, 1.0, 0.2, chrome, Vector3(0, 0, 0.3), fl.cap, 12).rotation.x = PI * 0.5
		fl.dip = Vector3.ZERO
		fl.turn = Vector3(0, 0, -0.6)
		fl.effect = func(n: Node3D) -> void:
			# lid up: the swirl splashes out of the bowl
			var up := bool(Interact.get_state(n.id.get_slice(".", 0) + ".toilet_lid").get("open", false))
			InteractFx.splash_burst(n.get_parent().global_transform * Vector3(0, 14.0 + (2.0 if up else 0.0), 2.4), 40 if up else 18)
		fl.server_effect = func(n: Node3D, _a: Pawn) -> void:
			for pw in n.pawns_in_box(n.get_parent(), Vector3(0, 17.5, 2.4), Vector3(6.5, 2.0, 8.5)):
				pw.velocity.y = maxf(pw.velocity.y, 7.0)
		fl.finish()
	MeshGen.rbox(Vector3(9.0, 7.0, 5.0), 0.8, p, Vector3(0, 11.0, -8.4), b)
	PropCatalog.box_col(b, Vector3(9.0, 15.0, 5.0), Vector3(0, 7.5, -8.4))
	# toilet-roll stand: weighted base, pole, arm with a roll, a spare roll on top
	var sp := Vector3(11.5, 0, -5.0)
	MeshGen.rcyl(2.6, 0.6, 0.25, chrome, sp + Vector3(0, 0.3, 0), b, 20)
	MeshGen.rcyl(0.35, 17.0, 0.12, chrome, sp + Vector3(0, 8.8, 0), b, 10)
	var arm := MeshGen.rcyl(0.3, 5.0, 0.1, chrome, sp + Vector3(0, 13.0, 2.4), b, 8)
	arm.rotation.x = PI * 0.5
	var roll := MeshGen.inst(_roll_mesh(), _paper(1), sp + Vector3(0, 13.0 - 1.9, 3.0), b)
	roll.rotation.x = PI * 0.5
	if Interact.build_objects():
		_tp_holder(b, roll, sp)
	MeshGen.inst(_roll_mesh(), _paper(0), sp + Vector3(0, 17.3, 0), b)
	PropCatalog.cyl_collider(b, 2.4, 21.0, sp + Vector3(0, 10.5, 0))


## bathroom.toilet_roll (verb pull): the roll spins and a long strip of paper unrolls to the floor,
## then tears off and is tidied away a few seconds later.
static func _tp_holder(b: Node3D, roll: MeshInstance3D, sp: Vector3) -> void:
	var p: Node3D = load(IX + "press.gd").make(b, "toilet_roll", "Toilet roll", sp + Vector3(0, 11.1, 3.0), "pull", "Pull the paper")
	p.snd = "paper_unroll"
	p.cooldown = 1.2
	p.reach = 10.0 # the holder is 11 up on the toilet's side: a trooper on the floor is ~9 from it
	p.target_radius = 2.4
	p.dip = Vector3.ZERO
	p.turn = Vector3(0, 0, -2.4)
	p.cap = Node3D.new()
	p.add_child(p.cap)
	b.remove_child(roll)
	p.cap.add_child(roll)
	roll.position = Vector3.ZERO
	p.finish()
	# the strip: pivot at the front of the roll, a unit box scaled down to the floor
	var strip := Node3D.new()
	strip.name = "Strip"
	strip.position = Vector3(2.0, 0, 0)
	strip.visible = false
	p.add_child(strip)
	var mi := MeshGen.rbox(Vector3(0.08, 1.0, 3.4), 0.02, _paper(1), Vector3(0, -0.5, 0), strip)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.effect = func(n: Node3D) -> void:
		var st: Node3D = n.get_node("Strip")
		st.visible = true
		st.scale = Vector3(1, 0.05, 1)
		var t := st.create_tween()
		t.tween_property(st, "scale", Vector3(1, 10.8, 1), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_interval(6.0)
		t.tween_property(st, "scale", Vector3(1, 0.05, 1), 0.4)
		t.tween_callback(func() -> void: st.visible = false)


## Vanity cabinet + basin (top at 30) with a mirror, a light bar and a soft practical light.
static func _vanity(b: Node3D) -> void:
	var W := 30.0
	var D := 17.0
	var H := 30.0
	var wood := RoomMats.vanity_wood()
	var chrome := RoomMats.chrome()
	var top := RoomMats.vanity_top()
	var basin := RoomMats.porcelain()
	MeshGen.rbox(Vector3(W - 1.0, H - 2.0, D - 1.4), 0.5, wood, Vector3(0, (H - 2.0) * 0.5, -0.7), b)
	MeshGen.rbox(Vector3(W - 1.6, 2.0, D - 3.0), 0.3, Mats.toy(Color(0.75, 0.78, 0.8), 0.5, "satin"), Vector3(0, 1.0, -1.6), b)
	PropCatalog.solid(b, Vector3(W + 1.0, 2.0, D + 1.0), Vector3(0, H - 1.0, 0), top, 0.6)
	PropCatalog.box_col(b, Vector3(W + 1.0, H, D + 1.0), Vector3(0, H * 0.5, 0))
	var fz := -0.7 + (D - 1.4) * 0.5
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(W * 0.5 - 1.2, H - 6.0, 0.7), 0.4, wood, Vector3(s * W * 0.25, (H - 2.0) * 0.5 + 0.6, fz + 0.3), b)
		MeshGen.rbox(Vector3(W * 0.5 - 5.0, H - 10.0, 0.4), 0.8, wood, Vector3(s * W * 0.25, (H - 2.0) * 0.5 + 0.6, fz + 0.7), b)
		MeshGen.sphere(0.7, chrome, Vector3(s * 2.0, H - 8.0, fz + 1.2), b, 10)
	# basin set into the top
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(5.6, 0), Vector2(6.2, 0.4), Vector2(6.4, 0.7), Vector2(5.8, 0.8), Vector2(0, 0.8)], basin, Vector3(0, H, 1.0), "vanity_basin_rim", 28).scale = Vector3(1.0, 1.0, 0.72)
	MeshGen.rcyl(5.2, 0.2, 0.05, Mats.toy(Color(0.86, 0.9, 0.93), 0.1, "gloss"), Vector3(0, H + 0.82, 1.0), b, 28).scale = Vector3(1.0, 1.0, 0.7)
	MeshGen.rcyl(0.7, 0.2, 0.05, chrome, Vector3(0, H + 0.95, 1.0), b, 12)
	var tp := PackedVector3Array([Vector3(0, H, -5.8), Vector3(0, H + 5.0, -5.8), Vector3(0, H + 6.0, -4.6), Vector3(0, H + 5.6, -2.8)])
	MeshGen.inst(MeshGen.tube(tp, 0.45, 8, "vanity_tap"), chrome, Vector3.ZERO, b)
	var working := Interact.build_objects()
	if working:
		# bathroom.tap_sink
		load(IX + "tap.gd").build(b, "tap_sink", Vector3(0, H, -7.2), Vector3(0, H + 5.2, -2.8), Vector3(0, H + 0.3, 1.0), Vector2(8.6, 5.6), 0.45, 2.2)
	else:
		var lever := MeshGen.rbox(Vector3(0.5, 0.5, 3.0), 0.2, chrome, Vector3(0, H + 6.4, -6.6), b)
		lever.rotation.x = -0.4
	# mirror on the wall above, white frame, light bar
	var mz := -D * 0.5 + 0.5
	var frame := Mats.toy(Color(0.98, 0.98, 0.97), 0.35, "satin")
	var mp: Node3D = b
	var mo := Vector3.ZERO
	var cab: Node3D = null
	if working:
		# bathroom.mirror_cabinet: the mirror is the door of a shallow cabinet (shelves of bottles inside)
		var cd := 4.6
		PropCatalog.solid(b, Vector3(W - 2.0, 28.0, 0.6), Vector3(0, 53.0, mz), frame, 0.3)
		for s in [-1.0, 1.0]:
			PropCatalog.solid(b, Vector3(0.8, 28.0, cd), Vector3(s * (W * 0.5 - 1.4), 53.0, mz + cd * 0.5), frame, 0.3)
		for y in [39.4, 53.0, 66.6]:
			PropCatalog.solid(b, Vector3(W - 2.0, 0.8, cd), Vector3(0, y, mz + cd * 0.5), frame, 0.3)
		var bcols := [Color(0.95, 0.5, 0.6), Color(0.35, 0.7, 0.9), Color(0.95, 0.8, 0.3), Color(0.5, 0.8, 0.5)]
		for k in 6:
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.0, 0), Vector2(1.0, 3.6), Vector2(0.5, 4.4), Vector2(0, 4.4)], Mats.toy(bcols[k % 4], 0.25, "gloss"), Vector3(-9.0 + k * 3.6, 39.8 + (k / 3) * 13.6, mz + 2.2), "cab_bottle", 12)
		var piv := Vector3(-(W - 2.0) * 0.5, 0, mz + cd)
		cab = load(IX + "hinge.gd").make(b, "mirror_cabinet", "Mirror cabinet", piv, Vector3.UP, -1.7, {"open": "Open the cabinet", "close": "Close the cabinet"})
		cab.container = true
		mp = cab.leaf
		mo = -piv + Vector3(0, 0, cd)
	MeshGen.rbox(Vector3(W - 2.0, 28.0, 0.8), 0.6, frame, mo + Vector3(0, 53.0, mz), mp)
	MeshGen.rbox(Vector3(W - 5.0, 25.0, 0.3), 0.2, RoomMats.mirror(), mo + Vector3(0, 53.0, mz + 0.5), mp)
	for st in [[-4.0, 1.6, 9.0], [1.0, 0.8, 7.0], [6.5, 1.2, 5.0]]:
		var streak := MeshGen.rbox(Vector3(float(st[1]), float(st[2]) * 2.0, 0.1), 0.05, RoomMats.mirror_streak(), mo + Vector3(float(st[0]), 55.0, mz + 0.7), mp)
		streak.rotation.z = -0.7
	if cab:
		cab.grab = mo + Vector3((W - 2.0) * 0.5 - 1.5, 41.0, mz + 0.8)
		cab.target_radius = 3.0
		cab.reach = 12.0
		cab.item_anchor = Node3D.new()
		cab.item_anchor.position = Vector3(3.0, 53.6, mz + 2.4)
		b.add_child(cab.item_anchor)
		cab.finish([[Vector3(W - 2.0, 28.0, 0.8), mo + Vector3(0, 53.0, mz)]])
		cab.set_meta("steam", [mo + Vector3(0, 53.0, mz + 0.75), Vector2(W - 5.0, 25.0)]) # interact lane: steam on the glass
	var bar := MeshGen.rcyl(0.9, W - 8.0, 0.4, Mats.emissive(Color(1.0, 0.97, 0.9), 1.6), Vector3(0, 69.5, mz + 1.6), b, 12)
	bar.rotation.z = PI * 0.5
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.0, 1.2, 1.8), 0.3, chrome, Vector3(s * (W * 0.5 - 3.4), 69.5, mz + 0.8), b)
	var l := OmniLight3D.new()
	l.position = Vector3(0, 66.0, mz + 8.0)
	l.omni_range = 34.0
	l.omni_attenuation = 1.3
	l.light_energy = 0.55
	l.light_color = Color(1.0, 0.95, 0.88)
	l.shadow_enabled = false
	l.light_specular = 0.25
	b.add_child(l)


## Chrome rail on two posts (wall at -Z, pos.y = bar height) with a towel hanging over it.
static func _towel_rail(b: Node3D, params: Dictionary) -> void:
	var W: float = params.get("width", 24.0)
	var c := Color(str(params.get("color", "#f4a7b9")))
	var chrome := RoomMats.chrome()
	var bar := MeshGen.rcyl(0.45, W, 0.15, chrome, Vector3(0, 0, 2.8), b, 10)
	bar.rotation.z = PI * 0.5
	for s in [-1.0, 1.0]:
		var post := MeshGen.rcyl(0.4, 2.8, 0.12, chrome, Vector3(s * W * 0.5, 0, 1.4), b, 8)
		post.rotation.x = PI * 0.5
		MeshGen.rcyl(1.0, 0.4, 0.15, chrome, Vector3(s * W * 0.5, 0, 0.2), b, 12).rotation.x = PI * 0.5
	var t := RoomMats.towel(c)
	var tw := W - 5.0
	MeshGen.rcyl(1.2, tw, 0.5, t, Vector3(0, 0.3, 2.8), b, 12).rotation.z = PI * 0.5
	MeshGen.rbox(Vector3(tw, 18.0, 0.9), 0.4, t, Vector3(0, -8.6, 3.9), b)
	MeshGen.rbox(Vector3(tw, 11.0, 0.9), 0.4, t, Vector3(0, -5.2, 1.8), b)
	for k in [-14.0, -15.6]:
		MeshGen.rbox(Vector3(tw + 0.05, 0.6, 0.95), 0.2, RoomMats.towel(c.lightened(0.5)), Vector3(0, k, 3.9), b)
	PropCatalog.box_col(b, Vector3(tw, 19.0, 3.6), Vector3(0, -8.6, 2.8))


static func _laundry_basket(b: Node3D) -> void:
	var w := RoomMats.wicker()
	var dark := Mats.toy(Color(0.5, 0.36, 0.22), 0.8, "matte")
	var prof: Array = [Vector2(0, 0), Vector2(6.4, 0)]
	for i in 12:
		var y := 0.6 + i * 1.6
		prof.append(Vector2(6.6 + i * 0.08 + (0.25 if i % 2 == 0 else 0.0), y))
	prof.append(Vector2(7.7, 20.0))
	prof.append(Vector2(0, 20.0))
	HouseProps.lathe(b, prof, w, Vector3.ZERO, "laundry_basket", 28)
	for y in [3.0, 10.0, 17.0]:
		MeshGen.torus(6.7 + y * 0.05, 7.4 + y * 0.05, dark, Vector3(0, y, 0), b)
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(8.1, 0), Vector2(8.2, 0.8), Vector2(7.6, 1.4), Vector2(3.0, 2.2), Vector2(0, 2.3)], w, Vector3(0, 20.0, 0), "laundry_lid", 28)
	MeshGen.rbox(Vector3(3.0, 1.0, 1.2), 0.4, dark, Vector3(0, 22.6, 0), b)
	# a sock and a T-shirt sleeve poking out under the lid
	var sock := PackedVector3Array([Vector3(5.6, 20.2, 2.6), Vector3(7.8, 19.0, 3.4), Vector3(8.6, 16.4, 3.8), Vector3(8.8, 14.0, 4.6)])
	MeshGen.inst(MeshGen.tube(sock, 0.8, 8, "laundry_sock"), RoomMats.towel(Color(0.95, 0.45, 0.4)), Vector3.ZERO, b)
	MeshGen.rbox(Vector3(5.0, 6.0, 0.6), 0.3, RoomMats.towel(Color(0.4, 0.6, 0.95)), Vector3(-4.0, 17.6, 7.4), b).rotation = Vector3(0.2, 0.5, 0.15)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.0, 2.4, 3.6), 0.45, dark, Vector3(s * 7.7, 15.0, 0), b)
	PropCatalog.cyl_collider(b, 7.4, 22.3, Vector3(0, 11.15, 0))


## Bathroom scale (low enough to hop onto).
static func _scale(b: Node3D) -> void:
	var white := Mats.toy(Color("#2f3a46"), 0.25, "gloss")
	PropCatalog.solid(b, Vector3(11.0, 1.4, 12.0), Vector3(0, 0.7, 0), white, 0.6)
	MeshGen.rbox(Vector3(5.0, 0.2, 2.4), 0.1, RoomMats.black_glass(), Vector3(0, 1.45, -3.2), b)
	MeshGen.inst(MeshGen.text_mesh("0.0", 1.4, 0.05), Mats.emissive(Color(0.5, 1.0, 0.8), 1.4), Vector3(0, 1.58, -3.2), b).rotation.x = -PI * 0.5
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(3.6, 0.15, 5.0), 0.1, Mats.toy(Color(0.75, 0.78, 0.82), 0.6, "rubber"), Vector3(s * 2.6, 1.45, 2.0), b)


## Fluffy bath mat (rounded, bevelled collider like the rug).
static func _bath_mat(b: Node3D, params: Dictionary) -> void:
	var s: Array = params.get("size", [30, 20])
	var w := float(s[0])
	var d := float(s[1])
	var h := 0.4
	var m := RoomMats.bath_mat(Color(str(params.get("color", "#8fd0d8"))))
	MeshGen.inst(MeshGen.blob(Vector3(w, h * 2.0, d), 6.0, 0.0, 28), m, Vector3(0, 0.05, 0), b)
	var bev := 1.0
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = PackedVector3Array([
		Vector3(-w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, d * 0.5), Vector3(-w * 0.5, 0, d * 0.5),
		Vector3(-w * 0.5 + bev, h, -d * 0.5 + bev), Vector3(w * 0.5 - bev, h, -d * 0.5 + bev),
		Vector3(w * 0.5 - bev, h, d * 0.5 - bev), Vector3(-w * 0.5 + bev, h, d * 0.5 - bev),
	])
	cs.shape = sh
	b.add_child(cs)


## Glass-and-chrome wall shelf (pos.y = shelf top, wall at -Z) with bottles and a little plant.
static func _wall_shelf(b: Node3D, params: Dictionary) -> void:
	var W: float = params.get("width", 26.0)
	var chrome := RoomMats.chrome()
	PropCatalog.solid(b, Vector3(W, 0.8, 7.0), Vector3(0, -0.4, 3.5), Mats.toy(Color(0.86, 0.94, 0.95), 0.05, "gloss"), 0.3)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.6, 3.0, 5.0), 0.25, chrome, Vector3(s * (W * 0.5 - 3.0), -2.0, 2.5), b)
	var cols := [Color(0.95, 0.5, 0.7), Color(0.4, 0.75, 0.85), Color(1.0, 0.8, 0.3), Color(0.6, 0.85, 0.5)]
	for i in 4:
		var x := -W * 0.5 + 3.5 + i * 4.2
		var hh := 5.0 + (i % 2) * 1.6
		HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.3, 0), Vector2(1.4, hh * 0.7), Vector2(0.6, hh), Vector2(0.6, hh + 0.8), Vector2(0, hh + 0.8)], Mats.toy(cols[i], 0.25, "gloss"), Vector3(x, 0, 3.4), "shelf_bottle_%d" % (i % 2), 16)
		MeshGen.rcyl(0.7, 1.0, 0.2, Mats.toy(Color(0.97, 0.97, 0.97), 0.3, "gloss"), Vector3(x, hh + 1.2, 3.4), b, 10)
	var pp := Vector3(W * 0.5 - 4.0, 0, 3.4)
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.5, 0), Vector2(2.0, 3.0), Vector2(0, 3.0)], Mats.toy(Color(0.97, 0.97, 0.96), 0.3, "gloss"), pp, "shelf_pot")
	# the row of bottles and the little pot are solid (two boxes: a toy on the shelf walks around them)
	PropCatalog.box_col(b, Vector3(15.4, 5.6, 2.8), Vector3(-W * 0.5 + 9.8, 2.8, 3.4))
	PropCatalog.box_col(b, Vector3(3.6, 3.0, 3.6), pp + Vector3(0, 1.5, 0))
	for j in 6:
		var a := TAU * float(j) / 6.0
		var lf := MeshGen.inst(MeshGen.blob(Vector3(1.2, 3.4, 0.4), 2.2, 0.0, 10), RoomMats.leaf(), pp + Vector3(cos(a) * 0.8, 4.4 + (j % 2) * 0.6, sin(a) * 0.8), b)
		lf.rotation = Vector3(0.45 * sin(a), -a, 0.45 * cos(a))


# --- movable bathroom things ------------------------------------------------------------------------

static func _paper(i := 0) -> Material:
	return RoomMats.tp_paper(i)


## Hollow toilet roll (cardboard core visible), standing on end; centred, height 3.8.
static func _roll_mesh() -> ArrayMesh:
	return MeshGen.lathe(PackedVector2Array([Vector2(0.8, -1.9), Vector2(1.9, -1.9), Vector2(2.05, -1.6), Vector2(2.05, 1.6), Vector2(1.9, 1.9), Vector2(0.8, 1.9), Vector2(0.78, 1.6), Vector2(0.78, -1.6), Vector2(0.8, -1.9)]), 22, "tp_roll")


static func _tp_roll(b: Node3D, tint := -1) -> void:
	var i := tint if tint >= 0 else int(absf(b.position.x * 7.0 + b.position.z * 3.0)) % 3
	MeshGen.inst(_roll_mesh(), _paper(i), Vector3(0, 1.9, 0), b)
	MeshGen.rcyl(0.8, 3.7, 0.05, Mats.toy(Color(0.72, 0.56, 0.38), 0.85, "matte"), Vector3(0, 1.9, 0), b, 14)
	PropCatalog.cyl_collider(b, 2.0, 3.8, Vector3(0, 1.9, 0))


static func _tp_stack(b: Node3D, params: Dictionary) -> void:
	var rows := int(params.get("rows", 3))
	for row in rows:
		var n := rows - row
		for i in n:
			var r := PropCatalog.make_prop("plastic", 25.0, Color(0.98, 0.98, 0.96), {"phys": "soft"})
			r.position = Vector3((i - (n - 1) * 0.5) * 4.15, row * 3.82 + 0.01, (row % 2) * 0.3)
			_tp_roll(r, (row + i) % 3)
			b.add_child(r)


## Shampoo / bubble bath bottles: 0 tall pink "Bubbly", 1 squat teal pump "Suds", 2 yellow "Fizzy" tube.
static func _shampoo(b: Node3D, kind: int) -> void:
	match kind % 3:
		1:
			var teal := Mats.toy(Color(0.35, 0.75, 0.78), 0.2, "gloss")
			var bottle := HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.8, 0), Vector2(2.2, 0.6), Vector2(2.3, 4.2), Vector2(1.6, 5.4), Vector2(0.7, 5.6), Vector2(0, 5.6)], teal, Vector3.ZERO, "shampoo_1", 20)
			bottle.scale = Vector3(1.0, 1.0, 0.7)
			MeshGen.rcyl(0.45, 2.0, 0.1, Mats.toy(Color(0.97, 0.97, 0.97), 0.3, "gloss"), Vector3(0, 6.6, 0), b, 10)
			MeshGen.rbox(Vector3(2.4, 0.6, 0.8), 0.25, Mats.toy(Color(0.97, 0.97, 0.97), 0.3, "gloss"), Vector3(0.7, 7.7, 0), b)
			var lb := MeshGen.inst(HouseProps.label_cyl(2.32, 2.4, HouseArt.R["shampoo_1"], PI * 0.9, 12), RoomMats.art(0.3, true), Vector3(0, 2.4, 0), b)
			lb.scale = Vector3(1.0, 1.0, 0.7)
			PropCatalog.cyl_collider(b, 2.0, 7.8, Vector3(0, 3.9, 0))
		2:
			var yel := Mats.toy(Color(1.0, 0.82, 0.25), 0.25, "gloss")
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.4, 0), Vector2(1.6, 0.4), Vector2(1.5, 7.0), Vector2(1.0, 7.6), Vector2(0, 7.7)], yel, Vector3(0, 1.4, 0), "shampoo_2", 18)
			MeshGen.rcyl(1.4, 1.4, 0.4, Mats.toy(Color(0.9, 0.3, 0.45), 0.3, "gloss"), Vector3(0, 0.7, 0), b, 16)
			MeshGen.inst(HouseProps.label_cyl(1.56, 3.6, HouseArt.R["shampoo_2"], PI, 12), RoomMats.art(0.3, true), Vector3(0, 5.0, 0), b)
			PropCatalog.cyl_collider(b, 1.5, 9.0, Vector3(0, 4.5, 0))
		_:
			var pink := Mats.toy(Color(0.96, 0.5, 0.72), 0.2, "gloss")
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.6, 0), Vector2(1.8, 0.5), Vector2(1.8, 7.4), Vector2(1.2, 8.8), Vector2(0.8, 9.2), Vector2(0, 9.2)], pink, Vector3.ZERO, "shampoo_0", 20)
			MeshGen.rcyl(0.95, 1.6, 0.4, Mats.toy(Color(0.97, 0.97, 0.97), 0.3, "gloss"), Vector3(0, 9.9, 0), b, 14)
			MeshGen.inst(HouseProps.label_cyl(1.82, 4.2, HouseArt.R["shampoo_0"], PI, 12), RoomMats.art(0.3, true), Vector3(0, 4.0, 0), b)
			PropCatalog.cyl_collider(b, 1.8, 10.7, Vector3(0, 5.35, 0))


static func _soap(b: Node3D) -> void:
	var pink := Mats.toy(Color(1.0, 0.72, 0.78), 0.3, "gloss")
	PropCatalog.solid(b, Vector3(4.0, 1.4, 2.6), Vector3(0, 0.7, 0), pink, 0.65)
	MeshGen.inst(MeshGen.extrude(MeshGen.heart_poly(1.3), 0.1, 0.04, "soap_heart"), Mats.toy(Color(1.0, 0.85, 0.88), 0.3, "gloss"), Vector3(0, 1.42, 0), b).rotation.x = -PI * 0.5


static func _toothbrush_cup(b: Node3D) -> void:
	var cup := Mats.toy(Color(0.45, 0.78, 0.86), 0.2, "gloss")
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.4, 0), Vector2(1.6, 0.3), Vector2(1.75, 4.0), Vector2(1.55, 4.1), Vector2(1.4, 0.8), Vector2(0, 0.8)], cup, Vector3.ZERO, "tb_cup", 18)
	var cols := [Color(0.95, 0.35, 0.4), Color(0.3, 0.75, 0.45)]
	for i in 2:
		var tilt := Basis(Vector3.FORWARD, 0.25 if i == 0 else -0.3) * Basis(Vector3.RIGHT, 0.12 * (i * 2 - 1))
		var base := Vector3(0.5 if i == 0 else -0.5, 1.0, 0.2 * (i * 2 - 1))
		var handle := MeshGen.rcyl(0.25, 7.5, 0.1, Mats.toy(cols[i], 0.3, "gloss"), base + tilt * Vector3(0, 3.75, 0), b, 8)
		handle.basis = tilt
		var head := MeshGen.rbox(Vector3(0.7, 1.6, 0.5), 0.2, Mats.toy(Color(0.97, 0.97, 0.98), 0.6, "matte"), base + tilt * Vector3(0, 7.2, 0.35), b)
		head.basis = tilt
	PropCatalog.cyl_collider(b, 1.7, 4.1, Vector3(0, 2.05, 0))


## Rubber duck (faces +Z). size scales the whole duck (1 = 5.5 units long).
static func _duck(b: Node3D, size: float) -> void:
	var yel := Mats.toy(Color(1.0, 0.84, 0.16), 0.35, "rubber")
	var orange := Mats.toy(Color(1.0, 0.5, 0.12), 0.35, "rubber")
	var black := Mats.toy(Color(0.08, 0.08, 0.1), 0.2, "gloss")
	var s := size
	MeshGen.inst(MeshGen.blob(Vector3(3.6, 2.8, 4.8) * s, 2.3, 0.0, 18), yel, Vector3(0, 1.5, -0.2) * s, b)
	var tail := MeshGen.inst(MeshGen.blob(Vector3(1.6, 1.6, 1.4) * s, 2.2, 0.0, 10), yel, Vector3(0, 2.5, -2.4) * s, b)
	tail.rotation.x = 0.6
	MeshGen.sphere(1.35 * s, yel, Vector3(0, 3.9, 1.2) * s, b, 16)
	var beak := MeshGen.inst(MeshGen.blob(Vector3(1.4, 0.55, 1.3) * s, 2.4, 0.0, 10), orange, Vector3(0, 3.6, 2.6) * s, b)
	beak.rotation.x = 0.1
	for x in [-0.6, 0.6]:
		MeshGen.sphere(0.24 * s, black, Vector3(x, 4.35, 2.2) * s, b, 8)
	for x in [-1.75, 1.75]:
		var wing := MeshGen.inst(MeshGen.blob(Vector3(0.6, 1.6, 2.4) * s, 2.2, 0.0, 10), yel, Vector3(x, 1.8, -0.3) * s, b)
		wing.rotation.x = -0.25
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new()
	sh.radius = 1.5 * s
	sh.height = 4.6 * s
	cs.shape = sh
	cs.position = Vector3(0, 1.6, 0) * s
	cs.rotation.x = PI * 0.5
	b.add_child(cs)
	var hs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.3 * s
	hs.shape = sp
	hs.position = Vector3(0, 3.9, 1.2) * s
	b.add_child(hs)


static func _towel_stack(b: Node3D, rng: RandomNumberGenerator) -> void:
	var cols := [Color("#2b8f93"), Color("#e0604c"), Color("#e0a83a"), Color("#6a5aa8")]
	var y := 0.0
	for i in 3:
		var c: Color = cols[(i + rng.randi() % 4) % 4]
		var tw := 12.0 - i * 0.6
		var th := 1.8
		var tm := MeshGen.rbox(Vector3(tw, th, 7.0), 0.8, RoomMats.towel(c), Vector3(rng.randf_range(-0.4, 0.4), y + th * 0.5, 0), b)
		tm.rotation.y = rng.randf_range(-0.08, 0.08)
		MeshGen.rbox(Vector3(0.5, th + 0.04, 7.04), 0.2, RoomMats.towel(c.lightened(0.45)), Vector3(tw * 0.5 - 1.6, y + th * 0.5, 0), b)
		y += th
	PropCatalog.box_col(b, Vector3(12.0, y, 7.0), Vector3(0, y * 0.5, 0))


static func _toilet_brush(b: Node3D) -> void:
	var white := Mats.toy(Color(0.97, 0.97, 0.96), 0.25, "gloss")
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.9, 0), Vector2(2.0, 0.3), Vector2(1.8, 5.6), Vector2(1.9, 5.8), Vector2(0, 5.8)], white, Vector3.ZERO, "brush_holder", 18)
	MeshGen.rcyl(0.3, 7.0, 0.1, white, Vector3(0, 8.8, 0), b, 8)
	MeshGen.sphere(0.65, Mats.toy(Color(0.35, 0.75, 0.8), 0.3, "gloss"), Vector3(0, 12.5, 0), b, 10)
	PropCatalog.cyl_collider(b, 1.9, 12.8, Vector3(0, 6.4, 0))
