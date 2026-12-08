class_name OnlineMenu
extends Control
## Online: host a game (-> match options with server settings), join by address (on-screen keypad for
## gamepads, recent servers remembered), and a LAN server browser fed by UDP discovery (Net.lan).
## Joining shows a connection card with live status, a timeout and clear error messages.

const TIMEOUT := 12.0

var menu: MainMenu
var _name: TextRow
var _addr: TextRow
var _lan_list: VBoxContainer
var _lan_empty: Control
var _recent_box: VBoxContainer
var _conn: Control
var _conn_label: Label
var _conn_title: Label
var _conn_btn: Button
var _conn_t := 0.0
var _connecting := false
var _target := ""
var _target_port := 24680


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 46)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 58)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	root.mouse_filter = MOUSE_FILTER_IGNORE
	margin.add_child(root)
	var title := UiTheme.label(44, HORIZONTAL_ALIGNMENT_LEFT, 9)
	title.text = "ONLINE"
	title.add_theme_color_override("font_color", UiTheme.YELLOW)
	root.add_child(title)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	# left: host / join
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UiTheme.panel_box(0.92))
	left.custom_minimum_size.x = 560
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	left.add_child(lv)
	_name = TextRow.make("Your name", Settings.player_name, ["Sarge", "Rookie", "Ace", "Captain Crayon", "Major Mayhem", "Bolt", "Nova"])
	_name.title_width = 170
	_name.field_width = 300
	_name.max_length = 20
	_name.text_changed.connect(func(t: String) -> void:
		if t.strip_edges() != "":
			Settings.player_name = t.strip_edges().substr(0, 20)
			Settings.save_settings())
	lv.add_child(_name)
	var host := MenuButtons.big_button("Host a game", UiTheme.GREEN, 480, 54, 26)
	host.pressed.connect(func() -> void:
		var s := MatchSetupScreen.new()
		s.variant = "host"
		menu.push(s))
	lv.add_child(host)
	var addrs := Net.local_addresses()
	var info := UiTheme.para(16, UiTheme.DIM)
	info.text = tr("Friends on your network join with: %s  (port %d)") % [", ".join(addrs) if not addrs.is_empty() else "127.0.0.1", Settings.host_port]
	info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lv.add_child(info)
	lv.add_child(_divider("Join by address"))
	_addr = TextRow.make("Address", str(Settings.recent_servers[0]) if not Settings.recent_servers.is_empty() else "127.0.0.1", Settings.recent_servers)
	_addr.title_width = 170
	_addr.field_width = 300
	_addr.keypad = true
	_addr.max_length = 40
	_addr.placeholder = "192.168.1.20 or host:port"
	_addr.submitted.connect(func(_t: String) -> void: pass)
	lv.add_child(_addr)
	var join := MenuButtons.big_button("Join", UiTheme.BLUE, 480, 54, 26)
	join.pressed.connect(func() -> void: _join(_addr.text))
	lv.add_child(join)
	lv.add_child(_divider("Recent servers"))
	_recent_box = VBoxContainer.new()
	_recent_box.add_theme_constant_override("separation", 6)
	lv.add_child(_recent_box)
	_fill_recent()
	# right: LAN browser
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UiTheme.panel_box(0.92))
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	var rh := HBoxContainer.new()
	rv.add_child(rh)
	var lt := UiTheme.label(28, HORIZONTAL_ALIGNMENT_LEFT, 6)
	lt.text = "Games on your network"
	lt.add_theme_color_override("font_color", UiTheme.TEAL)
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rh.add_child(lt)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	rv.add_child(sc)
	_lan_list = VBoxContainer.new()
	_lan_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_list.add_theme_constant_override("separation", 8)
	sc.add_child(_lan_list)
	_lan_empty = _searching()
	_lan_list.add_child(_lan_empty)
	Net.lan.servers_changed.connect(_on_servers)
	Net.status.connect(_on_net_status)
	if Net.last_error != "" and not Game.is_online():
		_show_error(Net.last_error)
		Net.last_error = ""


func hints() -> Array:
	return [HintBar.accept(), HintBar.back()]


func focus_default() -> void:
	_name.grab_focus()


func on_enter() -> void:
	Net.lan_scan_start()


func on_exit() -> void:
	Net.lan_scan_stop()


func _exit_tree() -> void:
	Net.lan_scan_stop()


func _divider(t: String) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var l := UiTheme.label(18, HORIZONTAL_ALIGNMENT_LEFT, 4)
	l.text = t
	l.add_theme_color_override("font_color", UiTheme.TEAL)
	vb.add_child(l)
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.15)
	line.custom_minimum_size.y = 2
	vb.add_child(line)
	return vb


func _searching() -> Control:
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	var sp := Spinner.new()
	sp.custom_minimum_size = Vector2(0, 80)
	vb.add_child(sp)
	var l := UiTheme.label(22, HORIZONTAL_ALIGNMENT_CENTER, 5)
	l.text = "Searching your network..."
	vb.add_child(l)
	var p := UiTheme.para(16, UiTheme.DIM)
	p.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.text = "Games hosted on the same Wi-Fi or network show up here by themselves. Internet games: join by address."
	vb.add_child(p)
	return vb


func _fill_recent() -> void:
	for c in _recent_box.get_children():
		c.queue_free()
	if Settings.recent_servers.is_empty():
		var l := UiTheme.para(16, UiTheme.DIM)
		l.text = "Servers you join will be listed here."
		_recent_box.add_child(l)
		return
	for a in Settings.recent_servers.slice(0, 4):
		var b := MenuButtons.small_button(str(a), UiTheme.LILAC, 480)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var addr: String = a
		b.pressed.connect(func() -> void: _join(addr))
		_recent_box.add_child(b)


func _on_servers(list: Array) -> void:
	for c in _lan_list.get_children():
		if c != _lan_empty:
			c.queue_free()
	_lan_empty.visible = list.is_empty()
	for s: Dictionary in list:
		_lan_list.add_child(_server_row(s))


func _server_row(s: Dictionary) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 78)
	b.focus_mode = Control.FOCUS_ALL
	UiTheme.style_button(b, Color(0.3, 0.26, 0.5), 20, UiTheme.CREAM)
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		var sb := UiTheme.box(Color(1, 1, 1, 0.07 if st == "normal" else 0.16), 16, 3 if st == "focus" else 0, UiTheme.YELLOW, Vector2(14, 8))
		b.add_theme_stylebox_override(st, sb)
	b.focus_entered.connect(func() -> void: UiTheme.sound("ui_move", -12.0))
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 14
	hb.offset_right = -14
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hb)
	var mode := str(s.get("mode", "tdm"))
	hb.add_child(HudIcon.make(MatchSetupScreen.MODE_ICON.get(mode, "star"), UiTheme.YELLOW, 40))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", -2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(vb)
	var n := UiTheme.label(22, HORIZONTAL_ALIGNMENT_LEFT, 4)
	n.text = str(s.get("name", "Toybox server"))
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	vb.add_child(n)
	var d := UiTheme.label(16, HORIZONTAL_ALIGNMENT_LEFT, 3, true)
	d.text = "%s · %s · %s:%d" % [tr(GameText.MODE_NAMES.get(mode, mode)), str(s.get("map", "")), str(s.get("ip", "")), int(s.get("port", 0))]
	d.add_theme_color_override("font_color", UiTheme.DIM)
	d.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	vb.add_child(d)
	var pl := UiTheme.label(24, HORIZONTAL_ALIGNMENT_RIGHT, 5)
	pl.text = "%d/%d" % [int(s.get("players", 0)), int(s.get("max", 16))]
	pl.add_theme_color_override("font_color", UiTheme.GREEN)
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(pl)
	var addr := "%s:%d" % [str(s.get("ip", "")), int(s.get("port", 24680))]
	b.pressed.connect(func() -> void:
		UiTheme.sound("ui_select", -4.0)
		_join(addr))
	return b


# --- joining ------------------------------------------------------------------------------------------

func _join(text: String) -> void:
	var t := text.strip_edges()
	if t == "":
		t = "127.0.0.1"
	var host := t
	var port := Net.DEFAULT_PORT
	if t.count(":") == 1:
		host = t.get_slice(":", 0)
		port = int(t.get_slice(":", 1)) if t.get_slice(":", 1).is_valid_int() else Net.DEFAULT_PORT
	_target = "%s:%d" % [host, port] if port != Net.DEFAULT_PORT else host
	_target_port = port
	var rec: Array = Settings.recent_servers.duplicate()
	rec.erase(_target)
	rec.push_front(_target)
	Settings.recent_servers = rec.slice(0, 6)
	Settings.save_settings()
	_fill_recent()
	_show_conn("Connecting...", tr("Connecting to %s...") % _target, "Cancel", UiTheme.LILAC)
	_connecting = true
	_conn_t = TIMEOUT
	Net.last_error = ""
	if not Net.join(host, port):
		_connecting = false
		_show_error(Net.last_error)


func _on_net_status(t: String) -> void:
	if _conn and _connecting:
		_conn_label.text = tr(t)


func _process(delta: float) -> void:
	if not _connecting:
		return
	_conn_t -= delta
	if not Game.is_online() and Net.last_error != "" and _conn_t < TIMEOUT - 0.3:
		_connecting = false
		_show_error(Net.last_error)
		Net.last_error = ""
		return
	if _conn_t <= 0.0:
		_connecting = false
		Net.leave()
		_show_error(tr("No answer from %s. Check the address, and that the host allows the game through its firewall (UDP port %d).") % [_target, _target_port])


func _show_conn(t: String, msg: String, btn: String, col: Color) -> void:
	if _conn == null:
		_conn = Control.new()
		_conn.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_conn.mouse_filter = MOUSE_FILTER_STOP
		add_child(_conn)
		var dim := ColorRect.new()
		dim.color = Color(0.02, 0.01, 0.06, 0.65)
		dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_conn.add_child(dim)
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_conn.add_child(cc)
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.97))
		pc.custom_minimum_size.x = 560
		cc.add_child(pc)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 14)
		pc.add_child(vb)
		_conn_title = UiTheme.label(34, HORIZONTAL_ALIGNMENT_CENTER, 7)
		_conn_title.add_theme_color_override("font_color", UiTheme.YELLOW)
		vb.add_child(_conn_title)
		var sp := Spinner.new()
		sp.name = "Spin"
		sp.custom_minimum_size = Vector2(0, 70)
		vb.add_child(sp)
		_conn_label = UiTheme.para(20, UiTheme.CREAM)
		_conn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_conn_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		vb.add_child(_conn_label)
		_conn_btn = MenuButtons.big_button("Cancel", col, 220, 52, 24)
		_conn_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_conn_btn.pressed.connect(_close_conn)
		vb.add_child(_conn_btn)
	_conn_title.text = t
	_conn_label.text = msg
	_conn_btn.text = btn
	UiTheme.style_button(_conn_btn, col, 24)
	(_conn.find_child("Spin", true, false) as Control).visible = t == "Connecting..."
	_conn_btn.grab_focus.call_deferred()


func _show_error(msg: String) -> void:
	UiTheme.sound("ui_back", -4.0)
	_show_conn("Couldn't connect", msg if msg != "" else tr("Could not reach the server."), "OK", UiTheme.YELLOW)


func _close_conn() -> void:
	if _connecting:
		_connecting = false
		Net.leave()
	Net.last_error = ""
	if _conn:
		_conn.queue_free()
		_conn = null
	_addr.grab_focus()


## Called by the main menu on Back: close the connection card first.
func back() -> bool:
	if _conn:
		_close_conn()
		return true
	return false


# =====================================================================================================
class Spinner extends Control:
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		for i in 8:
			var a := _t * 3.0 + TAU * i / 8.0
			var col: Color = [UiTheme.YELLOW, UiTheme.PINK, UiTheme.BLUE, UiTheme.GREEN][i % 4]
			col.a = 0.3 + 0.7 * float(i) / 8.0
			draw_circle(c + Vector2(cos(a), sin(a)) * 24.0, 5.0 + i * 0.5, col)
