class_name ActionRow
extends SettingRow
## Row that runs something when accepted:  Title  ................  [ Button text ]

signal pressed

var button_text := ""
var button_color := UiTheme.LILAC
var _pill: Button


static func make(t: String, btn: String, color := UiTheme.LILAC) -> ActionRow:
	var r := ActionRow.new()
	r.title = t
	r.name = t.validate_node_name()
	r.button_text = btn
	r.button_color = color
	return r


func _ready() -> void:
	_build_title()
	_pill = Button.new()
	_pill.text = button_text
	_pill.focus_mode = Control.FOCUS_NONE
	_pill.custom_minimum_size = Vector2(250, 38)
	_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiTheme.style_button(_pill, button_color, 19)
	_pill.pressed.connect(func() -> void:
		grab_focus()
		activate())
	add_child(_pill)
	super._ready()


func set_button_text(t: String) -> void:
	button_text = t
	if _pill:
		_pill.text = t


func nudge(_d: int) -> void:
	pass


func activate() -> void:
	if disabled:
		return
	UiTheme.sound("ui_select", -6.0)
	MenuButtons.pop(_pill, 0.08)
	pressed.emit()
