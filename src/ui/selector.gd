class_name Selector
extends HBoxContainer
## Gamepad-friendly option row:  Label   [<]  value  [>]
## Focus it and press left/right (stick, d-pad, arrows) to change; click the arrows with a mouse.

signal changed(index: int)

var options: Array = []      ## display strings
var values: Array = []       ## matching values (defaults to options)
var index := 0
var _value_label: Label
var _focus_box: StyleBoxFlat
var _bg: Panel


static func make(title: String, opts: Array, vals: Array = [], start := 0) -> Selector:
	var s := Selector.new()
	s.options = opts
	s.values = vals if not vals.is_empty() else opts
	s.index = clampi(start, 0, opts.size() - 1)
	s.name = title
	s.set_meta("title", title)
	return s


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(620, 44)
	add_theme_constant_override("separation", 10)
	var title := Hud.make_label(23, HORIZONTAL_ALIGNMENT_LEFT, 6)
	title.text = str(get_meta("title", name))
	title.custom_minimum_size.x = 260
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(title)
	var left := _arrow("<")
	left.pressed.connect(func() -> void: step(-1))
	add_child(left)
	_value_label = Hud.make_label(23, HORIZONTAL_ALIGNMENT_CENTER, 6)
	_value_label.custom_minimum_size.x = 250
	_value_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	_value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_value_label)
	var right := _arrow(">")
	right.pressed.connect(func() -> void: step(1))
	add_child(right)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_refresh()


func _draw() -> void:
	if has_focus():
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.14)
		sb.set_corner_radius_all(14)
		sb.set_border_width_all(3)
		sb.border_color = Color(1.0, 0.85, 0.3)
		draw_style_box(sb, Rect2(Vector2(-12, -2), size + Vector2(24, 4)))


func _arrow(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 38)
	b.add_theme_font_size_override("font_size", 26)
	var f := UiTheme.font()
	if f:
		b.add_theme_font_override("font", f)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.18 if st == "normal" else 0.35)
		sb.set_corner_radius_all(12)
		b.add_theme_stylebox_override(st, sb)
	return b


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_accept"):
		step(1)
		accept_event()


func step(d: int) -> void:
	index = posmod(index + d, options.size())
	_refresh()
	Sfx.play_ui("ui_move")
	changed.emit(index)


func set_index(i: int) -> void:
	index = clampi(i, 0, options.size() - 1)
	_refresh()


func value() -> Variant:
	return values[index]


func _refresh() -> void:
	if _value_label:
		_value_label.text = str(options[index])
