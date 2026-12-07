extends StaticBody3D

@export var max_health := 75
@export var flash_duration := 0.12

var health: int

var _flash_remaining := 0.0
var _flash_material: StandardMaterial3D
var _mesh_instances: Array[MeshInstance3D] = []


func _ready() -> void:
	health = max_health
	_flash_material = StandardMaterial3D.new()
	_flash_material.albedo_color = Color(1.0, 0.2, 0.2)
	_flash_material.emission_enabled = true
	_flash_material.emission = Color(1.0, 0.2, 0.2)
	_flash_material.emission_energy_multiplier = 2.5
	_collect_meshes(self)


func _collect_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		_mesh_instances.append(node)
	for child in node.get_children():
		_collect_meshes(child)


func _process(delta: float) -> void:
	if _flash_remaining > 0.0:
		_flash_remaining -= delta
		if _flash_remaining <= 0.0:
			_set_flash(false)


func take_damage(amount: int) -> void:
	if health <= 0:
		return
	health = maxi(0, health - amount)
	_set_flash(true)
	_flash_remaining = flash_duration
	if health == 0:
		queue_free()


func _set_flash(on: bool) -> void:
	for mi in _mesh_instances:
		mi.material_override = _flash_material if on else null
