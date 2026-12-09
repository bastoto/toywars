class_name StoryRooms
extends RefCounted
## Story helpers about rooms (the story plays in the connected apartment, map "apartment").


## A chapter cast entry is in the room when it belongs there and its "after" quest (a befriended boss
## stays in the room once calmed, also after a reload) is done.
static func toy_present(t: Dictionary, room: String) -> bool:
	if str(t.get("room", room)) != room:
		return false
	var after := str(t.get("after", ""))
	if after == "":
		return true
	var st := StoryState.current()
	return st != null and str(st.quests.get(after, {}).get("status", "")) == "done"
