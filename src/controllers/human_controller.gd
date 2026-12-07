class_name HumanController
extends PawnController
## Local human on one device: keyboard+mouse (device -1) or one gamepad (device >= 0).
## Reads devices directly (not the shared InputMap) so split-screen players never mix inputs.
##
## Gamepad (positional, works for Switch Pro / Joy-Con pairs / Xbox / PlayStation):
##   L-stick move · R-stick look · ZR/RT fire · ZL/LT alt-fire · South jump · East crouch/brake
##   North possess/exit · West reload · R/RB special · L/LB or L3 sprint/boost · R3 camera · +/Start pause

signal camera_toggled
signal pause_requested
signal scoreboard_held(held: bool)

## -1 = keyboard+mouse, >= 0 = one gamepad, DEVICE_ANY = keyboard+mouse and every gamepad (solo play)
var device := -1
const DEVICE_ANY := -2
var enabled := true
var mouse_sensitivity := 0.0022
var pad_look_speed := Vector2(3.4, 2.3)     ## rad/s at full deflection
var invert_y := false
var deadzone := 0.18

var _edge_possess := false
var _edge_reload := false
var _edge_special := false
var _current_pawn: Pawn = null


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if device == -1 or device == DEVICE_ANY:
		_kbm_event(event)
	if device >= 0 or device == DEVICE_ANY:
		_pad_event(event)


func _kbm_event(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var rel: Vector2 = (event as InputEventMouseMotion).screen_relative
			aim_yaw -= rel.x * mouse_sensitivity
			aim_pitch -= rel.y * mouse_sensitivity * (-1.0 if invert_y else 1.0)
			_clamp_pitch()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.echo:
			return
		if k.physical_keycode == KEY_TAB:
			scoreboard_held.emit(k.pressed)
		if not k.pressed:
			return
		match k.physical_keycode:
			KEY_E, KEY_F:
				_edge_possess = true
			KEY_R:
				_edge_reload = true
			KEY_Q:
				_edge_special = true
			KEY_V:
				participant.camera_fps = not participant.camera_fps
				camera_toggled.emit()
			KEY_ESCAPE:
				pause_requested.emit()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE:
			participant.camera_fps = not participant.camera_fps
			camera_toggled.emit()


func _pad_event(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton) or (device != DEVICE_ANY and event.device != device):
		return
	var b := event as InputEventJoypadButton
	if b.button_index == JOY_BUTTON_BACK:
		scoreboard_held.emit(b.pressed)
	if not b.pressed:
		return
	match b.button_index:
		JOY_BUTTON_Y:
			_edge_possess = true
		JOY_BUTTON_X:
			_edge_reload = true
		JOY_BUTTON_RIGHT_SHOULDER:
			_edge_special = true
		JOY_BUTTON_RIGHT_STICK:
			participant.camera_fps = not participant.camera_fps
			camera_toggled.emit()
		JOY_BUTTON_START:
			pause_requested.emit()


func _process(delta: float) -> void:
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


func fill_input(pawn: Pawn, out: InputState, _delta: float) -> void:
	_current_pawn = pawn
	_clamp_pitch()
	if not enabled:
		out.move = Vector2.ZERO
		out.fire = false
		out.alt_fire = false
		out.jump = false
		out.crouch = false
		out.sprint = false
	else:
		out.move = Vector2.ZERO
		out.fire = false
		out.alt_fire = false
		out.jump = false
		out.crouch = false
		out.sprint = false
		if device == -1 or device == DEVICE_ANY:
			var mv := Vector2(
				float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
				float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
			out.move = mv.limit_length(1.0)
			var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			out.fire = captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			out.alt_fire = captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
			out.jump = Input.is_physical_key_pressed(KEY_SPACE)
			out.crouch = Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)
			out.sprint = Input.is_physical_key_pressed(KEY_SHIFT)
		if device >= 0 or device == DEVICE_ANY:
			var pm := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
			if pm.length() > out.move.length():
				out.move = Vector2(pm.x, -pm.y)
			out.fire = out.fire or _axis(JOY_AXIS_TRIGGER_RIGHT) > 0.35
			out.alt_fire = out.alt_fire or _axis(JOY_AXIS_TRIGGER_LEFT) > 0.35
			out.jump = out.jump or _button(JOY_BUTTON_A)
			out.crouch = out.crouch or _button(JOY_BUTTON_B)
			out.sprint = out.sprint or _button(JOY_BUTTON_LEFT_SHOULDER) or _button(JOY_BUTTON_LEFT_STICK)
	out.aim_yaw = aim_yaw
	out.aim_pitch = aim_pitch
	out.fps_view = participant.camera_fps if participant else false
	out.possess = out.possess or (_edge_possess and enabled)
	out.reload = out.reload or (_edge_reload and enabled)
	out.special = out.special or (_edge_special and enabled)
	_edge_possess = false
	_edge_reload = false
	_edge_special = false
