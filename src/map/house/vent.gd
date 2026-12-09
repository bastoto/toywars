extends Interactable
## bathroom.vent: the floor vent of the bathroom <-> kitchen duct (story ch.5, optional route). A push and
## the grille pops out with a metal clank and drops flat on the floor; the duct is open for good. Locked
## (Interact.set_locked), the push is refused ("It's stuck."). State: {open: bool}.
## Loaded on demand (no class_name).

var ow := 9.0
var oh := 7.0
var grille: Node3D
var _cs: CollisionShape3D
var _tween: Tween


static func make(root: Node3D, w: float, h: float) -> Node3D:
	var v: Node3D = load("res://src/map/house/vent.gd").new()
	v.local_id = "vent"
	v.name = "Vent"
	v.label = "Vent grille"
	v.phrases = {"push": "Push the vent grille"}
	v.ow = w
	v.oh = h
	v.reach = 6.0
	v.target_radius = 2.4
	v.focus = Vector3(0, h * 0.5, -0.3)
	v._build()   # (built before it enters the tree: _ready registers and applies the state)
	root.add_child(v)
	return v


func default_state() -> Dictionary:
	return {"open": false}


func primary_verb() -> String:
	return "" if bool(state.get("open", false)) else "push"


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "push" or bool(state.get("open", false)):
		return false
	Interact.set_state(id, {"open": true})
	return true


func _build() -> void:
	grille = Node3D.new()
	grille.name = "Grille"
	add_child(grille)
	var g := Interactable.part(grille)
	load("res://src/map/house/passages.gd").grille_mesh(g, ow, oh)
	for mi in Interactable.merge_part(g):
		highlight_meshes.append(mi)
	var sb := StaticBody3D.new()
	sb.collision_layer = Layers.WORLD
	sb.collision_mask = 0
	add_child(sb)
	_cs = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(ow, oh, 0.8)
	_cs.shape = box
	_cs.position = Vector3(0, oh * 0.5, 0)
	sb.add_child(_cs)
	bodies.append(sb)


## Open: hinged at its bottom edge, the grille falls flat into the room.
func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var open := bool(s.get("open", false))
	_cs.set_deferred("disabled", open)
	var rot := -PI * 0.5 + 0.04 if open else 0.0
	var pos := Vector3(0, 0.25, -0.4) if open else Vector3.ZERO
	if _tween:
		_tween.kill()
	if instant or not is_inside_tree() or open == bool(old.get("open", false)):
		grille.rotation.x = rot
		grille.position = pos
		return
	_tween = create_tween().set_parallel()
	_tween.tween_property(grille, "rotation:x", rot, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(grille, "position", pos, 0.35)
	InteractFx.sound("vent_pop", focus_global(), -3.0)
