class_name ControlsHelp
extends Control
## "How to play" controls sheet: every action with its current keyboard/mouse and gamepad buttons
## (follows rebinding), plus a few gameplay tips. Opened from the pause menu and the main menu.

signal closed

var device := HumanController.DEVICE_ANY
var input_filter: Callable
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.45)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cc)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.96))
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	var t := UiTheme.label(44, HORIZONTAL_ALIGNMENT_CENTER, 9)
	t.text = "CONTROLS"
	t.add_theme_color_override("font_color", UiTheme.YELLOW)
	vb.add_child(t)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)
	var st := Settings.pad_style(device if device >= 0 else -1)
	var actions: Array = ["move", "look"] + Bindings.ACTIONS.filter(func(a: String) -> bool: return not a.begins_with("move_"))
	var half := ceili(actions.size() / 2.0)
	for col_head in 2:
		for h in ["", "Keyboard / mouse", "Gamepad"]:
			var l := UiTheme.label(15, HORIZONTAL_ALIGNMENT_CENTER, 3)
			l.text = h
			l.add_theme_color_override("font_color", UiTheme.DIM)
			grid.add_child(l)
	for i in half:
		for c in 2:
			var idx := i + c * half
			if idx >= actions.size():
				for k in 3:
					grid.add_child(Control.new())
				continue
			var a: String = actions[idx]
			var name := UiTheme.label(20, HORIZONTAL_ALIGNMENT_LEFT, 4)
			name.custom_minimum_size.x = 210
			name.text = {"move": "Move", "look": "Look / aim"}.get(a, Bindings.LABELS.get(a, a))
			grid.add_child(name)
			grid.add_child(_glyphs(a, false, st))
			grid.add_child(_glyphs(a, true, st))
	var tips := UiTheme.para(17, UiTheme.CREAM)
	tips.custom_minimum_size.x = 900
	tips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tips.text = "Walk up to a sleeping toy and take it over. Exit any time: your trooper pops back out.\nToys: Fire and Alt fire are the toy's weapons, Jump/Brake fly up and down, Special is its trick."
	vb.add_child(tips)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 20)
	vb.add_child(foot)
	var back := MenuButtons.big_button("Back", UiTheme.YELLOW, 220, 50, 24)
	back.pressed.connect(_close)
	foot.add_child(back)
	foot.add_child(HintBar.make([HintBar.back()], 26))
	back.grab_focus.call_deferred()


func _glyphs(a: String, pad: bool, st: String) -> Control:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 4)
	hb.custom_minimum_size.x = 150
	var codes: Array = []
	if a == "move":
		codes = ["stick:l"] if pad else Settings.binding_list("move_forward", false).slice(0, 1) + Settings.binding_list("move_left", false).slice(0, 1) \
			+ Settings.binding_list("move_back", false).slice(0, 1) + Settings.binding_list("move_right", false).slice(0, 1)
	elif a == "look":
		codes = ["stick:r"] if pad else ["mouse:move"]
	else:
		codes = Settings.binding_list(a, pad)
	if codes.is_empty():
		var l := UiTheme.label(18, HORIZONTAL_ALIGNMENT_CENTER, 0)
		l.text = "—"
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.3))
		hb.add_child(l)
	for c in codes:
		hb.add_child(InputGlyph.make(c, st, 30))
	return hb


func _input(event: InputEvent) -> void:
	if input_filter.is_valid() and not input_filter.call(event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		UiTheme.sound("ui_back", -6.0)
		_close()


func _close() -> void:
	if _busy:
		return
	_busy = true
	closed.emit()
	queue_free()
