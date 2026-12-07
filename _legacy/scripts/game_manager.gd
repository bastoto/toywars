extends Node

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const BOT_SCENE := preload("res://scenes/characters/bot.tscn")
const HEALTH_PICKUP_SCENE := preload("res://scenes/pickups/pickup_health.tscn")
const AMMO_PICKUP_SCENE := preload("res://scenes/pickups/pickup_ammo.tscn")
const BUS_SCENE := preload("res://scenes/vehicles/bus.tscn")

const BUS_SPAWN: Vector3 = Vector3(10, 0, 14)

const SPAWN_POINTS: Array[Vector3] = [
	Vector3(0, 1.2, 0),
	Vector3(20, 1.2, 8),
	Vector3(20, 1.2, -3),
	Vector3(-20, 1.2, 8),
	Vector3(-20, 1.2, -3),
	Vector3(0, 1.2, 19),
	Vector3(0, 1.2, -19),
	Vector3(-2, 1.2, 16),
	Vector3(2, 1.2, -16),
	Vector3(6, 1.2, -2),
	Vector3(-6, 1.2, 2),
	Vector3(-15, 1.2, 19),
]

const HEALTH_PICKUP_POSITIONS: Array[Vector3] = [
	Vector3(5, 0, 8),
	Vector3(-12, 0, 6),
	Vector3(7, 0, -15),
	Vector3(-18, 0, -8),
	Vector3(16, 0, 13),
]

const AMMO_PICKUP_POSITIONS: Array[Vector3] = [
	Vector3(-5, 0, -3),
	Vector3(8, 0, -10),
	Vector3(-10, 0, 16),
	Vector3(14, 0, -3),
	Vector3(-15, 0, 0),
	Vector3(0, 0, 12),
]

const SPAWN_QUERY_MASK := 3

@export var player_respawn_delay := 3.0
@export var bot_respawn_delay := 5.0
@export var pickup_respawn_delay := 14.0

var player: CharacterBody3D
var spawn_root: Node3D
var _used_initial_spawns: Array[Vector3] = []
var _spawn_query_shape: CapsuleShape3D


func _ready() -> void:
	spawn_root = get_parent() as Node3D
	add_to_group("game_manager")
	_spawn_query_shape = CapsuleShape3D.new()
	_spawn_query_shape.radius = 0.55
	_spawn_query_shape.height = 1.9
	call_deferred("_start_match")


func _start_match() -> void:
	_spawn_player()
	_spawn_bots()
	_spawn_pickups()
	_spawn_bus()


func _spawn_bus() -> void:
	var bus: Node3D = BUS_SCENE.instantiate()
	spawn_root.add_child(bus)
	bus.global_position = BUS_SPAWN


func _spawn_player() -> void:
	var inst: Node = PLAYER_SCENE.instantiate()
	spawn_root.add_child(inst)
	player = inst
	var pos := _find_safe_spawn(_used_initial_spawns)
	_used_initial_spawns.append(pos)
	player.global_position = pos
	player.died.connect(_on_player_died)


func _spawn_bots() -> void:
	var count: int = clampi(GameConfig.bot_count, GameConfig.MIN_BOTS, GameConfig.MAX_BOTS)
	for i in count:
		var pos := _find_safe_spawn(_used_initial_spawns)
		_used_initial_spawns.append(pos)
		_spawn_one_bot(pos)


func _spawn_one_bot(pos: Vector3) -> void:
	var bot: Node = BOT_SCENE.instantiate()
	spawn_root.add_child(bot)
	bot.global_position = pos
	bot.died.connect(_on_bot_died)


func _spawn_pickups() -> void:
	for pos in HEALTH_PICKUP_POSITIONS:
		_spawn_health_pickup(pos)
	for pos in AMMO_PICKUP_POSITIONS:
		_spawn_ammo_pickup(pos)


func _spawn_health_pickup(pos: Vector3) -> void:
	var p: Node3D = HEALTH_PICKUP_SCENE.instantiate()
	spawn_root.add_child(p)
	p.global_position = pos
	p.tree_exited.connect(_on_health_pickup_consumed.bind(pos))


func _spawn_ammo_pickup(pos: Vector3) -> void:
	var p: Node3D = AMMO_PICKUP_SCENE.instantiate()
	spawn_root.add_child(p)
	p.global_position = pos
	p.tree_exited.connect(_on_ammo_pickup_consumed.bind(pos))


func _on_health_pickup_consumed(pos: Vector3) -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(pickup_respawn_delay).timeout
	if is_inside_tree():
		_spawn_health_pickup(pos)


func _on_ammo_pickup_consumed(pos: Vector3) -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(pickup_respawn_delay).timeout
	if is_inside_tree():
		_spawn_ammo_pickup(pos)


func _on_player_died() -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(player_respawn_delay).timeout
	if is_instance_valid(player) and is_inside_tree():
		var pos := _find_safe_spawn([])
		player.respawn_at(pos)


func _on_bot_died(_bot) -> void:
	if not is_inside_tree():
		return
	await get_tree().create_timer(bot_respawn_delay).timeout
	if is_inside_tree():
		_spawn_one_bot(_find_safe_spawn([]))


func _find_safe_spawn(used: Array[Vector3]) -> Vector3:
	var space := spawn_root.get_world_3d().direct_space_state
	var shuffled := SPAWN_POINTS.duplicate()
	shuffled.shuffle()
	for pos in shuffled:
		if used.has(pos):
			continue
		if _is_spawn_clear(space, pos):
			return pos
	for pos in shuffled:
		if _is_spawn_clear(space, pos):
			return pos
	return SPAWN_POINTS[0]


func _is_spawn_clear(space: PhysicsDirectSpaceState3D, pos: Vector3) -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _spawn_query_shape
	params.transform = Transform3D(Basis(), pos)
	params.collision_mask = SPAWN_QUERY_MASK
	var hits := space.intersect_shape(params, 1)
	return hits.is_empty()
