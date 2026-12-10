class_name StoryLaunch
extends RefCounted
## Starts (or continues) the story from a save slot: builds the match config for the chapter's room.


## `known`: a state already in memory (chapter change, tests), so the hand-off never depends on a disk
## round trip; it is saved first all the same.
static func start(slot: int, new_game: bool, difficulty := 1, known: StoryState = null) -> void:
	var st: StoryState = known
	if st == null and not new_game:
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
	var chap := StoryData.chapter_for(st)
	if bool(st.flag("story_done")) and st.marker == "":
		st.marker = str(chap.get("start", "hallway.mid"))
	var start_room := st.marker.get_slice(".", 0) if st.marker != "" else st.room
	Game.start_match({
		"mode": "story", "map": "apartment", "house_start": start_room, "house_toys": false,
		"bots": 0, "time_limit": 1.0e9, "score_limit": 999999,
		"time_of_day": str(chap.get("time_of_day", "morning")), "story_slot": slot, "story_new": false,
		"locals": [{"name": Settings.player_name, "device": HumanController.DEVICE_ANY, "team": 0}],
		"interactables": true,
	})
