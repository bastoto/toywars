class_name HumanController
extends PawnController
## Local human on one device: keyboard+mouse (device -1) or one gamepad (device >= 0).
## Reads devices directly (not the shared InputMap) so split-screen players never mix inputs.
## Buttons come from the rebindable table in Settings.bindings (see Bindings for the defaults):
##
## Gamepad (positional, works for Switch Pro / Joy-Con pairs / Xbox / PlayStation):
##   L-stick move · R-stick look · ZR/RT fire · ZL/LT alt-fire · South jump · East crouch/brake
##   North possess/exit · West reload · R/RB special · L/LB or L3 sprint/boost · R3 camera · +/Start pause
## Keyboard: WASD move · mouse look · LMB fire · RMB alt · Space jump · Ctrl/C crouch · Shift sprint
##   E/F possess · R reload · Q special · V/MMB camera · Tab scoreboard · Esc pause
## Interact (use household objects): E / West (X on Xbox). It shares its button with possess / reload:
## while an object is targeted the press goes to the object, otherwise to the other action.

signal camera_toggled
signal pause_requested
signal scoreboard_held(held: bool)

## -1 = keyboard+mouse, >= 0 = one gamepad, DEVICE_ANY = keyboard+mouse and every gamepad (solo play)
var device := -1
const DEVICE_ANY := -2
var enabled := true:
	set(v):
		enabled = v
		if not v:
			_sprint_latched = false
var mouse_sensitivity := 0.0022
var pad_look_speed := Vector2(3.4, 2.3)     ## rad/s at full deflection
var invert_y := false
var deadzone := 0.18

const EDGE_ACTIONS := ["interact", "possess", "reload", "special", "camera", "pause", "scoreboard", "sprint", "radio", "radio_prev", "radio_next"]
## Actions a used interact press swallows when they share its button.
const SHARED_WITH_INTERACT := ["possess", "reload", "special"]

var _edge_possess := false
var _edge_reload := false
var _edge_special := false
var _current_pawn: Pawn = null
var _axis_down := {}            ## "device|code" -> bool (axis bindings act like buttons)
var _sprint_latched := false
var _last_pawn: Pawn = null
var _last_health := -1.0


func _ready() -> void:
	_sync_settings("")
	Settings.changed.connect(_sync_settings)
	if participant and Settings.default_fps:
		participant.camera_fps = true


func _exit_tree() -> void:
	_rumble_stop()


func _sync_settings(_key: String) -> void:
	mouse_sensitivity = Settings.mouse_sensitivity
	pad_look_speed = Vector2(Settings.pad_look_speed, Settings.pad_look_speed * 0.68)
	invert_y = Settings.invert_y
	deadzone = Settings.deadzone


func uses_keyboard() -> bool:
	return device == -1 or device == DEVICE_ANY


func uses_pad() -> bool:
	return device >= 0 or device == DEVICE_ANY


## Does this event come from this player's devices?
func owns_event(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventMouse:
		return uses_keyboard()
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return device == DEVICE_ANY or (device >= 0 and event.device == device)
	return false


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		if uses_keyboard() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var rel: Vector2 = (event as InputEventMouseMotion).screen_relative
			aim_yaw -= rel.x * mouse_sensitivity
			aim_pitch -= rel.y * mouse_sensitivity * (-1.0 if invert_y else 1.0)
			_clamp_pitch()
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	if not owns_event(event):
		return
	if _radio_extra(event):
		return
	var pad_event := event is InputEventJoypadButton or event is InputEventJoypadMotion
	var used_by_object := false
	for action: String in EDGE_ACTIONS:
		for code in Settings.binding_list(action, pad_event):
			var r: Variant = Bindings.event_matches(code, event)
			if r == null:
				continue
			var down: bool = r
			if Bindings.kind(code) == "a":
				var key := "%d|%s" % [event.device, code]
				if bool(_axis_down.get(key, false)) == down:
					continue
				_axis_down[key] = down
			if action == "interact":
				used_by_object = participant != null and Interact.press(participant, down)
				continue
			if used_by_object and action in SHARED_WITH_INTERACT:
				continue
			_on_action(action, down)


func _on_action(action: String, down: bool) -> void:
	if action == "scoreboard":
		scoreboard_held.emit(down)
		return
	if not down:
		return
	match action:
		"possess":
			_edge_possess = true
		"reload":
			_edge_reload = true
		"special":
			_edge_special = true
		"camera":
			if participant:
				participant.camera_fps = not participant.camera_fps
			camera_toggled.emit()
		"pause":
			pause_requested.emit()
		"sprint":
			if Settings.sprint_toggle:
				_sprint_latched = not _sprint_latched
		"radio", "radio_prev", "radio_next":
			if Game.radio:
				Game.radio.input_action(participant, action)


## Vehicle radio extras on the keyboard (not rebindable, only while driving a radio toy): mouse wheel = previous /
## next station, 1-5 = tune straight to a station. The wheel and the number keys do nothing else in play.
func _radio_extra(event: InputEvent) -> bool:
	if Game.radio == null or participant == null or not Radio.pawn_has_radio(participant.pawn):
		return false
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var b := (event as InputEventMouseButton).button_index
		if b == MOUSE_BUTTON_WHEEL_UP or b == MOUSE_BUTTON_WHEEL_DOWN:
			Game.radio.input_action(participant, "radio_next" if b == MOUSE_BUTTON_WHEEL_UP else "radio_prev")
			return true
	if event is InputEventKey and (event as InputEventKey).pressed:
		var k := (event as InputEventKey).physical_keycode
		if k >= KEY_1 and k <= KEY_9 and k - KEY_1 < RadioData.STATIONS.size():
			Game.radio.tune(participant, k - KEY_1)
			return true
	return false


func _process(delta: float) -> void:
	_watch_damage()
	if participant and enabled:
		Interact.hold_tick(participant, delta)
	# Gamepad look integrates per render frame for smooth cameras.
	if not enabled or device == -1:
		return
	var look := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	# response curve: precise near centre, fast at the edge
	look = look.normalized() * pow(look.length(), 1.7) if look.length() > 0.0 else look
	aim_yaw -= look.x * pad_look_speed.x * delta
	aim_pitch -= look.y * pad_look_speed.y * delta * (-1.0 if invert_y else 1.0)
	_clamp_pitch()


func _clamp_pitch() -> void:
	var lim := Vector2(-1.35, 1.35)
	if participant and participant.pawn:
		lim = participant.pawn.pitch_limits
	aim_pitch = clampf(aim_pitch, lim.x, lim.y)


func _pads() -> Array[int]:
	if device == DEVICE_ANY:
		return Input.get_connected_joypads()
	if device >= 0:
		return [device]
	return []


func _axis(ax: JoyAxis) -> float:
	var best := 0.0
	for d in _pads():
		var v := Input.get_joy_axis(d, ax)
		if absf(v) > absf(best):
			best = v
	return best


func _button(b: JoyButton) -> bool:
	for d in _pads():
		if Input.is_joy_button_pressed(d, b):
			return true
	return false


func _stick(ax: JoyAxis, ay: JoyAxis) -> Vector2:
	var v := Vector2(_axis(ax), _axis(ay))
	var l := v.length()
	if l < deadzone:
		return Vector2.ZERO
	return v.normalized() * minf((l - deadzone) / (1.0 - deadzone), 1.0)


## Is a bound action held right now on this player's devices?
func held(action: String) -> bool:
	if uses_keyboard():
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		for code in Settings.binding_list(action, false):
			match Bindings.kind(code):
				"k":
					if Input.is_physical_key_pressed(Bindings.num(code) as Key):
						return true
				"m":
					if captured and Input.is_mouse_button_pressed(Bindings.num(code) as MouseButton):
						return true
	if uses_pad():
		for code in Settings.binding_list(action, true):
			match Bindings.kind(code):
				"b":
					if _button(Bindings.num(code) as JoyButton):
						return true
				"a":
					var ax := Bindings.num(code) as JoyAxis
					var sg := Bindings.axis_sign(code)
					for d in _pads():
						if Input.get_joy_axis(d, ax) * sg > Bindings.AXIS_THRESHOLD:
							return true
	return false


func fill_input(pawn: Pawn, out: InputState, _delta: float) -> void:
	if pawn != _current_pawn:
		_sprint_latched = false
	_current_pawn = pawn
	_clamp_pitch()
	out.move = Vector2.ZERO
	out.fire = false
	out.alt_fire = false
	out.jump = false
	out.crouch = false
	out.sprint = false
	if enabled:
		if uses_keyboard():
			var mv := Vector2(float(held("move_right")) - float(held("move_left")), float(held("move_forward")) - float(held("move_back")))
			out.move = mv.limit_length(1.0)
		if uses_pad():
			var pm := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
			if pm.length() > out.move.length():
				out.move = Vector2(pm.x, -pm.y)
		out.fire = held("fire")
		out.alt_fire = held("alt_fire")
		out.jump = held("jump")
		out.crouch = held("crouch")
		if Settings.sprint_toggle:
			if out.move.length() < 0.15:
				_sprint_latched = false
			out.sprint = _sprint_latched
		else:
			out.sprint = held("sprint")
	out.aim_yaw = aim_yaw
	out.aim_pitch = aim_pitch
	out.fps_view = participant.camera_fps if participant else false
	out.possess = out.possess or (_edge_possess and enabled)
	out.reload = out.reload or (_edge_reload and enabled)
	out.special = out.special or (_edge_special and enabled)
	_edge_possess = false
	_edge_reload = false
	_edge_special = false


# --- rumble -------------------------------------------------------------------------------------------

## Controller vibration when this player's pawn gets hurt (or knocked out).
func _watch_damage() -> void:
	if participant == null:
		return
	var p := participant.pawn
	if p == null or not is_instance_valid(p):
		if _last_pawn != null and is_instance_valid(_last_pawn) and not _last_pawn.alive:
			_rumble(0.6, 0.9, 0.45)
		_last_pawn = null
		_last_health = -1.0
		return
	if p != _last_pawn:
		_last_pawn = p
		_last_health = p.health
		return
	if p.health < _last_health - 0.5:
		var amt := clampf((_last_health - p.health) / 60.0, 0.15, 1.0)
		_rumble(0.25 + amt * 0.5, amt * 0.8, 0.12 + amt * 0.2)
	_last_health = p.health


func _rumble(weak: float, strong: float, dur: float) -> void:
	if not Settings.vibration or not uses_pad() or not enabled or DisplayServer.get_name() == "headless":
		return
	var targets: Array[int] = []
	if device >= 0:
		targets.append(device)
	elif Settings.last_input_pad:
		targets.append(Settings.last_pad_device)
	for d in targets:
		if d in Input.get_connected_joypads():
			Input.start_joy_vibration(d, clampf(weak, 0, 1), clampf(strong, 0, 1), dur)


func _rumble_stop() -> void:
	for d in _pads():
		Input.stop_joy_vibration(d)
