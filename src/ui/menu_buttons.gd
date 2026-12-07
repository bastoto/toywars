class_name MenuButtons
extends RefCounted
## Chunky, toy-like buttons shared by every menu.


static func big_button(text: String, color := Color(1.0, 0.78, 0.2), min_w := 360.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 56)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void: Sfx.play_ui("ui_select", -4.0, false))
	b.focus_entered.connect(func() -> void: Sfx.play_ui("ui_move", -10.0, false))
	var f := UiTheme.font()
	if f:
		b.add_theme_font_override("font", f)
	b.add_theme_font_size_override("font_size", 28)
	b.add_theme_color_override("font_color", Color(0.15, 0.1, 0.2))
	b.add_theme_color_override("font_hover_color", Color(0.1, 0.05, 0.15))
	b.add_theme_color_override("font_focus_color", Color(0.1, 0.05, 0.15))
	b.add_theme_color_override("font_pressed_color", Color(0.1, 0.05, 0.15))
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		var c := color
		if state == "hover" or state == "focus":
			c = color.lightened(0.25)
		elif state == "pressed":
			c = color.darkened(0.15)
		sb.bg_color = c
		sb.set_corner_radius_all(18)
		sb.border_width_bottom = 6
		sb.border_color = c.darkened(0.35)
		if state == "focus":
			sb.set_border_width_all(4)
			sb.border_width_bottom = 6
			sb.border_color = Color(1, 1, 1)
		sb.content_margin_left = 24
		sb.content_margin_right = 24
		b.add_theme_stylebox_override(state, sb)
	return b
