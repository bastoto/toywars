class_name RadioPopup
extends Control
## GTA-style station card on a player's HUD when the vehicle radio changes (Game.radio.popup, docs/RADIO.md):
## a "logo" tile in the station colour with its number, the station name, frequency and tagline, the dial as
## five dots, the song on air, and (the first time you get into a vehicle) the radio buttons. Fades out after
## a few seconds. Built by Hud; one per local view.

const SHOW_S := 3.2
const HINT_S := 5.5
const FADE_S := 0.45

var participant: Participant
var scale_k := 1.0
var top := 104.0                         ## distance from the top of the view (Hud sets it, scaled)

var _card: PanelContainer
var _tile: PanelContainer
var _num: Label
var _name: Label
var _sub: Label
var _song: Label
var _hint: Label
var _dots: HBoxContainer
var _t := 0.0
var _box: StyleBoxFlat
var _tile_box: StyleBoxFlat


func _ready() -> void:
	# anchors first, then explicit offsets: on a HUD rebuild (language change) the parent already has a size and
	# set_anchors_preset alone would move the offsets to keep the old position (the card ended up on the left)
	set_anchors_preset(PRESET_CENTER_TOP, true)
	offset_left = 0.0
	offset_right = 0.0
	offset_top = top
	offset_bottom = top
	mouse_filter = MOUSE_FILTER_IGNORE
	_build()
	modulate.a = 0.0
	visible = false
	if Game.radio:
		Game.radio.popup.connect(_on_popup)


func _build() -> void:
	var s := scale_k
	_card = PanelContainer.new()
	_card.mouse_filter = MOUSE_FILTER_IGNORE
	_box = UiTheme.box(Color(0.1, 0.07, 0.18, 0.82), int(18 * s), int(3 * s), Color(1, 1, 1, 0.6), Vector2(14, 10) * s)
	_box.shadow_color = Color(0, 0, 0, 0.3)
	_box.shadow_size = int(8 * s)
	_card.add_theme_stylebox_override("panel", _box)
	_card.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_card.grow_horizontal = GROW_DIRECTION_BOTH
	_card.offset_top = 0
	add_child(_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(14 * s))
	row.mouse_filter = MOUSE_FILTER_IGNORE
	_card.add_child(row)
	# logo tile: big station number on the station colour, slightly tilted like a sticker
	_tile = PanelContainer.new()
	_tile.mouse_filter = MOUSE_FILTER_IGNORE
	_tile_box = UiTheme.box(UiTheme.PINK, int(16 * s), int(4 * s), Color(1, 1, 1, 0.95), Vector2(10, 2) * s)
	_tile.add_theme_stylebox_override("panel", _tile_box)
	_tile.custom_minimum_size = Vector2(74, 74) * s
	_tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tile.pivot_offset = Vector2(37, 37) * s
	_tile.rotation = deg_to_rad(-5.0)
	row.add_child(_tile)
	_num = UiTheme.label(50 * s, HORIZONTAL_ALIGNMENT_CENTER, int(8 * s))
	_num.add_theme_color_override("font_color", Color.WHITE)
	_num.add_theme_color_override("font_outline_color", UiTheme.INK)
	_num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_num.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tile.add_child(_num)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(1 * s))
	col.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(col)
	_name = UiTheme.label(32 * s, HORIZONTAL_ALIGNMENT_LEFT, int(7 * s))
	_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	col.add_child(_name)
	_sub = UiTheme.label(16 * s, HORIZONTAL_ALIGNMENT_LEFT, int(4 * s))
	_sub.add_theme_color_override("font_color", UiTheme.CREAM)
	_sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	col.add_child(_sub)
	_dots = HBoxContainer.new()
	_dots.add_theme_constant_override("separation", int(6 * s))
	_dots.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(_dots)
	_song = UiTheme.label(15 * s, HORIZONTAL_ALIGNMENT_LEFT, int(4 * s))
	_song.add_theme_color_override("font_color", UiTheme.DIM)
	_song.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	col.add_child(_song)
	_hint = UiTheme.label(14 * s, HORIZONTAL_ALIGNMENT_LEFT, int(4 * s))
	_hint.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	_hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	col.add_child(_hint)


func _on_popup(info: Dictionary) -> void:
	if participant == null or info.is_empty():
		return
	var who: Variant = info.get("participant")
	if who != null and who != participant:
		return
	if not Radio.pawn_has_radio(participant.pawn):
		return
	var on := bool(info.get("on", true))
	var col: Color = info.get("color", UiTheme.PINK) if on else Color(0.45, 0.43, 0.52)
	_tile_box.bg_color = col
	_box.border_color = col.lightened(0.25) if on else Color(1, 1, 1, 0.35)
	_num.text = str(info.get("num", "")) if on else "-"
	_name.text = str(info.get("name", "")) if on else tr("Radio off")
	_name.add_theme_color_override("font_color", col.lightened(0.35) if on else UiTheme.DIM)
	_sub.text = ("%s  ·  %s" % [info.get("freq", ""), info.get("tag", "")]) if on else tr("Your music is back.")
	for c in _dots.get_children():
		_dots.remove_child(c)
		c.queue_free()
	for i in int(info.get("count", 0)):   # the dial: one pip per station, the tuned one lit and wider
		var cur := on and i == int(info.get("index", -1))
		var d := Panel.new()
		d.mouse_filter = MOUSE_FILTER_IGNORE
		d.custom_minimum_size = Vector2(26 if cur else 12, 8) * scale_k
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d.add_theme_stylebox_override("panel", UiTheme.box(col.lightened(0.3) if cur else Color(1, 1, 1, 0.35), int(4 * scale_k), 0, Color.WHITE, Vector2.ZERO))
		_dots.add_child(d)
	var song := str(info.get("song", ""))
	_song.text = (tr("Now playing") + ": " + song) if on and song != "" else (str(info.get("dj", "")) if on else "")
	_song.visible = _song.text != ""
	var hint := bool(info.get("hint", false)) or not on
	_hint.text = _controls_text() if hint else ""
	_hint.visible = hint
	_t = HINT_S if bool(info.get("hint", false)) else SHOW_S
	visible = true
	modulate.a = 1.0
	_tile.scale = Vector2(1.18, 1.18)
	var tw := create_tween()
	tw.tween_property(_tile, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## "Radio: T on/off · , . station" with this player's own buttons.
func _controls_text() -> String:
	var dev := participant.device if participant else -1
	var pad := dev >= 0 or (dev == HumanController.DEVICE_ANY and Settings.last_input_pad)
	var style := Settings.pad_style() if pad else "xbox"
	var first := func(action: String) -> String:
		var l: Array = Settings.binding_list(action, pad)
		return Bindings.label(str(l[0]), style) if not l.is_empty() else "—"
	var station: String = "%s / %s" % [first.call("radio_prev"), first.call("radio_next")]
	if not pad:
		station += " · " + tr("wheel") + " · 1-%d" % RadioData.STATIONS.size()
	return "%s %s   %s %s" % [first.call("radio"), tr("on / off"), station, tr("station")]


func _process(delta: float) -> void:
	if not visible:
		return
	_t -= delta
	if participant == null or not Radio.pawn_has_radio(participant.pawn):
		_t = minf(_t, FADE_S)
	if _t <= 0.0:
		visible = false
		modulate.a = 0.0
	elif _t < FADE_S:
		modulate.a = _t / FADE_S
