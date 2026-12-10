class_name StoryHud
extends Control
## Story overlay on the hero's view (on top of the match HUD, whose versus score bar it hides):
## - objective card (top-left): quest name, objective, a counter (race clock, enemies left, items);
## - compass strip (top-centre) with the objective's bearing and distance (real centimetres: 1 unit =
##   2.8 cm), and an on-screen waypoint diamond over the target;
## - toasts (right): quest started / done, items, collectibles, new friends;
## - boss bar; chapter title cards; the stub interaction prompt while the interact lane is pending.

var director: StoryDirector
var participant: Participant
var _card: PanelContainer
var _quest: Label
var _obj: Label
var _count: Label
var _compass: Control
var _way: Control
var _toasts: VBoxContainer
var _boss: PanelContainer
var _boss_name: Label
var _boss_bar: ProgressBar
var _boss_pawn: Pawn
var _boss_title := ""
var _boss_shielded := false
var _cine := false       ## cutscene / chapter end: the gameplay HUD is hidden
var _title: Control
var _title_l: Label
var _sub_l: Label
var _prompt: Label
var _target: Variant = null
var _dist := 0.0
var _poll := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()
	director.objective_changed.connect(_refresh)
	director.toast.connect(_add_toast)
	director.chapter_title.connect(_show_title)
	director.boss_changed.connect(_on_boss)
	_refresh()


func _build() -> void:
	# objective card
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.2, 0.72), 16, 0, Color.WHITE, Vector2(18, 10)))
	_card.position = Vector2(24, 22)
	_card.custom_minimum_size = Vector2(300, 0)
	add_child(_card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	_card.add_child(vb)
	_quest = UiTheme.label(16, HORIZONTAL_ALIGNMENT_LEFT, 4, true)
	_quest.add_theme_color_override("font_color", UiTheme.YELLOW)
	vb.add_child(_quest)
	_obj = UiTheme.label(22, HORIZONTAL_ALIGNMENT_LEFT, 5)
	_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_obj.custom_minimum_size.x = 300
	vb.add_child(_obj)
	_count = UiTheme.label(18, HORIZONTAL_ALIGNMENT_LEFT, 4, true)
	_count.add_theme_color_override("font_color", UiTheme.TEAL)
	vb.add_child(_count)
	# compass
	_compass = Control.new()
	_place(_compass, 0.5, 0.0, -230, 14, 460, 56)
	_compass.mouse_filter = MOUSE_FILTER_IGNORE
	_compass.draw.connect(_draw_compass)
	add_child(_compass)
	# on-screen waypoint
	_way = Control.new()
	_way.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_way.mouse_filter = MOUSE_FILTER_IGNORE
	_way.draw.connect(_draw_waypoint)
	add_child(_way)
	# toasts
	_toasts = VBoxContainer.new()
	_place(_toasts, 1.0, 0.0, -424, 150, 400, 300)
	_toasts.grow_horizontal = GROW_DIRECTION_BEGIN
	_toasts.alignment = BoxContainer.ALIGNMENT_BEGIN
	_toasts.add_theme_constant_override("separation", 8)
	add_child(_toasts)
	# boss bar
	_boss = PanelContainer.new()
	_boss.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.1, 0.22, 0.8), 14, 2, Color(0.45, 0.72, 1.0, 0.8), Vector2(16, 8)))
	_place(_boss, 0.5, 0.0, -270, 66, 540, 60)
	_boss.visible = false
	add_child(_boss)
	var bv := VBoxContainer.new()
	_boss.add_child(bv)
	_boss_name = UiTheme.label(20, HORIZONTAL_ALIGNMENT_CENTER, 5)
	_boss_name.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	bv.add_child(_boss_name)
	_boss_bar = ProgressBar.new()
	_boss_bar.show_percentage = false
	_boss_bar.custom_minimum_size = Vector2(480, 14)
	_boss_bar.max_value = 1.0
	_boss_bar.add_theme_stylebox_override("background", UiTheme.box(Color(0, 0, 0, 0.5), 7, 0, Color.WHITE, Vector2.ZERO))
	_boss_bar.add_theme_stylebox_override("fill", UiTheme.box(Color(0.45, 0.72, 1.0), 7, 0, Color.WHITE, Vector2.ZERO))
	bv.add_child(_boss_bar)
	# chapter title
	_title = VBoxContainer.new()
	_place(_title, 0.5, 0.5, -500, -170, 1000, 160)
	_title.modulate.a = 0.0
	_title.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_title)
	_sub_l = UiTheme.label(26, HORIZONTAL_ALIGNMENT_CENTER, 6)
	_sub_l.add_theme_color_override("font_color", UiTheme.CREAM)
	_title.add_child(_sub_l)
	_title_l = UiTheme.label(84, HORIZONTAL_ALIGNMENT_CENTER, 14)
	_title_l.add_theme_color_override("font_color", UiTheme.YELLOW)
	_title.add_child(_title_l)
	# stub prompt
	_prompt = UiTheme.label(22, HORIZONTAL_ALIGNMENT_CENTER, 6)
	_place(_prompt, 0.5, 1.0, -400, -250, 800, 36)
	add_child(_prompt)


## Anchors a control at (ax, ay) of the view with a fixed offset box.
func _place(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _refresh() -> void:
	var t := director.tracked()
	if t.is_empty() or (t.obj as Dictionary).is_empty():
		_card.visible = false
		_target = null
		return
	_card.visible = true
	_quest.text = tr(str(t.quest.def.get("title", "")))
	_obj.text = tr(str(t.obj.get("text", "")))


func _process(delta: float) -> void:
	if director == null:
		return
	# the versus score bar means nothing here
	var v := get_parent() as PlayerView
	if v and v.hud:
		var top: Variant = v.hud.get("_top")
		if top is Control and (top as Control).visible:
			(top as Control).visible = false
	var cine := (director.cutscene != null and director.cutscene._i >= 0) or director.ending
	var scene := cine or (director.dialogue != null and director.dialogue.is_blocking())
	_card.modulate.a = move_toward(_card.modulate.a, 0.0 if scene else 1.0, delta * 4.0)
	_compass.visible = not scene
	_way.visible = not scene
	# camera-rail cutscenes and the chapter-end sequence: only the dialogue box (and the chapter title) stay
	if cine != _cine:
		_cine = cine
		if v and v.hud:
			v.hud.visible = not cine # health, ammo, crosshair, prompts
		_toasts.visible = not cine
		_boss.modulate.a = 0.0 if cine else 1.0
		_prompt.visible = not cine
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.1
		var t := director.tracked()
		_target = director.objective_target(t.get("obj", {})) if not t.is_empty() else null
		_update_count(t)
		_update_prompt()
	if _boss_pawn and is_instance_valid(_boss_pawn):
		# the bar belongs to the quest that fights this boss (a boss waiting under the dog bed while other
		# kitchen quests run should not hang over them)
		if _poll >= 0.09:
			var btag := str(_boss_pawn.get_meta("story_enemy", ""))
			var tq := director.tracked()
			var mine := false
			if not tq.is_empty():
				for bo in ((tq.quest as Dictionary).def as Dictionary).get("objectives", []):
					if str((bo as Dictionary).get("tag", "")) == btag:
						mine = true
			_boss.visible = mine
		_boss_bar.value = _boss_pawn.health_ratio()
		var shielded := _boss_pawn.has_meta("story_shield")
		if shielded != _boss_shielded:
			_boss_shielded = shielded
			_boss_bar.modulate = Color(0.55, 0.55, 0.6) if shielded else Color.WHITE
			_boss_name.text = tr(_boss_title) + ("   " + tr("(protected)") if shielded else "")
	_compass.queue_redraw()
	_way.queue_redraw()


func _update_count(t: Dictionary) -> void:
	var txt := ""
	var ri := director.race_info()
	if not ri.is_empty():
		txt = "%s   %d / %d" % [GameText.fmt_time(float(ri.left)), int(ri.cp), int(ri.n)]
	elif not t.is_empty():
		var o: Dictionary = t.obj
		match str(o.get("type", "")):
			"defeat":
				var n := director.enemies_left(str(o.get("tag", "")))
				if n > 1:
					txt = tr("%d left") % n
			"survive":
				txt = GameText.fmt_time(maxf(float(o.get("time", 30.0)) - float(t.quest.t), 0.0))
	_count.text = txt
	_count.visible = txt != ""


func _update_prompt() -> void:
	var txt := ""
	if director.dialogue and director.dialogue.is_blocking():
		txt = ""
	var up := director.dialogue != null and director.dialogue.is_playing()
	_prompt.offset_top = -330.0 if up else -250.0
	_prompt.offset_bottom = _prompt.offset_top + 36.0
	_prompt.text = txt


func _cam() -> Camera3D:
	var v := get_parent() as PlayerView
	return v.rig.camera if v and v.rig else null


func _draw_compass() -> void:
	var cam := _cam()
	if cam == null:
		return
	var w := _compass.size.x
	var h := 28.0
	_compass.draw_style_box(UiTheme.box(Color(0.1, 0.08, 0.2, 0.55), 12, 0, Color.WHITE, Vector2.ZERO), Rect2(0, 0, w, h))
	var fwd := -cam.global_basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	var f := UiTheme.font()
	# ticks every 45 degrees, letters on the cardinals (north = the window wall, -Z)
	for k in 8:
		var a := wrapf(TAU * k / 8.0 - yaw, -PI, PI)
		if absf(a) > 1.2:
			continue
		var x := w * 0.5 - a / 1.2 * w * 0.5
		var lbl: String = ["N", "", "W", "", "S", "", "E", ""][k]
		if lbl != "":
			_compass.draw_string(f, Vector2(x - 6, 21), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.DIM)
		else:
			_compass.draw_line(Vector2(x, 8), Vector2(x, 20), UiTheme.DIM, 2)
	if _target != null:
		var to: Vector3 = (_target as Vector3) - cam.global_position
		_dist = Vector2(to.x, to.z).length()
		var ta := atan2(-to.x, -to.z)
		var rel := wrapf(ta - yaw, -PI, PI)
		var x2 := w * 0.5 - clampf(rel, -1.2, 1.2) / 1.2 * w * 0.5
		var col := UiTheme.YELLOW
		_diamond(_compass, Vector2(x2, 14), 9.0, col)
		var cm := int(round(_dist * 2.8 / 10.0) * 10.0)
		var dtxt := ("%d cm" % cm) if cm < 1000 else ("%.1f m" % (cm / 100.0))
		_compass.draw_string(f, Vector2(x2 - 30, 46), dtxt, HORIZONTAL_ALIGNMENT_CENTER, 60, 15, UiTheme.CREAM)


func _draw_waypoint() -> void:
	var cam := _cam()
	if cam == null or _target == null:
		return
	var p: Vector3 = _target
	if cam.is_position_behind(p):
		return
	var sp := cam.unproject_position(p)
	var vp := get_viewport_rect().size
	if sp.x < 0 or sp.y < 0 or sp.x > vp.x or sp.y > vp.y:
		return
	var d := cam.global_position.distance_to(p)
	if d < 4.0:
		return
	var s := clampf(14.0 - d * 0.05, 7.0, 14.0)
	var bob := sin(Time.get_ticks_msec() / 260.0) * 3.0
	_diamond(_way, sp + Vector2(0, bob), s + 2.0, Color(0.1, 0.08, 0.2, 0.6))
	_diamond(_way, sp + Vector2(0, bob), s, UiTheme.YELLOW)


func _diamond(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.75, 0), c + Vector2(0, r), c + Vector2(-r * 0.75, 0)]), col)


var _merge := {}       ## kind -> [panel, label, tween]: one updating toast per kind for rapid finds


func _add_toast(text: String, kind: String) -> void:
	if kind == "collect" and _merge.has(kind) and is_instance_valid(_merge[kind][0]):
		# several finds in a row: the same toast updates instead of stacking
		var mp: PanelContainer = _merge[kind][0]
		(_merge[kind][1] as Label).text = tr(text)
		var old_tw: Tween = _merge[kind][2]
		if old_tw:
			old_tw.kill()
		mp.modulate.a = 1.0
		MenuButtons.pop(mp, 0.06)
		var tw2 := mp.create_tween()
		tw2.tween_interval(3.6)
		tw2.tween_property(mp, "modulate:a", 0.0, 0.5)
		tw2.tween_callback(mp.queue_free)
		_merge[kind][2] = tw2
		return
	var col: Color = {"quest": UiTheme.YELLOW, "side": UiTheme.TEAL, "done": UiTheme.GREEN, "item": UiTheme.ORANGE,
		"collect": UiTheme.PINK, "unlock": UiTheme.BLUE, "fail": UiTheme.RED, "medal": UiTheme.YELLOW}.get(kind, UiTheme.LILAC)
	var head: String = {"quest": "New quest", "side": "Side quest", "done": "Quest complete", "unlock": "Possession unlocked", "medal": "Challenges"}.get(kind, "")
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.2, 0.85), 14, 3, col, Vector2(16, 8)))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	pc.add_child(vb)
	if head != "":
		var hl := UiTheme.label(14, HORIZONTAL_ALIGNMENT_RIGHT, 3, true)
		hl.text = head
		hl.add_theme_color_override("font_color", col)
		vb.add_child(hl)
	var l := UiTheme.label(20, HORIZONTAL_ALIGNMENT_RIGHT, 5)
	l.text = tr(text)
	vb.add_child(l)
	_toasts.add_child(pc)
	pc.modulate.a = 0.0
	var tw := pc.create_tween()
	tw.tween_property(pc, "modulate:a", 1.0, 0.25)
	tw.tween_interval(3.6)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.tween_callback(pc.queue_free)
	if kind == "collect":
		_merge[kind] = [pc, l, tw]
	while _toasts.get_child_count() > 4:
		_toasts.get_child(0).free()


func _show_title(title: String, sub: String) -> void:
	_title_l.text = tr(title)
	_sub_l.text = tr(sub)
	_title.pivot_offset = _title.size * 0.5
	var tw := create_tween()
	tw.tween_property(_title, "modulate:a", 1.0, 0.6)
	tw.tween_interval(2.2)
	tw.tween_property(_title, "modulate:a", 0.0, 0.8)


func _on_boss(pawn: Pawn, name: String) -> void:
	_boss_pawn = pawn
	_boss.visible = pawn != null
	_boss_title = name
	_boss_shielded = false
	_boss_bar.modulate = Color.WHITE
	_boss_name.text = tr(name)
