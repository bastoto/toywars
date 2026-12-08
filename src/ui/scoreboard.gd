class_name ScoreboardPanel
extends Control
## Hold-Tab / hold-Back scoreboard: a real table. Team modes show both teams side by side with their
## totals; free-for-all shows one ranked list. Bots, the viewer, knocked-out players and what each
## player is driving are marked. Compact (split-screen) scales itself to fit its pane.

var compact := false
var viewer: Participant
var _panel: PanelContainer
var _content: VBoxContainer
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cc)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.panel_box(0.9))
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	cc.add_child(_panel)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 10)
	_panel.add_child(_content)
	resized.connect(_fit)
	_panel.resized.connect(_fit)


func appear() -> void:
	_fit()
	_panel.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_panel, "modulate:a", 1.0, 0.12)


func _fit() -> void:
	if _panel == null or _panel.size.x <= 0.0:
		return
	var k := minf(1.0, minf((size.x - 20.0) / _panel.size.x, (size.y - 20.0) / _panel.size.y))
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = Vector2(k, k)


func _process(delta: float) -> void:
	if not visible:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.3
		refresh()


func refresh() -> void:
	var m := Game.match_node
	if m == null or _content == null:
		return
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	_content.add_child(header(m))
	_content.add_child(tables(m, viewer, 30.0, 470.0))


## "TEAM BATTLE · Kid's Bedroom · First to 25 · 7:42"
static func header(m: Match) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	var t := UiTheme.label(30, HORIZONTAL_ALIGNMENT_LEFT, 7)
	t.text = TranslationServer.translate(m.mode.mode_name).to_upper()
	t.add_theme_color_override("font_color", UiTheme.YELLOW)
	hb.add_child(t)
	var room := UiTheme.label(18, HORIZONTAL_ALIGNMENT_LEFT, 4, true)
	room.text = TranslationServer.translate(str(m.map_data.get("name", "")))
	room.add_theme_color_override("font_color", UiTheme.DIM)
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	room.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	hb.add_child(room)
	var info := UiTheme.label(18, HORIZONTAL_ALIGNMENT_RIGHT, 4, true)
	var tl := float(m.config.get("time_limit", 600.0))
	info.text = TranslationServer.translate("First to %d") % m.mode.score_limit + ("" if tl >= 99999.0 else "   ·   " + GameText.fmt_time(m.time_left))
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	hb.add_child(info)
	return hb


## One or two tables (team modes). extra_cols: show takeovers / wrecks (results screen).
static func tables(m: Match, viewer: Participant, row_h: float, width: float, extra_cols := false, animate := false) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 20)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	if m.mode.team_based:
		for t in 2:
			var list: Array = m.participants.filter(func(p: Participant) -> bool: return p.team == t)
			hb.add_child(_table(m, list, viewer, t, row_h, width, extra_cols, animate))
	else:
		hb.add_child(_table(m, m.participants.duplicate(), viewer, -1, row_h, width * 1.45, extra_cols, animate))
	return hb


static func _table(m: Match, list: Array, viewer: Participant, team: int, row_h: float, width: float, extra: bool, animate: bool) -> Control:
	list.sort_custom(func(a: Participant, b: Participant) -> bool:
		if a.score != b.score:
			return a.score > b.score
		if a.kills != b.kills:
			return a.kills > b.kills
		return a.deaths < b.deaths)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size.x = width
	vb.add_theme_constant_override("separation", 3)
	# team header
	if team >= 0:
		var hp := PanelContainer.new()
		var col := GameText.team_color(team)
		hp.add_theme_stylebox_override("panel", UiTheme.box(Color(col.darkened(0.1), 0.92), 14, 0, Color.WHITE, Vector2(14, 4)))
		var hh := HBoxContainer.new()
		hp.add_child(hh)
		var n := UiTheme.label(24, HORIZONTAL_ALIGNMENT_LEFT, 6)
		n.text = GameText.team_full(team).to_upper()
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		hh.add_child(n)
		var sc := UiTheme.label(30, HORIZONTAL_ALIGNMENT_RIGHT, 6)
		sc.text = str(m.mode.team_scores[team])
		hh.add_child(sc)
		vb.add_child(hp)
	# column titles
	var cols := _row_box(row_h * 0.8)
	var titles := ["", "", "Player", "Score", "KO", "Down"]
	if extra:
		titles.append_array(["Toys", "Wrecks"])
	for i in titles.size():
		var l := UiTheme.label(14, HORIZONTAL_ALIGNMENT_CENTER if i >= 3 else HORIZONTAL_ALIGNMENT_LEFT, 3)
		l.text = titles[i]
		l.add_theme_color_override("font_color", UiTheme.DIM)
		_col(l, i, cols, extra)
		cols.add_child(l)
	vb.add_child(cols)
	var rank := 0
	for p: Participant in list:
		rank += 1
		var row := _player_row(m, p, rank, viewer, row_h, extra)
		vb.add_child(row)
		if animate:
			row.modulate.a = 0.0
			var tw := row.create_tween()
			tw.tween_interval(0.35 + rank * 0.06)
			tw.tween_property(row, "modulate:a", 1.0, 0.2)
	return vb


static func _row_box(h: float) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size.y = h
	hb.add_theme_constant_override("separation", 6)
	return hb


static func _col(c: Control, i: int, _row: Control, extra: bool) -> void:
	var widths := [30.0, 16.0, 0.0, 62.0, 46.0, 52.0, 50.0, 60.0]
	if i == 2:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.custom_minimum_size.x = widths[i]
	if not extra and i >= 6:
		c.visible = false
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func _player_row(_m: Match, p: Participant, rank: int, viewer: Participant, h: float, extra: bool) -> Control:
	var pc := PanelContainer.new()
	var me := viewer != null and p == viewer
	var bg := Color(1, 0.85, 0.3, 0.22) if me else Color(1, 1, 1, 0.05 if rank % 2 == 0 else 0.09)
	pc.add_theme_stylebox_override("panel", UiTheme.box(bg, 10, 2 if me else 0, Color(1, 0.85, 0.3, 0.8), Vector2(8, 1)))
	var hb := _row_box(h)
	pc.add_child(hb)
	var alive := p.pawn != null and is_instance_valid(p.pawn)
	var fsz := h * 0.62
	var r := UiTheme.label(fsz * 0.85, HORIZONTAL_ALIGNMENT_CENTER, 4)
	r.text = str(rank)
	r.add_theme_color_override("font_color", [UiTheme.YELLOW, Color(0.85, 0.88, 0.95), Color(0.95, 0.65, 0.4)][rank - 1] if rank <= 3 else UiTheme.DIM)
	_col(r, 0, hb, extra)
	hb.add_child(r)
	var chip := ColorRect.new()
	chip.color = p.color
	chip.custom_minimum_size = Vector2(14, h * 0.55)
	_col(chip, 1, hb, extra)
	hb.add_child(chip)
	var nb := HBoxContainer.new()
	nb.add_theme_constant_override("separation", 6)
	_col(nb, 2, hb, extra)
	var n := UiTheme.label(fsz, HORIZONTAL_ALIGNMENT_LEFT, 4)
	n.text = p.name
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.clip_text = true
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not alive and not (_m and _m.is_over()):
		n.modulate = Color(1, 1, 1, 0.5)
	nb.add_child(n)
	if p.is_bot:
		nb.add_child(HudIcon.make("bot", Color(0.75, 0.78, 0.9), h * 0.55))
	elif p.peer_id != 1 and p.local_index < 0:
		nb.add_child(UiTheme.badge("ONLINE", UiTheme.BLUE, 11))
	if alive and p.pawn.is_toy and not extra:
		var tl := UiTheme.label(fsz * 0.62, HORIZONTAL_ALIGNMENT_RIGHT, 3, true)
		tl.text = p.pawn.display_name
		tl.add_theme_color_override("font_color", UiTheme.TEAL)
		nb.add_child(tl)
	elif not alive and not (_m and _m.is_over()):
		nb.add_child(HudIcon.make("skull", Color.WHITE, h * 0.5))
	hb.add_child(nb)
	var vals := [p.score, p.kills, p.deaths]
	if extra:
		var st: Dictionary = p.get("stats") if p.get("stats") is Dictionary else {}
		vals.append_array([st.get("takeovers", "-"), st.get("wrecks", "-")])
	for i in vals.size():
		var l := UiTheme.label(fsz * (1.05 if i == 0 else 0.9), HORIZONTAL_ALIGNMENT_CENTER, 4)
		l.text = str(vals[i])
		if i == 0:
			l.add_theme_color_override("font_color", UiTheme.YELLOW)
		_col(l, i + 3, hb, extra)
		hb.add_child(l)
	return pc
