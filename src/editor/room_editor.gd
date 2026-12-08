extends Node3D
## Room editor: customize a room before playing or hosting it.
##
## Mouse:   left-click place / pick up / drop · right-drag orbit · wheel zoom · middle-drag pan
## Keys:    WASD pan · Q/E rotate · Delete/X remove · Tab next item · Esc menu
## Gamepad: left stick cursor · right stick orbit · LT/RT zoom · A place/pick/drop · X remove
##          LB/RB rotate · Y next item · Start menu
## Rooms are saved as JSON in user://rooms/ and appear in Match Setup and when hosting.

const WALLPAPERS := [
	["Sky Stripes", "#9ecbee", "#b3dbf5"], ["Bubblegum", "#f4b6c8", "#f9cad8"], ["Mint", "#b8e6c9", "#cdeedb"],
	["Lemon", "#f5e6a3", "#f9eebf"], ["Lavender", "#cfc0ee", "#ddd2f4"], ["Peach", "#f7c9a8", "#fad8c0"],
]
const PALETTE := [
	["Furniture", ["bed", "desk", "chair", "bookshelf", "toy_chest", "rug", "lamp", "cup"]],
	["Obstacles", ["block", "book", "book_stack", "ramp", "track", "ball", "pencil", "castle"]],
	["Knick-knacks", ["crayon", "crayon_box", "piggy", "trophy", "plant"]],
	["Toys", ["toy:tank", "toy:plane", "toy:racer", "toy:doll", "toy:teddy", "toy:robot", "toy:knight", "toy:dino", "toy:monkey", "toy:ninja", "toy:pirate"]],
	["Teams", ["spawn:0", "spawn:1", "flag:0", "flag:1", "hill"]],
	["House", ["sofa", "armchair", "coffee_table", "tv_stand", "fireplace", "piano", "counter", "fridge", "kitchen_table",
		"bathtub", "toilet", "vanity", "board_ramp", "drape", "tp_stack", "duck", "cereal_stack", "brick_tower"]],
]
const GRID := 1.0

var data := {}
var room_name := "my_room"
var _items: Array[Node3D] = []       ## one node per entry; meta: list, entry
var _content: Node3D
var _shell: Node3D
var _cam: Camera3D
var _cam_target := Vector3(0, 0, 4)
var _cam_yaw := 0.6
var _cam_pitch := -0.85
var _cam_dist := 120.0
var _cursor: Node3D
var _cursor_pos := Vector3.ZERO
var _rot := 0.0
var _palette_flat: Array[String] = []
var _sel := 0
var _held: Node3D = null              ## item being moved
var _ui: Control
var _status: Label
var _item_label: Label
var _palette_buttons := {}
var _menu: Control
var _name_edit: LineEdit
var _wall_idx := 0
var _mouse_mode := true
var _palette_scroll: ScrollContainer
var _builtin_idx := 0


func _ready() -> void:
	Game.play_music("res://assets/audio/music/toybox_menu_theme.ogg")
	for cat in PALETTE:
		for t in cat[1]:
			_palette_flat.append(t)
	data = MapLibrary.bedroom()
	data["name"] = "My Room"
	_content = Node3D.new()
	add_child(_content)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 1000.0
	add_child(_cam)
	_cam.current = true
	_cursor = _make_cursor()
	add_child(_cursor)
	_build_ui()
	_rebuild_all()
	_status_text("Welcome! Pick an item on the left, then click in the room to place it.")


# --- building ------------------------------------------------------------------------

func _rebuild_all() -> void:
	for c in _content.get_children():
		c.queue_free()
	_items.clear()
	_shell = Node3D.new()
	_content.add_child(_shell)
	var room: Dictionary = data.get("room", {})
	var size := MapBuilder.v3(room.get("size", [144, 92, 112]))
	MapBuilder._room(room, size, _shell)
	_tag_walls(size)
	MapBuilder._lighting(room, size, _shell)
	for c in _shell.get_children():
		if c is WorldEnvironment:
			var env: Environment = (c as WorldEnvironment).environment
			env.volumetric_fog_enabled = false # haze looks wrong from the editor's high camera
			env.tonemap_exposure = 0.95
	for list in ["props", "toys", "spawns", "flags"]:
		for e in data.get(list, []):
			_spawn_item(list, e)
	if data.has("hill") and not (data.hill as Dictionary).is_empty():
		_spawn_item("hill", data.hill)


func _spawn_item(list: String, e: Dictionary) -> Node3D:
	var n: Node3D
	match list:
		"props":
			n = PropCatalog.build(str(e.get("type")), e.get("params", {}), null, true)
		"toys":
			var toy := ToyRegistry.create(str(e.get("type")))
			toy.process_mode = Node.PROCESS_MODE_DISABLED
			n = toy
		"spawns":
			var tr := Trooper.new()
			tr.tint_color = Teams.color_of(int(e.get("team", 0))) if int(e.get("team", 0)) >= 0 else Color(0.9, 0.9, 0.9)
			tr.process_mode = Node.PROCESS_MODE_DISABLED
			n = tr
		"flags":
			n = ModeCTF._make_flag_node(int(e.get("team", 0)))
		"hill":
			n = Node3D.new()
			var r := float(e.get("radius", 10.0))
			var ring := MeshGen.torus(r - 0.5, r, Mats.emissive(Color(1.0, 0.85, 0.3), 2.0), Vector3(0, 0.3, 0), n)
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var zone := MeshGen.cylinder(r, 6.0, Mats.fx(Color(1, 0.9, 0.4, 0.15)), Vector3(0, 3, 0), n, -1.0, 40)
			zone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.position = MapBuilder.v3(e.get("pos"))
	n.rotation.y = deg_to_rad(float(e.get("rot", 0.0)))
	n.set_meta("list", list)
	n.set_meta("entry", e)
	_content.add_child(n)
	_items.append(n)
	return n


## Dollhouse cutaway: remember which wall each shell piece belongs to (hidden when it faces the camera).
var _walls := []   ## [node, dir: Vector3, extent: float]


func _tag_walls(size: Vector3) -> void:
	_walls.clear()
	var room_root: Node = _shell.get_child(0) if _shell.get_child_count() > 0 else _shell
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	for c in room_root.get_children():
		if not (c is Node3D):
			continue
		var p := (c as Node3D).position
		var dir := Vector3.ZERO
		if p.y > size.y - 1.0:
			dir = Vector3.UP
		elif p.z > hd - 6.0:
			dir = Vector3.BACK
		elif p.z < -hd + 6.0:
			dir = Vector3.FORWARD
		elif p.x > hw - 6.0:
			dir = Vector3.RIGHT
		elif p.x < -hw + 6.0:
			dir = Vector3.LEFT
		if dir != Vector3.ZERO:
			_walls.append([c, dir, absf(Vector3(hw, size.y, hd).dot(dir))])


func _update_cutaway() -> void:
	var cp := _cam.global_position
	for w in _walls:
		var n: Node3D = w[0]
		if not is_instance_valid(n):
			continue
		var d: Vector3 = w[1]
		n.visible = d != Vector3.UP and cp.dot(d) < float(w[2]) * 0.6


func _make_cursor() -> Node3D:
	var c := Node3D.new()
	var ring := MeshGen.torus(1.6, 2.0, Mats.emissive(Color(1.0, 0.85, 0.3), 2.5), Vector3(0, 0.2, 0), c)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var arrow := MeshGen.cylinder(0.6, 1.6, Mats.emissive(Color(1.0, 0.85, 0.3), 2.5), Vector3(0, 0.25, -2.6), c, 0.0, 3)
	arrow.rotation.x = -PI * 0.5
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c


# --- UI --------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = UiTheme.theme()   # UI styling (toy box look)
	layer.add_child(_ui)
	# palette (left)
	var pc := PanelContainer.new()
	pc.position = Vector2(12, 12)
	pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.09, 0.24, 0.88), 20, 3, Color(1, 1, 1, 0.2), Vector2(12, 8)))
	_ui.add_child(pc)
	# scrolls when the palette is taller than the window (House category)
	_palette_scroll = ScrollContainer.new()
	_palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_palette_scroll.custom_minimum_size = Vector2(360, maxf(get_viewport().get_visible_rect().size.y - 60.0, 300.0))
	pc.add_child(_palette_scroll)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	_palette_scroll.add_child(vb)
	for cat in PALETTE:
		var h := Hud.make_label(17, HORIZONTAL_ALIGNMENT_LEFT, 4)
		h.text = cat[0]
		h.add_theme_color_override("font_color", UiTheme.ACCENT)
		vb.add_child(h)
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		vb.add_child(grid)
		for t in cat[1]:
			var b := Button.new()
			b.text = _item_name(t)
			b.custom_minimum_size = Vector2(112, 28)
			b.focus_mode = Control.FOCUS_NONE
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.clip_text = true
			UiTheme.style_button(b, UiTheme.LILAC, 14, UiTheme.CREAM)
			for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
				var on: bool = st in ["pressed", "hover_pressed"]
				b.add_theme_stylebox_override(st, UiTheme.box(UiTheme.YELLOW if on else Color(1, 1, 1, 0.1 if st == "normal" else 0.2), 10, 0, Color.WHITE, Vector2(6, 2)))
			b.add_theme_color_override("font_pressed_color", UiTheme.INK)
			b.add_theme_color_override("font_hover_pressed_color", UiTheme.INK)
			b.toggle_mode = true
			var idx := _palette_flat.find(t)
			b.pressed.connect(func() -> void: _select_palette(idx))
			grid.add_child(b)
			_palette_buttons[idx] = b
	# top bar (right)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.position = Vector2(-12, 12)
	bar.add_theme_constant_override("separation", 8)
	_ui.add_child(bar)
	for spec in [["Wallpaper", _cycle_wallpaper], ["Save", _save], ["Test Play", _test_play], ["Clear", _clear], ["Menu", _toggle_menu]]:
		var b := MenuButtons.big_button(spec[0], Color(1.0, 0.78, 0.2) if spec[0] != "Test Play" else Color(0.45, 0.85, 0.4), 120)
		b.custom_minimum_size = Vector2(120, 44)
		b.add_theme_font_size_override("font_size", 20)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(spec[1])
		bar.add_child(b)
	_item_label = Hud.make_label(24, HORIZONTAL_ALIGNMENT_CENTER, 6)
	_item_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_item_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_item_label.position.y = 66
	_item_label.add_theme_color_override("font_color", UiTheme.ACCENT)
	_ui.add_child(_item_label)
	_status = Hud.make_label(19, HORIZONTAL_ALIGNMENT_CENTER, 5)
	_status.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_status.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status.position.y = -14
	_ui.add_child(_status)
	var help := Hud.make_label(15, HORIZONTAL_ALIGNMENT_RIGHT, 4)
	help.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	help.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.position = Vector2(-14, -46)
	help.modulate = Color(1, 1, 1, 0.75)
	help.text = "Click: place / pick up / drop   Q E / LB RB: rotate   Del / X: remove\nRight-drag / right stick: orbit   Wheel / triggers: zoom   WASD / middle-drag: pan"
	_ui.add_child(help)
	_build_menu()
	_select_palette(0)


func _build_menu() -> void:
	_menu = CenterContainer.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.visible = false
	_ui.add_child(_menu)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.95))
	_menu.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	var t := Hud.make_label(40, HORIZONTAL_ALIGNMENT_CENTER, 10)
	t.text = "ROOM EDITOR"
	t.add_theme_color_override("font_color", UiTheme.ACCENT)
	vb.add_child(t)
	_name_edit = LineEdit.new()
	_name_edit.text = room_name
	_name_edit.placeholder_text = "room name"
	_name_edit.custom_minimum_size = Vector2(360, 46)
	_name_edit.add_theme_font_size_override("font_size", 22)
	vb.add_child(_name_edit)
	var specs := [["Save", _save], ["Load next saved room", _load_next], ["Start from a built-in room", _load_default],
		["Start from an empty room", _clear], ["Test Play", _test_play], ["Back to main menu", _quit], ["Close", _toggle_menu]]
	for s in specs:
		var b := MenuButtons.big_button(s[0], Color(1.0, 0.78, 0.2) if s[0] != "Test Play" else Color(0.45, 0.85, 0.4), 420)
		b.pressed.connect(s[1])
		vb.add_child(b)


func _item_name(t: String) -> String:
	if t.begins_with("toy:"):
		return ToyRegistry.NAMES.get(t.substr(4), t.substr(4))
	if t.begins_with("spawn:"):
		return "Green spawn" if t.ends_with("0") else "Orange spawn"
	if t.begins_with("flag:"):
		return "Green flag" if t.ends_with("0") else "Orange flag"
	if t == "hill":
		return "Hill zone"
	return PropCatalog.label_of(t)


func _select_palette(idx: int) -> void:
	_sel = posmod(idx, _palette_flat.size())
	for k in _palette_buttons:
		(_palette_buttons[k] as Button).button_pressed = k == _sel
	if _palette_scroll and _palette_buttons.has(_sel):
		_palette_scroll.ensure_control_visible(_palette_buttons[_sel])
	_item_label.text = "Placing: %s" % _item_name(_palette_flat[_sel]) if _held == null else ""


func _status_text(s: String) -> void:
	_status.text = s


# --- input ------------------------------------------------------------------------------

var _orbit_drag := false
var _pan_drag := false


func _unhandled_input(event: InputEvent) -> void:
	if _menu.visible:
		if event.is_action_pressed("ui_cancel"):
			_toggle_menu()
		return
	if event is InputEventMouseMotion:
		_mouse_mode = true
		var mm := event as InputEventMouseMotion
		if _orbit_drag:
			_cam_yaw -= mm.relative.x * 0.006
			_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.006, -1.45, -0.15)
		elif _pan_drag:
			var right := _cam.global_basis.x
			var fwd := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
			_cam_target += (-right * mm.relative.x + fwd * mm.relative.y) * _cam_dist * 0.0015
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_RIGHT:
				_orbit_drag = mb.pressed
			MOUSE_BUTTON_MIDDLE:
				_pan_drag = mb.pressed
			MOUSE_BUTTON_WHEEL_UP:
				_cam_dist = maxf(_cam_dist * 0.9, 15.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				_cam_dist = minf(_cam_dist * 1.1, 260.0)
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_primary()
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).physical_keycode:
			KEY_Q: _rotate(-15.0)
			KEY_E: _rotate(15.0)
			KEY_DELETE, KEY_X, KEY_BACKSPACE: _delete()
			KEY_TAB: _select_palette(_sel + 1)
			KEY_ESCAPE: _toggle_menu()
	elif event is InputEventJoypadButton and event.pressed:
		_mouse_mode = false
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_A: _primary()
			JOY_BUTTON_X: _delete()
			JOY_BUTTON_LEFT_SHOULDER: _rotate(-15.0)
			JOY_BUTTON_RIGHT_SHOULDER: _rotate(15.0)
			JOY_BUTTON_Y: _select_palette(_sel + 1)
			JOY_BUTTON_START: _toggle_menu()
			JOY_BUTTON_B:
				if _held:
					_drop()


func _process(delta: float) -> void:
	if _menu.visible:
		return
	# keyboard + gamepad camera
	var pan := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var pads := Input.get_connected_joypads()
	var stick_l := Vector2.ZERO
	if not pads.is_empty():
		var d: int = pads[0]
		var rs := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X), Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
		if rs.length() > 0.2:
			_cam_yaw -= rs.x * 2.0 * delta
			_cam_pitch = clampf(_cam_pitch - rs.y * 1.5 * delta, -1.45, -0.15)
		_cam_dist = clampf(_cam_dist * (1.0 + (Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT)) * delta * 1.5), 15.0, 260.0)
		stick_l = Vector2(Input.get_joy_axis(d, JOY_AXIS_LEFT_X), Input.get_joy_axis(d, JOY_AXIS_LEFT_Y))
		if stick_l.length() < 0.2:
			stick_l = Vector2.ZERO
		else:
			_mouse_mode = false
	var fwd := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
	var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
	_cam_target += (right * pan.x - fwd * pan.y) * _cam_dist * 0.8 * delta
	var size := MapBuilder.v3(data.get("room", {}).get("size", [144, 92, 112]))
	_cam_target = _cam_target.clamp(Vector3(-size.x * 0.5, 0, -size.z * 0.5), Vector3(size.x * 0.5, 0, size.z * 0.5))
	var b := Basis.from_euler(Vector3(_cam_pitch, _cam_yaw, 0))
	_cam.global_transform = Transform3D(b, _cam_target + b * Vector3(0, 0, _cam_dist))
	_update_cutaway()
	# cursor
	if _mouse_mode:
		var mp := get_viewport().get_mouse_position()
		var hit := _ray(_cam.project_ray_origin(mp), _cam.project_ray_normal(mp))
		if not hit.is_empty():
			_cursor_pos = hit.position
	else:
		_cursor_pos += (right * stick_l.x - fwd * stick_l.y) * 40.0 * delta
		_cursor_pos = _cursor_pos.clamp(Vector3(-size.x * 0.5, -1, -size.z * 0.5), Vector3(size.x * 0.5, 100, size.z * 0.5))
		var down := _ray(Vector3(_cursor_pos.x, size.y - 2.0, _cursor_pos.z), Vector3.DOWN)
		if not down.is_empty():
			_cursor_pos.y = down.position.y
		_cam_target = _cam_target.lerp(Vector3(_cursor_pos.x, 0, _cursor_pos.z), 1.0 - exp(-1.5 * delta))
	var snapped := Vector3(snappedf(_cursor_pos.x, GRID), _cursor_pos.y, snappedf(_cursor_pos.z, GRID))
	_cursor.global_position = snapped
	_cursor.rotation.y = deg_to_rad(_rot)
	if _held:
		_held.global_position = snapped
		_held.rotation.y = deg_to_rad(_rot)


func _ray(from: Vector3, dir: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 2000.0, Layers.SOLID)
	if _held:
		var rids: Array[RID] = []
		_rids_of(_held, rids)
		q.exclude = rids
	return get_world_3d().direct_space_state.intersect_ray(q)


# --- actions ------------------------------------------------------------------------------

func _primary() -> void:
	if _held:
		_drop()
		return
	# pick up an existing item under the cursor, otherwise place a new one
	var near := _nearest_item(_cursor.global_position, 5.0)
	if near:
		_pick(near)
	else:
		_place_new()


func _nearest_item(p: Vector3, max_d: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_d
	for it in _items:
		var d := Vector2(it.global_position.x - p.x, it.global_position.z - p.z).length()
		if absf(it.global_position.y - p.y) > 8.0:
			continue
		if d < best_d:
			best_d = d
			best = it
	return best


func _place_new() -> void:
	var t := _palette_flat[_sel]
	var pos := _cursor.global_position
	var e := {"pos": [pos.x, pos.y, pos.z], "rot": _rot}
	var list := "props"
	if t.begins_with("toy:"):
		list = "toys"
		e["type"] = t.substr(4)
	elif t.begins_with("spawn:"):
		list = "spawns"
		e["team"] = int(t.substr(6))
	elif t.begins_with("flag:"):
		list = "flags"
		e["team"] = int(t.substr(5))
		# only one flag per team
		for old in _items.duplicate():
			if old.get_meta("list") == "flags" and int((old.get_meta("entry") as Dictionary).get("team", 0)) == e.team:
				_remove_item(old)
	elif t == "hill":
		list = "hill"
		e["radius"] = 10.0
		for old in _items.duplicate():
			if old.get_meta("list") == "hill":
				_remove_item(old)
	else:
		e["type"] = t
		e["params"] = PropCatalog.defaults_of(t)
	if list == "hill":
		data["hill"] = e
	else:
		if not data.has(list):
			data[list] = []
		(data[list] as Array).append(e)
	_spawn_item(list, e)
	Sfx.play_ui("ui_select", -4.0, false)
	_status_text("Placed %s. Click it again to move it." % _item_name(t))


func _pick(n: Node3D) -> void:
	_held = n
	_rot = rad_to_deg(n.rotation.y)
	_item_label.text = "Moving: %s  (click to drop)" % _label_of(n)
	Sfx.play_ui("ui_move", -4.0, false)


func _drop() -> void:
	if _held == null:
		return
	var e: Dictionary = _held.get_meta("entry")
	var p := _held.global_position
	e["pos"] = [p.x, p.y, p.z]
	e["rot"] = _rot
	_held = null
	_select_palette(_sel)
	Sfx.play_ui("ui_select", -4.0, false)


func _rids_of(n: Node, out: Array[RID]) -> void:
	if n is CollisionObject3D:
		out.append((n as CollisionObject3D).get_rid())
	for c in n.get_children():
		_rids_of(c, out)


func _rotate(deg: float) -> void:
	_rot = wrapf(_rot + deg, -180.0, 180.0)


func _delete() -> void:
	var n := _held if _held else _nearest_item(_cursor.global_position, 5.0)
	if n == null:
		return
	_status_text("Removed %s" % _label_of(n))
	_remove_item(n)
	_held = null
	_select_palette(_sel)


func _remove_item(n: Node3D) -> void:
	var list: String = n.get_meta("list")
	var e: Dictionary = n.get_meta("entry")
	if list == "hill":
		data["hill"] = {}
	else:
		(data.get(list, []) as Array).erase(e)
	_items.erase(n)
	n.queue_free()


func _label_of(n: Node3D) -> String:
	var e: Dictionary = n.get_meta("entry")
	match str(n.get_meta("list")):
		"toys": return ToyRegistry.NAMES.get(e.get("type"), "toy")
		"spawns": return "spawn"
		"flags": return "flag"
		"hill": return "hill zone"
	return PropCatalog.label_of(str(e.get("type")))


func _cycle_wallpaper() -> void:
	_wall_idx = (_wall_idx + 1) % WALLPAPERS.size()
	var w: Array = WALLPAPERS[_wall_idx]
	data["room"]["wallpaper"] = [w[1], w[2]]
	_rebuild_all()
	_status_text("Wallpaper: %s" % w[0])


func _validate() -> String:
	var teams := [0, 0]
	for s in data.get("spawns", []):
		var t := int(s.get("team", -1))
		if t >= 0 and t < 2:
			teams[t] += 1
	if teams[0] == 0 or teams[1] == 0:
		return "Place at least one Green spawn and one Orange spawn."
	return ""


func _save() -> void:
	if _held:
		_drop()
	var err := _validate()
	if err != "":
		_status_text(err)
		return
	room_name = _name_edit.text.strip_edges().to_lower().replace(" ", "_")
	if room_name == "":
		room_name = "my_room"
	data["name"] = room_name.capitalize()
	MapLibrary.save_room(room_name, data)
	_status_text("Saved \"%s\". It now appears in Match Setup and Host." % data.name)


func _load_next() -> void:
	var rooms := MapLibrary.saved_rooms()
	if rooms.is_empty():
		_status_text("No saved rooms yet.")
		return
	var i := (rooms.find(room_name) + 1) % rooms.size()
	room_name = rooms[i]
	_name_edit.text = room_name
	data = MapLibrary.get_map(room_name)
	_rebuild_all()
	_status_text("Loaded \"%s\"" % room_name)


## Cycles through the built-in rooms (bedroom, kitchen, bathroom, living room) on each press.
func _load_default() -> void:
	var room_id: String = MapLibrary.BUILTIN[_builtin_idx % MapLibrary.BUILTIN.size()]
	_builtin_idx += 1
	data = MapLibrary.get_map(room_id)
	var size := MapBuilder.v3(data.get("room", {}).get("size", [144, 92, 112]))
	_cam_target = Vector3(0, 0, 4)
	_cam_dist = maxf(120.0, maxf(size.x, size.z) * 0.85)
	_rebuild_all()
	_toggle_menu()
	_status_text(tr("Loaded the %s (press again for the next built-in room)") % tr(MapLibrary.display_name(room_id)))


func _clear() -> void:
	var room: Dictionary = data.get("room", MapLibrary.bedroom().room)
	data = {"name": "Empty Room", "room": room, "props": [], "toys": [], "spawns": [], "flags": [], "hill": {}}
	_rebuild_all()
	if _menu.visible:
		_toggle_menu()
	_status_text("Empty room. Add spawns for both teams, some toys and cover!")


func _test_play() -> void:
	if _held:
		_drop()
	var err := _validate()
	if err != "":
		_status_text(err)
		return
	Game.start_match({"mode": "tdm", "bots": 7, "map": data.duplicate(true),
		"locals": [{"name": Settings.player_name, "device": HumanController.DEVICE_ANY, "team": 0}]})


func _toggle_menu() -> void:
	_menu.visible = not _menu.visible
	if _menu.visible:
		_name_edit.grab_focus.call_deferred()


func _quit() -> void:
	get_tree().change_scene_to_file(Game.MENU_SCENE)
