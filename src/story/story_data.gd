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


## A quest by id (searched in every chapter file, side quests included).
static func quest(id: String) -> Dictionary:
	for i in range(1, chapter_count() + 1):
		for q in chapter(i).get("quests", []):
			if str(q.get("id", "")) == id:
				return q
	var side: Variant = _json(DIR + "side_quests.json")
	if side is Dictionary:
		for q in (side as Dictionary).get("quests", []):
			if str(q.get("id", "")) == id:
				return q
	return {}


static func side_quests() -> Array:
	var side: Variant = _json(DIR + "side_quests.json")
	return (side as Dictionary).get("quests", []) if side is Dictionary else []


static func dialogue(id: String) -> Dictionary:
	var d := DirAccess.open(DIR + "dialogue")
	if d == null:
		return {}
	for f in d.get_files():
		if f.ends_with(".json"):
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
