extends Interactable
## hallway.phone: the landline's answering machine on the hall table (story ch.2 plays a message). Its red
## light blinks while a message waits; press the big play key: beep, the tape turns, the light goes steady.
## State: {waiting: bool (a message waits), plays: int}. The story sets {waiting: true} and listens to
## Interact.interacted("hallway.phone", "press", actor) to play its line. Loaded on demand (no class_name).

var led: MeshInstance3D
var reel: Node3D
var _blink: Tween
var _spin: Tween


static func make(parent: Node3D, at: Vector3) -> Node3D:
	var p: Node3D = load("res://src/map/house/phone.gd").new()
	p.local_id = "phone"
	p.name = "AnsweringMachine"
	p.label = "Answering machine"
	p.phrases = {"press": "Play the messages"}
	p.position = at
	p.reach = 6.0
	p.target_radius = 2.2
	p.focus = Vector3(-2.0, 1.6, 1.6)
	p._build()   # (built before it enters the tree: _ready registers and applies the state)
	parent.add_child(p)
	return p


func default_state() -> Dictionary:
	return {"waiting": true, "plays": 0}


func primary_verb() -> String:
	return "press"


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "press":
		return false
	Interact.set_state(id, {"waiting": false, "plays": int(state.get("plays", 0)) + 1})
	return true


func _build() -> void:
	var body := Mats.toy(Color(0.16, 0.17, 0.2), 0.4, "satin")
	var keys := Mats.toy(Color(0.7, 0.72, 0.75), 0.4, "satin")
	MeshGen.rbox(Vector3(9.0, 1.6, 6.0), 0.5, body, Vector3(0, 0.8, 0), self)
	var lid := MeshGen.rbox(Vector3(5.0, 0.3, 3.0), 0.2, Mats.toy(Color(0.25, 0.3, 0.38), 0.2, "gloss"), Vector3(1.6, 1.7, -0.6), self)
	lid.rotation.x = 0.05
	reel = Node3D.new()
	reel.position = Vector3(1.6, 1.85, -0.6)
	add_child(reel)
	for x in [-1.1, 1.1]:
		MeshGen.rcyl(0.7, 0.15, 0.05, Mats.toy(Color(0.85, 0.85, 0.82), 0.4, "matte"), Vector3(x, 0, 0), reel, 12)
	var play := MeshGen.rbox(Vector3(2.4, 0.6, 1.6), 0.25, Mats.toy(Color(0.2, 0.62, 0.35), 0.35, "gloss"), Vector3(-2.0, 1.75, 1.6), self)
	highlight_meshes.append(play)
	for i in 3:
		MeshGen.rbox(Vector3(1.0, 0.4, 1.0), 0.2, keys, Vector3(1.0 + i * 1.3, 1.7, 1.9), self)
	led = MeshGen.sphere(0.35, Mats.emissive(Color(1.0, 0.15, 0.1), 2.6), Vector3(-3.6, 1.75, -1.8), self, 8)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the handset in its cradle beside it, coiled cord
	var handset := MeshGen.rbox(Vector3(2.2, 1.4, 9.0), 0.6, body, Vector3(-6.6, 1.0, 0), self)
	handset.rotation.z = 0.08
	MeshGen.torus(0.4, 0.62, body, Vector3(-6.0, 0.4, 4.0), self)


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var waiting := bool(s.get("waiting", true))
	if _blink:
		_blink.kill()
		_blink = null
	led.visible = true
	if waiting and is_inside_tree():
		_blink = create_tween().set_loops()
		_blink.tween_callback(func() -> void: led.visible = not led.visible).set_delay(0.5)
	if instant or not is_inside_tree():
		return
	if int(s.get("plays", 0)) != int(old.get("plays", 0)):
		InteractFx.sound("latch_click", focus_global(), -6.0)
		InteractFx.sound("phone_beep", focus_global(), -4.0)
		if _spin:
			_spin.kill()
		_spin = create_tween()
		_spin.tween_property(reel, "rotation:y", reel.rotation.y + TAU * 4.0, 4.0)
