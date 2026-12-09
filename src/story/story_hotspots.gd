class_name StoryHotspots
extends Node
## Placeholders for objects the story needs that the interact lane hasn't built yet (chapter
## "stub_spots", docs/STORY.md §12). A spot is only active while `Interact.find(id)` is null: as soon as
## the real object exists, the real one is used. A spot behaves like a minimal object: the Interact
## registry's locks, requirements and contents apply, the interact button (E / pad West) uses it, and
## it reports through the Interact signals, so quests can't tell the difference.
## Optional "look" builds a visible model (e.g. the walkie-talkie) until it is picked up.

var director: StoryDirector
var _spots := {}            ## id -> {pos, verb, prompt, requires, reach}
var _was_down := false


func add(id: String, pos: Vector3, verb: String, prompt: String, requires: Array, reach: float) -> void:
	_spots[id] = {"pos": pos, "verb": verb, "prompt": prompt, "requires": requires, "reach": reach}


func active(id: String) -> bool:
	if not _spots.has(id):
		return false
	var ix := StoryApi.interact()
	return ix == null or ix.call("find", id) == null


## The spot a pawn could use now: {id, prompt, reason} or {}.
func focus(pawn: Node3D) -> Dictionary:
	var best := {}
	var bd := INF
	var ix := StoryApi.interact()
	for id in _spots:
		if not active(id):
			continue
		var sp: Dictionary = _spots[id]
		var d: float = pawn.global_position.distance_to(sp.pos)
		if d >= float(sp.reach) or d >= bd:
			continue
		bd = d
		var reason := ""
		if ix and bool(ix.call("is_locked", id)):
			reason = str(ix.call("lock_reason", id))
			if reason == "":
				reason = "It's stuck."
		var req: Array = sp.requires
		if ix and not (ix.call("requires_of", id) as Array).is_empty():
			req = ix.call("requires_of", id)
		if reason == "" and not req.is_empty() and not (str(pawn.get("kind")) in req):
			reason = "Only a trooper fits" if req == ["trooper"] else "Needs a heavier toy"
		best = {"id": id, "prompt": sp.prompt, "reason": reason}
	return best


## Uses a spot (server). Returns true when it happened.
func use(id: String, verb: String, actor: Node) -> bool:
	if not active(id):
		return false
	var ix := StoryApi.interact()
	var sp: Dictionary = _spots[id]
	if ix and bool(ix.call("is_locked", id)):
		return false
	var req: Array = sp.requires
	if actor and not req.is_empty() and not (str(actor.get("kind")) in req):
		return false
	var v := verb if verb != "" else str(sp.verb)
	if ix:
		match v:
			"open", "pull":
				ix.call("set_state", id, {"open": true})
			"toggle":
				ix.call("set_state", id, {"on": not bool((ix.call("get_state", id) as Dictionary).get("on", false))})
		ix.call("emit_interacted", id, v, actor)
		var item := str(ix.call("get_contents", id))
		if item != "" and v in ["open", "pull", "read", "use", "push", "press"]:
			ix.call("set_contents", id, "")
			ix.item_revealed.emit(id, item)
			ix.call("emit_interacted", id + ".item", "collect", actor) # placeholders hand the item over at once
	Sfx.play_ui("ui_select", -10.0, false)
	return true


func _process(_delta: float) -> void:
	if _spots.is_empty() or DisplayServer.get_name() == "headless" or Game.match_node == null:
		return
	var down := false
	for code in Settings.binding_list("interact", false):
		if str(code).begins_with("k:") and Input.is_physical_key_pressed(Bindings.num(code) as Key):
			down = true
	for code in Settings.binding_list("interact", true):
		if str(code).begins_with("b:"):
			for dv in Input.get_connected_joypads():
				down = down or Input.is_joy_button_pressed(dv, Bindings.num(code) as JoyButton)
	var pressed := down and not _was_down
	_was_down = down
	if not pressed:
		return
	for p in Game.match_node.local_participants():
		if p.pawn and is_instance_valid(p.pawn) and (p.controller is HumanController and (p.controller as HumanController).enabled):
			var f := focus(p.pawn)
			if not f.is_empty() and str(f.reason) == "":
				use(str(f.id), "", p.pawn)
