class_name HudIcon
extends Control
## Small icons drawn in code for the HUD, kill feed and menus (no image assets):
## flag, crown, toy, ko (knock-out burst), wreck (explosion), join, leave, star, clock, skull, bot,
## keyboard, gamepad, trophy, medal.

var kind := "star"
var color := Color.WHITE
var h := 24.0


static func make(k: String, c := Color.WHITE, size := 24.0) -> HudIcon:
	var i := HudIcon.new()
	i.kind = k
	i.color = c
	i.h = size
	i.custom_minimum_size = Vector2(size, size)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return i


func set_color(c: Color) -> void:
	if c != color:
		color = c
		queue_redraw()


func _draw() -> void:
	paint(self, kind, Rect2(Vector2.ZERO, Vector2(h, h)), color)


static func _star_pts(c: Vector2, r_out: float, r_in: float, n := 5, rot := -PI * 0.5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := rot + PI * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * (r_out if i % 2 == 0 else r_in))
	return pts


static func paint(ci: CanvasItem, k: String, r: Rect2, col: Color) -> void:
	var c := r.get_center()
	var s := r.size.y
	var ink := Color(0.08, 0.06, 0.12, 0.85)
	var lw := maxf(1.5, s * 0.08)
	match k:
		"flag":
			ci.draw_line(Vector2(r.position.x + s * 0.28, r.position.y + s * 0.08), Vector2(r.position.x + s * 0.28, r.end.y - s * 0.04), ink, lw * 1.6)
			ci.draw_line(Vector2(r.position.x + s * 0.28, r.position.y + s * 0.08), Vector2(r.position.x + s * 0.28, r.end.y - s * 0.04), Color(0.95, 0.85, 0.55), lw)
			var f := PackedVector2Array([Vector2(r.position.x + s * 0.32, r.position.y + s * 0.1), Vector2(r.end.x - s * 0.06, r.position.y + s * 0.3),
				Vector2(r.position.x + s * 0.32, r.position.y + s * 0.52)])
			ci.draw_colored_polygon(f, col)
			ci.draw_polyline(f + PackedVector2Array([f[0]]), ink, lw * 0.7, true)
		"crown":
			var base := r.position + Vector2(s * 0.1, s * 0.78)
			var w := s * 0.8
			var pts := PackedVector2Array([base, base + Vector2(w, 0), base + Vector2(w, -s * 0.5), base + Vector2(w * 0.75, -s * 0.22),
				base + Vector2(w * 0.5, -s * 0.62), base + Vector2(w * 0.25, -s * 0.22), base + Vector2(0, -s * 0.5)])
			ci.draw_colored_polygon(pts, col)
			ci.draw_polyline(pts + PackedVector2Array([pts[0]]), ink, lw * 0.7, true)
			ci.draw_circle(base + Vector2(w * 0.5, -s * 0.18), s * 0.07, Color(1, 0.3, 0.4))
		"toy":
			# little teddy head
			ci.draw_circle(c + Vector2(-s * 0.26, -s * 0.24), s * 0.14, col.darkened(0.15))
			ci.draw_circle(c + Vector2(s * 0.26, -s * 0.24), s * 0.14, col.darkened(0.15))
			ci.draw_circle(c + Vector2(0, s * 0.04), s * 0.36, col)
			ci.draw_circle(c + Vector2(0, s * 0.14), s * 0.14, col.lightened(0.35))
			ci.draw_circle(c + Vector2(-s * 0.13, -s * 0.04), s * 0.045, ink)
			ci.draw_circle(c + Vector2(s * 0.13, -s * 0.04), s * 0.045, ink)
			ci.draw_circle(c + Vector2(0, s * 0.1), s * 0.04, ink)
		"ko":
			ci.draw_colored_polygon(_star_pts(c, s * 0.48, s * 0.26, 8, 0.2), Color(1.0, 0.85, 0.25))
			ci.draw_colored_polygon(_star_pts(c, s * 0.32, s * 0.17, 8, 0.2), Color(1.0, 0.45, 0.25))
			var t := s * 0.14
			ci.draw_line(c + Vector2(-t, -t), c + Vector2(t, t), Color.WHITE, lw * 1.2)
			ci.draw_line(c + Vector2(-t, t), c + Vector2(t, -t), Color.WHITE, lw * 1.2)
		"wreck":
			ci.draw_colored_polygon(_star_pts(c, s * 0.5, s * 0.3, 9, 0.1), Color(1.0, 0.5, 0.15))
			ci.draw_colored_polygon(_star_pts(c, s * 0.34, s * 0.2, 7, 0.4), Color(1.0, 0.85, 0.3))
			ci.draw_circle(c, s * 0.1, Color(1, 1, 0.9))
		"join":
			ci.draw_circle(c, s * 0.44, Color(0.35, 0.8, 0.4))
			ci.draw_line(c + Vector2(-s * 0.22, 0), c + Vector2(s * 0.22, 0), Color.WHITE, lw * 1.4)
			ci.draw_line(c + Vector2(0, -s * 0.22), c + Vector2(0, s * 0.22), Color.WHITE, lw * 1.4)
		"leave":
			ci.draw_circle(c, s * 0.44, Color(0.6, 0.58, 0.66))
			ci.draw_line(c + Vector2(-s * 0.22, 0), c + Vector2(s * 0.22, 0), Color.WHITE, lw * 1.4)
		"star":
			ci.draw_colored_polygon(_star_pts(c, s * 0.5, s * 0.22), col)
		"trooper":
			# little plastic army man: helmet, head, shoulders, rifle
			var dk := col.darkened(0.3)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.3, s * 0.1), Vector2(s * 0.6, s * 0.4)), dk)
			ci.draw_circle(c + Vector2(-s * 0.3, s * 0.2), s * 0.1, dk)
			ci.draw_circle(c + Vector2(s * 0.3, s * 0.2), s * 0.1, dk)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.08, -s * 0.06), Vector2(s * 0.16, s * 0.2)), col)
			ci.draw_circle(c + Vector2(0, -s * 0.14), s * 0.16, col.lightened(0.15))
			var helm := PackedVector2Array()
			for i in 13:
				var a := PI + PI * i / 12.0
				helm.append(c + Vector2(0, -s * 0.2) + Vector2(cos(a) * s * 0.24, sin(a) * s * 0.2))
			helm.append(c + Vector2(s * 0.3, -s * 0.18))
			helm.append(c + Vector2(-s * 0.3, -s * 0.18))
			ci.draw_colored_polygon(helm, dk)
			ci.draw_line(c + Vector2(s * 0.18, s * 0.42), c + Vector2(s * 0.42, -s * 0.2), Color(0.25, 0.2, 0.15), lw * 1.3)
		"clock":
			ci.draw_circle(c, s * 0.44, Color(0.98, 0.95, 0.88))
			ci.draw_arc(c, s * 0.44, 0, TAU, 24, ink, lw, true)
			ci.draw_line(c, c + Vector2(0, -s * 0.28), ink, lw)
			ci.draw_line(c, c + Vector2(s * 0.2, 0), ink, lw)
		"skull":
			ci.draw_circle(c + Vector2(0, -s * 0.06), s * 0.34, Color(0.95, 0.95, 0.9))
			ci.draw_rect(Rect2(c + Vector2(-s * 0.18, s * 0.12), Vector2(s * 0.36, s * 0.22)), Color(0.95, 0.95, 0.9))
			ci.draw_circle(c + Vector2(-s * 0.13, -s * 0.06), s * 0.09, ink)
			ci.draw_circle(c + Vector2(s * 0.13, -s * 0.06), s * 0.09, ink)
		"bot":
			ci.draw_rect(Rect2(c + Vector2(-s * 0.36, -s * 0.26), Vector2(s * 0.72, s * 0.56)), col)
			ci.draw_line(c + Vector2(0, -s * 0.26), c + Vector2(0, -s * 0.44), col, lw)
			ci.draw_circle(c + Vector2(0, -s * 0.46), s * 0.06, col)
			ci.draw_circle(c + Vector2(-s * 0.15, 0), s * 0.08, ink)
			ci.draw_circle(c + Vector2(s * 0.15, 0), s * 0.08, ink)
		"keyboard":
			var kb := Rect2(r.position + Vector2(s * 0.02, s * 0.22), Vector2(s * 0.96, s * 0.56))
			var sb := StyleBoxFlat.new()
			sb.bg_color = col
			sb.set_corner_radius_all(int(s * 0.1))
			ci.draw_style_box(sb, kb)
			for row in 3:
				for kk in 5:
					ci.draw_rect(Rect2(kb.position + Vector2(s * 0.08 + kk * s * 0.17, s * 0.07 + row * s * 0.15), Vector2(s * 0.12, s * 0.1)), ink)
		"gamepad":
			var body := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				body.append(c + Vector2(cos(a) * s * 0.48, sin(a) * s * 0.26 + (s * 0.08 if sin(a) > 0.3 else 0.0)))
			ci.draw_colored_polygon(body, col)
			ci.draw_line(c + Vector2(-s * 0.3, 0), c + Vector2(-s * 0.12, 0), ink, lw)
			ci.draw_line(c + Vector2(-s * 0.21, -s * 0.09), c + Vector2(-s * 0.21, s * 0.09), ink, lw)
			ci.draw_circle(c + Vector2(s * 0.2, -s * 0.06), s * 0.05, ink)
			ci.draw_circle(c + Vector2(s * 0.3, s * 0.04), s * 0.05, ink)
		"trophy":
			var cup := PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.4), c + Vector2(s * 0.3, -s * 0.4), c + Vector2(s * 0.22, -s * 0.02), c + Vector2(0, s * 0.1), c + Vector2(-s * 0.22, -s * 0.02)])
			ci.draw_colored_polygon(cup, col)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.05, s * 0.08), Vector2(s * 0.1, s * 0.2)), col.darkened(0.2))
			ci.draw_rect(Rect2(c + Vector2(-s * 0.22, s * 0.28), Vector2(s * 0.44, s * 0.12)), col.darkened(0.25))
			ci.draw_arc(c + Vector2(-s * 0.3, -s * 0.24), s * 0.12, PI * 0.5, PI * 1.5, 10, col, lw, true)
			ci.draw_arc(c + Vector2(s * 0.3, -s * 0.24), s * 0.12, -PI * 0.5, PI * 0.5, 10, col, lw, true)
		"medal":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.26, -s * 0.5), c + Vector2(-s * 0.02, -s * 0.5), c + Vector2(s * 0.06, -s * 0.08), c + Vector2(-s * 0.12, -s * 0.08)]), Color(0.3, 0.55, 1.0))
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.26, -s * 0.5), c + Vector2(s * 0.02, -s * 0.5), c + Vector2(-s * 0.06, -s * 0.08), c + Vector2(s * 0.12, -s * 0.08)]), Color(0.95, 0.3, 0.35))
			ci.draw_circle(c + Vector2(0, s * 0.18), s * 0.3, col.darkened(0.2))
			ci.draw_circle(c + Vector2(0, s * 0.16), s * 0.25, col)
		_:
			ci.draw_circle(c, s * 0.4, col)
