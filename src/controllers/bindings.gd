class_name Bindings
extends RefCounted
## Rebindable controls. Every gameplay action has up to two keyboard/mouse slots and two gamepad slots.
## A binding is a short string so it saves cleanly in settings.cfg:
##   "k:<physical keycode>"   keyboard key (layout independent: the key at the W position stays "forward")
##   "m:<button>"             mouse button
##   "b:<joy button>"         gamepad button
##   "a:<joy axis>+" / "-"    gamepad axis half (triggers, or a stick direction)
## The live table is Settings.bindings (action -> {"kb": [..], "pad": [..]}). HumanController reads it.

const ACTIONS := [
	"move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "sprint",
	"fire", "alt_fire", "possess", "interact", "reload", "special", "camera", "scoreboard", "radio", "radio_prev", "radio_next", "pause",
]
## Actions that can't be rebound (so the pause menu is always reachable).
const LOCKED := ["pause"]
## Movement keys only exist on the keyboard: the gamepad moves with the left stick.
const KB_ONLY := ["move_forward", "move_back", "move_left", "move_right"]

const LABELS := {
	"move_forward": "Move forward", "move_back": "Move back", "move_left": "Move left", "move_right": "Move right",
	"jump": "Jump / ascend", "crouch": "Brake / descend", "sprint": "Sprint / boost", "fire": "Fire",
	"alt_fire": "Alt fire / grenade", "possess": "Take over toy / exit",
	"interact": "Use object (open, press...)", "reload": "Reload", "special": "Special move",
	"camera": "First / third person", "scoreboard": "Scoreboard (hold)", "pause": "Pause menu",
	"radio": "Radio on / off (vehicles)", "radio_prev": "Previous radio station", "radio_next": "Next radio station",
}

const AXIS_THRESHOLD := 0.35


static func defaults() -> Dictionary:
	return {
		"move_forward": {"kb": ["k:%d" % KEY_W], "pad": []},
		"move_back": {"kb": ["k:%d" % KEY_S], "pad": []},
		"move_left": {"kb": ["k:%d" % KEY_A], "pad": []},
		"move_right": {"kb": ["k:%d" % KEY_D], "pad": []},
		"jump": {"kb": ["k:%d" % KEY_SPACE], "pad": ["b:%d" % JOY_BUTTON_A]},
		"crouch": {"kb": ["k:%d" % KEY_CTRL, "k:%d" % KEY_C], "pad": ["b:%d" % JOY_BUTTON_B]},
		"sprint": {"kb": ["k:%d" % KEY_SHIFT], "pad": ["b:%d" % JOY_BUTTON_LEFT_SHOULDER, "b:%d" % JOY_BUTTON_LEFT_STICK]},
		"fire": {"kb": ["m:%d" % MOUSE_BUTTON_LEFT], "pad": ["a:%d+" % JOY_AXIS_TRIGGER_RIGHT]},
		"alt_fire": {"kb": ["m:%d" % MOUSE_BUTTON_RIGHT], "pad": ["a:%d+" % JOY_AXIS_TRIGGER_LEFT]},
		"possess": {"kb": ["k:%d" % KEY_E, "k:%d" % KEY_F], "pad": ["b:%d" % JOY_BUTTON_Y]},
		# interact shares E with possess and X with reload: when an object is targeted the press uses it,
		# otherwise the button keeps its old job (HumanController). Versus modes have no objects by default.
		"interact": {"kb": ["k:%d" % KEY_E], "pad": ["b:%d" % JOY_BUTTON_X]},
		"reload": {"kb": ["k:%d" % KEY_R], "pad": ["b:%d" % JOY_BUTTON_X]},
		"special": {"kb": ["k:%d" % KEY_Q], "pad": ["b:%d" % JOY_BUTTON_RIGHT_SHOULDER]},
		"camera": {"kb": ["k:%d" % KEY_V, "m:%d" % MOUSE_BUTTON_MIDDLE], "pad": ["b:%d" % JOY_BUTTON_RIGHT_STICK]},
		"scoreboard": {"kb": ["k:%d" % KEY_TAB], "pad": ["b:%d" % JOY_BUTTON_BACK]},
		"pause": {"kb": ["k:%d" % KEY_ESCAPE], "pad": ["b:%d" % JOY_BUTTON_START]},
		# vehicle radio (docs/RADIO.md): the D-pad is free in play; the mouse wheel and 1-5 also tune (HumanController)
		"radio": {"kb": ["k:%d" % KEY_T], "pad": ["b:%d" % JOY_BUTTON_DPAD_UP]},
		"radio_prev": {"kb": ["k:%d" % KEY_COMMA], "pad": ["b:%d" % JOY_BUTTON_DPAD_LEFT]},
		"radio_next": {"kb": ["k:%d" % KEY_PERIOD], "pad": ["b:%d" % JOY_BUTTON_DPAD_RIGHT]},
	}


## Fills gaps in a saved table (new actions added in later versions keep their defaults).
static func sanitize(table: Variant) -> Dictionary:
	var out := defaults()
	if not (table is Dictionary):
		return out
	for a in ACTIONS:
		if a in LOCKED or not (table as Dictionary).has(a):
			continue
		var e: Variant = table[a]
		if not (e is Dictionary):
			continue
		for col in ["kb", "pad"]:
			var list: Array = []
			for code in (e as Dictionary).get(col, []):
				if code is String and is_valid(code) and list.size() < 2:
					list.append(code)
			out[a][col] = list
	return out


static func is_valid(code: String) -> bool:
	return code.length() > 2 and code[1] == ":" and code[0] in ["k", "m", "b", "a"]


static func kind(code: String) -> String:
	return code.substr(0, 1)


static func num(code: String) -> int:
	return int(code.substr(2).trim_suffix("+").trim_suffix("-"))


static func axis_sign(code: String) -> float:
	return -1.0 if code.ends_with("-") else 1.0


static func is_pad_code(code: String) -> bool:
	return code.begins_with("b:") or code.begins_with("a:")


## Binding string for an input event (or "" when the event can't be bound).
static func code_from_event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		var pk := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		return "k:%d" % pk if pk != KEY_NONE else ""
	if ev is InputEventMouseButton:
		var mb := (ev as InputEventMouseButton).button_index
		if mb in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			return ""
		return "m:%d" % mb
	if ev is InputEventJoypadButton:
		return "b:%d" % (ev as InputEventJoypadButton).button_index
	if ev is InputEventJoypadMotion:
		var jm := ev as InputEventJoypadMotion
		if absf(jm.axis_value) < 0.6:
			return ""
		return "a:%d%s" % [jm.axis, "+" if jm.axis_value > 0.0 else "-"]
	return ""


## Does this event press (true) / release (false) the binding? null = unrelated.
static func event_matches(code: String, ev: InputEvent) -> Variant:
	match kind(code):
		"k":
			if ev is InputEventKey:
				var k := ev as InputEventKey
				var pk := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
				if pk == num(code):
					return k.pressed
		"m":
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == num(code):
				return (ev as InputEventMouseButton).pressed
		"b":
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == num(code):
				return (ev as InputEventJoypadButton).pressed
		"a":
			if ev is InputEventJoypadMotion and (ev as InputEventJoypadMotion).axis == num(code):
				return (ev as InputEventJoypadMotion).axis_value * axis_sign(code) > AXIS_THRESHOLD
	return null


## Short human label of a binding (layout-aware for keys: AZERTY shows Z/Q for the W/A positions).
static func label(code: String, style := "xbox") -> String:
	if code == "":
		return "—"
	var n := num(code)
	match kind(code):
		"k":
			var shown := DisplayServer.keyboard_get_label_from_physical(n as Key) if DisplayServer.get_name() != "headless" else n as Key
			if shown == KEY_NONE:
				shown = n as Key
			var s := OS.get_keycode_string(shown)
			s = {"Comma": ",", "Period": ".", "Semicolon": ";", "Colon": ":", "Slash": "/", "Exclam": "!"}.get(s, s)   # punctuation as itself
			match n:
				KEY_SPACE: s = "Space"
				KEY_CTRL: s = "Ctrl"
				KEY_SHIFT: s = "Shift"
				KEY_ALT: s = "Alt"
				KEY_ESCAPE: s = "Esc"
				KEY_TAB: s = "Tab"
				KEY_ENTER: s = "Enter"
				KEY_BACKSPACE: s = "Bksp"
				KEY_CAPSLOCK: s = "Caps"
			return s
		"m":
			return {1: "LMB", 2: "RMB", 3: "MMB", 8: "Mouse 4", 9: "Mouse 5"}.get(n, "Mouse %d" % n)
		"b":
			return pad_button_label(n, style)
		"a":
			return pad_axis_label(n, axis_sign(code), style)
	return "?"


static func pad_button_label(b: int, style := "xbox") -> String:
	var xbox := {0: "A", 1: "B", 2: "X", 3: "Y", 4: "View", 5: "Guide", 6: "Menu", 7: "LS", 8: "RS", 9: "LB", 10: "RB",
		11: "D-pad Up", 12: "D-pad Down", 13: "D-pad Left", 14: "D-pad Right", 15: "Share"}
	var ps := {0: "Cross", 1: "Circle", 2: "Square", 3: "Triangle", 4: "Create", 5: "PS", 6: "Options", 7: "L3", 8: "R3", 9: "L1", 10: "R1"}
	var nin := {0: "B", 1: "A", 2: "Y", 3: "X", 4: "-", 5: "Home", 6: "+", 7: "LS", 8: "RS", 9: "L", 10: "R"}
	var t: Dictionary = ps if style == "ps" else (nin if style == "nintendo" else xbox)
	return str(t.get(b, xbox.get(b, "Button %d" % b)))


static func pad_axis_label(ax: int, sign: float, style := "xbox") -> String:
	match ax:
		JOY_AXIS_TRIGGER_LEFT:
			return "L2" if style == "ps" else ("ZL" if style == "nintendo" else "LT")
		JOY_AXIS_TRIGGER_RIGHT:
			return "R2" if style == "ps" else ("ZR" if style == "nintendo" else "RT")
		JOY_AXIS_LEFT_X:
			return "L Stick " + ("Right" if sign > 0 else "Left")
		JOY_AXIS_LEFT_Y:
			return "L Stick " + ("Down" if sign > 0 else "Up")
		JOY_AXIS_RIGHT_X:
			return "R Stick " + ("Right" if sign > 0 else "Left")
		JOY_AXIS_RIGHT_Y:
			return "R Stick " + ("Down" if sign > 0 else "Up")
	return "Axis %d" % ax


## Controller family from its name, for button prompts ("xbox", "ps", "nintendo").
static func style_for_joy(device: int) -> String:
	var n := Input.get_joy_name(device).to_lower() if device >= 0 else ""
	if n.contains("ps") or n.contains("dualsense") or n.contains("dualshock") or n.contains("playstation") or n.contains("sony"):
		return "ps"
	if n.contains("nintendo") or n.contains("switch") or n.contains("joy-con") or n.contains("pro controller"):
		return "nintendo"
	return "xbox"
