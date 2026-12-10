class_name Lighting
extends RefCounted
## Room lighting and mood, built from data: room theme (MapBuilder.theme_of), window (MapBuilder.window_of),
## room size and the match's time of day. See docs/LIGHTING.md.
##
##   key      DirectionalLight3D "Sun" (sun or moon) through the north window, shadowed
##   fill     cool SpotLight3D at the window (sky light: bright near the window, falling off across the room)
##   bounce   warm OmniLight3D on the sun patch (fake first bounce: lights the ceiling and undersides)
##   lamps    ceiling lamp, night-light, practicals found in the map (TV, fireplace, fridge...), desk-lamp gain
##   air      volumetric fog volume in the beam (High) or additive shaft cards (Low/Medium) + dust motes
##   grade    AgX exposure/contrast, glow, generated 3D LUT (split toning, saturation, S-curve), vignette
##
## Moods = TIMES[time_of_day] adjusted by THEMES[theme]; a room may override any mood key with room.mood.

const TIMES := ["morning", "afternoon", "golden", "night"]
const TIME_NAMES := {"morning": "Morning", "afternoon": "Afternoon", "golden": "Golden hour", "night": "Night"}

## Time of day: the key light, sky, ambient and grade. Sun angles: el = elevation, az = sideways (deg, + = beam goes +x).
const TIME := {
	"morning": {
		"sun_el": 35.0, "sun_az": 24.0, "sun_col": Color(0.98, 0.96, 0.92), "sun_e": 4.2, "sun_soft": 0.9,
		"amb_col": Color(0.62, 0.74, 1.0), "amb_e": 0.4, "fill_col": Color(0.74, 0.85, 1.0), "fill_e": 1.5,
		"bounce_e": 1.8, "lamp_e": 0.0, "desk": 0.6, "night_light": 0.0, "stars_glow": 0.55,
		"exposure": 0.85, "agx_contrast": 1.3, "sat": 1.22, "curve": 0.22,
		"shadow_tint": Color(0.9, 0.96, 1.1), "high_tint": Color(1.02, 1.0, 0.96),
		"fog": 1.0, "shaft": 0.9, "dust": 1.0, "rays": "cards", "glow_thr": 1.3, "glow_wide": 0.35,
		"sky_top": Color(0.36, 0.63, 1.0), "sky_bottom": Color(0.86, 0.94, 1.0), "hedge": Color(0.32, 0.64, 0.3),
		"horizon": Color(1.0, 0.9, 0.78), "horizon_amt": 0.18, "cloud": Color(1.0, 1.0, 1.0), "cloud_shade": Color(0.78, 0.85, 0.96),
		"clouds": 0.8, "disc_col": Color(1.0, 0.97, 0.88), "disc_e": 3.0, "disc_size": 0.04, "disc_glow": 0.25, "sky_bright": 1.15,
		"moon": 0.0, "stars": 0.0, "audio": "day_morning",
	},
	"afternoon": {
		"sun_el": 31.0, "sun_az": 19.0, "sun_col": Color(1.0, 0.85, 0.64), "sun_e": 4.6, "sun_soft": 0.8,
		"amb_col": Color(0.58, 0.68, 1.0), "amb_e": 0.36, "fill_col": Color(0.78, 0.87, 1.0), "fill_e": 1.2,
		"bounce_e": 2.0, "lamp_e": 0.0, "desk": 0.7, "night_light": 0.0, "stars_glow": 0.55,
		"exposure": 0.82, "agx_contrast": 1.32, "sat": 1.28, "curve": 0.24,
		"shadow_tint": Color(0.88, 0.94, 1.12), "high_tint": Color(1.05, 1.0, 0.93),
		"fog": 1.0, "shaft": 1.0, "dust": 1.0, "rays": "cards", "glow_thr": 1.3, "glow_wide": 0.35,
		"sky_top": Color(0.35, 0.62, 0.98), "sky_bottom": Color(0.82, 0.92, 1.0), "hedge": Color(0.3, 0.62, 0.28),
		"horizon": Color(1.0, 0.88, 0.7), "horizon_amt": 0.1, "cloud": Color(1.0, 0.99, 0.95), "cloud_shade": Color(0.76, 0.82, 0.94),
		"clouds": 0.9, "disc_col": Color(1.0, 0.95, 0.82), "disc_e": 3.0, "disc_size": 0.04, "disc_glow": 0.2, "sky_bright": 1.15,
		"moon": 0.0, "stars": 0.0, "audio": "day",
	},
	"golden": {
		"sun_el": 14.0, "sun_az": -22.0, "sun_col": Color(1.0, 0.62, 0.32), "sun_e": 4.2, "sun_soft": 1.1,
		"amb_col": Color(0.62, 0.55, 0.78), "amb_e": 0.5, "fill_col": Color(0.95, 0.72, 0.78), "fill_e": 1.4,
		"bounce_e": 2.0, "lamp_e": 0.35, "desk": 1.0, "night_light": 0.3, "stars_glow": 0.7,
		"exposure": 1.0, "agx_contrast": 1.3, "sat": 1.16, "curve": 0.22,
		"shadow_tint": Color(0.95, 0.88, 1.12), "high_tint": Color(1.1, 0.98, 0.84),
		"fog": 1.3, "shaft": 1.25, "dust": 1.2, "rays": "fog",
		"sky_top": Color(0.42, 0.48, 0.86), "sky_bottom": Color(1.0, 0.72, 0.52), "hedge": Color(0.26, 0.42, 0.22),
		"horizon": Color(1.0, 0.56, 0.3), "horizon_amt": 0.85, "cloud": Color(1.0, 0.74, 0.5), "cloud_shade": Color(0.6, 0.45, 0.62),
		"clouds": 0.7, "disc_col": Color(1.0, 0.72, 0.38), "disc_e": 3.5, "disc_size": 0.065, "disc_glow": 0.7, "sky_bright": 1.1,
		"moon": 0.0, "stars": 0.0, "audio": "evening",
	},
	"night": {
		"sun_el": 38.0, "sun_az": -12.0, "sun_col": Color(0.55, 0.68, 1.0), "sun_e": 3.4, "sun_soft": 0.6,
		"amb_col": Color(0.3, 0.38, 0.66), "amb_e": 0.32, "fill_col": Color(0.42, 0.54, 0.95), "fill_e": 0.5,
		"bounce_e": 0.7, "lamp_e": 0.0, "desk": 2.0, "night_light": 1.0, "stars_glow": 2.6,
		"exposure": 1.3, "agx_contrast": 1.25, "sat": 1.08, "curve": 0.16,
		"shadow_tint": Color(0.86, 0.94, 1.16), "high_tint": Color(1.08, 1.0, 0.9),
		"fog": 0.8, "shaft": 0.7, "dust": 0.45, "rays": "fog",
		"sky_top": Color(0.02, 0.04, 0.12), "sky_bottom": Color(0.08, 0.12, 0.28), "hedge": Color(0.04, 0.08, 0.07),
		"horizon": Color(0.2, 0.25, 0.5), "horizon_amt": 0.4, "cloud": Color(0.32, 0.38, 0.55), "cloud_shade": Color(0.1, 0.12, 0.22),
		"clouds": 0.5, "disc_col": Color(0.95, 0.96, 0.88), "disc_e": 2.4, "disc_size": 0.05, "disc_glow": 0.3, "sky_bright": 1.0,
		"moon": 1.0, "stars": 1.0, "audio": "night",
	},
}

## Room themes: adjustments on top of the time of day (lerp towards colours, multiply energies).
const THEMES := {
	# day moods (gfx lane): the window half of the room read milky (wide shaft cards over the play mat, white
	# panelling and furniture near clipping): thinner beams, less sky fill, a touch less exposure
	"bedroom": {"bounce_col": Color(1.0, 0.78, 0.55), "probe": 0.7, "vignette": 0.2, "reverb": [0.3, 0.75, 0.10],
		"morning": {"exposure_k": 0.93, "fill_k": 0.8, "shaft_k": 0.5},
		"afternoon": {"exposure_k": 0.93, "fill_k": 0.8, "shaft_k": 0.5}},
	# kitchen / bathroom retuned by the rooms lane after play feedback ("too bright and white"): readable
	# mid values, warm and cosy, no milky beam, no glare on glazed tiles (probe and glow kept low)
	"kitchen": {"exposure_k": 0.98, "amb_k": 1.0, "amb_to": [Color(0.95, 0.9, 0.85), 0.2], "sun_to": [Color(1.0, 0.9, 0.75), 0.2],
		"fill_k": 0.95, "sat_k": 1.04, "high_to": [Color(1.04, 1.0, 0.92), 0.4], "shadow_to": [Color(0.94, 0.96, 1.06), 0.35],
		"shaft_k": 0.55, "fog_k": 0.7, "bounce_col": Color(1.0, 0.86, 0.66), "probe": 0.7, "vignette": 0.16, "reverb": [0.45, 0.35, 0.2]},
	"bathroom": {"exposure_k": 1.02, "amb_k": 1.0, "amb_to": [Color(1.0, 0.88, 0.76), 0.15], "sun_to": [Color(1.0, 0.84, 0.66), 0.25],
		"sun_e_k": 0.85, "fill_k": 0.8, "bounce_e_k": 0.75, "sat_k": 0.98, "high_to": [Color(1.06, 0.97, 0.86), 0.5],
		"shadow_to": [Color(0.96, 0.9, 1.04), 0.3], "shaft_k": 0.5, "fog_k": 0.45, "dust_k": 0.6, "glow_thr_add": 0.5,
		"bounce_col": Color(1.0, 0.8, 0.6), "probe": 0.5, "vignette": 0.22, "reverb": [0.6, 0.12, 0.34]},
	"living_room": {"sun_to": [Color(1.0, 0.7, 0.42), 0.35], "sun_el_add": -5.0, "amb_to": [Color(0.78, 0.64, 0.62), 0.25],
		"sat_k": 1.03, "high_to": [Color(1.08, 0.98, 0.86), 0.6], "lamp_add": 0.25, "bounce_col": Color(1.0, 0.7, 0.45),
		"probe": 0.7, "vignette": 0.24, "reverb": [0.55, 0.6, 0.14],
		# at night its light walls and big window read much brighter than the other rooms (interact lane,
		# ch.5 with the lamp off): weaker moonlight and ambient, a touch less exposure (still readable)
		"night": {"sun_e_k": 0.42, "amb_k": 0.62, "exposure_k": 0.8, "fill_k": 0.62, "bounce_e_k": 0.6, "shaft_k": 0.6}},
	# the apartment hallway (house lane): no window, two ceiling lamps always on, warm and a little dim
	"hallway": {"exposure_k": 1.15, "amb_k": 1.8, "amb_to": [Color(1.0, 0.86, 0.72), 0.35], "lamp_add": 1.6, "sat_k": 1.02,
		"high_to": [Color(1.06, 0.98, 0.88), 0.5], "shaft_k": 0.0, "fog_k": 0.0, "dust_k": 0.0, "bounce_col": Color(1.0, 0.8, 0.6),
		"probe": 0.5, "vignette": 0.22, "reverb": [0.35, 0.55, 0.16]},
}

const LUT_SIZE := 32

## The mood of the room being built (props built after the lighting read it, e.g. the desk lamp).
static var current := {}
static var _luts := {}
static var _shaft_shader: Shader
static var _vignette_shader: Shader
static var _off: Variant = null
static var _dev: Variant = null


## Dev knob for cost measurements: --light_off=shafts+dust+fill+bounce+lamps+grade+fog+ambience+vignette
## builds the room without those parts (see docs/LIGHTING.md, "Cost").
static func off(part: String) -> bool:
	if _off == null:
		_off = []
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--light_off="):
				_off = a.get_slice("=", 1).split("+")
	return part in (_off as Array)


## Dev knob for tuning: --mood=exposure:0.8+probe:0.4+sun_e_x:1.2 sets numeric mood keys (key_x multiplies).
static func _dev_mood() -> Dictionary:
	if _dev == null:
		_dev = {}
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--mood="):
				for kv in a.get_slice("=", 1).split("+", false):
					_dev[kv.get_slice(":", 0)] = float(kv.get_slice(":", 1))
	return _dev


## Time of day of a room: room.time_of_day, else the running match's config, else "afternoon".
static func time_of_day(room: Dictionary) -> String:
	var t := str(room.get("time_of_day", ""))
	if t == "" and Game.match_node != null:
		t = str(Game.match_node.config.get("time_of_day", ""))
	return t if t in TIMES else "afternoon"


## Sun travel direction (into the room through the north window) from elevation / sideways angle.
static func sun_direction(el_deg: float, az_deg: float) -> Vector3:
	var el := deg_to_rad(el_deg)
	var az := deg_to_rad(az_deg)
	return Vector3(sin(az) * cos(el), -sin(el), cos(az) * cos(el)).normalized()


## Merged mood dictionary for a room (theme x time of day x room.mood overrides).
static func mood_of(room: Dictionary) -> Dictionary:
	var theme := MapBuilder.theme_of(room)
	var tod := time_of_day(room)
	var m: Dictionary = (TIME[tod] as Dictionary).duplicate()
	var th: Dictionary = THEMES.get(theme, THEMES["bedroom"])
	m["theme"] = theme
	m["tod"] = tod
	m["bounce_col"] = th.get("bounce_col", Color(1.0, 0.8, 0.6))
	m["probe"] = th.get("probe", 0.7)
	m["vignette"] = th.get("vignette", 0.12)
	m["reverb"] = th.get("reverb", [0.3, 0.7, 0.1])
	m.exposure *= float(th.get("exposure_k", 1.0))
	m.amb_e *= float(th.get("amb_k", 1.0))
	m.fill_e *= float(th.get("fill_k", 1.0))
	m.sat = 1.0 + (float(m.sat) - 1.0) * float(th.get("sat_k", 1.0)) + (float(th.get("sat_k", 1.0)) - 1.0) * 0.5
	m.curve *= float(th.get("curve_k", 1.0))
	m.sun_el += float(th.get("sun_el_add", 0.0))
	m.lamp_e += float(th.get("lamp_add", 0.0))
	for k in ["sun_e", "bounce_e", "shaft", "fog", "dust"]:
		if th.has(k + "_k"):
			m[k] = float(m[k]) * float(th[k + "_k"])
	if th.has("glow_thr_add"):
		m["glow_thr"] = float(m.get("glow_thr", 0.95)) + float(th.glow_thr_add)
	for pair in [["amb_to", "amb_col"], ["sun_to", "sun_col"], ["high_to", "high_tint"], ["shadow_to", "shadow_tint"]]:
		if th.has(pair[0]):
			var a: Array = th[pair[0]]
			m[pair[1]] = (m[pair[1]] as Color).lerp(a[0], float(a[1]))
	# per-time adjustments of a theme (e.g. "night": {...}): the same *_k keys, applied on top
	var per_t: Dictionary = th.get(tod, {})
	m.exposure *= float(per_t.get("exposure_k", 1.0))
	m.amb_e *= float(per_t.get("amb_k", 1.0))
	m.fill_e *= float(per_t.get("fill_k", 1.0))
	for k in ["sun_e", "bounce_e", "shaft", "fog", "dust"]:
		if per_t.has(k + "_k"):
			m[k] = float(m[k]) * float(per_t[k + "_k"])
	var over: Dictionary = room.get("mood", {})
	for k in over:
		m[k] = over[k]
	for k: String in _dev_mood():
		if k.ends_with("_x"):
			var base := k.trim_suffix("_x")
			if m.has(base):
				m[base] = float(m[base]) * float(_dev[k])
		else:
			m[k] = float(_dev[k])
	m["sun_dir"] = sun_direction(float(m.sun_el), float(m.sun_az))
	return m


## Builds every light, the environment, the air (shafts, dust) and the practical lights of the room.
## local_only (the connected apartment, src/map/house): no Sun and no WorldEnvironment (the House owns one
## of each and blends them between rooms), and a room without a window gets no window light at all.
static func build(room: Dictionary, size: Vector3, parent: Node3D, local_only := false) -> Dictionary:
	var m := mood_of(room)
	current = m
	var q: int = Settings.quality
	var fog_on := q >= 2 and Settings.volumetric_fog and not Settings.is_mobile_renderer()
	var gi_on := q >= 2 and Settings.sdfgi and not Settings.is_mobile_renderer()
	var wnd := MapBuilder.window_of(room)
	var windowed := MapBuilder.has_window(room)
	var hd := size.z * 0.5
	var dir: Vector3 = m.sun_dir
	var beam := _beam(wnd, size, dir)
	if not local_only:
		parent.add_child(make_sun(m, size))
	_build_local(room, size, parent, m, wnd, windowed, beam, gi_on, fog_on, q, hd, local_only)
	return m


## The key light: sun / moon through the window, shadowed.
static func make_sun(m: Dictionary, size: Vector3) -> DirectionalLight3D:
	var q: int = Settings.quality
	var dir: Vector3 = m.sun_dir
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(dir, Vector3.UP)
	sun.light_color = m.sun_col
	sun.light_energy = m.sun_e
	sun.shadow_enabled = not m.has("noshadow")
	# grounding: contact shadows must stay attached at toy scale (was bias 0.05 / normal bias 1.2)
	sun.shadow_bias = 0.03 if not off("contact") else 0.05   # (--light_off=contact = the old look, for comparisons)
	sun.shadow_normal_bias = 0.7 if not off("contact") else 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = clampf(maxf(size.x, size.z) * 1.5, 180.0, 340.0)   # room-sized: denser splits
	sun.shadow_blur = 1.5
	# Forward+ leaked sunlight onto the floor near a low camera (view-dependent: the near split lost the far
	# wall / ceiling casters beyond the default 20-unit pancake). Room-sized pancake = no leak (gfx lane).
	if not Settings.is_mobile_renderer():
		sun.directional_shadow_pancake_size = 300.0
	sun.light_angular_distance = m.sun_soft
	sun.light_volumetric_fog_energy = 2.5
	# dev (--mood=sh_bias:..): shadow tuning
	for k: String in _dev_mood():
		match k:
			"sh_bias": sun.shadow_bias = float(_dev[k])
			"sh_nbias": sun.shadow_normal_bias = float(_dev[k])
			"sh_pancake": sun.directional_shadow_pancake_size = float(_dev[k])
			"sh_split1": sun.directional_shadow_split_1 = float(_dev[k])
			"sh_blur": sun.shadow_blur = float(_dev[k])
			"sh_max": sun.directional_shadow_max_distance = float(_dev[k])
			"sh_fade": sun.directional_shadow_fade_start = float(_dev[k])
	return sun


static func _build_local(room: Dictionary, size: Vector3, parent: Node3D, m: Dictionary, wnd: Dictionary, windowed: bool,
		beam: Dictionary, gi_on: bool, fog_on: bool, q: int, hd: float, local_only: bool) -> void:
	# --- fill: sky light from the window (no shadow), falling off across the room ---
	# An omni, not a spot: on the Mobile renderer every object lit by a spot compiles a second set of
	# pipeline variants (measured: +58 pipelines, +200 MB working set on Low with a room-wide spot).
	var fill := OmniLight3D.new()
	fill.name = "WindowFill"
	fill.position = Vector3(wnd.x, (wnd.sill + wnd.top) * 0.5 + 4.0, -hd + 10.0)
	fill.light_color = m.fill_col
	fill.light_energy = m.fill_e
	fill.omni_range = size.z * 1.6
	fill.omni_attenuation = 0.35
	fill.light_specular = 0.25
	fill.light_volumetric_fog_energy = 0.0
	fill.shadow_enabled = false
	if not off("fill") and windowed:
		parent.add_child(fill)
	else:
		fill.free()
	# --- bounce: warm light on the sun patch, lighting the room back up (fake first bounce) ---
	var bounce := OmniLight3D.new()
	bounce.name = "SunBounce"
	bounce.position = beam.patch + Vector3(0, 3.0, 0)
	bounce.omni_range = minf(size.x, size.z) * 0.75
	bounce.omni_attenuation = 0.45
	bounce.light_color = (m.bounce_col as Color) * (m.sun_col as Color)
	bounce.light_energy = float(m.bounce_e) * (0.45 if gi_on else 1.0)
	bounce.light_specular = 0.0
	bounce.light_volumetric_fog_energy = 0.0
	bounce.shadow_enabled = false
	if not off("bounce") and windowed:
		parent.add_child(bounce)
	else:
		bounce.free()
	# --- ceiling lamp (evening / theme) ---
	var lamp_e := float(m.lamp_e)
	if lamp_e > 0.01 and not off("lamps"):
		# room.ceiling_lamps = [[x, y, z], ...] (apartment hallway): several smaller lamps instead of one
		var spots: Array = room.get("ceiling_lamps", [room.get("ceiling_lamp")])
		for i in spots.size():
			var cl := OmniLight3D.new()
			cl.name = "CeilingLamp" if i == 0 else "CeilingLamp%d" % i
			cl.position = MapBuilder.v3(spots[i], Vector3(0, size.y - 9.0, 6.0 if m.theme == "bedroom" else 0.0))
			cl.omni_range = maxf(size.x, size.z) * 0.9 / sqrt(float(spots.size()))
			cl.omni_attenuation = 0.5
			cl.light_color = Color(1.0, 0.82, 0.6)
			cl.light_energy = lamp_e * 2.2
			cl.light_specular = 0.3
			cl.light_volumetric_fog_energy = 0.0
			parent.add_child(cl)
			# window-less room with SDFGI (the apartment hallway on High): SDFGI replaces the ambient light and
			# the probe's, and a closed box gets almost none: its walls rendered near black (60-70 % of the picture
			# under 5 % luma; Medium and Low were fine). A soft unshadowed fill stands in; it hangs under the first
			# ceiling lamp so the wall switch turns it off with the lamps.
			if i == 0 and not windowed and gi_on and not off("fill"):
				var gf := OmniLight3D.new()
				gf.name = "GIFill"
				gf.position = Vector3(0, size.y * 0.62, 0) - cl.position
				gf.omni_range = maxf(size.x, size.z) * 1.3
				gf.omni_attenuation = 0.2
				gf.light_color = (m.amb_col as Color).lerp(Color(1.0, 0.86, 0.72), 0.5)
				gf.light_energy = float(m.get("gi_fill", 1.2)) * float(m.amb_e)
				gf.light_specular = 0.0
				gf.light_volumetric_fog_energy = 0.0
				gf.shadow_enabled = false
				cl.add_child(gf)
	# ceiling glow stars: brighter at night (shared cached material, set on every build)
	Mats.emissive(Color(0.92, 1.0, 0.78), 0.55).emission_energy_multiplier = m.stars_glow
	if not off("lamps"):
		_night_light(room, size, parent, m)
	# --- environment ---
	if not local_only:
		var we := WorldEnvironment.new()
		we.environment = make_environment(m, size)
		parent.add_child(we)
	# --- the air: god rays (High: fog volume in the beam; else shaft cards), dust in the beam ---
	if windowed:
		if fog_on and str(m.get("rays", "fog")) == "fog":
			if not off("fog"):
				_fog_volume(beam, wnd, m, parent)
		elif not off("shafts"):
			_shaft_cards(beam, wnd, m, parent)
		if not off("dust"):
			_dust(beam, wnd, m, parent, q)
	# reflection probe so glossy plastic and the floor pick up the room
	var probe := ReflectionProbe.new()
	probe.name = "ReflectionProbe"
	probe.size = size + Vector3(2, 2, 2)
	probe.position = Vector3(0, size.y * 0.5, 0)
	probe.origin_offset = Vector3(0, -size.y * 0.3, 0)
	probe.box_projection = true
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT # COLOR at 0 energy turned the room black (see docs)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	# Mobile renderer (Godot 4.7.2): a probe's reflection is multiplied by 2 (REFLECTION_MULTIPLIER) and its
	# ambient is not, so reflections come out twice as strong against the room's light as on Forward+
	probe.intensity = float(m.probe) * (float(m.get("probe_mobile", 0.5)) if Settings.is_mobile_renderer() else 1.0)
	if off("probe"):
		probe.free()
	else:
		parent.add_child(probe)
	if windowed:
		_sky(parent, m, size, wnd)


## The room's environment: ambient, AgX tonemap, glow, colour grade (LUT), SSAO / SSIL / SDFGI / fog by tier.
static func make_environment(m: Dictionary, size: Vector3) -> Environment:
	var q: int = Settings.quality
	var gi_on := q >= 2 and Settings.sdfgi and not Settings.is_mobile_renderer()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = (m.sky_top as Color).lerp(m.sky_bottom, 0.35)  # above the backdrop / around the room in the editor
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = m.amb_col
	var amb_gi := float(m.amb_e) * 0.8
	var amb_nogi := float(m.amb_e) * (1.0 if q >= 1 else 1.12)
	env.ambient_light_energy = amb_gi if gi_on else amb_nogi
	env.set_meta("tt_amb_gi", amb_gi)
	env.set_meta("tt_amb_nogi", amb_nogi)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = m.exposure
	env.tonemap_agx_contrast = m.agx_contrast
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_strength = 1.0
	env.glow_bloom = 0.0   # glow only above the HDR threshold (window, lamps, sun glints): bloom on everything went milky
	# day moods: tight glow above the sky's brightness (a wide window bloom veiled half the room)
	var wide := float(m.get("glow_wide", 1.0))
	env.glow_hdr_threshold = float(m.get("glow_thr", 0.95))
	env.glow_hdr_scale = 2.0
	env.set("glow_levels/1", 0.0)
	env.set("glow_levels/2", 0.6)
	env.set("glow_levels/3", 0.6 * lerpf(0.6, 1.0, wide))
	env.set("glow_levels/4", 0.35 * wide)
	env.set("glow_levels/5", 0.15 * wide)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.0
	var grade := {"sat": m.sat, "curve": m.curve, "shadow_tint": m.shadow_tint, "high_tint": m.high_tint}
	env.set_meta("tt_grade", grade)
	if not off("grade"):
		env.adjustment_color_correction = grade_texture(grade, Settings.gamma)
	else:
		env.remove_meta("tt_grade")
	if q >= 1:
		env.ssao_enabled = true
		# toy-scale contact occlusion: tight radius, more detail, visible in sunlight too
		env.ssao_radius = 1.5
		env.ssao_intensity = 2.4
		env.ssao_power = 1.6
		env.ssao_detail = 1.4
		env.ssao_horizon = 0.1
		env.ssao_light_affect = 0.3
		if off("contact"):   # the old values, for before/after comparisons
			env.ssao_radius = 2.2
			env.ssao_intensity = 1.8
			env.ssao_power = 1.35
			env.ssao_detail = 0.7
			env.ssao_horizon = 0.06
			env.ssao_light_affect = 0.15
	var fog := {"density": 0.0, "albedo": Color(1, 1, 1), "anisotropy": 0.15, "length": maxf(size.x, size.z) * 1.6}
	env.set_meta("tt_fog", fog)
	var clear_air := str(m.get("rays", "fog")) != "fog"   # morning / afternoon: defined card beams, no fog in the air
	if clear_air:
		env.set_meta("tt_no_fog", true)
	if q >= 2:
		env.ssil_enabled = true
		env.ssil_radius = 8.0
		env.ssil_intensity = 0.9
		env.volumetric_fog_enabled = not clear_air
		env.volumetric_fog_density = fog.density
		env.volumetric_fog_albedo = fog.albedo
		env.volumetric_fog_anisotropy = fog.anisotropy
		env.volumetric_fog_length = fog.length
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
		env.volumetric_fog_gi_inject = 0.0
		env.ssr_enabled = false # tried: barely visible on the laminate, not worth the cost
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 3 # 3 cover the whole room from anywhere (cell 0.6 -> 307 units); the 4th only covered outside: -72 MB VRAM per viewport, same image (perf)
		env.sdfgi_min_cell_size = 0.6
		env.sdfgi_bounce_feedback = 0.6
		env.sdfgi_energy = 1.2
		env.sdfgi_normal_bias = 1.1
		env.sdfgi_probe_bias = 1.1
	return env


# --- window beam geometry -------------------------------------------------------------------------------

## The sun prism through the window: corners at the window (inner face) and where each corner's ray ends
## (floor, far wall or side wall), its axis and the centre of the sunlit patch.
static func _beam(wnd: Dictionary, size: Vector3, dir: Vector3) -> Dictionary:
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var x0: float = wnd.x - wnd.w * 0.5 + 1.5
	var x1: float = wnd.x + wnd.w * 0.5 - 1.5
	var y0: float = wnd.sill + 1.0
	var y1: float = wnd.top - 1.0
	var z := -hd
	var starts := [Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z)]
	var ends := []
	var patch := Vector3.ZERO
	for s: Vector3 in starts:
		var t := s.y / maxf(-dir.y, 0.05)                        # floor
		if dir.z > 0.01:
			t = minf(t, (hd - s.z) / dir.z)                       # far wall
		if dir.x > 0.01:
			t = minf(t, (hw - s.x) / dir.x)                       # side walls
		elif dir.x < -0.01:
			t = minf(t, (-hw - s.x) / dir.x)
		var e: Vector3 = s + dir * t
		ends.append(e)
		patch += e
	patch /= 4.0
	patch.y = 0.0
	patch.x = clampf(patch.x, -hw + 6.0, hw - 6.0)
	patch.z = clampf(patch.z, -hd + 6.0, hd - 6.0)
	var len := 0.0
	for i in 4:
		len = maxf(len, ((ends[i] as Vector3) - (starts[i] as Vector3)).length())
	var centre := Vector3.ZERO
	for i in 4:
		centre += ((starts[i] as Vector3) + (ends[i] as Vector3)) * 0.5
	centre /= 4.0
	return {"starts": starts, "ends": ends, "patch": patch, "dir": dir, "length": len, "centre": centre,
		"width": x1 - x0, "height": y1 - y0}


## High: a fog volume aligned with the beam; the shadowed sun lights it, the window bars cut it into shafts.
static func _fog_volume(beam: Dictionary, wnd: Dictionary, m: Dictionary, parent: Node3D) -> void:
	var fv := FogVolume.new()
	fv.name = "SunShafts"
	var dir: Vector3 = beam.dir
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	var b := Basis.looking_at(dir, up)
	var bw: float = beam.width + 10.0
	var bh: float = beam.height + 10.0
	# the upper ~60 % of the beam: shafts hang in the air and fade out before the floor where toys fight
	var len: float = float(beam.length) * 0.62
	var start: Vector3 = ((beam.starts[0] as Vector3) + (beam.starts[2] as Vector3)) * 0.5
	fv.size = Vector3(bw, bh, len + 6.0)
	fv.transform = Transform3D(b, start + dir * (len * 0.5 - 3.0))
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	var fm := FogMaterial.new()
	fm.density = 0.010 * float(m.fog)
	fm.albedo = Color(1.0, 0.98, 0.95)
	fm.edge_fade = 0.75
	fv.material = fm
	parent.add_child(fv)


## Low / Medium: additive planes inside the beam (one small unshaded shader, not loaded on High).
static func _shaft_cards(beam: Dictionary, wnd: Dictionary, m: Dictionary, parent: Node3D) -> void:
	if float(m.shaft) <= 0.0:
		return
	var s: Array = beam.starts
	var e: Array = beam.ends
	# point on the prism from cross-section (u across the window, v up) and along-beam t
	var at := func(u: float, v: float, t: float) -> Vector3:
		var a: Vector3 = (s[0] as Vector3).lerp(s[1], u).lerp((s[3] as Vector3).lerp(s[2], u), v)
		var b: Vector3 = (e[0] as Vector3).lerp(e[1], u).lerp((e[3] as Vector3).lerp(e[2], u), v)
		return a.lerp(b, t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# planes: [u0, v0, u1, v1] lines across the cross-section, extruded along the beam
	var planes := [[0.0, 0.0, 1.0, 0.0], [0.0, 1.0, 1.0, 1.0], [0.0, 0.0, 0.0, 1.0], [1.0, 0.0, 1.0, 1.0],
		[0.0, 0.3, 1.0, 0.3], [0.0, 0.7, 1.0, 0.7], [0.27, 0.0, 0.27, 1.0], [0.73, 0.0, 0.73, 1.0]]
	var steps := 6
	for p in planes:
		for i in steps:
			var t0 := float(i) / steps
			var t1 := float(i + 1) / steps
			var q := [[0.0, t0], [1.0, t0], [1.0, t1], [0.0, t1]]
			var pts := []
			for k in 4:
				var a: float = q[k][0]
				var u: float = lerpf(p[0], p[2], a)
				var v: float = lerpf(p[1], p[3], a)
				pts.append([at.call(u, v, q[k][1]), Vector2(a, q[k][1]), Vector2(u, v)])
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_uv(pts[idx][1])
				st.set_uv2(pts[idx][2])
				st.add_vertex(pts[idx][0])
	st.generate_normals()
	var mesh := st.commit()
	if _shaft_shader == null:
		_shaft_shader = load("res://src/map/light_shaft.gdshader")
	var mat := ShaderMaterial.new()
	mat.shader = _shaft_shader
	mat.set_shader_parameter("color", (m.sun_col as Color).lerp(Color(1, 1, 1), 0.15))
	# golden hour / night are tuned for the High fog volume (shaft 1.25): as cards they veiled half the room
	var card_k := 0.6 if str(m.get("rays", "fog")) == "fog" else 1.0
	mat.set_shader_parameter("intensity", 0.5 * float(m.shaft) * card_k * minf(float(m.sun_e) / 4.6, 1.3))
	mat.set_shader_parameter("mullions", Vector2(_frac_of(wnd, "mullion_x", 0.5), _frac_of(wnd, "mullion_y", 0.5)))
	var mi := MeshInstance3D.new()
	mi.name = "SunShafts"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("no_merge", true)
	parent.add_child(mi)


static func _frac_of(wnd: Dictionary, key: String, fallback: float) -> float:
	return float(wnd.get(key, fallback))


## Slow dust motes in the beam (shares the effect system's soft additive billboard: no extra shader).
static func _dust(beam: Dictionary, wnd: Dictionary, m: Dictionary, parent: Node3D, q: int) -> void:
	var amt := int([50, 80, 110][clampi(q, 0, 2)] * float(m.dust))
	if amt <= 0:
		return
	var p := GPUParticles3D.new()
	p.name = "DustMotes"
	p.amount = amt
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.fixed_fps = 30
	var dir: Vector3 = beam.dir
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	p.transform = Transform3D(Basis.looking_at(dir, up), (beam.centre as Vector3).lerp(beam.starts[0], 0.0))
	var r := maxf(float(beam.length), maxf(beam.width, beam.height)) * 0.6
	p.visibility_aabb = AABB(Vector3(-r, -r, -r), Vector3(r, r, r) * 2.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(float(beam.width) * 0.42, float(beam.height) * 0.42, float(beam.length) * 0.42)
	pm.direction = Vector3(0.3, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.35
	pm.gravity = Vector3(0, -0.03, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	pm.scale_min = 0.08
	pm.scale_max = 0.16
	var c: Color = (m.sun_col as Color).lerp(Color(1, 1, 1), 0.3) * 0.62
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(c, 0), Color(c, 0.85), Color(c, 0.85), Color(c, 0)])
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	p.draw_pass_1 = Particles._quad(true)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)


# --- practical lights -------------------------------------------------------------------------------------

## Plug-in night-light (bedroom by default, or room.night_light = [x, y, z]): a little glowing moon on
## the wall socket, warm light pooling on the floor in the evening and at night.
static func _night_light(room: Dictionary, size: Vector3, parent: Node3D, m: Dictionary) -> void:
	var has: bool = room.has("night_light") or m.theme == "bedroom"
	if not has:
		return
	var pos := MapBuilder.v3(room.get("night_light"), Vector3(-60, 9, size.z * 0.5))
	var on := float(m.night_light)
	var into := -1.0 if pos.z > 0.0 else 1.0   # facing into the room from the south (or north) wall
	var root := Node3D.new()
	root.name = "NightLight"
	root.position = pos + Vector3(0, 0, into * 0.6)
	root.rotation.y = 0.0 if into > 0.0 else PI
	parent.add_child(root)
	MeshGen.rbox(Vector3(3.4, 3.4, 1.2), 0.5, Mats.toy(Color(0.97, 0.96, 0.92), 0.4, "satin"), Vector3(0, 0, 0.1), root)
	var glow := Mats.emissive(Color(1.0, 0.8, 0.45), 2.6 if on > 0.05 else 0.35)
	var moon := PackedVector2Array()
	for k in 21:
		var t := PI * 0.5 + PI * float(k) / 20.0
		moon.append(Vector2(cos(t), sin(t)) * 2.3)
	for k in 21:
		var t := PI * 1.5 - PI * float(k) / 20.0
		moon.append(Vector2(cos(t) * 1.3 - 0.8, sin(t) * 1.9))
	var mi := MeshGen.inst(MeshGen.extrude(moon, 0.7, 0.2, "nightlight_moon"), glow, Vector3(0.4, 1.6, 0.9), root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if on > 0.05:
		var l := OmniLight3D.new()
		l.name = "NightLightGlow"
		l.position = Vector3(0, 2.0, 3.0)
		l.omni_range = 48.0
		l.omni_attenuation = 0.5
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = 3.5 * on
		l.light_specular = 0.2
		l.light_volumetric_fog_energy = 0.0
		root.add_child(l)


## Lights for the room's practical props (called after the props are built). Detected by prop type
## (tv, fireplace, fridge, lamp names...) or listed explicitly in room.lights = [{type, pos, rot}].
static func practicals(map: Dictionary, props_root: Node3D, parent: Node3D) -> void:
	var room: Dictionary = map.get("room", {})
	var m := current if not current.is_empty() else mood_of(room)
	var items: Array = []
	for e in room.get("lights", []):
		items.append({"kind": str(e.get("type", "")), "pos": MapBuilder.v3(e.get("pos")), "rot": float(e.get("rot", 0.0)), "data": e})
	if props_root:
		for body in props_root.get_children():
			var kind := practical_kind(str(body.get_meta("prop_type", body.name)))
			if kind == "":
				continue
			items.append({"kind": kind, "pos": parent.to_local((body as Node3D).global_position) if body.is_inside_tree() and parent.is_inside_tree() else (body as Node3D).position,
				"rot": rad_to_deg((body as Node3D).rotation.y), "node": body, "data": {}})
	if off("lamps"):
		return
	for it in items:
		_practical(it, m, parent)


## Prop type -> practical light kind ("" = none). Keyword match, so new props light up by name alone.
static func practical_kind(type: String) -> String:
	var t := type.to_lower()
	for k in [["fireplace", "fire"], ["hearth", "fire"], ["television", "tv"], ["tv", "tv"], ["fridge", "fridge"],
			["refrigerator", "fridge"], ["floor_lamp", "lamp"], ["table_lamp", "lamp"], ["night_light", "night"]]:
		if t.contains(k[0]):
			return k[1]
	return ""


static func _practical(it: Dictionary, m: Dictionary, parent: Node3D) -> void:
	var kind: String = it.kind
	var pos: Vector3 = it.pos
	var data: Dictionary = it.data
	var aabb := _aabb_of(it.get("node"))
	var fwd := Basis(Vector3.UP, deg_to_rad(float(it.rot))) * Vector3(0, 0, 1)
	var dark := 1.0 if m.tod == "night" else (0.7 if m.tod == "golden" else 0.45)
	var l := OmniLight3D.new()
	l.name = "Practical_" + kind
	l.shadow_enabled = false
	l.light_specular = 0.3
	l.light_volumetric_fog_energy = 0.0
	match kind:
		"tv":
			var c := aabb.get_center() if aabb.size != Vector3.ZERO else pos + Vector3(0, 20, 0)
			l.position = c + fwd * (aabb.size.length() * 0.25 + 4.0)
			l.light_color = Color(0.6, 0.75, 1.0)
			l.omni_range = 70.0
			l.omni_attenuation = 0.5
			l.light_energy = 2.0 * dark
			parent.add_child(l)
			_flicker(l, "tv")
		"fire":
			var c := aabb.get_center() if aabb.size != Vector3.ZERO else pos + Vector3(0, 8, 0)
			c.y = (aabb.position.y + aabb.size.y * 0.25) if aabb.size != Vector3.ZERO else pos.y + 6.0
			l.position = c + fwd * (aabb.size.length() * 0.2 + 3.0)
			l.light_color = Color(1.0, 0.55, 0.22)
			l.omni_range = 90.0
			l.omni_attenuation = 0.5
			l.light_energy = 3.0 * maxf(dark, 0.6)
			l.shadow_enabled = Settings.quality >= 2 and m.tod == "night"
			parent.add_child(l)
			_flicker(l, "fire")
		"fridge":
			var c := aabb.get_center() if aabb.size != Vector3.ZERO else pos + Vector3(0, 30, 0)
			l.position = c + fwd * (aabb.size.length() * 0.3 + 2.0)
			l.light_color = Color(0.85, 0.93, 1.0)
			l.omni_range = 40.0
			l.omni_attenuation = 0.6
			l.light_energy = 0.8 * dark
			parent.add_child(l)
		"lamp":
			var top := (aabb.position + Vector3(aabb.size.x * 0.5, aabb.size.y * 0.85, aabb.size.z * 0.5)) if aabb.size != Vector3.ZERO else pos + Vector3(0, 30, 0)
			l.position = top
			l.light_color = Color(1.0, 0.78, 0.5)
			l.omni_range = 80.0
			l.omni_attenuation = 0.5
			l.light_energy = 2.0 * float(m.desk)
			parent.add_child(l)
		"night":
			l.position = pos + Vector3(0, 2, 0)
			l.light_color = Color(1.0, 0.66, 0.32)
			l.omni_range = 48.0
			l.omni_attenuation = 0.5
			l.light_energy = 3.5 * float(m.night_light)
			if l.light_energy > 0.01:
				parent.add_child(l)
			else:
				l.free()
		_:
			l.free()
			return
	if data.has("color"):
		l.light_color = Color(str(data.color))
	if data.has("energy"):
		l.light_energy = float(data.energy)
	if data.has("range"):
		l.omni_range = float(data.range)


static func _aabb_of(n: Variant) -> AABB:
	if n == null or not (n is Node3D):
		return AABB()
	var out := AABB()
	var first := true
	var stack: Array = [n]
	while not stack.is_empty():
		var c: Node = stack.pop_back()
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			var mi := c as MeshInstance3D
			var xf := _xform_to(mi, n as Node3D)
			var a := xf * mi.get_aabb()
			out = a if first else out.merge(a)
			first = false
		stack.append_array(c.get_children())
	if first:
		return AABB()
	return (n as Node3D).transform * out


static func _xform_to(c: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = c
	while p and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


## Desk lamp (PropCatalog._lamp) energy gain for the current mood: dimmer by day, stronger at night.
static func lamp_gain() -> float:
	return float(current.get("desk", 1.0)) if not current.is_empty() else 1.0


## Animates a practical light (TV picture changes, fire flicker). Lives as the light's child, dies with it.
class Flicker extends Node:
	var kind := "fire"
	var base_e := 1.0
	var base_c := Color.WHITE
	var _t := 0.0
	var _next := 0.0
	var _target_c := Color.WHITE
	var _target_e := 1.0

	func _ready() -> void:
		var l := get_parent() as Light3D
		base_e = l.light_energy
		base_c = l.light_color
		_target_c = base_c
		_target_e = base_e
		_t = randf() * 10.0

	func _process(delta: float) -> void:
		var l := get_parent() as Light3D
		if l == null:
			return
		_t += delta
		if kind == "tv":
			if _t >= _next:   # a cut: new picture colour and brightness
				_next = _t + randf_range(0.4, 2.6)
				_target_c = base_c.lerp([Color(1.0, 0.8, 0.6), Color(0.5, 0.7, 1.0), Color(0.7, 1.0, 0.7), Color(1.0, 1.0, 1.0)][randi() % 4], 0.6)
				_target_e = base_e * randf_range(0.6, 1.25)
			l.light_color = l.light_color.lerp(_target_c, minf(delta * 12.0, 1.0))
			l.light_energy = lerpf(l.light_energy, _target_e * (0.96 + 0.04 * sin(_t * 31.0)), minf(delta * 12.0, 1.0))
		else:
			var f := 0.82 + 0.1 * sin(_t * 7.3) + 0.06 * sin(_t * 13.1 + 1.3) + 0.05 * sin(_t * 23.7 + 0.4)
			l.light_energy = base_e * f
			l.light_color = base_c.lerp(Color(1.0, 0.45, 0.15), 0.25 * (1.0 - f))


static func _flicker(l: Light3D, kind: String) -> void:
	var f := Flicker.new()
	f.kind = kind
	f.name = "Flicker"
	l.add_child(f)


# --- sky through the window ----------------------------------------------------------------------------------

## Sets the window backdrop for the mood (found by its shader, so the room builder stays independent).
static func _sky(parent: Node3D, m: Dictionary, size: Vector3, wnd: Dictionary) -> void:
	var mat := _find_sky(parent)
	if mat == null:
		return
	var p := {"sky_top": m.sky_top, "sky_bottom": m.sky_bottom, "hedge": m.hedge, "brightness": m.sky_bright,
		"horizon_glow": m.horizon, "horizon_amount": m.horizon_amt, "cloud_color": m.cloud, "cloud_shade": m.cloud_shade,
		"cloud_amount": m.clouds, "sun_color": m.disc_col, "sun_energy": m.disc_e, "sun_size": m.disc_size,
		"sun_glow": m.disc_glow, "moon": m.moon, "stars": m.stars}
	for k in p:
		mat.set_shader_parameter(k, p[k])
	# disc where the light comes from, seen from the middle of the room (backdrop: 560 x 300, 170 behind the wall)
	var dir: Vector3 = m.sun_dir
	var eye := Vector3(wnd.x * 0.5, 22.0, 0.0)
	var plane_z := -size.z * 0.5 - 170.0
	var t := (plane_z - eye.z) / minf(-dir.z, -0.05)
	var hit := eye - dir * t
	var centre := Vector3(wnd.x, wnd.sill + 60.0, plane_z)
	var uv := Vector2(0.5 + (hit.x - centre.x) / 560.0, 0.5 - (hit.y - centre.y) / 300.0)
	mat.set_shader_parameter("sun_uv", Vector2(clampf(uv.x, 0.08, 0.92), clampf(uv.y, 0.1, 0.72)))


static func _find_sky(n: Node) -> ShaderMaterial:
	for c in n.get_children():
		if c is MeshInstance3D:
			var sm := (c as MeshInstance3D).material_override as ShaderMaterial
			if sm and sm.shader and sm.shader.resource_path.ends_with("sky_backdrop.gdshader"):
				return sm
		var r := _find_sky(c)
		if r:
			return r
	return null


# --- colour grading ----------------------------------------------------------------------------------------------

## 3D colour LUT for a grade (split toning, saturation, S-curve) with the player's gamma baked in. Cached.
static func grade_texture(g: Dictionary, gamma := 1.0) -> ImageTexture3D:
	var key := "%s|%.3f" % [str(g), gamma]
	if _luts.has(key):
		return _luts[key]
	var tex := lut_from_images(grade_images(g, gamma))
	if _luts.size() > 16:
		_luts.clear()
	_luts[key] = tex
	return tex


static func lut_from_images(images: Array[Image]) -> ImageTexture3D:
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_RGB8, LUT_SIZE, LUT_SIZE, LUT_SIZE, false, images)
	return tex


## The LUT slices of a grade (pure computation: safe on a worker thread; the apartment blends grades).
static func grade_images(g: Dictionary, gamma := 1.0) -> Array[Image]:
	var n := LUT_SIZE
	var sat := float(g.get("sat", 1.0))
	var curve := float(g.get("curve", 0.0))
	var sh: Color = g.get("shadow_tint", Color.WHITE)
	var hi: Color = g.get("high_tint", Color.WHITE)
	var inv_g := 1.0 / maxf(gamma, 0.05)
	var images: Array[Image] = []
	for b in n:
		var data := PackedByteArray()
		data.resize(n * n * 3)
		var i := 0
		for gi in n:
			for r in n:
				var c := Vector3((r + 0.5) / n, (gi + 0.5) / n, (b + 0.5) / n)
				var l := c.x * 0.2126 + c.y * 0.7152 + c.z * 0.0722
				# split toning: tint the shadows and the highlights, keep the mids
				var ws := pow(1.0 - l, 2.0)
				var wh := pow(l, 2.0)
				c *= Vector3(lerpf(1.0, sh.r, ws), lerpf(1.0, sh.g, ws), lerpf(1.0, sh.b, ws))
				c *= Vector3(lerpf(1.0, hi.r, wh), lerpf(1.0, hi.g, wh), lerpf(1.0, hi.b, wh))
				# saturation around the luminance
				var l2 := c.x * 0.2126 + c.y * 0.7152 + c.z * 0.0722
				c = Vector3(l2, l2, l2).lerp(c, sat)
				# gentle S-curve (more punch in the mids, soft ends)
				for k in 3:
					var x := clampf(c[k], 0.0, 1.0)
					c[k] = pow(lerpf(x, x * x * (3.0 - 2.0 * x), curve), inv_g)
				data[i] = int(clampf(c.x, 0.0, 1.0) * 255.0 + 0.5)
				data[i + 1] = int(clampf(c.y, 0.0, 1.0) * 255.0 + 0.5)
				data[i + 2] = int(clampf(c.z, 0.0, 1.0) * 255.0 + 0.5)
				i += 3
		images.append(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data))
	return images


# --- vignette ------------------------------------------------------------------------------------------------------

## A subtle darkening of the picture's corners for a player view (strength from the room's mood).
static func vignette_rect() -> ColorRect:
	var s := float(current.get("vignette", 0.0))
	if s <= 0.0 or off("vignette"):
		return null
	if _vignette_shader == null:
		_vignette_shader = Shader.new()
		_vignette_shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tvec2 d = (UV - 0.5) * vec2(1.5, 1.1);\n\tfloat e = smoothstep(0.3, 1.0, length(d));\n\tCOLOR = vec4(COLOR.rgb, COLOR.a * e * e * 2.0);\n}\n"
	var r := ColorRect.new()
	r.name = "MoodVignette"
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = Color(0.04, 0.02, 0.08, s)
	var mat := ShaderMaterial.new()
	mat.shader = _vignette_shader
	r.material = mat
	return r


## Quit: drop cached LUTs and shaders (Settings._exit_tree).
static func clear_caches() -> void:
	_luts.clear()
	_shaft_shader = null
	_vignette_shader = null
	ContactShadows._film_shader = null
	current = {}
