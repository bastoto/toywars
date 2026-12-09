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
	return verb_close if bool(state.get("open", false)) else verb_open


func focus_global() -> Vector3:
	return leaf.global_transform * grab


func perform(verb: String, _actor: Pawn) -> bool:
	if verb == verb_open:
		Interact.set_state(id, {"open": true})
		Interact.schedule_auto_close(id)
	elif verb == verb_close:
		Interact.set_state(id, {"open": false})
	else:
		return false
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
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
