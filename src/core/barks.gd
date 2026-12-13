class_name Barks
extends Node
## Character barks: every controlled toy (and soldier) talks, grunts and laughs, in character
## (docs/BARKS.md). One node per match (Match adds it), static entry points for the game code.
##
## Who says it: a toy kind is voiced by its story character (VOICE_OF_KIND); soldiers by one of three
## soldier voices in matches (by participant id), by Pip in story mode.
## Clips: assets/barks/<lang>/<voice>/<key>.ogg + assets/barks/<lang>/<voice>.json (event -> slots in
## tools/barks/lines.json order: [key, seconds, envelope] or null), made offline by
## tools/barks/generate_barks.py. assets/barks/index.json = variants per voice and event.
##
## Decisions (which pawn barks, which variant) are taken on the authority only (event polling, kills,
## objectives) with per-pawn / per-event cooldowns, a chance, a "no repeat of the last few variants"
## history per voice and event, and a global rate limit; online, the choice is sent to every client
## (Fx "bark": net id, voice, event, variant, position), so every peer hears the same variant.
## Playback is per machine: the local player's own pawn plays 2D, every other pawn positionally
## (enemies included: it is information); at most MAX_OTHERS other barks at once plus one per own pawn,
## priority stealing; Settings.chatter (Full / Less / Off); story dialogue wins (barks are skipped and
## cut while the dialogue box talks).
## Memory: a voice's manifest is loaded while a pawn with that voice is controlled near a local listener
## and dropped some seconds after; clips are loaded on demand (threaded) into a small LRU cache
## (CACHE_MAX), the own pawn's frequent short sounds are preloaded.
## Faces: Pawn.bark_started(event, seconds, envelope) + Pawn.speaking_level(); Barks also drives
## Face.voice (mouth) and a short mood / startle on matching events (docs/BARKS.md "Face hook").

const DIR := "res://assets/barks/"
const VOICE_OF_KIND := {
	"teddy": "bramble", "doll": "coco", "dino": "gobble", "knight": "wobble", "monkey": "clash", "ninja": "hush",
	"pirate": "corkbeard", "robot": "seven", "racer": "dash", "plane": "skylark", "tank": "brick",
}
const TROOPER_VOICES := ["sarge", "corporal", "rookie"]
const STORY_TROOPER := "pip"

## prio 0-100 (playback stealing, interrupting the same pawn); cd: per pawn, seconds; p: chance when
## allowed; less: still heard with Settings.chatter = Less; wait: how long a clip may take to load (s).
const EVENTS := {
	"possess": {"prio": 70, "cd": 4.0, "p": 1.0, "less": true, "wait": 1.0},
	"leave": {"prio": 40, "cd": 4.0, "p": 0.8, "less": false, "wait": 0.6},
	"kill": {"prio": 80, "cd": 2.0, "p": 0.85, "less": true, "wait": 0.6},
	"streak": {"prio": 90, "cd": 4.0, "p": 1.0, "less": true, "wait": 0.8},
	"hit": {"prio": 35, "cd": 2.5, "p": 0.5, "less": false, "wait": 0.25},
	"low_health": {"prio": 65, "cd": 15.0, "p": 1.0, "less": true, "wait": 0.6},
	"death": {"prio": 95, "cd": 0.0, "p": 1.0, "less": true, "wait": 0.6},
	"attack": {"prio": 15, "cd": 4.0, "p": 0.3, "less": false, "wait": 0.2},
	"special": {"prio": 45, "cd": 5.0, "p": 0.7, "less": false, "wait": 0.3},
	"near_miss": {"prio": 30, "cd": 8.0, "p": 0.6, "less": false, "wait": 0.3},
	"jump": {"prio": 10, "cd": 3.0, "p": 0.35, "less": false, "wait": 0.15},
	"land": {"prio": 10, "cd": 3.0, "p": 0.45, "less": false, "wait": 0.15},
	"reload": {"prio": 40, "cd": 6.0, "p": 0.7, "less": false, "wait": 0.4},
	"idle": {"prio": 20, "cd": 0.0, "p": 1.0, "less": true, "wait": 1.0},
	"flag_take": {"prio": 85, "cd": 3.0, "p": 1.0, "less": true, "wait": 0.8},
	"flag_capture": {"prio": 90, "cd": 3.0, "p": 1.0, "less": true, "wait": 0.8},
	"flag_return": {"prio": 75, "cd": 3.0, "p": 1.0, "less": true, "wait": 0.8},
	"zone": {"prio": 70, "cd": 15.0, "p": 1.0, "less": true, "wait": 0.8},
	"win": {"prio": 100, "cd": 0.0, "p": 1.0, "less": true, "wait": 1.5},
	"lose": {"prio": 100, "cd": 0.0, "p": 1.0, "less": true, "wait": 1.5},
}
## Short, frequent sounds of the own pawn's voice: preloaded when the player takes the pawn.
const PRELOAD := ["attack", "jump", "land"]
## The ability that the "special" shout goes with: a cooldown property that jumps up when it fires
## (read with get(): a missing property falls back to the input edge below).
const SPECIAL_CD := {
	"trooper": ["grenade_cd"], "teddy": ["_slam_cd"], "doll": ["_bag_cd", "_kick_cd"], "dino": ["_roar_cd"],
	"monkey": ["_dash_cd"], "ninja": ["_dash_cd"], "pirate": ["_slash_cd"], "plane": ["_bomb_cd"], "racer": ["_hop_cd"],
}
const SPECIAL_INPUT_SPECIAL := ["teddy", "doll"]     ## special key; every other kind: alt fire
const RELOAD_PROP := {"trooper": "reload_left", "pirate": "_reloading", "robot": "_overheated"}
const NO_JUMP := ["plane", "tank"]

const MAX_OTHERS := 2          ## other pawns' barks playing at once on this machine
const OTHER_GAP := 0.35        ## s between two other-pawn barks (unless prio >= 80)
const RATE_MAX := 6            ## authority: barks started per RATE_WINDOW across the match (prio < 80)
const RATE_WINDOW := 2.0
const HISTORY := 3             ## variants not repeated (per voice and event)
const CACHE_MAX := 8           ## loaded clips kept (LRU): ~20 KB of static memory each once loaded (Switch budget is tight)
const COLD_AFTER := 8.0        ## s a voice stays loaded once nobody near uses it
const HEAR_DIST := 95.0        ## beyond this from every listener another pawn's bark is not played (or loaded)
const IDLE_AFTER := 14.0       ## s standing still before the first idle quip (x2 with chatter Less)
const IDLE_EVERY := Vector2(22.0, 34.0)
const POLL := 0.05             ## authority event polling period (s)
const HEAD := Vector3(0, 1.6, 0)

static var inst: Barks = null
static var headless_play := false     ## dev: create players in headless runs (scenario checks)
static var log_plays := false         ## dev: log every decision / play
static var log_sink := Callable()

var _index := {}               ## voice -> {event: variant count} (assets/barks/index.json)
var _banks := {}               ## voice -> {"lang", "events", "cold"}
var _cache := {}               ## path -> AudioStream
var _cache_order: Array = []   ## LRU, oldest first
var _pending := {}             ## path -> [jobs waiting for that clip to load]
var _playing: Array = []       ## [{player, pawn (weakref), pid, voice, ev, prio, own, end, face, mood, path}]
var _states := {}              ## authority: pawn instance id -> poll state
var _hist := {}                ## authority: "voice/event" -> last indices
var _recent: Array = []        ## authority: msec of recent bark starts (rate limit)
var _streak := {}              ## authority: participant id -> {"n": kills this life, "t": last kill (s)}
var _last_other := -10.0
var _poll_acc := 0.0
var _warm_acc := 0.0
var _t := 0.0
var stats := {"decided": 0, "played": 0, "dropped": 0, "loaded": 0, "freed": 0}   ## dev counters


func _ready() -> void:
	inst = self
	process_mode = Node.PROCESS_MODE_PAUSABLE
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "index.json")) if FileAccess.file_exists(DIR + "index.json") else null
	_index = raw if raw is Dictionary else {}


func _exit_tree() -> void:
	if inst == self:
		inst = null
	for e in _playing:
		if is_instance_valid(e.player):
			(e.player as Node).queue_free()
	_playing.clear()
	_cache.clear()
	_banks.clear()


# --- static entry points (no-ops outside a match / without the node) -----------------------------

## Authority: something happened to this pawn (possess, leave, flag_take, zone, win, lose...).
static func event(pawn: Pawn, ev: String) -> void:
	if inst and pawn and is_instance_valid(pawn):
		inst._decide(pawn, ev)


## Authority: a pawn is being destroyed (Pawn.destroy): its death bark, its killer's kill / streak.
static func on_destroyed(pawn: Pawn, killer_id: int) -> void:
	if inst:
		inst._on_destroyed(pawn, killer_id)


## Authority: a hitscan shot went from -> to (Combat.hitscan): pawns it just missed may react.
static func near_miss(shooter: Pawn, from: Vector3, to: Vector3, hit: Object) -> void:
	if inst:
		inst._near_miss(shooter, from, to, hit)


## Client: a bark chosen by the server (Fx "bark": [net id, voice, event, variant, position]).
static func play_remote(args: Array) -> void:
	if inst == null or args.size() < 5:
		return
	var m := Game.match_node
	var pw: Pawn = null
	if m:
		var v: Variant = m._pawn_by_net.get(int(args[0]), null)
		pw = v as Pawn if is_instance_valid(v) else null
	inst._play(pw, str(args[1]), str(args[2]), int(args[3]), args[4])


## The voice a pawn speaks with ("" = silent: sleeping toy, story enemy...).
static func voice_of(pawn: Pawn) -> String:
	if pawn == null or not is_instance_valid(pawn) or pawn.participant == null:
		return ""
	var m := Game.match_node
	if m and m.story != null and not pawn.participant.is_local_human():
		return ""   # story mode: only the toy (or Pip) you control talks; the Dimmed stay eerie and silent
	if pawn.is_toy:
		return VOICE_OF_KIND.get(pawn.kind, "")
	if pawn.kind == "trooper":
		if m and m.story != null:
			return STORY_TROOPER
		return TROOPER_VOICES[absi(pawn.participant.id) % TROOPER_VOICES.size()]
	return ""


static func lang() -> String:
	return "fr" if TranslationServer.get_locale().begins_with("fr") else "en"


# --- authority: decisions ---------------------------------------------------------------------------

func _decide(pawn: Pawn, ev: String, force := false) -> bool:
	if not Game.is_authority() or not EVENTS.has(ev):
		return false
	var voice := voice_of(pawn)
	if voice == "":
		return false
	var n := int((_index.get(voice, {}) as Dictionary).get(ev, 0))
	if n <= 0:
		return false
	var cfg: Dictionary = EVENTS[ev]
	var st := _state(pawn)
	var cds: Dictionary = st.cd
	if not force:
		if _t < float(cds.get(ev, -100.0)):
			return false
		if randf() > float(cfg.p):
			cds[ev] = _t + float(cfg.cd) * 0.5
			return false
		# one voice per pawn: a lower-priority bark never cuts the current one
		if _t < float(st.busy) and int(cfg.prio) <= int(st.busy_prio):
			return false
		if int(cfg.prio) < 80:
			var now := Time.get_ticks_msec()
			while not _recent.is_empty() and now - int(_recent[0]) > RATE_WINDOW * 1000.0:
				_recent.pop_front()
			if _recent.size() >= RATE_MAX:
				return false
			_recent.append(now)
	cds[ev] = _t + float(cfg.cd)
	var idx := _pick(voice, ev, n)
	st.busy = _t + 1.2
	st.busy_prio = int(cfg.prio)
	stats.decided += 1
	var pos := pawn.global_position + HEAD
	var m := Game.match_node
	if m and m.is_online():
		m.broadcast_fx("bark", [pawn.net_id, voice, ev, idx, pos])
	if log_plays:
		_log("BARK decide %s %s %s #%d" % [pawn.kind, voice, ev, idx])
	_play(pawn, voice, ev, idx, pos)
	return true


func _pick(voice: String, ev: String, n: int) -> int:
	var hk := voice + "/" + ev
	var hist: Array = _hist.get(hk, [])
	var keep := mini(HISTORY, n - 1)
	var choices: Array = []
	for i in n:
		if not i in hist.slice(maxi(hist.size() - keep, 0)):
			choices.append(i)
	var idx: int = choices[randi() % choices.size()] if not choices.is_empty() else randi() % n
	hist.append(idx)
	if hist.size() > 6:
		hist.pop_front()
	_hist[hk] = hist
	return idx


func _state(pawn: Pawn) -> Dictionary:
	var id := pawn.get_instance_id()
	var st: Dictionary = _states.get(id, {})
	if st.is_empty():
		st = {"cd": {}, "busy": -1.0, "busy_prio": 0, "floor": true, "air": 0.0, "hp": pawn.health, "fire": false,
			"alt": false, "cds": {}, "rl": false, "still": 0.0, "low": false, "idle_next": IDLE_AFTER,
			"pawn": weakref(pawn), "pid": pawn.participant.id if pawn.participant else -999}
		_states[id] = st
	return st


func _on_destroyed(pawn: Pawn, killer_id: int) -> void:
	if not Game.is_authority() or pawn == null:
		return
	var victim := pawn.participant
	_decide(pawn, "death", true)
	var m := Game.match_node
	if m == null or victim == null:
		return
	if pawn is Trooper:
		_streak.erase(victim.id)
	var kp := m.get_participant(killer_id)
	if kp == null or kp == victim or kp.pawn == null or not is_instance_valid(kp.pawn) or not kp.pawn.alive:
		return
	var s: Dictionary = _streak.get(kp.id, {"n": 0, "t": -100.0})
	s.n = int(s.n) + 1
	var multi := _t - float(s.t) < 4.0
	s.t = _t
	_streak[kp.id] = s
	if (multi or int(s.n) % 3 == 0) and _decide(kp.pawn, "streak"):
		return
	_decide(kp.pawn, "kill")


func _near_miss(shooter: Pawn, from: Vector3, to: Vector3, hit: Object) -> void:
	if not Game.is_authority():
		return
	var seg := to - from
	var l2 := seg.length_squared()
	if l2 < 4.0:
		return
	for id in _states:
		var st: Dictionary = _states[id]
		var pw := (st.pawn as WeakRef).get_ref() as Pawn
		if pw == null or pw == shooter or pw == hit or not pw.alive or pw.participant == null:
			continue
		if shooter and shooter.participant and pw.participant.team == shooter.participant.team and pw.participant.team >= 0:
			continue
		var c := pw.global_position + HEAD * 0.6
		var k := clampf((c - from).dot(seg) / l2, 0.0, 1.0)
		if k < 0.08 or k > 0.98:
			continue
		var r := 1.2 + pw.anim_size * 0.35
		if (from + seg * k).distance_squared_to(c) < r * r:
			_decide(pw, "near_miss")


## Authority, POLL s: edges of each controlled pawn's state -> events.
func _poll(dt: float) -> void:
	var m := Game.match_node
	if m == null:
		return
	for n in get_tree().get_nodes_in_group("pawns"):
		var pw := n as Pawn
		if pw == null or not pw.alive or pw.participant == null or pw.process_mode == PROCESS_MODE_DISABLED:
			continue
		if voice_of(pw) == "":
			continue
		var st := _state(pw)
		if int(st.pid) != pw.participant.id:   # a new player took this pawn: fresh edges
			_states.erase(pw.get_instance_id())
			st = _state(pw)
		var inp := pw.input
		# damage / low health
		var hp := pw.health
		if hp < float(st.hp) - 0.5:
			if pw.health_ratio() < 0.3 and not st.low:
				st.low = true
				_decide(pw, "low_health")
			else:
				_decide(pw, "hit")
		if pw.health_ratio() > 0.6:
			st.low = false
		st.hp = hp
		# jumps and landings
		if not pw.kind in NO_JUMP:
			var fl := pw.is_on_floor()
			if bool(st.floor) and not fl and pw.velocity.y > 3.0:
				_decide(pw, "jump")
			if not fl:
				st.air = float(st.air) + dt
			elif not bool(st.floor):
				if float(st.air) > 0.45:
					_decide(pw, "land")
				st.air = 0.0
			st.floor = fl
		# attacks: primary edge -> effort; the special ability -> shout
		if inp.fire and not st.fire:
			_decide(pw, "attack")
		st.fire = inp.fire
		var special := false
		var props: Array = SPECIAL_CD.get(pw.kind, [])
		var via_cd := false
		for prop in props:
			var v: Variant = pw.get(prop)
			if v == null:
				continue
			via_cd = true
			var prev := float((st.cds as Dictionary).get(prop, 0.0))
			if float(v) > prev + 0.2:
				special = true
			st.cds[prop] = float(v)
		var key_down := inp.special if pw.kind in SPECIAL_INPUT_SPECIAL else inp.alt_fire
		if not via_cd and key_down and not st.alt:
			special = true      # held abilities (shield, hover, tank MG): the press
		st.alt = key_down
		if special:
			_decide(pw, "special")
		# reload / overheat
		if RELOAD_PROP.has(pw.kind):
			var rv: Variant = pw.get(RELOAD_PROP[pw.kind])
			var on: bool = (rv is bool and rv) or ((rv is float or rv is int) and float(rv) > 0.0)
			if on and not st.rl:
				_decide(pw, "reload")
			st.rl = on
		# idle: standing still, no input
		var busy := inp.move.length_squared() > 0.01 or inp.fire or inp.alt_fire or inp.jump \
			or Vector2(pw.velocity.x, pw.velocity.z).length_squared() > 0.6
		if busy:
			st.still = 0.0
			st.idle_next = IDLE_AFTER * (2.0 if Settings.chatter == 1 else 1.0)
		else:
			st.still = float(st.still) + dt
			if float(st.still) >= float(st.idle_next):
				st.idle_next = float(st.still) + randf_range(IDLE_EVERY.x, IDLE_EVERY.y) * (2.0 if Settings.chatter == 1 else 1.0)
				_decide(pw, "idle")
	# forget pawns that are gone
	if Engine.get_physics_frames() % 120 == 0:
		for id in _states.keys():
			var pw2 := ((_states[id] as Dictionary).pawn as WeakRef).get_ref() as Pawn
			if pw2 == null or not pw2.alive:
				_states.erase(id)


func _physics_process(delta: float) -> void:
	if not Game.is_authority():
		return
	_poll_acc += delta
	if _poll_acc >= POLL:
		_poll(_poll_acc)
		_poll_acc = 0.0


# --- playback (every machine) -----------------------------------------------------------------------

static func _is_own(pawn: Pawn) -> bool:
	return pawn != null and is_instance_valid(pawn) and pawn.participant != null and pawn.participant.is_local_human()


func _dialogue_busy() -> bool:
	var m := Game.match_node
	if m == null or m.story == null:
		return false
	var d: Variant = m.story.get("dialogue")
	return d != null and is_instance_valid(d) and bool((d as Object).call("is_playing"))


func _play(pawn: Pawn, voice: String, ev: String, idx: int, pos: Vector3) -> void:
	var cfg: Dictionary = EVENTS.get(ev, {})
	if cfg.is_empty() or Settings.chatter >= 2 or (Settings.chatter == 1 and not bool(cfg.less)):
		return
	if _dialogue_busy():
		stats.dropped += 1
		return
	var own := _is_own(pawn)
	if not own and _nearest_listener_dist(pawn.global_position if pawn and is_instance_valid(pawn) else pos) > HEAR_DIST:
		return
	var bank := _bank(voice)
	var slots: Array = (bank.events as Dictionary).get(ev, [])
	if slots.is_empty():
		return
	var slot: Variant = null
	for k in slots.size():   # a variant missing in this language: the next one
		slot = slots[(idx + k) % slots.size()]
		if slot != null:
			break
	if slot == null:
		return
	var path := "%s%s/%s/%s.ogg" % [DIR, bank.lang, voice, (slot as Array)[0]]
	var job := {"path": path, "pawn": weakref(pawn) if pawn else null, "voice": voice, "ev": ev, "pos": pos, "own": own,
		"len": float((slot as Array)[1]), "env": str((slot as Array)[2]), "t": _t, "wait": float(cfg.wait), "prio": int(cfg.prio)}
	if _cache.has(path):
		_start(job, _cache[path])
	else:
		_request(path, job)


## Threaded load of a clip; the jobs waiting for it start when it lands (if still in time).
func _request(path: String, job: Dictionary) -> void:
	if _pending.has(path):
		(_pending[path] as Array).append(job)
	elif ResourceLoader.load_threaded_request(path, "AudioStream") == OK:
		_pending[path] = [job]


func _nearest_listener_dist(p: Vector3) -> float:
	var ls := Sfx.listeners()
	if ls.is_empty():
		return 0.0     # no camera (headless): treat as near
	var best := INF
	for l in ls:
		best = minf(best, l.distance_to(p))
	return best


func _start(job: Dictionary, stream: AudioStream) -> void:
	_touch(job.path, stream)
	var pawn: Pawn = (job.pawn as WeakRef).get_ref() as Pawn if job.pawn != null else null
	var own: bool = job.own
	var prio: int = job.prio + (30 if own else 0)
	var pid := pawn.get_instance_id() if pawn else 0
	# one voice per pawn
	for e in _playing.duplicate():
		if pawn != null and int(e.pid) == pid:
			if int(e.prio) > prio:
				stats.dropped += 1
				return
			_stop(e)
	if not own:
		if prio < 80 and _t - _last_other < OTHER_GAP:
			stats.dropped += 1
			return
		var others: Array = _playing.filter(func(e: Dictionary) -> bool: return not e.own)
		if others.size() >= MAX_OTHERS:
			others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.prio) < int(b.prio))
			if int(others[0].prio) >= prio:
				stats.dropped += 1
				return
			_stop(others[0])
		_last_other = _t
	var player: Node
	if DisplayServer.get_name() == "headless" and not headless_play:
		player = null
	elif own:
		var p2 := AudioStreamPlayer.new()
		p2.stream = stream
		p2.volume_db = -2.0
		p2.bus = _bus()
		add_child(p2)
		p2.play()
		player = p2
	else:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = stream
		p3.bus = _bus()
		p3.unit_size = 14.0
		p3.max_distance = HEAR_DIST
		p3.max_db = 3.0
		p3.attenuation_filter_cutoff_hz = 6000.0
		p3.attenuation_filter_db = -16.0
		p3.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		var root: Node = Game.match_node.fx_root if Game.match_node and Game.match_node.fx_root else self
		root.add_child(p3)
		p3.global_position = pawn.global_position + HEAD if pawn else job.pos
		p3.play()
		player = p3
	var len: float = maxf(float(job.len), stream.get_length())
	var e := {"player": player, "pawn": weakref(pawn) if pawn else null, "pid": pid, "ev": job.ev, "voice": job.voice, "prio": prio, "own": own, "end": _t + len + 0.05,
		"face": null, "mood": 0.0, "path": job.path}
	_playing.append(e)
	stats.played += 1
	if log_plays:
		_log("BARK play %s %s %s %.2fs %s" % [job.voice, job.ev, String(job.path).get_file(), len, "own" if own else "3d"])
	if pawn:
		pawn.bark_env = job.env
		pawn.bark_t0 = Time.get_ticks_msec()
		pawn.bark_started.emit(job.ev, len, job.env)
		_face_react(e, pawn)


func _bus() -> String:
	return "Voice" if AudioServer.get_bus_index("Voice") >= 0 else ("SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master")


func _stop(e: Dictionary) -> void:
	if e.player != null and is_instance_valid(e.player):
		(e.player as Node).queue_free()
	var pw := _pawn_of(e)
	if pw:
		pw.bark_env = ""
	var f: Variant = e.face
	if f != null:
		(f as Face).voice = 0.0
		if float(e.mood) != 0.0 and is_equal_approx((f as Face).mood, float(e.mood)):
			(f as Face).mood = 0.0
	_playing.erase(e)


static func _pawn_of(e: Dictionary) -> Pawn:
	return (e.pawn as WeakRef).get_ref() as Pawn if e.pawn != null else null


## Small face hook: the mouth follows the clip; kills / wins brighten the face for the clip, a near miss
## startles it. (The faces themselves belong to the toys; Face v2 can read Pawn.speaking_level().)
func _face_react(e: Dictionary, pawn: Pawn) -> void:
	var f: Face = null
	if pawn.has_method("death_face"):
		f = pawn.call("death_face") as Face
	elif pawn.get("_face") is Face:
		f = pawn.get("_face")
	if f == null:
		return
	e.face = f
	match String(e.ev):
		"kill", "streak", "win", "zone", "flag_capture", "flag_take", "possess":
			if is_zero_approx(f.mood):
				f.mood = 0.8
				e.mood = 0.8
		"near_miss":
			f.hurt = maxf(f.hurt, 0.5)


func _process(delta: float) -> void:
	_t += delta
	# clips that finished loading
	for path in _pending.keys():
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var jobs: Array = _pending[path]
		_pending.erase(path)
		if st != ResourceLoader.THREAD_LOAD_LOADED:
			continue
		var s := ResourceLoader.load_threaded_get(path) as AudioStream
		if s == null:
			continue
		stats.loaded += 1
		_touch(path, s)
		for job in jobs:
			if _t - float(job.t) <= float(job.wait) and not _dialogue_busy():
				_start(job, s)
	# playing barks: follow the pawn, drive the mouth, end
	var busy := _dialogue_busy()
	for e in _playing.duplicate():
		var pw := _pawn_of(e)
		if busy or _t >= float(e.end) or (e.player != null and not is_instance_valid(e.player)):
			_stop(e)
			continue
		if pw and e.player is AudioStreamPlayer3D:
			(e.player as AudioStreamPlayer3D).global_position = pw.global_position + HEAD
		if pw and e.face != null:
			(e.face as Face).voice = pw.speaking_level()
	_warm_acc += delta
	if _warm_acc >= 1.0:
		_warm_acc = 0.0
		_update_banks()


# --- banks / memory -----------------------------------------------------------------------------------

func _bank(voice: String) -> Dictionary:
	var lg := lang()
	var b: Dictionary = _banks.get(voice, {})
	if b.is_empty() or b.lang != lg:
		var p := "%s%s/%s.json" % [DIR, lg, voice]
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null
		var evs: Dictionary = (raw as Dictionary).get("events", {}) if raw is Dictionary else {}
		if not b.is_empty():
			_drop_voice(voice)
		b = {"lang": lg, "events": evs, "cold": 0.0}
		_banks[voice] = b
	b.cold = 0.0
	return b


## Once a second: voices in use near a local listener stay warm (the own pawn's short sounds preloaded);
## a voice nobody near uses for COLD_AFTER s is dropped with its clips.
func _update_banks() -> void:
	var warm := {}
	for n in get_tree().get_nodes_in_group("pawns"):
		var pw := n as Pawn
		if pw == null or not pw.alive or pw.participant == null:
			continue
		var own := _is_own(pw)
		if not own and _nearest_listener_dist(pw.global_position) > HEAR_DIST:
			continue
		var v := voice_of(pw)
		if v == "":
			continue
		warm[v] = true
		if own:
			_preload(v)
	for v in _banks.keys():
		var b: Dictionary = _banks[v]
		if warm.has(v):
			b.cold = 0.0
		else:
			b.cold = float(b.cold) + 1.0
			if float(b.cold) >= COLD_AFTER:
				_drop_voice(v)


func _preload(voice: String) -> void:
	var b := _bank(voice)
	if b.get("pre", false):
		return
	b.pre = true
	for ev in PRELOAD:
		for slot in (b.events as Dictionary).get(ev, []):
			if slot == null:
				continue
			var path := "%s%s/%s/%s.ogg" % [DIR, b.lang, voice, (slot as Array)[0]]
			if not _cache.has(path) and not _pending.has(path):
				_request(path, {"t": -100.0, "wait": 0.0})   # (a preload: nobody waits to play it)


func _touch(path: String, s: AudioStream) -> void:
	_cache[path] = s
	_cache_order.erase(path)
	_cache_order.append(path)
	while _cache_order.size() > CACHE_MAX:
		var old: String = _cache_order.pop_front()
		if _playing.any(func(e: Dictionary) -> bool: return e.path == old):
			_cache_order.append(old)
			break
		_cache.erase(old)
		stats.freed += 1


func _drop_voice(voice: String) -> void:
	var prefix := "/%s/" % voice
	for path in _cache.keys():
		if String(path).contains(prefix) and not _playing.any(func(e: Dictionary) -> bool: return e.path == path):
			_cache.erase(path)
			_cache_order.erase(path)
			stats.freed += 1
	_banks.erase(voice)


## Dev: stop everything playing and forget cooldowns (scenario checks).
func dev_reset() -> void:
	for e in _playing.duplicate():
		_stop(e)
	_states.clear()
	_recent.clear()
	_last_other = -10.0


## Dev: the clip paths playing now.
func dev_playing() -> Array:
	return _playing.map(func(e: Dictionary) -> String: return str(e.path))


## Dev: what is resident now.
func resident() -> Dictionary:
	return {"banks": _banks.keys(), "clips": _cache.size(), "pending": _pending.size(), "playing": _playing.size()}


func _log(line: String) -> void:
	if log_sink.is_valid():
		log_sink.call(line)
	else:
		print(line)
