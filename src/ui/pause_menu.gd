class_name PauseMenu
extends Control
## In-match pause overlay (keyboard, mouse and gamepad navigable).

signal resume_pressed
signal quit_pressed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.04, 0.1, 0.55)
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(PRESET_CENTER)
	box.grow_horizontal = GROW_DIRECTION_BOTH
	box.grow_vertical = GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var title := Hud.make_label(56, HORIZONTAL_ALIGNMENT_CENTER, 10)
	title.text = "PAUSED"
	box.add_child(title)
	var resume := MenuButtons.big_button("Resume")
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	box.add_child(resume)
	var quit := MenuButtons.big_button("Quit to Menu")
	quit.pressed.connect(func() -> void: quit_pressed.emit())
	box.add_child(quit)
	resume.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		resume_pressed.emit()
		get_viewport().set_input_as_handled()
