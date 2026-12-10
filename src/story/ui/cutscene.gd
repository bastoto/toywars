class_name StoryCutscene
extends Node
## Short camera-rail cutscenes on the hero's view: a list of shots, each {from, to (camera positions:
## [x,y,z] or marker names), look (point or marker; "hero" = the player), dur, ease, dialogue (id,
## played during the shot), wait (s)}. The camera glides from `from` to `to` looking at `look`; players
## can't move; B / Backspace / Tab skips. A shot with "dialogue" and "hold": true plays that dialogue as a
## scene and keeps the camera there until it ends. Uses the CameraRig override (same as the dev harness).

signal finished

var director: StoryDirector
var view: PlayerView
var _shots: Array = []
var _i := -1
var _t := 0.0
var _dur := 1.0
var _skip_was := true


func play(shots: Array) -> void:
	if shots.is_empty() or view == null or view.rig == null:
		finished.emit.call_deferred()
		return
	_shots = shots
	_i = -1
	director.set_humans(false)
	view.rig.override_enabled = true
	_next()


## A shot point: "hero", a marker name, or [x, y, z] in the shot's room ("room", default the chapter's).
func _resolve(v: Variant, room := "") -> Vector3:
	if v is String:
		if v == "hero":
			var pw := director.hero_pawn()
			return pw.global_position + Vector3.UP * 1.2 if pw else Vector3.ZERO
		return director.marker_pos(v)
	return director.local_to_world(room if room != "" else str(director.chap.get("room", "")), MapBuilder.v3(v, Vector3.ZERO))


func _next() -> void:
	_i += 1
	if _i >= _shots.size():
		_end()
		return
	var s: Dictionary = _shots[_i]
	_t = 0.0
	_dur = float(s.get("dur", 2.5))
	if s.has("dialogue") and director.dialogue:
		# "hold": true keeps this shot on screen until the dialogue is over (a scene played on the rail)
		director.dialogue.set_meta("dialogue_id", str(s.dialogue))
		director.dialogue.play(StoryData.dialogue(str(s.dialogue)), bool(s.get("hold", false)))


func _end() -> void:
	_i = -1
	if view and view.rig:
		view.rig.override_enabled = false
	director.set_humans(true)
	finished.emit()


func _process(delta: float) -> void:
	if _i < 0:
		return
	var s: Dictionary = _shots[_i]
	_t += delta
	var k := clampf(_t / maxf(_dur, 0.01), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var rm := str(s.get("room", ""))
	var a := _resolve(s.get("from", s.get("to", [0, 30, 30])), rm)
	var b := _resolve(s.get("to", s.get("from", [0, 30, 30])), rm)
	var p := a.lerp(b, k)
	var look := _resolve(s.get("look", "hero"), rm)
	if p.distance_to(look) > 0.01:
		view.rig.override_xform = Transform3D(Basis.looking_at(look - p, Vector3.UP), p)
	var down := Input.is_physical_key_pressed(KEY_BACKSPACE) or Input.is_physical_key_pressed(KEY_TAB)
	for d in Input.get_connected_joypads():
		down = down or Input.is_joy_button_pressed(d, JOY_BUTTON_B) or Input.is_joy_button_pressed(d, JOY_BUTTON_BACK)
	var skip := down and not _skip_was
	_skip_was = down
	if skip:
		_end()
		return
	if bool(s.get("hold", false)) and director.dialogue and director.dialogue.is_playing():
		return # the camera stays on this shot while its lines play
	if _t >= _dur + float(s.get("wait", 0.0)):
		_next()
