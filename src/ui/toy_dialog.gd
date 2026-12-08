class_name ToyDialog
extends Control
## Modal question box: title, message, buttons, optional countdown that picks a default answer
## ("Keep these display settings? Reverting in 15 s"). Gamepad/keyboard/mouse. Emits chosen(index)
## and frees itself. Back/Esc picks cancel_index. Focus returns to where it was.

signal chosen(index: int)

var title := ""
var message := ""
var buttons: Array = ["OK"]
var colors: Array = []
var cancel_index := -1           ## answer for Back/Esc (-1 = ignore Back)
var countdown := 0.0:            ## > 0: auto-answer timeout_index when it runs out
	set(v):
		countdown = v
		_left = v
var timeout_index := 0
var device_filter: Callable      ## optional: func(event) -> bool, only these events may answer
var _msg_label: Label
var _left := 0.0
var _prev_focus: Control
var _done := false
var _first: Button


static func ask(parent: Node, t: String, msg: String, btns: Array, cols: Array = [], cancel := -1) -> ToyDialog:
	var d := ToyDialog.new()
	d.title = t
	d.message = msg
	d.buttons = btns
	d.colors = cols
	d.cancel_index = cancel
	parent.add_child(d)
	return d


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_prev_focus = get_viewport().gui_get_focus_owner()
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.08, 0.6)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cc)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.97))
	pc.custom_minimum_size.x = 560
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	pc.add_child(vb)
	var tl := UiTheme.label(38, HORIZONTAL_ALIGNMENT_CENTER, 8)
	tl.text = title
	tl.add_theme_color_override("font_color", UiTheme.YELLOW)
	vb.add_child(tl)
	_msg_label = UiTheme.para(21, UiTheme.CREAM)
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_label.custom_minimum_size.x = 500
	_msg_label.text = message
	vb.add_child(_msg_label)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 16)
	vb.add_child(hb)
	for i in buttons.size():
		var col: Color = colors[i] if i < colors.size() else (UiTheme.GREEN if i == 0 else UiTheme.LILAC)
		var b := MenuButtons.big_button(str(buttons[i]), col, 200 if buttons.size() > 2 else 230, 52, 24)
		var idx := i
		b.pressed.connect(func() -> void: _answer(idx))
		hb.add_child(b)
		if i == 0:
			_first = b
	_update_message()
	# pop in
	pc.pivot_offset = pc.size * 0.5
	pc.scale = Vector2(0.85, 0.85)
	modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, 0.15)
	tw.tween_property(pc, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pc.resized.connect(func() -> void: pc.pivot_offset = pc.size * 0.5)
	if _first:
		_first.grab_focus.call_deferred()


func _update_message() -> void:
	if countdown > 0.0:
		_msg_label.text = "%s\n%s" % [tr(message), tr("Reverting in %d s...") % ceili(maxf(_left, 0.0))]
	else:
		_msg_label.text = message


func _process(delta: float) -> void:
	if countdown <= 0.0 or _done:
		return
	_left -= delta
	_update_message()
	if _left <= 0.0:
		_answer(timeout_index)


func _input(event: InputEvent) -> void:
	if _done:
		return
	if device_filter.is_valid() and not device_filter.call(event):
		get_viewport().set_input_as_handled()
		return
	if cancel_index >= 0 and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_answer(cancel_index)


func _answer(i: int) -> void:
	if _done:
		return
	_done = true
	UiTheme.sound("ui_back" if i == cancel_index else "ui_select", -6.0)
	chosen.emit(i)
	if is_instance_valid(_prev_focus) and _prev_focus.is_inside_tree() and _prev_focus.is_visible_in_tree():
		_prev_focus.grab_focus()
	queue_free()
