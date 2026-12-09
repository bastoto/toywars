class_name InteractItem
extends Interactable
## An item revealed inside an open container ("<container_id>.item", verb collect). Its look comes from
## the item id (key, gear, button, battery, coin, letter, photo, walkie...); unknown ids show a gold star.
## Collecting it empties the container and records {collected: true, item: <item_id>} on "<cid>.item".

var container_id := ""
var item_id := ""
var _bob: Tween


static func make(cid: String, item: String) -> InteractItem:
	var it := InteractItem.new()
	it.container_id = cid
	it.item_id = item
	it.id = cid + ".item"
	it.set_meta("item_id", item)
	it.label = item.capitalize()
	it.phrases = {"collect": "Take it"}
	it.reach = 5.0
	it.target_radius = 1.0
	it.priority = 0.6       # wins over its container (aiming into an open fridge picks the item)
	it.focus = Vector3(0, 0.6, 0)
	return it


func _ready() -> void:
	_build()
	super._ready()
	# a gentle bob and turn so it reads as "something to take" (only while shown)
	var vis := get_child(0) as Node3D
	if vis and DisplayServer.get_name() != "headless":
		_bob = create_tween().set_loops()
		_bob.tween_property(vis, "position:y", 0.25, 0.9).set_trans(Tween.TRANS_SINE)
		_bob.tween_property(vis, "position:y", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
		vis.rotation.y = randf() * TAU


func default_state() -> Dictionary:
	return {}


func primary_verb() -> String:
	if bool(state.get("collected", false)) and str(state.get("item", "")) == item_id:
		return ""
	return "collect"


func perform(verb: String, actor: Pawn) -> bool:
	if verb != "collect":
		return false
	var at := focus_global()
	Interact.collect_item(container_id, actor)
	Fx.burst(at, Color(1.0, 0.85, 0.35), 0.6)
	Sfx.play_at("item_collect", at, 0.0)
	return true


func _build() -> void:
	var vis := Node3D.new()
	add_child(vis)
	var k := item_id.to_lower()
	var gold := Mats.toy(Color(1.0, 0.78, 0.22), 0.2, "metal")
	if k.contains("key"):
		var bow := MeshGen.torus(0.18, 0.36, gold, Vector3(0, 0.8, 0), vis)
		bow.rotation.x = PI * 0.5
		MeshGen.rbox(Vector3(0.14, 0.9, 0.12), 0.04, gold, Vector3(0, 0.25, 0), vis)
		MeshGen.rbox(Vector3(0.24, 0.1, 0.12), 0.03, gold, Vector3(0.12, -0.1, 0), vis)
		MeshGen.rbox(Vector3(0.18, 0.1, 0.12), 0.03, gold, Vector3(0.1, 0.08, 0), vis)
	elif k.contains("gear"):
		var g := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(10, 0.5, 0.4), 0.14, 0.03, "item_gear"), Mats.toy(Color(0.86, 0.66, 0.3), 0.25, "metal"), Vector3(0, 0.55, 0), vis)
		g.rotation.x = -0.5
		MeshGen.rcyl(0.12, 0.2, 0.04, Mats.toy(Color(0.3, 0.3, 0.32), 0.3, "metal"), Vector3(0, 0.55, 0.02), vis, 10).rotation.x = PI * 0.5 - 0.5
	elif k.contains("button"):
		var b := MeshGen.rcyl(0.45, 0.16, 0.06, Mats.toy(Color(0.2, 0.13, 0.08), 0.3, "gloss"), Vector3(0, 0.5, 0), vis, 20)
		b.rotation.x = PI * 0.5 - 0.4
		for i in 4:
			var a := TAU * i / 4.0 + PI * 0.25
			var h := MeshGen.rcyl(0.07, 0.2, 0.02, Mats.toy(Color(0.05, 0.04, 0.03), 0.6, "matte"), Vector3(cos(a) * 0.14, 0.5 + sin(a) * 0.14 * cos(0.4), sin(a) * 0.14 * sin(0.4) + 0.02), vis, 8)
			h.rotation.x = PI * 0.5 - 0.4
	elif k.contains("battery"):
		var c := MeshGen.rcyl(0.22, 0.9, 0.05, Mats.toy(Color(0.15, 0.15, 0.17), 0.3, "gloss"), Vector3(0, 0.2, 0), vis, 16)
		c.rotation.z = PI * 0.5
		var cap := MeshGen.rcyl(0.23, 0.3, 0.05, Mats.toy(Color(0.95, 0.62, 0.15), 0.3, "gloss"), Vector3(0.32, 0.2, 0), vis, 16)
		cap.rotation.z = PI * 0.5
	elif k.contains("coin"):
		var c2 := MeshGen.rcyl(0.4, 0.1, 0.03, gold, Vector3(0, 0.5, 0), vis, 22)
		c2.rotation.x = PI * 0.5
	elif k.contains("photo"):
		var frame := MeshGen.rbox(Vector3(1.2, 0.05, 1.0), 0.02, Mats.toy(Color(0.95, 0.92, 0.84), 0.6, "matte"), Vector3(0, 0.1, 0), vis)
		frame.rotation = Vector3(0.12, 0.3, 0.05)
		var pic := MeshGen.rbox(Vector3(0.95, 0.06, 0.62), 0.02, Mats.toy(Color(0.35, 0.62, 0.85), 0.5, "matte"), Vector3(0, 0.12, -0.04), frame)
		MeshGen.rbox(Vector3(0.95, 0.07, 0.22), 0.02, Mats.toy(Color(0.4, 0.7, 0.35), 0.5, "matte"), Vector3(0, 0.0, 0.2), pic)
		MeshGen.sphere(0.1, Mats.toy(Color(1.0, 0.85, 0.3), 0.5, "matte"), Vector3(0.28, 0.04, -0.12), pic, 8)
	elif k.contains("letter") or k.contains("note") or k.contains("map"):
		var paper := Mats.toy(Color(0.93, 0.9, 0.8), 0.8, "matte")
		var sheet := MeshGen.rbox(Vector3(1.1, 0.04, 0.8), 0.02, paper, Vector3(0, 0.1, 0), vis)
		sheet.rotation = Vector3(0.1, 0.3, 0.05)
		MeshGen.rbox(Vector3(0.24, 0.05, 0.24), 0.04, Mats.toy(Color(0.8, 0.15, 0.18), 0.3, "gloss"), Vector3(0, 0.14, 0), vis)
	elif k.contains("walkie"):
		MeshGen.rbox(Vector3(0.5, 0.9, 0.25), 0.08, Mats.toy(Color(0.95, 0.75, 0.15), 0.3, "gloss"), Vector3(0, 0.45, 0), vis)
		MeshGen.cylinder(0.04, 0.7, Mats.toy(Color(0.15, 0.15, 0.17), 0.4, "matte"), Vector3(0.15, 1.2, 0), vis)
		MeshGen.rbox(Vector3(0.36, 0.24, 0.04), 0.03, Mats.toy(Color(0.2, 0.2, 0.22), 0.6, "matte"), Vector3(0, 0.62, 0.13), vis)
	else:
		var st := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 0.55, 0.24), 0.16, 0.05, "item_star"), Mats.toy(Color(1.0, 0.8, 0.2), 0.25, "gloss"), Vector3(0, 0.6, 0), vis)
		st.rotation.x = 0.0
	vis.scale = Vector3.ONE * 1.5 # readable at toy scale (a trooper is 1.8 tall)
	for c in vis.get_children():
		if c is MeshInstance3D:
			highlight_meshes.append(c)
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
