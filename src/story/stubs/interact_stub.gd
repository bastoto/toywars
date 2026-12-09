extends Node
## TEMPORARY stand-in for the interact lane's `Interact` autoload (docs/STORY_CONTRACTS.md §1), with
## the exact contract signatures, so story code runs before the real system is in main.
## It has no real objects: states live in a dictionary. For testing on the single-room maps it adds
## "hotspots" (story/stubs only): a position per id; a local player within reach who presses E / pad Y
## (read directly from the devices) fires `interacted`, and a revealed item is auto-collected.
## Delete this file when `Interact` lands (StoryApi falls back to it only while the autoload is missing).

signal interacted(id: String, verb: String, actor: Node)
signal state_changed(id: String, state: Dictionary)
signal item_revealed(container_id: String, item_id: String)

var _states := {}
var _locked := {}           ## id -> reason
var _contents := {}         ## container id -> item id
var _requires := {}         ## id -> Array of pawn kinds
var _spots := {}            ## id -> {pos, verb, reach, prompt}
var _enabled := false
var _was_down := false


func get_state(id: String) -> Dictionary:
	return _states.get(id, {})


func set_state(id: String, patch: Dictionary) -> void:
	var s: Dictionary = _states.get(id, {})
	s.merge(patch, true)
	_states[id] = s
	state_changed.emit(id, s)


func set_locked(id: String, locked: bool, reason_key := "") -> void:
	if locked:
		_locked[id] = reason_key
	else:
		_locked.erase(id)


func set_contents(container_id: String, item_id: String) -> void:
	_contents[container_id] = item_id


func export_state() -> Dictionary:
	return {"states": _states.duplicate(true), "contents": _contents.duplicate()}


func import_state(d: Dictionary) -> void:
	_states = (d.get("states", {}) as Dictionary).duplicate(true)
	_contents = (d.get("contents", {}) as Dictionary).duplicate()


func set_mode_enabled(on: bool) -> void:
	_enabled = on


func find(_id: String) -> Node:
	return null


# --- stub-only test helpers (not part of the contract) ---------------------------------------

## A fake interactable at a world position (story single-room testing only).
func stub_spot(id: String, pos: Vector3, verb: String, prompt: String, requires: Array = [], reach := 5.0) -> void:
	_spots[id] = {"pos": pos, "verb": verb, "prompt": prompt, "reach": reach}
	_requires[id] = requires


func stub_clear() -> void:
	_spots.clear()
	_requires.clear()
	_locked.clear()
	_contents.clear()
	_states.clear()


## What a local pawn could do now: {id, prompt, reason} or {}.
func stub_focus(pawn: Node3D) -> Dictionary:
	var best := {}
	var bd := INF
	for id in _spots:
		var sp: Dictionary = _spots[id]
		var d: float = pawn.global_position.distance_to(sp.pos)
		if d < float(sp.reach) and d < bd:
			bd = d
			var reason := str(_locked.get(id, ""))
			var req: Array = _requires.get(id, [])
			if reason == "" and not req.is_empty() and not (str(pawn.get("kind")) in req):
				reason = "Needs a heavier toy"
			best = {"id": id, "prompt": sp.prompt, "reason": reason}
	return best


## Simulates a successful interaction (scenarios, and the hotspot press).
func stub_use(id: String, verb: String, actor: Node) -> bool:
	if _locked.has(id):
		return false
	var req: Array = _requires.get(id, [])
	if actor and not req.is_empty() and not (str(actor.get("kind")) in req):
		return false
	var sp: Dictionary = _spots.get(id, {})
	var v := verb if verb != "" else str(sp.get("verb", "use"))
	interacted.emit(id, v, actor)
	match v:
		"open", "pull":
			set_state(id, {"open": true})
		"toggle":
			set_state(id, {"on": not bool(get_state(id).get("on", false))})
	if _contents.has(id) and str(_contents[id]) != "" and v in ["open", "pull", "read"]:
		var item := str(_contents[id])
		_contents[id] = ""
		item_revealed.emit(id, item)
		interacted.emit(id + ".item", "collect", actor) # the stub collects it at once
	return true


func _process(_delta: float) -> void:
	if not _enabled or _spots.is_empty() or DisplayServer.get_name() == "headless":
		return
	var down := Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_F)
	for d in Input.get_connected_joypads():
		down = down or Input.is_joy_button_pressed(d, JOY_BUTTON_Y)
	var pressed := down and not _was_down
	_was_down = down
	if not pressed or Game.match_node == null:
		return
	for p in Game.match_node.local_participants():
		if p.pawn and is_instance_valid(p.pawn):
			var f := stub_focus(p.pawn)
			if not f.is_empty() and str(f.reason) == "":
				stub_use(str(f.id), "", p.pawn)
