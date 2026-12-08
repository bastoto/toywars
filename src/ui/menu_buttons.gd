class_name MenuButtons
extends RefCounted
## Chunky, toy-like buttons shared by every menu: glossy plastic colour, white rim + little "pop" when
## focused (gamepad / keyboard), click sound.


static func big_button(text: String, color := Color(1.0, 0.8, 0.22), min_w := 360.0, height := 56.0, font_size := 27) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, height)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiTheme.style_button(b, color, font_size)
	b.pressed.connect(func() -> void: UiTheme.sound("ui_select", -4.0))
	b.focus_entered.connect(func() -> void:
		UiTheme.sound("ui_move", -12.0)
		pop(b))
	# hover focuses only when the mouse really moves (a cursor parked over a button must not steal
	# the gamepad's focus when a menu opens under it)
	b.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseMotion and (e as InputEventMouseMotion).relative.length() > 0.5 \
				and b.focus_mode != Control.FOCUS_NONE and not b.disabled and not b.has_focus():
			b.grab_focus())
	return b


## Smaller pill button (footer actions, list entries).
static func small_button(text: String, color := UiTheme.LILAC, min_w := 150.0) -> Button:
	return big_button(text, color, min_w, 44.0, 21)


## Quick squash-and-stretch so focus feels springy.
static func pop(c: Control, amount := 0.06) -> void:
	if not c.is_inside_tree():
		return
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * (1.0 + amount), 0.07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(c, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
