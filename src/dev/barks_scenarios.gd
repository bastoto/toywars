extends Node
## Character barks checks (docs/BARKS.md), headless:
##   shot.ps1 -Scenario barks -Headless -Timeout 600
## For every playable kind (and the soldier voices) and both languages: take control, fire every event the
## voice has, check that a clip of that voice in that language plays; then cooldowns / rate limit / no
## repeat, banks loading and freeing (static memory), and story dialogue blocking barks.

var dev: Node
var fails: Array = []


func _fail(s: String) -> void:
	fails.append(s)
	dev.log_line("BARKS FAIL " + s)


func run(d: Node) -> void:
	dev = d
	Barks.headless_play = true
	var m: Match = await dev.start_match({"mode": "tdm", "bots": 0})
	await dev.wait(0.5)
	var b: Barks = m.get_node_or_null("Barks")
	if b == null:
		_fail("no Barks node in the match")
		return _end()
	var p := m.local_participants()[0]
	var idx: Dictionary = b._index
	dev.log_line("BARKS index: %d voices" % idx.size())
	var prev_locale := TranslationServer.get_locale()
	var prev_chatter := Settings.chatter
	Settings.chatter = 0
	# --- every kind, every event, both languages ---
	var kinds: Array = ToyRegistry.available()
	for lg in ["en", "fr"]:
		TranslationServer.set_locale(lg)
		var played := 0
		var tried := 0
		for kind in kinds + ["trooper"]:
			var pawn: Pawn = null
			if kind == "trooper":
				if p.pawn and p.pawn.is_toy:
					m.eject(p.pawn)
					await dev.frames(2)
				pawn = p.trooper
			else:
				pawn = _toy(m, kind)
				if pawn == null:
					dev.log_line("BARKS %s: no %s in the map, skipped" % [lg, kind])
					continue
				if p.pawn != p.trooper and p.pawn and p.pawn.is_toy:
					m.eject(p.pawn)
					await dev.frames(2)
				p.trooper.global_position = pawn.global_position + Vector3(0, 0, 2)
				m.possess(p, p.trooper, pawn)
				await dev.frames(2)
			var voice := Barks.voice_of(pawn)
			if voice == "":
				_fail("%s has no voice" % kind)
				continue
			var evs: Dictionary = idx.get(voice, {})
			var ok_evs := 0
			for ev in evs:
				b.dev_reset()
				tried += 1
				var before := int(b.stats.played)
				if not b._decide(pawn, ev, true):
					_fail("%s %s %s: not decided" % [lg, voice, ev])
					continue
				var got := false
				for _i in 40:
					if int(b.stats.played) > before:
						got = true
						break
					await dev.frames(1)
				var paths: Array = b.dev_playing()
				var want := "res://assets/barks/%s/%s/" % [lg, voice]
				if not got or paths.is_empty() or not String(paths[-1]).begins_with(want):
					_fail("%s %s %s: no clip played (%s)" % [lg, voice, ev, paths])
				else:
					ok_evs += 1
					played += 1
			dev.log_line("BARKS %s %-8s %-9s %d / %d events played" % [lg, kind, voice, ok_evs, evs.size()])
		dev.log_line("BARKS %s: %d / %d events played a clip" % [lg, played, tried])
	if p.pawn and p.pawn.is_toy:
		m.eject(p.pawn)
	await dev.frames(2)
	TranslationServer.set_locale("en")
	b.dev_reset()
	# --- soldier voices: one per participant id, all three exist ---
	for v in Barks.TROOPER_VOICES:
		if not idx.has(v):
			_fail("soldier voice %s has no clips" % v)
	# --- cooldowns: 20 hits in one go -> at most one bark; attack spam -> at most one ---
	var tp := p.trooper
	var n_hit := 0
	var n_att := 0
	for _i in 20:
		n_hit += 1 if b._decide(tp, "hit") else 0
		n_att += 1 if b._decide(tp, "attack") else 0
	dev.log_line("BARKS cooldown: 20 x hit -> %d bark(s), 20 x attack -> %d" % [n_hit, n_att])
	if n_hit > 1 or n_att > 1:
		_fail("cooldown does not hold")
	# global rate limit (prio < 80) across pawns: many toys idling at once
	b.dev_reset()
	var bursts := 0
	for kind in kinds:
		var toy := _toy(m, kind)
		if toy == null:
			continue
		toy.set_participant(p)   # (dev: every toy "controlled" at once)
		bursts += 1 if b._decide(toy, "idle") else 0
		toy.set_participant(null)
	dev.log_line("BARKS rate limit: %d toys idle at once -> %d decided (limit %d / %.0f s)" % [kinds.size(), bursts, Barks.RATE_MAX, Barks.RATE_WINDOW])
	if bursts > Barks.RATE_MAX:
		_fail("global rate limit does not hold")
	# no repeat of the last few variants
	var seq: Array = []
	for _i in 40:
		seq.append(b._pick("bramble", "kill", 5))
	var rep := 0
	for i in range(1, seq.size()):
		for k in range(maxi(i - 3, 0), i):
			if seq[k] == seq[i]:
				rep += 1
	dev.log_line("BARKS no-repeat: 40 picks of 5 variants, %d repeats within 3 (%s)" % [rep, str(seq.slice(0, 12))])
	if rep > 0:
		_fail("a variant repeated within the last 3")
	# --- banks: load a whole voice, measure, let it go cold, measure ---
	b.dev_reset()
	await dev.frames(2)
	var m0 := Performance.get_monitor(Performance.MEMORY_STATIC)
	var bank := b._bank("corkbeard")
	var loaded := 0
	for ev in (bank.events as Dictionary):
		for slot in bank.events[ev]:
			if slot == null:
				continue
			var path := "%s%s/corkbeard/%s.ogg" % [Barks.DIR, bank.lang, slot[0]]
			b._touch(path, load(path))
			loaded += 1
	var m1 := Performance.get_monitor(Performance.MEMORY_STATIC)
	dev.log_line("BARKS bank corkbeard (%s): %d clips, cache keeps %d, +%.0f KB static" % [bank.lang, loaded, b._cache.size(), (m1 - m0) / 1024.0])
	var res: Dictionary = b.resident()
	dev.log_line("BARKS resident before cooling: %s" % res)
	await dev.wait(Barks.COLD_AFTER + 2.5)
	await dev.frames(3)
	var m2 := Performance.get_monitor(Performance.MEMORY_STATIC)
	res = b.resident()
	dev.log_line("BARKS resident after %.0f s unused: %s, static %+.0f KB vs before loading" % [Barks.COLD_AFTER + 2.5, res, (m2 - m0) / 1024.0])
	var left := 0
	for k in b._cache:
		if String(k).contains("/corkbeard/"):
			left += 1
	dev.log_line("BARKS corkbeard clips still cached: %d" % left)
	if "corkbeard" in (res.banks as Array) or left > 0:
		_fail("an unused voice was not freed")
	# --- story dialogue wins: a dialogue box talking blocks barks ---
	var gs := GDScript.new()
	gs.source_code = "extends Node\nvar dialogue: Node\n"
	gs.reload()
	var fake := Node.new()
	fake.set_script(gs)
	m.add_child(fake)
	var box: Node = load("res://src/story/ui/dialogue_box.gd").new()
	fake.add_child(box)
	fake.set("dialogue", box)
	m.story = fake
	await dev.frames(1)
	b.dev_reset()
	var pip := Barks.voice_of(p.trooper)
	dev.log_line("BARKS story mode: the player's soldier speaks as '%s'" % pip)
	if pip != "pip":
		_fail("story soldier is not Pip")
	box.call("play", {"mode": "radio", "lines": [{"who": "bramble", "en": "Pip? Pip, can you hear me?"}]}, false)
	await dev.frames(1)
	var before2 := int(b.stats.played)
	b._decide(p.trooper, "kill", true)
	await dev.frames(20)
	var blocked := int(b.stats.played) == before2
	dev.log_line("BARKS dialogue talking: bark %s" % ("skipped" if blocked else "PLAYED"))
	if not blocked:
		_fail("a bark played over story dialogue")
	box.call("_end", true)
	await dev.frames(1)
	b.dev_reset()
	b._decide(p.trooper, "kill", true)
	for _i in 40:
		if int(b.stats.played) > before2:
			break
		await dev.frames(1)
	dev.log_line("BARKS dialogue over: bark %s" % ("played" if int(b.stats.played) > before2 else "MISSING"))
	if int(b.stats.played) == before2:
		_fail("no bark after the dialogue ended")
	# a bot's pawn in story mode stays silent (the Dimmed)
	var bot := Participant.new()
	bot.id = 999
	bot.is_bot = true
	var toy2 := _toy(m, "teddy")
	if toy2:
		toy2.set_participant(bot)
		if Barks.voice_of(toy2) != "":
			_fail("a story enemy has a voice")
		toy2.set_participant(null)
	m.story = null
	fake.queue_free()
	# chatter Off / Less
	b.dev_reset()
	Settings.chatter = 2
	var b3 := int(b.stats.played)
	b._decide(p.trooper, "kill", true)
	await dev.frames(10)
	var off_ok := int(b.stats.played) == b3
	Settings.chatter = 1
	b.dev_reset()
	b._decide(p.trooper, "jump", true)
	await dev.frames(10)
	var less_ok := int(b.stats.played) == b3
	dev.log_line("BARKS chatter Off: kill %s; Less: jump %s" % ["silent" if off_ok else "PLAYED", "silent" if less_ok else "PLAYED"])
	if not off_ok or not less_ok:
		_fail("chatter setting ignored")
	Settings.chatter = prev_chatter
	TranslationServer.set_locale(prev_locale)
	dev.log_line("BARKS stats %s" % b.stats)
	_end()


func _end() -> void:
	Barks.headless_play = false
	dev.log_line("BARKS CHECK %s" % ("OK" if fails.is_empty() else "FAILED (%d)" % fails.size()))


func _toy(m: Match, kind: String) -> Pawn:
	for n in m.get_tree().get_nodes_in_group("toys"):
		var t := n as Pawn
		if t.kind == kind and t.alive and t.occupant == null:
			return t
	return null
