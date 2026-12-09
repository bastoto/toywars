class_name ToasterInteract
extends Interactable
## kitchen.toaster: push the lever, the slots glow and tick, and after a moment the toast pops with a
## ding and a wisp of smoke. Funny (and a story route): the pop launches whatever toy stands on top
## of the toaster, high enough to land on the wall cabinets.
## State: {down: bool, pops: int}. Verb push (lever down); the server pops it after TOAST_TIME.

const TOAST_TIME := 3.2
## Launch velocity of a toy standing on top (toaster-local horizontal, world up), units/s. Straight up,
## about 40 units: the rider steers in the air onto the wall cabinets (or opens the parachute).
var launch := Vector3(-3.0, 46.0, 0.0)
const VERSUS_THROW := 26.0          ## versus: horizontal speed along the rider's aim

var lever: Node3D
var toast: Node3D
var glow: Node3D
var _tick: AudioStreamPlayer3D
var _timer: Timer
var _tween: Tween


static func build(b: Node3D) -> ToasterInteract:
	var t := ToasterInteract.new()
	t.local_id = "toaster"
	t.label = "Toaster"
	t.phrases = {"push": "Push the lever"}
	t.name = "ToasterInteract"
	t.reach = 7.5
	t.target_radius = 2.2
	t.focus = Vector3(4.6, 4.6, 0)
	b.add_child(t)
	t._build()
	return t


func default_state() -> Dictionary:
	return {"down": false, "pops": 0}


func primary_verb() -> String:
	return "" if bool(state.get("down", false)) else "push"


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "push" or bool(state.get("down", false)):
		return false
	Interact.set_state(id, {"down": true})
	if _timer:
		_timer.queue_free()
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = TOAST_TIME
	_timer.timeout.connect(_pop)
	add_child(_timer)
	_timer.start()
	return true


## Server: pop! Launch whoever stands on top first (they ride the toast up).
func _pop() -> void:
	if _timer:
		_timer.queue_free()
		_timer = null
	var top := Vector3(0, 6.2 + 1.6, 0)
	var flung := pawns_in_box(self, top, Vector3(4.8, 2.0, 3.0))
	for pw in flung:
		var h := global_basis * Vector3(launch.x, 0, launch.z)
		h.y = 0.0
		if Interact.is_versus():
			# versus launch pad: fired where the rider is looking, far across the room
			var yaw := pw.input.aim_yaw
			h = Vector3(-sin(yaw), 0, -cos(yaw)) * VERSUS_THROW
		pw.velocity = h + Vector3.UP * launch.y
		if pw is Trooper:
			pw.invulnerable_time = maxf(pw.invulnerable_time, 0.5)
	if not flung.is_empty():
		Sfx.play_at("toaster_launch", global_transform * top, 0.0)
	Interact.set_state(id, {"down": false, "pops": int(state.get("pops", 0)) + 1})


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var down := bool(s.get("down", false))
	var was := bool(old.get("down", false))
	if _tween:
		_tween.kill()
	glow.visible = down
	if instant or not is_inside_tree():
		lever.position.y = 2.0 if down else 4.6
		toast.position.y = -2.6 if down else 0.0
		return
	if down and not was:
		_tween = create_tween().set_parallel()
		_tween.tween_property(lever, "position:y", 2.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_property(toast, "position:y", -2.6, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		InteractFx.sound("toaster_lever", focus_global())
		_tick = InteractFx.loop(self, "toaster_tick", -10.0, 4.0, 40.0)
		if _tick:
			_tick.position = Vector3(0, 3.0, 0)
	elif was and not down:
		if _tick:
			InteractFx.stop_loop(_tick, 0.05)
			_tick = null
		_tween = create_tween()
		_tween.parallel().tween_property(lever, "position:y", 4.6, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.parallel().tween_property(toast, "position:y", 7.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_property(toast, "position:y", 0.0, 0.42).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		var at := global_transform * Vector3(0, 7.0, 0)
		InteractFx.sound("toaster_pop", at)
		InteractFx.puff(at, 0.7, 0.25, 5)


func on_enabled(on: bool) -> void:
	if not on and _timer:
		_timer.queue_free()
		_timer = null


func _build() -> void:
	var chrome := RoomMats.chrome()
	lever = Node3D.new()
	lever.position = Vector3(4.4, 4.6, 0)
	add_child(lever)
	InteractFx.box(Vector3(0.6, 1.4, 0.7), 0.25, chrome, Vector3.ZERO, lever)
	InteractFx.box(Vector3(1.4, 0.7, 1.4), 0.3, Mats.toy(Color(0.15, 0.15, 0.17), 0.4, "gloss"), Vector3(0.7, 0, 0), lever)
	for mi in Interactable.merge_part(lever):
		highlight_meshes.append(mi)
	toast = Node3D.new()
	add_child(toast)
	var bread := Mats.toy(Color(0.86, 0.62, 0.32), 0.8, "matte")
	var crust := Mats.toy(Color(0.62, 0.38, 0.18), 0.7, "matte")
	for x in [-1.8, 1.8]:
		InteractFx.box(Vector3(2.6, 3.0, 0.5), 0.6, bread, Vector3(x, 7.2, 0), toast)
		InteractFx.box(Vector3(2.8, 0.5, 0.6), 0.25, crust, Vector3(x, 8.55, 0), toast)
	Interactable.merge_part(toast)
	glow = Node3D.new()
	add_child(glow)
	var hot := Mats.emissive(Color(1.0, 0.42, 0.1), 1.6)
	for x in [-1.8, 1.8]:
		var g := InteractFx.box(Vector3(2.8, 0.12, 0.8), 0.05, hot, Vector3(x, 6.42, 0), glow)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Interactable.merge_part(glow)
	glow.visible = false
