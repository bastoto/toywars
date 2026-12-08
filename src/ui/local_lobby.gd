class_name LocalLobby
extends Control
## Split-screen lobby: up to 4 players join by pressing A / Enter on their own controller or keyboard,
## then pick a name, team and colour with that device and ready up. Everyone ready -> match options.
## Per device: up/down field · left/right change · A/Enter ready (again = continue) · B/Esc unready/leave.

const FIELDS := ["name", "team", "color"]
const NAMES := ["Sarge", "Rookie", "Ace", "Bolt", "Rocket", "Ziggy", "Nova", "Pixel", "Dash", "Gizmo", "Captain Crayon", "Major Mayhem"]

var menu: MainMenu
var slots: Array = []           ## [{device, name, team, color_i, field, ready, name_i}]
var _cards: Array[PanelContainer] = []
var _banner: Label
var _stick := {}                ## device -> Vector2i last stick direction
var _continue: Button
var _age := 0.0


func _process(delta: float) -> void:
	_age += delta


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 46)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 58)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	root.mouse_filter = MOUSE_FILTER_IGNORE
	margin.add_child(root)
	var title := UiTheme.label(44, HORIZONTAL_ALIGNMENT_LEFT, 9)
	title.text = "LOCAL MULTIPLAYER"
	title.add_theme_color_override("font_color", UiTheme.YELLOW)
	root.add_child(title)
	var sub := UiTheme.label(20, HORIZONTAL_ALIGNMENT_LEFT, 4, true)
	sub.text = "Up to 4 players on one screen. Grab a controller (or the keyboard) and press A / Enter to join!"
	sub.add_theme_color_override("font_color", UiTheme.CREAM)
	root.add_child(sub)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(row)
	for i in 4:
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(276, 0)
		pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pc.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx := i
		pc.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and idx >= slots.size():
				_join(-1))
		row.add_child(pc)
		_cards.append(pc)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	root.add_child(foot)
	_banner = UiTheme.label(24, HORIZONTAL_ALIGNMENT_LEFT, 6)
	_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_banner.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_banner.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	foot.add_child(_banner)
	var back := MenuButtons.big_button("Back", UiTheme.LILAC, 170, 52, 24)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func() -> void: menu.pop())
	foot.add_child(back)
	_continue = MenuButtons.big_button("Continue", UiTheme.GREEN, 220, 52, 26)
	_continue.focus_mode = Control.FOCUS_NONE
	_continue.pressed.connect(_continue_pressed)
	foot.add_child(_continue)
	Settings.input_device_changed.connect(func(_p: bool) -> void: _refresh())
	Input.joy_connection_changed.connect(_on_joy_changed)
	# whoever opened the lobby is already in
	_join(Settings.last_pad_device if Settings.last_input_pad else -1)


func hints() -> Array:
	return [[["k:%d" % KEY_ENTER], ["b:%d" % JOY_BUTTON_A], "Join / ready"], HintBar.change(), [["k:%d" % KEY_ESCAPE], ["b:%d" % JOY_BUTTON_B], "Leave"]]


func focus_default() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f:
		f.release_focus()


func _on_joy_changed(device: int, connected: bool) -> void:
	if not connected:
		for i in range(slots.size() - 1, -1, -1):
			if slots[i].device == device:
				slots.remove_at(i)
		_refresh()


func _slot_of(device: int) -> int:
	for i in slots.size():
		if slots[i].device == device:
			return i
	return -1


func _join(device: int) -> void:
	if _slot_of(device) >= 0 or slots.size() >= 4:
		return
	var n := slots.size()
	var used_colors := slots.map(func(s: Dictionary) -> int: return s.color_i)
	var ci := 0
	while ci in used_colors:
		ci += 1
	slots.append({"device": device, "name": Settings.player_name if n == 0 else tr("Player %d") % (n + 1), "name_i": -1,
		"team": n % 2, "color_i": ci, "field": 0, "ready": false})
	UiTheme.sound("ui_select", -4.0)
	_refresh()
	MenuButtons.pop(_cards[n], 0.08)


func _leave(i: int) -> void:
	slots.remove_at(i)
	UiTheme.sound("ui_back", -6.0)
	_refresh()


func _all_ready() -> bool:
	if slots.is_empty():
		return false
	for s in slots:
		if not s.ready:
			return false
	return true


func _continue_pressed() -> void:
	if not _all_ready():
		UiTheme.sound("ui_back", -8.0)
		return
	var locals: Array = []
	for s: Dictionary in slots:
		locals.append({"name": s.name, "device": s.device if slots.size() > 1 else HumanController.DEVICE_ANY, "team": s.team,
			"color": Teams.FFA_COLORS[s.color_i % Teams.FFA_COLORS.size()]})
	var setup := MatchSetupScreen.new()
	setup.variant = "local"
	setup.locals = locals
	menu.push(setup)


# --- per-device input -----------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if menu == null or menu.top() != self or _age < 0.2:
		return
	var dev := -99
	var act := ""
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		dev = -1
		match (event as InputEventKey).physical_keycode:
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: act = "accept"
			KEY_ESCAPE, KEY_BACKSPACE: act = "back"
			KEY_UP, KEY_W: act = "up"
			KEY_DOWN, KEY_S: act = "down"
			KEY_LEFT, KEY_A: act = "left"
			KEY_RIGHT, KEY_D: act = "right"
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		dev = event.device
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_A, JOY_BUTTON_START: act = "accept"
			JOY_BUTTON_B, JOY_BUTTON_BACK: act = "back"
			JOY_BUTTON_DPAD_UP: act = "up"
			JOY_BUTTON_DPAD_DOWN: act = "down"
			JOY_BUTTON_DPAD_LEFT: act = "left"
			JOY_BUTTON_DPAD_RIGHT: act = "right"
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if jm.axis == JOY_AXIS_LEFT_X or jm.axis == JOY_AXIS_LEFT_Y:
			var prev: Vector2i = _stick.get(jm.device, Vector2i.ZERO)
			var v := Vector2i(prev)
			var d := 0 if absf(jm.axis_value) < 0.5 else (1 if jm.axis_value > 0 else -1)
			if jm.axis == JOY_AXIS_LEFT_X:
				v.x = d
			else:
				v.y = d
			_stick[jm.device] = v
			if v != prev and (v.x != 0 and v.x != prev.x or v.y != 0 and v.y != prev.y):
				dev = jm.device
				if v.x != prev.x and v.x != 0:
					act = "right" if v.x > 0 else "left"
				else:
					act = "down" if v.y > 0 else "up"
	if dev == -99 or act == "":
		return
	get_viewport().set_input_as_handled()
	_device_action(dev, act)


func _device_action(dev: int, act: String) -> void:
	var i := _slot_of(dev)
	if i < 0:
		if act == "accept":
			_join(dev)
		elif act == "back" and slots.is_empty():
			menu.pop()
		elif act == "back":
			menu.pop()
		return
	var s: Dictionary = slots[i]
	match act:
		"accept":
			if s.ready and _all_ready():
				_continue_pressed()
				return
			s.ready = true
			UiTheme.sound("ui_select", -4.0)
			MenuButtons.pop(_cards[i], 0.06)
		"back":
			if s.ready:
				s.ready = false
				UiTheme.sound("ui_back", -6.0)
			else:
				_leave(i)
				return
		"up", "down":
			if s.ready:
				return
			s.field = posmod(s.field + (1 if act == "down" else -1), FIELDS.size())
			UiTheme.sound("ui_move", -12.0)
		"left", "right":
			if s.ready:
				return
			var d := 1 if act == "right" else -1
			match FIELDS[s.field]:
				"name":
					s.name_i = posmod(s.name_i + d, NAMES.size() + 1)
					s.name = (Settings.player_name if i == 0 else tr("Player %d") % (i + 1)) if s.name_i == NAMES.size() else NAMES[s.name_i]
				"team":
					s.team = 1 - s.team
				"color":
					var used := slots.map(func(o: Dictionary) -> int: return o.color_i)
					var c: int = s.color_i
					for k in Teams.FFA_COLORS.size():
						c = posmod(c + d, Teams.FFA_COLORS.size())
						if not c in used:
							break
					s.color_i = c
			UiTheme.sound("ui_move", -8.0)
	_refresh()


# --- drawing --------------------------------------------------------------------------------------------

func _refresh() -> void:
	for i in 4:
		var pc := _cards[i]
		for c in pc.get_children():
			pc.remove_child(c)
			c.queue_free()
		if i < slots.size():
			_fill_card(pc, i, slots[i])
		else:
			_empty_card(pc, i)
	var n := slots.size()
	var ready := _all_ready()
	_continue.disabled = not ready
	if n == 0:
		_banner.text = tr("Press A / Enter to join")
	elif ready:
		_banner.text = tr("Everyone's ready! Press A / Enter again to continue.")
		_banner.add_theme_color_override("font_color", UiTheme.GREEN)
	else:
		var waiting := slots.filter(func(s: Dictionary) -> bool: return not s.ready).size()
		_banner.text = tr("%d joined · waiting for %d to get ready") % [n, waiting]
		_banner.add_theme_color_override("font_color", UiTheme.CREAM)


func _empty_card(pc: PanelContainer, i: int) -> void:
	pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.2, 0.55), 24, 3, Color(1, 1, 1, 0.15), Vector2(16, 16)))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(vb)
	var p := UiTheme.label(54, HORIZONTAL_ALIGNMENT_CENTER, 8)
	p.text = "P%d" % (i + 1)
	p.add_theme_color_override("font_color", Color(1, 1, 1, 0.25))
	vb.add_child(p)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	var st := Settings.pad_style()
	hb.add_child(InputGlyph.make("b:%d" % JOY_BUTTON_A, st, 36))
	var or_l := UiTheme.label(18, HORIZONTAL_ALIGNMENT_CENTER, 3)
	or_l.text = "or"
	hb.add_child(or_l)
	hb.add_child(InputGlyph.make("k:%d" % KEY_ENTER, st, 36))
	vb.add_child(hb)
	var j := UiTheme.label(22, HORIZONTAL_ALIGNMENT_CENTER, 5)
	j.text = "to join"
	j.add_theme_color_override("font_color", UiTheme.DIM)
	vb.add_child(j)
	if i >= Input.get_connected_joypads().size() + 1:
		var w := UiTheme.para(15, Color(1, 1, 1, 0.45))
		w.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w.text = "Connect another controller"
		vb.add_child(w)


func _fill_card(pc: PanelContainer, i: int, s: Dictionary) -> void:
	var col: Color = Teams.FFA_COLORS[s.color_i % Teams.FFA_COLORS.size()]
	var sb := UiTheme.box(Color(0.14, 0.11, 0.27, 0.94), 24, 4, UiTheme.GREEN if s.ready else Color(1, 1, 1, 0.5), Vector2(14, 12))
	sb.shadow_color = Color(UiTheme.GREEN, 0.45) if s.ready else Color(0, 0, 0, 0.3)
	sb.shadow_size = 14
	pc.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	var p := UiTheme.label(42, HORIZONTAL_ALIGNMENT_LEFT, 8)
	p.text = "P%d" % (i + 1)
	p.add_theme_color_override("font_color", col.lightened(0.2))
	head.add_child(p)
	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 0)
	head.add_child(dv)
	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 6)
	dev_row.add_child(HudIcon.make("keyboard" if s.device < 0 else "gamepad", Color(0.9, 0.9, 0.95), 26))
	var dn := UiTheme.label(14, HORIZONTAL_ALIGNMENT_LEFT, 3, true)
	dn.text = tr("Keyboard + mouse") if s.device < 0 else (Input.get_joy_name(s.device) if Input.get_joy_name(s.device) != "" else tr("Controller %d") % (s.device + 1))
	dn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	dn.clip_text = true
	dn.custom_minimum_size.x = 150
	dn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	dev_row.add_child(dn)
	dv.add_child(dev_row)
	# a little trooper badge in the player's team colour, ringed with their own colour
	var badge := Control.new()
	badge.custom_minimum_size = Vector2(0, 110)
	badge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tcol := GameText.team_color(s.team)
	badge.draw.connect(func() -> void:
		var c := badge.size * 0.5
		badge.draw_circle(c + Vector2(0, 4), 50, Color(0, 0, 0, 0.25))
		badge.draw_circle(c, 50, Color(1, 1, 1, 0.08))
		badge.draw_arc(c, 50, 0, TAU, 48, col, 6, true)
		HudIcon.paint(badge, "trooper", Rect2(c - Vector2(42, 42), Vector2(84, 84)), tcol))
	vb.add_child(badge)
	var labels := {"name": "Name", "team": "Team", "color": "Colour"}
	var values := {"name": s.name, "team": GameText.team_name(s.team), "color": tr(["Green", "Orange", "Blue", "Yellow", "Purple", "Red", "Cyan", "White", "Brown", "Pink", "Graphite", "Lime"][s.color_i % 12])}
	for f in FIELDS.size():
		var key: String = FIELDS[f]
		var sel: bool = f == s.field and not s.ready
		var fr := PanelContainer.new()
		fr.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.14 if sel else 0.05), 12, 3 if sel else 0, UiTheme.YELLOW, Vector2(10, 3)))
		var fh := HBoxContainer.new()
		fh.add_theme_constant_override("separation", 6)
		fr.add_child(fh)
		var fl := UiTheme.label(15, HORIZONTAL_ALIGNMENT_LEFT, 3)
		fl.text = labels[key]
		fl.custom_minimum_size.x = 62
		fl.add_theme_color_override("font_color", UiTheme.DIM)
		fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fh.add_child(fl)
		if key == "team":
			var sw := ColorRect.new()
			sw.color = GameText.team_color(s.team)
			sw.custom_minimum_size = Vector2(16, 16)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fh.add_child(sw)
		elif key == "color":
			var sw2 := ColorRect.new()
			sw2.color = col
			sw2.custom_minimum_size = Vector2(16, 16)
			sw2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fh.add_child(sw2)
		var fv := UiTheme.label(19, HORIZONTAL_ALIGNMENT_CENTER, 4)
		fv.text = ("< %s >" % values[key]) if sel else str(values[key])
		fv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fv.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		fv.clip_text = true
		fv.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		fv.add_theme_color_override("font_color", UiTheme.YELLOW if sel else UiTheme.CREAM)
		fh.add_child(fv)
		vb.add_child(fr)
	var rd := PanelContainer.new()
	rd.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.GREEN if s.ready else Color(1, 1, 1, 0.08), 14, 0, Color.WHITE, Vector2(8, 4)))
	rd.custom_minimum_size.y = 44
	var rh := HBoxContainer.new()
	rh.alignment = BoxContainer.ALIGNMENT_CENTER
	rh.add_theme_constant_override("separation", 8)
	rd.add_child(rh)
	if s.ready:
		var rl := UiTheme.label(28, HORIZONTAL_ALIGNMENT_CENTER, 0)
		rl.text = "READY!"
		rl.add_theme_color_override("font_color", UiTheme.INK)
		rh.add_child(rl)
	else:
		var st := Settings.pad_style(s.device if s.device >= 0 else -1)
		rh.add_child(InputGlyph.make("b:%d" % JOY_BUTTON_A if s.device >= 0 else "k:%d" % KEY_ENTER, st, 28))
		var rl2 := UiTheme.label(19, HORIZONTAL_ALIGNMENT_CENTER, 4)
		rl2.text = "Ready up"
		rh.add_child(rl2)
	vb.add_child(rd)
