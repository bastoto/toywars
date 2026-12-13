class_name Sfx
extends RefCounted
## Sound effects by name. Looks for res://assets/audio/sfx/<name>.ogg|.wav, or numbered
## variants <name>_1.ogg, <name>_2.ogg... (picked at random, never the same one twice in a row).
## Missing sounds are silently skipped.
##
## Guns, explosions and bullet foley are real recordings designed by tools/sfx/build_weapons.py
## (catalogue and audition list: docs/SFX.md). Each weapon has its own sound id (see PROFILES).
##
## 3D model, all in one place (CATS + PROFILES below):
## - near level: the file's designed loudness + the profile dB + the caller's vol_db;
## - how far it carries: range_for(power). Power ~ the weapon's energy (damage x calibre class for guns,
##   1.1 * radius^3 for blasts: blast radius grows with the cube root of the charge). unit_size (full level
##   up to there) and max_distance (silent there) grow with sqrt(power): inverse-distance law, a source
##   with 4x the energy is heard 2x as far;
## - far character: Godot's distance high-shelf cut (attenuation_filter_*) makes far sounds dull; the
##   room reverb (Ambience's ReverbZone, uniformity 0.6) barely falls off with distance while the dry
##   sound does, so far sounds are also wetter. max_db = level + 3 dB keeps that reverb proportional to
##   the sound (Godot sends the uniform reverb part at max_db);
## - occlusion: one ray at start from the nearest listener; walls / big furniture in between = -5 dB
##   and duller;
## - the local player's own weapon (single view) plays 2D: a bit louder, dry and steady while turning;
## - rapid fire in a reverberant room: only ~5 shots a second of one weapon feed the room reverb (the
##   others play dry) and each new shot ducks the previous shots' tails by 10 dB, so a machine gun in the
##   tiled bathroom stays a rattle instead of a wash;
## - voices: MAX_ACTIVE total, a per-name cap (rapid fire steals its own oldest voice) and priority
##   stealing (blasts and near shots beat distant footsteps); every voice is also freed by a timer;
## - SFX bus: compressor + hard limiter (many blasts never clip) and a brief low-pass "concussion"
##   when a blast goes off right next to the local listener.
## Split-screen: every view's camera is a listener; Godot plays each 3D sound once, at the loudest
## of the listeners (per channel), so each player hears what is near them.

static var _streams := {}     ## name -> Array[AudioStream]
static var volume_db := 0.0
static var _active := 0       ## live voices (= _voices.size() after a prune)
static var _last := {}         ## name -> msec of last play (throttle identical sounds)
static var _last_pick := {}    ## name -> index of the last variant played
static var _voices: Array = [] ## live players, oldest first
static var _bus_ready := false
static var _lp_fx: AudioEffectLowPassFilter = null
static var log_plays := false  ## dev: log every play (sfxboard scenario)
static var log_sink := Callable() ## dev: where those lines go (default: print)
static var wet_decimation := true ## rapid fire: only one shot per WET_GAP_MS of a weapon feeds the room reverb
static var tail_ducking := true   ## rapid fire: a new shot ducks the previous shots' tails (see _duck_tails)
static var _last_wet := {}     ## name -> msec of the last shot sent to the room reverb
const MAX_ACTIVE := 28
const OWN_DB := 1.5            ## own weapon, 2D: a touch louder than others hear it
const WET_GAP_MS := 180        ## see wet_decimation: keeps rapid fire crisp in reverberant rooms (bathroom)

## Old ids (other branches, old scenarios) -> new designs.
const ALIAS := {"rifle": "rifle_trooper", "mg": "tank_mg", "cannon": "tank_cannon", "laser": "robot_laser",
	"rocket": "rocket_launch", "explosion": "explo_shell", "overheat": "robot_overheat",
	"cork_pop": "pirate_flintlock", "bomb_drop": "bomb_release"}

## Category character. db: level offset; prio: voice priority; jit: pitch jitter (+-);
## cut/fdb: distance high-shelf (Hz, dB when the sound has faded out); cap: voices per sound name.
const CATS := {
	"step": {"db": 0.0, "prio": 10.0, "jit": 0.1, "cut": 4500.0, "fdb": -12.0, "cap": 6},
	"misc": {"db": 0.0, "prio": 35.0, "jit": 0.08, "cut": 5000.0, "fdb": -16.0, "cap": 4},
	"foley": {"db": 0.0, "prio": 30.0, "jit": 0.02, "cut": 4000.0, "fdb": -18.0, "cap": 3},
	"impact": {"db": 0.0, "prio": 25.0, "jit": 0.06, "cut": 3500.0, "fdb": -20.0, "cap": 5},
	"gun": {"db": 0.0, "prio": 60.0, "jit": 0.025, "cut": 3000.0, "fdb": -22.0, "cap": 6},
	"heavy": {"db": 0.0, "prio": 80.0, "jit": 0.02, "cut": 2000.0, "fdb": -20.0, "cap": 3},
	"blast": {"db": 0.0, "prio": 90.0, "jit": 0.03, "cut": 1400.0, "fdb": -18.0, "cap": 4},
}
## Per sound: [category, power, dB]. Power from the weapon data (docs/SFX.md):
## guns = damage per shot x calibre class (rifle 4, MG/.50 13, energy 5, black powder 2, air 0.75,
## rocket motor 3.5, tank gun 5.25); blasts = 1.1 r^3 (explosion() passes the real radius).
## Everything else defaults to power 36 (unit 12, the engine-wide value before profiles existed).
const PROFILES := {
	"rifle_trooper": ["gun", 36.0, 0.0],        # 9 dmg x 4
	"rifle_reload": ["foley", 3.0, -2.0],
	"rifle_dry": ["foley", 2.0, -2.0],
	"grenade_throw": ["foley", 4.0, -1.0],
	"tank_mg": ["gun", 78.0, 0.5],              # 6 dmg x 13
	"tank_cannon": ["heavy", 236.0, 2.0],       # 45 dmg x 5.25
	"plane_gun": ["gun", 91.0, 0.0],            # 7 dmg x 13
	"bomb_release": ["foley", 20.0, 0.0],
	"rocket_launch": ["heavy", 77.0, 0.0],      # 22 dmg x 3.5
	"robot_laser": ["gun", 27.5, -1.0],         # 5.5 dmg x 5
	"robot_overheat": ["foley", 10.0, 0.0],
	"pirate_flintlock": ["gun", 60.0, 0.0],     # 30 dmg x 2
	"pillow_launch": ["gun", 18.0, 0.0],        # 24 dmg x 0.75
	"explo_grenade": ["blast", 183.0, 2.0],     # r 5.5
	"explo_rocket": ["blast", 47.0, 1.0],       # r 3.5
	"explo_shell": ["blast", 302.0, 3.0],       # r 6.5
	"explo_bomb": ["blast", 377.0, 4.0],        # r 7.0
	"explo_wreck": ["blast", 410.0, 3.0],       # r 7.2 (toy fireball)
	"bullet_whizz": ["impact", 2.0, -3.0],
	"imp_wood": ["impact", 4.0, -2.0],
	"imp_plastic": ["impact", 4.0, -2.0],
	"imp_fabric": ["impact", 3.0, -2.0],
	"imp_tile": ["impact", 4.0, -2.0],
	"imp_metal": ["impact", 4.0, -2.0],
	"hit": ["impact", 36.0, 0.0],
	"key_pop": ["impact", 12.0, -4.0],     # a clockwork toy's key popping out when it dies
	"jump": ["step", 9.0, -2.0],           # personal (Sfx.personal): only the jumper hears it
	"step": ["step", 9.0, 0.0], "armor_step": ["step", 12.0, 0.0], "dino_stomp": ["step", 25.0, 0.0],
	"slam": ["heavy", 120.0, 0.0], "dino_roar": ["heavy", 90.0, 0.0], "toy_wreck": ["blast", 120.0, 0.0],
}


# --- hearing range ------------------------------------------------------------------------------------

## Power -> Vector2(unit_size, max_distance). Rifle (36) -> 12 / 156 units, tank gun (236) -> 31 / 400,
## big blast (377) -> 39 / 505: heard as a muffled boom across the biggest room (~280 diagonal).
static func range_for(power: float) -> Vector2:
	var s := sqrt(maxf(power, 0.1))
	return Vector2(clampf(2.0 * s, 2.0, 40.0), clampf(26.0 * s, 24.0, 520.0))


static func _family(name: String) -> String:
	var n: String = ALIAS.get(name, name)
	return n


static func profile(name: String) -> Dictionary:
	var fam := _family(name)
	var pr: Array = PROFILES.get(fam, ["misc", 36.0, 0.0])
	var cat: Dictionary = CATS[pr[0]]
	return {"cat": pr[0], "power": float(pr[1]), "db": float(pr[2]) + float(cat.db), "prio": float(cat.prio),
		"jit": float(cat.jit), "cut": float(cat.cut), "fdb": float(cat.fdb), "cap": int(cat.cap)}


## What Godot does with this sound at `dist` (dB of the dry sound, distance shelf, uniform reverb vs dry):
## mirrors AudioStreamPlayer3D (inverse distance, max_db clamp, linear fade to max_distance).
static func describe(name: String, dist: float, vol_db := 0.0, power := -1.0) -> Dictionary:
	var pf := profile(name)
	var rg := range_for(power if power > 0.0 else float(pf.power))
	var vol: float = vol_db + float(pf.db) + volume_db
	var att := minf(vol + 20.0 * log(rg.x / maxf(dist, 0.01)) / log(10.0), vol + 3.0)
	var mult := db_to_linear(att) * maxf(0.0, 1.0 - dist / rg.y)
	var dry := linear_to_db(maxf(mult, 1e-6))
	var wet := linear_to_db(0.6 * 0.5 * db_to_linear(vol + 3.0))   # uniform reverb part (x room amount)
	return {"name": _family(name), "dist": dist, "unit": rg.x, "max": rg.y, "dry_db": dry,
		"shelf_db": (1.0 - minf(1.0, mult)) * float(pf.fdb), "shelf_hz": float(pf.cut), "wet_minus_dry": wet - dry}


# --- streams ---------------------------------------------------------------------------------------------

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


static func _pick(name: String, list: Array) -> AudioStream:
	if list.size() == 1:
		return list[0]
	var i := randi() % list.size()
	if i == int(_last_pick.get(name, -1)):
		i = (i + 1 + randi() % (list.size() - 1)) % list.size()
	_last_pick[name] = i
	return list[i]


static func _throttled(name: String) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, -1000)) < 30:
		return true
	_last[name] = now
	return false


# --- voices ----------------------------------------------------------------------------------------------

static func _prune() -> void:
	var i := 0
	while i < _voices.size():
		var v: Variant = _voices[i]
		if not is_instance_valid(v) or (v as Node).is_queued_for_deletion():
			_voices.remove_at(i)
		else:
			i += 1
	_active = _voices.size()


static func _kill(v: Node) -> void:
	_voices.erase(v)
	if v is AudioStreamPlayer3D:
		(v as AudioStreamPlayer3D).stop()
	elif v is AudioStreamPlayer:
		(v as AudioStreamPlayer).stop()
	v.queue_free()


## Frees a slot for a sound of `name` with priority `prio`; false = drop the new sound.
static func _make_room(name: String, prio: float, cap: int) -> bool:
	_prune()
	var same := 0
	var oldest: Node = null
	for v in _voices:
		if (v as Node).get_meta("sfx_name", "") == name:
			same += 1
			if oldest == null:
				oldest = v
	if same >= cap and oldest:
		_kill(oldest)  # rapid fire: the newest shot replaces the oldest tail
		return true
	if _voices.size() < MAX_ACTIVE:
		return true
	var low: Node = null
	var low_p := INF
	for v in _voices:
		var p: float = (v as Node).get_meta("sfx_prio", 0.0)
		if p < low_p:
			low_p = p
			low = v
	if low and low_p < prio:
		_kill(low)
		return true
	return false


static func _track(p: Node, name: String, prio: float, length: float, owner_id := -1) -> void:
	p.set_meta("sfx_name", name)
	p.set_meta("sfx_prio", prio)
	p.set_meta("sfx_t", Time.get_ticks_msec())
	p.set_meta("sfx_owner", owner_id)
	_voices.append(p)
	_active = _voices.size()
	p.finished.connect(p.queue_free)
	# safety net: freed after its length even if `finished` never comes (paused, culled, stolen...)
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.create_timer(length + 0.5, false).timeout.connect(p.queue_free)


## Rapid fire: the previous shots' tails of the same gun duck by 10 dB when a new shot comes in (the
## last shot of a burst rings out in full). Keeps bursts articulate, most of all in the tiled bathroom.
static func _duck_tails(name: String, pos: Vector3, owner_id: int) -> void:
	var now := Time.get_ticks_msec()
	for v in _voices:
		var n := v as Node
		if n.get_meta("sfx_name", "") != name or n.get_meta("sfx_ducked", false) or now - int(n.get_meta("sfx_t", 0)) < 50:
			continue
		var same := owner_id >= 0 and int(n.get_meta("sfx_owner", -1)) == owner_id
		if not same and n is Node3D:
			same = (n as Node3D).global_position.distance_to(pos) < 4.0
		if same:
			n.set_meta("sfx_ducked", true)
			n.create_tween().tween_property(n, "volume_db", float(n.get("volume_db")) - 10.0, 0.06)


# --- listeners -------------------------------------------------------------------------------------------

## Global positions of the local views' cameras (the 3D listeners).
static func listeners() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var m := Game.match_node
	if m == null:
		return out
	for v in m.views:
		if is_instance_valid(v) and v.rig and v.rig.camera and v.rig.camera.is_inside_tree():
			out.append(v.rig.camera.global_position)
	return out


static func _nearest(pos: Vector3) -> Vector3:
	var best := Vector3(INF, INF, INF)
	for l in listeners():
		if l.distance_squared_to(pos) < best.distance_squared_to(pos):
			best = l
	return best


## True when `owner_id` is the one local human (single view): their own weapon plays 2D.
static func _is_own(owner_id: int) -> bool:
	if owner_id < 0:
		return false
	var m := Game.match_node
	if m == null or m.views.size() != 1:
		return false
	var v: PlayerView = m.views[0]
	return v.participant != null and v.participant.id == owner_id


# --- bus -------------------------------------------------------------------------------------------------

## SFX bus: [low-pass (off; the blast concussion)] -> compressor -> hard limiter. Idempotent.
static func setup_bus() -> void:
	if _bus_ready:
		return
	var bi := AudioServer.get_bus_index("SFX")
	if bi < 0:
		return
	_bus_ready = true
	var has_comp := false
	var has_lim := false
	for i in AudioServer.get_bus_effect_count(bi):
		var e := AudioServer.get_bus_effect(bi, i)
		if e is AudioEffectCompressor:
			has_comp = true
		elif e is AudioEffectHardLimiter:
			has_lim = true
		elif e is AudioEffectLowPassFilter:
			_lp_fx = e
	if _lp_fx == null:
		_lp_fx = AudioEffectLowPassFilter.new()
		_lp_fx.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(bi, _lp_fx, 0)
		AudioServer.set_bus_effect_enabled(bi, 0, false)
	if not has_comp:
		var c := AudioEffectCompressor.new()
		c.threshold = -14.0
		c.ratio = 3.0
		c.attack_us = 1500.0
		c.release_ms = 160.0
		c.gain = 0.0
		AudioServer.add_bus_effect(bi, c)
	if not has_lim:
		var l := AudioEffectHardLimiter.new()
		l.ceiling_db = -0.8
		l.release = 0.12
		AudioServer.add_bus_effect(bi, l)


static func _lp_index() -> int:
	var bi := AudioServer.get_bus_index("SFX")
	if bi < 0 or _lp_fx == null:
		return -1
	for i in AudioServer.get_bus_effect_count(bi):
		if AudioServer.get_bus_effect(bi, i) == _lp_fx:
			return i
	return -1


## A blast right next to the local listener: everything goes muffled for a moment (subtle).
static func _concussion(strength: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var idx := _lp_index()
	if tree == null or idx < 0 or strength <= 0.05:
		return
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("SFX"), idx, true)
	var fx := _lp_fx
	var tw := tree.create_tween()
	tw.tween_method(func(hz: float) -> void: fx.cutoff_hz = hz, lerpf(7000.0, 1800.0, strength), 20000.0, 0.35 + 0.45 * strength).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		var i := _lp_index()
		if i >= 0:
			AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("SFX"), i, false))


# --- playing ---------------------------------------------------------------------------------------------

## A 3D sound. pitch_jitter / max_dist < 0 = from the sound's profile; power < 0 = profile power.
## owner_id = the shooter's participant (their own weapon is 2D for them).
static func play_at(name: String, pos: Vector3, vol_db := 0.0, pitch_jitter := -1.0, max_dist := -1.0, replicate := true, power := -1.0, owner_id := -1) -> void:
	var m := Game.match_node
	if m == null:
		return
	name = _family(name)
	if replicate and m.is_online():
		if not Game.is_authority():
			return # the server sends its own copy
		var args: Array = [name, pos, vol_db]
		if power >= 0.0 or owner_id >= 0:
			args.append_array([power, owner_id])
		m.broadcast_fx("sfx", args)
	if DisplayServer.get_name() == "headless":
		return
	var list := streams_for(name)
	if list.is_empty() or _throttled(name):
		return
	setup_bus()
	var pf := profile(name)
	if pf.cat == "step" and Interact.masks_step(pos):
		return # interact lane hook: a TV at full volume drowns the footsteps around it
	var rg := range_for(power if power > 0.0 else float(pf.power))
	if max_dist > 0.0:
		rg.y = max_dist
	var vol: float = vol_db + float(pf.db) + volume_db
	var jit: float = pitch_jitter if pitch_jitter >= 0.0 else float(pf.jit)
	var ear := _nearest(pos)
	var dist := ear.distance_to(pos) if ear.x < INF else 0.0
	if pf.cat == "gun" and tail_ducking:
		_prune()
		_duck_tails(name, pos, owner_id)
	if _is_own(owner_id):
		_play_own(m, name, list, vol + OWN_DB, jit, float(pf.prio) + 20.0, int(pf.cap), owner_id)
		return
	if ear.x < INF and dist > rg.y:
		if log_plays:
			_log("[sfx] %s at %.0f u: beyond max %.0f, not played" % [name, dist, rg.y])
		return # out of everyone's hearing range: no voice at all
	var prio: float = float(pf.prio) - 25.0 * clampf(dist / rg.y, 0.0, 1.0)
	if not _make_room(name, prio, int(pf.cap)):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _pick(name, list)
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.unit_size = rg.x
	p.max_distance = rg.y
	p.volume_db = vol
	p.max_db = clampf(vol + 3.0, -24.0, 6.0)
	p.attenuation_filter_cutoff_hz = float(pf.cut)
	p.attenuation_filter_db = float(pf.fdb)
	p.pitch_scale = 1.0 + randf_range(-jit, jit)
	var occl := dist > 6.0 and _occluded(m, ear, pos)
	if occl:
		p.volume_db -= 5.0
		p.attenuation_filter_cutoff_hz *= 0.5
		p.attenuation_filter_db = maxf(float(pf.fdb) - 8.0, -40.0)
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	p.area_mask = Ambience.ZONE_LAYER   # the room's reverb zone (see Ambience)
	var dry := false
	if wet_decimation and pf.cat in ["gun", "heavy"]:
		var now := Time.get_ticks_msec()
		if now - int(_last_wet.get(name, -100000)) < WET_GAP_MS:
			p.area_mask = 0   # no reverb send for this shot of the burst
			dry = true
		else:
			_last_wet[name] = now
	m.fx_root.add_child(p)
	p.global_position = pos
	_track(p, name, prio, p.stream.get_length() / maxf(p.pitch_scale, 0.5), owner_id)
	p.play()
	if log_plays:
		var d := describe(name, dist, vol_db - (5.0 if occl else 0.0), power)
		_log("[sfx] %s at %.0f u: vol %.1f dB, unit %.1f, max %.0f, heard %.1f dB, shelf %.1f dB @%.0f Hz, prio %.0f%s" % [
			name, dist, p.volume_db, rg.x, rg.y, float(d.dry_db), float(d.shelf_db), p.attenuation_filter_cutoff_hz, prio, (" OCCLUDED" if occl else "") + (" no-reverb" if dry else "")])


## Weapon fire: like play_at, but the shooter's own client hears it 2D (dry, steady, a touch louder).
static func weapon(name: String, pos: Vector3, shooter: Node, vol_db := 0.0, power := -1.0) -> void:
	var pid := -1
	if shooter is Pawn and (shooter as Pawn).participant:
		pid = (shooter as Pawn).participant.id
	play_at(name, pos, vol_db, -1.0, -1.0, true, power, pid)


## A personal action (a jump, taking control of a toy, ejecting): only the player who did it hears it, 2D.
## Other players' and bots' personal actions stay silent; gunfire, hits and blasts are still heard by everyone
## (user request, 2026-12-13). Online the server sends it and each machine plays it only for its own players.
static func personal(name: String, who: Participant, vol_db := 0.0, replicate := true) -> void:
	var m := Game.match_node
	if m == null or who == null or who.is_bot:
		return
	if replicate and m.is_online():
		if not Game.is_authority():
			return # the server sends its own copy
		m.broadcast_fx("sfx_own", [name, vol_db, who.id])
	_personal_local(name, vol_db, who.id)


static func play_personal_remote(args: Array) -> void:
	_personal_local(str(args[0]), float(args[1]), int(args[2]))


static func _personal_local(name: String, vol_db: float, owner_id: int) -> void:
	var m := Game.match_node
	if m == null or DisplayServer.get_name() == "headless" or not _is_local(owner_id):
		return
	name = _family(name)
	var list := streams_for(name)
	if list.is_empty() or _throttled(name):
		return
	setup_bus()
	var pf := profile(name)
	_play_own(m, name, list, vol_db + float(pf.db) + volume_db, float(pf.jit), float(pf.prio) + 20.0, int(pf.cap), owner_id)


## True when one of this machine's players (any split-screen view) is `owner_id`.
static func _is_local(owner_id: int) -> bool:
	var m := Game.match_node
	if owner_id < 0 or m == null:
		return false
	for v in m.views:
		if v.participant != null and v.participant.id == owner_id:
			return true
	return false


## A blast of radius r: the family by `kind` ("" = by size, "none" = silent), +3 dB per doubling of the
## radius and hearing range from power = 1.1 r^3. Right next to the local listener it muffles everything.
static func explosion(pos: Vector3, radius: float, kind := "", vol_db := 0.0, replicate := true) -> void:
	if kind == "none":
		return
	var nm := kind
	if nm == "":
		nm = "explo_grenade" if radius < 5.0 else ("explo_shell" if radius < 6.8 else "explo_bomb")
	var r := maxf(radius, 0.5)
	var pw := 1.1 * r * r * r
	var nominal := pow(float(profile(nm).power) / 1.1, 1.0 / 3.0)
	var vol := vol_db + clampf(3.0 * log(r / nominal) / log(2.0), -6.0, 6.0)
	play_at(nm, pos, vol, -1.0, -1.0, replicate, pw)
	if DisplayServer.get_name() != "headless" and Game.match_node:
		var ear := _nearest(pos)
		var near := r * 1.6
		if ear.x < INF and ear.distance_to(pos) < near:
			_concussion(clampf(1.0 - ear.distance_to(pos) / near, 0.0, 1.0) * clampf(r / 7.0, 0.3, 1.0))


## Bullet / projectile hitting the world: the surface's own impact (wood, plastic, fabric, tile, metal).
static func surface(pos: Vector3, col: Object, normal := Vector3.UP, vol_db := 0.0) -> void:
	var mat := "wood"
	if col is PhysicsProp:
		var k: String = (col as PhysicsProp).kind
		if k in ["plastic"]:
			mat = "plastic"
		elif k in ["rubber", "paper", "fabric", "cloth", "foam"]:
			mat = "fabric"
		elif k in ["glass", "ceramic", "tile", "stone"]:
			mat = "tile"
		elif k == "metal":
			mat = "metal"
	else:
		var theme := str(Lighting.current.get("theme", "bedroom"))
		if theme == "bathroom" or (theme == "kitchen" and normal.y > 0.6):
			mat = "tile"
	play_at("imp_" + mat, pos, vol_db)


## Near-miss: a bullet path passing close to a local listener (not their own shot) whizzes by.
## Local only (each machine has its own ears): called where tracers are drawn, on every peer.
static func near_miss(from: Vector3, to: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or Game.match_node == null:
		return
	for ear in listeners():
		if ear.distance_to(from) < 7.0:
			continue # our own (or a point-blank) shot
		var seg := to - from
		var t := clampf((ear - from).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		var closest := from + seg * t
		if t > 0.0 and t < 1.0 and closest.distance_to(ear) < 4.5:
			play_at("bullet_whizz", closest, 0.0, -1.0, -1.0, false)
			return


static func _occluded(m: Match, ear: Vector3, pos: Vector3) -> bool:
	if not m.is_inside_tree():
		return false
	var q := PhysicsRayQueryParameters3D.create(ear, pos, Layers.WORLD)
	var hit := m.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and (hit.position as Vector3).distance_to(pos) > 1.5


static func _play_own(m: Match, name: String, list: Array, vol: float, jit: float, prio: float, cap: int, owner_id: int) -> void:
	if not _make_room(name, prio, cap):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _pick(name, list)
	p.volume_db = vol
	p.pitch_scale = 1.0 + randf_range(-jit, jit)
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	m.fx_root.add_child(p)
	_track(p, name, prio, p.stream.get_length() / maxf(p.pitch_scale, 0.5), owner_id)
	p.play()
	if log_plays:
		_log("[sfx] %s own weapon (2D) vol %.1f dB" % [name, vol])


static func _log(line: String) -> void:
	if log_sink.is_valid():
		log_sink.call(line)
	else:
		print(line)


## Replicated sound from the server (Fx.play "sfx"): [name, pos, vol_db(, power, owner_id)].
static func play_remote(args: Array) -> void:
	var pw: float = args[3] if args.size() > 3 else -1.0
	var who: int = args[4] if args.size() > 4 else -1
	play_at(args[0], args[1], args[2], -1.0, -1.0, false, pw, who)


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
	p.stream = _pick(name, list)
	p.volume_db = vol_db + volume_db
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	if name.begins_with("vo_") and AudioServer.get_bus_index("Voice") >= 0:
		p.bus = "Voice"   # announcer: own volume slider
	p.process_mode = Node.PROCESS_MODE_ALWAYS   # menu clicks must sound while the game is paused
	tree.root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Drops the loaded streams and the SFX bus effects (called on quit, Settings._exit_tree).
static func clear_caches() -> void:
	_streams.clear()
	_last.clear()
	_last_pick.clear()
	_last_wet.clear()
	_voices.clear()
	_active = 0
	# quitting: take our effects off the SFX bus so nothing audio-side outlives the engine's leak check
	var bi := AudioServer.get_bus_index("SFX")
	if _bus_ready and bi >= 0:
		for i in range(AudioServer.get_bus_effect_count(bi) - 1, -1, -1):
			var e := AudioServer.get_bus_effect(bi, i)
			if e is AudioEffectCompressor or e is AudioEffectHardLimiter or e is AudioEffectLowPassFilter:
				AudioServer.remove_bus_effect(bi, i)
	_lp_fx = null
	_bus_ready = false
	log_sink = Callable()
