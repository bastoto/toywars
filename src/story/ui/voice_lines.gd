extends RefCounted
## (No class_name: preloaded where used, so it needs no global class cache refresh.)
## Spoken story lines (assets/voice/<lang>/<key>.ogg, generated offline by tools/voice/generate.py,
## see docs/VOICE.md). A clip is found by md5("<who>|<en>")[:12] of the line as it is in the data,
## so a line whose English text changes stops matching its old clip and falls back to the mumble
## until it is regenerated.
##
## Memory: nothing is preloaded. A line's Ogg Vorbis stream (compressed, ~20-80 KB) is loaded when the
## line is shown and dropped when the next line starts or the box closes (reference counted, the
## resource cache only holds weak references), so at most one or two clips are resident at a time.

const DIR := "res://assets/voice/"


static func lang() -> String:
	return "fr" if TranslationServer.get_locale().begins_with("fr") else "en"


static func key(who: String, en: String) -> String:
	return (who + "|" + en).md5_text().substr(0, 12)


static func path(who: String, en: String, language := "") -> String:
	return DIR + (language if language != "" else lang()) + "/" + key(who, en) + ".ogg"


## The clip for a line in the current language, or null (no file: the caller falls back to the mumble).
static func clip(who: String, en: String) -> AudioStream:
	var p := path(who, en)
	if not ResourceLoader.exists(p):
		return null
	return load(p) as AudioStream
