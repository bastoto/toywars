class_name TVInteract
extends Interactable
## living_room.tv: the flat TV. Off it is a dark glass screen; on it plays original procedural cartoons
## (no video files, no existing shows): flat glowing shapes animated in code, 20 times a second, only
## while it is on. Channels: 1 "Sunny Hills" (Bloop the blob hops), 2 "Deep Blue" (a fish, bubbles,
## seaweed), 3 "Star Hop" (a little rocket, a ringed planet), 4 "Night Lantern" (a glowing lantern and
## the moon: the story's broadcast). Changing channel flashes static; power on/off is a CRT line.
## Its own power button (bottom right of the frame) toggles it; the remote (RemoteButton) does the rest.
## Volume 0..3 plays each channel's jingle; 3 is the funny one: it BLARES and shakes the room.
## State: {on: bool, channel: 1..4, volume: 0..3}.

const CHANNELS := 4
const FPS := 20.0

var screen_size := Vector2(49.0, 27.6)
var _screen_off: MeshInstance3D      ## the room's screen quad (the old still picture)
var _off_mat: Material
var _pic: Node3D                     ## picture root (scaled for the CRT power line)
var _chans: Array[Node3D] = []
var _anims: Array = []               ## per channel: Array of [node, kind, params]
var _static: Node3D
var _osd: Node3D
var _osd_label: MeshInstance3D
var _timer: Timer
var _t := 0.0
var _tween: Tween
var _sound: AudioStreamPlayer3D
var _light: OmniLight3D
var _button: Node3D


## Builds the TV's working screen. `screen` = the room's screen quad (kept as the still picture when the
## objects are off in versus), centred where this node goes.
static func build(b: Node3D, screen: MeshInstance3D, size: Vector2, button_at: Vector3) -> TVInteract:
	var tv := TVInteract.new()
	tv.local_id = "tv"
	tv.label = "TV"
	tv.name = "TVInteract"
	tv.screen_size = size
	tv._screen_off = screen
	screen.set_meta("no_merge", true) # toggled on/off: keep it out of the mesh merging / static batching
	tv.position = screen.position
	tv.reach = 7.0
	tv.target_radius = 1.6
	tv.focus = button_at - screen.position
	b.add_child(tv)
	tv._build(button_at - screen.position)
	return tv


func default_state() -> Dictionary:
	return {"on": false, "channel": 1, "volume": 1}


func primary_verb() -> String:
	return "toggle"


func prompt_text(_verb: String) -> String:
	return "Turn off the TV" if bool(state.get("on", false)) else "Turn on the TV"


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "toggle":
		return false
	Interact.set_state(id, {"on": not bool(state.get("on", false))})
	return true


func on_enabled(on: bool) -> void:
	if not on:
		_screen_off.material_override = _off_mat_still()
		_screen_off.visible = true
		if _pic:
			_pic.visible = false
		_run(false)
		_stop_sound()
		_set_light(true)
	else:
		_apply(state if not state.is_empty() else default_state(), {}, true)


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	if not enabled:
		return
	var on := bool(s.get("on", false))
	var was := bool(old.get("on", false))
	var ch := clampi(int(s.get("channel", 1)), 1, CHANNELS)
	var och := int(old.get("channel", ch))
	var vol := clampi(int(s.get("volume", 1)), 0, 3)
	var ovol := int(old.get("volume", vol))
	if on:
		_ensure_picture()
	# full volume drowns the footsteps around the TV (every peer: footsteps are local sounds)
	if on and vol >= 3 and Interact.is_versus():
		Interact.set_mask(id, global_position, 55.0)
	else:
		Interact.clear_mask(id)
	_show_channel(ch)
	_set_light(on)
	if _tween:
		_tween.kill()
	if instant or not is_inside_tree():
		_screen_off.visible = not on
		_screen_off.material_override = _off_mat
		if _pic:
			_pic.visible = on
			_pic.scale = Vector3.ONE
		_run(on)
		if on:
			_play_sound(ch, vol)
		else:
			_stop_sound()
		return
	if on and not was:
		_screen_off.visible = false
		_pic.visible = true
		_pic.scale = Vector3(1.0, 0.02, 1.0)
		_tween = create_tween()
		_tween.tween_property(_pic, "scale", Vector3(1, 1, 1), 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		_run(true)
		InteractFx.sound("tv_on", global_position)
		_play_sound(ch, vol)
		_flash_osd("CH %d" % ch)
	elif was and not on:
		_tween = create_tween()
		_tween.tween_property(_pic, "scale", Vector3(1, 0.02, 1), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_property(_pic, "scale", Vector3(0.01, 0.01, 1), 0.12)
		_tween.tween_callback(func() -> void:
			_pic.visible = false
			_screen_off.visible = true
			_screen_off.material_override = _off_mat
			_run(false))
		InteractFx.sound("tv_off", global_position)
		_stop_sound()
	elif on:
		if ch != och:
			_static_burst()
			_play_sound(ch, vol)
			_flash_osd("CH %d" % ch)
		elif vol != ovol:
			_play_sound(ch, vol)
			_flash_osd("VOL " + "|".repeat(vol) if vol > 0 else "MUTE")
			if vol >= 3:
				# the funny max: the picture throbs and the room shakes
				var m := Game.match_node
				if m:
					m.shake_at(global_position, 60.0)
				var tw := create_tween()
				tw.tween_property(_pic, "scale", Vector3(1.04, 1.04, 1), 0.08)
				tw.tween_property(_pic, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Remote / story helpers (server): change channel or volume through the registry (works unloaded).
static func step_channel(tv_id: String, d: int) -> void:
	var s := Interact.get_state(tv_id)
	var ch := wrapi(int(s.get("channel", 1)) - 1 + d, 0, CHANNELS) + 1
	Interact.set_state(tv_id, {"channel": ch})


static func step_volume(tv_id: String) -> void:
	var s := Interact.get_state(tv_id)
	Interact.set_state(tv_id, {"volume": wrapi(int(s.get("volume", 1)) + 1, 0, 4)})


# --- running ----------------------------------------------------------------------------------------

func _run(on: bool) -> void:
	if on and _timer == null:
		_timer = Timer.new()
		_timer.wait_time = 1.0 / FPS
		_timer.timeout.connect(_tick)
		add_child(_timer)
		_timer.start()
	elif not on and _timer:
		_timer.queue_free()
		_timer = null


func _set_light(on: bool) -> void:
	if _light == null or not is_instance_valid(_light):
		_light = _find_light()
		if _light == null and is_inside_tree():
			# the room's practical lights are added after the props: try again once the build is done
			(func() -> void:
				if is_instance_valid(self):
					_light = _find_light()
					if _light:
						_set_light(bool(state.get("on", false)) or not enabled)).call_deferred()
			return
	if _light:
		_light.visible = on
		var f := _light.get_node_or_null("Flicker")
		if f:
			f.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## The room's TV practical light (Lighting.practicals adds it after the props: found lazily).
func _find_light() -> OmniLight3D:
	var m := Game.match_node
	if m == null:
		return null
	var best: OmniLight3D = null
	var best_d := 80.0
	# (single-room maps: children of the world root; the apartment: under the room's root)
	for c in m.world_root.find_children("Practical_tv*", "OmniLight3D", true, false):
		if c is OmniLight3D:
			var d := (c as Node3D).global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = c
	return best


func _play_sound(ch: int, vol: int) -> void:
	_stop_sound()
	if vol <= 0:
		return
	_sound = InteractFx.loop(self, "tv_ch%d" % ch, [-40.0, -12.0, -5.0, 2.0][vol], 10.0 + vol * 6.0, 120.0 + vol * 60.0)
	if _sound:
		_sound.position = Vector3(0, -8.0, 2.0)


func _stop_sound() -> void:
	if _sound:
		InteractFx.stop_loop(_sound, 0.1)
		_sound = null


func _show_channel(ch: int) -> void:
	if _pic == null:
		return
	_ensure_channel(ch - 1)
	for i in _chans.size():
		if _chans[i]:
			_chans[i].visible = i == ch - 1


func _static_burst() -> void:
	if _static == null:
		# built on the first channel change only
		_static = Node3D.new()
		_static.position.z = 0.5
		_pic.add_child(_static)
		_rect(_static, Vector2(screen_size.x, screen_size.y), Vector3.ZERO, Color(0.42, 0.42, 0.46))
		for k in 9:
			_rect(_static, Vector2(screen_size.x * 0.5, 1.2), Vector3(0, -screen_size.y * 0.42 + k * screen_size.y * 0.1, 0.02), Color(0.75, 0.75, 0.8) if k % 2 == 0 else Color(0.2, 0.2, 0.24))
		for n in _static.get_children():
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static.visible = true
	for c in _static.get_children():
		(c as Node3D).scale.x = randf_range(0.2, 1.0)
	InteractFx.sound("tv_static", global_position, -6.0)
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if is_instance_valid(_static):
			_static.visible = false)


func _flash_osd(text: String) -> void:
	_osd_label.mesh = MeshGen.text_mesh(text, 2.6, 0.05)
	_osd.visible = true
	var tag := randi()
	_osd.set_meta("tag", tag)
	get_tree().create_timer(1.6).timeout.connect(func() -> void:
		if is_instance_valid(_osd) and int(_osd.get_meta("tag", 0)) == tag:
			_osd.visible = false)


## 20 Hz: animate the current channel's shapes (and the static, while it shows).
func _tick() -> void:
	_t += 1.0 / FPS
	var ch := clampi(int(state.get("channel", 1)), 1, CHANNELS) - 1
	for a in _anims[ch]:
		_animate(a[0], str(a[1]), a[2])
	if _static and _static.visible:
		for c in _static.get_children():
			(c as Node3D).position.x = randf_range(-screen_size.x * 0.3, screen_size.x * 0.3)


func _animate(n: Node3D, kind: String, p: Array) -> void:
	var t := _t
	var hw := screen_size.x * 0.5
	var hh := screen_size.y * 0.5
	match kind:
		"spin":
			n.rotation.z = -t * float(p[0])
		"hop":   # Bloop: hops across and back, squashing on landings
			var u := fmod(t * 0.12, 2.0)
			var x := lerpf(-hw * 0.62, hw * 0.62, u if u < 1.0 else 2.0 - u)
			var ph := fmod(t * 1.6, 1.0)
			var y := sin(ph * PI) * 6.5
			var sq := 1.0 + (0.25 if ph < 0.12 or ph > 0.9 else -0.08)
			n.position = Vector3(x, float(p[0]) + y, n.position.z)
			n.scale = Vector3((1.0 if u < 1.0 else -1.0) * (2.0 - sq), sq, 1.0)
		"drift":  # clouds: slide, pop in at one edge and out at the other
			var span := screen_size.x * 0.9
			var x2 := fmod(float(p[1]) + t * float(p[0]), span) - span * 0.5
			n.position.x = x2
			var edge := clampf((span * 0.5 - absf(x2)) / 5.0, 0.0, 1.0)
			n.scale = Vector3.ONE * edge
		"swim":
			var u2 := fmod(t * 0.09, 2.0)
			n.position.x = lerpf(-hw * 0.6, hw * 0.6, u2 if u2 < 1.0 else 2.0 - u2)
			n.position.y = float(p[0]) + sin(t * 2.2) * 1.5
			n.scale.x = 1.0 if u2 < 1.0 else -1.0
			n.rotation.z = sin(t * 2.2) * 0.08
		"bubble":
			var v := fmod(float(p[1]) + t * float(p[0]), screen_size.y * 0.85)
			n.position.y = -hh + 3.0 + v
			n.position.x = float(p[2]) + sin(t * 3.0 + float(p[1])) * 0.6
			var top := clampf((screen_size.y * 0.85 - v) / 2.0, 0.0, 1.0)
			n.scale = Vector3.ONE * top
		"sway":
			n.rotation.z = sin(t * 1.4 + float(p[0])) * 0.22
		"twinkle":
			n.scale = Vector3.ONE * (0.55 + 0.45 * absf(sin(t * float(p[0]) + float(p[1]))))
		"bob":
			n.position.y = float(p[0]) + sin(t * 1.8) * 1.6
			n.rotation.z = sin(t * 1.1) * 0.12
		"flame":
			n.scale = Vector3(1.0, 0.7 + 0.5 * absf(sin(t * 17.0)), 1.0)
		"glow":
			n.scale = Vector3.ONE * (0.9 + 0.12 * sin(t * 2.4))


# --- building ---------------------------------------------------------------------------------------

func _off_mat_still() -> Material:
	return _screen_off.get_meta("still_mat") as Material


func _build(button_at: Vector3) -> void:
	_screen_off.set_meta("still_mat", _screen_off.material_override)
	_off_mat = RoomMats.black_glass()
	# the picture is built the first time the TV comes on (versus without objects: never)
	_build_button(button_at)


## Picture root, static and on-screen display (first time on). Channels are built when first shown.
func _ensure_picture() -> void:
	if _pic:
		return
	_pic = Node3D.new()
	_pic.name = "Picture"
	add_child(_pic)
	for i in CHANNELS:
		_chans.append(null)
		_anims.append([])
	# on-screen display (top right)
	_osd = Node3D.new()
	_osd.position = Vector3(screen_size.x * 0.5 - 8.0, screen_size.y * 0.5 - 3.2, 0.6)
	_pic.add_child(_osd)
	_osd_label = MeshGen.inst(MeshGen.text_mesh("CH 1", 2.6, 0.05), Mats.emissive(Color(0.55, 1.0, 0.45), 0.6), Vector3.ZERO, _osd)
	_osd.visible = false
	for n in _pic.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pic.visible = false


func _ensure_channel(i: int) -> void:
	if _chans[i] != null:
		return
	var root := Node3D.new()
	root.name = "Ch%d" % (i + 1)
	_pic.add_child(root)
	_chans[i] = root
	match i:
		0: _ch_hills(root, _anims[0])
		1: _ch_ocean(root, _anims[1])
		2: _ch_space(root, _anims[2])
		_: _ch_lantern(root, _anims[3])
	# fewer nodes: merge the still shapes into one mesh per colour, and each moving group on its own
	var movers: Array = []
	for e in _anims[i]:
		var mv: Node3D = e[0]
		mv.set_meta("no_merge", true)
		movers.append(mv)
	merge_part(root)
	for mv in movers:
		mv.remove_meta("no_merge")
		merge_part(mv)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The TV's own power button + its standby light, bottom right of the frame.
func _build_button(button_at: Vector3) -> void:
	_button = Node3D.new()
	_button.position = button_at
	add_child(_button)
	var btn := MeshGen.rcyl(0.7, 0.5, 0.15, Mats.toy(Color(0.2, 0.2, 0.22), 0.3, "gloss"), Vector3.ZERO, _button, 14)
	btn.rotation.x = PI * 0.5
	var led := MeshGen.sphere(0.22, Mats.emissive(Color(1.0, 0.25, 0.2), 1.5), Vector3(-1.6, 0, 0.1), _button, 8)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	highlight_meshes.append(btn)


## Flat glowing shapes (unshaded: a lit screen; one shader for every colour).
func _mat(c: Color) -> Material:
	return Mats.emissive(c, 0.15)


func _rect(parent: Node3D, sz: Vector2, pos: Vector3, c: Color) -> MeshInstance3D:
	return MeshGen.inst(MeshGen.rounded_box(Vector3(sz.x, sz.y, 0.04), 0.01, 1), _mat(c), pos, parent)


func _disc(parent: Node3D, r: float, pos: Vector3, c: Color, segs := 24) -> MeshInstance3D:
	var d := MeshGen.cylinder(r, 0.04, _mat(c), pos, parent, -1.0, segs)
	d.rotation.x = PI * 0.5
	return d


func _poly(parent: Node3D, pts: PackedVector2Array, pos: Vector3, c: Color, key: String) -> MeshInstance3D:
	return MeshGen.inst(MeshGen.extrude(pts, 0.04, 0.0, key), _mat(c), pos, parent)


## A wavy band along the bottom of the screen (hills, sand), clipped to the screen rect.
func _band(top: float, amp: float, waves: float, phase: float) -> PackedVector2Array:
	var hw := screen_size.x * 0.5
	var hh := screen_size.y * 0.5
	var pts := PackedVector2Array()
	pts.append(Vector2(hw, -hh))
	pts.append(Vector2(-hw, -hh))
	for i in 25:
		var x := -hw + screen_size.x * i / 24.0
		pts.append(Vector2(x, top + sin(i / 24.0 * TAU * waves + phase) * amp))
	return pts


func _eyes(parent: Node3D, at: Vector3, s: float) -> void:
	for e in [-1.0, 1.0]:
		_disc(parent, 0.55 * s, at + Vector3(e * 0.8 * s, 0.3 * s, 0.02), Color(0.98, 0.97, 0.94), 14)
		_disc(parent, 0.28 * s, at + Vector3(e * 0.8 * s + 0.12 * s, 0.22 * s, 0.04), Color(0.08, 0.08, 0.12), 10)


func _ch_hills(r: Node3D, a: Array) -> void:
	var hw := screen_size.x * 0.5
	var hh := screen_size.y * 0.5
	_rect(r, screen_size, Vector3(0, 0, 0.0), Color(0.42, 0.72, 0.95))
	_rect(r, Vector2(screen_size.x, screen_size.y * 0.45), Vector3(0, hh - screen_size.y * 0.225, 0.01), Color(0.3, 0.6, 0.9))
	var sun := Node3D.new()
	sun.position = Vector3(hw - 9.0, hh - 7.0, 0.03)
	r.add_child(sun)
	_disc(sun, 3.2, Vector3.ZERO, Color(1.0, 0.86, 0.25))
	for k in 8:
		var ray := _rect(sun, Vector2(0.8, 2.2), Vector3(0, 4.6, -0.01), Color(1.0, 0.74, 0.2))
		var pv := Node3D.new()
		sun.add_child(pv)
		pv.rotation.z = TAU * k / 8.0
		ray.reparent(pv, false)
	a.append([sun, "spin", [0.5]])
	for c in 3:
		var cl := Node3D.new()
		cl.position = Vector3(0, hh - 5.0 - c * 2.6, 0.04 + c * 0.01)
		r.add_child(cl)
		for b in [[-1.6, 0.0, 1.6], [0.0, 0.6, 2.1], [1.7, 0.0, 1.5]]:
			_disc(cl, float(b[2]), Vector3(float(b[0]), float(b[1]), 0), Color(0.97, 0.97, 1.0), 18)
		a.append([cl, "drift", [2.0 + c * 0.7, c * 15.0]])
	_poly(r, _band(-hh * 0.15, 2.2, 1.3, 0.4), Vector3(0, 0, 0.06), Color(0.35, 0.7, 0.3), "tv_hill_a")
	_poly(r, _band(-hh * 0.45, 1.6, 2.1, 2.0), Vector3(0, 0, 0.07), Color(0.22, 0.55, 0.22), "tv_hill_b")
	# Bloop the blob
	var bloop := Node3D.new()
	bloop.position = Vector3(0, -hh * 0.45, 0.1)
	r.add_child(bloop)
	var body := _disc(bloop, 2.6, Vector3(0, 2.6, 0), Color(1.0, 0.55, 0.2), 28)
	body.scale = Vector3(1.0, 1.0, 0.9)
	_eyes(bloop, Vector3(0.4, 3.2, 0.02), 1.0)
	_disc(bloop, 0.5, Vector3(1.6, 2.0, 0.03), Color(1.0, 0.45, 0.5), 10)
	a.append([bloop, "hop", [-hh * 0.45]])


func _ch_ocean(r: Node3D, a: Array) -> void:
	var hw := screen_size.x * 0.5
	var hh := screen_size.y * 0.5
	_rect(r, screen_size, Vector3.ZERO, Color(0.08, 0.38, 0.55))
	_rect(r, Vector2(screen_size.x, screen_size.y * 0.35), Vector3(0, hh - screen_size.y * 0.175, 0.01), Color(0.12, 0.5, 0.68))
	_poly(r, _band(-hh * 0.7, 0.8, 1.5, 1.0), Vector3(0, 0, 0.03), Color(0.85, 0.72, 0.42), "tv_sand")
	for k in 4:
		var sw := Node3D.new()
		sw.position = Vector3(-hw * 0.7 + k * hw * 0.48, -hh * 0.72, 0.04)
		r.add_child(sw)
		for j in 4:
			_rect(sw, Vector2(0.9, 2.4), Vector3(sin(j) * 0.3, 1.2 + j * 2.2, 0), Color(0.22, 0.62, 0.32))
		a.append([sw, "sway", [k * 1.3]])
	var fish := Node3D.new()
	fish.position = Vector3(0, 0, 0.08)
	r.add_child(fish)
	var fb := _disc(fish, 2.6, Vector3.ZERO, Color(1.0, 0.6, 0.15), 24)
	fb.scale = Vector3(1.5, 1.0, 1.0)
	_poly(fish, PackedVector2Array([Vector2(-3.6, 0), Vector2(-6.2, 2.0), Vector2(-6.2, -2.0)]), Vector3(0, 0, -0.01), Color(1.0, 0.45, 0.12), "tv_fish_tail")
	_eyes(fish, Vector3(2.0, 0.5, 0.02), 0.7)
	for s in 3:
		_rect(fish, Vector2(0.5, 3.6), Vector3(-0.8 + s * 1.2, 0, 0.02), Color(1.0, 0.92, 0.85))
	a.append([fish, "swim", [1.0]])
	for k in 6:
		var bb := Node3D.new()
		bb.position = Vector3(-hw * 0.6 + k * hw * 0.25, 0, 0.1)
		r.add_child(bb)
		_disc(bb, 0.5 + (k % 3) * 0.25, Vector3.ZERO, Color(0.7, 0.9, 1.0), 12)
		a.append([bb, "bubble", [3.0 + (k % 3), k * 4.0, bb.position.x]])


func _ch_space(r: Node3D, a: Array) -> void:
	var hw := screen_size.x * 0.5
	var hh := screen_size.y * 0.5
	_rect(r, screen_size, Vector3.ZERO, Color(0.08, 0.07, 0.22))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 14:
		var st := Node3D.new()
		st.position = Vector3(rng.randf_range(-hw + 1, hw - 1), rng.randf_range(-hh + 1, hh - 1), 0.02)
		r.add_child(st)
		_disc(st, rng.randf_range(0.18, 0.4), Vector3.ZERO, Color(1.0, 0.95, 0.75), 8)
		a.append([st, "twinkle", [rng.randf_range(1.5, 4.0), rng.randf() * TAU]])
	_disc(r, 5.2, Vector3(-hw * 0.55, hh * 0.25, 0.04), Color(0.55, 0.4, 0.85), 28)
	var ring := _rect(r, Vector2(15.0, 0.9), Vector3(-hw * 0.55, hh * 0.25, 0.05), Color(0.95, 0.75, 0.4))
	ring.rotation.z = 0.25
	var rk := Node3D.new()
	rk.position = Vector3(hw * 0.35, 0, 0.08)
	r.add_child(rk)
	_rect(rk, Vector2(3.4, 7.0), Vector3.ZERO, Color(0.92, 0.92, 0.95))
	_poly(rk, PackedVector2Array([Vector2(-1.7, 3.5), Vector2(1.7, 3.5), Vector2(0, 6.6)]), Vector3(0, 0, 0.01), Color(0.9, 0.25, 0.25), "tv_rocket_nose")
	for s in [-1.0, 1.0]:
		_poly(rk, PackedVector2Array([Vector2(s * 1.7, -1.0), Vector2(s * 3.6, -3.8), Vector2(s * 1.7, -3.5)]) if s < 0 else PackedVector2Array([Vector2(s * 1.7, -1.0), Vector2(s * 1.7, -3.5), Vector2(s * 3.6, -3.8)]), Vector3(0, 0, 0.01), Color(0.9, 0.25, 0.25), "tv_rocket_fin_%d" % int(s))
	_disc(rk, 1.0, Vector3(0, 1.0, 0.02), Color(0.4, 0.75, 1.0), 16)
	var fl := Node3D.new()
	fl.position = Vector3(0, -3.5, -0.01)
	rk.add_child(fl)
	_poly(fl, PackedVector2Array([Vector2(-1.3, 0), Vector2(1.3, 0), Vector2(0, -4.0)]), Vector3.ZERO, Color(1.0, 0.6, 0.15), "tv_flame")
	a.append([fl, "flame", []])
	a.append([rk, "bob", [0.0]])


func _ch_lantern(r: Node3D, a: Array) -> void:
	var hw := screen_size.x * 0.5
	var hh := screen_size.y * 0.5
	_rect(r, screen_size, Vector3.ZERO, Color(0.16, 0.1, 0.3))
	_disc(r, 3.0, Vector3(hw - 8.0, hh - 6.0, 0.02), Color(0.98, 0.94, 0.78), 24)
	_disc(r, 2.6, Vector3(hw - 6.9, hh - 5.3, 0.03), Color(0.16, 0.1, 0.3), 24)
	var glow := Node3D.new()
	glow.position = Vector3(0, -1.0, 0.04)
	r.add_child(glow)
	_disc(glow, 7.5, Vector3.ZERO, Color(0.45, 0.3, 0.45), 32)
	_disc(glow, 5.2, Vector3(0, 0, 0.01), Color(0.7, 0.5, 0.45), 32)
	a.append([glow, "glow", []])
	var lantern := Node3D.new()
	lantern.position = Vector3(0, -1.0, 0.08)
	r.add_child(lantern)
	_rect(lantern, Vector2(4.6, 6.0), Vector3.ZERO, Color(1.0, 0.82, 0.4))
	_rect(lantern, Vector2(5.8, 0.9), Vector3(0, 3.3, 0.01), Color(0.35, 0.25, 0.2))
	_rect(lantern, Vector2(5.8, 0.9), Vector3(0, -3.3, 0.01), Color(0.35, 0.25, 0.2))
	_rect(lantern, Vector2(0.5, 6.0), Vector3(-2.2, 0, 0.01), Color(0.35, 0.25, 0.2))
	_rect(lantern, Vector2(0.5, 6.0), Vector3(2.2, 0, 0.01), Color(0.35, 0.25, 0.2))
	var hook := MeshGen.torus(0.7, 1.1, _mat(Color(0.35, 0.25, 0.2)), Vector3(0, 4.4, 0), lantern)
	hook.rotation.x = PI * 0.5
	_disc(lantern, 1.1, Vector3(0, -0.4, 0.02), Color(1.0, 0.97, 0.85), 16)
	a.append([lantern, "bob", [-1.0]])
	for k in 8:
		var st := Node3D.new()
		st.position = Vector3(-hw + 3.0 + k * (screen_size.x - 6.0) / 7.0, hh - 2.5 - (k % 3) * 3.0, 0.02)
		r.add_child(st)
		_disc(st, 0.3, Vector3.ZERO, Color(1.0, 0.95, 0.7), 8)
		a.append([st, "twinkle", [2.0 + k * 0.3, k]])
