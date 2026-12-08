extends Control
## Main menu: live 3D diorama of the room behind gamepad-navigable panels.
## Panels: home, setup (match options), settings. Online + room editor panels plug in here too.

const MODES := ["Team Battle", "Free-for-all", "Capture the Flag", "King of the Toybox", "Toy Takeover"]
const MODE_IDS := ["tdm", "ffa", "ctf", "koth", "takeover"]
const MODE_DESC := {
	"tdm": "Green vs Orange. Every knock-out scores for your team.",
	"ffa": "Everyone for themselves. First to the score limit wins.",
	"ctf": "Steal the enemy flag on foot and bring it to your base.",
	"koth": "Hold the glowing toybox zone to score points.",
	"takeover": "Your team scores for every toy it controls. Grab them all!",
}

var _world: Node3D
var _cam: Camera3D
var _orbit := 0.0
var _panels := {}
var _setup_rows := {}
var _desc: Label
var _local_players := 1
var _host_mode := ""      ## "" offline, "host" when starting a hosted game from the setup panel
var _set_rows := {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(PRESET_FULL_RECT)
	_build_diorama()
	Game.play_music("res://assets/audio/music/toybox_menu_theme.ogg")
	var shade := ColorRect.new()
	shade.set_anchors_preset(PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.04, 0.12, 0.28)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	_build_home()
	_build_setup()
	_build_settings()
	if has_method("_build_online"):
		call("_build_online")
	show_panel("home")


# --- 3D diorama ------------------------------------------------------------------

func _build_diorama() -> void:
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_preset(PRESET_FULL_RECT)
	svc.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(svc)
	var vp := SubViewport.new()
	vp.msaa_3d = Viewport.MSAA_2X
	# perf: the diorama lives in the root World3D, like the match (own_world_3d stays false).
	# Godot 4.7 leaks 7 reflection-atlas textures every time a scenario that rendered a
	# ReflectionProbe is freed: a private world per menu visit grew VRAM on every visit.
	svc.add_child(vp)
	_world = Node3D.new()
	vp.add_child(_world)
	var info := MapBuilder.build(MapLibrary.get_map("bedroom"), _world)
	for pr in info.get("props", []):
		(pr as PhysicsProp).freeze = true # a still life: the toy line-up must not knock the castle over
	var line := [["trooper", Vector3(6, 0.2, 23), 10.0], ["tank", Vector3(-1, 0.2, 30), -25.0], ["doll", Vector3(13, 0.2, 29), 20.0],
		["teddy", Vector3(4, 0.2, 36), -5.0], ["robot", Vector3(10.5, 0.2, 36), 15.0], ["racer", Vector3(18, 0.2, 33), 40.0], ["plane", Vector3(-4, 0.2, 39), -40.0],
		["knight", Vector3(1.5, 0.2, 30.5), 15.0], ["monkey", Vector3(9.0, 0.2, 29.0), -10.0], ["dino", Vector3(-6.5, 0.2, 34.0), 40.0],
		["ninja", Vector3(16.5, 0.2, 38.0), -30.0], ["pirate", Vector3(20.5, 0.2, 31.5), -35.0]]
	for e in line:
		var p: Pawn = Trooper.new() if e[0] == "trooper" else ToyRegistry.create(e[0])
		if p == null:
			continue
		p.position = e[1]
		p.rotation.y = deg_to_rad(e[2])
		if e[0] == "trooper":
			p.tint_color = Teams.TEAM_COLORS[0]
		_world.add_child(p)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_world.add_child(_cam)
	_cam.current = true
	_process(0.0) # place the camera before the first frame


func _process(delta: float) -> void:
	_orbit += delta * 0.12
	var c := Vector3(7, 2.5, 31)
	_cam.global_position = Vector3(7.0 + sin(_orbit) * 6.0, 6.5 + sin(_orbit * 0.6) * 1.0, 13.0)
	_cam.look_at(c, Vector3.UP)


# --- panel helpers -----------------------------------------------------------------

func _panel(id: String, width := 760.0, right := false) -> VBoxContainer:
	var center: Container
	if right:
		var mc := MarginContainer.new()
		mc.add_theme_constant_override("margin_right", 70)
		center = mc
	else:
		center = CenterContainer.new() # (created only when used: it used to leak one orphan per menu)
	center.set_anchors_preset(PRESET_FULL_RECT)
	center.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(center)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.1, 0.24, 0.78)
	sb.set_corner_radius_all(28)
	sb.set_border_width_all(4)
	sb.border_color = Color(1, 1, 1, 0.25)
	sb.content_margin_left = 40
	sb.content_margin_right = 40
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 18
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size.x = width
	if right:
		pc.size_flags_horizontal = Control.SIZE_SHRINK_END
		pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.add_child(pc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	pc.add_child(box)
	_panels[id] = center
	return box


func show_panel(id: String) -> void:
	for k in _panels:
		(_panels[k] as Control).visible = k == id or (k == "logo" and id == "home")
	# focus the first focusable control (gamepad)
	var first := _first_focusable(_panels[id])
	if first:
		first.grab_focus.call_deferred()


func _first_focusable(n: Node) -> Control:
	for c in n.get_children():
		if c is Control and (c as Control).focus_mode == FOCUS_ALL and (c as Control).visible:
			return c
		var f := _first_focusable(c)
		if f:
			return f
	return null


func _title(box: VBoxContainer, text: String, size := 64) -> void:
	var t := Hud.make_label(size, HORIZONTAL_ALIGNMENT_CENTER, 12)
	t.text = text
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	box.add_child(t)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not (_panels["home"] as Control).visible:
		show_panel("home")
		get_viewport().set_input_as_handled()


# --- home ----------------------------------------------------------------------------

func _build_home() -> void:
	var logo := VBoxContainer.new()
	logo.set_anchors_preset(PRESET_CENTER_LEFT)
	logo.position = Vector2(70, -150)
	logo.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(logo)
	var t1 := Hud.make_label(104, HORIZONTAL_ALIGNMENT_LEFT, 18)
	t1.text = "TOYBOX\nTAKEOVER"
	t1.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	t1.add_theme_constant_override("line_spacing", -24)
	logo.add_child(t1)
	var sub := Hud.make_label(26, HORIZONTAL_ALIGNMENT_LEFT, 7)
	sub.text = "a tiny soldier · a giant room · every toy is yours"
	logo.add_child(sub)
	_panels["logo"] = logo
	var box := _panel("home", 420, true)
	var play := MenuButtons.big_button("Play vs Bots")
	play.pressed.connect(func() -> void: _open_setup(1, ""))
	box.add_child(play)
	var local := MenuButtons.big_button("Local Multiplayer", Color(0.45, 0.85, 0.4))
	local.pressed.connect(func() -> void: _open_setup(maxi(2, mini(4, Input.get_connected_joypads().size() + 1)), ""))
	box.add_child(local)
	var online := MenuButtons.big_button("Online", Color(0.4, 0.75, 1.0))
	online.pressed.connect(func() -> void:
		if _panels.has("online"):
			show_panel("online"))
	box.add_child(online)
	var editor := MenuButtons.big_button("Room Editor", Color(0.95, 0.6, 0.85))
	editor.pressed.connect(func() -> void:
		if ResourceLoader.exists("res://src/editor/room_editor.tscn"):
			get_tree().change_scene_to_file("res://src/editor/room_editor.tscn"))
	box.add_child(editor)
	var settings := MenuButtons.big_button("Settings", Color(0.8, 0.8, 0.85))
	settings.pressed.connect(func() -> void: show_panel("settings"))
	box.add_child(settings)
	var quit := MenuButtons.big_button("Quit", Color(0.95, 0.45, 0.45))
	quit.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit)


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


# --- match setup ------------------------------------------------------------------------

func _build_setup() -> void:
	var box := _panel("setup", 820)
	_title(box, "MATCH SETUP", 42)
	var rooms: Array = MapLibrary.BUILTIN.duplicate()
	var room_names: Array = ["Kid's Bedroom"]
	for f in MapLibrary.saved_rooms():
		rooms.append(f)
		room_names.append(f.capitalize())
	var rows := {
		"mode": Selector.make("Mode", MODES, MODE_IDS, 0),
		"room": Selector.make("Room", room_names, rooms, 0),
		"locals": Selector.make("Local players", ["1", "2", "3", "4"], [1, 2, 3, 4], 0),
		"bots": Selector.make("Bots", range(0, 16).map(func(i: int) -> String: return str(i)), range(0, 16), 7),
		"skill": Selector.make("Bot skill", ["Rookie", "Soldier", "Veteran", "General"], [0.2, 0.45, 0.7, 0.95], 1),
		"score": Selector.make("Score limit", ["Short", "Normal", "Long"], [0.5, 1.0, 2.0], 1),
		"time": Selector.make("Time limit", ["5 min", "10 min", "15 min", "20 min"], [300.0, 600.0, 900.0, 1200.0], 1),
		"ff": Selector.make("Friendly fire", ["Off", "On"], [false, true], 0),
	}
	for k in rows:
		box.add_child(rows[k])
	_setup_rows = rows
	(rows["mode"] as Selector).changed.connect(func(_i: int) -> void: _update_desc())
	_desc = Hud.make_label(20, HORIZONTAL_ALIGNMENT_CENTER, 4)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(700, 56)
	box.add_child(_desc)
	var devices := Hud.make_label(18, HORIZONTAL_ALIGNMENT_CENTER, 4)
	devices.name = "Devices"
	devices.modulate = Color(1, 1, 1, 0.8)
	box.add_child(devices)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 20)
	box.add_child(hb)
	var start := MenuButtons.big_button("START!", Color(0.45, 0.85, 0.4), 300)
	start.pressed.connect(_start)
	hb.add_child(start)
	var back := MenuButtons.big_button("Back", Color(0.8, 0.8, 0.85), 200)
	back.pressed.connect(func() -> void: show_panel("home"))
	hb.add_child(back)
	(rows["locals"] as Selector).changed.connect(func(_i: int) -> void: _update_desc())
	_update_desc()


func _open_setup(locals: int, host_mode: String) -> void:
	_host_mode = host_mode
	(_setup_rows["locals"] as Selector).set_index(locals - 1)
	(_setup_rows["locals"] as Selector).visible = host_mode == ""
	_update_desc()
	show_panel("setup")


func _update_desc() -> void:
	var mode: String = (_setup_rows["mode"] as Selector).value()
	_desc.text = MODE_DESC.get(mode, "")
	var n: int = (_setup_rows["locals"] as Selector).value()
	var pads := Input.get_connected_joypads().size()
	var lines: Array[String] = []
	for i in n:
		lines.append("P%d: %s" % [i + 1, _device_label(i, n, pads)])
	var lbl := (_panels["setup"] as Node).find_child("Devices", true, false) as Label
	if lbl:
		lbl.text = "   ·   ".join(lines) + ("" if pads >= n - 1 else "   (connect more controllers!)")


## Player 1 alone uses keyboard+mouse AND any controller. With several players,
## P1 = keyboard+mouse, P2.. = controllers in connection order.
static func device_for(i: int, n: int) -> int:
	if n == 1:
		return HumanController.DEVICE_ANY
	if i == 0:
		return -1
	var pads := Input.get_connected_joypads()
	return pads[i - 1] if i - 1 < pads.size() else i - 1


func _device_label(i: int, n: int, _pads: int) -> String:
	var d := device_for(i, n)
	if d == HumanController.DEVICE_ANY:
		return "keyboard/mouse or controller"
	if d < 0:
		return "keyboard + mouse"
	return Input.get_joy_name(d) if Input.get_joy_name(d) != "" else "controller %d" % (d + 1)


func _start() -> void:
	var r := _setup_rows
	var mode: String = (r["mode"] as Selector).value()
	var base_score := {"tdm": 25, "ffa": 15, "ctf": 3, "koth": 100, "takeover": 60}
	var n: int = (r["locals"] as Selector).value() if _host_mode == "" else 1
	var locals: Array = []
	for i in n:
		var team := (i % 2) if mode != "ffa" else -1
		locals.append({"name": Settings.player_name if i == 0 else "Player %d" % (i + 1), "device": device_for(i, n), "team": team})
	var cfg := {
		"mode": mode,
		"map": (r["room"] as Selector).value(),
		"bots": (r["bots"] as Selector).value(),
		"bot_skill": (r["skill"] as Selector).value(),
		"score_limit": maxi(1, int(round(base_score[mode] * float((r["score"] as Selector).value())))),
		"time_limit": (r["time"] as Selector).value(),
		"friendly_fire": (r["ff"] as Selector).value(),
		"locals": locals,
	}
	if _host_mode != "" and has_method("_start_hosted"):
		call("_start_hosted", cfg)
		return
	Game.start_match(cfg)


# --- settings ------------------------------------------------------------------------------

func _build_settings() -> void:
	var box := _panel("settings", 820)
	_title(box, "SETTINGS", 42)
	var pct := func(v: float) -> int: return int(round(v * 10.0))
	var tenths: Array = range(0, 11).map(func(i: int) -> String: return "%d%%" % (i * 10))
	var tenth_vals: Array = range(0, 11).map(func(i: int) -> float: return i / 10.0)
	_set_rows = {
		"quality": Selector.make("Graphics", ["Low (Switch-like)", "Medium", "High"], [0, 1, 2], Settings.quality),
		"fullscreen": Selector.make("Fullscreen", ["Off", "On"], [false, true], 1 if Settings.fullscreen else 0),
		"master": Selector.make("Master volume", tenths, tenth_vals, pct.call(Settings.master_volume)),
		"music": Selector.make("Music volume", tenths, tenth_vals, pct.call(Settings.music_volume)),
		"sfx": Selector.make("Effects volume", tenths, tenth_vals, pct.call(Settings.sfx_volume)),
		"mouse": Selector.make("Mouse speed", ["1", "2", "3", "4", "5", "6", "7", "8"], [0.001, 0.0015, 0.002, 0.0026, 0.0032, 0.004, 0.005, 0.0065], 2),
		"pad": Selector.make("Stick speed", ["1", "2", "3", "4", "5", "6", "7", "8"], [2.0, 2.5, 3.0, 3.4, 3.9, 4.5, 5.2, 6.0], 3),
		"invert": Selector.make("Invert look Y", ["Off", "On"], [false, true], 1 if Settings.invert_y else 0),
	}
	for k in _set_rows:
		box.add_child(_set_rows[k])
		(_set_rows[k] as Selector).changed.connect(func(_i: int) -> void: _apply_settings())
	var back := MenuButtons.big_button("Back", Color(0.8, 0.8, 0.85), 260)
	back.pressed.connect(func() -> void: show_panel("home"))
	box.add_child(back)


func _apply_settings() -> void:
	var r := _set_rows
	Settings.quality = (r["quality"] as Selector).value()
	Settings.fullscreen = (r["fullscreen"] as Selector).value()
	Settings.master_volume = (r["master"] as Selector).value()
	Settings.music_volume = (r["music"] as Selector).value()
	Settings.sfx_volume = (r["sfx"] as Selector).value()
	Settings.mouse_sensitivity = (r["mouse"] as Selector).value()
	Settings.pad_look_speed = (r["pad"] as Selector).value()
	Settings.invert_y = (r["invert"] as Selector).value()
	Settings.apply_audio()
	Settings.apply_window()
	Settings.save_settings()

# --- online -------------------------------------------------------------------------------

var _ip_edit: LineEdit
var _name_edit: LineEdit
var _net_status: Label


func _build_online() -> void:
	var box := _panel("online", 760)
	_title(box, "ONLINE", 42)
	var name_row := HBoxContainer.new()
	var nl := Hud.make_label(23)
	nl.text = "Your name"
	nl.custom_minimum_size.x = 220
	name_row.add_child(nl)
	_name_edit = _line_edit(Settings.player_name)
	_name_edit.text_changed.connect(func(s: String) -> void:
		Settings.player_name = s.strip_edges().substr(0, 20)
		Settings.save_settings())
	name_row.add_child(_name_edit)
	box.add_child(name_row)
	var host := MenuButtons.big_button("Host a Game", Color(0.45, 0.85, 0.4), 420)
	host.pressed.connect(func() -> void: _open_setup(1, "host"))
	box.add_child(host)
	var info := Hud.make_label(18, HORIZONTAL_ALIGNMENT_CENTER, 4)
	var addrs := Net.local_addresses()
	info.text = "Friends join with: %s   (port %d)" % [", ".join(addrs) if not addrs.is_empty() else "your IP", Net.DEFAULT_PORT]
	info.modulate = Color(1, 1, 1, 0.8)
	box.add_child(info)
	box.add_child(_spacer(8))
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 12)
	_ip_edit = _line_edit("127.0.0.1")
	_ip_edit.placeholder_text = "host IP address"
	join_row.add_child(_ip_edit)
	var join := MenuButtons.big_button("Join", Color(0.4, 0.75, 1.0), 200)
	join.pressed.connect(func() -> void:
		var ip := _ip_edit.text.strip_edges()
		Net.join(ip if ip != "" else "127.0.0.1"))
	join_row.add_child(join)
	box.add_child(join_row)
	_net_status = Hud.make_label(20, HORIZONTAL_ALIGNMENT_CENTER, 4)
	_net_status.add_theme_color_override("font_color", UiTheme.ACCENT)
	box.add_child(_net_status)
	Net.status.connect(func(s: String) -> void:
		if is_instance_valid(_net_status):
			_net_status.text = s)
	if Net.last_error != "":
		_net_status.text = Net.last_error
	var back := MenuButtons.big_button("Back", Color(0.8, 0.8, 0.85), 260)
	back.pressed.connect(func() -> void: show_panel("home"))
	box.add_child(back)


func _line_edit(text: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.custom_minimum_size = Vector2(380, 48)
	e.add_theme_font_size_override("font_size", 24)
	var f := UiTheme.font()
	if f:
		e.add_theme_font_override("font", f)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.15)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 14
	e.add_theme_stylebox_override("normal", sb)
	var sbf: StyleBoxFlat = sb.duplicate()
	sbf.set_border_width_all(3)
	sbf.border_color = Color(1.0, 0.85, 0.3)
	e.add_theme_stylebox_override("focus", sbf)
	return e


func _start_hosted(cfg: Dictionary) -> void:
	if not Net.host(cfg):
		show_panel("online")
