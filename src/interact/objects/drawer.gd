class_name DrawerInteract
extends Interactable
## A sliding drawer (kitchen.drawer_<n>; later desk and hall-cabinet drawers). It runs out on its
## slides with a wooden rumble and a rattle of what's inside (a cutlery tray, odds and ends), and it is a
## container. Open, it is a step toys can stand in.
## Funny: shut it with a toy standing in it and the drawer's spring flings the toy out (boing).
## State: {open: bool}.

var travel := 11.0                 ## how far it slides out (+Z)
var size := Vector3(17.6, 4.4, 16.0) ## front width, front height, box depth
var front := Vector3.ZERO          ## centre of the front panel (closed, local to the parent)
var front_mat: Material
var junk := "cutlery"              ## what's inside: cutlery | stationery | none

var box: Node3D                    ## the sliding part
var _tween: Tween


static func build(b: Node3D, lid: String, front_center: Vector3, sz: Vector3, mat: Material, contents := "cutlery") -> DrawerInteract:
	var d := DrawerInteract.new()
	d.local_id = lid
	d.label = "Drawer"
	d.phrases = {"open": "Open the drawer", "close": "Close the drawer"}
	d.name = "Drawer_" + lid
	d.front = front_center
	d.size = sz
	d.front_mat = mat
	d.junk = contents
	d.container = true
	d.reach = 7.0
	d.target_radius = 2.6
	d.travel = minf(sz.z * 0.7, 11.0)
	b.add_child(d)
	d._build()
	return d


func default_state() -> Dictionary:
	return {"open": false}


func primary_verb() -> String:
	return "close" if bool(state.get("open", false)) else "open"


func focus_global() -> Vector3:
	return box.global_transform * Vector3(0, 0, 0.9)


func perform(verb: String, _actor: Pawn) -> bool:
	match verb:
		"open":
			Interact.set_state(id, {"open": true})
			Interact.schedule_auto_close(id)
		"close":
			# the funny bit: whoever stands in the drawer gets flung out by its spring
			for pw in pawns_in_box(box, Vector3(0, -size.y * 0.5 + 1.6, -size.z * 0.5 - 0.4), Vector3(size.x * 0.5, 1.8, size.z * 0.5)):
				pw.velocity = global_basis.z * 9.0 + Vector3.UP * 19.0
				Sfx.play_at("drawer_boing", pw.global_position, 0.0)
			Interact.set_state(id, {"open": false})
		_:
			return false
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var open := bool(s.get("open", false))
	var target := front.z + (travel if open else 0.0)
	if _tween:
		_tween.kill()
	if instant or not is_inside_tree():
		box.position.z = target
		return
	if open == bool(old.get("open", false)):
		return
	_tween = create_tween()
	if open:
		_tween.tween_property(box, "position:z", target, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		InteractFx.sound("drawer_open", focus_global())
	else:
		_tween.tween_property(box, "position:z", target, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_callback(func() -> void: InteractFx.sound("drawer_close", focus_global()))


func _build() -> void:
	var w := size.x
	var h := size.y
	var dep := size.z
	box = Node3D.new()
	box.name = "Box"
	box.position = front
	add_child(box)
	var chrome := RoomMats.chrome()
	var wood := PropCatalog.wood(Color(0.92, 0.82, 0.64), false)
	# front (same look as its neighbours) + handle
	InteractFx.box(Vector3(w, h, 0.8), 0.35, front_mat, Vector3.ZERO, box)
	InteractFx.box(Vector3(w * 0.38, 0.7, 0.7), 0.3, chrome, Vector3(0, 0, 0.75), box)
	# the box behind it: bottom, sides, back (light wood)
	var iw := w - 1.6
	var ih := h - 0.8
	var zc := -0.4 - dep * 0.5
	InteractFx.box(Vector3(iw, 0.4, dep), 0.1, wood, Vector3(0, -h * 0.5 + 0.6, zc), box)
	for s in [-1.0, 1.0]:
		InteractFx.box(Vector3(0.4, ih, dep), 0.1, wood, Vector3(s * (iw * 0.5 - 0.2), -0.2, zc), box)
	InteractFx.box(Vector3(iw, ih, 0.4), 0.1, wood, Vector3(0, -0.2, -0.4 - dep + 0.2), box)
	var floor_y := -h * 0.5 + 0.8
	match junk:
		"cutlery":
			_cutlery(iw, dep, floor_y, zc)
		"stationery":
			_stationery(iw, dep, floor_y, zc)
	# collider: floor, sides, back, front (rides the drawer; toys can stand in it once it's open)
	var body := Interactable.moving_body(box, Vector3(iw, 0.4, dep), Vector3(0, -h * 0.5 + 0.6, zc))
	Interactable.add_box(body, Vector3(w, h, 0.8), Vector3.ZERO)
	for s in [-1.0, 1.0]:
		Interactable.add_box(body, Vector3(0.4, ih, dep), Vector3(s * (iw * 0.5 - 0.2), -0.2, zc))
	Interactable.add_box(body, Vector3(iw, ih, 0.4), Vector3(0, -0.2, -0.4 - dep + 0.2))
	bodies.append(body)
	item_anchor = Node3D.new()
	item_anchor.position = Vector3(iw * 0.18, floor_y + 0.1, -3.2)
	box.add_child(item_anchor)
	var merged := Interactable.merge_part(box)
	for mi in merged:
		if mi.material_override == front_mat or mi.material_override == chrome:
			highlight_meshes.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if mi.material_override == wood else mi.cast_shadow


## A cutlery tray: dividers, spoons, forks, knives.
func _cutlery(iw: float, dep: float, y: float, zc: float) -> void:
	var tray := Mats.toy(Color(0.35, 0.62, 0.72), 0.4, "satin")
	var tw := iw * 0.6
	var tx := -iw * 0.5 + tw * 0.5 + 0.4
	InteractFx.box(Vector3(tw, 0.25, dep - 1.0), 0.08, tray, Vector3(tx, y + 0.1, zc), box)
	for k in 4:
		InteractFx.box(Vector3(0.25, 1.4, dep - 1.0), 0.08, tray, Vector3(tx - tw * 0.5 + tw * k / 3.0, y + 0.8, zc), box)
	var steel := RoomMats.chrome()
	for k in 3:
		var cx := tx - tw * 0.5 + tw * (k + 0.5) / 3.0
		for j in 3:
			var x := cx - 0.9 + j * 0.9
			InteractFx.box(Vector3(0.32, 0.12, dep - 5.0), 0.05, steel, Vector3(x, y + 0.35 + j * 0.13, zc + 0.6), box)
			match k:
				0: MeshGen.sphere(0.5, steel, Vector3(x, y + 0.4 + j * 0.13, zc - dep * 0.5 + 2.6), box, 8).scale = Vector3(0.9, 0.3, 1.4)
				1: InteractFx.box(Vector3(0.75, 0.12, 2.2), 0.05, steel, Vector3(x, y + 0.36 + j * 0.13, zc - dep * 0.5 + 2.8), box)
				_: InteractFx.box(Vector3(0.5, 0.1, 3.2), 0.05, steel, Vector3(x, y + 0.36 + j * 0.13, zc - dep * 0.5 + 3.2), box)
	# odds and ends beside the tray: rubber bands, a battery, a birthday candle
	var bx := tx + tw * 0.5 + (iw - tw) * 0.5 - 0.6
	MeshGen.torus(0.5, 0.7, Mats.toy(Color(0.9, 0.35, 0.3), 0.6, "matte"), Vector3(bx, y + 0.1, zc + 3.0), box)
	MeshGen.torus(0.45, 0.62, Mats.toy(Color(0.95, 0.75, 0.2), 0.6, "matte"), Vector3(bx + 0.4, y + 0.2, zc + 2.4), box)
	var bat := MeshGen.rcyl(0.5, 1.9, 0.1, Mats.toy(Color(0.15, 0.15, 0.17), 0.3, "gloss"), Vector3(bx, y + 0.5, zc - 2.0), box, 12)
	bat.rotation.x = PI * 0.5
	var cand := MeshGen.rcyl(0.22, 2.4, 0.05, Mats.toy(Color(0.95, 0.5, 0.75), 0.4, "satin"), Vector3(bx - 0.2, y + 0.25, zc + 5.5), box, 8)
	cand.rotation.z = PI * 0.5


func _stationery(iw: float, _dep: float, y: float, zc: float) -> void:
	var cols := [Color(0.9, 0.3, 0.27), Color(0.25, 0.55, 0.95), Color(0.35, 0.75, 0.35), Color(1.0, 0.8, 0.2)]
	for k in 4:
		var c := MeshGen.rcyl(0.35, 7.0, 0.1, Mats.toy(cols[k], 0.4, "satin"), Vector3(-iw * 0.3 + k * 1.0, y + 0.35, zc), box, 8)
		c.rotation.x = PI * 0.5
	InteractFx.box(Vector3(5.0, 0.3, 6.5), 0.1, Mats.toy(Color(0.96, 0.92, 0.8), 0.8, "matte"), Vector3(iw * 0.2, y + 0.2, zc + 1.0), box)
