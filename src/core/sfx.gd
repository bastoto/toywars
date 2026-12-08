class_name Sfx
extends RefCounted
## Sound effects by name. Looks for res://assets/audio/sfx/<name>.ogg|.wav, or numbered
## variants <name>_1.ogg, <name>_2.ogg... (picked at random). Missing sounds are silently skipped.

static var _streams := {}     ## name -> Array[AudioStream]
static var volume_db := 0.0
static var _active := 0
static var _last := {}         ## name -> msec of last play (throttle identical sounds)
const MAX_ACTIVE := 28


static func _allow(name: String) -> bool:
	var now := Time.get_ticks_msec()
	if _active >= MAX_ACTIVE or now - int(_last.get(name, -1000)) < 35:
		return false
	_last[name] = now
	return true


static func streams_for(name: String) -> Array:
	if _streams.has(name):
		return _streams[name]
	var list: Array = []
	for ext in ["ogg", "wav", "mp3"]:
		var base := "res://assets/audio/sfx/%s.%s" % [name, ext]
		if ResourceLoader.exists(base):
			list.append(load(base))
		for i in range(1, 9):
			var v := "res://assets/audio/sfx/%s_%d.%s" % [name, i, ext]
			if ResourceLoader.exists(v):
				list.append(load(v))
	_streams[name] = list
	return list


static func play_at(name: String, pos: Vector3, vol_db := 0.0, pitch_jitter := 0.08, max_dist := 120.0, replicate := true) -> void:
	var m := Game.match_node
	if m == null:
		return
	if replicate and m.is_online():
		if not Game.is_authority():
			return # the server sends its own copy
		m.broadcast_fx("sfx", [name, pos, vol_db])
	if DisplayServer.get_name() == "headless":
		return
	var list := streams_for(name)
	if list.is_empty() or not _allow(name):
		return
	_active += 1
	var p := AudioStreamPlayer3D.new()
	p.stream = list[randi() % list.size()]
	p.volume_db = vol_db + volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.max_distance = max_dist
	p.unit_size = 12.0
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	p.area_mask = Ambience.ZONE_LAYER   # the room's reverb zone (see Ambience)
	m.fx_root.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.tree_exited.connect(func() -> void: _active = maxi(_active - 1, 0))
	p.play()


## Non-positional (UI, announcer).
static func play_ui(name: String, vol_db := 0.0, replicate := true) -> void:
	var m := Game.match_node
	if replicate and m and m.is_online():
		if not Game.is_authority():
			return
		m.broadcast_fx("sfx_ui", [name, vol_db])
	var list := streams_for(name)
	if list.is_empty() or DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = list[randi() % list.size()]
	p.volume_db = vol_db + volume_db
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	if name.begins_with("vo_") and AudioServer.get_bus_index("Voice") >= 0:
		p.bus = "Voice"   # announcer: own volume slider
	p.process_mode = Node.PROCESS_MODE_ALWAYS   # menu clicks must sound while the game is paused
	tree.root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Drops the loaded streams (called on quit).
static func clear_caches() -> void:
	_streams.clear()
	_last.clear()
