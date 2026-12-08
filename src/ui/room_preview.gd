class_name RoomPreview
extends Control
## Top-down sketch of a room from its MapData: furniture footprints, toys, team spawns, flags and the
## hill, like a blueprint on graph paper. Used by match setup to preview built-in and editor rooms.

var data := {}
var mode := "tdm"

## Approximate footprints (x, z) of the big props, in room units.
const FOOT := {"bed": Vector2(34, 58), "desk": Vector2(46, 22), "bookshelf": Vector2(40, 12), "toy_chest": Vector2(26, 16),
	"chair": Vector2(12, 12), "castle": Vector2(18, 18), "lamp": Vector2(6, 6), "cup": Vector2(3, 3), "book_stack": Vector2(10, 7),
	"book": Vector2(8, 6), "pencil": Vector2(14, 2), "ball": Vector2(6, 6), "crayon_box": Vector2(8, 5), "piggy": Vector2(8, 6),
	"trophy": Vector2(5, 5), "plant": Vector2(6, 6), "crayon": Vector2(8, 2)}


func set_room(d: Dictionary, m := "tdm") -> void:
	data = d
	mode = m
	queue_redraw()


func _v2(a: Variant) -> Vector2:
	if a is Array and (a as Array).size() >= 3:
		return Vector2(float(a[0]), float(a[2]))
	return Vector2.ZERO


func _draw() -> void:
	if data.is_empty():
		return
	var room: Dictionary = data.get("room", {})
	var sz: Array = room.get("size", [144, 92, 112])
	var w := float(sz[0])
	var d := float(sz[2])
	var k := minf((size.x - 16) / w, (size.y - 16) / d)
	var origin := size * 0.5
	var to := func(p: Vector2) -> Vector2: return origin + p * k
	var floor_r := Rect2(origin - Vector2(w, d) * 0.5 * k, Vector2(w, d) * k)
	var wall_a := Color(str(room.get("wallpaper", ["#9ecbee"])[0])) if room.has("wallpaper") else Color(0.6, 0.8, 0.95)
	draw_style_box(UiTheme.box(Color(0.93, 0.88, 0.8), 10, 5, wall_a, Vector2.ZERO), floor_r.grow(4))
	# graph paper
	var step := 8.0 * k
	var x := floor_r.position.x
	while x < floor_r.end.x:
		draw_line(Vector2(x, floor_r.position.y), Vector2(x, floor_r.end.y), Color(0.4, 0.55, 0.8, 0.12), 1.0)
		x += step
	var y := floor_r.position.y
	while y < floor_r.end.y:
		draw_line(Vector2(floor_r.position.x, y), Vector2(floor_r.end.x, y), Color(0.4, 0.55, 0.8, 0.12), 1.0)
		y += step
	# window (north wall)
	var wnd := MapBuilder.window_of(room)
	draw_rect(Rect2(origin + Vector2(float(wnd.x) - float(wnd.w) * 0.5, -d * 0.5) * k - Vector2(0, 4), Vector2(float(wnd.w) * k, 6)), Color(0.75, 0.9, 1.0))
	# props (rugs first)
	var props: Array = data.get("props", [])
	props = props.duplicate()
	props.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("type") == "rug") > int(b.get("type") == "rug"))
	for pr: Dictionary in props:
		var t := str(pr.get("type", ""))
		var pos := _v2(pr.get("pos"))
		var rot := deg_to_rad(float(pr.get("rot", 0.0)))
		var params: Dictionary = pr.get("params", {}) if pr.get("params") is Dictionary else {}
		var f: Vector2 = FOOT.get(t, Vector2(6, 6))
		var col := Color(0.62, 0.55, 0.78)
		match t:
			"rug":
				var rs: Array = params.get("size", [40, 30])
				f = Vector2(float(rs[0]), float(rs[1]))
				col = Color(str(params.get("color", "#f4b6c2")))
				col.a = 0.55
			"block":
				var bs := float(params.get("size", 6.0))
				f = Vector2(bs, bs)
				col = [UiTheme.RED, UiTheme.BLUE, UiTheme.YELLOW, UiTheme.GREEN, UiTheme.ORANGE, UiTheme.PINK][int(params.get("color", 0)) % 6]
			"track", "ramp":
				f = Vector2(9, float(params.get("length", 20.0)))
				col = Color(0.95, 0.6, 0.3)
			"bed":
				col = Color(0.55, 0.65, 0.95)
			"desk", "bookshelf", "chair", "toy_chest":
				col = Color(0.72, 0.55, 0.4)
		var hp := HouseProps.preview(t, params) # kitchen / bathroom / living-room furniture
		if not hp.is_empty():
			f = hp[0]
			col = hp[1]
		if t in ["track", "ramp", "board_ramp", "drape"]:
			# ramps rise along their local +Z from the origin (tracks add a landing)
			var run := f.y + (8.0 if t == "track" else 0.0)
			f.y = run
			pos += Vector2(sin(rot), cos(rot)) * run * 0.5
		var xf := Transform2D(-rot, to.call(pos))
		var hs := f * 0.5 * k
		var pts := PackedVector2Array([xf * Vector2(-hs.x, -hs.y), xf * Vector2(hs.x, -hs.y), xf * Vector2(hs.x, hs.y), xf * Vector2(-hs.x, hs.y)])
		draw_colored_polygon(pts, col)
		if t != "rug":
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.2, 0.15, 0.3, 0.6), 1.5, true)
	# hill
	var hill: Dictionary = data.get("hill", {}) if data.get("hill") is Dictionary else {}
	if mode == "koth" and not hill.is_empty():
		var hp: Vector2 = to.call(_v2(hill.get("pos")))
		draw_circle(hp, float(hill.get("radius", 10.0)) * k, Color(1.0, 0.85, 0.3, 0.35))
		draw_arc(hp, float(hill.get("radius", 10.0)) * k, 0, TAU, 32, Color(1.0, 0.75, 0.1), 2.5, true)
		HudIcon.paint(self, "crown", Rect2(hp - Vector2(11, 11), Vector2(22, 22)), Color(1, 0.8, 0.2))
	# toys
	for ty: Dictionary in data.get("toys", []):
		var tp: Vector2 = to.call(_v2(ty.get("pos")))
		HudIcon.paint(self, "star", Rect2(tp - Vector2(8, 8), Vector2(16, 16)), UiTheme.YELLOW)
	# spawns
	for sp: Dictionary in data.get("spawns", []):
		var team := int(sp.get("team", -1))
		var c := GameText.team_color(team) if mode != "ffa" else Color(0.9, 0.9, 0.95)
		var p: Vector2 = to.call(_v2(sp.get("pos")))
		draw_circle(p, 5.5, Color(0.1, 0.08, 0.15))
		draw_circle(p, 4.0, c)
	# flags
	if mode == "ctf":
		for fl: Dictionary in data.get("flags", []):
			var fp: Vector2 = to.call(_v2(fl.get("pos")))
			HudIcon.paint(self, "flag", Rect2(fp - Vector2(12, 20), Vector2(24, 24)), GameText.team_color(int(fl.get("team", 0))))
