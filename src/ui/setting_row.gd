class_name SettingRow
extends HBoxContainer
## Base of every gamepad-friendly option row: title on the left, a control on the right, optional badge
## ("RESTART" / "NEXT MATCH"), a description for the help panel, a disabled state with a reason, and a
## rounded highlight when focused. Left/right (d-pad, stick, arrows) repeat while held.

signal row_focused(row: SettingRow)

var title := ""
var desc := ""
var badge := ""                 ## "" | "restart" | "next" | custom text
var disabled := false:
	set(v):
		disabled = v
		if is_inside_tree():
			_update_disabled()
var disabled_reason := ""
var title_width := 300.0
var row_height := 46.0
var title_label: Label
var _hover := false
var _hold_dir := 0
var _hold_t := 0.0
var _badge_node: Control


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP


func _build_title() -> void:
	custom_minimum_size.y = row_height
	add_theme_constant_override("separation", 10)
	title_label = UiTheme.label(22, HORIZONTAL_ALIGNMENT_LEFT, 5)
	title_label.text = title
	title_label.custom_minimum_size.x = title_width
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.clip_text = true
	add_child(title_label)
	if badge != "":
		var txt := "RESTART" if badge == "restart" else ("NEXT MATCH" if badge == "next" else badge)
		var col := UiTheme.ORANGE if badge == "restart" else (UiTheme.TEAL if badge == "next" else UiTheme.LILAC)
		_badge_node = UiTheme.badge(txt, col, 12)
		add_child(_badge_node)
	focus_entered.connect(_on_focus)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(func() -> void:
		_hover = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hover = false
		queue_redraw())


func _on_focus() -> void:
	queue_redraw()
	UiTheme.sound("ui_move", -12.0)
	row_focused.emit(self)


func _ready() -> void:
	_update_disabled()


func _update_disabled() -> void:
	modulate = Color(1, 1, 1, 0.45) if disabled else Color.WHITE


func is_row_focused() -> bool:
	return has_focus()


func _draw() -> void:
	var r := Rect2(Vector2(-12, -3), size + Vector2(24, 6))
	if is_row_focused():
		var sb := UiTheme.box(Color(1, 1, 1, 0.13), 14, 3, UiTheme.YELLOW, Vector2.ZERO)
		draw_style_box(sb, r)
	elif _hover:
		draw_style_box(UiTheme.box(Color(1, 1, 1, 0.06), 14, 0, Color.WHITE, Vector2.ZERO), r)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
	if event.is_action_pressed("ui_left"):
		_hold_dir = -1
		_hold_t = 0.0
		if not disabled:
			nudge(-1)
		accept_event()
	elif event.is_action_pressed("ui_right"):
		_hold_dir = 1
		_hold_t = 0.0
		if not disabled:
			nudge(1)
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		if not disabled:
			activate()
		accept_event()
	elif event.is_action_released("ui_left") or event.is_action_released("ui_right"):
		_hold_dir = 0


func _process(delta: float) -> void:
	if _hold_dir == 0:
		return
	if not has_focus() or not (Input.is_action_pressed("ui_left") or Input.is_action_pressed("ui_right")):
		_hold_dir = 0
		return
	_hold_t += delta
	if _hold_t > 0.42 and repeats():
		_hold_t -= 0.07
		if not disabled:
			nudge(_hold_dir)


## Left/right. Override.
func nudge(_d: int) -> void:
	pass


## Accept / click. Default: same as right.
func activate() -> void:
	nudge(1)


## Whether holding left/right keeps changing the value.
func repeats() -> bool:
	return false
