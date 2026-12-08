class_name InputGlyph
extends Control
## A button prompt drawn in code (no image assets, no trademarks): keyboard keycaps, mouse buttons and
## gamepad buttons in Xbox-like, PlayStation-like or Nintendo-like layouts.
## code: a Bindings code ("k:69", "m:1", "b:0", "a:5+") or a special one:
##   "stick:l" / "stick:r" (move / look), "mouse:move", "dpad" (all directions).

var code := ""
var style := "xbox"
var h := 30.0

const FACE_XBOX := {0: ["A", Color(0.36, 0.74, 0.28)], 1: ["B", Color(0.86, 0.29, 0.27)], 2: ["X", Color(0.24, 0.5, 0.95)], 3: ["Y", Color(0.96, 0.74, 0.12)]}
const FACE_NIN := {0: "B", 1: "A", 2: "Y", 3: "X"}
const PS_COLORS := {0: Color(0.5, 0.66, 1.0), 1: Color(1.0, 0.4, 0.45), 2: Color(0.95, 0.55, 0.9), 3: Color(0.35, 0.9, 0.7)}


static func make(c: String, st := "", height := 30.0) -> InputGlyph:
	var g := InputGlyph.new()
	g.code = c
	g.style = st if st != "" else Settings.pad_style()
	g.h = height
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return g


func set_code(c: String, st := "") -> void:
	code = c
	if st != "":
		style = st
	update_minimum_size()
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(_width(), h)


func _width() -> float:
	if code.begins_with("k:"):
		if Bindings.num(code) in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			return h
		var t := _key_text()
		var f := UiTheme.font()
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, _key_font_size(t)).x if f else t.length() * h * 0.4
		return maxf(h, tw + h * 0.55)
	if code.begins_with("m:"):
		return h * 0.74
	if code == "mouse:move":
		return h * 1.25
	if code == "dpad:lr":
		return h * 1.5
	if code.begins_with("b:"):
		var b := Bindings.num(code)
		if b in [4, 6]:
			return h * (1.6 if style == "ps" else 1.15)
		if b in [9, 10]:
			return h * 1.45
		if b in [7, 8]:
			return h * 1.05
	if code.begins_with("a:"):
		var ax := Bindings.num(code)
		if ax in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			return h * 1.35
	return h


func _key_text() -> String:
	return Bindings.label(code, style)


func _key_font_size(t: String) -> int:
	return int(h * (0.52 if t.length() <= 2 else 0.42))


func _draw() -> void:
	if code == "":
		return
	var f := UiTheme.font()
	var w := _width()
	var r := Rect2(Vector2.ZERO, Vector2(w, h))
	if code.begins_with("k:"):
		_draw_key(r, _key_text(), f)
	elif code.begins_with("m:"):
		_draw_mouse(r, Bindings.num(code))
	elif code == "mouse:move":
		_draw_mouse(Rect2(Vector2(h * 0.25, 0), Vector2(h * 0.74, h)), 0)
		_arrow(Vector2(h * 0.12, h * 0.5), Vector2.LEFT, h * 0.16, UiTheme.CREAM)
		_arrow(Vector2(w - h * 0.08, h * 0.5), Vector2.RIGHT, h * 0.16, UiTheme.CREAM)
	elif code.begins_with("stick:"):
		_draw_stick(r, "L" if code.ends_with("l") else "R", Vector2.ZERO)
	elif code == "dpad":
		_draw_dpad(r, -1)
	elif code == "dpad:lr":
		var pill := StyleBoxFlat.new()
		pill.bg_color = Color(0.22, 0.22, 0.27)
		pill.set_corner_radius_all(int(h * 0.3))
		pill.anti_aliasing = true
		draw_style_box(pill, Rect2(Vector2(0, h * 0.2), Vector2(w, h * 0.6)))
		_arrow(Vector2(h * 0.12, h * 0.5), Vector2.LEFT, h * 0.28, UiTheme.YELLOW)
		_arrow(Vector2(w - h * 0.12, h * 0.5), Vector2.RIGHT, h * 0.28, UiTheme.YELLOW)
		draw_circle(Vector2(w * 0.5, h * 0.5), h * 0.08, Color(1, 1, 1, 0.5))
	elif code == "dpad:ud":
		_draw_dpad(r, 11, 12)
	elif code.begins_with("b:"):
		_draw_pad_button(r, Bindings.num(code), f)
	elif code.begins_with("a:"):
		var ax := Bindings.num(code)
		var sg := Bindings.axis_sign(code)
		if ax == JOY_AXIS_TRIGGER_LEFT or ax == JOY_AXIS_TRIGGER_RIGHT:
			_draw_trigger(r, ax == JOY_AXIS_TRIGGER_LEFT, f)
		else:
			var dir := Vector2(sg, 0) if ax in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X] else Vector2(0, sg)
			_draw_stick(r, "L" if ax in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] else "R", dir)


func _text(f: Font, t: String, center: Vector2, size: int, c: Color) -> void:
	if f == null:
		return
	var ts := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var asc := f.get_ascent(size)
	var desc := f.get_descent(size)
	draw_string(f, Vector2(center.x - ts.x * 0.5, center.y + (asc - desc) * 0.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


func _rbox(r: Rect2, fill: Color, radius: float, border := 0.0, border_c := Color.BLACK, bottom := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(int(border))
	sb.border_width_bottom = int(border + bottom)
	sb.border_color = border_c
	sb.anti_aliasing = true
	draw_style_box(sb, r)


func _draw_key(r: Rect2, t: String, f: Font) -> void:
	_rbox(r, Color(0.98, 0.95, 0.88), h * 0.22, maxf(1.5, h * 0.06), Color(0.2, 0.15, 0.28), h * 0.1)
	var n := Bindings.num(code)
	var dirs := {KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN}
	if dirs.has(n):
		var d: Vector2 = dirs[n]
		_arrow(Vector2(r.size.x * 0.5, r.size.y * 0.45) + d * h * 0.16, d, h * 0.3, UiTheme.INK)
		return
	_text(f, t, Vector2(r.size.x * 0.5, r.size.y * 0.45), _key_font_size(t), UiTheme.INK)


func _draw_mouse(r: Rect2, btn: int) -> void:
	var body := Rect2(r.position + Vector2(0, h * 0.02), Vector2(r.size.x, h * 0.96))
	_rbox(body, Color(0.98, 0.95, 0.88), r.size.x * 0.48, maxf(1.5, h * 0.06), Color(0.2, 0.15, 0.28))
	var mid := body.position.x + body.size.x * 0.5
	var split_y := body.position.y + body.size.y * 0.45
	var ink := Color(0.2, 0.15, 0.28)
	if btn == MOUSE_BUTTON_LEFT or btn == MOUSE_BUTTON_RIGHT:
		var left := btn == MOUSE_BUTTON_LEFT
		var pts := PackedVector2Array()
		var x0 := body.position.x + h * 0.06 if left else mid
		var x1 := mid if left else body.end.x - h * 0.06
		pts.append(Vector2(x0, split_y))
		pts.append(Vector2(x1, split_y))
		var top := body.position.y + h * 0.06
		pts.append(Vector2(x1, top + h * (0.0 if left else 0.12)))
		pts.append(Vector2(x0, top + h * (0.12 if left else 0.0)))
		draw_colored_polygon(pts, UiTheme.YELLOW)
	draw_line(Vector2(body.position.x + 2, split_y), Vector2(body.end.x - 2, split_y), ink, maxf(1.5, h * 0.05))
	draw_line(Vector2(mid, body.position.y + 2), Vector2(mid, split_y), ink, maxf(1.5, h * 0.05))
	if btn == MOUSE_BUTTON_MIDDLE:
		_rbox(Rect2(Vector2(mid - h * 0.07, body.position.y + h * 0.12), Vector2(h * 0.14, h * 0.24)), UiTheme.YELLOW, h * 0.07, 1.5, ink)
	elif btn >= 8:
		_text(UiTheme.font(), "%d" % (btn - 4), Vector2(mid, body.position.y + body.size.y * 0.72), int(h * 0.34), ink)


func _draw_pad_button(r: Rect2, b: int, f: Font) -> void:
	var c := r.get_center()
	var rad := h * 0.48
	if b <= 3:
		if style == "ps":
			draw_circle(c, rad, Color(0.13, 0.12, 0.17))
			draw_arc(c, rad - 1, 0, TAU, 32, Color(1, 1, 1, 0.25), 1.5, true)
			_ps_shape(c, b, h * 0.2, PS_COLORS[b])
		elif style == "nintendo":
			draw_circle(c, rad, Color(0.2, 0.2, 0.24))
			draw_arc(c, rad - 1, 0, TAU, 32, Color(1, 1, 1, 0.3), 1.5, true)
			_text(f, FACE_NIN[b], c, int(h * 0.56), Color.WHITE)
		else:
			var e: Array = FACE_XBOX[b]
			draw_circle(c, rad, (e[1] as Color).darkened(0.25))
			draw_circle(c + Vector2(0, -h * 0.03), rad * 0.9, e[1])
			_text(f, e[0], c + Vector2(0, -h * 0.02), int(h * 0.56), Color.WHITE)
		return
	if b in [9, 10]:
		var t := Bindings.pad_button_label(b, style)
		var rr := Rect2(r.position + Vector2(0, h * 0.12), Vector2(r.size.x, h * 0.76))
		_rbox(rr, Color(0.2, 0.2, 0.25), h * 0.26, 1.5, Color(1, 1, 1, 0.3))
		_text(f, t, rr.get_center(), int(h * 0.42), Color.WHITE)
		return
	if b in [7, 8]:
		_draw_stick(r, "L" if b == 7 else "R", Vector2.ZERO, true)
		return
	if b in [11, 12, 13, 14]:
		_draw_dpad(r, b)
		return
	if b in [4, 6]:
		var start := b == 6
		if style == "nintendo":
			draw_circle(c, rad * 0.8, Color(0.2, 0.2, 0.24))
			_text(f, "+" if start else "-", c + Vector2(0, -h * 0.02), int(h * 0.6), Color.WHITE)
		elif style == "ps":
			var rr := Rect2(r.position + Vector2(0, h * 0.18), Vector2(r.size.x, h * 0.64))
			_rbox(rr, Color(0.2, 0.2, 0.25), h * 0.32, 1.5, Color(1, 1, 1, 0.3))
			_text(f, "OPTIONS" if start else "CREATE", rr.get_center(), int(h * 0.27), Color.WHITE)
		else:
			draw_circle(c, rad * 0.86, Color(0.2, 0.2, 0.25))
			draw_arc(c, rad * 0.86, 0, TAU, 32, Color(1, 1, 1, 0.3), 1.5, true)
			var ink := Color.WHITE
			if start:
				for i in 3:
					var y := c.y - h * 0.14 + i * h * 0.14
					draw_line(Vector2(c.x - h * 0.17, y), Vector2(c.x + h * 0.17, y), ink, maxf(1.5, h * 0.06))
			else:
				draw_rect(Rect2(c + Vector2(-h * 0.17, -h * 0.13), Vector2(h * 0.2, h * 0.17)), ink, false, maxf(1.2, h * 0.05))
				draw_rect(Rect2(c + Vector2(-h * 0.04, -h * 0.03), Vector2(h * 0.2, h * 0.17)), ink, false, maxf(1.2, h * 0.05))
		return
	draw_circle(c, rad, Color(0.2, 0.2, 0.25))
	_text(f, str(b), c, int(h * 0.4), Color.WHITE)


func _ps_shape(c: Vector2, b: int, s: float, col: Color) -> void:
	var wdt := maxf(2.0, h * 0.08)
	match b:
		0:
			draw_line(c + Vector2(-s, -s), c + Vector2(s, s), col, wdt, true)
			draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, wdt, true)
		1:
			draw_arc(c, s, 0, TAU, 24, col, wdt, true)
		2:
			draw_rect(Rect2(c - Vector2(s, s) * 0.9, Vector2(s, s) * 1.8), col, false, wdt)
		3:
			var pts := PackedVector2Array([c + Vector2(0, -s * 1.05), c + Vector2(s * 1.05, s * 0.75), c + Vector2(-s * 1.05, s * 0.75), c + Vector2(0, -s * 1.05)])
			draw_polyline(pts, col, wdt, true)


func _draw_trigger(r: Rect2, left: bool, f: Font) -> void:
	var t := Bindings.pad_axis_label(JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT, 1.0, style)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.2, 0.25)
	sb.corner_radius_top_left = int(h * 0.45)
	sb.corner_radius_top_right = int(h * 0.45)
	sb.corner_radius_bottom_left = int(h * 0.14)
	sb.corner_radius_bottom_right = int(h * 0.14)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.3)
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(r.position + Vector2(h * 0.04, 0), Vector2(r.size.x - h * 0.08, h)))
	_text(f, t, r.get_center() + Vector2(0, h * 0.04), int(h * 0.42), Color.WHITE)


func _draw_stick(r: Rect2, side: String, dir: Vector2, click := false) -> void:
	var c := r.get_center()
	var rad := h * 0.48
	draw_circle(c, rad, Color(0.2, 0.2, 0.25))
	draw_circle(c, rad * 0.68, Color(0.32, 0.32, 0.38))
	draw_arc(c, rad - 1, 0, TAU, 32, Color(1, 1, 1, 0.3), 1.5, true)
	var t := side
	if click:
		t = ("L3" if side == "L" else "R3") if style == "ps" else (side + "S")
	_text(UiTheme.font(), t, c, int(h * (0.34 if t.length() > 1 else 0.44)), Color.WHITE)
	if dir != Vector2.ZERO:
		_arrow(c + dir * rad * 0.98, dir, h * 0.2, UiTheme.YELLOW)


func _draw_dpad(r: Rect2, b: int, b2 := -1) -> void:
	var c := r.get_center()
	var a := h * 0.18
	var l := h * 0.48
	var base := Color(0.22, 0.22, 0.27)
	var sb := StyleBoxFlat.new()
	sb.bg_color = base
	sb.set_corner_radius_all(int(h * 0.08))
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(c - Vector2(a, l), Vector2(a * 2, l * 2)))
	draw_style_box(sb, Rect2(c - Vector2(l, a), Vector2(l * 2, a * 2)))
	var hl := UiTheme.YELLOW
	for bb in [b, b2]:
		match bb:
			11: _arrow(c + Vector2(0, -l + h * 0.06), Vector2.UP, h * 0.2, hl)
			12: _arrow(c + Vector2(0, l - h * 0.06), Vector2.DOWN, h * 0.2, hl)
			13: _arrow(c + Vector2(-l + h * 0.06, 0), Vector2.LEFT, h * 0.2, hl)
			14: _arrow(c + Vector2(l - h * 0.06, 0), Vector2.RIGHT, h * 0.2, hl)


func _arrow(tip: Vector2, dir: Vector2, s: float, col: Color) -> void:
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([tip, tip - dir * s + side * s * 0.8, tip - dir * s - side * s * 0.8]), col)
