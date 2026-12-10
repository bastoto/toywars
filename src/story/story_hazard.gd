extends Node3D
## A big moving thing in a set piece: the vacuum cleaner, the cat, Dad's slippers, a bath wave.
## It walks a loop of markers; a toy caught in its reach (and not tucked in a hiding spot) is sent back
## to the checkpoint by the "evade" objective. Story data: action `hazard {id, look, path, speed, radius,
## pause}`, `hazard_stop {id}`; objective `evade {hazard, marker, radius, hides, hide_radius}`.
## Loaded on demand (only the chapters that use one pay for the script).

var id := ""
var look := "vacuum"
var points: Array[Vector3] = []
var speed := 12.0
var radius := 9.0
var pause := 1.2          ## seconds it stops at each point (sniffing, turning)
var _i := 0
var _wait := 0.0
var _body: Node3D
var _t := 0.0


static func spawn(d: StoryDirector, a: Dictionary) -> Node3D:
	var h: Node3D = load("res://src/story/story_hazard.gd").new()
	h.id = str(a.get("id", "hazard"))
	h.look = str(a.get("look", "vacuum"))
	h.speed = float(a.get("speed", 12.0))
	h.radius = float(a.get("radius", 9.0))
	h.pause = float(a.get("pause", 1.2))
	for mk in a.get("path", []):
		h.points.append(d.ground_at(d.marker_pos(str(mk))))
	if h.points.is_empty():
		return null
	h.name = "Hazard_" + h.id
	d.m.world_root.add_child(h)
	h.global_position = h.points[0]
	h._build()
	return h


func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	match look:
		"cat":
			var fur := Mats.matte(Color(0.42, 0.36, 0.32))
			MeshGen.capsule(4.0, 20.0, fur, Vector3(0, 7, 0), _body).rotation.x = PI * 0.5
			MeshGen.sphere(4.2, fur, Vector3(0, 10, -11), _body)
			for x in [-2.2, 2.2]:
				MeshGen.cylinder(0.3, 3.2, fur, Vector3(x, 14.5, -11), _body, 0.05, 6)
				MeshGen.sphere(0.7, Mats.toy(Color(0.95, 0.85, 0.25), 0.2), Vector3(x * 0.7, 11, -14.6), _body)
			for p in [Vector3(-2.5, 0, -6), Vector3(2.5, 0, -6), Vector3(-2.5, 0, 6), Vector3(2.5, 0, 6)]:
				MeshGen.cylinder(1.1, 6.0, fur, p + Vector3(0, 3, 0), _body)
			MeshGen.cylinder(0.8, 14.0, fur, Vector3(0, 10, 13), _body).rotation.x = -0.9
		"slippers":
			var felt := Mats.matte(Color(0.55, 0.2, 0.25))
			for x in [-5.0, 5.0]:
				MeshGen.rbox(Vector3(7, 4, 20), 1.8, felt, Vector3(x, 2, 0), _body)
				MeshGen.cylinder(3.2, 30.0, Mats.matte(Color(0.25, 0.3, 0.45)), Vector3(x, 19, 4), _body)
		"wave":
			var water := Mats.toy(Color(0.6, 0.85, 1.0, 0.7), 0.1)
			MeshGen.capsule(3.0, 26.0, water, Vector3(0, 2, 0), _body).rotation.z = PI * 0.5
		_: # the vacuum cleaner: a round bot-vac on the floor, brushes spinning, a blue light
			var shell := Mats.toy(Color(0.2, 0.22, 0.26), 0.3)
			MeshGen.cylinder(9.0, 3.0, shell, Vector3(0, 2.0, 0), _body, -1.0, 32)
			MeshGen.cylinder(3.0, 0.6, Mats.emissive(Color(0.3, 0.6, 1.0), 2.0), Vector3(0, 3.8, 0), _body)
			for x in [-6.0, 6.0]:
				MeshGen.cylinder(2.2, 0.4, Mats.toy(Color(0.9, 0.9, 0.9), 0.5), Vector3(x, 0.5, -7), _body, -1.0, 8)


func _physics_process(delta: float) -> void:
	_t += delta
	if points.size() < 2:
		return
	if _wait > 0.0:
		_wait -= delta
		return
	var to := points[(_i + 1) % points.size()]
	var here := global_position
	var flat := Vector3(to.x - here.x, 0, to.z - here.z)
	var step := speed * delta
	if flat.length() <= step:
		global_position = to
		_i = (_i + 1) % points.size()
		_wait = pause
	else:
		global_position = Vector3(here.x, lerpf(here.y, to.y, 0.1), here.z) + flat.normalized() * step
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), minf(delta * 6.0, 1.0))
	if look == "vacuum" and _body:
		_body.rotation.y += delta * 0.6
	if look == "cat" and _body:
		_body.position.y = absf(sin(_t * 5.0)) * 0.6


## The hero is caught: inside its reach.
func catches(pos: Vector3) -> bool:
	var dx := pos.x - global_position.x
	var dz := pos.z - global_position.z
	return dx * dx + dz * dz < radius * radius and absf(pos.y - global_position.y) < 12.0
