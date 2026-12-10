extends "res://src/interact/objects/hinge.gd"
## Appliances with a door and a program: the microwave (kitchen.microwave) and the washing machine
## (bathroom.washing_machine). The door is a hinge ({open}); a button / dial (<id>_dial, verb use) starts a
## run ({running: true}) when the door is shut: the plate or drum turns, it hums, the light is on, and after
## `run_time` it stops (microwave: ding; washer: a final spin) with {running: false} - state_changed tells
## the story the run ended. Opening the door stops a run. Containers (whatever is inside shows on the plate).

var run_time := 6.0
var spinner: Node3D                 ## turns while running (plate / drum)
var run_nodes: Array = []           ## shown while running (light, glow)
var hum := "microwave_hum"
var end_snd := "microwave_ding"
var _spin: Tween
var _hum: AudioStreamPlayer3D
var _timer: SceneTreeTimer


func default_state() -> Dictionary:
	return {"open": false, "running": false}


func perform(verb: String, actor: Pawn) -> bool:
	if verb == "open" and bool(state.get("running", false)):
		Interact.set_state(id, {"running": false})
	return super.perform(verb, actor)


## Server: the dial / button (relayed from <id>_dial).
func start_run() -> bool:
	if bool(state.get("open", false)) or bool(state.get("running", false)):
		return false
	Interact.set_state(id, {"running": true, "runs": int(state.get("runs", 0)) + 1})
	var runs := int(state.get("runs", 0))
	_timer = get_tree().create_timer(run_time)
	_timer.timeout.connect(func() -> void:
		if is_instance_valid(self) and bool(state.get("running", false)) and int(state.get("runs", 0)) == runs:
			Interact.set_state(id, {"running": false}))
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	super.apply_state(s, old, instant)
	var run := bool(s.get("running", false))
	var was := bool(old.get("running", false))
	for n in run_nodes:
		(n as Node3D).visible = run or bool(s.get("open", false))
	if run and (_spin == null or not _spin.is_valid()) and spinner:
		_spin = create_tween().set_loops()
		_spin.tween_method(func(a: float) -> void: spinner.rotation = _spin_axis() * a, 0.0, TAU, 4.0 if hum == "microwave_hum" else 0.7)
	elif not run and _spin:
		_spin.kill()
		_spin = null
	if run and _hum == null and is_inside_tree():
		_hum = InteractFx.loop(self, hum, -8.0, 8.0, 80.0)
	elif not run and _hum:
		InteractFx.stop_loop(_hum, 0.2)
		_hum = null
	if was and not run and not instant and not bool(s.get("open", false)):
		if Interact.is_versus() and hum == "microwave_hum":
			InteractFx.loud(end_snd, focus_global()) # versus: a ding across the room (a distraction)
		else:
			InteractFx.sound(end_snd, focus_global())


func _spin_axis() -> Vector3:
	return Vector3.UP if hum == "microwave_hum" else Vector3(0, 0, 1)


func on_enabled(on: bool) -> void:
	if not on and _hum:
		InteractFx.stop_loop(_hum, 0.0)
		_hum = null


# --- builders -----------------------------------------------------------------------------------------------

## The kitchen microwave on the counter (front +Z, origin on the worktop): body, door with a window on the
## left hinge, turntable inside, a dial and a light. kitchen.microwave + kitchen.microwave_dial.
static func make_microwave(b: Node3D, lid: String) -> Node3D:
	var W := 18.0
	var H := 11.0
	var D := 12.0
	var shell := Mats.toy(Color(0.86, 0.85, 0.82), 0.35, "satin")
	var dark := Mats.toy(Color(0.14, 0.14, 0.16), 0.2, "gloss")
	var inner := Mats.toy(Color(0.72, 0.74, 0.76), 0.4, "satin")
	var cav_w := 12.0
	var cx := -W * 0.5 + 0.6 + cav_w * 0.5
	PropCatalog.solid(b, Vector3(W, 0.8, D), Vector3(0, 0.4, 0), shell, 0.3)
	PropCatalog.solid(b, Vector3(W, 0.8, D), Vector3(0, H - 0.4, 0), shell, 0.3)
	PropCatalog.solid(b, Vector3(W, H, 0.8), Vector3(0, H * 0.5, -D * 0.5 + 0.4), shell, 0.3)
	PropCatalog.solid(b, Vector3(0.8, H, D), Vector3(-W * 0.5 + 0.4, H * 0.5, 0), shell, 0.3)
	PropCatalog.solid(b, Vector3(W - cav_w - 1.2, H, D), Vector3(W * 0.5 - (W - cav_w - 1.2) * 0.5, H * 0.5, 0), shell, 0.3)
	InteractFx.box(Vector3(cav_w, H - 1.6, D - 1.2), 0.1, inner, Vector3(cx, H * 0.5, -0.2), b).scale = Vector3.ONE
	InteractFx.box(Vector3(W - cav_w - 2.6, H - 2.0, 0.3), 0.2, dark, Vector3(W * 0.5 - (W - cav_w - 1.2) * 0.5, H * 0.5, D * 0.5 + 0.05), b)
	for k in 6:
		InteractFx.box(Vector3(0.9, 0.5, 0.2), 0.1, Mats.toy(Color(0.7, 0.72, 0.75), 0.4, "gloss"), Vector3(W * 0.5 - 3.8 + (k % 2) * 1.4, H - 4.0 - (k / 2) * 1.0, D * 0.5 + 0.25), b)
	var disp := InteractFx.box(Vector3(2.8, 0.9, 0.1), 0.05, Mats.emissive(Color(0.4, 1.0, 0.5), 0.6), Vector3(W * 0.5 - 3.1, H - 2.2, D * 0.5 + 0.25), b)
	disp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mw: Node3D = load("res://src/interact/objects/appliances.gd").new()
	mw.local_id = lid
	mw.label = "Microwave"
	mw.name = "Microwave"
	mw.position = Vector3(-W * 0.5 + 0.2, 0, D * 0.5)
	mw.axis = Vector3.UP
	mw.open_angle = -1.8
	mw.phrases = {"open": "Open the microwave", "close": "Close the microwave"}
	mw.snd_open = "microwave_door"
	mw.snd_close = "microwave_door"
	mw.reach = 7.0
	mw.target_radius = 2.4
	mw.container = true
	mw.leaf = Node3D.new()
	mw.add_child(mw.leaf)
	b.add_child(mw)
	var o := -mw.position
	var lf: Node3D = mw.leaf
	InteractFx.box(Vector3(cav_w + 1.0, H - 0.6, 0.8), 0.3, shell, o + Vector3(cx, H * 0.5, D * 0.5 + 0.4), lf)
	InteractFx.box(Vector3(cav_w - 2.4, H - 3.6, 0.3), 0.2, Mats.toy(Color(0.1, 0.12, 0.14), 0.05, "gloss"), o + Vector3(cx - 0.4, H * 0.5, D * 0.5 + 0.85), lf)
	InteractFx.box(Vector3(0.8, H - 3.0, 1.0), 0.3, Mats.toy(Color(0.7, 0.72, 0.75), 0.3, "metal"), o + Vector3(cx + cav_w * 0.5 - 0.6, H * 0.5, D * 0.5 + 1.1), lf)
	mw.grab = o + Vector3(cx + cav_w * 0.5 - 0.6, H * 0.5 - 2.0, D * 0.5 + 1.2)
	mw.finish([[Vector3(cav_w + 1.0, H - 0.6, 0.8), o + Vector3(cx, H * 0.5, D * 0.5 + 0.4)]])
	# turntable + light (inside, not part of the door)
	var plate := Node3D.new()
	plate.position = Vector3(cx, 1.0, -0.4)
	b.add_child(plate)
	plate.set_meta("no_merge", true)
	MeshGen.rcyl(4.6, 0.3, 0.1, Mats.toy(Color(0.75, 0.85, 0.88), 0.05, "gloss"), Vector3(0, 0.15, 0), plate, 28)
	InteractFx.box(Vector3(0.8, 0.2, 9.0), 0.1, Mats.toy(Color(0.55, 0.6, 0.62), 0.4, "satin"), Vector3(0, 0.4, 0), plate)
	mw.spinner = plate
	var lit := Node3D.new()
	b.add_child(lit)
	var glow := InteractFx.box(Vector3(cav_w - 1.0, 0.2, D - 2.0), 0.05, Mats.emissive(Color(1.0, 0.85, 0.55), 0.5), Vector3(cx, H - 0.9, -0.2), lit)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.position = Vector3(cx, H - 2.0, 2.0)
	l.light_color = Color(1.0, 0.85, 0.6)
	l.light_energy = 1.4
	l.omni_range = 16.0
	l.shadow_enabled = false
	lit.add_child(l)
	lit.visible = false
	mw.run_nodes = [lit]
	mw.item_anchor = Node3D.new()
	mw.item_anchor.position = Vector3(cx, 1.4, -0.4)
	b.add_child(mw.item_anchor)
	# the timer dial (kitchen.microwave_dial)
	var dial: Node3D = load("res://src/interact/objects/press.gd").make(b, lid + "_dial", "Microwave", Vector3(W * 0.5 - 3.1, 2.8, D * 0.5 + 0.3), "use", "Start the microwave")
	dial.target_radius = 1.6
	dial.priority = 0.3
	dial.cap = Node3D.new()
	dial.add_child(dial.cap)
	var knob := MeshGen.rcyl(1.3, 0.8, 0.3, Mats.toy(Color(0.9, 0.9, 0.92), 0.3, "gloss"), Vector3(0, 0, 0.3), dial.cap, 16)
	knob.rotation.x = PI * 0.5
	InteractFx.box(Vector3(0.3, 1.6, 0.3), 0.1, dark, Vector3(0, 0.4, 0.8), dial.cap)
	dial.dip = Vector3.ZERO
	dial.turn = Vector3(0, 0, -PI * 0.75)
	dial.snd = "microwave_beep"
	dial.server_effect = func(_n: Node3D, actor: Pawn) -> void:
		if mw.start_run():
			Interact.emit_interacted(mw.id, "use", actor)
	dial.finish()
	return mw


## The washing machine (front +Z, origin on the floor): a porthole door on its left hinge, a drum you can
## climb into, a program button. bathroom.washing_machine + bathroom.washing_machine_dial.
static func make_washer(b: Node3D, lid: String) -> Node3D:
	var W := 18.0
	var H := 26.0
	var D := 18.0
	var white := Mats.toy(Color(0.88, 0.9, 0.92), 0.35, "satin")
	var grey := Mats.toy(Color(0.55, 0.58, 0.62), 0.3, "metal")
	var cy := 11.0
	var hole := 10.5
	PropCatalog.solid(b, Vector3(W, H, 1.0), Vector3(0, H * 0.5, -D * 0.5 + 0.5), white, 0.4)
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(1.0, H, D), Vector3(s * (W * 0.5 - 0.5), H * 0.5, 0), white, 0.4)
	PropCatalog.solid(b, Vector3(W, 1.2, D), Vector3(0, H - 0.6, 0), white, 0.5)
	PropCatalog.solid(b, Vector3(W, cy - hole * 0.5, D), Vector3(0, (cy - hole * 0.5) * 0.5, 0), white, 0.4)
	var fz := D * 0.5 - 0.5
	PropCatalog.solid(b, Vector3(W, H - 1.2 - (cy + hole * 0.5), 1.0), Vector3(0, (cy + hole * 0.5 + H - 1.2) * 0.5, fz), white, 0.4)
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3((W - hole) * 0.5, hole, 1.0), Vector3(s * (hole * 0.5 + (W - hole) * 0.25), cy, fz), white, 0.3)
	# control panel strip, program dial area
	InteractFx.box(Vector3(W - 2.0, 3.6, 0.4), 0.3, Mats.toy(Color(0.75, 0.78, 0.82), 0.3, "satin"), Vector3(0, H - 3.2, fz + 0.6), b)
	InteractFx.box(Vector3(4.0, 1.4, 0.2), 0.1, Mats.emissive(Color(0.4, 0.9, 1.0), 0.5), Vector3(-5.0, H - 3.2, fz + 0.85), b).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the drum (spins while running): a grey cylinder seen through the hole, clothes inside
	var drum := Node3D.new()
	drum.position = Vector3(0, cy, -1.0)
	drum.set_meta("no_merge", true)
	b.add_child(drum)
	var dm := MeshGen.cylinder(hole * 0.5 + 1.5, D - 4.0, grey, Vector3.ZERO, drum, -1.0, 24)
	dm.rotation.x = PI * 0.5
	dm.scale = Vector3(1, 1, -1) # seen from inside
	var cols := [Color(0.9, 0.35, 0.35), Color(0.3, 0.55, 0.9), Color(0.95, 0.8, 0.3), Color(0.5, 0.8, 0.45)]
	for k in 5:
		var a := TAU * k / 5.0
		MeshGen.inst(MeshGen.blob(Vector3(4.0, 2.2, 5.0), 2.0, 0.3, 10), Mats.toy(cols[k % 4], 0.8, "matte"), Vector3(cos(a) * 5.0, sin(a) * 5.0, -2.0 + k), drum)
	PropCatalog.box_col(b, Vector3(hole, 0.8, D - 4.0), Vector3(0, cy - hole * 0.5 + 0.4, -1.0)) # the drum floor you stand on
	var wm: Node3D = load("res://src/interact/objects/appliances.gd").new()
	wm.local_id = lid
	wm.label = "Washing machine"
	wm.name = "Washer"
	wm.position = Vector3(-hole * 0.5 - 1.0, cy, fz + 0.6)
	wm.axis = Vector3.UP
	wm.open_angle = -1.9
	wm.phrases = {"open": "Open the door", "close": "Close the door"}
	wm.snd_open = "oven_open"
	wm.snd_close = "oven_close"
	wm.hum = "washer_spin"
	wm.end_snd = "drain_gurgle"
	wm.run_time = 8.0
	wm.reach = 10.0 # the porthole handle is 10 up: a trooper on the floor in front is ~8.8 from it
	wm.target_radius = 3.2
	wm.container = true
	wm.leaf = Node3D.new()
	wm.add_child(wm.leaf)
	b.add_child(wm)
	var c := Vector3(hole * 0.5 + 1.0, 0, 0.4)
	var ring := MeshGen.torus(hole * 0.5 - 0.2, hole * 0.5 + 1.4, Mats.toy(Color(0.75, 0.78, 0.82), 0.2, "metal"), c, wm.leaf)
	ring.rotation.x = PI * 0.5
	var glass := MeshGen.cylinder(hole * 0.5, 0.6, Mats.toy(Color(0.25, 0.45, 0.6), 0.04, "gloss"), c + Vector3(0, 0, 0.1), wm.leaf, -1.0, 28)
	glass.rotation.x = PI * 0.5
	InteractFx.box(Vector3(1.4, 3.0, 1.2), 0.4, grey, c + Vector3(hole * 0.5 + 1.0, 0, 0.6), wm.leaf)
	wm.grab = c + Vector3(hole * 0.5 + 1.0, -1.0, 0.8)
	wm.spinner = drum
	wm.item_anchor = Node3D.new()
	wm.item_anchor.position = Vector3(0, cy - hole * 0.5 + 1.0, 2.0)
	b.add_child(wm.item_anchor)
	wm.finish([[Vector3(hole + 2.0, hole + 2.0, 0.8), c]])
	# the program dial is on the plinth under the porthole, where a toy on the floor can turn it (on the top
	# panel, 23 up, nothing could: the machine's top is out of every toy's reach)
	var btn: Node3D = load("res://src/interact/objects/press.gd").make(b, lid + "_dial", "Washing machine", Vector3(5.0, 3.0, fz + 1.0), "use", "Start the wash")
	btn.target_radius = 1.8
	btn.reach = 9.0
	btn.cap = Node3D.new()
	btn.add_child(btn.cap)
	var knob := MeshGen.rcyl(1.6, 1.0, 0.3, Mats.toy(Color(0.9, 0.9, 0.92), 0.3, "gloss"), Vector3(0, 0, 0.3), btn.cap, 16)
	knob.rotation.x = PI * 0.5
	InteractFx.box(Vector3(0.4, 1.8, 0.3), 0.1, Mats.toy(Color(0.2, 0.5, 0.95), 0.3, "gloss"), Vector3(0, 0.5, 0.9), btn.cap)
	btn.dip = Vector3.ZERO
	btn.turn = Vector3(0, 0, -PI * 0.5)
	btn.snd = "switch_click"
	btn.server_effect = func(_n: Node3D, actor: Pawn) -> void:
		if wm.start_run():
			Interact.emit_interacted(wm.id, "use", actor)
	btn.finish()
	# a free-standing block on the floor: spawn points under it move out (Interact.clear_spawns)
	b.add_to_group("ix_spawn_block")
	b.set_meta("ix_block", Vector2(W * 0.5, D * 0.5))
	return wm
