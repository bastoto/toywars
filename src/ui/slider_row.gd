class_name SliderRow
extends SettingRow
## Option row with a slider:  Label   [=====o----]  75%
## Left/right steps (hold to repeat); the mouse can drag the slider.

signal changed(value: float)

var min_value := 0.0
var max_value := 1.0
var step := 0.05
var value := 0.5
var fmt: Callable = func(v: float) -> String: return "%d%%" % roundi(v * 100.0)
var slider: HSlider
var _value_label: Label
var _setting := false


static func make(t: String, lo: float, hi: float, st: float, v: float, f: Callable = Callable()) -> SliderRow:
	var s := SliderRow.new()
	s.title = t
	s.name = t.validate_node_name()
	s.min_value = lo
	s.max_value = hi
	s.step = st
	s.value = clampf(v, lo, hi)
	if f.is_valid():
		s.fmt = f
	return s


func _ready() -> void:
	_build_title()
	slider = HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(230, 30)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v: float) -> void:
		if _setting:
			return
		value = v
		_refresh()
		changed.emit(value))
	add_child(slider)
	_value_label = UiTheme.label(21, HORIZONTAL_ALIGNMENT_RIGHT, 5)
	_value_label.add_theme_color_override("font_color", UiTheme.YELLOW)
	_value_label.custom_minimum_size.x = 74
	_value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(_value_label)
	super._ready()
	_refresh()


func nudge(d: int) -> void:
	var nv := clampf(snappedf(value + step * d, step), min_value, max_value)
	if is_equal_approx(nv, value):
		return
	set_value(nv)
	UiTheme.sound("ui_move", -14.0)
	changed.emit(value)


func activate() -> void:
	pass


func repeats() -> bool:
	return true


func set_value(v: float) -> void:
	value = clampf(v, min_value, max_value)
	_setting = true
	if slider:
		slider.value = value
	_setting = false
	_refresh()


func _refresh() -> void:
	if _value_label:
		_value_label.text = fmt.call(value)
