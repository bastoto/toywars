class_name StoryJournal
extends Control
## Pause menu > Journal. Three tabs (LB/RB, Q/E or click): Quests (the main quest and side quests
## with their current objectives, done ones ticked), Map (the apartment at a glance: where you are,
## where the objective is, finds per room) and Finds (lost soldiers, watch parts, stickers).

signal closed

var _tab := 0
var _body: Control
var _tabs: HBoxContainer
var _age := 0.0
const TABS := ["Quests", "Challenges", "Map", "Finds"]
## The apartment schematic (docs/STORY.md §4), in map units: [x, y, w, h].
const ROOMS := {
	"bedroom": [0, 40, 150, 110], "hallway": [160, 70, 330, 60], "kitchen": [500, 30, 160, 100],
	"bathroom": [250, 0, 120, 60], "living_room": [200, 140, 460, 150],
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = UiTheme.theme()
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(cc)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.96))
	pc.custom_minimum_size = Vector2(900, 560)
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pc.add_child(vb)
	var t := UiTheme.label(44, HORIZONTAL_ALIGNMENT_CENTER, 8)
	t.text = "JOURNAL"
	t.add_theme_color_override("font_color", UiTheme.YELLOW)
	vb.add_child(t)
	_tabs = HBoxContainer.new()
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override("separation", 10)
	vb.add_child(_tabs)
	for i in TABS.size():
		var b := MenuButtons.small_button(TABS[i], UiTheme.LILAC, 160)
		b.pressed.connect(_set_tab.bind(i))
		_tabs.add_child(b)
	_body = MarginContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_body)
	vb.add_child(HintBar.make([HintBar.tabs(), HintBar.back()], 24))
	_set_tab(0)


func _set_tab(i: int) -> void:
	_tab = (i + TABS.size()) % TABS.size()
	for k in _tabs.get_child_count():
		var b := _tabs.get_child(k) as Button
		UiTheme.style_button(b, UiTheme.YELLOW if k == _tab else UiTheme.LILAC, 20)
	for c in _body.get_children():
		c.queue_free()
	match _tab:
		0: _body.add_child(_quests())
		1: _body.add_child(_challenges())
		2: _body.add_child(_map())
		3: _body.add_child(_finds())
	(_tabs.get_child(_tab) as Button).grab_focus.call_deferred()


func _process(delta: float) -> void:
	_age += delta


func _unhandled_input(event: InputEvent) -> void:
	if _age < 0.2:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		UiTheme.sound("ui_back", -6.0)
		closed.emit()
		queue_free()
		return
	var left: bool = (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_LEFT_SHOULDER) \
		or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q)
	var right: bool = (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_RIGHT_SHOULDER) \
		or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E)
	if left or right:
		get_viewport().set_input_as_handled()
		UiTheme.sound("ui_move", -8.0)
		_set_tab(_tab + (1 if right else -1))


func _dir() -> StoryDirector:
	return StoryDirector.of_match()


func _quests() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)
	var d := _dir()
	if d == null:
		return sc
	var ch := UiTheme.label(22, HORIZONTAL_ALIGNMENT_LEFT, 4)
	ch.text = "%s  ·  %s" % [tr(str(d.chap.get("title", ""))), tr(str(d.chap.get("subtitle", "")))]
	ch.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ch.add_theme_color_override("font_color", UiTheme.TEAL)
	vb.add_child(ch)
	var shown := {}
	for q in d.active:
		_quest_row(vb, q.def, q.i, false)
		shown[q.id] = true
	for qid in d.state.quests:
		if shown.has(qid) or str(d.state.quests[qid].get("status", "")) != "done":
			continue
		var def := StoryData.quest(str(qid))
		if not def.is_empty() and def.has("title"):
			_quest_row(vb, def, 999, true)
	return sc


func _quest_row(vb: VBoxContainer, def: Dictionary, obj_i: int, done: bool) -> void:
	var main := bool(def.get("main", false))
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.18, 0.14, 0.32, 0.7 if not done else 0.35), 12, 0, Color.WHITE, Vector2(14, 8)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	pc.add_child(v)
	var t := UiTheme.label(21, HORIZONTAL_ALIGNMENT_LEFT, 4)
	t.text = ("✔ " if done else ("★ " if main else "◆ ")) + tr(str(def.get("title", "")))
	t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	t.add_theme_color_override("font_color", UiTheme.DIM if done else (UiTheme.YELLOW if main else UiTheme.TEAL))
	v.add_child(t)
	if def.has("desc") and not done:
		var ds := UiTheme.para(16, UiTheme.DIM)
		ds.text = tr(str(def.desc))
		v.add_child(ds)
	if not done:
		var objs: Array = def.get("objectives", [])
		for k in mini(obj_i + 1, objs.size()):
			var o: Dictionary = objs[k]
			if str(o.get("text", "")) == "":
				continue
			var l := UiTheme.label(17, HORIZONTAL_ALIGNMENT_LEFT, 3, true)
			l.text = ("   ✔ " if k < obj_i else "   ▶ ") + tr(str(o.text))
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			l.add_theme_color_override("font_color", UiTheme.DIM if k < obj_i else UiTheme.CREAM)
			v.add_child(l)
	vb.add_child(pc)


## Challenges (side quests with medals): best result, medal, the targets, and a retry button.
func _challenges() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)
	var d := _dir()
	if d == null:
		return sc
	var ids: Array = (d.state.flags.get("challenges", {}) as Dictionary).keys()
	for cid in d.challenge_index: # free play: every challenge, played or not, can be started from here
		if not (cid in ids):
			ids.append(cid)
	for q in d.active:
		if q.def.has("medals") and not (q.id in ids):
			ids.append(q.id)
	if ids.is_empty():
		var l := UiTheme.para(18, UiTheme.DIM)
		l.text = tr("No challenge played yet. Friends around the apartment have some for you.")
		vb.add_child(l)
		return sc
	var cols := {"gold": UiTheme.YELLOW, "silver": Color(0.85, 0.88, 0.95), "bronze": Color(0.85, 0.55, 0.3), "": UiTheme.DIM}
	for id in ids:
		var def := StoryData.quest(str(id))
		if def.is_empty():
			continue
		var rec: Dictionary = (d.state.flags.get("challenges", {}) as Dictionary).get(id, {})
		var unit := str((def.medals as Dictionary).get("unit", (def.medals as Dictionary).get("by", "time")))
		var by_time := str(rec.get("by", "score" if unit in ["score", "points"] else "time")) == "time"
		var md := str(rec.get("medal", ""))
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.18, 0.14, 0.32, 0.7), 12, 0, Color.WHITE, Vector2(14, 8)))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		pc.add_child(h)
		var dot := UiTheme.label(30, HORIZONTAL_ALIGNMENT_CENTER, 4)
		dot.text = "●" if md != "" else "○"
		dot.add_theme_color_override("font_color", cols.get(md, UiTheme.DIM))
		h.add_child(dot)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(v)
		var t := UiTheme.label(21, HORIZONTAL_ALIGNMENT_LEFT, 4)
		t.text = tr(str(def.get("title", id)))
		t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		t.add_theme_color_override("font_color", UiTheme.TEAL)
		v.add_child(t)
		var m: Dictionary = def.medals
		var info := UiTheme.label(16, HORIZONTAL_ALIGNMENT_LEFT, 3)
		info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var best := (tr("Best: %s") % StoryDirector.result_text(float(rec["best"]), by_time) + "    ") if rec.has("best") else ""
		info.text = best + tr("Gold %s · Silver %s · Bronze %s") % [StoryDirector.result_text(float(m.get("gold", 0)), by_time),
			StoryDirector.result_text(float(m.get("silver", 0)), by_time), StoryDirector.result_text(float(m.get("bronze", 0)), by_time)]
		info.add_theme_color_override("font_color", UiTheme.CREAM)
		v.add_child(info)
		var b := MenuButtons.small_button(tr("Retry"), UiTheme.LILAC, 140)
		b.pressed.connect(func() -> void:
			UiTheme.sound("ui_select", -6.0)
			var pm := get_parent()
			closed.emit()
			queue_free()
			d.retry_challenge.call_deferred(str(id))
			if pm != null and pm.has_signal("resume_pressed"):
				pm.emit_signal.call_deferred("resume_pressed")) # straight back into the game
		h.add_child(b)
		vb.add_child(pc)
	return sc


func _map() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(840, 400)
	c.draw.connect(_draw_map.bind(c))
	return c


func _draw_map(c: Control) -> void:
	var d := _dir()
	var here := d.state.room if d else "bedroom"
	var f := UiTheme.font()
	var obj_room := ""
	if d:
		var t := d.tracked()
		if not t.is_empty():
			obj_room = str((t.obj as Dictionary).get("marker", "")).get_slice(".", 0)
	var off := Vector2(80, 40)
	var counts := _room_counts()
	for r in ROOMS:
		var a: Array = ROOMS[r]
		var rect := Rect2(off + Vector2(a[0], a[1]), Vector2(a[2], a[3]))
		var col := Color(0.24, 0.2, 0.42) if r != here else Color(0.25, 0.5, 0.4)
		c.draw_style_box(UiTheme.box(col, 10, 3, UiTheme.TEAL if r == here else Color(1, 1, 1, 0.25), Vector2.ZERO), rect)
		var nm := tr(MapLibrary.display_name(r) if r != "hallway" else "Hallway")
		c.draw_string(f, rect.position + Vector2(10, 26), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.CREAM)
		if counts.has(r):
			c.draw_string(f, rect.position + Vector2(10, 48), "%d / %d" % [counts[r][0], counts[r][1]], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.PINK)
			if d and d.state.flags.has("set_done:" + r): # every find of the room: a gold star
				c.draw_string(f, rect.position + Vector2(rect.size.x - 30, 28), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UiTheme.YELLOW)
		if r == here:
			c.draw_circle(rect.get_center() + Vector2(0, 12), 9, UiTheme.GREEN)
			c.draw_string(f, rect.get_center() + Vector2(14, 18), tr("You"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.GREEN)
		if r == obj_room:
			var s := rect.get_center() + Vector2(rect.size.x * 0.3, -6)
			c.draw_colored_polygon(PackedVector2Array([s + Vector2(0, -12), s + Vector2(9, 0), s + Vector2(0, 12), s + Vector2(-9, 0)]), UiTheme.YELLOW)
	c.draw_string(f, Vector2(80, 380), tr("Pink: finds collected / hidden in the room.  Yellow: your objective."), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.DIM)


func _room_counts() -> Dictionary:
	var out := {}
	var d := _dir()
	var all := StoryData.collectibles()
	for cat in all:
		if not (all[cat] is Array):
			continue # "sets" (room prizes) is not a category
		for c in all[cat]:
			var r := str(c.get("room", ""))
			if r == "":
				continue
			if not out.has(r):
				out[r] = [0, 0]
			out[r][1] += 1
			if d and str(c.get("id", "")) in (d.state.collectibles.get(cat, []) as Array):
				out[r][0] += 1
	return out


func _finds() -> Control:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 14)
	sc.add_child(vb)
	var d := _dir()
	var all := StoryData.collectibles()
	var info := {"soldier": ["The Lost Platoon", "Pip's old bucket spilled years ago. Bring them home to the toy chest.", UiTheme.GREEN],
		"page": ["Grandpa's Journal", "Pages from Grandpa Jules's workshop journal, scattered through the apartment. Read in order, they tell how Lumen was made.", UiTheme.TEAL],
		"gear": ["Grandpa's Watch Parts", "Gears and springs from Grandpa Jules's pocket watch, each with a note.", UiTheme.YELLOW],
		"sticker": ["Noa's Stickers", "Noa's little drawings, stuck where you'd least expect.", UiTheme.PINK]}
	# hints: up to three finds still hidden in the room you are in
	if d:
		var here := d.state.room
		var hints: Array = []
		for cat in all:
			if not (all[cat] is Array):
				continue
			for c in all[cat]:
				if str(c.get("room", "")) == here and c.has("hint") and not (str(c.get("id", "")) in (d.state.collectibles.get(cat, []) as Array)):
					hints.append(tr(str(c.hint)))
		if not hints.is_empty():
			var hp := PanelContainer.new()
			hp.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.22, 0.2, 0.75), 12, 0, Color.WHITE, Vector2(16, 10)))
			var hv := VBoxContainer.new()
			hp.add_child(hv)
			var ht := UiTheme.label(20, HORIZONTAL_ALIGNMENT_LEFT, 4)
			ht.text = tr("Still hidden in this room")
			ht.add_theme_color_override("font_color", UiTheme.TEAL)
			hv.add_child(ht)
			for h in hints.slice(0, 3):
				var hl := UiTheme.para(16, UiTheme.CREAM)
				hl.text = "• " + str(h)
				hv.add_child(hl)
			vb.add_child(hp)
	for cat in ["soldier", "page", "gear", "sticker"]:
		var have := (d.state.collectibles.get(cat, []) as Array).size() if d else 0
		var total := (all.get(cat, []) as Array).size()
		if total == 0:
			continue
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UiTheme.box(Color(0.18, 0.14, 0.32, 0.7), 12, 0, Color.WHITE, Vector2(16, 10)))
		var v := VBoxContainer.new()
		pc.add_child(v)
		var t := UiTheme.label(24, HORIZONTAL_ALIGNMENT_LEFT, 5)
		t.text = "%s   %d / %d" % [tr(info[cat][0]), have, total]
		t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		t.add_theme_color_override("font_color", info[cat][2])
		v.add_child(t)
		var p := UiTheme.para(17, UiTheme.DIM)
		p.text = tr(info[cat][1])
		v.add_child(p)
		if (cat == "gear" or cat == "page") and d:
			for c in all.get(cat, []):
				if str(c.get("id", "")) in (d.state.collectibles.get(cat, []) as Array) and c.has("note"):
					var n := UiTheme.para(15, UiTheme.CREAM)
					n.text = "“" + tr(str(c.note)) + "”"
					v.add_child(n)
		vb.add_child(pc)
	return sc
