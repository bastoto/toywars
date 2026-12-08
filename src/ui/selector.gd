class_name Selector
extends SettingRow
## Gamepad-friendly option row:  Label   [<]  value  [>]
## Focus it and press left/right (stick, d-pad, arrows) to change; click the arrows with a mouse.
## Two-option Off/On rows draw a toggle switch instead. Optional colour swatches next to the value.

signal changed(index: int)

var options: Array = []      ## display strings
var values: Array = []       ## matching values (defaults to options)
var index := 0
var wrap_around := true
var swatches: Array = []     ## optional Color per option
var value_width := 250.0
var _value_label: Label
var _swatch: ColorRect
var _switch: Control
var _left: Button
var _right: Button


static func make(t: String, opts: Array, vals: Array = [], start := 0) -> Selector:
	var s := Selector.new()
	s.options = opts
	s.values = vals if not vals.is_empty() else opts
	s.index = clampi(start, 0, maxi(opts.size() - 1, 0))
	s.title = t
	s.name = t.validate_node_name()
	s.set_meta("title", t)
	return s


## Off/On row bound to a bool.
static func toggle(t: String, on: bool) -> Selector:
	return make(t, ["Off", "On"], [false, true], 1 if on else 0)


## Index of the value equal or closest to v (for numeric option lists).
static func closest(vals: Array, v: Variant) -> int:
	var best := 0
	var best_d := INF
	for i in vals.size():
		if typeof(vals[i]) == typeof(v) and vals[i] == v:
			return i
		if (vals[i] is float or vals[i] is int) and (v is float or v is int):
			var d := absf(float(vals[i]) - float(v))
			if d < best_d:
				best_d = d
				best = i
	return best


func is_toggle() -> bool:
	return options == ["Off", "On"] and values.size() == 2 and values[0] is bool


func _ready() -> void:
	if title == "":
		title = str(get_meta("title", name))
	_build_title()
	if is_toggle():
		var lpad := Control.new()
		lpad.custom_minimum_size.x = 40
		lpad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lpad)
		var mid0 := HBoxContainer.new()
		mid0.custom_minimum_size.x = value_width
		mid0.alignment = BoxContainer.ALIGNMENT_CENTER
		mid0.add_theme_constant_override("separation", 10)
		mid0.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mid0)
		_switch = Control.new()
		_switch.custom_minimum_size = Vector2(62, 34)
		_switch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_switch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_switch.draw.connect(_draw_switch)
		mid0.add_child(_switch)
		_value_label = UiTheme.label(21, HORIZONTAL_ALIGNMENT_LEFT, 5)
		_value_label.custom_minimum_size.x = 48
		_value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mid0.add_child(_value_label)
		var rpad := Control.new()
		rpad.custom_minimum_size.x = 40
		rpad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rpad)
	else:
		_left = _arrow("<")
		_left.pressed.connect(func() -> void:
			grab_focus()
			nudge(-1))
		add_child(_left)
		var mid := HBoxContainer.new()
		mid.custom_minimum_size.x = value_width
		mid.alignment = BoxContainer.ALIGNMENT_CENTER
		mid.add_theme_constant_override("separation", 8)
		mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mid)
		if not swatches.is_empty():
			_swatch = ColorRect.new()
			_swatch.custom_minimum_size = Vector2(22, 22)
			_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mid.add_child(_swatch)
		_value_label = UiTheme.label(21, HORIZONTAL_ALIGNMENT_CENTER, 5)
		_value_label.add_theme_color_override("font_color", UiTheme.YELLOW)
		_value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_value_label.custom_minimum_size.x = value_width - (34 if _swatch else 0)
		_value_label.clip_text = true
		mid.add_child(_value_label)
		_right = _arrow(">")
		_right.pressed.connect(func() -> void:
			grab_focus()
			nudge(1))
		add_child(_right)
	super._ready()
	_refresh()


func _arrow(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(40, 36)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiTheme.style_button(b, Color(1, 1, 1, 0.9), 22)
	for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(st, UiTheme.box(Color(1, 1, 1, 0.16 if st == "normal" else 0.32), 12, 0, Color.WHITE, Vector2(4, 0)))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, UiTheme.CREAM)
	return b


func _draw_switch() -> void:
	var on := index == 1
	var r := Rect2(Vector2(0, 3), Vector2(60, 28))
	var sb := UiTheme.box(UiTheme.GREEN if on else Color(0.05, 0.03, 0.12, 0.7), 14, 2, Color(1, 1, 1, 0.5 if on else 0.25), Vector2.ZERO)
	_switch.draw_style_box(sb, r)
	var kx := r.position.x + (r.size.x - 15.0 if on else 15.0)
	_switch.draw_circle(Vector2(kx, r.get_center().y + 1.5), 11.0, Color(0, 0, 0, 0.25))
	_switch.draw_circle(Vector2(kx, r.get_center().y), 11.0, Color.WHITE)


func nudge(d: int) -> void:
	if options.is_empty():
		return
	var ni := index + d
	if wrap_around:
		ni = posmod(ni, options.size())
	else:
		ni = clampi(ni, 0, options.size() - 1)
	if ni == index:
		return
	index = ni
	_refresh()
	if _value_label and not is_toggle():
		MenuButtons.pop(_value_label, 0.12)
	UiTheme.sound("ui_move", -8.0)
	changed.emit(index)


func repeats() -> bool:
	return options.size() > 6


## Kept for older callers.
func step(d: int) -> void:
	nudge(d)


func set_index(i: int) -> void:
	index = clampi(i, 0, maxi(options.size() - 1, 0))
	_refresh()


func set_options(opts: Array, vals: Array = [], keep_value := true) -> void:
	var cur: Variant = value() if keep_value and not values.is_empty() else null
	options = opts
	values = vals if not vals.is_empty() else opts
	index = 0
	if cur != null:
		var i := values.find(cur)
		index = i if i >= 0 else 0
	_refresh()


func value() -> Variant:
	return values[index] if index < values.size() else null


func _refresh() -> void:
	if _value_label and index < options.size():
		_value_label.text = str(options[index])
	if _swatch and index < swatches.size():
		_swatch.color = swatches[index]
	if _switch:
		_switch.queue_redraw()
