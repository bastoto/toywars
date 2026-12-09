extends Interactable
## The hallway's small objects (story contracts, hallway table): one script, three kinds.
##   hallway.radiator_valve  "use"  the red thermostatic head at the radiator's end: a half turn with a
##                                  real valve squeak. State {on: bool} (warm: Bramble's nap spot side quest).
##   hallway.coat_pocket     open   the patch pocket of the kid's raincoat dropped at the foot of the coat
##                                  stand (the grown-ups' coat hangs out of reach): the flap lifts with a
##                                  cloth rustle. Container (an item shows in the pocket). State {open: bool}.
##   hallway.shoe_rack       open   the red trainer at the end of the rack's bottom shelf tips over with a shoe thud,
##                                  showing what was hidden in it. Container. State {open: bool}.
## Built before they enter the tree (make), like the other house objects. Loaded on demand (no class_name).

var kind := ""
var moving: Node3D          ## the part that turns / lifts / tips
var _tween: Tween


## parent: the static body the object sits on; at: position in parent space.
static func make(parent: Node3D, kind_: String, at: Vector3) -> Node3D:
	var o: Node3D = load("res://src/map/house/hall_objects.gd").new()
	o.kind = kind_
	o.position = at
	o.reach = 7.0
	match kind_:
		"valve":
			o.local_id = "radiator_valve"
			o.label = "Radiator valve"
			o.phrases = {"use": "Turn the valve"}
			o.target_radius = 1.8
		"pocket":
			o.local_id = "coat_pocket"
			o.label = "Coat pocket"
			o.phrases = {"open": "Search the pocket", "close": "Close the pocket"}
			o.container = true
			o.target_radius = 2.6
		"rack":
			o.local_id = "shoe_rack"
			o.label = "Trainer"
			o.phrases = {"open": "Look in the shoe", "close": "Stand the shoe up"}
			o.container = true
			o.target_radius = 2.4
	o.name = "Hall_" + str(o.local_id)
	o._build()
	parent.add_child(o)
	return o


func default_state() -> Dictionary:
	return {"on": false} if kind == "valve" else {"open": false}


func primary_verb() -> String:
	if kind == "valve":
		return "use"
	return "close" if bool(state.get("open", false)) else "open"


func perform(verb: String, _actor: Pawn) -> bool:
	match verb:
		"use":
			if kind != "valve":
				return false
			Interact.set_state(id, {"on": not bool(state.get("on", false))})
		"open":
			if kind == "valve":
				return false
			Interact.set_state(id, {"open": true})
			Interact.schedule_auto_close(id)
		"close":
			if kind == "valve":
				return false
			Interact.set_state(id, {"open": false})
		_:
			return false
	return true


func focus_global() -> Vector3:
	return moving.global_transform * focus if moving else global_transform * focus


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var on := bool(s.get("on", false)) if kind == "valve" else bool(s.get("open", false))
	var was := bool(old.get("on", false)) if kind == "valve" else bool(old.get("open", false))
	var target := _pose(on)
	if _tween:
		_tween.kill()
	if instant or not is_inside_tree():
		moving.transform = target
		return
	if on == was:
		return
	_tween = create_tween()
	_tween.tween_property(moving, "transform", target, 0.5 if kind == "valve" else 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	match kind:
		"valve":
			InteractFx.sound("radiator_valve", focus_global(), -4.0)
		"pocket":
			InteractFx.sound("coat_rustle", focus_global(), -2.0)
		"rack":
			InteractFx.sound("shoe_shuffle", focus_global(), -3.0)


## Where `moving` sits when closed / open (on).
func _pose(on: bool) -> Transform3D:
	match kind:
		"valve":
			return Transform3D(Basis(Vector3.UP, PI if on else 0.0), Vector3.ZERO)
		"pocket":
			# the flap hinges at its top edge and lifts outward
			return Transform3D(Basis(Vector3.RIGHT, -1.25 if on else 0.0), Vector3.ZERO)
		_:
			# the trainer tips onto its side, toe towards the hallway
			return Transform3D(Basis(Vector3.FORWARD, -1.45 if on else 0.0), Vector3(-1.4 if on else 0.0, 0.0, 0.0))


func _build() -> void:
	moving = Node3D.new()
	moving.name = "Part"
	add_child(moving)
	match kind:
		"valve":
			_build_valve()
		"pocket":
			_build_pocket()
		"rack":
			_build_rack()


## The radiator's thermostatic valve: chrome body on the pipe, a red ribbed head with a white dial line.
func _build_valve() -> void:
	var chrome := RoomMats.chrome()
	MeshGen.rcyl(0.9, 2.6, 0.2, chrome, Vector3(0, 1.3, 0), self, 14)
	# the elbow into the radiator's end (west)
	MeshGen.rcyl(0.6, 3.4, 0.15, chrome, Vector3(-1.7, 2.0, 0), self, 10).rotation.z = PI * 0.5
	var red := Mats.toy(Color(0.78, 0.16, 0.14), 0.4, "satin")
	var head := MeshGen.rcyl(1.5, 2.8, 0.5, red, Vector3(0, 4.0, 0), moving, 16)
	highlight_meshes.append(head)
	for i in 8:
		var a := TAU * float(i) / 8.0
		MeshGen.rbox(Vector3(0.4, 2.2, 0.5), 0.15, red, Vector3(cos(a) * 1.45, 4.0, sin(a) * 1.45), moving).rotation.y = -a
	MeshGen.rbox(Vector3(0.3, 0.2, 1.3), 0.08, Mats.toy(Color(0.95, 0.95, 0.92), 0.5, "matte"), Vector3(0, 5.45, 0.65), moving)
	focus = Vector3(0, 4.0, 0)


## A patch pocket on the raincoat (built facing +z; the raincoat lies flat, so make() callers tip it up).
func _build_pocket() -> void:
	var cloth := Mats.surface("fabric", Color.WHITE, {"tint": Color("#e3b23c")})
	MeshGen.rbox(Vector3(5.0, 5.2, 0.8), 0.4, cloth, Vector3(0, -2.8, 0), self)
	MeshGen.rbox(Vector3(4.2, 0.4, 0.5), 0.15, RoomMats.soot(), Vector3(0, -0.4, 0.2), self) # the dark opening
	var flap := MeshGen.rbox(Vector3(5.4, 2.4, 0.5), 0.3, cloth, Vector3(0, -1.0, 0.6), moving)
	highlight_meshes.append(flap)
	MeshGen.sphere(0.45, Mats.toy(Color(0.3, 0.2, 0.12), 0.5, "satin"), Vector3(0, -1.6, 0.95), moving, 8) # button
	focus = Vector3(0, -1.0, 0.8)
	item_anchor = Node3D.new()
	item_anchor.position = Vector3(0, -0.2, 1.4)
	add_child(item_anchor)


## A red trainer on the rack's bottom shelf (heel to the wall); open, it lies on its side.
func _build_rack() -> void:
	var red := Mats.toy(Color("#c0392b"), 0.5, "matte")
	var sole := Mats.toy(Color(0.95, 0.94, 0.9), 0.6, "matte")
	var shoe := MeshGen.rbox(Vector3(2.6, 2.4, 7.6), 1.0, red, Vector3(0, 1.5, 0), moving)
	highlight_meshes.append(shoe)
	MeshGen.rbox(Vector3(2.7, 0.6, 7.8), 0.25, sole, Vector3(0, 0.3, 0), moving)
	MeshGen.rbox(Vector3(1.8, 0.3, 2.6), 0.1, RoomMats.soot(), Vector3(0, 2.72, -1.8), moving) # the opening
	var body := Interactable.moving_body(moving, Vector3(2.6, 2.6, 7.6), Vector3(0, 1.3, 0))
	bodies.append(body)
	focus = Vector3(0, 2.0, 1.0)
	item_anchor = Node3D.new()
	item_anchor.position = Vector3(-2.6, 0.2, 0)
	add_child(item_anchor)
