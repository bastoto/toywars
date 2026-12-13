extends Node
## Vehicle radio checks (docs/RADIO.md). Headless, with real playback through the dummy audio driver:
##   powershell -File tools/shot.ps1 -Scenario radio -Headless -Timeout 240 -Extra "--radio_audio"
## Prints PASS / FAIL lines; Dev.exit_code = 4 when any check fails.

var _dev: Node
var _fails := 0
var _popups: Array[Dictionary] = []


func _check(what: String, ok: bool, detail := "") -> void:
	_dev.log_line("%s %s%s" % ["PASS" if ok else "FAIL", what, ("  (" + detail + ")") if detail != "" else ""])
	if not ok:
		_fails += 1


## Memory checks gate headless runs only: a windowed run also allocates for screenshots and the renderer.
func _strict() -> bool:
	return DisplayServer.get_name() == "headless"


func _toy(m: Match, kind: String) -> Pawn:
	for n in m.get_tree().get_nodes_in_group("toys"):
		if (n as Pawn).kind == kind and (n as Pawn).alive and (n as Pawn).occupant == null:
			return n
	return null


func _pos() -> float:
	var r := Game.radio
	return r._player.get_playback_position() if r._player.playing else -1.0


func run(dev: Node) -> void:
	_dev = dev
	var r := Game.radio
	r.log_events = true
	r.popup.connect(func(info: Dictionary) -> void: _popups.append(info))
	Settings.radio_auto = true
	r.on = true
	Settings.language = "en"   # (system locale may be French: start in English, French is checked at the end)
	Settings.apply_live("language")
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	var p := m.local_participants()[0]
	await dev.wait(0.5)
	_schedule_checks()

	# --- baseline: on foot, nothing plays
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC)
	_check("on foot: radio silent", not r.listening and not r._player.playing, r.status())

	# --- get into the RC truck
	var racer := _toy(m, "racer")
	_check("map has a racer", racer != null)
	if racer == null:
		dev.exit_code = 4
		return
	_check("racer, plane and tank have a radio, the trooper doesn't", (racer.get("has_radio") == true) and _toy(m, "plane") != null
		and bool(_toy(m, "plane").get("has_radio")) and bool(_toy(m, "tank").get("has_radio")) and not (p.trooper.get("has_radio") == true))
	r.station = 0
	m.possess(p, p.trooper, racer)
	await dev.wait(0.6)
	await dev.shot("radio_card_enter")
	await dev.wait(0.9)
	dev.log_line(r.status())
	_check("in the truck: radio on", r.in_vehicle and r.listening, r.status())
	_check("entering shows the station card", not _popups.is_empty() and bool(_popups[-1].get("entering", false)))
	var air := r.on_air(0)
	_check("station 1 plays the segment on air (same file)", r._player.playing and r._player.stream != null
		and r._player.stream.resource_path == r.seg_path(air.id), "%s vs %s" % [r._player.stream.resource_path if r._player.stream else "-", r.seg_path(air.id)])
	_check("playback position follows the virtual clock", absf(_pos() - float(air.offset)) < 0.6, "pos %.2f clock offset %.2f" % [_pos(), air.offset])
	_check("game music ducks out", r.music_k > 0.95 and Game.music.radio_duck_db > 38.0, "music_k %.2f duck %.1f dB" % [r.music_k, Game.music.radio_duck_db])

	# --- switch stations; the one left keeps running on the clock and resumes mid-segment
	var n0 := _popups.size()
	r.input_action(p, "radio_next")
	await dev.wait(0.5)
	await dev.shot("radio_card_switch")
	await dev.wait(0.7)
	_check("next station -> 2", r.station == 1 and r.listening, r.status())
	_check("switching shows the card", _popups.size() > n0 and int(_popups[-1].get("num", 0)) == 2)
	var a2 := r.on_air(1)
	_check("station 2 plays its own segment", r._player.playing and r._player.stream.resource_path == r.seg_path(a2.id), r.status())
	var before := r.on_air(0)
	await dev.wait(3.0)
	r.input_action(p, "radio_prev")
	await dev.wait(1.2)
	var back := r.on_air(0)
	var same: bool = back.serial == before.serial
	_check("station 1 kept playing while away (clock moved on)", (same and float(back.offset) > float(before.offset) + 3.5) or back.serial > before.serial,
		"before %s %.1f, back %s %.1f" % [before.id, before.offset, back.id, back.offset])
	_check("back on station 1 resumes mid-segment, in sync", absf(_pos() - float(back.offset)) < 0.6 and (float(back.offset) > 1.0 or not same),
		"pos %.2f offset %.2f" % [_pos(), back.offset])
	# jump the broadcast clock: the station's schedule moves on, tuning in lands in the middle of whatever is on
	r.clock += 157.3
	r._retune()
	await dev.wait(1.0)
	var jump := r.on_air(0)
	_check("after a clock jump the station is mid-segment and in sync", absf(_pos() - float(jump.offset)) < 0.6, "%s pos %.2f offset %.2f" % [jump.id, _pos(), jump.offset])

	# --- rollover: a segment ends, the next one starts by itself
	var cur := r.on_air(0)
	var left := float(cur.len) - float(cur.offset)
	r.clock += maxf(left - 1.5, 0.0)
	r._retune(false)
	await dev.wait(3.0)
	var nxt := r.on_air(0)
	_check("segment rollover plays the next segment", nxt.serial > cur.serial and r._player.playing and r._player.stream.resource_path == r.seg_path(nxt.id),
		"%s -> %s" % [cur.id, nxt.id])

	# --- dialogue ducks the radio
	var vol0 := r._player.volume_db
	r.test_voice_active = true
	await dev.wait(0.5)
	var vol1 := r._player.volume_db
	_check("Voice bus ducks the radio", r.voice_k > 0.95 and vol1 < vol0 - 9.0, "%.1f -> %.1f dB" % [vol0, vol1])
	r.test_voice_active = false
	await dev.wait(1.2)
	_check("radio comes back after the line", r.voice_k < 0.05, "voice_k %.2f" % r.voice_k)
	# a real clip on the Voice bus (story dialogue path): the peak meter drives the duck when the driver mixes
	var vp := AudioStreamPlayer.new()
	vp.bus = "Voice"
	var clips := DirAccess.get_files_at("res://assets/voice/en/") if DirAccess.dir_exists_absolute("res://assets/voice/en/") else PackedStringArray()
	var clip := ""
	for f in clips:
		if f.ends_with(".ogg") or f.ends_with(".ogg.import"):
			clip = "res://assets/voice/en/" + f.trim_suffix(".import")
			break
	if clip != "":
		vp.stream = load(clip)
		add_child(vp)
		vp.play()
		await dev.wait(0.6)
		dev.log_line("real voice clip %s: voice bus peak %.1f dB, radio voice_k %.2f" % [clip, AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index("Voice"), 0), r.voice_k])
		_check("a real story clip on the Voice bus ducks the radio (peak meter)", r.voice_k > 0.5, "headless dummy driver may not meter")
		vp.stop()
		vp.queue_free()

	# --- off / on
	r.input_action(p, "radio")
	await dev.wait(0.3)
	await dev.shot("radio_card_off")
	_check("radio off: silent, card says off", not r.listening and not r._player.playing and not bool(_popups[-1].get("on", true)), r.status())
	await dev.wait(1.8)
	_check("music comes back when the radio is off", r.music_k < 0.05, "music_k %.2f" % r.music_k)
	r.input_action(p, "radio")
	await dev.wait(0.8)
	_check("radio on again", r.listening and r._player.playing)

	# --- many quick switches (no leaks, no stuck loads), then leave the vehicle
	for i in 25:
		r.input_action(p, "radio_next")
		await dev.wait(0.12)
	r.tune(p, 3)
	await dev.wait(1.5)
	_check("direct tune to station 4 (talk)", r.station == 3 and r._player.playing, r.status())
	var remembered := r.station
	m.eject(racer)
	await dev.wait(0.8)
	_check("leaving the vehicle stops the radio", not r.in_vehicle and not r.listening and not r._player.playing, r.status())
	_check("no stray loads after leaving", r._requested.is_empty() and r._player.stream == null, str(r._requested.keys()))
	await dev.wait(1.0)
	var mem1 := Performance.get_monitor(Performance.MEMORY_STATIC)
	_check("one-time cost of the first drive under 3 MB (engine audio / loader thread setup)", mem1 - mem0 < 3.0 * 1048576.0 or not _strict(), "%+.2f MB" % ((mem1 - mem0) / 1048576.0))

	# --- the plane remembers the last station
	var plane := _toy(m, "plane")
	m.possess(p, p.trooper, plane)
	await dev.wait(1.2)
	_check("plane: radio back on the last station", r.listening and r.station == remembered and r._player.playing, r.status())
	m.eject(plane)
	await dev.wait(0.4)

	# --- French: other files, same schedule logic
	Settings.language = "fr"
	Settings.apply_live("language")
	await dev.wait(0.2)
	var tank := _toy(m, "tank")
	m.possess(p, p.trooper, tank)
	await dev.wait(1.2)
	r.input_action(p, "radio_next")
	await dev.wait(0.5)
	await dev.shot("radio_card_fr")
	var fa := r.on_air(r.station)
	_check("French locale: radio uses the French segments", r.lang == "fr" and r._player.playing
		and (RadioData.MUSIC.has(fa.id) or r._player.stream.resource_path.contains("/fr/")), r.status())
	# spoken segments of every station exist in both languages
	var missing: Array = []
	for id in RadioData.SEGMENTS:
		for l in ["en", "fr"]:
			if not ResourceLoader.exists(RadioData.DIR + "%s/%s.ogg" % [l, id]):
				missing.append("%s/%s" % [l, id])
	for id in RadioData.MUSIC:
		if not ResourceLoader.exists(RadioData.DIR + str(RadioData.MUSIC[id].file)):
			missing.append(id)
	_check("every listed segment and song is in the pack", missing.is_empty(), str(missing.slice(0, 8)))
	m.eject(tank)
	Settings.language = "en"
	Settings.apply_live("language")
	await dev.wait(0.5)
	var mem2 := Performance.get_monitor(Performance.MEMORY_STATIC)
	dev.log_line("static memory: start %.1f MB, after first drive %.1f MB, end %.1f MB" % [mem0 / 1048576.0, mem1 / 1048576.0, mem2 / 1048576.0])
	# a second full cycle: drive, 25 switches, leave. Anything kept would show up as growth here
	var t2 := _toy(m, "racer")
	m.possess(p, p.trooper, t2)
	await dev.wait(1.0)
	for i in 25:
		r.input_action(p, "radio_prev")
		await dev.wait(0.12)
	await dev.wait(1.0)
	m.eject(t2)
	await dev.wait(1.0)
	var mem3 := Performance.get_monitor(Performance.MEMORY_STATIC)
	dev.log_line("static memory after a second drive cycle: %.1f MB" % (mem3 / 1048576.0))
	_check("no growth over repeated drives (second cycle within 0.5 MB)", mem3 - mem1 < 0.5 * 1048576.0 or not _strict(), "%+.2f MB vs after the first drive" % ((mem3 - mem1) / 1048576.0))
	dev.log_line("RADIO %s: %d check(s) failed" % ["PASS" if _fails == 0 else "FAIL", _fails])
	if _fails > 0:
		dev.exit_code = 4


## Two hours of each station's schedule, on copies (no audio): kinds rotate, songs don't repeat quickly,
## every slot finds something, lengths add up.
func _schedule_checks() -> void:
	var r := Game.radio
	for i in RadioData.STATIONS.size():
		var s: Dictionary = r._make_station(i, 1000 + i, 0.0)
		var kinds := {}
		var ids := {}
		var songs: Array = []
		var quick_repeat := 0
		var empty := 0
		var t := 0.0
		var steps := 0
		while t < 7200.0 and steps < 5000:
			var id: String = s.id
			if id == "":
				empty += 1
			var k := str(RadioData.MUSIC[id].kind) if RadioData.MUSIC.has(id) else str(RadioData.SEGMENTS.get(id, {}).get("kind", "-"))
			kinds[k] = int(kinds.get(k, 0)) + 1
			ids[id] = true
			if k == "song" and r._pool(str(RadioData.STATIONS[i].id), "song").size() >= 3:
				if id in songs.slice(maxi(songs.size() - mini(Radio.SONG_GAP, 2), 0)):
					quick_repeat += 1
				songs.append(id)
			t += float(s.len)
			r._next(s)
			steps += 1
		var st: Dictionary = RadioData.STATIONS[i]
		_dev.log_line("schedule %s: %d segments in 2 h, %d distinct, kinds %s" % [st.id, steps, ids.size(), str(kinds)])
		_check("schedule %s: never empty, songs don't repeat back to back" % st.id, empty == 0 and quick_repeat == 0, "empty %d repeats %d" % [empty, quick_repeat])
