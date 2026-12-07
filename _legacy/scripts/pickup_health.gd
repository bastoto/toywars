extends Area3D

@export var min_heal := 10
@export var max_heal := 20

@onready var visual: Node3D = $Visual

const PICKUP_SOUND := preload("res://assets/kenney_interface-sounds/Audio/confirmation_001.ogg")

var _t: float = 0.0
var _base_y: float = 0.0
var _consumed := false


func _ready() -> void:
	add_to_group("health_pickups")
	_base_y = visual.position.y
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	visual.position.y = _base_y + sin(_t * 2.2) * 0.14
	visual.rotate_y(delta * 1.6)


func _on_body_entered(body: Node) -> void:
	if _consumed:
		return
	if not body.has_method("heal"):
		return
	if "health" in body and "max_health" in body and body.health >= body.max_health:
		return
	_consumed = true
	var amount: int = randi_range(min_heal, max_heal)
	body.heal(amount)
	_play_sound()
	visual.visible = false
	set_deferred("monitoring", false)
	await get_tree().create_timer(0.6).timeout
	queue_free()


func _play_sound() -> void:
	var audio := AudioStreamPlayer3D.new()
	audio.stream = PICKUP_SOUND
	audio.unit_size = 12.0
	audio.max_distance = 40.0
	get_tree().current_scene.add_child(audio)
	audio.global_position = global_position
	audio.play()
	audio.finished.connect(audio.queue_free)
