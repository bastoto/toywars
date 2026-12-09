extends Node
## TEMPORARY stand-in for the house lane's `House` node (docs/STORY_CONTRACTS.md §2) on single-room
## maps: one room, the story's fallback markers (StoryMarkers), teleport without streaming.
## Delete when the apartment lands (StoryApi uses match.house when it exists).

signal room_entered(participant: Participant, room_id: String)
signal room_loaded(room_id: String)
signal room_unloaded(room_id: String)

var m: Match
var room := "bedroom"


func setup(match_node: Match) -> void:
	m = match_node
	var mc: Variant = m.config.get("map", "bedroom")
	room = str(mc).trim_prefix("story:") if mc is String else str((mc as Dictionary).get("story_room", "bedroom"))


func room_of(_pos: Vector3) -> String:
	return room


func neighbours(_room_id: String) -> Array:
	return []


func is_loaded(room_id: String) -> bool:
	return room_id == room


func marker(name: String) -> Transform3D:
	return StoryMarkers.get_xform(name)


func teleport(pawn: Node3D, marker_name: String) -> void:
	var xf := marker(marker_name)
	pawn.global_position = xf.origin + Vector3.UP * 0.2
	if pawn is CharacterBody3D:
		(pawn as CharacterBody3D).velocity = Vector3.ZERO
	pawn.reset_physics_interpolation()


func preload_room(_room_id: String) -> void:
	pass


func release_room(_room_id: String) -> void:
	pass
