class_name HintBar
extends HBoxContainer
## Bottom-of-screen button hints ("[A] Select  [B] Back  [LB][RB] Tabs") that follow the last used
## device: keyboard keycaps or gamepad buttons (Xbox / PlayStation / Nintendo style).

## Common UI hints: [keyboard codes, gamepad codes, text]
static func accept(text := "Select") -> Array:
	return [["k:%d" % KEY_ENTER], ["b:%d" % JOY_BUTTON_A], text]


static func back(text := "Back") -> Array:
	return [["k:%d" % KEY_ESCAPE], ["b:%d" % JOY_BUTTON_B], text]


static func tabs(text := "Tabs") -> Array:
	return [["k:%d" % KEY_Q, "k:%d" % KEY_E], ["b:%d" % JOY_BUTTON_LEFT_SHOULDER, "b:%d" % JOY_BUTTON_RIGHT_SHOULDER], text]


static func change(text := "Change") -> Array:
	return [["k:%d" % KEY_LEFT, "k:%d" % KEY_RIGHT], ["dpad:lr"], text]


static func extra(kb_key: int, pad_button: int, text: String) -> Array:
	return [["k:%d" % kb_key], ["b:%d" % pad_button], text]


var hints: Array = []
var glyph_h := 28.0
var text_size := 19
var force_pad := -1        ## -1 follow the last device, 0 keyboard, 1 gamepad
var pad_device := -1


static func make(list: Array, height := 28.0) -> HintBar:
	var hb := HintBar.new()
	hb.hints = list
	hb.glyph_h = height
	hb.text_size = int(height * 0.68)
	return hb


func _ready() -> void:
	add_theme_constant_override("separation", 22)
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Settings.input_device_changed.connect(func(_p: bool) -> void: _rebuild())
	_rebuild()


func set_hints(list: Array) -> void:
	hints = list
	if is_inside_tree():
		_rebuild()


func _rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var pad := Settings.last_input_pad if force_pad < 0 else force_pad == 1
	var st := Settings.pad_style(pad_device)
	for h in hints:
		var codes: Array = h[1] if pad else h[0]
		if codes.is_empty():
			continue
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 5)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for c in codes:
			item.add_child(InputGlyph.make(c, st, glyph_h))
		var l := UiTheme.label(text_size, HORIZONTAL_ALIGNMENT_LEFT, 4)
		l.text = h[2]
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(l)
		add_child(item)
