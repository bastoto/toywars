class_name MusicDirector
extends Node
## Adaptive music (owned by the Game autoload as Game.music). See docs/AUDIO.md.
##   Contexts: menu (main theme, resumes where it left off) · lobby (setup screens) · credits · editor ·
##   match (a calm/intense pair per room theme, night sets after dark, a "hurry" cue for the final minute or
##   match point) · results (victory/defeat sting, then a results loop) · jukebox (the player picks).
##   Intensity: combat near the local players (damage, firing, kills, enemies close), objectives (flag
##   carried, hill contested) and a close score. Calm -> intense on the next bar, back down on a 4-bar
##   phrase after a quiet spell; the two tracks of a set share key and tempo and are crossfaded in sync.
##   Stingers (start, lead gained/lost, flag, possession, hurry, win/lose/draw) play on the next beat over
##   the bed, which ducks a little. The announcer ducks everything (compressor sidechained to the Voice bus).
##   Pause: low-pass + dip. Streams load on demand (Ogg, decoded while playing) and are dropped when done.

const BASE_DB := -3.0                ## bed level (tracks are mastered to -17 LUFS, stingers to -15)
const MATCH_TRIM := 1.5              ## matches: beds this much lower, so gunfire sits ~3 dB over them (scenario music --balance)
const SILENT_DB := -80.0
const UP_LEVEL := 0.6                ## intensity to go intense
const DOWN_LEVEL := 0.32             ## below this for DOWN_HOLD seconds -> calm
const DOWN_HOLD := 9.0
const MIN_INTENSE := 16.0            ## stay intense at least this long
const ROTATE_AFTER := 260.0          ## a match changes to another set of its pool after this long (in calm)
const STING_COOLDOWN := {"lead": 20.0, "lead_lost": 20.0, "flag_taken": 6.0, "flag_captured": 4.0, "possess": 30.0}
const STING_DB := {"possess": -7.0, "loading": -4.0, "lead": -2.0, "lead_lost": -2.0, "flag_taken": -2.0}
const NEAR_RANGE := 28.0             ## enemies this close to a local pawn count as combat

var context := ""
var track_id := ""                   ## the bed playing now
var state := 0                       ## 0 calm, 1 intense (match)
var hurry := false
var intensity := 0.0
var log_events := false              ## scenarios: print every decision
var forced_intensity := -1.0         ## scenarios: >= 0 overrides the measured intensity
var hold_scale := 1.0                ## scenarios: shortens the intensity hold times and set rotation
var radio_duck_db := 0.0            ## set every frame by Game.radio: the music steps aside while the radio plays

var _beds: Array[AudioStreamPlayer] = []
var _bed := 0                        ## index of the active bed player
var _stings: Array[AudioStreamPlayer] = []
var _ids := ["", ""]                 ## track id per bed player
var _bags := {}                      ## shuffle bags: pool key -> remaining ids
var _last_pick := {}                 ## pool key -> last id picked
var _menu_pos := 0.0                 ## where the main theme was left
var _menu_pending := ""              ## context requested by a menu screen (applied after a short dwell)
var _menu_wait := 0.0
var _duck_db := 0.0                  ## stinger duck on the beds
var _pause_k := 0.0                  ## 0 playing .. 1 paused (low-pass + dip)
var _blast := 0.0                    ## 0..1 follows the SFX bus "concussion" after a blast next to the listener
var _paused := false
var _lp: AudioEffectLowPassFilter
var _lp_index := -1
var _set := ""                       ## match: current set name
var _pool_key := ""
var _set_since := 0.0
var _intense_since := 0.0
var _quiet_for := 0.0
var _heat := 0.0
var _poll := 0.0
var _m: Match = null
var _seen := {}                      ## polled match state: hp, kills, pawn, leader, flags, team scores
var _sting_last := {}
var _sting_until := 0.0
var _xfade_tw: Tween
var _jukebox_id := ""
var _start_wait := 0.0               ## match: bed starts after the start sting


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "Bed%d" % i
		p.bus = "Music"
		p.volume_db = SILENT_DB
		add_child(p)
		_beds.append(p)
	for i in 2:
		var s := AudioStreamPlayer.new()
		s.name = "Sting%d" % i
		s.bus = "Music"
		add_child(s)
		s.finished.connect(func() -> void: s.stream = null)
		_stings.append(s)
	_setup_bus.call_deferred()


static var _off: Variant = null


## No audio on headless servers; --no_music (dev) silences the director (A/B memory checks).
func enabled() -> bool:
	if _off == null:
		_off = "--no_music" in OS.get_cmdline_user_args()
	return DisplayServer.get_name() != "headless" and not bool(_off)


# --- tracks -------------------------------------------------------------------------------------------

static func meta(id: String) -> Dictionary:
	return MusicTracks.TRACKS.get(id, {})


static func ids_where(role: String, theme := "", night := -1) -> Array:
	var out: Array = []
	for id in MusicTracks.TRACKS:
		var t: Dictionary = MusicTracks.TRACKS[id]
		if t.role == role and (theme == "" or t.theme == theme) and (night < 0 or int(t.night) == night):
			out.append(id)
	return out


## Loads a track and sets up its loop: Godot's beat-count loop ends exactly at loop_end and restarts at
## loop_start (sample-accurate); the file is silent past loop_end (Godot adds that part on top of the
## restart, fading it out over 256 frames). Stingers don't loop.
static func load_track(id: String) -> AudioStream:
	var t := meta(id)
	if t.is_empty():
		return null
	var path: String = MusicTracks.DIR + str(t.file)
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	var ogg := s as AudioStreamOggVorbis
	if ogg:
		if t.role == "sting":
			ogg.loop = false
			ogg.bpm = 0.0
			ogg.beat_count = 0
		else:
			const SR := 44100.0
			var end_frames := roundf(float(t.loop_end) * SR)
			var beats := maxi(1, roundi(float(t.loop_end) * float(t.bpm) / 60.0))
			ogg.loop = true
			ogg.loop_offset = (roundf(float(t.loop_start) * SR) + 0.25) / SR
			ogg.beat_count = beats
			ogg.bar_beats = 4
			ogg.bpm = beats * 60.0 * SR / (end_frames + 0.25)
	return s


## Picks from a pool without repeating the last pick (shuffle bag).
func _pick(key: String, pool: Array) -> String:
	if pool.is_empty():
		return ""
	var bag: Array = _bags.get(key, [])
	bag = bag.filter(func(x: String) -> bool: return x in pool)
	if bag.is_empty():
		bag = pool.duplicate()
		bag.shuffle()
		if bag.size() > 1 and bag[0] == _last_pick.get(key, ""):
			bag.push_back(bag.pop_front())
	var id: String = bag.pop_front()
	_bags[key] = bag
	_last_pick[key] = id
	return id


# --- playback -----------------------------------------------------------------------------------------

func _cur() -> AudioStreamPlayer:
	return _beds[_bed]


## Simple crossfade to a track (from `from` seconds); "" = fade to silence.
func play(id: String, fade := 1.2, from := 0.0) -> void:
	if not enabled() or (id == track_id and _cur().playing):
		return
	_say("play %s (fade %.1f, from %.1f) [%s]" % [id if id != "" else "-", fade, from, context])
	var old := _cur()
	_kill_xfade()
	track_id = id
	var stream := load_track(id) if id != "" else null
	var nxt: AudioStreamPlayer = null
	if stream:
		_bed = 1 - _bed
		nxt = _cur()
		nxt.stop()
		nxt.stream = stream
		_ids[_bed] = id
		nxt.volume_db = SILENT_DB
		nxt.play(from)
	_xfade_tw = create_tween().set_ignore_time_scale(true)
	_xfade_tw.tween_method(func(k: float) -> void:
		if old != nxt:
			old.volume_db = _db(cos(k * PI * 0.5)) if old.playing else SILENT_DB
		if nxt:
			nxt.volume_db = _db(sin(k * PI * 0.5)), 0.0, 1.0, maxf(fade, 0.05))
	_xfade_tw.tween_callback(func() -> void:
		if old != nxt:
			old.stop()
			old.stream = null)


## Crossfade on the bar grid: the next track starts now, silently, at the position that puts its bar line
## (same place in a 8-bar phrase, inside its loop) on the current track's next bar line `quant` bars ahead,
## then fades in over `bars` bars from that line. For tracks of the same tempo (a calm/intense set).
func play_synced(id: String, quant := 1, bars := 1.0) -> void:
	var cm := meta(track_id)
	var nm := meta(id)
	var old := _cur()
	if not enabled() or cm.is_empty() or nm.is_empty() or not old.playing:
		play(id, 1.5)
		return
	var bar := 240.0 / float(cm.bpm)
	var pos := old.get_playback_position()
	var a_bar := roundi((float(cm.loop_start) - float(cm.offset)) / bar)
	var k := ceili((pos - float(cm.offset)) / bar + 0.08)
	if quant > 1:
		k = a_bar + ceili(float(k - a_bar) / quant) * quant
	var dt := float(cm.offset) + k * bar - pos
	var phrase := posmod(k - a_bar, 8)
	var nbar := 240.0 / float(nm.bpm)
	var nb := roundi((float(nm.loop_start) - float(nm.offset)) / nbar) + phrase
	var target := float(nm.offset) + nb * nbar
	if target > float(nm.loop_end) - nbar:
		target = float(nm.offset) + (nb - phrase) * nbar
	var start := target - dt
	if start < 0.0:
		start += 8 * nbar
		target += 8 * nbar
	_say("sync %s -> %s at bar %d (in %.2f s), phrase %d, start %.2f" % [track_id, id, k, dt, phrase, start])
	_kill_xfade()
	var stream := load_track(id)
	if stream == null:
		return
	track_id = id
	_bed = 1 - _bed
	var nxt := _cur()
	nxt.stop()
	nxt.stream = stream
	_ids[_bed] = id
	nxt.volume_db = SILENT_DB
	nxt.play(start)
	_xfade_tw = create_tween().set_ignore_time_scale(true)
	_xfade_tw.tween_interval(maxf(dt - 0.03, 0.0))
	_xfade_tw.tween_method(func(k2: float) -> void:
		old.volume_db = _db(cos(k2 * PI * 0.5)) if old.playing else SILENT_DB
		nxt.volume_db = _db(sin(k2 * PI * 0.5)), 0.0, 1.0, bars * bar)
	_xfade_tw.tween_callback(func() -> void:
		old.stop()
		old.stream = null)


func stop(fade := 1.0) -> void:
	play("", fade)


func _kill_xfade() -> void:
	if _xfade_tw and _xfade_tw.is_valid():
		_xfade_tw.kill()
		# finish the old fade at once: whatever is not the active bed goes quiet
		var other := _beds[1 - _bed]
		other.stop()
		other.stream = null
		_cur().volume_db = _db(1.0)


## Bed gain in dB for a 0..1 fade weight, with the base level, stinger duck and pause dip.
func _db(w: float) -> float:
	if w <= 0.0005:
		return SILENT_DB
	var base := BASE_DB - (MATCH_TRIM if context == "match" else 0.0)
	return base + linear_to_db(w) - _duck_db - 6.0 * _pause_k - 5.0 * _blast - radio_duck_db


## Current bed position on its bar grid: {bar, beat, next_beat_in}.
func beat_info() -> Dictionary:
	var t := meta(track_id)
	if t.is_empty() or not _cur().playing:
		return {}
	var beat := 60.0 / float(t.bpm)
	var pos := _cur().get_playback_position() + AudioServer.get_time_since_last_mix()
	var x := (pos - float(t.offset)) / beat
	return {"pos": pos, "beat": x, "next_beat_in": (ceilf(x + 0.02) - x) * beat}


# --- stingers -------------------------------------------------------------------------------------------

## Plays a stinger over the bed (on the next beat when a bed is playing). Ducks the bed while it plays.
func sting(name: String, quantize := true) -> void:
	if not enabled():
		return
	var id := "sting_" + name
	var t := meta(id)
	if t.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_sting_last.get(name, -999.0)) < float(STING_COOLDOWN.get(name, 1.0)):
		return
	if now < _sting_until and name in ["possess", "lead", "lead_lost"]:
		return   # never stack small stingers on a bigger one
	_sting_last[name] = now
	var delay := 0.0
	if quantize:
		var bi := beat_info()
		delay = float(bi.get("next_beat_in", 0.0))
	_sting_until = now + delay + float(t.length)
	_say("sting %s in %.2f s" % [name, delay])
	if delay > 0.01:
		get_tree().create_timer(delay, true, false, true).timeout.connect(_sting_now.bind(id, name))
	else:
		_sting_now(id, name)


func _sting_now(id: String, name: String) -> void:
	var p := _stings[0] if not _stings[0].playing else _stings[1]
	p.stop()
	p.stream = load_track(id)
	if p.stream == null:
		return
	p.volume_db = BASE_DB + float(STING_DB.get(name, 0.0)) - radio_duck_db * 0.5
	p.play()
	var len := float(meta(id).length)
	var duck := 2.0 if name == "possess" else 5.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(self, "_duck_db", duck, 0.08)
	tw.tween_interval(maxf(len - 0.9, 0.1))
	tw.tween_property(self, "_duck_db", 0.0, 0.8)


# --- contexts ---------------------------------------------------------------------------------------------

func set_context(c: String) -> void:
	if c == context:
		return
	var prev := context
	context = c
	_say("context %s -> %s" % [prev, c])
	if prev == "menu" and _ids[_bed] == "menu_main" and _cur().playing:
		_menu_pos = _cur().get_playback_position()
	match c:
		"menu":
			play("menu_main", 1.4, _menu_resume_pos())
		"lobby", "editor":
			play(_pick("lobby", ids_where("lobby")), 1.4)
		"credits":
			play(_pick("credits", ids_where("credits")), 1.6)
		"silent":
			stop(0.8)


## The main theme comes back at the bar where it was left.
func _menu_resume_pos() -> float:
	var t := meta("menu_main")
	if t.is_empty() or _menu_pos <= 0.0:
		return 0.0
	var bar := 240.0 / float(t.bpm)
	return float(t.offset) + floorf((_menu_pos - float(t.offset)) / bar) * bar


## Main menu screens (MainMenu._enter): Home/Title/Settings -> menu, setup/lobby/online -> lobby,
## Credits -> credits. Applied after a short dwell so quick back-and-forth doesn't thrash.
func on_menu_screen(screen: Control) -> void:
	var c := "menu"
	if screen is MatchSetupScreen or screen is LocalLobby or screen is OnlineMenu:
		c = "lobby"
	elif screen.name == "Credits":
		c = "credits"
	elif screen.name == "Jukebox":
		return
	if context == "" or context == "results" or context == "match" or context == "loading":
		set_context(c)   # entering the menu: no dwell
		_menu_pending = ""
		return
	_menu_pending = c
	_menu_wait = 0.9 if c != "credits" else 0.3


func loading() -> void:
	if not enabled():
		return
	if _ids[_bed] == "menu_main" and _cur().playing:
		_menu_pos = _cur().get_playback_position()
	context = "loading"
	_menu_pending = ""
	stop(0.7)
	sting("loading", false)


# --- match ------------------------------------------------------------------------------------------------

## Match start (Match._ready): pick a set for the room theme and time of day, start sting, then the calm track.
func match_started(m: Match) -> void:
	_m = m
	_seen.clear()
	hurry = false
	state = 0
	_heat = 0.0
	intensity = 0.0
	_quiet_for = 0.0
	context = "match"
	var theme := MapBuilder.theme_of(m.map_data.get("room", {}))
	var night := Lighting.time_of_day(m.map_data.get("room", {})) == "night"
	_pool_key = "night" if night else theme
	var sets := _sets_for(theme, night)
	_set = _pick("set:" + _pool_key, sets)
	_set_since = 0.0
	_say("match theme=%s night=%s pool=%s set=%s" % [theme, night, sets, _set])
	if not enabled():
		return
	stop(0.3)
	sting("start", false)
	_start_wait = maxf(float(meta("sting_start").get("length", 0.0)) - 0.6, 0.2)


## Set names (e.g. "bedroom_a") of the match pool: the room's day sets, or the night sets.
func _sets_for(theme: String, night: bool) -> Array:
	var out: Array = []
	for id in MusicTracks.TRACKS:
		var t: Dictionary = MusicTracks.TRACKS[id]
		if t.role != "match" or str(t.set) == "" or str(t.set) in out:
			continue
		if (night and bool(t.night)) or (not night and not bool(t.night) and t.theme == theme):
			out.append(str(t.set))
	if out.is_empty() and not night:
		return _sets_for("bedroom", false)
	return out


func _set_track(set_name: String, inten: int) -> String:
	var best := ""
	for id in MusicTracks.TRACKS:
		var t: Dictionary = MusicTracks.TRACKS[id]
		if t.role == "match" and str(t.set) == set_name:
			if int(t.intensity) == inten:
				return id
			best = id
	return best


## Match end (Match._announce_end, every machine): outcome 1 win, 0 draw, -1 loss (local side).
func match_ended(outcome: int) -> void:
	context = "results"
	_say("match end outcome=%d" % outcome)
	if not enabled():
		return
	stop(0.35)
	var name: String = ["defeat", "draw", "victory"][clampi(outcome + 1, 0, 2)]
	_sting_last.erase(name)
	sting(name, false)
	var res := _pick("results:%d" % outcome, ids_where("results").filter(func(x: String) -> bool:
		return x.ends_with("lose") == (outcome < 0)))
	var wait := float(meta("sting_" + name).get("length", 3.0)) - 0.8
	get_tree().create_timer(maxf(wait, 0.5), true, false, true).timeout.connect(func() -> void:
		if context == "results":
			play(res, 1.0))


func _process(delta: float) -> void:
	_update_pause(delta)
	if _menu_pending != "":
		_menu_wait -= delta
		if _menu_wait <= 0.0:
			set_context(_menu_pending)
			_menu_pending = ""
	if context != "match" or not enabled():
		return
	if _m == null or not is_instance_valid(_m) or _m.is_over() or not _m.is_inside_tree():
		return   # (a match leaving the tree: its pawns have no global transform any more)
	if _start_wait > 0.0:
		_start_wait -= delta
		if _start_wait <= 0.0 and enabled():
			play(_set_track(_set, 0), 0.8)
		return
	_poll -= delta
	_set_since += delta
	if _poll > 0.0:
		return
	var dt := 0.25 - _poll
	_poll = 0.25
	_measure(dt)
	_watch_events()
	if hurry:
		return
	if _hurry_due():
		_go_hurry()
		return
	var lvl := forced_intensity if forced_intensity >= 0.0 else intensity
	if state == 0:
		if lvl >= UP_LEVEL:
			state = 1
			_intense_since = 0.0
			_quiet_for = 0.0
			_say("intensity %.2f -> intense" % lvl)
			play_synced(_set_track(_set, 1), 1, 1.0)
		elif _set_since > ROTATE_AFTER * hold_scale:
			_rotate_set()
	else:
		_intense_since += dt
		_quiet_for = _quiet_for + dt if lvl < DOWN_LEVEL else 0.0
		if _intense_since >= MIN_INTENSE * hold_scale and _quiet_for >= DOWN_HOLD * hold_scale:
			state = 0
			_say("intensity %.2f -> calm" % lvl)
			play_synced(_set_track(_set, 0), 4, 2.0)


func _rotate_set() -> void:
	var sets := _sets_for(MapBuilder.theme_of(_m.map_data.get("room", {})), _pool_key == "night")
	_set_since = 0.0
	if sets.size() < 2:
		return
	_set = _pick("set:" + _pool_key, sets)
	_say("rotate to set %s" % _set)
	play(_set_track(_set, 0), 3.0)


## Combat heat around the local players (split-screen: the busiest one counts) + objectives + close score.
func _measure(dt: float) -> void:
	_heat *= exp(-dt / 7.0)
	var near := 0
	var locals := _m.local_participants()
	for p in locals:
		var pw := p.pawn
		var key := "p%d" % p.id
		var prev: Dictionary = _seen.get(key, {})
		var alive := pw != null and is_instance_valid(pw) and pw.alive and pw.is_inside_tree()
		if alive:
			if pw.get_instance_id() == int(prev.get("pawn", 0)) and pw.health < float(prev.get("hp", pw.health)) - 0.5:
				_heat += 0.25
			if pw.input and (pw.input.fire or pw.input.alt_fire):
				_heat += 0.05
			var n := 0
			for o in _m.participants:
				if o == p or (_m.mode.team_based and o.team == p.team):
					continue
				var ep := o.pawn
				if ep and is_instance_valid(ep) and ep.alive and ep.is_inside_tree() and ep.global_position.distance_to(pw.global_position) < NEAR_RANGE:
					n += 1
			near = maxi(near, n)
		if p.kills > int(prev.get("kills", p.kills)):
			_heat += 0.3
		_seen[key] = {"pawn": pw.get_instance_id() if alive else 0, "hp": pw.health if alive else 0.0, "kills": p.kills}
	_heat = minf(_heat, 1.2)
	var obj := 0.0
	if _m.mode is ModeCTF:
		for f in (_m.mode as ModeCTF).flags:
			if f.state == "carried":
				obj = maxf(obj, 0.3)
	elif _m.mode is ModeKOTH and (_m.mode as ModeKOTH).holder == -1:
		obj = 0.25
	var close := 0.0
	var sc := _scores()
	if sc.x >= _m.mode.score_limit * 0.5 and sc.x - sc.y <= maxf(1.0, _m.mode.score_limit * 0.12):
		close = 0.2
	if locals.is_empty():
		near = 2   # spectating a bots match / dedicated: a steady middle
	intensity = clampf(_heat + minf(near, 4) * 0.12 + obj + close, 0.0, 1.5)


## Best and second-best score (teams or players).
func _scores() -> Vector2:
	if _m.mode.team_based:
		var a := _m.mode.team_scores[0]
		var b := _m.mode.team_scores[1]
		return Vector2(maxi(a, b), mini(a, b))
	var s: Array = _m.participants.map(func(p: Participant) -> int: return p.score)
	s.sort()
	return Vector2(s[-1] if s.size() > 0 else 0, s[-2] if s.size() > 1 else 0)


func _hurry_due() -> bool:
	var limit := float(_m.config.get("time_limit", 600.0))
	if limit >= 120.0 and _m.time_left <= 60.0 and _m.time_left > 0.0:
		return true
	var sl := _m.mode.score_limit
	return sl > 0 and sl < 1000 and _scores().x >= sl - maxi(1, ceili(sl * 0.1)) and _scores().x >= 2


func _go_hurry() -> void:
	hurry = true
	var id := _pick("hurry", ids_where("hurry"))
	_say("hurry -> %s (time %.0f, scores %s)" % [id, _m.time_left, _scores()])
	if not enabled():
		return
	sting("hurry", true)
	var wait := float(beat_info().get("next_beat_in", 0.0)) + 0.15
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(wait)
	tw.tween_callback(func() -> void:
		if context == "match" and hurry:
			play(id, 0.5))


## Lead changes, flags and possessions seen by polling (works the same for online clients).
func _watch_events() -> void:
	if _m.elapsed < 12.0:
		return
	var locals := _m.local_participants()
	if locals.is_empty():
		return
	var me := locals[0]
	# lead
	var leader := -2
	var mine := false
	if _m.mode.team_based:
		leader = _m.mode.leading_team()
		mine = leader == me.team
	else:
		var top := GameText.top_player(_m)
		leader = top.id if top else -1
		mine = top != null and top.is_local_human()
	var was: int = _seen.get("leader", -2)
	var was_mine: bool = _seen.get("leader_mine", false)
	if leader != was and was != -2:
		if leader >= 0 and mine:
			sting("lead")
		elif was >= 0 and was_mine and leader >= 0:
			sting("lead_lost")
	_seen["leader"] = leader
	_seen["leader_mine"] = mine
	# flags
	if _m.mode is ModeCTF:
		var ctf := _m.mode as ModeCTF
		for f in ctf.flags:
			var k := "flag%d" % int(f.team)
			var st := str(f.state)
			if _seen.get(k, "home") != "carried" and st == "carried":
				sting("flag_taken")
			_seen[k] = st
		for t in 2:
			var k2 := "caps%d" % t
			var caps := ctf.team_scores[t]
			if caps > int(_seen.get(k2, caps)):
				sting("flag_captured" if t == me.team else "lead_lost")
			_seen[k2] = caps
	# possession by a local player
	for p in locals:
		var k3 := "toy%d" % p.id
		var is_toy := p.pawn != null and is_instance_valid(p.pawn) and p.pawn.is_toy
		if is_toy and not _seen.get(k3, false):
			sting("possess")
		_seen[k3] = is_toy


# --- pause, bus effects -------------------------------------------------------------------------------------

func _setup_bus() -> void:
	var bi := AudioServer.get_bus_index("Music")
	if bi < 0:
		return
	for i in AudioServer.get_bus_effect_count(bi):
		if AudioServer.get_bus_effect(bi, i) is AudioEffectLowPassFilter:
			_lp = AudioServer.get_bus_effect(bi, i)
			_lp_index = i
	if _lp == null:
		_lp = AudioEffectLowPassFilter.new()
		_lp.cutoff_hz = 20000.0
		_lp.resonance = 0.5
		AudioServer.add_bus_effect(bi, _lp)
		_lp_index = AudioServer.get_bus_effect_count(bi) - 1
		# announcer ducking: the Voice bus drives a compressor on the music
		if AudioServer.get_bus_index("Voice") >= 0:
			var c := AudioEffectCompressor.new()
			c.threshold = -26.0
			c.ratio = 3.0
			c.attack_us = 2000.0
			c.release_ms = 500.0
			c.sidechain = &"Voice"
			AudioServer.add_bus_effect(bi, c)
	AudioServer.set_bus_effect_enabled(bi, _lp_index, false)


func _update_pause(delta: float) -> void:
	var paused := get_tree().paused
	if not paused and _m and is_instance_valid(_m) and context == "match":
		var pm: Variant = _m.get("_pause_menu")
		paused = pm != null and is_instance_valid(pm)
	if paused != _paused:
		_paused = paused
		_say("pause %s" % paused)
	var goal := 1.0 if _paused else 0.0
	# a blast right next to the listener muffles the SFX bus (Sfx._concussion): the music dips with it
	var blast := 0.0
	if context == "match" and Sfx._lp_fx != null:
		var si := AudioServer.get_bus_index("SFX")
		var li := Sfx._lp_index()
		if si >= 0 and li >= 0 and AudioServer.is_bus_effect_enabled(si, li):
			blast = clampf((20000.0 - Sfx._lp_fx.cutoff_hz) / 18000.0, 0.0, 1.0)
	if _pause_k != goal or blast != _blast:
		_pause_k = move_toward(_pause_k, goal, delta / 0.35)
		_blast = blast
		var bi := AudioServer.get_bus_index("Music")
		if _lp:
			_lp.cutoff_hz = minf(lerpf(20000.0, 650.0, pow(_pause_k, 0.5)), lerpf(20000.0, 2600.0, _blast))
			if bi >= 0 and _lp_index >= 0:
				AudioServer.set_bus_effect_enabled(bi, _lp_index, _pause_k > 0.0 or _blast > 0.0)
	# beds follow the duck / pause gain (outside crossfades the active bed sits at full weight)
	if not (_xfade_tw and _xfade_tw.is_valid()) and _cur().playing:
		_cur().volume_db = _db(1.0)


# --- jukebox ----------------------------------------------------------------------------------------------

## The jukebox lists every track (stingers too). Playing one takes over until jukebox_close().
func jukebox_play(id: String) -> void:
	if meta(id).is_empty():
		return
	if context != "jukebox":
		set_context("jukebox")
	_jukebox_id = id
	if meta(id).role == "sting":
		stop(0.3)
		_sting_last.erase(id.trim_prefix("sting_"))
		_sting_now(id, id.trim_prefix("sting_"))
	else:
		play(id, 0.6)


func jukebox_stop() -> void:
	_jukebox_id = ""
	stop(0.5)
	for s in _stings:
		s.stop()
		s.stream = null


func jukebox_close(back_to := "credits") -> void:
	_jukebox_id = ""
	context = ""
	set_context(back_to)


## What the jukebox shows: id, title, position and length of the bed or stinger playing.
func now_playing() -> Dictionary:
	for s in _stings:
		if s.playing and s.stream:
			for id in MusicTracks.TRACKS:
				if MusicTracks.DIR + str(MusicTracks.TRACKS[id].file) == s.stream.resource_path:
					return {"id": id, "pos": s.get_playback_position(), "len": float(MusicTracks.TRACKS[id].length)}
	if _cur().playing and track_id != "":
		return {"id": track_id, "pos": _cur().get_playback_position(), "len": float(meta(track_id).get("loop_end", 0.0))}
	return {}


## One-line state for logs and scenarios.
func status() -> String:
	return "context=%s track=%s state=%s hurry=%s intensity=%.2f set=%s playing=%s pos=%.2f vol=%.1f duck=%.1f pause=%.2f blast=%.2f lp=%.0f" % [
		context, track_id, ["calm", "intense"][state], hurry, intensity, _set, _cur().playing,
		_cur().get_playback_position() if _cur().playing else -1.0, _cur().volume_db, _duck_db, _pause_k, _blast, _lp.cutoff_hz if _lp else -1.0]


func _say(s: String) -> void:
	if log_events or OS.is_debug_build() and Settings.test_mode:
		print("[music] ", s)
