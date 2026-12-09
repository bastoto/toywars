class_name StoryLaunch
extends RefCounted
## Starts (or continues) the story from a save slot: builds the match config for the chapter's room.


static func start(slot: int, new_game: bool, difficulty := 1) -> void:
	var st: StoryState = null
	if not new_game:
		st = StoryState.load_slot(slot)
	if st == null:
		st = StoryState.new()
		st.slot = slot
		st.difficulty = difficulty
		var c1 := StoryData.chapter(1)
		st.room = str(c1.get("room", "bedroom"))
		st.marker = str(c1.get("start", st.room + ".start"))
		st.save()
	StoryState.set_current(st)
	var chap := StoryData.chapter(st.chapter)
	var map: Variant
	if "apartment" in MapLibrary.BUILTIN and false: # TODO(house lane lands): story positions on the apartment
		map = "apartment"       # house lane: the connected apartment (streams rooms itself)
	else:
		map = StoryRooms.map_for(st.room, chap, st.marker)
	Game.start_match({
		"mode": "story", "map": map, "bots": 0, "time_limit": 1.0e9, "score_limit": 999999,
		"time_of_day": str(chap.get("time_of_day", "morning")), "story_slot": slot, "story_new": false,
		"locals": [{"name": Settings.player_name, "device": HumanController.DEVICE_ANY, "team": 0}],
		"interactables": true,
	})
