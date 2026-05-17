extends Control

@onready var main_panel: Control = $MainPanel
@onready var character_panel: Control = $CharacterPanel
@onready var weapon_panel: Control = $WeaponPanel
@onready var bots_panel: Control = $BotsPanel

@onready var char_rotator: Node3D = $CharacterPanel/PreviewContainer/SubViewport/Rotator
@onready var char_name_label: Label = $CharacterPanel/NameLabel

@onready var weap_rotator: Node3D = $WeaponPanel/PreviewContainer/SubViewport/Rotator
@onready var weap_name_label: Label = $WeaponPanel/NameLabel

@onready var bot_slider: HSlider = $BotsPanel/BotSlider
@onready var bot_count_label: Label = $BotsPanel/CountLabel

const HOVER_SOUND := preload("res://assets/kenney_interface-sounds/Audio/click_001.ogg")
const CLICK_SOUND := preload("res://assets/kenney_interface-sounds/Audio/confirmation_002.ogg")

var _current_char_model: Node = null
var _current_weap_model: Node = null
var _audio: AudioStreamPlayer


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	_show_panel(main_panel)
	bot_slider.min_value = GameConfig.MIN_BOTS
	bot_slider.max_value = GameConfig.MAX_BOTS
	bot_slider.value = GameConfig.bot_count
	bot_slider.step = 1
	bot_slider.value_changed.connect(_on_bot_slider_changed)
	_update_bot_count_label()
	_update_character_preview()
	_update_weapon_preview()
	_wire_buttons()


func _wire_buttons() -> void:
	$MainPanel/Buttons/NewGameButton.pressed.connect(_on_new_game_pressed)
	$MainPanel/Buttons/QuitButton.pressed.connect(_on_quit_pressed)

	$CharacterPanel/PrevButton.pressed.connect(_on_char_prev_pressed)
	$CharacterPanel/NextButton.pressed.connect(_on_char_next_pressed)
	$CharacterPanel/ContinueButton.pressed.connect(_on_char_continue_pressed)
	$CharacterPanel/BackButton.pressed.connect(_on_back_to_main_pressed)

	$WeaponPanel/PrevButton.pressed.connect(_on_weap_prev_pressed)
	$WeaponPanel/NextButton.pressed.connect(_on_weap_next_pressed)
	$WeaponPanel/ContinueButton.pressed.connect(_on_weap_continue_pressed)
	$WeaponPanel/BackButton.pressed.connect(_on_back_to_char_pressed)

	$BotsPanel/StartButton.pressed.connect(_on_start_pressed)
	$BotsPanel/BackButton.pressed.connect(_on_back_to_weap_pressed)


func _process(delta: float) -> void:
	if character_panel.visible and char_rotator:
		char_rotator.rotate_y(delta * 0.5)
	if weapon_panel.visible and weap_rotator:
		weap_rotator.rotate_y(delta * 0.7)


func _show_panel(panel: Control) -> void:
	main_panel.visible = panel == main_panel
	character_panel.visible = panel == character_panel
	weapon_panel.visible = panel == weapon_panel
	bots_panel.visible = panel == bots_panel


func _play_click() -> void:
	_audio.stream = CLICK_SOUND
	_audio.play()


func _on_new_game_pressed() -> void:
	_play_click()
	_show_panel(character_panel)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_char_prev_pressed() -> void:
	_play_click()
	GameConfig.character_index = (GameConfig.character_index - 1 + GameConfig.CHARACTER_PATHS.size()) % GameConfig.CHARACTER_PATHS.size()
	_update_character_preview()


func _on_char_next_pressed() -> void:
	_play_click()
	GameConfig.character_index = (GameConfig.character_index + 1) % GameConfig.CHARACTER_PATHS.size()
	_update_character_preview()


func _on_char_continue_pressed() -> void:
	_play_click()
	_show_panel(weapon_panel)


func _update_character_preview() -> void:
	if _current_char_model and is_instance_valid(_current_char_model):
		_current_char_model.queue_free()
	_current_char_model = null
	var scene: PackedScene = load(GameConfig.character_path)
	if scene:
		var inst: Node = scene.instantiate()
		char_rotator.add_child(inst)
		_current_char_model = inst
	char_name_label.text = GameConfig.character_label()


func _on_weap_prev_pressed() -> void:
	_play_click()
	GameConfig.weapon_index = (GameConfig.weapon_index - 1 + GameConfig.WEAPON_PATHS.size()) % GameConfig.WEAPON_PATHS.size()
	_update_weapon_preview()


func _on_weap_next_pressed() -> void:
	_play_click()
	GameConfig.weapon_index = (GameConfig.weapon_index + 1) % GameConfig.WEAPON_PATHS.size()
	_update_weapon_preview()


func _on_weap_continue_pressed() -> void:
	_play_click()
	_show_panel(bots_panel)


func _update_weapon_preview() -> void:
	if _current_weap_model and is_instance_valid(_current_weap_model):
		_current_weap_model.queue_free()
	_current_weap_model = null
	var scene: PackedScene = load(GameConfig.weapon_path)
	if scene:
		var inst: Node = scene.instantiate()
		if inst is Node3D:
			(inst as Node3D).scale = Vector3.ONE * 2.6
		weap_rotator.add_child(inst)
		_current_weap_model = inst
	weap_name_label.text = GameConfig.weapon_label()


func _on_bot_slider_changed(value: float) -> void:
	GameConfig.bot_count = int(value)
	_update_bot_count_label()


func _update_bot_count_label() -> void:
	bot_count_label.text = "%d bot%s" % [GameConfig.bot_count, "s" if GameConfig.bot_count != 1 else ""]


func _on_start_pressed() -> void:
	_play_click()
	var err := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		printerr("[MainMenu] change_scene_to_file failed with error: ", err)


func _on_back_to_main_pressed() -> void:
	_play_click()
	_show_panel(main_panel)


func _on_back_to_char_pressed() -> void:
	_play_click()
	_show_panel(character_panel)


func _on_back_to_weap_pressed() -> void:
	_play_click()
	_show_panel(weapon_panel)
