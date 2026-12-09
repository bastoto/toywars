class_name StoryRooms
extends RefCounted
## Story versions of the rooms. On the connected apartment (house lane) the map is "apartment" and
## positions come from House markers; until then each chapter plays on a single-room map made here
## from the versus room: versus toys, spawns, flags and the hill are replaced by the chapter's cast
## (named toys at markers) and the start marker.


## Map dictionary for a story room (single-room fallback). chap = the chapter data, room = room key.
static func map_for(room: String, chap: Dictionary, start_marker: String) -> Dictionary:
	var m := MapLibrary.get_map(room).duplicate(true)
	m["name"] = MapLibrary.display_name(room)
	m["story_room"] = room
	(m.room as Dictionary)["time_of_day"] = str(chap.get("time_of_day", "morning"))
	var toys: Array = []
	for t in chap.get("toys", []):
		if str(t.get("room", room)) != room:
			continue
		var xf := StoryMarkers.get_xform(str(t.get("marker", room + ".start")))
		var pos := xf.origin + MapBuilder.v3(t.get("offset"), Vector3.ZERO)
		toys.append({"type": str(t.type), "pos": [pos.x, pos.y, pos.z], "rot": float(t.get("rot", rad_to_deg(xf.basis.get_euler().y)))})
	m["toys"] = toys
	var sx := StoryMarkers.get_xform(start_marker if StoryMarkers.has(start_marker) else room + ".start")
	m["spawns"] = [{"team": 0, "pos": [sx.origin.x, sx.origin.y, sx.origin.z], "rot": rad_to_deg(sx.basis.get_euler().y)}]
	m["flags"] = []
	m["hill"] = {}
	var drop: Array = chap.get("remove_props", [])
	if not drop.is_empty():
		var keep: Array = []
		for p in m.get("props", []):
			if not (str(p.get("type", "")) in drop):
				keep.append(p)
		m["props"] = keep
	for p in chap.get("add_props", []):
		if str(p.get("room", room)) == room:
			m.props.append(p)
	return m
