class_name StoryMenu
extends Control
## Main menu > Story: three save slots. Each shows the chapter, play time, collectibles and when it
## was saved, with Continue / New game / Delete. New game asks for a difficulty.

var menu: Node = null
var _rows: VBoxContainer
var _first: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cc)
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiTheme.panel_box(0.93))
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	pc.add_child(vb)
	var t := UiTheme.label(52, HORIZONTAL_ALIGNMENT_CENTER, 10)
	t.text = "STORY"
	t.add_theme_color_override("font_color", UiTheme.TEAL)
	vb.add_child(t)
	var sub := UiTheme.para(19, UiTheme.DIM)
	sub.text = "The Winding Key · one week in the apartment, one tiny soldier with a spark."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 10)
	vb.add_child(_rows)
	_build_rows()
	vb.add_child(HintBar.make([HintBar.accept(), HintBar.back()], 26))


func hints() -> Array:
	return [HintBar.accept(), HintBar.back()]


func focus_default() -> void:
	if _first:
		_first.grab_focus()


func _build_rows() -> void:
	for c in _rows.get_children():
		c.queue_free()
	_first = null
	for i in StoryState.SLOTS:
		var info := StoryState.peek(i)
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UiTheme.box(Color(0.18, 0.14, 0.32, 0.9), 16, 2, Color(1, 1, 1, 0.15), Vector2(16, 10)))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		row.add_child(hb)
		var lv := VBoxContainer.new()
		lv.custom_minimum_size.x = 380
		lv.add_theme_constant_override("separation", -2)
		hb.add_child(lv)
		var name := UiTheme.label(24, HORIZONTAL_ALIGNMENT_LEFT, 5)
		name.text = tr("Slot %d") % (i + 1)
		name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		lv.add_child(name)
		var det := UiTheme.label(17, HORIZONTAL_ALIGNMENT_LEFT, 3, true)
		det.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		det.add_theme_color_override("font_color", UiTheme.DIM)
		if bool(info.get("exists", false)):
			var ch := StoryData.chapter(int(info.chapter))
			det.text = "%s %d: %s  ·  %s  ·  %s %d" % [tr("Chapter"), int(info.chapter), tr(str(ch.get("title", ""))),
				_fmt_time(float(info.play_time)), tr("finds"), int(info.collect_n)]
		else:
			det.text = tr("Empty")
		lv.add_child(det)
		if bool(info.get("exists", false)):
			var cont := MenuButtons.small_button("Continue", UiTheme.GREEN, 150)
			cont.pressed.connect(func() -> void: StoryLaunch.start(i, false))
			hb.add_child(cont)
			if _first == null:
				_first = cont
		var nb := MenuButtons.small_button("New game", UiTheme.YELLOW, 150)
		nb.pressed.connect(_new_game.bind(i, bool(info.get("exists", false))))
		hb.add_child(nb)
		if _first == null:
			_first = nb
		if bool(info.get("exists", false)):
			var db := MenuButtons.small_button("Delete", UiTheme.RED, 120)
			db.pressed.connect(_delete.bind(i))
			hb.add_child(db)
		_rows.add_child(row)
	if is_inside_tree():
		focus_default.call_deferred()


func _fmt_time(sec: float) -> String:
	var mins := int(sec / 60.0)
	return "%dh%02d" % [mins / 60, mins % 60]


func _new_game(slot: int, overwrite: bool) -> void:
	var d := ToyDialog.ask(self, "New game", "Choose a difficulty." + ("\n" + tr("This replaces the save in this slot.") if overwrite else ""),
		["Easy", "Normal", "Hard"], [UiTheme.GREEN, UiTheme.YELLOW, UiTheme.RED])
	d.chosen.connect(func(k: int) -> void:
		if k >= 0:
			StoryState.delete_slot(slot)
			StoryState.set_current(null)
			StoryLaunch.start(slot, true, k))


func _delete(slot: int) -> void:
	var d := ToyDialog.ask(self, "Delete this save?", "Your progress in this slot will be lost.", ["Delete", "Keep"], [UiTheme.RED, UiTheme.GREEN], 1)
	d.chosen.connect(func(k: int) -> void:
		if k == 0:
			StoryState.delete_slot(slot)
			if StoryState.current() and StoryState.current().slot == slot:
				StoryState.set_current(null)
			_build_rows())
