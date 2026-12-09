class_name TapInteract
extends Interactable
## A sink tap (kitchen.tap; later bathroom.tap_sink / tap_bath): turn the knobs and water runs from the
## spout, splashes, and the basin fills; turn it off and it drains with a gurgle.
## Funny: the jet is strong at toy scale - whoever stands under it gets washed down and shoved.
## State: {on: bool}. The basin level is cosmetic (each peer animates it from on/off).

var spout := Vector3.ZERO          ## spout outlet (local)
var basin_floor := 0.0             ## local y of the basin floor (water starts here)
var basin_top := 1.4               ## local y the water rises to
var basin_size := Vector2(17.6, 11.6)
var basin_center := Vector3.ZERO
var knob_pos: Array[Vector3] = []

var _knobs: Array[Node3D] = []
var _stream: MeshInstance3D
var _water: MeshInstance3D
var _foam: Node3D
var _splash: GPUParticles3D
var _run: AudioStreamPlayer3D
var _level := 0.0
var _level_tween: Tween
var _wobble: Tween
var _push: Timer
var _puddle: Node3D
var _wet_timer: SceneTreeTimer
const OVERFLOW_TIME := 7.0          ## versus: running this long, the basin overflows (a puddle on the floor)
const DRY_TIME := 25.0


## `base` = the tap's base on the worktop (local to b); spout / basin given relative to the same space.
static func build(b: Node3D, lid: String, base: Vector3, spout_at: Vector3, basin_c: Vector3, basin_sz: Vector2, basin_h: float, knob_dx := 4.0) -> TapInteract:
	var t := TapInteract.new()
	t.local_id = lid
	t.label = "Tap"
	t.phrases = {"toggle": "Turn on the tap"}
	t.name = "Tap_" + lid
	t.reach = 8.0
	t.target_radius = 2.4
	t.spout = spout_at
	t.basin_center = basin_c
	t.basin_floor = basin_c.y
	t.basin_top = basin_c.y + basin_h
	t.basin_size = basin_sz
	t.knob_pos = [base + Vector3(-knob_dx, 0, 0), base + Vector3(knob_dx, 0, 0)]
	t.focus = base + Vector3(0, 1.4, 0)
	b.add_child(t)
	t._build()
	return t


func default_state() -> Dictionary:
	return {"on": false}


func primary_verb() -> String:
	return "toggle"


func prompt_text(_verb: String) -> String:
	return "Turn off the tap" if bool(state.get("on", false)) else "Turn on the tap"


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "toggle":
		return false
	Interact.set_state(id, {"on": not bool(state.get("on", false))})
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var on := bool(s.get("on", false))
	var was := bool(old.get("on", false))
	for i in _knobs.size():
		var k := _knobs[i]
		var target := (-1.0 if i == 0 else 1.0) * (1.6 if on else 0.0)
		if instant:
			k.rotation.y = target
		else:
			create_tween().tween_property(k, "rotation:y", target, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_apply_puddle(bool(s.get("puddle", false)), instant)
	if Game.is_authority() and Interact.is_versus() and (on != was or instant):
		_schedule_wet(on)
	if instant:
		_set_running(on, true)
		_set_level(1.0 if on else 0.0)
		return
	if on == was:
		return
	InteractFx.sound("tap_squeak", global_transform * knob_pos[0], -4.0)
	_set_running(on, false)


## Server (versus): left running, it overflows after a while; turned off, the puddle dries up later.
func _schedule_wet(on: bool) -> void:
	if not is_inside_tree():
		return
	var t := get_tree().create_timer(OVERFLOW_TIME if on else DRY_TIME)
	_wet_timer = t
	t.timeout.connect(func() -> void:
		if is_instance_valid(self) and _wet_timer == t and bool(state.get("on", false)) == on:
			if on != bool(state.get("puddle", false)):
				Interact.set_state(id, {"puddle": on}))


func _apply_puddle(wet: bool, instant: bool) -> void:
	if not wet and _puddle == null:
		return
	if _puddle == null:
		if not is_inside_tree():
			return
		var floor_y: float = (get_parent() as Node3D).global_position.y if get_parent() is Node3D else 0.0
		var at := global_transform * Vector3(basin_center.x, 0, basin_center.z) + global_basis.z.normalized() * 16.0
		at.y = floor_y
		_puddle = load("res://src/interact/objects/puddle.gd").make(self, at)
	_puddle.set_wet(wet, instant)


func on_enabled(on: bool) -> void:
	if not on:
		_set_running(false, true)
		_set_level(0.0)


func _set_running(on: bool, instant: bool) -> void:
	_stream.visible = on
	if _level_tween:
		_level_tween.kill()
	if on:
		if _wobble == null or not _wobble.is_valid():
			_wobble = create_tween().set_loops()
			_wobble.tween_property(_stream, "scale", Vector3(1.12, 1.0, 0.9), 0.07)
			_wobble.tween_property(_stream, "scale", Vector3(0.9, 1.0, 1.1), 0.07)
		if not instant:
			_level_tween = create_tween()
			_level_tween.tween_method(_set_level, _level, 1.0, 9.0 * (1.0 - _level) + 0.1)
		if _splash == null:
			_splash = InteractFx.splash(self, Vector3(spout.x, basin_floor + 0.2, spout.z))
		if _run == null:
			_run = InteractFx.loop(self, "tap_run", -6.0, 6.0, 70.0)
			if _run:
				_run.position = spout
		if Game.is_authority() and _push == null and is_inside_tree():
			_push = Timer.new()
			_push.wait_time = 0.12
			_push.timeout.connect(_wash)
			add_child(_push)
			_push.start()
	else:
		if _wobble:
			_wobble.kill()
			_wobble = null
		if _splash:
			_splash.queue_free()
			_splash = null
		if _run:
			InteractFx.stop_loop(_run, 0.15)
			_run = null
		if _push:
			_push.queue_free()
			_push = null
		if not instant and _level > 0.01:
			InteractFx.sound("drain_gurgle", global_transform * basin_center, -4.0)
			_level_tween = create_tween()
			_level_tween.tween_method(_set_level, _level, 0.0, 4.0 * _level + 0.1)
	_update_stream()


func _set_level(v: float) -> void:
	_level = v
	_water.visible = v > 0.02
	_foam.visible = v > 0.6
	_water.position.y = lerpf(basin_floor + 0.05, basin_top, v)
	_foam.position.y = _water.position.y + 0.05
	_update_stream()


## The stream reaches down to the water (or the basin floor).
func _update_stream() -> void:
	var bottom := _water.position.y if _water.visible else basin_floor
	var len := maxf(spout.y - bottom, 0.2)
	_stream.mesh = _stream_mesh(len)
	_stream.position = Vector3(spout.x, bottom + len * 0.5, spout.z)
	if _splash:
		_splash.position.y = bottom + 0.1


static var _stream_meshes := {}


static func _stream_mesh(len: float) -> Mesh:
	var l := snappedf(len, 0.1)
	if not _stream_meshes.has(l):
		var m := CylinderMesh.new()
		m.top_radius = 0.22
		m.bottom_radius = 0.3
		m.height = l
		m.radial_segments = 10
		m.rings = 1
		_stream_meshes[l] = m
	return _stream_meshes[l]


## Server: the jet washes whoever stands under it (down and out of the basin).
func _wash() -> void:
	var lo := basin_floor - 1.5
	var half := Vector3(1.1, (spout.y - lo) * 0.5, 1.1)
	var c := Vector3(spout.x, (spout.y + lo) * 0.5, spout.z)
	for pw in pawns_in_box(self, c, half):
		var sp := global_transform * spout
		var out := Vector3(pw.global_position.x - sp.x, 0.0, pw.global_position.z - sp.z)
		out = out.normalized() if out.length() > 0.05 else global_basis.z
		var hv := Vector3(pw.velocity.x, 0, pw.velocity.z)
		if hv.dot(out) < 9.0:
			pw.velocity += out * (9.0 - maxf(hv.dot(out), 0.0))
		pw.velocity.y = minf(pw.velocity.y, -3.0)


func _build() -> void:
	var chrome := RoomMats.chrome()
	for i in 2:
		var k := Node3D.new()
		k.position = knob_pos[i]
		add_child(k)
		MeshGen.rcyl(0.8, 1.6, 0.3, chrome, Vector3(0, 0.8, 0), k, 12)
		MeshGen.sphere(0.45, Mats.toy(Color(0.9, 0.25, 0.22) if i == 0 else Color(0.2, 0.5, 0.95), 0.3, "gloss"), Vector3(0, 1.8, 0), k, 8)
		var lever := InteractFx.box(Vector3(2.4, 0.5, 0.6), 0.2, chrome, Vector3(0, 1.4, 0), k)
		lever.rotation.y = 0.0
		_knobs.append(k)
		for mi in Interactable.merge_part(k):
			highlight_meshes.append(mi)
	var water_mat := RoomMats.bath_water()
	_stream = MeshInstance3D.new()
	_stream.material_override = Mats.toy(Color(0.42, 0.76, 0.97), 0.02, "gloss")
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stream)
	_water = InteractFx.box(Vector3(basin_size.x, 0.25, basin_size.y), 0.1, water_mat, basin_center, self)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_foam = Node3D.new()
	_foam.position = basin_center
	add_child(_foam)
	var foam := RoomMats.soap_foam()
	for f in [[-5.0, -2.8, 1.0], [-0.8, 2.6, 1.2], [3.8, -1.6, 0.9], [6.2, 2.4, 0.7], [-6.4, 2.0, 0.8]]:
		var fs: float = f[2]
		MeshGen.inst(MeshGen.blob(Vector3(2.8, 0.7, 2.4) * fs, 2.2, 0.0, 12), foam, Vector3(float(f[0]), 0.15, float(f[1])), _foam)
	Interactable.merge_part(_foam)
	_stream.visible = false
	_water.visible = false
	_foam.visible = false
	_update_stream()
