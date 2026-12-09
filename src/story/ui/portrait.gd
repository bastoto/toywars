class_name StoryPortrait
extends Control
## Speaker portraits drawn in code (flat, toy-like faces; no textures): one look per cast member
## (cast.json "look"), coloured by the cast colour. `talk` opens the mouth while a line types.

var look := "toy"
var color := Color(0.5, 0.7, 0.4)
var talk := 0.0
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(112, 112)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.46
	draw_circle(c, r + 4, Color(0.1, 0.08, 0.2, 0.9))
	draw_circle(c, r, color.darkened(0.45))
	var mouth := 0.5 + 0.5 * sin(_t * 22.0) if talk > 0.0 else 0.0
	var ink := Color(0.12, 0.08, 0.1)
	var blink := fmod(_t, 3.7) < 0.12
	match look:
		"pip":
			var g := Color(0.42, 0.66, 0.3)
			draw_circle(c + Vector2(0, 10), r * 0.62, g)
			draw_circle(c + Vector2(0, -10), r * 0.7, g.darkened(0.15))   # helmet
			draw_rect(Rect2(c + Vector2(-r * 0.75, -6), Vector2(r * 1.5, 8)), g.darkened(0.3))
			_eyes(c + Vector2(0, 12), 11, 5, ink, blink)
			_mouth(c + Vector2(0, 30), 10, mouth, ink)
		"bramble":
			var b := Color(0.66, 0.45, 0.26)
			for s in [-1.0, 1.0]:
				draw_circle(c + Vector2(s * r * 0.6, -r * 0.55), r * 0.26, b)
				draw_circle(c + Vector2(s * r * 0.6, -r * 0.55), r * 0.13, b.lightened(0.3))
			draw_circle(c + Vector2(0, 6), r * 0.72, b)
			draw_circle(c + Vector2(0, 20), r * 0.32, b.lightened(0.35))
			draw_circle(c + Vector2(0, 12), 5, ink)
			if blink:
				draw_line(c + Vector2(-20, -6), c + Vector2(-10, -6), ink, 3)
			else:
				draw_circle(c + Vector2(-15, -6), 4.5, ink)
			draw_circle(c + Vector2(15, -6), 5.5, Color(0.3, 0.18, 0.12))  # the button eye
			draw_circle(c + Vector2(15, -6), 1.5, Color(0.1, 0.06, 0.05))
			_mouth(c + Vector2(0, 28), 8, mouth, ink)
		"lumen":
			var glow := 0.5 + 0.5 * sin(_t * 1.6)
			draw_circle(c, r * 0.8, Color(0.3, 0.5, 1.0, 0.25 + glow * 0.2))
			var pts := PackedVector2Array()
			for k in 25:
				var a := PI * 0.5 + PI * k / 24.0
				pts.append(c + Vector2(cos(a), sin(a)) * r * 0.62)
			for k in 25:
				var a := PI * 1.5 - PI * k / 24.0
				pts.append(c + Vector2(cos(a) * r * 0.36 - r * 0.2, sin(a) * r * 0.55))
			draw_colored_polygon(pts, Color(0.92, 0.75, 0.38))
			draw_circle(c + Vector2(-r * 0.32, -4), 3.5, Color(0.2, 0.35, 0.9))
			_mouth(c + Vector2(-r * 0.3, 16), 6, mouth, Color(0.2, 0.25, 0.5))
		"jules":
			draw_rect(Rect2(c - Vector2(r * 0.55, r * 0.7), Vector2(r * 1.1, r * 1.4)), Color(0.95, 0.9, 0.78))
			for k in 6:
				draw_line(c + Vector2(-r * 0.4, -r * 0.45 + k * 10), c + Vector2(r * 0.4, -r * 0.45 + k * 10), Color(0.4, 0.4, 0.6), 1.5)
			draw_circle(c + Vector2(r * 0.3, r * 0.45), 9, Color(0.86, 0.66, 0.3))
		"radio":
			draw_rect(Rect2(c - Vector2(r * 0.45, r * 0.6), Vector2(r * 0.9, r * 1.2)), Color(0.95, 0.75, 0.2))
			draw_rect(Rect2(c - Vector2(r * 0.3, r * 0.4), Vector2(r * 0.6, r * 0.4)), Color(0.15, 0.15, 0.2))
			draw_line(c + Vector2(r * 0.3, -r * 0.6), c + Vector2(r * 0.3, -r * 1.0), ink, 4)
		"racer":
			draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.35), Vector2(r * 1.4, r * 0.8)), color)
			draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 0.6), Vector2(r * 1.0, r * 0.3)), color.darkened(0.2))
			for s in [-1.0, 1.0]:
				draw_circle(c + Vector2(s * r * 0.62, r * 0.55), r * 0.2, Color(0.1, 0.1, 0.12))
			_eyes(c + Vector2(0, -2), 15, 7, ink, blink)
			draw_rect(Rect2(c + Vector2(-12, 16), Vector2(24, 6 + mouth * 6)), Color(0.75, 0.78, 0.8))
		"robot":
			draw_rect(Rect2(c - Vector2(r * 0.6, r * 0.55), Vector2(r * 1.2, r * 1.1)), color)
			draw_line(c + Vector2(0, -r * 0.55), c + Vector2(0, -r * 0.85), ink, 3)
			draw_circle(c + Vector2(0, -r * 0.88), 4, Color(1.0, 0.3, 0.3))
			for s in [-1.0, 1.0]:
				draw_circle(c + Vector2(s * 13, -4), 6, Color(0.4, 0.9, 1.0) if not blink else ink)
			for k in 4:
				draw_line(c + Vector2(-12 + k * 8, 16), c + Vector2(-12 + k * 8, 24 + mouth * 4), ink, 2)
		"dino":
			draw_circle(c + Vector2(0, 2), r * 0.7, color)
			draw_circle(c + Vector2(0, 18), r * 0.42, color.lightened(0.15))
			for k in 5:
				draw_colored_polygon(PackedVector2Array([c + Vector2(-14 + k * 7, 24), c + Vector2(-10 + k * 7, 24), c + Vector2(-12 + k * 7, 29 + mouth * 3)]), Color.WHITE)
			_eyes(c + Vector2(0, -10), 13, 5, ink, blink)
		"pirate":
			draw_circle(c + Vector2(0, 4), r * 0.65, Color(1.0, 0.8, 0.65))
			draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.6), Vector2(r * 1.4, r * 0.35)), color)
			draw_circle(c + Vector2(0, 26), r * 0.35, Color(0.45, 0.25, 0.12))
			draw_circle(c + Vector2(-12, 0), 5, ink)
			draw_circle(c + Vector2(13, 0), 7, Color(0.1, 0.1, 0.1))
			draw_line(c + Vector2(-r * 0.6, -14), c + Vector2(r * 0.6, 6), ink, 2)
			_mouth(c + Vector2(0, 16), 8, mouth, ink)
		"doll":
			draw_circle(c + Vector2(0, -6), r * 0.8, color)
			draw_circle(c + Vector2(0, 6), r * 0.58, Color(1.0, 0.84, 0.74))
			_eyes(c + Vector2(0, 2), 12, 5, Color(0.25, 0.3, 0.6), blink)
			for s in [-1.0, 1.0]:
				draw_line(c + Vector2(s * 12 - 5, -5), c + Vector2(s * 12 + 5, -8), ink, 2)
			_mouth(c + Vector2(0, 22), 7, mouth, Color(0.85, 0.25, 0.4))
		"plane":
			draw_circle(c, r * 0.72, color)
			draw_circle(c + Vector2(0, 16), 6, Color(0.4, 0.4, 0.42))
			var a := _t * 18.0
			for k in 2:
				var d := Vector2(cos(a + k * PI), sin(a + k * PI)) * r * 0.75
				draw_line(c + Vector2(0, 16), c + Vector2(0, 16) + d, Color(0.3, 0.3, 0.32, 0.7), 5)
			_eyes(c + Vector2(0, -8), 13, 6, ink, blink)
		"tank":
			draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 0.2), Vector2(r * 1.5, r * 0.7)), color)
			draw_rect(Rect2(c + Vector2(-r * 0.45, -r * 0.55), Vector2(r * 0.9, r * 0.4)), color.darkened(0.15))
			draw_line(c + Vector2(r * 0.4, -r * 0.4), c + Vector2(r * 0.95, -r * 0.6), color.darkened(0.3), 6)
			for s in [-1.0, 1.0]:
				draw_line(c + Vector2(s * 14 - 6, 4), c + Vector2(s * 14 + 6, 4 + (0 if blink else 3)), ink, 4)
			_mouth(c + Vector2(0, 22), 7, mouth, ink)
		"ninja":
			draw_circle(c, r * 0.75, Color(0.18, 0.18, 0.24))
			draw_rect(Rect2(c + Vector2(-r * 0.62, -10), Vector2(r * 1.24, 16)), Color(1.0, 0.82, 0.7))
			_eyes(c + Vector2(0, -2), 12, 5, ink, blink)
		"knight":
			draw_circle(c, r * 0.75, Color(0.75, 0.78, 0.84))
			draw_rect(Rect2(c + Vector2(-r * 0.6, -6), Vector2(r * 1.2, 8)), Color(0.15, 0.15, 0.2))
			for s in [-1.0, 1.0]:
				draw_circle(c + Vector2(s * 12, -2), 2.5, Color(0.9, 0.9, 1.0) if not blink else Color(0.15, 0.15, 0.2))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -r * 0.75), c + Vector2(4, -r * 0.75), c + Vector2(0, -r * 1.05)]), Color(0.9, 0.3, 0.3))
		"monkey":
			for s in [-1.0, 1.0]:
				draw_circle(c + Vector2(s * r * 0.72, 0), r * 0.22, color.darkened(0.2))
			draw_circle(c, r * 0.65, color.darkened(0.25))
			draw_circle(c + Vector2(0, 8), r * 0.45, Color(0.98, 0.85, 0.7))
			draw_rect(Rect2(c + Vector2(-10, -r * 0.8), Vector2(20, 12)), Color(0.85, 0.2, 0.2))
			_eyes(c + Vector2(0, -2), 10, 5, ink, blink)
			_mouth(c + Vector2(0, 20), 9, mouth, ink)
		_:
			draw_circle(c + Vector2(0, 4), r * 0.75, color)
			_eyes(c, 13, 6, ink, blink)
			_mouth(c + Vector2(0, 22), 10, mouth, ink)
	if talk > 0.0:
		draw_arc(c, r + 2, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)


func _eyes(c: Vector2, dx: float, rr: float, ink: Color, blink: bool) -> void:
	for s in [-1.0, 1.0]:
		if blink:
			draw_line(c + Vector2(s * dx - rr, 0), c + Vector2(s * dx + rr, 0), ink, 3)
		else:
			draw_circle(c + Vector2(s * dx, 0), rr, Color.WHITE)
			draw_circle(c + Vector2(s * dx + 1, 1), rr * 0.55, ink)


func _mouth(c: Vector2, w: float, open: float, ink: Color) -> void:
	if open > 0.1:
		draw_circle(c, w * 0.35 + open * w * 0.25, ink)
	else:
		draw_arc(c - Vector2(0, w * 0.4), w * 0.7, 0.4, PI - 0.4, 12, ink, 3.0)
