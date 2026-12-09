class_name StoryPlaceholder
extends Interactable
## A story placeholder for an object the interact lane hasn't built yet (chapter "stub_spots",
## docs/STORY.md §12). It is a real (minimal) Interactable: it takes part in the same one-target
## arbitration, prompt, highlight, locks, requirements and containers as the real objects, and reports
## through Interact.interacted, so quests can't tell the difference. The director frees it as soon as
## the real object with the same id is built. Optional "look" model (e.g. the walkie-talkie).
## Verb behaviour: open / pull -> {open: true} (containers then show their item); toggle -> {on};
## pick_up / collect -> {taken: true} (the look disappears); anything else counts presses.

var verb := "use"
var look := ""
var _look_node: Node3D


static func make(sp: Dictionary, pos: Vector3, yaw: float) -> StoryPlaceholder:
	var n := StoryPlaceholder.new()
	n.id = str(sp.id)
	n.local_id = n.id.get_slice(".", 1)
	n.verb = str(sp.get("verb", "use"))
	n.label = str(sp.get("prompt", "Use"))
	n.phrases = {n.verb: str(sp.get("prompt", "Use"))}
	n.reach = float(sp.get("reach", 5.0))
	n.hold_time = float(sp.get("hold", 0.0))
	n.requires = sp.get("requires", [])
	n.requires_text = "Only a trooper fits" if n.requires == ["trooper"] else "Needs a heavier toy"
	n.look = str(sp.get("look", ""))
	n.container = n.verb in ["open", "pull"]
	n.position = pos
	n.rotation.y = yaw
	n.focus = Vector3(0, 1.0, 0)
	n.target_radius = maxf(2.0, n.reach * 0.35)
	n.name = "Placeholder_" + n.id.replace(".", "_")
	return n


func _ready() -> void:
	if look != "":
		_look_node = Node3D.new()
		add_child(_look_node)
		PickupLooks.build(look, _look_node)
		for c in _look_node.get_children():
			if c is MeshInstance3D:
				highlight_meshes.append(c)
	item_anchor = Node3D.new()
	item_anchor.position = Vector3(0, 0.6, 0)
	add_child(item_anchor)
	super._ready()


func primary_verb() -> String:
	if verb in ["open", "pull"] and bool(state.get("open", false)):
		return ""
	if verb in ["pick_up", "collect"] and bool(state.get("taken", false)):
		return ""
	return verb


func perform(v: String, _actor: Pawn) -> bool:
	match v:
		"open", "pull":
			Interact.set_state(id, {"open": true})
		"toggle":
			Interact.set_state(id, {"on": not bool(state.get("on", false))})
		"pick_up", "collect":
			Interact.set_state(id, {"taken": true})
		_:
			Interact.set_state(id, {"presses": int(state.get("presses", 0)) + 1})
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	if _look_node:
		_look_node.visible = not bool(s.get("taken", false))
	if not instant and s != old:
		Sfx.play_at("ui_select", global_position, -8.0, -1.0, -1.0, false)
