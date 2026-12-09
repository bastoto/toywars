class_name StoryApi
extends RefCounted
## The story's only door to the other lanes' systems (docs/STORY_CONTRACTS.md):
##   interact() -> the `Interact` autoload (interact lane);
##   house(m)   -> match.house (house lane, the connected apartment).
## Objects the interact lane hasn't built yet are covered by story placeholders (StoryHotspots).


static func interact() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Interact") if tree else null


## The House node of the apartment (match.house, typed Node3D in Match: called dynamically).
static func house(m: Match) -> Node:
	if m == null:
		return null
	var h: Variant = m.get("house")
	return h if h != null and is_instance_valid(h) else null
