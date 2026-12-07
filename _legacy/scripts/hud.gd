extends CanvasLayer

@onready var player: CharacterBody3D = get_parent()
@onready var weapon: Node3D = get_parent().get_node("Head/Camera3D/WeaponHolder/Weapon")
@onready var health_label: Label = $HealthLabel
@onready var ammo_label: Label = $AmmoLabel
@onready var interact_prompt: Label = $InteractPrompt
@onready var vignette: ColorRect = $HitVignette

var _vignette_mat: ShaderMaterial
var _vignette_tween: Tween


func _ready() -> void:
	_vignette_mat = vignette.material as ShaderMaterial
	if _vignette_mat:
		_vignette_mat.set_shader_parameter("intensity", 0.0)
	if player:
		if player.has_signal("damaged"):
			player.damaged.connect(_on_player_damaged)
		if player.has_signal("died"):
			player.died.connect(_on_player_died)


func _process(_delta: float) -> void:
	if player:
		health_label.text = "HP %d" % player.health
		var show_prompt: bool = player.nearby_vehicle != null and player.current_vehicle == null
		if show_prompt != interact_prompt.visible:
			interact_prompt.visible = show_prompt
	if weapon:
		ammo_label.text = "%d / %d" % [weapon.ammo, weapon.reserve_ammo]


func _on_player_damaged(_remaining: int) -> void:
	if _vignette_mat == null:
		return
	if _vignette_tween:
		_vignette_tween.kill()
	_vignette_mat.set_shader_parameter("intensity", 0.85)
	_vignette_tween = create_tween()
	_vignette_tween.tween_property(_vignette_mat, "shader_parameter/intensity", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_player_died() -> void:
	if _vignette_mat == null:
		return
	if _vignette_tween:
		_vignette_tween.kill()
	_vignette_mat.set_shader_parameter("intensity", 1.0)
