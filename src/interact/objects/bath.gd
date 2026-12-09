extends "res://src/interact/interactable.gd"
## The bath (bathroom.tap_bath + bathroom.plug): turn the taps and water gushes from the spout and the level
## rises (the wade-able water floor rises with it, the foam floats on top); pull the plug chain and it
## drains with a gurgle. The level lives in the tap's state: {on: bool, water: 0..1} (the story waits for
## water >= 0.8); the plug: {pulled: bool}. The server moves the level twice a second only while it changes.

const FILL_PER_S := 0.05            ## a full bath from empty in 20 s
const DRAIN_PER_S := 0.08

var floor_y := 2.0                  ## tub bottom (local to the tub)
var top_y := 12.0                   ## the full level
var inner := Vector2(56, 22)
var spout := Vector3.ZERO
var knobs: Array = []
var water: Node3D                   ## water slab + foam (moves with the level)
var wade: AnimatableBody3D          ## the floor you wade on, 0.6 under the surface
var stream: MeshInstance3D
var _run: AudioStreamPlayer3D
var _tick: Timer
var _level := 1.0
var _lt: Tween


static func build(b: Node3D, lid: String, spout_at: Vector3, knob_at: Array, inner_: Vector2, floor_: float, top_: float, foam_spots: Array) -> Node3D:
	var t: Node3D = load("res://src/interact/objects/bath.gd").new()
	t.local_id = lid
	t.label = "Bath taps"
	t.name = "Bath"
	t.spout = spout_at
	t.knobs = knob_at
	t.inner = inner_
	t.floor_y = floor_
	t.top_y = top_
	t.focus = (knob_at[0] + knob_at[1]) * 0.5 + Vector3(0, 1.6, 0)
	t.reach = 9.0
	t.target_radius = 4.0
	b.add_child(t)
	t._build(b, foam_spots)
	return t


func default_state() -> Dictionary:
	return {"on": false, "water": 1.0}


func primary_verb() -> String:
	return "toggle"


func prompt_text(_verb: String) -> String:
	return "Turn off the bath taps" if bool(state.get("on", false)) else "Run the bath"


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "toggle":
		return false
	Interact.set_state(id, {"on": not bool(state.get("on", false))})
	_server_tick_start()
	return true


## Server: the level moves while the tap runs or the plug is out.
func _server_tick_start() -> void:
	if not Game.is_authority() or _tick != null or not is_inside_tree():
		return
	_tick = Timer.new()
	_tick.wait_time = 0.5
	_tick.timeout.connect(_server_tick)
	add_child(_tick)
	_tick.start()


func _plug_out() -> bool:
	return bool(Interact.get_state(id.get_slice(".", 0) + ".plug").get("pulled", false))


func _server_tick() -> void:
	var w := float(state.get("water", 1.0))
	var on := bool(state.get("on", false))
	var d := 0.0
	if on:
		d += FILL_PER_S * 0.5
	if _plug_out():
		d -= DRAIN_PER_S * 0.5
	var nw := clampf(w + d, 0.0, 1.0)
	if not is_equal_approx(nw, w):
		Interact.set_state(id, {"water": snappedf(nw, 0.01)})
	elif not on and (not _plug_out() or nw <= 0.0):
		_tick.queue_free()
		_tick = null


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var on := bool(s.get("on", false))
	var w := float(s.get("water", 1.0))
	for k in get_children():
		if k.has_meta("bath_knob"):
			var target := 1.6 if on else 0.0
			if instant:
				(k as Node3D).rotation.y = target
			else:
				create_tween().tween_property(k, "rotation:y", target, 0.3)
	stream.visible = on
	if on and _run == null and is_inside_tree():
		_run = InteractFx.loop(self, "bath_run", -4.0, 8.0, 90.0)
		if _run:
			_run.position = spout
	elif not on and _run:
		InteractFx.stop_loop(_run, 0.2)
		_run = null
	if not instant and on != bool(old.get("on", false)):
		InteractFx.sound("tap_squeak", global_transform * knobs[0], -2.0)
	if _lt:
		_lt.kill()
	if instant or not is_inside_tree():
		_set_level(w)
	else:
		_lt = create_tween()
		_lt.tween_method(_set_level, _level, w, 0.5)
	if Game.is_authority() and (on or _plug_out()) and enabled:
		_server_tick_start()


func on_enabled(on: bool) -> void:
	if not on and _run:
		InteractFx.stop_loop(_run, 0.0)
		_run = null


func _set_level(v: float) -> void:
	_level = v
	var y := lerpf(floor_y, top_y, v)
	water.position.y = y
	water.visible = v > 0.02
	wade.position.y = maxf(y - 0.6, floor_y) - (top_y - 0.6)
	var bottom := y if v > 0.02 else floor_y
	var len := maxf(spout.y - bottom, 0.3)
	stream.scale = Vector3(1, len, 1)
	stream.position = Vector3(spout.x, bottom + len * 0.5, spout.z)


func _build(b: Node3D, foam_spots: Array) -> void:
	var chrome := RoomMats.chrome()
	for i in 2:
		var k := Node3D.new()
		k.position = knobs[i]
		k.set_meta("bath_knob", true)
		add_child(k)
		MeshGen.rcyl(0.9, 1.8, 0.3, chrome, Vector3(0, 1.0, 0), k, 12)
		InteractFx.box(Vector3(2.8, 0.5, 0.6), 0.2, chrome, Vector3(0, 2.1, 0), k)
		MeshGen.sphere(0.35, Mats.toy(Color(0.9, 0.25, 0.22) if i == 0 else Color(0.2, 0.5, 0.95), 0.3, "gloss"), Vector3(0, 2.5, 0), k, 8)
		for mi in merge_part(k):
			highlight_meshes.append(mi)
	water = Node3D.new()
	add_child(water)
	InteractFx.box(Vector3(inner.x + 0.2, 0.5, inner.y + 0.2), 0.2, RoomMats.bath_water(), Vector3(0, -0.25, 0), water)
	var foam := RoomMats.soap_foam()
	for f in foam_spots:
		var fs: float = f[2]
		MeshGen.inst(MeshGen.blob(Vector3(7.0, 3.2, 6.0) * fs, 2.2, 0.0, 14), foam, Vector3(float(f[0]), fs * 0.7, float(f[1])), water)
	merge_part(water)
	for mi in water.get_children():
		if mi is MeshInstance3D:
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the floor you wade on rides 0.6 under the surface (a box from the tub bottom up)
	wade = AnimatableBody3D.new()
	wade.collision_layer = Layers.WORLD
	wade.sync_to_physics = false
	add_child(wade)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(inner.x, top_y - 0.6, inner.y)
	cs.shape = sh
	cs.position = Vector3(0, (top_y - 0.6) * 0.5, 0)
	wade.add_child(cs)
	bodies.append(wade)
	stream = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.45
	cm.bottom_radius = 0.55
	cm.height = 1.0
	cm.radial_segments = 10
	stream.mesh = cm
	stream.material_override = Mats.toy(Color(0.42, 0.76, 0.97), 0.02, "gloss")
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stream)
	stream.visible = false
	_set_level(1.0)


## The plug chain hanging over the rim (bathroom.plug, verb pull): out = the bath drains; pull again = back in.
static func build_plug(b: Node3D, lid: String, at: Vector3) -> Node3D:
	var p: Node3D = load("res://src/interact/objects/press.gd").make(b, lid, "Plug chain", at, "pull", "Pull the plug")
	p.snd = "plug_pull"
	p.target_radius = 2.2
	p.reach = 8.0
	p.cooldown = 0.8
	p.cap = Node3D.new()
	p.add_child(p.cap)
	var chain := Mats.toy(Color(0.78, 0.78, 0.8), 0.25, "metal")
	for k in 8:
		MeshGen.torus(0.18, 0.32, chain, Vector3(0, -k * 0.55, 0), p.cap).rotation = Vector3(0, PI * 0.5 * (k % 2), PI * 0.5)
	MeshGen.rcyl(0.9, 0.9, 0.25, Mats.toy(Color(0.15, 0.15, 0.17), 0.5, "rubber"), Vector3(0, -4.8, 0), p.cap, 14)
	p.dip = Vector3(0, 1.0, 0)
	p.default_state_override = {"pulled": false}
	p.server_effect = func(n: Node3D, _actor: Pawn) -> void:
		var out := not bool(n.state.get("pulled", false))
		Interact.set_state(n.id, {"pulled": out})
		var tap: Node = Interact.find(n.id.get_slice(".", 0) + ".tap_bath")
		if tap:
			tap.call("_server_tick_start")
	p.effect = func(n: Node3D) -> void:
		if bool(n.state.get("pulled", false)):
			InteractFx.sound("drain_gurgle", n.focus_global(), -2.0)
	p.finish()
	return p
