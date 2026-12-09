class_name StoryApi
extends RefCounted
## The story's only door to the other lanes' systems (docs/STORY_CONTRACTS.md):
##   interact() -> the `Interact` autoload (interact lane);
##   house(m)   -> match.house (house lane, the connected apartment), or HouseStub on single-room maps.
## Objects the interact lane hasn't built yet are covered by story placeholders (StoryHotspots).


static func interact() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Interact") if tree else null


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
