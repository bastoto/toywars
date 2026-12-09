extends Interactable
## A door of the apartment (hallway.door_bedroom / door_kitchen / door_bathroom / door_living_room), built
## by the hallway's shell on its side of the opening (HouseShell.doorway). Hinged leaf on a kinematic body:
## it swings open (ajar, vehicles pass) or shut.
## State: {open: bool, crawl: bool}.
##   - open: the leaf stands ajar (its `ajar` angle).
##   - closed + crawl: the leaf hangs 2.6 above the floor (cartoon licence: a toy-sized gap under the door,
##     the trooper walks / crawls through, vehicles and big toys do not).
##   - closed, no crawl: a draught-excluder snake lies across the gap: the opening is shut.
## The story keeps a passage shut with Interact.set_locked(id, true, reason) (the verbs are refused) and
## sets the pose with Interact.set_state(id, {open, crawl}).
## Loaded on demand (no class_name): the versus maps never compile it.

const GAP := 2.6                   ## crawl gap under a closed door (trooper: 1.8 tall)

var side := 1.0                    ## hinge side along the doorway frame's x (+1 / -1)
var ajar := 62.0                   ## open angle (deg)
var ow := 30.0                     ## opening width / height
var oh := 72.0
var theme := "bedroom"             ## whose paint the leaf wears
var default_open := true
var default_crawl := true

var pivot: Node3D
var stopper: Node3D
var _stop_cs: CollisionShape3D
var _tween: Tween


## Builds the door in a doorway frame (x along the wall, y up, z out of the room: the room is z < 0).
static func make(root: Node3D, lid: String, width: float, height: float, leaf_theme: String, hinge: float, ajar_deg: float,
		open := true, crawl := true) -> Node3D:
	var d: Node3D = load("res://src/map/house/door_interact.gd").new()
	d.local_id = lid
	d.name = "Door_" + lid
	d.label = "Door"
	d.phrases = {"open": "Open the door", "close": "Close the door"}
	d.ow = width
	d.oh = height
	d.theme = leaf_theme
	d.side = hinge
	d.ajar = ajar_deg
	d.default_open = open
	d.default_crawl = crawl
	d.reach = 7.0
	d.target_radius = 3.0
	d._build()   # (built before it enters the tree: _ready registers and applies the state)
	root.add_child(d)
	return d


func default_state() -> Dictionary:
	return {"open": default_open, "crawl": default_crawl}


func primary_verb() -> String:
	return "close" if bool(state.get("open", default_open)) else "open"


## The bottom corner of the free edge: what a toy can push.
func focus_global() -> Vector3:
	var lw := ow - 1.8
	return pivot.global_transform * Vector3(-side * (lw - 2.0), GAP + 1.5, 0.0)


func perform(verb: String, _actor: Pawn) -> bool:
	match verb:
		"open":
			Interact.set_state(id, {"open": true})
		"close":
			Interact.set_state(id, {"open": false})
		_:
			return false
	return true


func _angle(open: bool) -> float:
	return -side * deg_to_rad(ajar) if open else 0.0


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var open := bool(s.get("open", default_open))
	var crawl := bool(s.get("crawl", default_crawl))
	var blocked := not open and not crawl
	stopper.visible = blocked
	_stop_cs.set_deferred("disabled", not blocked)
	if _tween:
		_tween.kill()
	var target := _angle(open)
	if instant or not is_inside_tree():
		pivot.rotation.y = target
		return
	if open == bool(old.get("open", default_open)):
		return
	_tween = create_tween()
	if open:
		_tween.tween_property(pivot, "rotation:y", target, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		InteractFx.sound("door_creak", focus_global(), -4.0)
	else:
		_tween.tween_property(pivot, "rotation:y", target, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_callback(func() -> void: InteractFx.sound("door_close", focus_global(), -2.0))


## The house door (same panels, lever and hinges as the room doors) on a hinge pivot; the leaf's lower edge
## leaves the crawl gap. A fabric draught-excluder snake closes the gap when crawling is not allowed.
func _build() -> void:
	var lw := ow - 1.8
	var lh := oh - GAP - 0.4
	var door := RoomMats.door(theme)
	var brass := RoomMats.brass()
	pivot = Node3D.new()
	pivot.name = "Hinge"
	pivot.position = Vector3(side * (ow * 0.5 - 0.9), GAP, -0.9)
	pivot.rotation.y = _angle(default_open)
	add_child(pivot)
	var cx := -side * lw * 0.5
	var leaf := Interactable.part(pivot)
	MeshGen.rbox(Vector3(lw, lh, 1.2), 0.4, door, Vector3(cx, lh * 0.5, 0), leaf)
	for f in [-1.0, 1.0]:
		for py in [lh * 0.28, lh * 0.72]:
			MeshGen.rbox(Vector3(lw * 0.73, lh * 0.36, 0.6), 0.6, door, Vector3(cx, py, f * 0.7), leaf)
			MeshGen.rbox(Vector3(lw * 0.63, lh * 0.32, 0.5), 0.8, door, Vector3(cx, py, f * 1.0), leaf)
		var hx := -side * (lw - 4.0)
		MeshGen.rcyl(1.3, 0.8, 0.3, brass, Vector3(hx, lh * 0.5 - 2.0, f * 0.9), leaf, 14).rotation.x = PI * 0.5
		var lever := MeshGen.rbox(Vector3(5.0, 1.0, 1.0), 0.45, brass, Vector3(hx + side * 2.0, lh * 0.5 - 2.0, f * 1.8), leaf)
		lever.rotation.z = -0.06
	for hy in [10.0, lh - 10.0]:
		MeshGen.rcyl(0.6, 4.0, 0.2, brass, Vector3(side * 0.2, hy, 0), leaf, 10)
	for mi in Interactable.merge_part(leaf):
		highlight_meshes.append(mi)
	var body := Interactable.moving_body(pivot, Vector3(lw, lh, 1.4), Vector3(cx, lh * 0.5, 0))
	bodies.append(body)
	# draught excluder: a stuffed fabric snake across the gap (shown only when the door is shut tight)
	stopper = Node3D.new()
	stopper.name = "DraughtExcluder"
	stopper.position = Vector3(0, 0, -1.9)
	add_child(stopper)
	var fab := Mats.surface("fabric", Color.WHITE, {"tint": Color("#7a4b8c")})
	var snake := MeshGen.cylinder(1.35, lw - 0.6, fab, Vector3(0, 1.35, 0), stopper, -1.0, 12)
	snake.rotation.z = PI * 0.5
	for sx in [-1.0, 1.0]:
		MeshGen.sphere(1.35, fab, Vector3(sx * (lw * 0.5 - 0.3), 1.35, 0), stopper, 10)
	MeshGen.sphere(0.35, Mats.toy(Color(0.1, 0.1, 0.12), 0.3, "gloss"), Vector3(lw * 0.5 + 0.2, 2.0, -0.9), stopper, 8)
	MeshGen.sphere(0.35, Mats.toy(Color(0.1, 0.1, 0.12), 0.3, "gloss"), Vector3(lw * 0.5 + 0.2, 2.0, 0.9), stopper, 8)
	Interactable.merge_part(stopper)
	var sb := StaticBody3D.new()
	sb.collision_layer = Layers.WORLD
	sb.collision_mask = 0
	stopper.add_child(sb)
	_stop_cs = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(ow, GAP + 1.0, 4.0)
	_stop_cs.shape = box
	_stop_cs.position = Vector3(0, (GAP + 1.0) * 0.5, 0.9)
	sb.add_child(_stop_cs)
	var closed := not default_open and not default_crawl
	stopper.visible = closed
	_stop_cs.disabled = not closed
	focus = Vector3.ZERO
