extends Interactable
## kitchen.cat_flap: the cat flap in the kitchen / living-room wall (story ch.5 stealth shortcut). Toys and
## the trooper push through it: the smoked flap swings away from whoever passes and clacks back. Locked
## (Interact.set_locked), its latch tab turns red and the flap stays shut (solid). Nothing to press: no
## prompt. State: {passes} (how many times something went through; the story may watch it).
## Loaded on demand (no class_name).

var ow := 11.0
var oh := 11.0
var flap: Node3D
var tab: MeshInstance3D
var _cs: CollisionShape3D
var _locked := false
var _t := 0.0
var _swing := 0.0
var _vel := 0.0
var _inside := false


static func make(root: Node3D, w: float, h: float) -> Node3D:
	var c: Node3D = load("res://src/map/house/cat_flap.gd").new()
	c.local_id = "cat_flap"
	c.name = "CatFlap"
	c.label = "Cat flap"
	c.ow = w
	c.oh = h
	c.reach = 6.0
	c._build()   # (built before it enters the tree: _ready registers and applies the state)
	root.add_child(c)
	return c


func default_state() -> Dictionary:
	return {"passes": 0}


func primary_verb() -> String:
	return ""


func targetable() -> bool:
	return false


func _build() -> void:
	flap = Node3D.new()
	flap.name = "Flap"
	flap.position = Vector3(0, oh - 0.6, 0.6)
	add_child(flap)
	var smoke := Mats.toy(Color(0.55, 0.62, 0.68), 0.25, "gloss")
	MeshGen.rbox(Vector3(ow - 1.0, oh - 1.0, 0.4), 0.2, smoke, Vector3(0, -(oh - 1.0) * 0.5, 0), flap)
	MeshGen.rbox(Vector3(ow - 1.0, 0.6, 0.6), 0.2, Mats.toy(Color(0.2, 0.2, 0.22), 0.5, "matte"), Vector3(0, -(oh - 1.0) + 0.3, 0), flap)
	tab = MeshGen.rbox(Vector3(2.4, 1.0, 0.8), 0.3, Mats.toy(Color(0.3, 0.7, 0.35), 0.4, "gloss"), Vector3(0, 0.9, -0.4), self)
	tab.position = Vector3(0, oh + 2.4, -0.6)
	var sb := StaticBody3D.new()
	sb.collision_layer = Layers.WORLD
	sb.collision_mask = 0
	add_child(sb)
	_cs = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(ow, oh, 1.0)
	_cs.shape = box
	_cs.position = Vector3(0, oh * 0.5, 0.6)
	_cs.disabled = true
	sb.add_child(_cs)
	bodies.append(sb)


func apply_state(_s: Dictionary, _old: Dictionary, _instant: bool) -> void:
	pass


## Lock poll (4 Hz) and the swing: the flap leans away from a pawn in the tunnel, then springs back.
func _physics_process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 0.25
		var l := Interact.is_locked(id) if id != "" else false
		if l != _locked:
			_locked = l
			_cs.set_deferred("disabled", not l)
			tab.material_override = Mats.toy(Color(0.85, 0.2, 0.18) if l else Color(0.3, 0.7, 0.35), 0.4, "gloss")
	var target := 0.0
	var near := false
	if not _locked:
		for pw in pawns_in_box(self, Vector3(0, oh * 0.5, 0.6), Vector3(ow * 0.5 + 1.0, oh * 0.5 + 1.0, 6.0)):
			var lz := (global_transform.affine_inverse() * pw.global_position).z
			target = -1.35 if lz > 0.6 else 1.35   # swing away from it
			near = true
	if near and not _inside:
		InteractFx.sound("cat_flap", global_transform * Vector3(0, oh * 0.5, 0.6), -6.0)
		if Game.is_authority() and id != "":
			Interact.set_state(id, {"passes": int(state.get("passes", 0)) + 1})
	_inside = near
	# spring towards the target, damped (it flaps back and forth a few times after a pass)
	_vel += ((target - _swing) * 90.0 - _vel * 7.0) * dt
	_swing += _vel * dt
	flap.rotation.x = _swing
