class_name MatchSetupScreen
extends Control
## Match options before playing: mode cards, room (built-in + editor rooms, with a top-down preview),
## your team, bots and their skill, score / time limits, friendly fire. Variants:
##   "solo"  Custom match vs bots      "local" after the local lobby (split-screen players come from it)
##   "host"  Online host: + server name, max players, fill with bots, port.
## The last choices are remembered (Settings.last_setup).

const MODES := ["tdm", "ffa", "ctf", "koth", "takeover"]
const MODE_ICON := {"tdm": "ko", "ffa": "star", "ctf": "flag", "koth": "crown", "takeover": "toy"}
const MODE_DESC := {
	"tdm": "Two teams. Every knock-out scores for your team.",
	"ffa": "Everyone for themselves. First to the score limit wins.",
	"ctf": "Steal the enemy flag on foot and bring it home to your own flag.",
	"koth": "Stand in the glowing toybox zone to score. Push everyone else out!",
	"takeover": "Your team scores every few seconds for each toy it controls. Grab them all!",
}
const SCORES := {"tdm": [10, 15, 25, 40, 50], "ffa": [5, 10, 15, 20, 30], "ctf": [1, 3, 5, 7, 10], "koth": [50, 100, 150, 200, 300], "takeover": [30, 60, 90, 120, 180]}
const SCORE_UNIT := {"tdm": "knock-outs", "ffa": "knock-outs", "ctf": "captures", "koth": "points", "takeover": "points"}
const TIMES := [180.0, 300.0, 600.0, 900.0, 1200.0, 1800.0, 359999.0]
const SKILLS := [0.2, 0.45, 0.7, 0.95]

var menu: MainMenu
var variant := "solo"
var locals: Array = []
var _mode := "tdm"
var _rows := {}
var _strip: ModeStrip
var _preview: RoomPreview
var _summary: Label
var _mode_title: Label
var _mode_desc: Label
var _room_vals: Array = []
var _start: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var last: Dictionary = Settings.last_setup
	_mode = str(last.get("mode", "tdm")) if str(last.get("mode", "tdm")) in MODES else "tdm"
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 46)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 58)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.mouse_filter = MOUSE_FILTER_IGNORE
	margin.add_child(root)
	var title := UiTheme.label(40, HORIZONTAL_ALIGNMENT_LEFT, 9)
	title.text = {"solo": "CUSTOM MATCH", "local": "LOCAL MATCH", "host": "HOST ONLINE GAME"}[variant]
	title.add_theme_color_override("font_color", UiTheme.YELLOW)
	root.add_child(title)
	_strip = ModeStrip.new()
	_strip.index = MODES.find(_mode)
	_strip.changed.connect(func(i: int) -> void:
		_mode = MODES[i]
		_on_mode())
	root.add_child(_strip)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UiTheme.panel_box(0.9))
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	left.add_child(sc)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 16)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 4)
	sc.add_child(pad)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	pad.add_child(rows)
	_build_rows(rows, last)
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UiTheme.panel_box(0.9))
	right.custom_minimum_size.x = 400
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)
	_mode_title = UiTheme.label(28, HORIZONTAL_ALIGNMENT_LEFT, 6)
	_mode_title.add_theme_color_override("font_color", UiTheme.YELLOW)
	rv.add_child(_mode_title)
	_mode_desc = UiTheme.para(17, UiTheme.CREAM)
	rv.add_child(_mode_desc)
	_preview = RoomPreview.new()
	_preview.custom_minimum_size = Vector2(0, 220)
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(_preview)
	_summary = UiTheme.para(16, UiTheme.DIM)
	_summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	rv.add_child(_summary)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 14)
	root.add_child(foot)
	var back := MenuButtons.big_button("Back", UiTheme.LILAC, 180, 54, 24)
	back.pressed.connect(func() -> void: menu.pop())
	foot.add_child(back)
	_start = MenuButtons.big_button({"solo": "START!", "local": "START!", "host": "HOST!"}[variant], UiTheme.GREEN, 260, 54, 28)
	_start.pressed.connect(_on_start)
	foot.add_child(_start)
	_on_mode()


func hints() -> Array:
	return [HintBar.change(), HintBar.accept(), HintBar.back()]


func focus_default() -> void:
	_strip.grab_focus()


func _build_rows(rows: VBoxContainer, last: Dictionary) -> void:
	if variant == "host":
		var sn := TextRow.make("Server name", Settings.server_name if Settings.server_name != "" else tr("%s's toybox") % Settings.player_name,
			["Toy Box Brawl", "Bedroom Battle", "Green Army HQ", "Plastic Paradise", "Blanket Fort"])
		sn.desc = "Shown in other players' LAN server browser."
		rows.add_child(sn)
		_rows["server_name"] = sn
		var mp := Selector.make("Max players", range(2, 17).map(func(i: int) -> String: return str(i)), range(2, 17), Settings.host_max_players - 2)
		rows.add_child(mp)
		_rows["max_players"] = mp
		var fill := Selector.toggle("Fill with bots", Settings.host_bots_fill)
		rows.add_child(fill)
		_rows["fill"] = fill
		fill.changed.connect(func(_i: int) -> void: _on_change())
		var ports: Array = range(24680, 24690)
		if not Settings.host_port in ports:
			ports.append(Settings.host_port)
		var port := Selector.make("Port", ports.map(func(p: int) -> String: return str(p)), ports, ports.find(Settings.host_port))
		rows.add_child(port)
		_rows["port"] = port
	var rooms: Array = MapLibrary.BUILTIN.duplicate()
	var names: Array = rooms.map(func(r: String) -> String: return MapLibrary.display_name(r))
	for f in MapLibrary.saved_rooms():
		rooms.append(f)
		names.append(str(f).capitalize())
	_room_vals = rooms
	var room := Selector.make("Room", names, rooms, maxi(rooms.find(last.get("room", "bedroom")), 0))
	rows.add_child(room)
	_rows["room"] = room
	if variant != "local":
		var team := Selector.make("Your team", [GameText.team_name(0), GameText.team_name(1)], [0, 1], int(last.get("team", 0)))
		rows.add_child(team)
		_rows["team"] = team
	var bots := Selector.make("Bots", range(0, 16).map(func(i: int) -> String: return str(i)), range(0, 16), int(last.get("bots", 7)))
	rows.add_child(bots)
	_rows["bots"] = bots
	var skill := Selector.make("Bot skill", ["Rookie", "Soldier", "Veteran", "General"], SKILLS, Selector.closest(SKILLS, float(last.get("skill", 0.45))))
	rows.add_child(skill)
	_rows["skill"] = skill
	var score := Selector.make("Score limit", ["-"], [0], int(last.get("score_i", 2)))
	rows.add_child(score)
	_rows["score"] = score
	var times := TIMES.map(func(t: float) -> String: return tr("No limit") if t > 99999.0 else tr("%d min") % int(t / 60.0))
	var time := Selector.make("Time limit", times, TIMES, Selector.closest(TIMES, float(last.get("time", 600.0))))
	rows.add_child(time)
	_rows["time"] = time
	var ff := Selector.toggle("Friendly fire", bool(last.get("ff", false)))
	rows.add_child(ff)
	_rows["ff"] = ff
	# household objects (fridge, TV, books...): off in versus by default (interact lane, docs/INTERACTION.md)
	var ix := Selector.toggle("Interactive objects", bool(last.get("ix", false)))
	rows.add_child(ix)
	_rows["ix"] = ix
	var tod := Selector.make("Time of day", Lighting.TIMES.map(func(t: String) -> String: return Lighting.TIME_NAMES[t]), Lighting.TIMES,
		maxi(Lighting.TIMES.find(str(last.get("tod", "afternoon"))), 0))
	rows.add_child(tod)
	_rows["tod"] = tod
	for k in _rows:
		var r: SettingRow = _rows[k]
		r.row_height = 42
		if r is Selector:
			(r as Selector).value_width = 280
			(r as Selector).changed.connect(func(_i: int) -> void: _on_change())
		elif r is TextRow:
			(r as TextRow).text_changed.connect(func(_t: String) -> void: _on_change())


func _on_mode() -> void:
	var sc: Selector = _rows["score"]
	var i := sc.index if sc.options.size() > 1 else int(Settings.last_setup.get("score_i", 2))
	var vals: Array = SCORES[_mode]
	sc.set_options(vals.map(func(v: int) -> String: return "%d %s" % [v, tr(SCORE_UNIT[_mode])]), vals, false)
	sc.set_index(clampi(i, 0, vals.size() - 1))
	if _rows.has("team"):
		(_rows.team as SettingRow).disabled = _mode == "ffa"
	_mode_title.text = tr(GameText.MODE_NAMES[_mode]).to_upper()
	_mode_desc.text = tr(MODE_DESC[_mode])
	_on_change()


func _on_change() -> void:
	var room_name: String = (_rows.room as Selector).value()
	_preview.set_room(MapLibrary.get_map(room_name), _mode)
	var fill: bool = _rows.has("fill") and (_rows.fill as Selector).value()
	(_rows.bots as SettingRow).disabled = fill
	var bots: int = (_rows.bots as Selector).value()
	if fill:
		bots = int((_rows.max_players as Selector).value()) - 1
	var parts: Array[String] = []
	var data := MapLibrary.get_map(room_name)
	parts.append(tr("%d toys · %d props") % [(data.get("toys", []) as Array).size(), (data.get("props", []) as Array).size()])
	var humans := locals.size() if variant == "local" else 1
	parts.append(tr("%d players") % (humans + bots) + "  (" + (tr("%d bots") % bots) + ")")
	if variant == "host":
		parts.append(tr("Friends join on port %d") % int((_rows.port as Selector).value()))
	_summary.text = "\n".join(parts)


func config() -> Dictionary:
	var r := _rows
	var team: int = (r.team as Selector).value() if r.has("team") else 0
	var cfg := {
		"mode": _mode,
		"map": (r.room as Selector).value(),
		"bots": (r.bots as Selector).value(),
		"bot_skill": (r.skill as Selector).value(),
		"score_limit": (r.score as Selector).value(),
		"time_limit": (r.time as Selector).value(),
		"friendly_fire": (r.ff as Selector).value(),
		"interactables": (r.ix as Selector).value(),
		"time_of_day": (r.tod as Selector).value(),
	}
	if variant == "local":
		var ls: Array = []
		for l: Dictionary in locals:
			var e := l.duplicate()
			if _mode == "ffa":
				e["team"] = -1
			ls.append(e)
		cfg["locals"] = ls
	else:
		cfg["locals"] = [{"name": Settings.player_name, "device": HumanController.DEVICE_ANY, "team": team if _mode != "ffa" else -1}]
	if variant == "host":
		cfg["max_players"] = (r.max_players as Selector).value()
		cfg["server_name"] = (r.server_name as TextRow).text.strip_edges().substr(0, 32)
		if (r.fill as Selector).value():
			cfg["bots"] = int(cfg.max_players) - 1
	return cfg


func _remember() -> void:
	var r := _rows
	Settings.last_setup = {"mode": _mode, "room": (r.room as Selector).value(), "bots": (r.bots as Selector).value(),
		"skill": (r.skill as Selector).value(), "score_i": (r.score as Selector).index, "time": (r.time as Selector).value(),
		"ff": (r.ff as Selector).value(), "ix": (r.ix as Selector).value(), "team": (r.team as Selector).value() if r.has("team") else 0,
		"tod": (r.tod as Selector).value()}
	if variant == "host":
		Settings.server_name = (r.server_name as TextRow).text.strip_edges()
		Settings.host_max_players = (r.max_players as Selector).value()
		Settings.host_bots_fill = (r.fill as Selector).value()
		Settings.host_port = (r.port as Selector).value()
	Settings.save_settings()


func _on_start() -> void:
	_remember()
	var cfg := config()
	if variant == "host":
		if not Net.host(cfg, Settings.host_port):
			var d := ToyDialog.ask(self, "Can't host", Net.last_error + "\n" + tr("Another program may be using this port. Try another one."), ["OK"], [UiTheme.YELLOW], 0)
			d.chosen.connect(func(_i: int) -> void: (_rows.port as Selector).grab_focus())
		return
	Game.start_match(cfg)


# =====================================================================================================
## Five big mode cards; left/right picks one.
class ModeStrip extends SettingRow:
	signal changed(i: int)
	var index := 0
	var _cards: Array[PanelContainer] = []

	func _ready() -> void:
		custom_minimum_size.y = 100
		alignment = BoxContainer.ALIGNMENT_CENTER
		add_theme_constant_override("separation", 12)
		focus_entered.connect(_style)
		focus_exited.connect(_style)
		focus_entered.connect(func() -> void: UiTheme.sound("ui_move", -12.0))
		for i in MatchSetupScreen.MODES.size():
			var m: String = MatchSetupScreen.MODES[i]
			var pc := PanelContainer.new()
			pc.custom_minimum_size = Vector2(186, 96)
			pc.mouse_filter = Control.MOUSE_FILTER_STOP
			var idx := i
			pc.gui_input.connect(func(e: InputEvent) -> void:
				if e is InputEventMouseButton and (e as InputEventMouseButton).pressed:
					grab_focus()
					_pick(idx))
			var vb := VBoxContainer.new()
			vb.alignment = BoxContainer.ALIGNMENT_CENTER
			vb.add_theme_constant_override("separation", 4)
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pc.add_child(vb)
			var ic := HudIcon.make(MatchSetupScreen.MODE_ICON[m], [UiTheme.ORANGE, UiTheme.YELLOW, UiTheme.RED, UiTheme.YELLOW, UiTheme.TEAL][i], 40)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			vb.add_child(ic)
			var l := UiTheme.label(19, HORIZONTAL_ALIGNMENT_CENTER, 5)
			l.text = GameText.MODE_NAMES[m]
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 170
			vb.add_child(l)
			add_child(pc)
			_cards.append(pc)
		_style()

	func _draw() -> void:
		pass

	func _pick(i: int) -> void:
		if i == index:
			return
		index = i
		UiTheme.sound("ui_move", -8.0)
		_style()
		MenuButtons.pop(_cards[index], 0.08)
		changed.emit(index)

	func nudge(d: int) -> void:
		_pick(clampi(index + d, 0, _cards.size() - 1))

	func activate() -> void:
		pass

	func _style() -> void:
		for i in _cards.size():
			var sel := i == index
			var foc := sel and has_focus()
			var sb := UiTheme.box(Color(UiTheme.YELLOW, 0.95) if sel else Color(0.14, 0.11, 0.27, 0.88), 20, 4 if foc else (3 if sel else 2),
				Color.WHITE if foc else (UiTheme.YELLOW.darkened(0.3) if sel else Color(1, 1, 1, 0.15)), Vector2(8, 6))
			if foc:
				sb.shadow_color = Color(UiTheme.YELLOW, 0.5)
				sb.shadow_size = 12
			_cards[i].add_theme_stylebox_override("panel", sb)
			var l := _cards[i].get_child(0).get_child(1) as Label
			l.add_theme_color_override("font_color", UiTheme.INK if sel else UiTheme.CREAM)
			l.add_theme_constant_override("outline_size", 0 if sel else 5)
