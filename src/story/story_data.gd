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


static func chapter_count() -> int:
	var n := 0
	while FileAccess.file_exists(DIR + "chapters/ch%d.json" % (n + 1)):
		n += 1
	return n


## A quest by id. Ids start with their chapter ("c4_tune" -> ch4.json); side quests ("s_...") are in
## side_quests.json. Only the files asked for are parsed (memory: docs/STORY.md §15).
static func quest(id: String) -> Dictionary:
	var n := _chapter_of(id)
	if n > 0:
		for q in chapter(n).get("quests", []):
			if str(q.get("id", "")) == id:
				return q
	var side: Variant = _json(DIR + "side_quests.json")
	if side is Dictionary:
		for q in (side as Dictionary).get("quests", []):
			if str(q.get("id", "")) == id:
				return q
	return {}


static func _chapter_of(id: String) -> int:
	if id.length() > 1 and id[0] == "c" and id.substr(1).get_slice("_", 0).is_valid_int():
		return int(id.substr(1).get_slice("_", 0))
	return 0


static func side_quests() -> Array:
	var side: Variant = _json(DIR + "side_quests.json")
	return (side as Dictionary).get("quests", []) if side is Dictionary else []


## A dialogue by id: "c3_..." in dialogue/ch3.json, everything else in dialogue/side.json.
static func dialogue(id: String) -> Dictionary:
	var n := _chapter_of(id)
	var f := "ch%d.json" % n if n > 0 else "side.json"
	var all: Variant = _json(DIR + "dialogue/" + f)
	if all is Dictionary and (all as Dictionary).has(id):
		return all[id]
	return {}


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
	var keep := [DIR + "chapters/ch%d.json" % n, DIR + "dialogue/ch%d.json" % n, DIR + "side_quests.json",
		DIR + "dialogue/side.json", DIR + "cast.json", DIR + "items.json", DIR + "collectibles.json"]
	for k in _cache.keys():
		if not (k in keep):
			_cache.erase(k)
