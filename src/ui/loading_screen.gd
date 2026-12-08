class_name LoadingScreen
extends CanvasLayer
## Full-screen "loading" card shown while a match (or the menu) is built: mode, room, a random tip.
## It lives under the root window so it survives the scene change, then fades out once the new scene
## has drawn a few frames. Game.start_match()/go_to_menu() open it and wait one frame so it is visible
## before the (blocking) room build starts.

const TIPS := [
	"Walk up to any sleeping toy and press the take-over button to jump inside it.",
	"Your trooper keeps its own health: if your toy is wrecked, you pop out and keep fighting.",
	"Planes can eject at any time. Open your parachute before you hit the floor!",
	"The RC Tank is heavy: it shoves books and blocks aside, but it can't climb the bed.",
	"Hold the scoreboard button (Tab / Back) to see who is winning.",
	"In Capture the Flag you can't ride toys while carrying the flag. Run!",
	"In Toy Takeover your team scores for every toy it controls. Grab them all!",
	"Grenades bounce. Use walls and furniture to lob them around corners.",
	"The Wind-up Robot can hover-jump onto the bookshelf for a sniper's view.",
	"Explosions knock things over: books, blocks and even other toys.",
	"Switch between first and third person any time with the camera button.",
	"Build your own room in the Room Editor, then play it or host it online.",
	"Destroyed toys come back at their spawn point after a while.",
	"The Glam Doll's high-kick dash closes distance fast. Double-jump to reach shelves.",
	"Teddy Bear's ground slam hits everyone around it.",
	"Bots fill empty slots online, so a match is never empty.",
]

static var _current: LoadingScreen = null

var cfg: Dictionary = {}
var to_menu := false
var _t := 0.0
var _frames := 0
var _closing := false
var _root: Control
var _spinner: Control
var _scene_before: Node


static func open(config: Dictionary, menu := false) -> LoadingScreen:
	if DisplayServer.get_name() == "headless":
		return null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	if _current and is_instance_valid(_current):
		_current.queue_free()
	var ls := LoadingScreen.new()
	ls.cfg = config
	ls.to_menu = menu
	ls._scene_before = tree.current_scene
	tree.root.add_child(ls)
	_current = ls
	return ls


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UiTheme.theme()
	add_child(_root)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = UiTheme.PLUM_DEEP
	_root.add_child(bg)
	var pattern := Control.new()
	pattern.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pattern.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pattern.draw.connect(func() -> void: _draw_pattern(pattern))
	_root.add_child(pattern)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(cc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.custom_minimum_size.x = 760
	cc.add_child(vb)
	var kicker := UiTheme.label(22, HORIZONTAL_ALIGNMENT_CENTER, 5)
	kicker.add_theme_color_override("font_color", UiTheme.TEAL)
	vb.add_child(kicker)
	var title := UiTheme.label(62, HORIZONTAL_ALIGNMENT_CENTER, 12)
	title.add_theme_color_override("font_color", UiTheme.YELLOW)
	vb.add_child(title)
	var room := UiTheme.label(26, HORIZONTAL_ALIGNMENT_CENTER, 6)
	room.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	vb.add_child(room)
	if to_menu:
		kicker.text = "Toybox Takeover"
		title.text = "Back to the toy box"
		room.text = ""
	else:
		kicker.text = tr("Joining the battle") if cfg.get("net_client", false) else tr("Get ready!")
		title.text = tr(GameText.MODE_NAMES.get(str(cfg.get("mode", "tdm")), "Team Battle")).to_upper()
		var map: Variant = cfg.get("map", "bedroom")
		room.text = str((map as Dictionary).get("name", "Custom room")) if map is Dictionary else (tr("Kid's Bedroom") if str(map) == "bedroom" else str(map).capitalize())
	_spinner = Control.new()
	_spinner.custom_minimum_size = Vector2(0, 90)
	_spinner.draw.connect(_draw_spinner)
	vb.add_child(_spinner)
	var tip_box := PanelContainer.new()
	tip_box.add_theme_stylebox_override("panel", UiTheme.box(Color(1, 1, 1, 0.07), 20, 3, Color(1, 1, 1, 0.15), Vector2(22, 14)))
	vb.add_child(tip_box)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 14)
	tip_box.add_child(th)
	th.add_child(HudIcon.make("star", UiTheme.YELLOW, 34))
	var tip := UiTheme.para(21, UiTheme.CREAM)
	tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.text = tr("Tip: ") + tr(TIPS[randi() % TIPS.size()])
	th.add_child(tip)
	var loading := UiTheme.label(20, HORIZONTAL_ALIGNMENT_CENTER, 4)
	loading.text = "Loading..."
	loading.add_theme_color_override("font_color", UiTheme.DIM)
	vb.add_child(loading)


func _draw_pattern(c: Control) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cols := [UiTheme.YELLOW, UiTheme.PINK, UiTheme.BLUE, UiTheme.GREEN, UiTheme.ORANGE, UiTheme.TEAL]
	var sz := c.size
	for i in 46:
		var p := Vector2(rng.randf() * sz.x, rng.randf() * sz.y)
		var col: Color = cols[i % cols.size()]
		col.a = 0.09
		var r := rng.randf_range(10, 34)
		match i % 3:
			0: c.draw_colored_polygon(HudIcon._star_pts(p, r, r * 0.45), col)
			1: c.draw_circle(p, r * 0.7, col)
			2: c.draw_rect(Rect2(p, Vector2(r, r) * 1.1), col)


func _draw_spinner() -> void:
	var c := _spinner.size * 0.5
	for i in 8:
		var a := _t * 3.0 + TAU * i / 8.0
		var col: Color = [UiTheme.YELLOW, UiTheme.PINK, UiTheme.BLUE, UiTheme.GREEN][i % 4]
		col.a = 0.35 + 0.65 * float(i) / 8.0
		_spinner.draw_circle(c + Vector2(cos(a), sin(a)) * 30.0, 7.0 + i * 0.6, col)


func _process(delta: float) -> void:
	_t += delta
	_spinner.queue_redraw()
	if _closing:
		return
	var tree := get_tree()
	var scene := tree.current_scene
	var ready := scene != null and scene != _scene_before and scene.is_node_ready()
	if not to_menu:
		ready = ready and Game.match_node != null and Game.match_node.is_node_ready()
	if ready:
		_frames += 1
	if _frames > 6 or _t > 25.0:
		_closing = true
		var tw := create_tween()
		tw.tween_property(_root, "modulate:a", 0.0, 0.35)
		tw.tween_callback(queue_free)


func _exit_tree() -> void:
	if _current == self:
		_current = null
