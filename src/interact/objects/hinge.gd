extends "res://src/interact/interactable.gd"
## Generic hinged leaf: a lid, a cupboard / cabinet / oven / freezer / microwave / washing-machine door, a
## piano-bench lid. The room builder makes it (make), fills `leaf` (the moving meshes, in pivot space)
## and calls finish(). Optional collider boxes ride the leaf. It can be a container (item at item_anchor).
## State: {open: bool}. Verbs open / close. In versus objects shut themselves after a while (auto_close).
##
## Scripts here are loaded on first use only (no class_name dependencies from boot-time code).

var axis := Vector3.UP              ## hinge axis (pivot space)
var open_angle := -1.7              ## radians about axis when open
var open_time := 0.5
var close_time := 0.32
var snd_open := "cupboard_open"
var snd_close := "cupboard_close"
var grab := Vector3.ZERO            ## the handle / grab point, in leaf space (focus follows the leaf)
var leaf: Node3D                    ## rotates
var hold_open_for := 0.0
var verb_open := "open"             ## a sofa cushion: pull / push
var verb_close := "close"            ## > 0: closes by itself after this many seconds (e.g. the bin pedal)
var clear_box := AABB()             ## (parent space) a lid that would shut on a toy standing here stays up (toy chest)
var _tween: Tween


## pivot: hinge position in `b` space; axis: hinge axis in pivot space.
static func make(b: Node3D, lid: String, label_: String, pivot: Vector3, axis_: Vector3, angle: float, phrases_: Dictionary) -> Node3D:
	var h: Node3D = load("res://src/interact/objects/hinge.gd").new()
	h.local_id = lid
	h.label = label_
	h.name = "Hinge_" + lid
	h.position = pivot
	h.axis = axis_.normalized()
	h.open_angle = angle
	h.phrases = phrases_
	h.reach = 7.0
	h.target_radius = 2.4
	h.leaf = Node3D.new()
	h.leaf.name = "Part"
	h.add_child(h.leaf)
	b.add_child(h)
	return h


## After the builder added meshes to `leaf`: merge them, add colliders (Array of [size, pos] in leaf space).
func finish(colliders := [], highlight_all := true) -> void:
	var merged := merge_part(leaf)
	if highlight_all:
		for mi in merged:
			highlight_meshes.append(mi)
	if not colliders.is_empty():
		var body := moving_body(leaf, colliders[0][0], colliders[0][1])
		for k in range(1, colliders.size()):
			add_box(body, colliders[k][0], colliders[k][1])
		bodies.append(body)


func default_state() -> Dictionary:
	return {"open": false}


func primary_verb() -> String:
	if bool(state.get("open", false)):
		return "" if _toy_inside() else verb_close   # (no "close" prompt while a toy stands in the chest)
	return verb_open


func focus_global() -> Vector3:
	return leaf.global_transform * grab


func perform(verb: String, _actor: Pawn) -> bool:
	if verb == verb_open:
		Interact.set_state(id, {"open": true})
		Interact.schedule_auto_close(id)
	elif verb == verb_close:
		if _toy_inside():
			return false
		Interact.set_state(id, {"open": false})
	else:
		return false
	return true


## A pawn stands where the closing lid would sweep (clear_box): the lid would shut on it and trap it.
func _toy_inside() -> bool:
	if not clear_box.has_volume() or not is_inside_tree():
		return false
	var host := get_parent() as Node3D
	for p in get_tree().get_nodes_in_group("pawns"):
		if p is Node3D and clear_box.has_point(host.to_local((p as Node3D).global_position)):
			return true
	return false


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	if has_meta("steam"):
		_apply_steam(s)
	var open := bool(s.get("open", false))
	var target := Basis(axis, open_angle if open else 0.0)
	if _tween:
		_tween.kill()
	if instant or not is_inside_tree():
		leaf.basis = target
		return
	if open == bool(old.get("open", false)):
		return
	var q0 := leaf.basis.get_rotation_quaternion()
	var q1 := target.get_rotation_quaternion()
	_tween = create_tween()
	var tr_ := Tween.TRANS_BACK if open else Tween.TRANS_QUAD
	var ease_ := Tween.EASE_OUT if open else Tween.EASE_IN
	_tween.tween_method(func(k: float) -> void: leaf.basis = Basis(q0.slerp(q1, k)), 0.0, 1.0, open_time if open else close_time).set_trans(tr_).set_ease(ease_)
	if open:
		InteractFx.sound(snd_open, focus_global())
	else:
		_tween.tween_callback(func() -> void: InteractFx.sound(snd_close, focus_global()))


## Steam on a mirror (bathroom.mirror_cabinet; the room builder sets meta "steam" = [leaf-space centre,
## Vector2 size]). State {steam: bool, steam_text: String (optional, English; tr() gives the French)}:
## a frosted layer over the glass with the message written in it. Cheap: one box with the toy material
## (no transparency) and one Label3D with the same flags as the toys' sleep "z Z" (no new shader variant).
var _steam: Node3D


func _apply_steam(s: Dictionary) -> void:
	# only on the closed glass (the words face the camera: on a door swung open they would float in the air)
	var on := bool(s.get("steam", false)) and not bool(s.get("open", false))
	if not on:
		if _steam:
			_steam.visible = false
		return
	if _steam == null:
		var spec: Array = get_meta("steam")
		var at: Vector3 = spec[0]
		var size: Vector2 = spec[1]
		_steam = Node3D.new()
		_steam.name = "Steam"
		_steam.position = at
		leaf.add_child(_steam)
		MeshGen.rbox(Vector3(size.x, size.y, 0.12), 0.05, Mats.toy(Color(0.84, 0.88, 0.9), 0.85, "satin"), Vector3.ZERO, _steam)
		var lb := Label3D.new()
		lb.name = "Words"
		lb.font_size = 96
		lb.pixel_size = 0.024
		lb.outline_size = 18
		lb.modulate = Color(0.42, 0.55, 0.66, 0.95)
		lb.outline_modulate = Color(0.7, 0.78, 0.84, 0.6)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED # the toys' "z Z" label flags: no new shader variant
		lb.no_depth_test = false
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD
		lb.width = size.x / lb.pixel_size * 0.9
		lb.position = Vector3(0, 0, 0.4)
		_steam.add_child(lb)
	var words := _steam.get_node("Words") as Label3D
	words.text = tr(str(s.get("steam_text", "WE'RE STILL HERE")))
	_steam.visible = true
