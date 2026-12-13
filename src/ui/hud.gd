class_name Hud
extends Control
## Per-local-player heads-up display. Built in code; reads the participant and match every frame.
## Top: team score bar + timer + objective indicators (flags / hill / toys). Bottom-left: health card.
## Bottom-right: ammo. Centre: crosshair (style/colour/size from Settings), prompts with the button
## glyph of this player's device, big messages. Top-right: kill feed with icons. Hold Tab / Back:
## scoreboard table. Compact layout for split-screen.

var participant: Participant
var compact := false        ## smaller layout for split-screen
var view_index := 0
static var _vignette_shader: Shader   ## one shader for every HUD (perf: no recompile per view / per match)

var _crosshair: Control
var _health_bar: ProgressBar
var _health_label: Label
var _trooper_bar: ProgressBar
var _ammo_label: Label
var _pawn_label: Label
var _prompt_box: HBoxContainer
var _prompt_glyph: InputGlyph
var _prompt: Label
## Interact prompt (under the crosshair): glyph + verb phrase, a hold bar, lock reasons (interact lane).
var _iprompt: PanelContainer
var _iprompt_glyph: InputGlyph
var _iprompt_label: Label
var _iprompt_bar: ProgressBar
var _last_iprompt := ""
var _center: Label
var _status: Label
var _feed: VBoxContainer
var _vignette: ColorRect
var _board: ScoreboardPanel
var _ammo_card: PanelContainer
var _health_card: PanelContainer
var _top: VBoxContainer
var _team_boxes: Array = []      ## [{panel, name, score, bar}] x2 (team modes) or you/leader (ffa)
var _timer_label: Label
var _limit_label: Label
var _obj_row: HBoxContainer
var _obj_widgets := {}
var _respawn: Control
var _respawn_label: Label
var _hitmarker := 0.0
var _damage_flash := 0.0
var _last_health := -1.0
var _show_board := false
var _last_center := ""
var _s := 1.0
var _built := false


static func make_label(size: int, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 6) -> Label:
	return UiTheme.label(size, align, outline)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()
	if participant and participant.controller is HumanController:
		(participant.controller as HumanController).scoreboard_held.connect(func(h: bool) -> void: _show_board = h)
	Settings.changed.connect(func(k: String) -> void:
		if k in ["hud_scale", "large_text", "language", "colorblind", ""]:
			_build.call_deferred()
		elif k.begins_with("crosshair"):
			_crosshair.queue_redraw())
	Settings.input_device_changed.connect(func(_p: bool) -> void:
		_last_prompt = ""
		_last_iprompt = "?")


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_obj_widgets.clear()
	_team_boxes.clear()
	_s = Settings.hud_scale * (0.72 if compact else 1.0)
	var s := _s

	_vignette = ColorRect.new()
	_vignette.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_vignette.color = Color(0.9, 0.1, 0.1, 0.0)
	_vignette.mouse_filter = MOUSE_FILTER_IGNORE
	if _vignette_shader == null: # one shader for every HUD (perf: no recompile per view / per match)
		_vignette_shader = Shader.new()
		_vignette_shader.code ="shader_type canvas_item;\nvoid fragment() {\n\tvec2 d = (UV - 0.5) * vec2(1.6, 1.0);\n\tfloat e = smoothstep(0.35, 0.95, length(d));\n\tCOLOR = vec4(COLOR.rgb, COLOR.a * e * 1.6);\n}\n"
	var vm := ShaderMaterial.new()
	vm.shader = _vignette_shader
	_vignette.material = vm
	add_child(_vignette)

	_crosshair = Control.new()
	_crosshair.set_anchors_and_offsets_preset(PRESET_CENTER)
	_crosshair.mouse_filter = MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	add_child(_crosshair)

	# bottom-left: health card
	_health_card = _card(Vector2(18, 10) * s)
	_health_card.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	_health_card.grow_vertical = GROW_DIRECTION_BEGIN
	_health_card.offset_left = 20 * s
	_health_card.offset_bottom = -20 * s
	_health_card.offset_top = -20 * s
	add_child(_health_card)
	var bl := VBoxContainer.new()
	bl.add_theme_constant_override("separation", int(4 * s))
	_health_card.add_child(bl)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", int(10 * s))
	bl.add_child(name_row)
	_pawn_label = UiTheme.label(24 * s, HORIZONTAL_ALIGNMENT_LEFT, int(6 * s))
	_pawn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_pawn_label)
	_health_label = UiTheme.label(20 * s, HORIZONTAL_ALIGNMENT_RIGHT, int(5 * s))
	_health_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_row.add_child(_health_label)
	_health_bar = _make_bar(Color(0.35, 0.9, 0.35), Vector2(270 * s, 22 * s))
	bl.add_child(_health_bar)
	_trooper_bar = _make_bar(Color(0.55, 0.8, 1.0), Vector2(170 * s, 10 * s))
	bl.add_child(_trooper_bar)

	_ammo_card = _card(Vector2(20, 8) * s)
	_ammo_card.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	_ammo_card.grow_horizontal = GROW_DIRECTION_BEGIN
	_ammo_card.grow_vertical = GROW_DIRECTION_BEGIN
	_ammo_card.offset_right = -20 * s
	_ammo_card.offset_bottom = -20 * s
	_ammo_card.offset_left = -20 * s
	_ammo_card.offset_top = -20 * s
	add_child(_ammo_card)
	_ammo_label = UiTheme.label(34 * s, HORIZONTAL_ALIGNMENT_RIGHT, int(6 * s))
	_ammo_card.add_child(_ammo_label)

	# prompt (glyph + text)
	_prompt_box = HBoxContainer.new()
	_prompt_box.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_prompt_box.grow_horizontal = GROW_DIRECTION_BOTH
	_prompt_box.grow_vertical = GROW_DIRECTION_BEGIN
	_prompt_box.offset_bottom = -150 * s
	_prompt_box.offset_top = -150 * s
	_prompt_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_prompt_box.add_theme_constant_override("separation", int(10 * s))
	_prompt_box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_prompt_box)
	var pcard := _card(Vector2(14, 6) * s, int(16 * s))
	pcard.mouse_filter = MOUSE_FILTER_IGNORE
	_prompt_box.add_child(pcard)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", int(10 * s))
	pcard.add_child(prow)
	_prompt_glyph = InputGlyph.make("", "", 34 * s)
	prow.add_child(_prompt_glyph)
	_prompt = UiTheme.label(25 * s, HORIZONTAL_ALIGNMENT_LEFT, int(6 * s))
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
	_prompt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_prompt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	prow.add_child(_prompt)
	_prompt_box.visible = false
	_build_iprompt(s)

	_center = UiTheme.label(46 * s, HORIZONTAL_ALIGNMENT_CENTER, int(10 * s))
	_center.set_anchors_and_offsets_preset(PRESET_CENTER)
	_center.grow_horizontal = GROW_DIRECTION_BOTH
	_center.grow_vertical = GROW_DIRECTION_BOTH
	_center.offset_top = -130 * s
	_center.offset_bottom = -130 * s
	_center.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(_center)

	# respawn countdown
	_respawn = Control.new()
	_respawn.set_anchors_and_offsets_preset(PRESET_CENTER)
	_respawn.mouse_filter = MOUSE_FILTER_IGNORE
	_respawn.draw.connect(_draw_respawn)
	add_child(_respawn)
	_respawn_label = UiTheme.label(22 * s, HORIZONTAL_ALIGNMENT_CENTER, int(5 * s))
	_respawn_label.set_anchors_and_offsets_preset(PRESET_CENTER)
	_respawn_label.grow_horizontal = GROW_DIRECTION_BOTH
	_respawn_label.offset_top = 64 * s
	_respawn_label.offset_bottom = 64 * s
	_respawn_label.text = "Get ready..."
	add_child(_respawn_label)

	_build_top(s)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_feed.grow_horizontal = GROW_DIRECTION_BEGIN
	_feed.offset_right = -16 * s
	_feed.offset_left = -16 * s
	_feed.offset_top = 16 * s
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	_feed.add_theme_constant_override("separation", int(4 * s))
	_feed.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_feed)

	# vehicle radio station card (top centre, under the score bar): docs/RADIO.md
	var rp := RadioPopup.new()
	rp.participant = participant
	rp.scale_k = s
	rp.top = 104 * s
	add_child(rp)

	_board = ScoreboardPanel.new()
	_board.compact = compact
	_board.viewer = participant
	_board.visible = false
	add_child(_board)
	_built = true
	_last_prompt = "?"


func _build_top(s: float) -> void:
	_top = VBoxContainer.new()
	_top.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_top.grow_horizontal = GROW_DIRECTION_BOTH
	_top.offset_top = 10 * s
	_top.alignment = BoxContainer.ALIGNMENT_BEGIN
	_top.add_theme_constant_override("separation", int(4 * s))
	_top.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_top)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", int(8 * s))
	_top.add_child(row)
	for i in 2:
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", int(3 * s))
		var pc := PanelContainer.new()
		pc.custom_minimum_size = Vector2(190 * s, 0)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", int(10 * s))
		hb.alignment = BoxContainer.ALIGNMENT_END if i == 0 else BoxContainer.ALIGNMENT_BEGIN
		pc.add_child(hb)
		var nm := UiTheme.label(19 * s, HORIZONTAL_ALIGNMENT_CENTER, int(5 * s))
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nm.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var sc := UiTheme.label(32 * s, HORIZONTAL_ALIGNMENT_CENTER, int(6 * s))
		sc.custom_minimum_size.x = 46 * s
		if i == 0:
			hb.add_child(nm)
			hb.add_child(sc)
		else:
			hb.add_child(sc)
			hb.add_child(nm)
		vb.add_child(pc)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.001
		bar.custom_minimum_size = Vector2(190 * s, 7 * s)
		bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN if i == 0 else ProgressBar.FILL_BEGIN_TO_END
		bar.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.4), int(4 * s), 0, Color.WHITE, Vector2.ZERO))
		vb.add_child(bar)
		_team_boxes.append({"panel": pc, "name": nm, "score": sc, "bar": bar, "vb": vb})
		if i == 0:
			row.add_child(vb)
			var mid := VBoxContainer.new()
			mid.add_theme_constant_override("separation", 0)
			var tp := _card(Vector2(14, 2) * s, int(16 * s))
			tp.custom_minimum_size.x = 104 * s
			_timer_label = UiTheme.label(30 * s, HORIZONTAL_ALIGNMENT_CENTER, int(6 * s))
			_timer_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			tp.add_child(_timer_label)
			mid.add_child(tp)
			_limit_label = UiTheme.label(14 * s, HORIZONTAL_ALIGNMENT_CENTER, int(4 * s))
			_limit_label.add_theme_color_override("font_color", UiTheme.DIM)
			_limit_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			mid.add_child(_limit_label)
			row.add_child(mid)
		else:
			row.add_child(vb)
	_obj_row = HBoxContainer.new()
	_obj_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_obj_row.add_theme_constant_override("separation", int(16 * s))
	_obj_row.mouse_filter = MOUSE_FILTER_IGNORE
	_top.add_child(_obj_row)
	_status = UiTheme.label(21 * s, HORIZONTAL_ALIGNMENT_CENTER, int(5 * s))
	_status.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
	_top.add_child(_status)


func _build_iprompt(s: float) -> void:
	_iprompt = _card(Vector2(12, 5) * s, int(14 * s))
	# right of the crosshair: clear of the third-person body and of the possess prompt at the bottom
	_iprompt.set_anchors_and_offsets_preset(PRESET_CENTER)
	_iprompt.grow_horizontal = GROW_DIRECTION_END
	_iprompt.grow_vertical = GROW_DIRECTION_BOTH
	_iprompt.offset_left = 34 * s
	_iprompt.offset_right = 34 * s
	_iprompt.offset_top = 30 * s
	_iprompt.offset_bottom = 30 * s
	add_child(_iprompt)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(3 * s))
	col.mouse_filter = MOUSE_FILTER_IGNORE
	_iprompt.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(8 * s))
	row.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(row)
	_iprompt_glyph = InputGlyph.make("", "", 28 * s)
	row.add_child(_iprompt_glyph)
	_iprompt_label = UiTheme.label(21 * s, HORIZONTAL_ALIGNMENT_LEFT, int(5 * s))
	_iprompt_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_iprompt_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row.add_child(_iprompt_label)
	_iprompt_bar = _make_bar(Color(1.0, 0.82, 0.3), Vector2(120, 7) * s)
	_iprompt_bar.visible = false
	col.add_child(_iprompt_bar)
	_iprompt.visible = false
	_last_iprompt = "?"


## The binding to show for an action: while an object is targeted, the interact button belongs to the
## object prompt, so a shared button (E possess, West reload) is skipped for the action's other binding.
func _free_code(action: String, dev: int) -> String:
	var pad := dev >= 0 or (dev == HumanController.DEVICE_ANY and Settings.last_input_pad)
	var taken: Array = Settings.binding_list("interact", pad) if _ix_targeted else []
	for c in Settings.binding_list(action, pad):
		if not (c in taken):
			return c
	return ""


## Interact prompt from Interact.prompt_for ({} = hide).
func _update_iprompt(info: Dictionary) -> void:
	var key := "%s|%s|%s" % [info.get("text", ""), info.get("action", ""), info.get("locked", false)]
	if key != _last_iprompt:
		_last_iprompt = key
		_iprompt.visible = not info.is_empty()
		if info.is_empty():
			return
		var dev := participant.device
		var code := GameText.glyph_code("interact", dev) if str(info.get("action", "")) != "" else ""
		_iprompt_glyph.visible = code != ""
		_iprompt_glyph.set_code(code, Settings.pad_style(dev if dev >= 0 else -1))
		_iprompt_label.text = str(info.text)
		_iprompt_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.55) if info.get("locked", false) else Color(1.0, 0.97, 0.88))
		MenuButtons.pop(_iprompt, 0.06)
	var hold := float(info.get("hold", 0.0))
	_iprompt_bar.visible = hold > 0.0
	if hold > 0.0:
		_iprompt_bar.value = hold


## Rounded toy-box card: dark translucent plum with a soft white rim.
static func _card(pad: Vector2, radius := 18) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = MOUSE_FILTER_IGNORE
	var sb := UiTheme.box(Color(0.13, 0.09, 0.22, 0.66), radius, 3, Color(1, 1, 1, 0.5), pad)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 6
	pc.add_theme_stylebox_override("panel", sb)
	return pc


func _make_bar(c: Color, size: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = size
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.001
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.08, 0.6)
	bg.set_corner_radius_all(int(size.y * 0.5))
	bg.set_border_width_all(2)
	bg.border_color = Color(1, 1, 1, 0.8)
	var fg := StyleBoxFlat.new()
	fg.bg_color = c
	fg.set_corner_radius_all(int(size.y * 0.5))
	fg.border_width_top = int(maxf(2.0, size.y * 0.22)) # glossy top highlight
	fg.border_color = Color(1, 1, 1, 0.35)
	fg.border_blend = true
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	return b


func hit_confirmed() -> void:
	if not Settings.hit_markers:
		return
	_hitmarker = 0.18
	_crosshair.queue_redraw()


## Kill-feed row: [killer] (icon) [victim], or [name] (icon) text.
func add_feed(text: String, color := Color.WHITE) -> void:
	if not Settings.kill_feed or _feed == null:
		return
	var s := _s
	var info := GameText.parse_feed(text, color, Game.match_node)
	var row := _card(Vector2(12, 3) * s, int(12 * s))
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(8 * s))
	row.add_child(hb)
	var fs := 19 * s
	if info.icon == "":
		var l := UiTheme.label(fs, HORIZONTAL_ALIGNMENT_RIGHT, int(5 * s))
		l.text = text
		l.add_theme_color_override("font_color", color)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		hb.add_child(l)
	else:
		var a := UiTheme.label(fs, HORIZONTAL_ALIGNMENT_RIGHT, int(5 * s))
		a.text = info.a
		a.add_theme_color_override("font_color", (info.a_col as Color).lightened(0.15))
		a.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		hb.add_child(a)
		hb.add_child(HudIcon.make(info.icon, info.get("flag_col", Color.WHITE), 24 * s))
		if info.b != "":
			var b := UiTheme.label(fs, HORIZONTAL_ALIGNMENT_LEFT, int(5 * s))
			b.text = info.b
			b.add_theme_color_override("font_color", (info.b_col as Color).lightened(0.15))
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			hb.add_child(b)
		if info.text != "":
			var t := UiTheme.label(fs * 0.9, HORIZONTAL_ALIGNMENT_LEFT, int(5 * s))
			t.text = info.text
			t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			hb.add_child(t)
	_feed.add_child(row)
	# remove_child first: queue_free alone keeps the node counted until frame end (infinite loop!)
	while _feed.get_child_count() > (4 if compact else 5):
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()
	row.modulate.a = 0.0
	row.position.x += 40
	var tw := row.create_tween()
	tw.tween_property(row, "modulate:a", 1.0, 0.15)
	tw.tween_interval(5.0)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)


var _last_prompt := ""
var _prompt_t := 0.0
var _iprompt_t := 0.0
var _ix_targeted := false
var _last_iprompt_hold := 0.0
var _shown_hr := -1.0
var _top_key := ""


func _process(delta: float) -> void:
	if participant == null or not _built:
		return
	var m := Game.match_node
	var p := participant.pawn
	var trooper := participant.trooper
	var alive := p != null and is_instance_valid(p) and p.alive
	var over := m != null and m.is_over()
	_crosshair.visible = alive and not over
	if _hitmarker > 0.0:
		_hitmarker -= delta
		_crosshair.queue_redraw()
	_health_card.visible = not over
	# the results screen takes over at the end
	_top.visible = not over
	_center.visible = not over
	_feed.visible = not over
	if alive:
		var hr := p.health_ratio()
		if hr != _shown_hr: # perf: restyling the bar every frame redrew it (and its container) per view
			_shown_hr = hr
			_health_bar.value = hr
			var fill: StyleBoxFlat = _health_bar.get_theme_stylebox("fill")
			fill.bg_color = Color(0.95, 0.3, 0.25).lerp(Color(0.35, 0.9, 0.35), clampf(hr * 1.6 - 0.2, 0, 1))
		_health_label.text = "%d" % ceili(p.health)
		_pawn_label.text = p.display_name
		var in_toy := p != trooper
		_trooper_bar.visible = in_toy and trooper != null and is_instance_valid(trooper)
		if _trooper_bar.visible:
			_trooper_bar.value = trooper.health_ratio()
		_ammo_label.text = GameText.hud_phrases(p.call("ammo_text")) if p.has_method("ammo_text") else "" # (story lane: translated readouts)
		_ammo_card.visible = _ammo_label.text != "" and not over
		if _last_health >= 0.0 and p.health < _last_health - 0.5:
			_damage_flash = clampf((_last_health - p.health) / 40.0, 0.25, 0.7)
		_last_health = p.health
		_prompt_t -= delta
		if _prompt_t <= 0.0: # perf: scanning every toy per frame per view; 15 Hz is plenty for a prompt
			_prompt_t = 1.0 / 15.0
			_ix_targeted = m != null and not over and Interact.target_for(participant) != null
			_update_prompt(m.possess_prompt(participant) if m and Settings.button_hints and not over else "")
			_iprompt_t = 0.0
		_iprompt_t -= delta
		if _iprompt_t <= 0.0 or float(_last_iprompt_hold) > 0.0:
			_iprompt_t = 1.0 / 15.0
			var info := Interact.prompt_for(participant) if m and not over else {}
			_last_iprompt_hold = float(info.get("hold", 0.0))
			_update_iprompt(info)
			Interact.set_targeted(participant.local_index, Interact.target_for(participant) if not info.is_empty() else null)
	else:
		_health_bar.value = 0.0
		_shown_hr = -1.0
		_health_label.text = ""
		_trooper_bar.visible = false
		_ammo_label.text = ""
		_ammo_card.visible = false
		_update_prompt("")
		if _iprompt.visible:
			_update_iprompt({})
			Interact.set_targeted(participant.local_index, null)
		_last_health = -1.0
	_damage_flash = move_toward(_damage_flash, 0.0, delta * 1.5)
	var va := _damage_flash * (0.2 if Settings.reduced_flashing else 0.45)
	if va != _vignette.color.a:
		_vignette.color.a = va
	var dead := not alive and m != null and not over and participant.pawn == null
	_respawn.visible = dead
	_respawn_label.visible = dead
	if dead:
		_respawn.queue_redraw()
	if m:
		_update_center(m)
		_update_top(m)
		var board := _show_board and not over
		if board != _board.visible:
			_board.visible = board
			if board:
				_board.refresh()
				_board.appear()
		if over and view_index == 0 and not _results_shown:
			_results_shown = true
			_show_results.call_deferred()


var _results_shown := false


func _show_results() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().current_scene.add_child(layer)
	var rs := ResultsScreen.new()
	layer.add_child(rs)


func _update_prompt(raw: String) -> void:
	var key := raw + ("|ix" if _ix_targeted else "")
	if key == _last_prompt:
		return
	_last_prompt = key
	var info := GameText.parse_prompt(raw)
	_prompt_box.visible = not info.is_empty()
	if info.is_empty():
		return
	var dev := participant.device
	var code := _free_code(info.action, dev) if info.action != "" else ""
	if info.action != "" and code == "":
		_prompt_box.visible = false # one button, one prompt: its only binding is taken by the object prompt
		return
	var st := Settings.pad_style(dev if dev >= 0 else -1)
	_prompt_glyph.visible = code != ""
	_prompt_glyph.set_code(code, st)
	_prompt.text = info.text
	MenuButtons.pop(_prompt_box, 0.08)


func _update_center(m: Match) -> void:
	var t := ""
	var status := ""
	if m.is_over():
		t = GameText.winner(m)
	elif m.intro_hold > 0.0:
		t = tr("Get ready!") # (online: the team intro was skipped here, the match starts with everyone's)
	elif participant.pawn == null:
		t = ""
	elif m.elapsed < 2.5:
		t = tr("%s — FIGHT!") % tr(m.mode.mode_name)
	else:
		status = m.mode.status_text(participant)
	if t != _last_center:
		_last_center = t
		_center.text = t
		if t != "":
			_center.pivot_offset = _center.size * 0.5
			_center.scale = Vector2(1.4, 1.4) if not Settings.reduced_flashing else Vector2.ONE
			create_tween().tween_property(_center, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_status.text = status


func _update_top(m: Match) -> void:
	var mode := m.mode
	var tl := float(m.config.get("time_limit", 600.0))
	var warn := tl < 99999.0 and m.time_left < 30.0 and not m.is_over()
	var blink := warn and int(m.time_left * 2.0) % 2 == 0
	# perf: the bar below rebuilt 4 style boxes + theme overrides every frame in every view (a relayout
	# each time); now it only changes when what it shows changes
	var key := "%s|%s|%d|%d|%s|%s" % ["∞" if tl >= 99999.0 else GameText.fmt_time(m.time_left), blink, mode.score_limit, participant.team,
		str(mode.team_scores) if mode.team_based else "", "" if mode.team_based else _ffa_key(m)]
	if key == _top_key:
		_update_objectives(m)
		return
	_top_key = key
	_timer_label.text = "∞" if tl >= 99999.0 else GameText.fmt_time(m.time_left)
	_timer_label.add_theme_color_override("font_color", UiTheme.RED.lightened(0.2) if blink else UiTheme.CREAM)
	var limit := mode.score_limit
	_limit_label.text = tr("First to %d") % limit
	if mode.team_based:
		for i in 2:
			var b: Dictionary = _team_boxes[i]
			var col := GameText.team_color(i)
			var mine := participant.team == i
			var sb := UiTheme.box(Color(col.darkened(0.15), 0.88), int(16 * _s), int((3 if mine else 0) * _s), Color.WHITE, Vector2(14, 2) * _s)
			(b.panel as PanelContainer).add_theme_stylebox_override("panel", sb)
			(b.name as Label).text = GameText.team_name(i).to_upper()
			(b.score as Label).text = str(mode.team_scores[i])
			(b.bar as ProgressBar).value = clampf(float(mode.team_scores[i]) / maxf(limit, 1), 0, 1)
			(b.bar as ProgressBar).add_theme_stylebox_override("fill", UiTheme.box(col.lightened(0.2), int(4 * _s), 0, Color.WHITE, Vector2.ZERO))
	else:
		var best: Participant = null
		var rank := 1
		for o in m.participants:
			if best == null or o.score > best.score:
				best = o
			if o.score > participant.score:
				rank += 1
		var entries := [[tr("YOU") + "  #%d" % rank, participant.score, participant.color, true],
			[(best.name if best and best != participant else tr("LEADER")), best.score if best else 0, best.color if best else Color.GRAY, false]]
		for i in 2:
			var b: Dictionary = _team_boxes[i]
			var e: Array = entries[i]
			var col: Color = e[2]
			var sb := UiTheme.box(Color(col.darkened(0.35), 0.85), int(16 * _s), int((3 if e[3] else 0) * _s), Color.WHITE, Vector2(14, 2) * _s)
			(b.panel as PanelContainer).add_theme_stylebox_override("panel", sb)
			(b.name as Label).text = str(e[0])
			(b.score as Label).text = str(e[1])
			(b.bar as ProgressBar).value = clampf(float(e[1]) / maxf(limit, 1), 0, 1)
			(b.bar as ProgressBar).add_theme_stylebox_override("fill", UiTheme.box(col.lightened(0.2), int(4 * _s), 0, Color.WHITE, Vector2.ZERO))
	_update_objectives(m)


func _ffa_key(m: Match) -> String:
	var parts := PackedStringArray([str(participant.score), participant.color.to_html()])
	for o in m.participants:
		parts.append("%s:%d" % [o.name, o.score])
	return ",".join(parts)


func _obj(key: String, icon: String, col: Color) -> Dictionary:
	if _obj_widgets.has(key):
		return _obj_widgets[key]
	var pc := _card(Vector2(10, 2) * _s, int(12 * _s))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(6 * _s))
	pc.add_child(hb)
	var ic := HudIcon.make(icon, col, 24 * _s)
	hb.add_child(ic)
	var l := UiTheme.label(17 * _s, HORIZONTAL_ALIGNMENT_LEFT, int(4 * _s))
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	hb.add_child(l)
	_obj_row.add_child(pc)
	var w := {"panel": pc, "icon": ic, "label": l}
	_obj_widgets[key] = w
	return w


func _update_objectives(m: Match) -> void:
	var mode := m.mode
	if mode is ModeCTF:
		var ctf := mode as ModeCTF
		for f: Dictionary in ctf.flags:
			var w := _obj("flag%d" % f.team, "flag", GameText.team_color(f.team))
			(w.icon as HudIcon).set_color(GameText.team_color(f.team))
			var txt := tr("Home")
			var c := UiTheme.DIM
			match str(f.state):
				"carried":
					var cp: Participant = f.carrier
					txt = tr("Taken by %s") % (cp.name if cp else "?")
					c = UiTheme.RED.lightened(0.25)
				"dropped":
					txt = tr("Dropped") + (" %ds" % ceili(float(f.timer)) if float(f.get("timer", 0.0)) > 0.0 else "")
					c = UiTheme.YELLOW
			(w.label as Label).text = txt
			(w.label as Label).add_theme_color_override("font_color", c)
	elif mode is ModeKOTH:
		var k := mode as ModeKOTH
		var col := Color(1, 0.85, 0.3)
		var txt := tr("Nobody holds the Toybox")
		if k.holder == -1:
			txt = tr("Contested!")
			col = Color(1, 1, 1)
		elif k.holder != -99:
			if k.ffa:
				var hp := m.get_participant(k.holder)
				txt = tr("Held by %s") % (hp.name if hp else "?")
				col = hp.color if hp else col
			else:
				txt = tr("Held by %s") % GameText.team_full(k.holder)
				col = GameText.team_color(k.holder)
		var w := _obj("hill", "crown", col)
		(w.icon as HudIcon).set_color(col)
		(w.label as Label).text = txt
	elif mode is ModeTakeover:
		var c: Array[int] = (mode as ModeTakeover).controlled_counts()
		for t in 2:
			var w := _obj("toys%d" % t, "toy", GameText.team_color(t))
			(w.label as Label).text = (tr("%d toy") if c[t] == 1 else tr("%d toys")) % c[t]


func _draw_respawn() -> void:
	var p := participant
	var t := maxf(p.respawn_time, 0.0)
	var frac := clampf(t / Match.RESPAWN_TIME, 0.0, 1.0)
	var r := 46.0 * _s
	_respawn.draw_circle(Vector2.ZERO, r + 6 * _s, Color(0.08, 0.06, 0.14, 0.7))
	_respawn.draw_arc(Vector2.ZERO, r, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - frac), 48, UiTheme.YELLOW, 7 * _s, true)
	var f := UiTheme.font()
	var txt := str(ceili(t)) if t > 0.05 else "!"
	var fs := int(48 * _s)
	var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	_respawn.draw_string(f, Vector2(-ts.x * 0.5, (f.get_ascent(fs) - f.get_descent(fs)) * 0.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _draw_crosshair() -> void:
	draw_crosshair(_crosshair, Vector2.ZERO, Settings.crosshair_style, Settings.CROSSHAIR_COLORS[clampi(Settings.crosshair_color, 0, 5)],
		Settings.crosshair_size * (0.85 if compact else 1.0), _hitmarker)


## Crosshair shapes (also drawn by the settings preview).
static func draw_crosshair(ci: CanvasItem, c: Vector2, style: int, col: Color, k: float, hit: float) -> void:
	var o := Color(0, 0, 0, 0.6)
	var g := 6.0 * k
	var l := 9.0 * k
	var w := maxf(1.5, 2.0 * k)
	match style:
		0, 1:   # 0 = cross + dot (the original), 1 = open cross
			for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				ci.draw_line(c + d * g, c + d * (g + l), o, w + 2.0)
				ci.draw_line(c + d * g, c + d * (g + l), col, w)
			if style == 0:
				ci.draw_circle(c, 2.0 * k + 1.0, o)
				ci.draw_circle(c, 2.0 * k, col)
		2:
			ci.draw_circle(c, 3.2 * k + 1.2, o)
			ci.draw_circle(c, 3.2 * k, col)
		3:
			ci.draw_arc(c, 11.0 * k, 0, TAU, 40, o, w + 2.0, true)
			ci.draw_arc(c, 11.0 * k, 0, TAU, 40, col, w, true)
			ci.draw_circle(c, 1.6 * k, col)
		4:
			var pts := PackedVector2Array([c + Vector2(-10, 9) * k, c, c + Vector2(10, 9) * k])
			ci.draw_polyline(pts, o, w + 2.0, true)
			ci.draw_polyline(pts, col, w, true)
	if hit > 0.0:
		var hc := Color(1.0, 0.35, 0.3, 1.0)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			ci.draw_line(c + d.normalized() * 8.0 * k, c + d.normalized() * 16.0 * k, hc, 3.0)
