class_name StoryApi
extends RefCounted
## The story's only door to the other lanes' systems (docs/STORY_CONTRACTS.md):
##   interact() -> the `Interact` autoload (interact lane), or InteractStub until it lands in main;
##   house(m)   -> match.house (house lane, the connected apartment), or HouseStub on single-room maps.
## Story code calls only the contract members on what these return. Delete the stubs (and the
## fallbacks below) once both lanes are merged.

static var _interact_stub: Node = null


static func interact() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root.has_node("Interact"):
		return tree.root.get_node("Interact")
	if _interact_stub == null or not is_instance_valid(_interact_stub):
		_interact_stub = load("res://src/story/stubs/interact_stub.gd").new()
		_interact_stub.name = "InteractStub"
		tree.root.add_child.call_deferred(_interact_stub)
	return _interact_stub


static func is_stub_interact() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	return not (tree and tree.root.has_node("Interact"))


static func house(m: Match) -> Node:
	if m == null:
		return null
	var h: Variant = m.get("house")
	if h != null and is_instance_valid(h):
		return h
	if not m.has_node("HouseStub"):
		var s: Node = load("res://src/story/stubs/house_stub.gd").new()
		s.name = "HouseStub"
		s.call("setup", m)
		m.add_child(s)
	return m.get_node("HouseStub")
