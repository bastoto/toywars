class_name UiTheme
extends RefCounted
## Shared "toy box" UI look: chunky Lilita One for titles and buttons, rounded Fredoka for body text,
## bright plastic colours on deep plum panels. theme() builds one Theme resource that styles every
## standard control (assigned to the root window), the helpers below build the special pieces.

static var _font: Font = null
static var _tried := false
static var _body: Font = null
static var _theme: Theme = null
static var text_scale := 1.0

const ACCENT := Color(1.0, 0.8, 0.22)
const PANEL := Color(0.12, 0.1, 0.2, 0.85)

# toy palette
const YELLOW := Color(1.0, 0.8, 0.22)
const GREEN := Color(0.45, 0.85, 0.4)
const BLUE := Color(0.4, 0.74, 1.0)
const PINK := Color(0.97, 0.6, 0.86)
const RED := Color(0.96, 0.44, 0.44)
const ORANGE := Color(1.0, 0.62, 0.25)
const TEAL := Color(0.32, 0.86, 0.78)
const LILAC := Color(0.83, 0.81, 0.92)
const INK := Color(0.15, 0.1, 0.22)            ## dark text on bright plastic
const CREAM := Color(1.0, 0.97, 0.91)          ## light text on dark panels
const DIM := Color(0.78, 0.75, 0.9)            ## secondary text
const PLUM := Color(0.14, 0.11, 0.27)          ## panel body
const PLUM_DEEP := Color(0.08, 0.06, 0.16)


## Display font (Lilita One).
static func font() -> Font:
	if not _tried:
		_tried = true
		for path in ["res://assets/fonts/LilitaOne-Regular.ttf", "res://assets/fonts/display.ttf"]:
			if ResourceLoader.exists(path):
				_font = load(path)
				break
	return _font


## Body font (Fredoka, semi-bold): descriptions, help text, fields.
static func body_font() -> Font:
	if _body == null:
		var base: Font = load("res://assets/fonts/Fredoka.ttf") if ResourceLoader.exists("res://assets/fonts/Fredoka.ttf") else font()
		var fv := FontVariation.new()
		fv.base_font = base
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
		_body = fv
	return _body


## Font size with the "larger text" accessibility option applied.
static func fs(size: float) -> int:
	return int(round(size * text_scale))


static func set_text_scale(s: float) -> void:
	if is_equal_approx(s, text_scale):
		return
	text_scale = s
	if _theme:
		_theme.default_font_size = fs(22)
		_theme.set_font_size("font_size", "Button", fs(24))
		_theme.set_font_size("font_size", "LineEdit", fs(22))


static func release() -> void:
	_font = null
	_tried = false
	_body = null
	_theme = null


# --- style boxes ---------------------------------------------------------------------------------------

static func box(bg: Color, radius := 18, border := 0, border_color := Color(1, 1, 1, 0.25), pad := Vector2(16, 10)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 8
	sb.set_border_width_all(border)
	sb.border_color = border_color
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	sb.anti_aliasing = true
	return sb


## Big rounded panel (menus, dialogs).
static func panel_box(alpha := 0.93) -> StyleBoxFlat:
	var sb := box(Color(PLUM, alpha), 30, 4, Color(1, 1, 1, 0.2), Vector2(36, 24))
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 22
	sb.shadow_offset = Vector2(0, 8)
	return sb


## Glossy plastic button face: bright colour, darker "thickness" at the bottom, white rim when focused.
static func button_box(c: Color, state: String) -> StyleBoxFlat:
	var col := c
	match state:
		"hover":
			col = c.lightened(0.18)
		"focus":
			col = c.lightened(0.22)
		"pressed":
			col = c.darkened(0.12)
		"disabled":
			col = Color(c.lerp(Color(0.5, 0.5, 0.55), 0.65), 0.55)
	var sb := box(col, 18, 0, Color.WHITE, Vector2(22, 6))
	sb.border_width_bottom = 6 if state != "pressed" else 3
	sb.border_color = col.darkened(0.32)
	if state == "pressed":
		sb.content_margin_top = 9
	if state == "focus":
		sb.set_border_width_all(4)
		sb.border_width_bottom = 7
		sb.border_color = Color.WHITE
		sb.shadow_color = Color(c, 0.55)
		sb.shadow_size = 10
	return sb


static func style_button(b: Button, c: Color, size := 26, text_color := INK) -> void:
	var f := font()
	if f:
		b.add_theme_font_override("font", f)
	b.add_theme_font_size_override("font_size", fs(size))
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, text_color)
	b.add_theme_color_override("font_disabled_color", Color(text_color, 0.55))
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(state, button_box(c, "hover" if state == "hover_pressed" else state))


## Plain label with the toy outline look.
static func label(size: float, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 6, body := false) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", fs(size))
	l.add_theme_color_override("font_color", CREAM)
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.1, 0.9))
	l.add_theme_constant_override("outline_size", outline)
	if outline > 0:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.3))
		l.add_theme_constant_override("shadow_offset_y", 2)
	var f := body_font() if body else font()
	if f:
		l.add_theme_font_override("font", f)
	return l


## Wrapped paragraph text.
static func para(size: float, color := DIM) -> Label:
	var l := label(size, HORIZONTAL_ALIGNMENT_LEFT, 0, true)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Small rounded tag ("RESTART", "NEXT MATCH", "BOT"...).
static func badge(text: String, c: Color, size := 13) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", box(c, 9, 0, Color.WHITE, Vector2(7, 1)))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := label(size, HORIZONTAL_ALIGNMENT_CENTER, 0)
	l.text = text
	l.add_theme_color_override("font_color", INK)
	pc.add_child(l)
	return pc


## Menu click/move sounds (never replicated online, they play while paused).
static func sound(name: String, vol := -8.0) -> void:
	Sfx.play_ui(name, vol, false)


# --- whole-UI theme ---------------------------------------------------------------------------------------

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	_theme = t
	t.default_font = body_font()
	t.default_font_size = fs(22)
	# labels
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_outline_color", "Label", Color(0.06, 0.04, 0.1, 0.85))
	t.set_constant("outline_size", "Label", 0)
	# buttons: lilac plastic by default (menus colour their own)
	t.set_font("font", "Button", font())
	t.set_font_size("font_size", "Button", fs(24))
	for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(k, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(INK, 0.5))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		t.set_stylebox(state, "Button", button_box(LILAC, state))
	t.set_stylebox("hover_pressed", "Button", button_box(YELLOW, "hover"))
	t.set_stylebox("pressed", "Button", button_box(YELLOW, "normal"))
	# line edits
	var le := box(Color(0.05, 0.03, 0.12, 0.65), 14, 3, Color(1, 1, 1, 0.18), Vector2(14, 6))
	var lef := box(Color(0.05, 0.03, 0.12, 0.8), 14, 3, YELLOW, Vector2(14, 6))
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", lef)
	t.set_stylebox("read_only", "LineEdit", le)
	t.set_font_size("font_size", "LineEdit", fs(22))
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(DIM, 0.6))
	t.set_color("caret_color", "LineEdit", YELLOW)
	t.set_color("selection_color", "LineEdit", Color(YELLOW, 0.35))
	t.set_constant("caret_width", "LineEdit", 3)
	# sliders
	var track := box(Color(0.03, 0.02, 0.08, 0.7), 8, 2, Color(1, 1, 1, 0.2), Vector2(0, 5))
	var fill := box(YELLOW, 8, 0, Color.WHITE, Vector2(0, 5))
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", box(YELLOW.lightened(0.2), 8, 0, Color.WHITE, Vector2(0, 5)))
	t.set_icon("grabber", "HSlider", _knob(26, Color.WHITE, YELLOW.darkened(0.25)))
	t.set_icon("grabber_highlight", "HSlider", _knob(30, Color.WHITE, YELLOW))
	t.set_icon("grabber_disabled", "HSlider", _knob(26, Color(0.6, 0.6, 0.65), Color(0.4, 0.4, 0.45)))
	t.set_icon("tick", "HSlider", ImageTexture.new())
	# scrollbars
	var sbar := box(Color(1, 1, 1, 0.06), 6, 0, Color.WHITE, Vector2(5, 5))
	var sgrab := box(Color(1, 1, 1, 0.35), 6, 0, Color.WHITE, Vector2(5, 5))
	t.set_stylebox("scroll", "VScrollBar", sbar)
	t.set_stylebox("grabber", "VScrollBar", sgrab)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(YELLOW, 0.7), 6, 0, Color.WHITE, Vector2(5, 5)))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(YELLOW, 6, 0, Color.WHITE, Vector2(5, 5)))
	t.set_stylebox("scroll", "HScrollBar", sbar)
	t.set_stylebox("grabber", "HScrollBar", sgrab)
	t.set_stylebox("grabber_highlight", "HScrollBar", box(Color(YELLOW, 0.7), 6, 0, Color.WHITE, Vector2(5, 5)))
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "TooltipPanel", box(PLUM_DEEP, 10, 2, Color(1, 1, 1, 0.3), Vector2(10, 6)))
	t.set_color("font_color", "TooltipLabel", CREAM)
	# focus rings off for containers (rows draw their own highlight)
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	# progress bars
	t.set_stylebox("background", "ProgressBar", box(Color(0.03, 0.02, 0.08, 0.6), 8, 2, Color(1, 1, 1, 0.7), Vector2(0, 0)))
	t.set_stylebox("fill", "ProgressBar", box(GREEN, 8, 0, Color.WHITE, Vector2(0, 0)))
	# popups (rarely used: gamepad menus use selectors)
	t.set_stylebox("panel", "PopupMenu", box(PLUM, 14, 3, Color(1, 1, 1, 0.25), Vector2(8, 8)))
	t.set_stylebox("hover", "PopupMenu", box(Color(YELLOW, 0.85), 10, 0, Color.WHITE, Vector2(8, 2)))
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", INK)
	return t


## Round slider knob texture.
static func _knob(d: int, inner: Color, ring: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d * 0.5
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - dist, 0.0, 1.0)
			var c := inner if dist < r - 4.0 else ring
			if dist >= r - 4.0 and dist < r - 3.0:
				c = inner.lerp(ring, dist - (r - 4.0))
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)
