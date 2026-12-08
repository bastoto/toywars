class_name Hud
extends Control
## Per-local-player heads-up display. Built in code; reads the participant and match every frame.

var participant: Participant
var compact := false        ## smaller layout for split-screen
static var _vignette_shader: Shader

var _crosshair: Control
var _health_bar: ProgressBar
var _health_label: Label
var _trooper_bar: ProgressBar
var _ammo_label: Label
var _pawn_label: Label
var _prompt: Label
var _center: Label
var _score: Label
var _feed: VBoxContainer
var _vignette: ColorRect
var _scoreboard: Label
var _ammo_card: PanelContainer
var _hitmarker := 0.0
var _damage_flash := 0.0
var _last_health := -1.0
var _show_board := false


static func make_label(size: int, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 6) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.1, 0.9))
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	l.add_theme_constant_override("shadow_offset_y", 3)
	var f := UiTheme.font()
	if f:
		l.add_theme_font_override("font", f)
	return l


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var s := 0.75 if compact else 1.0

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(PRESET_FULL_RECT)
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
	_crosshair.set_anchors_preset(PRESET_CENTER)
	_crosshair.mouse_filter = MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	add_child(_crosshair)

	# bottom-left: health
	var card := _card(Vector2(18, 12) * s)
	card.set_anchors_preset(PRESET_BOTTOM_LEFT)
	card.position = Vector2(20, -128 * s)
	card.grow_vertical = GROW_DIRECTION_BEGIN
	add_child(card)
	var bl := VBoxContainer.new()
	bl.add_theme_constant_override("separation", int(4 * s))
	card.add_child(bl)
	_pawn_label = make_label(int(24 * s))
	bl.add_child(_pawn_label)
	_health_bar = _make_bar(Color(0.35, 0.9, 0.35), Vector2(260 * s, 22 * s))
	bl.add_child(_health_bar)
	_trooper_bar = _make_bar(Color(0.55, 0.8, 1.0), Vector2(160 * s, 10 * s))
	bl.add_child(_trooper_bar)
	_health_label = make_label(int(18 * s))
	bl.add_child(_health_label)

	_ammo_card = _card(Vector2(20, 8) * s)
	_ammo_card.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	_ammo_card.grow_horizontal = GROW_DIRECTION_BEGIN
	_ammo_card.grow_vertical = GROW_DIRECTION_BEGIN
	_ammo_card.position = Vector2(-20, -20)
	add_child(_ammo_card)
	_ammo_label = make_label(int(34 * s), HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo_card.add_child(_ammo_label)

	_prompt = make_label(int(26 * s), HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.set_anchors_preset(PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = GROW_DIRECTION_BOTH
	_prompt.position.y = -150 * s
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.95, 0.55))
	add_child(_prompt)

	_center = make_label(int(44 * s), HORIZONTAL_ALIGNMENT_CENTER, 10)
	_center.set_anchors_preset(PRESET_CENTER)
	_center.grow_horizontal = GROW_DIRECTION_BOTH
	_center.position.y = -120 * s
	add_child(_center)

	var pill := _card(Vector2(26, 4) * s, 40)
	pill.set_anchors_preset(PRESET_CENTER_TOP)
	pill.grow_horizontal = GROW_DIRECTION_BOTH
	pill.position.y = 10
	add_child(pill)
	_score = make_label(int(28 * s) if not compact else 18, HORIZONTAL_ALIGNMENT_CENTER)
	pill.add_child(_score)

	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(PRESET_TOP_RIGHT)
	_feed.grow_horizontal = GROW_DIRECTION_BEGIN
	_feed.position = Vector2(-20, 50 if compact else 62)
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_feed)

	_scoreboard = make_label(int(22 * s), HORIZONTAL_ALIGNMENT_CENTER)
	_scoreboard.set_anchors_preset(PRESET_CENTER)
	_scoreboard.grow_horizontal = GROW_DIRECTION_BOTH
	_scoreboard.grow_vertical = GROW_DIRECTION_BOTH
	_scoreboard.visible = false
	add_child(_scoreboard)

	if participant and participant.controller is HumanController:
		(participant.controller as HumanController).scoreboard_held.connect(func(h: bool) -> void: _show_board = h)


## Rounded toy-box card: dark translucent plum with a soft white rim.
static func _card(pad: Vector2, radius := 18) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.mouse_filter = MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.09, 0.22, 0.62)
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(3)
	sb.border_color = Color(1, 1, 1, 0.55)
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 6
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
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
	_hitmarker = 0.18
	_crosshair.queue_redraw()


func add_feed(text: String, color := Color.WHITE) -> void:
	var row := _card(Vector2(12, 2), 12)
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	var l := make_label(18 if compact else 22, HORIZONTAL_ALIGNMENT_RIGHT, 5)
	l.text = text
	l.add_theme_color_override("font_color", color)
	row.add_child(l)
	_feed.add_child(row)
	l = null
	# remove_child first: queue_free alone keeps the node counted until frame end (infinite loop!)
	while _feed.get_child_count() > 5:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()
	var tw := row.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)


func _process(delta: float) -> void:
	if participant == null:
		return
	var m := Game.match_node
	var p := participant.pawn
	var trooper := participant.trooper
	var alive := p != null and is_instance_valid(p) and p.alive
	_crosshair.visible = alive
	if _hitmarker > 0.0:
		_hitmarker -= delta
		_crosshair.queue_redraw()
	if alive:
		var hr := p.health_ratio()
		_health_bar.value = hr
		var fill: StyleBoxFlat = _health_bar.get_theme_stylebox("fill")
		fill.bg_color = Color(0.95, 0.3, 0.25).lerp(Color(0.35, 0.9, 0.35), clampf(hr * 1.6 - 0.2, 0, 1))
		_health_label.text = "%d HP" % ceili(p.health)
		_pawn_label.text = p.display_name
		var in_toy := p != trooper
		_trooper_bar.visible = in_toy and trooper != null and is_instance_valid(trooper)
		if _trooper_bar.visible:
			_trooper_bar.value = trooper.health_ratio()
		_ammo_label.text = p.call("ammo_text") if p.has_method("ammo_text") else ""
		_ammo_card.visible = _ammo_label.text != ""
		if _last_health >= 0.0 and p.health < _last_health - 0.5:
			_damage_flash = clampf((_last_health - p.health) / 40.0, 0.25, 0.7)
		_last_health = p.health
		_prompt.text = m.possess_prompt(participant) if m else ""
	else:
		_health_bar.value = 0.0
		_trooper_bar.visible = false
		_ammo_label.text = ""
		_ammo_card.visible = false
		_prompt.text = ""
		_last_health = -1.0
	_damage_flash = move_toward(_damage_flash, 0.0, delta * 1.5)
	_vignette.color.a = _damage_flash * 0.45
	if m:
		_center.text = m.center_message(participant)
		_score.text = m.score_text(participant)
		var board := _show_board or m.is_over()
		_scoreboard.visible = board
		if board:
			_scoreboard.text = m.scoreboard_text()


func _draw_crosshair() -> void:
	var c := Color(1, 1, 1, 0.95)
	var o := Color(0, 0, 0, 0.6)
	var g := 6.0
	var l := 9.0
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_crosshair.draw_line(d * g, d * (g + l), o, 4.0)
		_crosshair.draw_line(d * g, d * (g + l), c, 2.0)
	_crosshair.draw_circle(Vector2.ZERO, 2.0, c)
	if _hitmarker > 0.0:
		var hc := Color(1.0, 0.35, 0.3, 1.0)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_crosshair.draw_line(d.normalized() * 8.0, d.normalized() * 16.0, hc, 3.0)
