class_name MainMenu
extends Control
## Main menu: live 3D diorama of the room behind a stack of gamepad-navigable screens.
##   Title ("press any button", once per session) -> Home:
##     Quick Play · Custom Match -> setup · Local Multiplayer -> lobby -> setup · Online -> host setup /
##     join / LAN browser · Room Editor · Settings · Credits · Quit (confirm)
## Screens slide in and out; B / Esc goes back one screen. Bottom hint bar follows the last device.

var _world: Node3D
var _cam: Camera3D
var _orbit := 0.0
var _focus := Vector3(7, 2.5, 31)
var _stack: Array[Control] = []
var _layer: Control
var _hints: HintBar
var _logo: Control
var _profile: Control
var _svc: SubViewportContainer
var _busy := false
## Old panel ids (tests): "home", "setup", "settings", "online"
var _panels := {"home": null, "setup": null, "settings": null, "online": null}


func _ready() -> void:
	if " ".join(OS.get_cmdline_user_args()).contains("--server"):
		set_process(false)   # dedicated server: Net starts the match right away, no menu needed
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = UiTheme.theme()
	_build_diorama()
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.04, 0.12, 0.3)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	_layer = Control.new()
	_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_layer)
	_hints = HintBar.make([], 26)
	_hints.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_hints.grow_horizontal = GROW_DIRECTION_BOTH
	_hints.grow_vertical = GROW_DIRECTION_BEGIN
	_hints.offset_bottom = -16
	_hints.offset_top = -16
	add_child(_hints)
	if Settings.title_seen:
		push(_build_home(), false)
	else:
		push(_build_title(), false)


# --- 3D diorama ------------------------------------------------------------------

func _build_diorama() -> void:
	_svc = SubViewportContainer.new()
	_svc.stretch = true
	_svc.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_svc)
	var vp := SubViewport.new()
	Settings.apply_viewport(vp, true)
	# perf: the diorama lives in the root World3D, like the match (own_world_3d stays false).
	# Godot 4.7 leaks 7 reflection-atlas textures every time a scenario that rendered a
	# ReflectionProbe is freed: a private world per menu visit grew VRAM on every visit.
	_svc.add_child(vp)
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
			p.tint_color = Teams.color_of(0)
		_world.add_child(p)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_world.add_child(_cam)
	_cam.current = true
	resized.connect(_fit_diorama)
	get_viewport().size_changed.connect(_fit_diorama)
	_fit_diorama()
	_process(0.0) # place the camera before the first frame


## 3D at physical pixels (see PlayerView._fit).
func _fit_diorama() -> void:
	var k := maxf(get_viewport().get_final_transform().get_scale().x, 0.25) if is_inside_tree() else 1.0
	_svc.scale = Vector2.ONE / k
	_svc.position = Vector2.ZERO
	_svc.size = (size * k).floor()


func _process(delta: float) -> void:
	_orbit += delta * 0.12
	_cam.global_position = Vector3(7.0 + sin(_orbit) * 6.0, 6.5 + sin(_orbit * 0.6) * 1.0, 13.0)
	_cam.look_at(_focus, Vector3.UP)


func _camera_to(focus: Vector3) -> void:
	create_tween().tween_property(self, "_focus", focus, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# --- screen stack ---------------------------------------------------------------------

func top() -> Control:
	return _stack.back() if not _stack.is_empty() else null


func push(screen: Control, animate := true) -> void:
	var prev := top()
	if prev:
		var f := get_viewport().gui_get_focus_owner()
		if f and prev.is_ancestor_of(f):
			prev.set_meta("last_focus", f)   # restored when coming back
		if prev.has_method("on_exit"):
			prev.call("on_exit")
		_slide_out(prev, -1 if animate else 0)
	if "menu" in screen:
		screen.set("menu", self)
	_stack.append(screen)
	_layer.add_child(screen)
	_enter(screen, 1 if animate else 0)


func pop() -> void:
	if _stack.size() <= 1 or _busy:
		return
	var cur: Control = _stack.pop_back()
	if cur.has_method("on_exit"):
		cur.call("on_exit")
	UiTheme.sound("ui_back", -6.0)
	var tw := create_tween()
	tw.tween_property(cur, "modulate:a", 0.0, 0.14)
	tw.parallel().tween_property(cur, "position:x", 70.0, 0.14)
	tw.tween_callback(cur.queue_free)
	var prev := top()
	prev.visible = true
	_enter(prev, -1)


func _enter(screen: Control, dir: int) -> void:
	screen.visible = true
	screen.process_mode = Node.PROCESS_MODE_INHERIT
	if dir != 0:
		screen.modulate.a = 0.0
		screen.position.x = 70.0 * dir
		var tw := create_tween().set_parallel()
		tw.tween_property(screen, "modulate:a", 1.0, 0.2)
		tw.tween_property(screen, "position:x", 0.0, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		screen.modulate.a = 1.0
		screen.position.x = 0.0
	Game.music.on_menu_screen(screen)
	if screen.has_method("on_enter"):
		screen.call("on_enter")
	var h: Array = screen.call("hints") if screen.has_method("hints") else screen.get_meta("hints", [])
	_hints.visible = not h.is_empty()
	_hints.set_hints(h)
	if _logo:
		_logo.visible = screen.name == "Home"
	if _profile:
		_profile.visible = screen.name == "Home"
	_camera_to(Vector3(7, 2.5, 31) if screen.name in ["Home", "Title"] else Vector3(9, 3.2, 33))
	var last: Variant = screen.get_meta("last_focus") if screen.has_meta("last_focus") else null
	if dir < 0 and is_instance_valid(last) and (last as Control).is_inside_tree():
		(last as Control).grab_focus.call_deferred()
	elif screen.has_method("focus_default"):
		screen.call_deferred("focus_default")
	else:
		var f := _first_focusable(screen)
		if f:
			f.grab_focus.call_deferred()


func _slide_out(screen: Control, dir: int) -> void:
	if dir == 0:
		screen.visible = false
		return
	var tw := create_tween()
	tw.tween_property(screen, "modulate:a", 0.0, 0.12)
	tw.parallel().tween_property(screen, "position:x", 70.0 * dir, 0.12)
	tw.tween_callback(func() -> void:
		if screen != top():
			screen.visible = false)


func _first_focusable(n: Node) -> Control:
	for c in n.get_children():
		if c is Control and (c as Control).focus_mode == FOCUS_ALL and (c as Control).is_visible_in_tree():
			return c
		var f := _first_focusable(c)
		if f:
			return f
	return null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _stack.size() > 1:
		var cur := top()
		if cur is SettingsMenu or cur is ControlsHelp:
			return   # they handle Back themselves (unsaved-changes check)
		get_viewport().set_input_as_handled()
		if cur.has_method("back") and cur.call("back"):
			return
		pop()
	elif event.is_action_pressed("ui_cancel") and top() and top().name == "Home":
		get_viewport().set_input_as_handled()
		_confirm_quit()


## Back-compat for older tests: show_panel("home" | "setup" | "settings" | "online").
func show_panel(id: String) -> void:
	while _stack.size() > 1 and top().name != "Home":
		var s: Control = _stack.pop_back()
		s.queue_free()
	if top().name != "Home":
		Settings.title_seen = true
		var t: Control = _stack.pop_back()
		t.queue_free()
		push(_build_home(), false)
	match id:
		"setup": _open_setup(1, "")
		"settings": _open_settings()
		"online": _open_online()
		_: _enter(top(), 0)


func _open_setup(locals: int, host_mode: String) -> void:
	if locals > 1:
		var lobby := LocalLobby.new()
		push(lobby)
		return
	var s := MatchSetupScreen.new()
	s.variant = "host" if host_mode != "" else "solo"
	push(s)
	_panels["setup"] = s


func _open_settings(tab := 0) -> void:
	var s := SettingsMenu.new()
	s.name = "Settings"
	s.start_tab = tab
	s.closed.connect(func() -> void:
		if top() == s:
			_stack.pop_back()
			var prev := top()
			prev.visible = true
			_enter(prev, -1))
	push(s)
	_panels["settings"] = s


func _open_online() -> void:
	var o := OnlineMenu.new()
	o.name = "Online"
	push(o)
	_panels["online"] = o


# --- title -------------------------------------------------------------------------------

func _build_title() -> Control:
	var c := TitleScreen.new()
	c.name = "Title"
	c.done.connect(func() -> void:
		Settings.title_seen = true
		UiTheme.sound("ui_select", -2.0)
		var t: Control = _stack.pop_back()
		var tw := create_tween()
		tw.tween_property(t, "modulate:a", 0.0, 0.25)
		tw.tween_callback(t.queue_free)
		push(_build_home()))
	return c


# --- home ----------------------------------------------------------------------------

func _build_home() -> Control:
	var root := Control.new()
	root.name = "Home"
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	root.mouse_filter = MOUSE_FILTER_IGNORE
	_panels["home"] = root
	# logo (left)
	var logo := VBoxContainer.new()
	logo.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	logo.grow_vertical = GROW_DIRECTION_BOTH
	logo.offset_left = 64
	logo.offset_top = -170
	logo.mouse_filter = MOUSE_FILTER_IGNORE
	root.add_child(logo)
	logo.add_child(ToyLogo.new())
	var sub := UiTheme.label(25, HORIZONTAL_ALIGNMENT_LEFT, 7)
	sub.text = "a tiny soldier · a giant room · every toy is yours"
	logo.add_child(sub)
	_logo = logo
	# profile chip (top right)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.09, 0.22, 0.85), 18, 3, Color(1, 1, 1, 0.3), Vector2(14, 6)))
	chip.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	chip.grow_horizontal = GROW_DIRECTION_BEGIN
	chip.offset_right = -24
	chip.offset_top = 20
	chip.mouse_filter = MOUSE_FILTER_IGNORE
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 10)
	chip.add_child(ch)
	var star := HudIcon.make("star", Teams.color_of(0), 30)
	ch.add_child(star)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", -4)
	ch.add_child(cv)
	var pn := UiTheme.label(21, HORIZONTAL_ALIGNMENT_LEFT, 4)
	pn.text = Settings.player_name
	pn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	cv.add_child(pn)
	var pads := Input.get_connected_joypads().size()
	var pd := UiTheme.label(14, HORIZONTAL_ALIGNMENT_LEFT, 3, true)
	pd.text = tr("%d controller(s) connected") % pads if pads > 0 else tr("Keyboard + mouse")
	pd.add_theme_color_override("font_color", UiTheme.DIM)
	pd.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	cv.add_child(pd)
	root.add_child(chip)
	_profile = chip
	# menu (right)
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mc.add_theme_constant_override("margin_right", 64)
	mc.add_theme_constant_override("margin_top", 60)
	mc.add_theme_constant_override("margin_bottom", 56)
	mc.mouse_filter = MOUSE_FILTER_IGNORE
	root.add_child(mc)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.82))
	pc.size_flags_horizontal = Control.SIZE_SHRINK_END
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mc.add_child(pc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pc.add_child(box)
	var items := [
		["Story", "trophy", UiTheme.TEAL, func() -> void: push(load("res://src/story/ui/story_menu.gd").new())], # story lane: src/story/ui/story_menu.gd
		["Quick Play", "star", UiTheme.YELLOW, _quick_play],
		["Custom Match", "ko", UiTheme.ORANGE, func() -> void: _open_setup(1, "")],
		["Local Multiplayer", "gamepad", UiTheme.GREEN, func() -> void: _open_setup(2, "")],
		["Online", "join", UiTheme.BLUE, _open_online],
		["Room Editor", "toy", UiTheme.PINK, _open_editor],
		["Settings", "clock", UiTheme.LILAC, func() -> void: _open_settings()],
		["Credits", "trophy", UiTheme.TEAL, _open_credits],
		["Quit", "leave", UiTheme.RED, _confirm_quit],
	]
	for it in items:
		var b := MenuButtons.big_button(it[0], it[2], 340, 50, 25)
		b.name = str(it[0]).replace(" ", "")
		b.pressed.connect(it[3])
		var ic := HudIcon.make(it[1], Color(1, 1, 1, 0.95), 26)
		b.add_child(ic)
		ic.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT, PRESET_MODE_KEEP_SIZE, 18)
		ic.position.y -= 4   # centre on the face, not the plastic "thickness" below it
		ic.modulate = Color(0.15, 0.1, 0.22, 0.85) if it[1] in ["star", "trophy"] else Color.WHITE
		box.add_child(b)
	root.set_meta("hints", [HintBar.accept(), HintBar.back("Quit")])
	return root


func _quick_play() -> void:
	var last: Dictionary = Settings.last_setup
	var mode := str(last.get("mode", "tdm"))
	var cfg := {"mode": mode, "map": last.get("room", "bedroom"), "bots": int(last.get("bots", 7)), "bot_skill": float(last.get("skill", 0.45)),
		"locals": [{"name": Settings.player_name, "device": HumanController.DEVICE_ANY, "team": 0 if mode != "ffa" else -1}]}
	var scores: Array = MatchSetupScreen.SCORES.get(mode, [25])
	cfg["score_limit"] = scores[clampi(int(last.get("score_i", 2)), 0, scores.size() - 1)]
	cfg["time_limit"] = float(last.get("time", 600.0))
	Game.start_match(cfg)


func _open_editor() -> void:
	if ResourceLoader.exists("res://src/editor/room_editor.tscn"):
		get_tree().change_scene_to_file("res://src/editor/room_editor.tscn")


func _open_credits() -> void:
	var c := CreditsScreen.new()
	c.name = "Credits"
	c.jukebox_requested.connect(_open_jukebox)
	push(c)


func _open_jukebox() -> void:
	if top() is JukeboxScreen:
		return
	push(JukeboxScreen.new())


func _confirm_quit() -> void:
	var d := ToyDialog.ask(self, "Quit the game?", "The toys will wait for you.", ["Quit", "Stay"], [UiTheme.RED, UiTheme.GREEN], 1)
	d.chosen.connect(func(i: int) -> void:
		if i == 0:
			get_tree().quit())


# =====================================================================================================
## Bouncy two-line logo (one label per letter).
class ToyLogo extends VBoxContainer:
	var _letters: Array[Label] = []
	var _t := 0.0

	func _ready() -> void:
		add_theme_constant_override("separation", -34)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cols := [UiTheme.YELLOW, UiTheme.ORANGE, UiTheme.PINK, UiTheme.BLUE, UiTheme.GREEN, UiTheme.TEAL]
		var i := 0
		for word in ["TOYBOX", "TAKEOVER"]:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 0)
			add_child(hb)
			for ch in word:
				var l := UiTheme.label(106, HORIZONTAL_ALIGNMENT_CENTER, 20)
				l.text = ch
				l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				l.add_theme_color_override("font_color", cols[i % cols.size()] if word == "TAKEOVER" else UiTheme.YELLOW)
				l.add_theme_constant_override("shadow_offset_y", 8)
				l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
				hb.add_child(l)
				_letters.append(l)
				i += 1

	func _process(delta: float) -> void:
		_t += delta
		for i in _letters.size():
			var l := _letters[i]
			l.pivot_offset = l.size * Vector2(0.5, 1.0)
			l.position.y = sin(_t * 2.2 + i * 0.55) * 4.0
			l.rotation = sin(_t * 1.7 + i * 0.8) * 0.03


# =====================================================================================================
## "Press any button" title card.
class TitleScreen extends Control:
	signal done
	var _t := 0.0
	var _press: Control
	var _fired := false

	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_STOP
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		cc.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(cc)
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 26)
		vb.mouse_filter = MOUSE_FILTER_IGNORE
		cc.add_child(vb)
		var logo := ToyLogo.new()
		logo.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_child(logo)
		for hb in logo.get_children():
			(hb as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
		var sub := UiTheme.label(26, HORIZONTAL_ALIGNMENT_CENTER, 7)
		sub.text = "a tiny soldier · a giant room · every toy is yours"
		vb.add_child(sub)
		var press := HBoxContainer.new()
		press.alignment = BoxContainer.ALIGNMENT_CENTER
		press.add_theme_constant_override("separation", 12)
		var pl := UiTheme.label(32, HORIZONTAL_ALIGNMENT_CENTER, 8)
		pl.text = "PRESS ANY BUTTON"
		press.add_child(pl)
		vb.add_child(press)
		_press = press
		var ver := UiTheme.label(15, HORIZONTAL_ALIGNMENT_RIGHT, 4, true)
		ver.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
		ver.grow_horizontal = GROW_DIRECTION_BEGIN
		ver.grow_vertical = GROW_DIRECTION_BEGIN
		ver.offset_right = -18
		ver.offset_bottom = -12
		ver.text = "v0.9 · %s" % tr("made with Godot Engine")
		ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		ver.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		add_child(ver)

	func hints() -> Array:
		return []

	func focus_default() -> void:
		var f := get_viewport().gui_get_focus_owner()
		if f:
			f.release_focus()

	func _process(delta: float) -> void:
		_t += delta
		_press.modulate.a = 0.55 + 0.45 * sin(_t * 4.0)

	func _input(event: InputEvent) -> void:
		if _fired or _t < 0.4:
			return
		var go := (event is InputEventKey and (event as InputEventKey).pressed) or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed) \
			or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed)
		if go:
			_fired = true
			get_viewport().set_input_as_handled()
			done.emit()


# =====================================================================================================
## Credits (from docs/CREDITS.md), slowly scrolling; up/down to scroll by hand.
class CreditsScreen extends Control:
	signal jukebox_requested
	var _scroll: ScrollContainer
	var _auto := 0.0

	const SECTIONS := [
		["TOYBOX TAKEOVER", ["An original toy-possession shooter.", "Game design, code, procedural toys and props, effects, shaders and synthesized sound effects were made for this project."]],
		["Textures", ["Floor, fabric, fleece, oak and plaster textures: Poly Haven (polyhaven.com), CC0", "laminate_floor_02 · knitted_fleece · fabric_pattern_05 · oak_veneer_01 · painted_plaster_wall · denim_fabric"]],
		["Sound", ["Impact, footstep and interface sounds, announcer voice: Kenney (kenney.nl), CC0", "Impact Sounds · Interface Sounds · Voiceover Pack: Fighter", "Toy weapons, engines and explosions: synthesized for this project"]],
		["Music", ["Original adaptive soundtrack: menu, lobby and credits themes, a calm and a battle version of two sets per room, night sets, final-minute cues, results loops and stingers", "Composed for this project with ACE-Step 1.5 (generated locally), edited into seamless loops", "Listen to every track in the Music Jukebox"]],
		["Fonts", ["Lilita One and Fredoka (Google Fonts), SIL Open Font License 1.1"]],
		["Art", ["Posters, crayon drawings, play-mat, stickers and book covers: drawn procedurally for this project"]],
		["Engine", ["Godot Engine 4.7 (godotengine.org), MIT licence", "Jolt Physics, MIT licence"]],
		["Thanks for playing!", ["Now go take over some toys."]],
	]

	func _ready() -> void:
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		mouse_filter = MOUSE_FILTER_IGNORE
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		for side in ["left", "right"]:
			margin.add_theme_constant_override("margin_" + side, 180)
		margin.add_theme_constant_override("margin_top", 30)
		margin.add_theme_constant_override("margin_bottom", 64)
		margin.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(margin)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.92))
		margin.add_child(pc)
		_scroll = ScrollContainer.new()
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_scroll.focus_mode = Control.FOCUS_ALL
		pc.add_child(_scroll)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 10)
		_scroll.add_child(vb)
		var top := Control.new()
		top.custom_minimum_size.y = 200
		vb.add_child(top)
		var cols := [UiTheme.YELLOW, UiTheme.TEAL, UiTheme.PINK, UiTheme.BLUE, UiTheme.GREEN, UiTheme.ORANGE, UiTheme.LILAC, UiTheme.YELLOW]
		var i := 0
		for s in SECTIONS:
			var h := UiTheme.label(46 if i == 0 else 30, HORIZONTAL_ALIGNMENT_CENTER, 8)
			h.text = s[0]
			h.add_theme_color_override("font_color", cols[i])
			vb.add_child(h)
			for line in s[1]:
				var l := UiTheme.para(19, UiTheme.CREAM)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				l.text = line
				vb.add_child(l)
			var sp := Control.new()
			sp.custom_minimum_size.y = 26
			vb.add_child(sp)
			i += 1
		var bottom := Control.new()
		bottom.custom_minimum_size.y = 300
		vb.add_child(bottom)
		var jb := MenuButtons.small_button("Music Jukebox", UiTheme.TEAL, 220)
		jb.name = "JukeboxButton"
		jb.focus_mode = Control.FOCUS_NONE   # the scroll keeps the focus; pads use the hint button
		jb.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
		jb.grow_horizontal = GROW_DIRECTION_BEGIN
		jb.offset_right = -196
		jb.offset_top = 40
		jb.pressed.connect(func() -> void: jukebox_requested.emit())
		add_child(jb)

	func hints() -> Array:
		return [[["k:%d" % KEY_UP, "k:%d" % KEY_DOWN], ["dpad:ud"], "Scroll"], HintBar.extra(KEY_J, JOY_BUTTON_Y, "Music Jukebox"), HintBar.back()]

	func _unhandled_input(event: InputEvent) -> void:
		if not is_visible_in_tree():
			return
		if (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_J) 				or (event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y):
			get_viewport().set_input_as_handled()
			jukebox_requested.emit()

	func focus_default() -> void:
		_scroll.grab_focus()

	func _process(delta: float) -> void:
		var manual := Input.get_axis("ui_up", "ui_down")
		if absf(manual) > 0.2:
			_auto = float(_scroll.scroll_vertical) + manual * 600.0 * delta
		else:
			_auto += 32.0 * delta
		var maxv := _scroll.get_v_scroll_bar().max_value - _scroll.size.y
		if _auto > maxv + 40.0:
			_auto = 0.0
		_scroll.scroll_vertical = int(clampf(_auto, 0.0, maxf(maxv, 0.0)))
