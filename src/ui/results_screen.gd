class_name ResultsScreen
extends Control
## End-of-match screen: winner banner (VICTORY / DEFEAT / DRAW for the local side), final score,
## awards, the full stats table, and Rematch / Back to menu. Online: shows the countdown to the next
## match (the host restarts automatically) with Leave. Offline it returns to the menu after a while.

const AUTO_MENU := 60.0

var _left := AUTO_MENU
var _count: Label
var _match: Match
var _buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	theme = UiTheme.theme()
	_match = Game.match_node
	if _match == null:
		queue_free()
		return
	if not Game.is_online():
		_match.config["stay_after_end"] = true   # we leave through the buttons / countdown below
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := _match
	var me: Participant = m.local_participants()[0] if not m.local_participants().is_empty() else null
	var outcome := GameText.outcome_for(m, me) if me else 0
	var win_col := UiTheme.YELLOW
	if m.mode.team_based and m.mode.leading_team() >= 0:
		win_col = GameText.team_color(m.mode.leading_team())
	elif not m.mode.team_based and GameText.top_player(m):
		win_col = GameText.top_player(m).color
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.1, 0.0)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)
	create_tween().tween_property(bg, "color:a", 0.72, 0.5)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 50)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = MOUSE_FILTER_IGNORE
	margin.add_child(vb)
	# banner
	var banner := PanelContainer.new()
	var bsb := UiTheme.box(Color(win_col.darkened(0.15), 0.95), 26, 5, Color.WHITE, Vector2(36, 6))
	bsb.shadow_color = Color(0, 0, 0, 0.4)
	bsb.shadow_size = 16
	banner.add_theme_stylebox_override("panel", bsb)
	banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(banner)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", -6)
	banner.add_child(bv)
	var big := UiTheme.label(64, HORIZONTAL_ALIGNMENT_CENTER, 12)
	big.text = ["DEFEAT", "DRAW", "VICTORY!"][outcome + 1] if me else "MATCH OVER"
	bv.add_child(big)
	var sub := UiTheme.label(26, HORIZONTAL_ALIGNMENT_CENTER, 6)
	sub.text = GameText.winner(m)
	sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	bv.add_child(sub)
	banner.pivot_offset = Vector2(300, 60)
	banner.scale = Vector2(0.4, 0.4)
	banner.modulate.a = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(banner, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(banner, "modulate:a", 1.0, 0.25)
	banner.resized.connect(func() -> void: banner.pivot_offset = banner.size * 0.5)
	# score line for team modes
	if m.mode.team_based:
		var sl := HBoxContainer.new()
		sl.alignment = BoxContainer.ALIGNMENT_CENTER
		sl.add_theme_constant_override("separation", 18)
		for t in 2:
			var l := UiTheme.label(34, HORIZONTAL_ALIGNMENT_CENTER, 7)
			l.text = "%s  %d" % [GameText.team_name(t).to_upper(), m.mode.team_scores[t]] if t == 0 else "%d  %s" % [m.mode.team_scores[t], GameText.team_name(t).to_upper()]
			l.add_theme_color_override("font_color", GameText.team_color(t).lightened(0.2))
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			sl.add_child(l)
			if t == 0:
				var dash := UiTheme.label(34, HORIZONTAL_ALIGNMENT_CENTER, 7)
				dash.text = "-"
				sl.add_child(dash)
		vb.add_child(sl)
	vb.add_child(_awards(m))
	# table
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_box(0.9))
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(panel)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(sc)
	var n := m.participants.size()
	var row_h := 30.0 if n <= 10 else 25.0
	var table := ScoreboardPanel.tables(m, me, row_h, 520.0, true, true)
	sc.add_child(table)
	sc.custom_minimum_size.y = minf(table.get_combined_minimum_size().y, 330.0)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = MOUSE_FILTER_IGNORE
	vb.add_child(spacer)
	# buttons
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 16)
	vb.add_child(foot)
	_count = UiTheme.label(19, HORIZONTAL_ALIGNMENT_CENTER, 4, true)
	_count.add_theme_color_override("font_color", UiTheme.DIM)
	_count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if not Game.is_online():
		_add_button(foot, "Rematch", UiTheme.GREEN, _rematch)
		_add_button(foot, "Back to menu", UiTheme.YELLOW, Game.go_to_menu)
	elif Game.is_authority():
		_add_button(foot, "Stop hosting", UiTheme.RED, Game.go_to_menu)
	else:
		_add_button(foot, "Leave", UiTheme.RED, Game.go_to_menu)
	foot.add_child(_count)
	var hints := HintBar.make([HintBar.accept()], 24)
	foot.add_child(hints)
	if not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()


func _add_button(parent: Control, t: String, c: Color, cb: Callable) -> void:
	var b := MenuButtons.big_button(t, c, 240, 52, 24)
	b.pressed.connect(cb)
	parent.add_child(b)
	_buttons.append(b)


func _awards(m: Match) -> Control:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	var list := m.participants
	if list.is_empty():
		return hb
	var pick := func(score: Callable, min_value := 1) -> Participant:
		var best: Participant = null
		var bv := -INF
		for p: Participant in list:
			var v: float = score.call(p)
			if v > bv:
				bv = v
				best = p
		return best if bv >= min_value else null
	var awards := [
		["MVP", "trophy", UiTheme.YELLOW, pick.call(func(p: Participant) -> float: return p.score + p.kills * 0.1)],
		["Most knock-outs", "ko", UiTheme.ORANGE, pick.call(func(p: Participant) -> float: return p.kills)],
		["Toy wrecker", "wreck", UiTheme.RED, pick.call(func(p: Participant) -> float: return float(_stat(p, "wrecks")))],
		["Toy collector", "toy", UiTheme.TEAL, pick.call(func(p: Participant) -> float: return float(_stat(p, "takeovers")))],
		["Untouchable", "star", UiTheme.BLUE, pick.call(func(p: Participant) -> float: return (p.kills * 2.0 - p.deaths * 3.0) if p.kills > 0 else -99.0, -98)],
	]
	var i := 0
	for a in awards:
		var p: Participant = a[3]
		if p == null:
			continue
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.09, 0.22, 0.9), 16, 3, Color(a[2], 0.9), Vector2(12, 4)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		pc.add_child(row)
		row.add_child(HudIcon.make(a[1], a[2], 30))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		var t := UiTheme.label(14, HORIZONTAL_ALIGNMENT_LEFT, 3)
		t.text = a[0]
		t.add_theme_color_override("font_color", a[2])
		v.add_child(t)
		var n := UiTheme.label(19, HORIZONTAL_ALIGNMENT_LEFT, 4)
		n.text = p.name
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		v.add_child(n)
		row.add_child(v)
		hb.add_child(pc)
		pc.modulate.a = 0.0
		var tw := pc.create_tween()
		tw.tween_interval(0.5 + i * 0.12)
		tw.tween_property(pc, "modulate:a", 1.0, 0.25)
		i += 1
	return hb


static func _stat(p: Participant, k: String) -> int:
	var st: Variant = p.get("stats")
	return int((st as Dictionary).get(k, 0)) if st is Dictionary else 0


func _process(delta: float) -> void:
	if _match == null or not is_instance_valid(_match):
		return
	if Game.is_online():
		if Game.is_authority():
			_count.text = tr("Next match in %d s") % ceili(maxf(_match._end_timer, 0.0)) if _match._end_timer < 900.0 else tr("Starting the next match...")
		else:
			_count.text = tr("The host will start the next match soon...")
		return
	_left -= delta
	_count.text = tr("Back to the menu in %d s") % ceili(maxf(_left, 0.0))
	if _left <= 0.0:
		set_process(false)
		Game.go_to_menu()


func _rematch() -> void:
	var cfg: Dictionary = _match.config.duplicate(true)
	cfg.erase("stay_after_end")
	if cfg.get("map") is Dictionary and str(cfg.get("map_name", "")) != "":
		cfg["map"] = cfg["map_name"]
	Game.start_match(cfg)
