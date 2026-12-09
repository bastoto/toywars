class_name PauseMenu
extends Control
## In-match pause overlay: Resume, Settings, Controls, Leave match (with confirmation).
## Split-screen: whoever paused drives the menu with their own device (keyboard+mouse or their pad);
## other players' input is ignored until it closes. Online the match keeps running behind it.

signal resume_pressed
signal quit_pressed

var participant: Participant          ## who opened it (null = anyone)
var _box: VBoxContainer
var _panel: PanelContainer
var _sub: Control                      ## settings / controls screen on top
var _hints: HintBar
var _age := 0.0                        ## ignore the very press that opened the menu


func _process(delta: float) -> void:
	_age += delta


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	theme = UiTheme.theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.1, 0.0)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	create_tween().tween_property(bg, "color:a", 0.6, 0.18)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cc)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.panel_box(0.95))
	cc.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	_panel.add_child(_box)
	var title := UiTheme.label(58, HORIZONTAL_ALIGNMENT_CENTER, 10)
	title.text = "PAUSED"
	title.add_theme_color_override("font_color", UiTheme.YELLOW)
	_box.add_child(title)
	var m := Game.match_node
	if participant and m and m.local_participants().size() > 1:
		var who := PanelContainer.new()
		who.add_theme_stylebox_override("panel", UiTheme.box(Color(participant.color.darkened(0.1), 0.95), 14, 0, Color.WHITE, Vector2(14, 2)))
		who.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		who.add_child(hb)
		hb.add_child(HudIcon.make("gamepad" if participant.device >= 0 else "keyboard", Color.WHITE, 26))
		var wl := UiTheme.label(20, HORIZONTAL_ALIGNMENT_CENTER, 4)
		wl.text = participant.name
		wl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		hb.add_child(wl)
		_box.add_child(who)
	if m:
		var info := UiTheme.label(19, HORIZONTAL_ALIGNMENT_CENTER, 4, true)
		info.text = "%s  ·  %s" % [tr(m.mode.mode_name), str(m.map_data.get("name", ""))]
		info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		info.add_theme_color_override("font_color", UiTheme.DIM)
		_box.add_child(info)
		if Game.is_online():
			var on := UiTheme.label(17, HORIZONTAL_ALIGNMENT_CENTER, 4, true)
			on.text = "Online match: the game keeps running."
			on.add_theme_color_override("font_color", UiTheme.ORANGE)
			_box.add_child(on)
	var resume := MenuButtons.big_button("Resume", UiTheme.GREEN, 380)
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	_box.add_child(resume)
	if m and m.story != null: # story lane: journal (quests, map, collectibles), src/story/ui/journal.gd
		var jb := MenuButtons.big_button("Journal", UiTheme.YELLOW, 380)
		jb.pressed.connect(func() -> void: _open_sub(load("res://src/story/ui/journal.gd").new()))
		_box.add_child(jb)
	var settings := MenuButtons.big_button("Settings", UiTheme.BLUE, 380)
	settings.pressed.connect(_open_settings)
	_box.add_child(settings)
	var controls := MenuButtons.big_button("Controls", UiTheme.PINK, 380)
	controls.pressed.connect(_open_controls)
	_box.add_child(controls)
	var leave_text := "Stop hosting" if Game.is_online() and Game.is_authority() else "Leave match"
	var quit := MenuButtons.big_button(leave_text, UiTheme.RED, 380)
	quit.pressed.connect(_confirm_quit)
	_box.add_child(quit)
	_hints = HintBar.make([HintBar.accept(), HintBar.back("Resume")], 26)
	_hints.force_pad = -1 if participant == null or participant.device == HumanController.DEVICE_ANY else (1 if participant.device >= 0 else 0)
	_hints.pad_device = participant.device if participant and participant.device >= 0 else -1
	_box.add_child(_hints)
	_panel.pivot_offset = Vector2(220, 220)
	_panel.scale = Vector2(0.9, 0.9)
	create_tween().tween_property(_panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_panel.resized.connect(func() -> void: _panel.pivot_offset = _panel.size * 0.5)
	resume.grab_focus.call_deferred()
	UiTheme.sound("ui_select", -6.0)


## Only the pausing player's devices may drive the menu (mouse always allowed).
func accepts(event: InputEvent) -> bool:
	if participant == null or participant.device == HumanController.DEVICE_ANY:
		return true
	if event is InputEventMouse:
		return true
	if event is InputEventKey:
		return participant.device < 0
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return event.device == participant.device
	return true


func _input(event: InputEvent) -> void:
	if not accepts(event):
		get_viewport().set_input_as_handled()
		return
	if _sub != null or _has_dialog():
		return
	# the pause button (Start / Esc) closes it again
	var start := event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START
	if start:
		get_viewport().set_input_as_handled()
		if _age > 0.25:
			resume_pressed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _sub != null or _has_dialog():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _age > 0.25:
			UiTheme.sound("ui_back", -6.0)
			resume_pressed.emit()


func _has_dialog() -> bool:
	for c in get_children():
		if c is ToyDialog:
			return true
	return false


func _open_settings() -> void:
	var s := SettingsMenu.new()
	s.in_game = true
	s.input_filter = accepts
	_open_sub(s)


func _open_controls() -> void:
	var c := ControlsHelp.new()
	c.device = participant.device if participant else HumanController.DEVICE_ANY
	c.input_filter = accepts
	_open_sub(c)


func _open_sub(c: Control) -> void:
	_panel.visible = false
	_sub = c
	add_child(c)
	c.connect("closed", func() -> void:
		_sub = null
		_panel.visible = true
		_focus_first())


func _focus_first() -> void:
	for c in _box.get_children():
		if c is Button:
			(c as Button).grab_focus()
			return


func _confirm_quit() -> void:
	var host := Game.is_online() and Game.is_authority()
	var msg := "Everyone connected will be sent back to their menu." if host else ("You will leave the online match." if Game.is_online() else "Your progress in this match will be lost.")
	var d := ToyDialog.ask(self, "Stop hosting?" if host else "Leave the match?", msg, ["Leave", "Stay"], [UiTheme.RED, UiTheme.GREEN], 1)
	d.device_filter = accepts
	d.chosen.connect(func(i: int) -> void:
		if i == 0:
			quit_pressed.emit())
