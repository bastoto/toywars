extends "res://src/interact/interactable.gd"
## A small thing lying around that you take (bedroom.walkie_talkie): verb pick_up, then it is gone.
## State: {taken: bool, item: <item id>}. The model comes from the item catalogue (InteractItem looks).

var item_id := ""
var model: Node3D


static func make(b: Node3D, lid: String, label_: String, at: Vector3, item: String, rot_y := 0.0) -> Node3D:
	var p: Node3D = load("res://src/interact/objects/pickup.gd").new()
	p.local_id = lid
	p.label = label_
	p.name = "Pickup_" + lid
	p.position = at
	p.rotation.y = rot_y
	p.item_id = item
	p.phrases = {"pick_up": "Take it"}
	p.reach = 5.0
	p.target_radius = 1.4
	p.priority = 0.4
	p.focus = Vector3(0, 0.8, 0)
	b.add_child(p)
	p.model = load("res://src/interact/interact_item.gd").look(item)
	p.add_child(p.model)
	for c in p.model.find_children("*", "MeshInstance3D", true, false):
		p.highlight_meshes.append(c)
	return p


func default_state() -> Dictionary:
	return {"taken": false, "item": item_id}


func primary_verb() -> String:
	return "" if bool(state.get("taken", false)) else "pick_up"


func targetable() -> bool:
	return not bool(state.get("taken", false)) and super.targetable()


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "pick_up" or bool(state.get("taken", false)):
		return false
	Fx.burst(focus_global(), Color(1.0, 0.85, 0.35), 0.6)
	Sfx.play_at("item_collect", focus_global(), 0.0)
	Interact.set_state(id, {"taken": true, "item": item_id})
	return true


func apply_state(s: Dictionary, _old: Dictionary, _instant: bool) -> void:
	model.visible = not bool(s.get("taken", false))
