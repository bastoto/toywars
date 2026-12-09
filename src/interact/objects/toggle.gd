extends "res://src/interact/interactable.gd"
## Generic on/off object: a lamp, a light switch, a radio, the kettle, the fireplace, the oven light.
## While on: `on_nodes` show (lights, glowing bulbs, flames, steam), `off_nodes` hide, a loop sound plays,
## `knob` turns / dips. A light switch drives the room's ceiling lamps (the Lighting "CeilingLamp" lights)
## and adds its own when the mood has none.
## State: {on: bool}; `state_key` can be another key ({light: bool} on kitchen.oven, through `target_id`).

var on_nodes: Array = []
var off_nodes: Array = []
var lights: Array = []              ## Light3D shown while on (energy kept)
var loop_name := ""                 ## looping sound while on
var loop_db := -12.0
var snd_on := "switch_click"
var snd_off := "switch_click"
var knob: Node3D                    ## rotates (radio / oven knob) or dips (switch, kettle button)
var knob_turn := Vector3.ZERO       ## rotation when on
var knob_dip := Vector3.ZERO        ## offset when on
var room_light := false             ## a wall light switch: drives the room's ceiling lamps
var target_id := ""                 ## writes its state on another object's id (oven light on kitchen.oven)
var state_key := "on"
var steam_at := Vector3.ZERO        ## kettle: puffs while on
var default_on := false
var on_phrase := "Turn on"
var off_phrase := "Turn off"
var practical_kind := ""            ## the room's practical light of this kind follows it (Lighting "Practical_<kind>")
var music_path := ""                ## a radio: "current" = the soundtrack bed playing now, in sync (no extra
									## memory); else a res:// track (loaded on first use)
var done_snd := ""                  ## played when auto_off switches it off (the kettle whistle)
var auto_off := 0.0                 ## > 0: switches itself off after this many seconds (the kettle clicks off)
var _music: AudioStreamPlayer3D
var _loop: AudioStreamPlayer3D
var _steam: Timer
var _room_lights: Array = []
var _own_light: OmniLight3D
var _knob0 := Transform3D()


static func make(b: Node3D, lid: String, label_: String, at: Vector3, on_p: String, off_p: String) -> Node3D:
	var t: Node3D = load("res://src/interact/objects/toggle.gd").new()
	t.local_id = lid
	t.label = label_
	t.name = "Toggle_" + lid
	t.position = at
	t.on_phrase = on_p
	t.off_phrase = off_p
	t.reach = 6.5
	t.target_radius = 1.6
	b.add_child(t)
	return t


func finish() -> void:
	if knob:
		_knob0 = knob.transform
		for mi in merge_part(knob):
			highlight_meshes.append(mi)
	for n in on_nodes:
		(n as Node3D).visible = false


func default_state() -> Dictionary:
	if room_light:
		return {"on": _ceiling_lamps().size() > 0}
	return {state_key: default_on}


func _tid() -> String:
	return target_id if target_id.contains(".") else id.get_slice(".", 0) + "." + target_id


func _on() -> bool:
	if target_id != "":
		return bool(Interact.get_state(_tid()).get(state_key, default_on))
	return bool(state.get(state_key, default_on))


func primary_verb() -> String:
	return "toggle"


func prompt_text(_verb: String) -> String:
	return off_phrase if _on() else on_phrase


func perform(verb: String, actor: Pawn) -> bool:
	if verb != "toggle":
		return false
	var v := not _on()
	if target_id != "":
		Interact.set_state(_tid(), {state_key: v})
		Interact.emit_interacted(_tid(), "toggle", actor)
		Interact.set_state(id, {state_key: v})
	else:
		Interact.set_state(id, {state_key: v})
	if v and auto_off > 0.0:
		get_tree().create_timer(auto_off).timeout.connect(func() -> void:
			if is_instance_valid(self) and _on():
				# switched itself off: done (the kettle has boiled: it whistles)
				Interact.set_state(id, {state_key: false, "done": int(state.get("done", 0)) + 1}))
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var on := bool(s.get(state_key, default_on))
	var was := bool(old.get(state_key, default_on))
	if not instant and int(s.get("done", 0)) > int(old.get("done", 0)) and done_snd != "":
		# a loud finish (versus: heard across the room, with a ring: a distraction)
		if Interact.is_versus():
			InteractFx.loud(done_snd, focus_global())
		else:
			InteractFx.sound(done_snd, focus_global(), -4.0)
	if not instant and on == was and not old.is_empty():
		return
	for n in on_nodes:
		(n as Node3D).visible = on
	for n in off_nodes:
		(n as Node3D).visible = not on
	for l in lights:
		(l as Node3D).visible = on
	if knob:
		var to := _knob0
		if on:
			to = Transform3D(_knob0.basis * Basis.from_euler(knob_turn), _knob0.origin + knob_dip)
		if instant or not is_inside_tree():
			knob.transform = to
		else:
			create_tween().tween_property(knob, "transform", to, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if room_light:
		_set_room_light(on)
		Interact.room_light_refresh(self)
	if practical_kind != "":
		_set_practical(on)
	if on and loop_name != "" and _loop == null and is_inside_tree():
		_loop = InteractFx.loop(self, loop_name, loop_db, 8.0, 90.0)
	elif not on and _loop:
		InteractFx.stop_loop(_loop, 0.3)
		_loop = null
	if music_path != "":
		if on and _music == null and is_inside_tree() and DisplayServer.get_name() != "headless":
			var st: AudioStream = null
			var from := randf() * 20.0
			if music_path == "current":
				var bed: AudioStreamPlayer = Game.music._cur() if Game.music else null
				if bed and bed.stream and bed.playing:
					st = bed.stream
					from = bed.get_playback_position()
				else:
					var alt := Sfx.streams_for("tv_ch2")
					st = alt[0] if not alt.is_empty() else null
			else:
				st = load(music_path)
			if st is AudioStreamOggVorbis:
				(st as AudioStreamOggVorbis).loop = true
			if st == null:
				return
			_music = AudioStreamPlayer3D.new()
			_music.stream = st
			_music.volume_db = -8.0
			_music.unit_size = 14.0
			_music.max_distance = 160.0
			_music.attenuation_filter_cutoff_hz = 3500.0   # a little radio speaker
			_music.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
			add_child(_music)
			_music.position = focus
			_music.play(from)
		elif not on and _music:
			_music.queue_free()
			_music = null
	if steam_at != Vector3.ZERO:
		if on and _steam == null and is_inside_tree():
			_steam = Timer.new()
			_steam.wait_time = 0.6
			_steam.timeout.connect(func() -> void: InteractFx.puff(global_transform * steam_at, 0.9, 0.0, 3))
			add_child(_steam)
			_steam.start()
		elif not on and _steam:
			_steam.queue_free()
			_steam = null
	if not instant and is_inside_tree():
		InteractFx.sound(snd_on if on else snd_off, focus_global(), -2.0)


func on_enabled(on: bool) -> void:
	if not on:
		if _loop:
			InteractFx.stop_loop(_loop, 0.0)
			_loop = null
		if _music:
			_music.queue_free()
			_music = null


## The practical light Lighting adds for this prop (after the props are built: found on the next frame).
func _set_practical(on: bool) -> void:
	var l: Node3D = null
	var m := Game.match_node
	if m:
		var best := 60.0
		for c in m.world_root.find_children("Practical_" + practical_kind + "*", "Light3D", true, false):
			var d := (c as Node3D).global_position.distance_to(global_position)
			if d < best:
				best = d
				l = c
	if l:
		l.visible = on
		var f := l.get_node_or_null("Flicker")
		if f:
			f.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	elif is_inside_tree() and not has_meta("_prac_retry"):
		set_meta("_prac_retry", true)
		(func() -> void:
			if is_instance_valid(self):
				_set_practical(_on())).call_deferred()


func _ceiling_lamps() -> Array:
	if not _room_lights.is_empty():
		return _room_lights
	var m := Game.match_node
	if m == null:
		return []
	var room_root: Node = self
	while room_root.get_parent() and not room_root.has_meta("room_id") and room_root.get_parent() != m.world_root:
		room_root = room_root.get_parent()
	var scope: Node = room_root if room_root.has_meta("room_id") else m.world_root
	for n in scope.find_children("CeilingLamp*", "OmniLight3D", true, false):
		_room_lights.append(n)
	return _room_lights


## Wall switch: the mood's ceiling lamps follow it; by day (no lamp in the mood) it adds its own.
func _set_room_light(on: bool) -> void:
	var cl := _ceiling_lamps()
	for l in cl:
		(l as Node3D).visible = on
	if cl.is_empty():
		if on and _own_light == null and is_inside_tree():
			var m := Game.match_node
			var size: Vector3 = m.info.get("size", Vector3(144, 92, 112)) if m else Vector3(144, 92, 112)
			_own_light = OmniLight3D.new()
			_own_light.name = "SwitchLamp"
			_own_light.omni_range = maxf(size.x, size.z) * 0.9
			_own_light.omni_attenuation = 0.5
			_own_light.light_color = Color(1.0, 0.82, 0.6)
			_own_light.light_energy = 1.6
			_own_light.shadow_enabled = false
			_own_light.light_specular = 0.3
			var parent: Node3D = get_parent()
			while parent.get_parent() is Node3D and not parent.has_meta("room_id") and parent != (m.world_root if m else null):
				parent = parent.get_parent()
			var lamp := _own_light
			var place := func() -> void:
				if is_instance_valid(parent) and is_instance_valid(lamp) and lamp.get_parent() == null:
					parent.add_child(lamp)
					lamp.global_position = Vector3(parent.global_position.x, parent.global_position.y + size.y - 9.0, parent.global_position.z)
			# a room restored mid-build (house teleport) is still adding its children: add the lamp once it's ready
			if parent.is_node_ready():
				place.call()
			else:
				place.call_deferred()
		elif _own_light:
			_own_light.visible = on
