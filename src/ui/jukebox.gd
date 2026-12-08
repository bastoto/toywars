class_name JukeboxScreen
extends Control
## Jukebox (Credits -> Music Jukebox): every track of the soundtrack grouped by where it plays.
## Select plays it (loops play their loop, stingers once), X / Space stops, Back returns to the credits.

const GROUPS := [
	["Menus", ["menu", "lobby", "credits"], ""],
	["Bedroom", ["match"], "bedroom"],
	["Kitchen", ["match"], "kitchen"],
	["Bathroom", ["match"], "bathroom"],
	["Living room", ["match"], "living_room"],
	["Night", ["match"], "night"],
	["Final minute", ["hurry"], ""],
	["Results", ["results"], ""],
	["Stingers", ["sting"], ""],
]

var menu: Node = null
var _now: Label
var _time: Label
var _buttons := {}   ## id -> Button


func _ready() -> void:
	name = "Jukebox"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 150)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 64)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.93))
	margin.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pc.add_child(vb)
	var title := UiTheme.label(40, HORIZONTAL_ALIGNMENT_CENTER, 8)
	title.text = "JUKEBOX"
	title.add_theme_color_override("font_color", UiTheme.TEAL)
	vb.add_child(title)
	# now playing
	var np := HBoxContainer.new()
	np.alignment = BoxContainer.ALIGNMENT_CENTER
	np.add_theme_constant_override("separation", 14)
	vb.add_child(np)
	var tag := UiTheme.label(18, HORIZONTAL_ALIGNMENT_RIGHT, 4)
	tag.text = "Now playing"
	tag.add_theme_color_override("font_color", UiTheme.DIM)
	np.add_child(tag)
	_now = UiTheme.label(22, HORIZONTAL_ALIGNMENT_LEFT, 5)
	_now.custom_minimum_size.x = 380
	_now.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	np.add_child(_now)
	_time = UiTheme.label(18, HORIZONTAL_ALIGNMENT_LEFT, 4, true)
	_time.add_theme_color_override("font_color", UiTheme.DIM)
	_time.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	np.add_child(_time)
	var stop := MenuButtons.small_button("Stop", UiTheme.RED, 120)
	stop.name = "Stop"
	stop.pressed.connect(Game.music.jukebox_stop)
	np.add_child(stop)
	# track list
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	sc.add_child(list)
	var cols := [UiTheme.YELLOW, UiTheme.BLUE, UiTheme.ORANGE, UiTheme.TEAL, UiTheme.PINK, UiTheme.LILAC, UiTheme.RED, UiTheme.GREEN, UiTheme.YELLOW]
	var gi := 0
	for g in GROUPS:
		var ids := _ids_of(g[1], g[2])
		if ids.is_empty():
			gi += 1
			continue
		var h := UiTheme.label(22, HORIZONTAL_ALIGNMENT_LEFT, 5)
		h.text = g[0]
		h.add_theme_color_override("font_color", cols[gi % cols.size()])
		list.add_child(h)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 6)
		list.add_child(flow)
		for id in ids:
			var b := MenuButtons.small_button(str(MusicDirector.meta(id).title), (cols[gi % cols.size()] as Color).lerp(Color.WHITE, 0.25), 236)
			b.name = id
			b.add_theme_font_size_override("font_size", UiTheme.fs(17))
			b.pressed.connect(Game.music.jukebox_play.bind(id))
			flow.add_child(b)
			_buttons[id] = b
		gi += 1


static func _ids_of(roles: Array, theme: String) -> Array:
	var out: Array = []
	for id in MusicTracks.TRACKS:
		var t: Dictionary = MusicTracks.TRACKS[id]
		if not str(t.role) in roles:
			continue
		if theme == "night" and not bool(t.night):
			continue
		if theme != "" and theme != "night" and (bool(t.night) or str(t.theme) != theme):
			continue
		out.append(id)
	return out


func hints() -> Array:
	return [HintBar.accept("Play"), HintBar.extra(KEY_SPACE, JOY_BUTTON_X, "Stop"), HintBar.back()]


func focus_default() -> void:
	var first: Variant = _buttons.values()[0] if not _buttons.is_empty() else null
	if first:
		(first as Button).grab_focus()


func on_exit() -> void:
	Game.music.jukebox_close("credits")


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_SPACE) \
			or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_X):
		get_viewport().set_input_as_handled()
		Game.music.jukebox_stop()


func _process(_delta: float) -> void:
	var n := Game.music.now_playing()
	if n.is_empty():
		_now.text = tr("Nothing playing")
		_time.text = ""
		return
	_now.text = tr(str(MusicDirector.meta(n.id).title))
	var pos := float(n.pos)
	var len := float(n.len)
	_time.text = "%d:%02d / %d:%02d" % [int(pos) / 60, int(pos) % 60, int(len) / 60, int(len) % 60]
	for id in _buttons:
		(_buttons[id] as Button).modulate = Color(1.25, 1.25, 1.25) if id == n.id else Color.WHITE
