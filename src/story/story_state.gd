class_name StoryState
extends RefCounted
## Everything a story save holds (versioned JSON in user://story/slot_<n>.json). Owned by the server
## (StoryDirector); a co-op client would only receive what it displays.

const VERSION := 1
const SLOTS := 3
const DIR := "user://story"          ## the player's saves (normal play)
static var _dir := ""


## Where the slots live. Normal play: user://story (the player's saves). Any dev scenario run
## (--scenario=..., Settings.test_mode) saves under user://dev/<worktree>/story instead: every worktree of
## the project shares one user:// folder with the game the player runs, so tests must never write there.
static func dir() -> String:
	if _dir == "":
		_dir = DIR
		if Settings.test_mode:
			var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
			if root == "" or OS.has_feature("template"):
				root = OS.get_executable_path().get_base_dir() # an exported exe: res:// has no folder of its own
			var tag := root.get_file().to_lower().replace(" ", "_").validate_filename()
			_dir = "user://dev/%s_%s/story" % [tag, root.md5_text().left(6)]
		print("[story] save dir: %s" % ProjectSettings.globalize_path(_dir))
	return _dir

static var _current: StoryState = null

var slot := 0
var chapter := 1
var room := "bedroom"
var marker := ""                    ## last checkpoint marker (<room>.<name>): where a load puts you
var quests := {}                    ## quest id -> {status: "active"|"done", obj: index}
var flags := {}                     ## story flags (bools / ints / strings)
var inventory := {}                 ## item id -> count
var collectibles := {}              ## category -> [ids]
var interact := {}                  ## Interact.export_state()
var toys_unlocked: Array = []       ## toy kinds Pip may possess (the trooper is always himself)
var difficulty := 1                 ## 0 easy, 1 normal, 2 hard
var play_time := 0.0                ## seconds
var saved_at := ""
var chapter_title_seen := 0


static func current() -> StoryState:
	return _current


static func set_current(s: StoryState) -> void:
	_current = s


func flag(k: String) -> Variant:
	return flags.get(k, false)


func to_dict() -> Dictionary:
	# contract: docs/STORY_CONTRACTS.md §3
	return {"version": VERSION, "chapter": chapter, "quests": quests, "inventory": inventory,
		"collectibles": collectibles, "interact": interact, "position": {"room": room, "marker": marker},
		"toys_unlocked": toys_unlocked, "play_time": play_time, "flags": flags, "difficulty": difficulty,
		"saved_at": Time.get_datetime_string_from_system(false, true), "title_seen": chapter_title_seen}


static func from_dict(d: Dictionary) -> StoryState:
	var s := StoryState.new()
	# migrations: if int(d.get("version", 1)) < VERSION: ...
	s.chapter = int(d.get("chapter", 1))
	var pos: Dictionary = d.get("position", {})
	s.room = str(pos.get("room", "bedroom"))
	s.marker = str(pos.get("marker", ""))
	s.quests = d.get("quests", {})
	s.flags = d.get("flags", {})
	s.inventory = d.get("inventory", {})
	s.collectibles = d.get("collectibles", {})
	s.interact = d.get("interact", {})
	s.toys_unlocked = d.get("toys_unlocked", [])
	s.difficulty = int(d.get("difficulty", 1))
	s.play_time = float(d.get("play_time", 0.0))
	s.saved_at = str(d.get("saved_at", ""))
	s.chapter_title_seen = int(d.get("title_seen", 0))
	return s


static func path(slot_i: int) -> String:
	return "%s/slot_%d.json" % [dir(), slot_i]


func save() -> bool:
	if OS.is_debug_build() and "--story_trace_saves" in OS.get_cmdline_user_args():
		print("[story] slot %d saved: chapter %d, %s" % [slot, chapter, marker])
		print_stack()
	DirAccess.make_dir_recursive_absolute(dir())
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	# write-then-rename: a crash mid-save never leaves a broken slot
	var d := DirAccess.open(dir())
	if d == null:
		return false
	if d.file_exists(path(slot).get_file()):
		d.remove(path(slot).get_file())
	if d.rename(tmp.get_file(), path(slot).get_file()) == OK:
		return true
	# Windows can refuse the rename for a moment (the old file still held by a scanner): write in place,
	# never leave an older save behind
	push_warning("story save: rename failed, writing slot %d in place" % slot)
	var f2 := FileAccess.open(path(slot), FileAccess.WRITE)
	if f2 == null:
		return false
	f2.store_string(JSON.stringify(to_dict(), "	"))
	f2.close()
	return true


static func load_slot(slot_i: int) -> StoryState:
	if not FileAccess.file_exists(path(slot_i)):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path(slot_i)))
	if not (data is Dictionary):
		return null
	var s := from_dict(data)
	s.slot = slot_i
	if OS.is_debug_build() and "--story_trace_saves" in OS.get_cmdline_user_args():
		print("[story] slot %d loaded: chapter %d, %s" % [slot_i, s.chapter, s.marker])
	return s


static func delete_slot(slot_i: int) -> void:
	if FileAccess.file_exists(path(slot_i)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path(slot_i)))


## Short summary for the slot picker: {exists, chapter, played, saved_at, collect_n}.
static func peek(slot_i: int) -> Dictionary:
	var s := load_slot(slot_i)
	if s == null:
		return {"exists": false}
	var n := 0
	for c in s.collectibles:
		n += (s.collectibles[c] as Array).size()
	return {"exists": true, "chapter": s.chapter, "play_time": s.play_time, "saved_at": s.saved_at, "collect_n": n, "room": s.room}
