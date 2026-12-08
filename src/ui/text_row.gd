class_name TextRow
extends SettingRow
## Text option row. Keyboard: A/Enter (or a click) starts typing, Enter/Esc/up/down finishes.
## Gamepad: left/right flip through suggestions (ideas), or, with keypad = true, A opens an on-screen
## number pad (IP addresses) so no keyboard is needed.

signal text_changed(text: String)
signal submitted(text: String)

var text := ""
var placeholder := ""
var ideas: Array = []
var keypad := false
var max_length := 24
var field_width := 330.0
var edit: LineEdit
var _idea := -1


static func make(t: String, value: String, idea_list: Array = []) -> TextRow:
	var r := TextRow.new()
	r.title = t
	r.name = t.validate_node_name()
	r.text = value
	r.ideas = idea_list
	return r


func _ready() -> void:
	_build_title()
	edit = LineEdit.new()
	edit.text = text
	edit.placeholder_text = placeholder
	edit.max_length = max_length
	edit.custom_minimum_size = Vector2(field_width, 40)
	edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	edit.focus_mode = Control.FOCUS_CLICK
	edit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	edit.text_changed.connect(func(s: String) -> void:
		text = s
		text_changed.emit(s))
	edit.text_submitted.connect(func(s: String) -> void:
		grab_focus()
		submitted.emit(s))
	edit.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed("ui_cancel") or e.is_action_pressed("ui_up") or e.is_action_pressed("ui_down"):
			grab_focus()
			edit.accept_event())
	edit.focus_exited.connect(queue_redraw)
	add_child(edit)
	super._ready()


func set_text(s: String) -> void:
	text = s
	if edit:
		edit.text = s


func nudge(d: int) -> void:
	if ideas.is_empty():
		return
	_idea = posmod(_idea + d, ideas.size())
	set_text(str(ideas[_idea]))
	text_changed.emit(text)
	UiTheme.sound("ui_move", -8.0)
	MenuButtons.pop(edit, 0.05)


func activate() -> void:
	if keypad and Settings.last_input_pad:
		var kp := Keypad.new()
		kp.target = self
		var host: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
		host.add_child(kp)
		return
	edit.grab_focus()
	edit.caret_column = edit.text.length()


func is_row_focused() -> bool:
	return has_focus() or (edit != null and edit.has_focus())


func repeats() -> bool:
	return false


## On-screen number pad for typing an address with a gamepad.
class Keypad extends Control:
	var target: TextRow
	const KEYS := ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", ":", "DEL", "CLEAR", "OK"]

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_STOP
		var layer_dim := ColorRect.new()
		layer_dim.color = Color(0.02, 0.01, 0.06, 0.6)
		layer_dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(layer_dim)
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(cc)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.97))
		cc.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 10)
		pc.add_child(vb)
		var t := UiTheme.label(26, HORIZONTAL_ALIGNMENT_CENTER, 6)
		t.text = target.title
		t.add_theme_color_override("font_color", UiTheme.YELLOW)
		vb.add_child(t)
		var shown := UiTheme.label(30, HORIZONTAL_ALIGNMENT_CENTER, 6)
		shown.name = "Shown"
		shown.custom_minimum_size = Vector2(380, 44)
		shown.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		vb.add_child(shown)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		vb.add_child(grid)
		var first: Button
		for k in KEYS:
			var col := UiTheme.GREEN if k == "OK" else (UiTheme.PINK if k in ["DEL", "CLEAR"] else UiTheme.LILAC)
			var b := MenuButtons.big_button(k, col, 120, 50, 24)
			var key: String = k
			b.pressed.connect(func() -> void: _press(key))
			grid.add_child(b)
			if first == null:
				first = b
		_refresh()
		first.grab_focus.call_deferred()

	func _press(k: String) -> void:
		match k:
			"OK":
				_close()
				return
			"DEL":
				target.set_text(target.text.substr(0, maxi(target.text.length() - 1, 0)))
			"CLEAR":
				target.set_text("")
			_:
				if target.text.length() < target.max_length:
					target.set_text(target.text + k)
		target.text_changed.emit(target.text)
		_refresh()

	func _refresh() -> void:
		(find_child("Shown", true, false) as Label).text = target.text + "_"

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close()

	func _close() -> void:
		target.submitted.emit(target.text)
		if is_instance_valid(target):
			target.grab_focus()
		queue_free()
