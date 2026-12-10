class_name HouseLight
extends Node
## One sun and one environment for the whole apartment, blended between the rooms' moods (Lighting.mood_of
## of each room: time of day x theme) as the viewer crosses a doorway. Also the room reverb and the rooms'
## ambience beds. Rooms keep their own local lights (fill, bounce, lamps, practicals, shafts, probe).
##
##   - every room's sun comes through its own window: its direction is the room's mood direction turned
##     with the room; the window-less hallway borrows the sun of the last windowed room (so the room you
##     just left keeps its beam when you look back) and the swing to the next room's sun happens inside
##     that room's doorway, with a short energy dip so the beam never visibly rotates at full strength;
##   - ambient, exposure, contrast, glow, background and shadow distance blend continuously;
##   - the colour grade (a 3D LUT) blends in quarter steps generated on a worker thread (no hitch);
##   - everything also eases over time (no pop on teleports or at the doorway's mid-plane).

const ZONE := 9.0            ## doorway blend: half-depth (units) on each side of the opening's mid-plane
const EASE := 7.0            ## time smoothing (1/s)
const LUT_STEPS := 4

var house: House
var sun: DirectionalLight3D
var env: Environment
var params := {}             ## room id -> blendable parameters (world sun direction)
var cur := {}
var weights := {}            ## room id -> weight of its mood in the current blend (ambience beds)
var _last_lit := ""
var _luts := {}              ## grade key -> ImageTexture3D
var _jobs := {}              ## grade key -> {task, g, imgs}
var _lut_key := ""
var _gamma := 1.0
var _snap := true
## The story's "cold" beat (StoryMood: Lumen's blue light floods in). StoryMood tweens the energy of an omni
## named "StoryCold" under the match's world root and dims "the" sun, but here the House drives the sun and
## the ambient every frame, so that alone left the rooms warm (ch.4's living room read amber with the
## curtains shut). The omni's energy is read as the cold weight: ambient, sun and the dark-room fill go blue
## with it, and while it is on the rooms' colour grades turn cool too (new LUTs, on a worker).
const COLD_FULL := 2.2       ## StoryCold energy at full strength (StoryMood "cold")
const COLD_AMB := Color(0.36, 0.5, 1.0)
const COLD_SUN := Color(0.5, 0.66, 1.0)
const COLD_FILL := Color(0.45, 0.6, 1.0)
var cold := 0.0              ## current cold weight 0..1
var _dbg := "--house_light_log" in OS.get_cmdline_user_args()   ## dev: the blend once a second
var _dbg_t := 0.0
var _cold_on := false


func setup(h: House, start_id: String) -> void:
	house = h
	name = "HouseLight"
	_gamma = Settings.gamma
	for id: String in h.recs:
		params[id] = _params_of(id)
	_last_lit = start_id if bool(params[start_id].windowed) else _first_windowed()
	var rec: Dictionary = h.recs[start_id]
	var m := Lighting.mood_of(rec.room)
	sun = Lighting.make_sun(m, rec.size)
	h.add_child(sun)
	env = Lighting.make_environment(m, rec.size)
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	h.add_child(we)
	cur = _sun_from(params[start_id]).duplicate()
	_apply(cur)
	_set_lut(start_id, start_id, 0)


func _first_windowed() -> String:
	for id: String in params:
		if bool(params[id].windowed):
			return id
	return Apartment.HUB


func _params_of(id: String) -> Dictionary:
	var rec: Dictionary = house.recs[id]
	var m := Lighting.mood_of(rec.room)
	var size: Vector3 = rec.size
	var q: int = Settings.quality
	var gi_on := q >= 2 and Settings.sdfgi and not Settings.is_mobile_renderer()
	var wide := float(m.get("glow_wide", 1.0))
	var grade := {"sat": m.sat, "curve": m.curve, "shadow_tint": m.shadow_tint, "high_tint": m.high_tint}
	if _cold_on:
		grade = {"sat": float(m.sat) * 0.8, "curve": m.curve, "shadow_tint": Color(0.74, 0.88, 1.34), "high_tint": Color(0.86, 0.95, 1.16)}
	return {
		"windowed": MapBuilder.has_window(rec.room),
		"sun_dir": ((rec.xform as Transform3D).basis * (m.sun_dir as Vector3)).normalized(),
		"sun_col": m.sun_col, "sun_e": float(m.sun_e), "sun_soft": float(m.sun_soft),
		"shadow_dist": clampf(maxf(size.x, size.z) * 1.5, 180.0, 340.0),
		"amb_col": m.amb_col, "amb_e": float(m.amb_e) * 0.8 if gi_on else float(m.amb_e) * (1.0 if q >= 1 else 1.12),
		"exposure": float(m.exposure), "agx": float(m.agx_contrast), "glow_thr": float(m.get("glow_thr", 0.95)),
		"glow3": 0.6 * lerpf(0.6, 1.0, wide), "glow4": 0.35 * wide, "glow5": 0.15 * wide,
		"bg": (m.sky_top as Color).lerp(m.sky_bottom, 0.35),
		"grade": grade,
		"reverb": m.get("reverb", [0.3, 0.7, 0.1]),
		"gi": 1.0,
		"shut_fill": float(m.get("shut_fill", SHUT_FILL)),
	}


## A room's parameters with the sun it shows: its own, or (hallway) the last windowed room's.
func _sun_from(p: Dictionary) -> Dictionary:
	if bool(p.windowed) or _last_lit == "":
		return p
	var q := p.duplicate()
	var lit: Dictionary = params[_last_lit]
	for k in ["sun_dir", "sun_col", "sun_e", "sun_soft", "shadow_dist"]:
		q[k] = lit[k]
	return q


## Where the viewer is: [room, other room, t] (t = weight of the other room, 0 outside doorways).
func blend_at(pos: Vector3) -> Array:
	var r := house.room_of(pos)
	var best := ["", 0.0]
	for d: Dictionary in house.doors:
		var other := ""
		if d.a == r:
			other = d.b
		elif d.b == r:
			other = d.a
		else:
			continue
		var n: Vector3 = d.normal if d.a == r else -(d.normal as Vector3)
		var rel := pos - (d.pos as Vector3)
		var s := rel.dot(n)
		var lat := absf(rel.dot(d.tangent))
		if lat > float(d.w) * 0.5 + 6.0 or s < -ZONE or s > ZONE:
			continue
		var t := smoothstep(-ZONE, ZONE, s)
		if t > float(best[1]):
			best = [other, t]
	return [r, best[0], best[1]]


func _process(dt: float) -> void:
	if house == null:
		return
	var pos := house.view_position()
	var b := blend_at(pos)
	var r: String = b[0]
	var o: String = b[1]
	var t: float = b[2]
	if not params.has(r):
		return
	if bool(params[r].windowed) and t < 0.5:
		_last_lit = r
	var pr := _dark(r, _sun_from(params[r]))
	var target := pr.duplicate()
	weights = {r: 1.0}
	if o != "" and t > 0.0:
		var po := _dark(o, _sun_from(params[o]))
		target = _mix(pr, po, t)
		weights = {r: 1.0 - t, o: t}
		# the sun swings only where its energy dips (mid-doorway)
		if not (pr.sun_dir as Vector3).is_equal_approx(po.sun_dir):
			var ts := smoothstep(0.3, 0.7, t)
			target.sun_dir = (pr.sun_dir as Vector3).slerp(po.sun_dir, ts)
			target.sun_e = float(target.sun_e) * (1.0 - 0.75 * sin(PI * clampf((t - 0.2) / 0.6, 0.0, 1.0)))
	_update_cold()
	if _dbg:
		_dbg_t -= dt
		if _dbg_t <= 0.0:
			_dbg_t = 1.0
			print("[hl] view %s (%s %.2f) time %s curtains %s switch %s | sun_e %.2f amb_e %.2f exp %.2f cold %.2f" % [r, o, t,
				house.time_of_day(r), Interact.get_state(r + ".curtains").get("open", "-"), Interact.get_state(r + ".light_switch").get("on", "-"),
				float(target.sun_e), float(target.amb_e), float(target.exposure), cold])
			var cn: Variant = Interact.find(r + ".curtains")
			if cn != null and is_instance_valid(cn):
				var cl: Array = (cn as Node).get("cloths")
				print("[hl]   curtains node %s in tree %s, its state %s, cloth scale %s, visible %s" % [(cn as Node).get_path(), (cn as Node).is_inside_tree(), (cn as Node).get("state"),
					(cl[0] as Node3D).transform.basis.get_scale() if not cl.is_empty() and is_instance_valid(cl[0]) else "-", (cl[0] as Node3D).is_visible_in_tree() if not cl.is_empty() and is_instance_valid(cl[0]) else "-"])
	if cold > 0.001:
		target.amb_col = (target.amb_col as Color).lerp(COLD_AMB, cold)
		target.exposure = float(target.exposure) * (1.0 - 0.12 * cold)
		target.sun_col = (target.sun_col as Color).lerp(COLD_SUN, 0.8 * cold)
	var k := 1.0 if _snap else 1.0 - exp(-dt * EASE)
	_snap = false
	cur = _mix(cur, target, k) if not cur.is_empty() else target
	_apply(cur)
	_set_lut(r, o if o != "" else r, roundi(t * LUT_STEPS))
	_poll_jobs()
	_ambience(target.reverb)


## Room darkness (the interact lane's curtains and light switch, docs/INTERACTION.md): with the curtains
## shut that room's sun is cut; shut (or no window) with its light off, the ambient, GI and exposure drop
## like room_light.gd does on the single-room maps, and a dim cool fill keeps toys readable. Applied to the
## room's parameters, so it blends through the doorway like everything else.
func _dark(id: String, p: Dictionary) -> Dictionary:
	var windowed := bool(params[id].windowed)
	var curtains_open := windowed and bool(Interact.get_state(id + ".curtains").get("open", true))
	var lamp_on := bool(Interact.get_state(id + ".light_switch").get("on", not windowed))
	var dark := not curtains_open and not lamp_on
	_dark_fill(id, dark)
	_probe_shut(id, windowed and not curtains_open)
	_shut_fill(id, windowed and not curtains_open, p, 1.0 if lamp_on else 0.7)
	if curtains_open:
		return p
	var q := p.duplicate()
	if windowed:
		q.sun_e = 0.0   # the window is covered: no sun patch, no beam in this room
	var amb := 1.0 if lamp_on else 0.7
	q.amb_e = float(q.amb_e) * amb
	q.gi = amb
	q.exposure = float(q.exposure) * lerpf(0.5, 1.0, amb)   # dark: x0.85
	return q


## The dim cool fill of a dark room (an omni on the room's render layer, like room_light.gd's IxDarkFill).
func _dark_fill(id: String, on: bool) -> void:
	var root: Node3D = house.rooms_loaded.get(id)
	if root == null:
		return
	var fill := root.get_node_or_null("HouseDarkFill") as OmniLight3D
	if on and fill == null:
		var size: Vector3 = house.recs[id].size
		fill = OmniLight3D.new()
		fill.name = "HouseDarkFill"
		fill.omni_range = maxf(size.x, size.z) * 1.1
		fill.omni_attenuation = 0.35
		fill.light_color = Color(0.62, 0.7, 1.0)
		fill.light_energy = 0.55
		fill.light_specular = 0.2
		fill.shadow_enabled = false
		fill.light_cull_mask = int(house.recs[id].bit) | House.LIGHT_MASK_EXTRA
		fill.position = Vector3(0, size.y * 0.75, 0)
		root.add_child(fill)
	if fill:
		fill.visible = on
		fill.light_color = Color(0.62, 0.7, 1.0).lerp(COLD_FILL, cold)
		fill.light_energy = 0.55 * (1.0 + 0.3 * cold)


## High (SDFGI): a room with its curtains shut. SDFGI replaces the ambient light and the probe's, the sun is
## cut and the probe hidden, so the room kept only its lamps: ch.4's living room was 75 % near black at golden
## hour and half black in the night beat, where Medium and Low (which keep their ambient) read as a dim room.
## A soft unshadowed fill in the room's ambient colour stands in for that ambient (blue in the cold beat):
## floor, furniture and the way through are visible, lamps and the fire still carry the picture.
const SHUT_FILL := 2.2       ## fill energy per unit of the room's ambient energy (mood key `shut_fill`)

func _shut_fill(id: String, shut: bool, p: Dictionary, amb: float) -> void:
	var root: Node3D = house.rooms_loaded.get(id)
	if root == null:
		return
	var fill := root.get_node_or_null("HouseShutFill") as OmniLight3D
	var on := shut and Settings.quality >= 2 and Settings.sdfgi and not Settings.is_mobile_renderer() and not Lighting.off("fill")
	if on and fill == null:
		var size: Vector3 = house.recs[id].size
		fill = OmniLight3D.new()
		fill.name = "HouseShutFill"
		fill.omni_range = maxf(size.x, size.z) * 1.3
		fill.omni_attenuation = 0.2
		fill.light_energy = 0.0
		fill.light_specular = 0.0
		fill.light_volumetric_fog_energy = 0.0
		fill.shadow_enabled = false
		fill.light_cull_mask = int(house.recs[id].bit) | House.LIGHT_MASK_EXTRA
		fill.position = Vector3(0, size.y * 0.7, 0)
		root.add_child(fill)
	if fill == null:
		return
	var target := float(p.amb_e) * amb * float(p.get("shut_fill", SHUT_FILL)) * (1.0 + 0.3 * cold) if on else 0.0
	fill.light_energy = lerpf(fill.light_energy, target, 0.12)   # (eases in as the curtains close)
	fill.light_color = (p.amb_col as Color).lerp(COLD_AMB, cold)
	fill.visible = fill.light_energy > 0.004


## A windowed room's reflection probe was captured in daylight and carries most of its sunny look: hidden
## while the curtains are shut (room_light.gd does this on single-room maps; in the house it stops early).
func _probe_shut(id: String, shut: bool) -> void:
	var root: Node3D = house.rooms_loaded.get(id)
	if root == null:
		return
	var pr: Variant = _probes.get(id)
	if pr == null or not is_instance_valid(pr) or not (pr as Node).is_inside_tree() or not root.is_ancestor_of(pr):
		pr = root.find_child("ReflectionProbe", true, false)
		_probes[id] = pr
	if pr != null and (pr as Node3D).visible == shut:
		(pr as Node3D).visible = not shut


var _probes := {}            ## room id -> its ReflectionProbe


## The story's cold beat: the weight from the StoryCold omni (see `cold`); the grades switch with it.
func _update_cold() -> void:
	var m := Game.match_node
	var n: OmniLight3D = m.world_root.get_node_or_null("StoryCold") as OmniLight3D if m and m.world_root else null
	cold = clampf(n.light_energy / COLD_FULL, 0.0, 1.0) if n else 0.0
	var on := cold > 0.05
	if on != _cold_on:
		_cold_on = on
		refresh_moods()


## Snap to the target next frame (teleports, chapter starts).
func snap() -> void:
	_snap = true


func _mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := a.duplicate()
	for k: String in a:
		var va: Variant = a[k]
		var vb: Variant = b.get(k, va)
		if va is float:
			out[k] = lerpf(va, vb, t)
		elif va is Color:
			out[k] = (va as Color).lerp(vb, t)
		elif va is Vector3:
			out[k] = (va as Vector3).slerp(vb, t) if k == "sun_dir" else (va as Vector3).lerp(vb, t)
		elif k == "reverb":
			out[k] = [lerpf(va[0], vb[0], t), lerpf(va[1], vb[1], t), lerpf(va[2], vb[2], t)]
		else:
			out[k] = vb if t >= 0.5 else va
	return out


func _apply(p: Dictionary) -> void:
	var dir: Vector3 = p.sun_dir
	if dir.length() > 0.1:
		sun.basis = Basis.looking_at(dir.normalized(), Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.FORWARD)
	sun.light_color = p.sun_col
	sun.light_energy = p.sun_e
	sun.light_angular_distance = p.sun_soft
	sun.directional_shadow_max_distance = p.shadow_dist
	env.ambient_light_color = p.amb_col
	env.ambient_light_energy = p.amb_e
	env.tonemap_exposure = p.exposure
	env.tonemap_agx_contrast = p.agx
	env.glow_hdr_threshold = p.glow_thr
	env.set("glow_levels/3", p.glow3)
	env.set("glow_levels/4", p.glow4)
	env.set("glow_levels/5", p.glow5)
	env.background_color = p.bg
	if not env.has_meta("hl_gi"):
		env.set_meta("hl_gi", env.sdfgi_energy)
		env.set_meta("hl_ssil", env.ssil_intensity)
	env.sdfgi_energy = float(env.get_meta("hl_gi")) * float(p.get("gi", 1.0))
	env.ssil_intensity = float(env.get_meta("hl_ssil")) * float(p.get("gi", 1.0))


# --- colour grade --------------------------------------------------------------------------------------

func _grade_mix(a: String, b: String, step: int) -> Dictionary:
	var ga: Dictionary = params[a].grade
	if step <= 0 or a == b:
		return ga
	var gb: Dictionary = params[b].grade
	if step >= LUT_STEPS:
		return gb
	var t := float(step) / LUT_STEPS
	return {"sat": lerpf(ga.sat, gb.sat, t), "curve": lerpf(ga.curve, gb.curve, t),
		"shadow_tint": (ga.shadow_tint as Color).lerp(gb.shadow_tint, t), "high_tint": (ga.high_tint as Color).lerp(gb.high_tint, t)}


static func _key(g: Dictionary) -> String:
	return "%.3f|%.3f|%s|%s" % [g.sat, g.curve, (g.shadow_tint as Color).to_html(), (g.high_tint as Color).to_html()]


func _set_lut(a: String, b: String, step: int) -> void:
	if Lighting.off("grade"):
		return
	var g := _grade_mix(a, b, step)
	var key := _key(g)
	if key == _lut_key:
		return
	if _luts.has(key):
		_lut_key = key
		env.adjustment_color_correction = _luts[key]
	elif _lut_key == "" or env.adjustment_color_correction == null:
		# first grade: build it now (start of the match, behind the loading card)
		_luts[key] = Lighting.lut_from_images(Lighting.grade_images(g, _gamma))
		_lut_key = key
		env.adjustment_color_correction = _luts[key]
	else:
		prepare(g)


## Starts generating a grade's LUT on a worker thread (no-op if cached or running).
func prepare(g: Dictionary) -> void:
	var key := _key(g)
	if _luts.has(key) or _jobs.has(key):
		return
	var job := {"g": g, "imgs": null, "gamma": _gamma}
	job["task"] = WorkerThreadPool.add_task(func() -> void: job.imgs = Lighting.grade_images(job.g, job.gamma), false, "house_lut")
	_jobs[key] = job


## The time of day changed (House.set_time_of_day): new target moods for every room. The sun, sky, ambient
## and exposure ease to them (EASE); the colour grade follows once its LUT is generated on a worker.
func refresh_moods() -> void:
	for id: String in house.recs:
		params[id] = _params_of(id)
	for id: String in house.rooms_loaded:
		prepare(params[id].grade)
		prepare_room(id)


## Prepares the in-between grades of a room and its neighbours (called when a room loads).
func prepare_room(id: String) -> void:
	for d: Dictionary in house.doors:
		if d.a == id or d.b == id:
			for s in range(1, LUT_STEPS):
				prepare(_grade_mix(d.a, d.b, s))


func _poll_jobs() -> void:
	for key: String in _jobs.keys():
		var job: Dictionary = _jobs[key]
		if WorkerThreadPool.is_task_completed(int(job.task)):
			WorkerThreadPool.wait_for_task_completion(int(job.task))
			_jobs.erase(key)
			if job.imgs != null:
				_luts[key] = Lighting.lut_from_images(job.imgs)


func _exit_tree() -> void:
	# children leave the tree before their parent: stop the House's room build first. Waiting outright on a
	# LUT task here could hang at 0% CPU: a queued LUT task may wait for a pool thread that the room build
	# holds, and that build waits for the main thread (its RenderingServer read-backs).
	if house and is_instance_valid(house):
		house._stop_worker(House.STOP_WAIT_MS)
	var t0 := Time.get_ticks_msec()
	for key: String in _jobs.keys():
		var task := int(_jobs[key].task)
		while not WorkerThreadPool.is_task_completed(task) and Time.get_ticks_msec() - t0 < House.STOP_WAIT_MS:
			RenderingServer.force_sync()
			OS.delay_msec(1)
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
		else:
			push_warning("HouseLight: a LUT job did not finish: detached")   # (pure image work: safe to leave)
	_jobs.clear()


# --- sound -----------------------------------------------------------------------------------------------

## Room reverb follows the blend; every loaded room's ambience bed plays at its weight.
func _ambience(rv: Array) -> void:
	var bi := AudioServer.get_bus_index(Ambience.VERB_BUS)
	if bi >= 0 and AudioServer.get_bus_effect_count(bi) > 0:
		var fx := AudioServer.get_bus_effect(bi, 0) as AudioEffectReverb
		if fx:
			fx.room_size = float(rv[0])
			fx.damping = float(rv[1])
	for id: String in house.rooms_loaded:
		var bed := (house.rooms_loaded[id] as Node).get_node_or_null("Ambience/Bed") as AudioStreamPlayer
		if bed == null:
			continue
		if not bed.has_meta("tt_db"):
			bed.set_meta("tt_db", bed.volume_db)
		var w := float(weights.get(id, 0.0))
		bed.volume_db = float(bed.get_meta("tt_db")) + linear_to_db(maxf(w, 0.001))
