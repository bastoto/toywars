class_name DialogueBox
extends Control
## Dialogue at the bottom of the hero's view: portrait, speaker name (cast colour), typewriter text
## with syllable blips. Two modes:
##   scene: the game waits (players can't move), A / Space / E / click advances (finishes the line
##          first), B / Backspace / Tab skips the whole conversation;
##   radio: walkie-talkie chatter while you play (smaller, auto-advances, never blocks).
## Data: {mode, lines: [{who, en, fr?}]}; text goes through tr() (French in strings.csv).
## Voice: when assets/voice/<lang>/<key>.ogg exists for the line (voice_lines.gd, docs/VOICE.md) it is
## spoken on the Voice bus and the typewriter and radio auto-advance follow the clip's length;
## otherwise the syllable mumble (voice.gd) plays. A or skip cuts the clip.

signal finished

const VoiceLines := preload("res://src/story/ui/voice_lines.gd")

var director: StoryDirector
var _panel: PanelContainer
var _portrait: StoryPortrait
var _name: Label
var _text: RichTextLabel
var _hint: Label
var _lines: Array = []
var _i := -1
var _blocking := false
var _shown := 0.0
var _line_len := 0
var _auto := 0.0
var _blip_acc := 0
var _player: AudioStreamPlayer
var _blips: Array = []
var _pitch_i := 0
var _was := {}
var _voice: AudioStreamPlayer
var _cps := 42.0          # typewriter speed (characters per second); slower when a clip sets the pace
var _clip_left := 0.0     # seconds of the current spoken clip still to play (0: none)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.2, 0.9), 22, 3, Color(1, 1, 1, 0.25), Vector2(18, 14)))
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -420
	_panel.offset_right = 420
	_panel.offset_top = -285
	_panel.offset_bottom = -120
	_panel.grow_vertical = GROW_DIRECTION_BEGIN
	_panel.visible = false
	add_child(_panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	_panel.add_child(hb)
	_portrait = StoryPortrait.new()
	hb.add_child(_portrait)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	hb.add_child(vb)
	_name = UiTheme.label(24, HORIZONTAL_ALIGNMENT_LEFT, 5)
	vb.add_child(_name)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(680, 60)
	_text.add_theme_font_override("normal_font", UiTheme.body_font())
	_text.add_theme_font_size_override("normal_font_size", UiTheme.fs(22))
	_text.add_theme_color_override("default_color", UiTheme.CREAM)
	_text.mouse_filter = MOUSE_FILTER_IGNORE
	vb.add_child(_text)
	_hint = UiTheme.label(14, HORIZONTAL_ALIGNMENT_RIGHT, 3, true)
	_hint.add_theme_color_override("font_color", UiTheme.DIM)
	vb.add_child(_hint)
	_player = AudioStreamPlayer.new()
	_player.bus = "Voice" if AudioServer.get_bus_index("Voice") >= 0 else ("SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master")
	_player.volume_db = -9.0
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)
	_voice = AudioStreamPlayer.new()
	_voice.bus = _player.bus
	_voice.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_voice)


func is_playing() -> bool:
	return _i >= 0


func is_blocking() -> bool:
	return _i >= 0 and _blocking


## Dev scenarios: show the whole line / go to the next one (same as pressing A).
func dev_advance() -> void:
	if _i < 0:
		return
	if int(_shown) < _line_len:
		_shown = float(_line_len)
	else:
		_next()


func play(def: Dictionary, blocking: bool) -> void:
	if _i >= 0 and _blocking and not blocking:
		return # never interrupt a scene with chatter
	if _i >= 0:
		_end(false)
	_lines = def.get("lines", [])
	_blocking = blocking
	_i = -1
	if blocking and director:
		director.set_humans(false)
	_next()


func _next() -> void:
	_i += 1
	if _i >= _lines.size():
		_end(true)
		return
	var ln: Dictionary = _lines[_i]
	var who := str(ln.get("who", "pip"))
	var c := StoryData.cast(who)
	var col := Color.html(str(c.get("color", "#ffd04a")))
	_name.text = tr(str(c.get("name", who.capitalize())))
	_name.add_theme_color_override("font_color", col)
	_portrait.look = str(c.get("look", "toy"))
	_portrait.color = col
	var en := str(ln.get("en", ""))
	_stop_voice()
	var clip := VoiceLines.clip(who, en)
	_blips = [] if clip != null or not _has_letters(en) else StoryVoice.blips(float(c.get("pitch", 300.0)), str(c.get("timbre", "round")))
	var txt := tr(en)
	if bool(ln.get("radio", false)) or (not _blocking and who != "pip"):
		txt = "[i]" + txt + "[/i]"
	_text.text = txt
	_text.visible_characters = 0
	_line_len = _text.get_total_character_count()
	_shown = 0.0
	_auto = 1.4 + _line_len * 0.045
	_cps = 42.0
	if clip != null:
		# the words appear as they are spoken (a little ahead), and chatter moves on once the clip is done
		var dur := maxf(clip.get_length(), 0.3)
		_cps = maxf(float(_line_len) / maxf(dur * 0.85, 0.2), 12.0)
		_clip_left = dur
		_auto = 0.7
		_voice.stream = clip
		_voice.play()
	_panel.visible = true
	_panel.scale = Vector2(0.97, 0.97) if not _blocking else Vector2.ONE
	_panel.modulate.a = 1.0 if _blocking else 0.92
	_hint.text = tr("A / Space: next    B: skip") if _blocking else ""
	_panel.pivot_offset = _panel.size * 0.5


func _stop_voice() -> void:
	_clip_left = 0.0
	if _voice:
		_voice.stop()
		_voice.stream = null # frees the clip (nothing else holds it)


static func _has_letters(s: String) -> bool:
	for ch in s:
		if ch.to_lower() != ch.to_upper():
			return true
	return false


func _end(done: bool) -> void:
	_stop_voice()
	_i = -1
	_panel.visible = false
	_portrait.talk = 0.0
	if _blocking and director:
		director.set_humans(true)
	_blocking = false
	if done:
		finished.emit()
	else:
		finished.emit()


func _process(delta: float) -> void:
	if _i < 0:
		return
	var before := int(_shown)
	_shown = minf(_shown + delta * _cps, float(_line_len))
	_text.visible_characters = int(_shown)
	if _clip_left > 0.0:
		_clip_left = maxf(_clip_left - delta, 0.0) if _voice.playing else 0.0
	_portrait.talk = 1.0 if int(_shown) < _line_len or _clip_left > 0.0 else 0.0
	if int(_shown) > before and int(_shown) < _line_len:
		_blip_acc += int(_shown) - before
		if _blip_acc >= 3 and not _blips.is_empty():
			_blip_acc = 0
			_pitch_i = (_pitch_i + 1 + randi() % 3) % _blips.size()
			_player.stream = _blips[_pitch_i]
			_player.pitch_scale = 0.94 + randf() * 0.12
			_player.play()
	if _blocking:
		var adv := _pressed("adv", [KEY_SPACE, KEY_E, KEY_ENTER], [JOY_BUTTON_A, JOY_BUTTON_Y]) or _mouse_click()
		var skip := _pressed("skip", [KEY_BACKSPACE, KEY_TAB], [JOY_BUTTON_B, JOY_BUTTON_BACK])
		if skip:
			_end(true)
			return
		if adv:
			if int(_shown) < _line_len:
				_shown = float(_line_len)
			else:
				_next()
	else:
		if int(_shown) >= _line_len and _clip_left <= 0.0:
			_auto -= delta
			if _auto <= 0.0:
				_next()


func _mouse_click() -> bool:
	var down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var was := bool(_was.get("mouse", true))
	_was["mouse"] = down
	return down and not was


func _pressed(key: String, keys: Array, pads: Array) -> bool:
	var down := false
	for k in keys:
		down = down or Input.is_physical_key_pressed(k)
	for d in Input.get_connected_joypads():
		for b in pads:
			down = down or Input.is_joy_button_pressed(d, b)
	var was := bool(_was.get(key, true))
	_was[key] = down
	return down and not was
