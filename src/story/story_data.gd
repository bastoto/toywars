class_name StoryData
extends RefCounted
## Loads the data-driven story content (assets/story/*.json): chapters (quests and objectives),
## dialogue, the cast (speaker names, colours, voice pitch, portraits), items and collectibles.
## Text fields are English (translated with tr()); their French sits beside them as <key>_fr / "fr"
## and is collected into assets/i18n/strings.csv by tools/i18n/fr_story.py. Format: docs/STORY.md §14.

const DIR := "res://assets/story/"

static var _cache := {}


static func _json(path: String) -> Variant:
	if _cache.has(path):
		return _cache[path]
	if not FileAccess.file_exists(path):
		push_warning("story data missing: " + path)
		return null
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d == null:
		push_error("story data: bad JSON in " + path)
	_cache[path] = d
	return d


static func chapter(n: int) -> Dictionary:
	var d: Variant = _json(DIR + "chapters/ch%d.json" % n)
	return d if d is Dictionary else {}


## The post-game free play "chapter" (after THE END): open doors, every side quest, collectible and
## challenge available; other lanes add post-game side quests with "postgame": true.
static func postgame() -> Dictionary:
	var d: Variant = _json(DIR + "chapters/postgame.json")
	return d if d is Dictionary else {}


## The chapter data a save plays: its chapter, or the post-game once the story is done.
## After THE END: postgame.json, overlaid by the last chapter's optional "post_game" block
## ({setup, time_of_day, start}: its setup runs after the free-play one on every load).
static func chapter_for(st: StoryState) -> Dictionary:
	if st != null and bool(st.flag("story_done")):
		var pg := postgame().duplicate(true)
		var pb: Dictionary = chapter(st.chapter).get("post_game", {})
		if not pb.is_empty():
			var setup: Array = (pg.get("setup", []) as Array).duplicate()
			setup.append_array(pb.get("setup", []))
			pg["setup"] = setup
			for k in ["time_of_day", "start", "title", "title_fr", "subtitle", "subtitle_fr"]:
				if pb.has(k):
					pg[k] = pb[k]
		return pg
	return chapter(st.chapter if st != null else 1)


static func chapter_count() -> int:
	var n := 0
	while FileAccess.file_exists(DIR + "chapters/ch%d.json" % (n + 1)):
		n += 1
	return n


## A quest by id. Ids start with their chapter ("c4_tune" -> ch4.json); any other id is a side quest:
## assets/story/side/<id>.json (one file per side quest, see docs/STORY.md §14). Only the files asked
## for are parsed.
static func quest(id: String) -> Dictionary:
	var n := _chapter_of(id)
	if n > 0:
		for q in chapter(n).get("quests", []):
			if str(q.get("id", "")) == id:
				return q
		return {}
	var d: Variant = _json(DIR + "side/%s.json" % id) if FileAccess.file_exists(DIR + "side/%s.json" % id) else null
	return d if d is Dictionary else {}


static func _chapter_of(id: String) -> int:
	if id.length() > 1 and id[0] == "c" and id.substr(1).get_slice("_", 0).is_valid_int():
		return int(id.substr(1).get_slice("_", 0))
	return 0


## Every side quest (one file each in assets/story/side/).
static func side_quests() -> Array:
	var out: Array = []
	var da := DirAccess.open(DIR + "side")
	if da == null:
		return out
	var files := da.get_files()
	files.sort()
	for f in files:
		if f.ends_with(".json"):
			var q: Variant = _json(DIR + "side/" + f)
			if q is Dictionary and (q as Dictionary).has("id"):
				out.append(q)
	return out


## A dialogue by id: "c3_..." in dialogue/ch3.json; others in dialogue/side.json or inside a side quest
## file's "dialogue" section.
static func dialogue(id: String) -> Dictionary:
	var n := _chapter_of(id)
	if n > 0:
		var all: Variant = _json(DIR + "dialogue/ch%d.json" % n)
		return (all as Dictionary).get(id, {}) if all is Dictionary else {}
	var shared: Variant = _json(DIR + "dialogue/side.json")
	if shared is Dictionary and (shared as Dictionary).has(id):
		return shared[id]
	# a side quest's own lines ("s_sky_shelf_done" lives in side/s_sky_shelf.json): try the id's prefixes
	# first, so only that one file is parsed; scan every file only as a last resort
	var parts := id.split("_")
	for k in range(parts.size() - 1, 0, -1):
		var qid := "_".join(parts.slice(0, k))
		if FileAccess.file_exists(DIR + "side/%s.json" % qid):
			var dd: Dictionary = quest(qid).get("dialogue", {})
			if dd.has(id):
				return dd[id]
	for q in side_quests():
		var dd: Dictionary = (q as Dictionary).get("dialogue", {})
		if dd.has(id):
			return dd[id]
	return {}


## Memory: forget every parsed side quest file except these ids (the running ones). They parse again on demand.
static func keep_side(ids: Array) -> void:
	for k in _cache.keys():
		if str(k).begins_with(DIR + "side/") and not (str(k).get_file().get_basename() in ids):
			_cache.erase(k)


static func cast(who: String) -> Dictionary:
	var c: Variant = _json(DIR + "cast.json")
	return (c as Dictionary).get(who, {}) if c is Dictionary else {}


static func item(id: String) -> Dictionary:
	var c: Variant = _json(DIR + "items.json")
	return (c as Dictionary).get(id, {"name": id.capitalize()}) if c is Dictionary else {"name": id.capitalize()}


static func collectibles() -> Dictionary:
	var c: Variant = _json(DIR + "collectibles.json")
	return c if c is Dictionary else {}


static func clear_cache() -> void:
	_cache.clear()


## Chapter start: drop every parsed file except the ones this chapter uses (they parse again on demand).
static func keep_only_chapter(n: int) -> void:
	var keep := [DIR + "chapters/ch%d.json" % n, DIR + "dialogue/ch%d.json" % n, DIR + "chapters/postgame.json",
		DIR + "dialogue/side.json", DIR + "cast.json", DIR + "items.json", DIR + "collectibles.json"]
	for k in _cache.keys():
		if not (k in keep) and not str(k).begins_with(DIR + "side/"):
			_cache.erase(k)
