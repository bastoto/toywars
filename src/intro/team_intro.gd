class_name TeamIntro
extends CanvasLayer
## Pre-match team cinematic (docs/INTRO.md): before a team match (TDM, CTF, KOTH, Takeover; never story or
## free-for-all) five toys of the Green team strike a pose on a stage while the camera moves around them,
## then five Orange toys, then a VS card; the match clock and every bot wait until it ends (Match.intro_hold).
##
## Everything is local and cosmetic: the stage lives in its own World3D inside a SubViewport (no contact with
## the match world, its physics, groups or network), the toys are the real toy pawns built from the shared
## baked rigs (IntroCast), and the whole stage is freed when the VS card comes up, before the match starts.
## Any key / mouse / pad button skips to the VS card, a second press skips the card.

signal finished

const SHOT_LEN := 3.9            ## one team's lineup shot
const VS_LEN := 1.8              ## the VS card
const VS_SKIPPED := 0.9          ## what is left of the VS card after a skip
const LENGTH := SHOT_LEN * 2.0 + VS_LEN
const LINEUP := 5
const SKIP_GRACE := 0.5          ## ignore input this long (the button that started the match)
const SLOT_ORDER := [3, 1, 0, 2, 4]   ## slots left to right on stage (0 = front-centre hero)
const SLOT_Z := [0.0, 2.2, 2.2, 4.4, 4.4]  ## a team photo: the back row half hidden behind the front
const PACK := 0.8                ## slot spacing x the slot widths (< 1: neighbours overlap a little)
const VS_FONT := 120             ## the one font size of its own (its glyph cache is dropped at the end)

var match_node: Match
var t := 0.0
var done := false
var views_revealed := false
var dev_freeze := false          ## dev scenarios: hold the clock (stills)
var dev_cam := {}                ## dev scenarios: {"from": Vector3, "to": Vector3} overrides the camera

var _phase := -1
var _container: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _env: Environment
var _rim: DirectionalLight3D
var _platform: MeshInstance3D
var _platform_rim: MeshInstance3D
var _floor: MeshInstance3D
var _casts: Array = [[], []]     ## IntroCast per team
var _names: Array = [[], []]     ## display names left to right
var _extent := [20.0, 20.0]      ## lineup width per team
var _hero_h := [5.0, 5.0]
var _ui: Control
var _bars: Array[ColorRect] = []
var _title_box: Control
var _title: Label
var _sub: Label
var _underline: ColorRect
var _skip: Label
var _flash: ColorRect
var _vs: Control
var _vs_word: Label
var _vs_names: Array[Label] = []
var _vs_pics: Array[TextureRect] = []   ## each team's hero, the last frame of its lineup shot
var _vs_mode: Label
var _font_sizes0 := {}
var _mats := {}           ## font size caches that existed before the intro


## Team colour in use (colour-blind palettes included).
static func team_color(team: int) -> Color:
	return Teams.color_of(team)


func setup(m: Match, offset := 0.0) -> void:
	match_node = m
	layer = 8
	name = "TeamIntro"
	t = clampf(offset, 0.0, LENGTH)
	_font_sizes0 = _font_sizes()
	_build_view()
	_build_stage()
	var kinds: Array = []
	for td in m.info.get("toys", []):
		kinds.append(str(td.type))
	var forced: Array = m.config.get("intro_kinds", [])   # dev: exact kinds per team
	var used: Array[String] = []
	for team in 2:
		var ks: Array[String] = IntroCast.pick_kinds(kinds, LINEUP, used)
		used.append_array(ks)
		if forced.size() > team:
			ks.assign(forced[team])
		_build_lineup(team, ks)
	_build_ui()
	_layout()
	get_viewport().size_changed.connect(_layout)
	_update(0.0)


# --- build ----------------------------------------------------------------------------------------

func _build_view() -> void:
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_container)
	_vp = SubViewport.new()
	_vp.own_world_3d = true          # the stage never touches the match world
	_vp.audio_listener_enable_3d = false
	Settings.apply_viewport(_vp)
	_container.add_child(_vp)


func _build_stage() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.6, 0.72)
	_env.ambient_light_energy = 0.55
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.05
	_env.fog_enabled = true
	_env.fog_density = 0.012
	_env.fog_sky_affect = 0.0
	_env.glow_enabled = Settings.quality >= 1
	_env.glow_intensity = 0.4
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	# Settings tunes every WorldEnvironment for the room tiers (SDFGI, volumetric fog...): not this stage
	we.remove_from_group("tt_env")
	_env.sdfgi_enabled = false
	_env.ssil_enabled = false
	_env.volumetric_fog_enabled = false
	var root := Node3D.new()
	root.name = "Stage"
	_vp.add_child(root)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.25
	key.light_color = Color(1.0, 0.96, 0.9)
	key.shadow_enabled = Settings.shadow_quality > 0
	key.directional_shadow_max_distance = 70.0
	root.add_child(key)
	key.look_at_from_position(Vector3(-14, 22, -18), Vector3(0, 0, 2))
	_rim = DirectionalLight3D.new()
	_rim.light_energy = 1.6
	_rim.shadow_enabled = false
	root.add_child(_rim)
	_rim.look_at_from_position(Vector3(10, 14, 24), Vector3(0, 2, 0))
	var spot := SpotLight3D.new()
	spot.light_energy = 3.0
	spot.light_color = Color(1.0, 0.94, 0.82)
	spot.spot_range = 46.0
	spot.spot_angle = 30.0
	spot.spot_attenuation = 0.6
	spot.shadow_enabled = false
	root.add_child(spot)
	spot.look_at_from_position(Vector3(0, 30, -6), Vector3(0, 0, 2.5))
	# floor + round toy platform (toy plastic: the shader every toy already compiled)
	_floor = MeshGen.inst(_plane_mesh(), null, Vector3(0, -0.8, 0), root)
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (own meshes and materials, not the MeshGen / Mats caches: everything here is freed with the stage)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 19.0
	cyl.bottom_radius = 19.0
	cyl.height = 0.8
	cyl.radial_segments = 64
	cyl.rings = 1
	_platform = MeshGen.inst(cyl, null, Vector3(0, -0.4, 2.5), root)
	var rim := TorusMesh.new()
	rim.inner_radius = 18.75
	rim.outer_radius = 19.25
	rim.rings = 64
	rim.ring_segments = 8
	_platform_rim = MeshGen.inst(rim, null, Vector3(0, 0.0, 2.5), root)
	_platform_rim.scale = Vector3(1, 0.5, 1)
	_platform_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	body.add_child(cs)
	root.add_child(body)
	# giant toy blocks in the dark behind, for depth
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cube := BoxMesh.new()
	for i in 6:
		var s := rng.randf_range(5.0, 9.0)
		var blk := MeshGen.inst(cube, _mat(Color.from_hsv(rng.randf(), 0.45, 0.28), 0.5),
			Vector3(-34.0 + i * 13.5 + rng.randf_range(-3, 3), s * 0.5 - 0.8, 30.0 + rng.randf_range(0, 12)), root)
		blk.rotation.y = rng.randf_range(-0.6, 0.6)
		blk.scale = Vector3.ONE * s
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = 46.0
	_cam.near = 0.1
	_cam.far = 260.0
	_cam.current = true
	root.add_child(_cam)


## Toy plastic of the stage's own (Mats._toy_mat: same shader as every toy, not kept in the Mats cache).
func _mat(c: Color, rough: float) -> Material:
	var key := "%s_%.2f" % [c.to_html(), rough]
	if not _mats.has(key):
		_mats[key] = Mats._toy_mat(c, rough, "satin")
	return _mats[key]


## One-shot 2D sound for the intro: its streams are loaded here and freed with the intro (Sfx.play_ui would keep
## every one of them cached for the session).
func play_sound(sname: String, db := -10.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var paths: Array[String] = []
	for i in range(0, 9):
		var path := "res://assets/audio/sfx/%s.ogg" % sname if i == 0 else "res://assets/audio/sfx/%s_%d.ogg" % [sname, i]
		if ResourceLoader.exists(path):
			paths.append(path)
	if paths.is_empty():
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(paths[randi() % paths.size()])
	p.volume_db = db + Sfx.volume_db
	var bus := "Voice" if sname.begins_with("vo_") else "SFX"
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else "Master"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


static func _plane_mesh() -> PlaneMesh:
	var p := PlaneMesh.new()
	p.size = Vector2(320, 320)
	return p


func _build_lineup(team: int, kinds: Array[String]) -> void:
	var stage := _vp.get_node("Stage") as Node3D
	var col := team_color(team)
	# x of each slot from the slot widths, the hero (slot 0) centred
	var widths: Array[float] = []
	for i in LINEUP:
		widths.append(float(IntroCast.spec_of(kinds[i]).get("width", 5.0)))
	var xs: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	xs[1] = -(widths[0] + widths[1]) * 0.5 * PACK
	xs[2] = (widths[0] + widths[2]) * 0.5 * PACK
	xs[3] = xs[1] - (widths[1] + widths[3]) * 0.5 * PACK
	xs[4] = xs[2] + (widths[2] + widths[4]) * 0.5 * PACK
	_extent[team] = xs[4] - xs[3] + widths[3] * 0.5 + widths[4] * 0.5
	var face_to := Vector3(0, 0, -30)
	var names: Array[String] = []
	var rank := 0
	for slot: int in SLOT_ORDER:
		var pos := Vector3(xs[slot], 0.05, SLOT_Z[slot])
		var d := face_to - pos
		var turn := float(IntroCast.spec_of(kinds[slot]).get("turn", 0.0)) * (-1.0 if pos.x < 0.0 else 1.0)
		var xf := Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z) + turn), pos)
		var c := IntroCast.spawn(kinds[slot], team, col, stage, xf)
		if c == null:
			continue
		c.cue = 0.25 + rank * 0.17
		c.sound = play_sound
		c.front = slot <= 1
		c.pawn.visible = false
		_casts[team].append(c)
		names.append(tr(ToyRegistry.NAMES.get(kinds[slot], kinds[slot])))
		if slot == 0:
			_hero_h[team] = maxf(c.pawn.anim_size * 0.85, 3.5)   # ~ the toy's height
		rank += 1
	names.reverse()   # (the camera looks down +Z: world -X is screen right) names read left to right on screen
	_names[team] = names


func _build_ui() -> void:
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	for i in 2:
		var b := ColorRect.new()
		b.color = Color(0.02, 0.015, 0.04)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(b)
		_bars.append(b)
	_title_box = Control.new()
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_title_box)
	# font sizes: the HUD's own size/outline pairs (each new pair keeps a glyph cache of ~0.7 MB for the whole
	# session: 13 new pairs were +9 MB static on Low), scaled up; only the big VS word has its own, dropped after
	_title = UiTheme.label(46, HORIZONTAL_ALIGNMENT_LEFT, 10)
	_title.scale = Vector2.ONE * 1.35
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_box.add_child(_title)
	_underline = ColorRect.new()
	_underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.add_child(_underline)
	_sub = UiTheme.label(22, HORIZONTAL_ALIGNMENT_LEFT, 5)
	_sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_box.add_child(_sub)
	_skip = UiTheme.label(17, HORIZONTAL_ALIGNMENT_RIGHT, 4)
	_skip.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_skip.text = tr("Press any button to skip")
	_skip.add_theme_color_override("font_color", UiTheme.DIM)
	_ui.add_child(_skip)
	# VS card: both team halves, names, VS, the mode
	_vs = Control.new()
	_vs.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vs.visible = false
	_ui.add_child(_vs)
	for team in 2:
		var half := ColorRect.new()
		half.color = team_color(team).darkened(0.5)
		half.anchor_left = 0.5 * team
		half.anchor_right = 0.5 * team + 0.5
		half.anchor_bottom = 1.0
		half.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vs.add_child(half)
		var pic := TextureRect.new()
		pic.anchor_left = 0.5 * team
		pic.anchor_right = 0.5 * team + 0.5
		pic.anchor_bottom = 1.0
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vs.add_child(pic)
		_vs_pics.append(pic)
		var band := ColorRect.new()   # the name band across the hero's feet
		band.color = Color(team_color(team).darkened(0.7), 0.8)
		band.anchor_left = 0.5 * team
		band.anchor_right = 0.5 * team + 0.5
		band.anchor_top = 0.7
		band.anchor_bottom = 1.0
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vs.add_child(band)
		var stripe := ColorRect.new()
		stripe.color = team_color(team)
		stripe.anchor_left = 0.5 * team
		stripe.anchor_right = 0.5 * team + 0.5
		stripe.anchor_top = 0.69
		stripe.anchor_bottom = 0.705
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vs.add_child(stripe)
		var n := UiTheme.label(46, HORIZONTAL_ALIGNMENT_CENTER, 10)
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		n.text = tr(Teams.name_of(team)).to_upper()
		n.add_theme_color_override("font_color", team_color(team).lightened(0.25))
		n.anchor_left = 0.5 * team
		n.anchor_right = 0.5 * team + 0.5
		n.anchor_top = 0.71
		n.anchor_bottom = 0.86
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_vs.add_child(n)
		_vs_names.append(n)
	_vs_word = UiTheme.label(VS_FONT, HORIZONTAL_ALIGNMENT_CENTER, 16)
	_vs_word.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_vs_word.text = tr("VS")
	_vs_word.add_theme_color_override("font_color", UiTheme.YELLOW)
	_vs_word.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vs_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vs.add_child(_vs_word)
	_vs_mode = UiTheme.label(30, HORIZONTAL_ALIGNMENT_CENTER, 6)
	_vs_mode.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_vs_mode.text = tr(match_node.mode.mode_name).to_upper()
	_vs_mode.anchor_top = 0.87
	_vs_mode.anchor_bottom = 0.96
	_vs_mode.anchor_right = 1.0
	_vs.add_child(_vs_mode)
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_flash)


## Render the stage at physical pixels (like PlayerView) and place the UI.
func _layout() -> void:
	if _container and is_instance_valid(_container):
		var k := maxf(get_viewport().get_final_transform().get_scale().x, 0.25)
		_container.scale = Vector2.ONE / k
		_container.position = Vector2.ZERO
		_container.size = (get_viewport().get_visible_rect().size * k).floor()


# --- run ------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if done:
		return
	var dt := minf(delta, 0.1)   # (the first frame after the room build is long)
	if not dev_freeze:
		t += dt
	if t >= LENGTH:
		_finish()
		return
	_update(dt)


func _update(dt: float) -> void:
	var ph := 0 if t < SHOT_LEN else (1 if t < SHOT_LEN * 2.0 else 2)
	if ph != _phase:
		if _phase >= 0 and _phase < 2:
			_capture_hero(_phase)   # the shot's last frame (its hero close-up) for the VS card
		_enter(ph)
	var size := _ui.size if _ui else Vector2(1280, 720)
	if ph < 2:
		var lt := t - SHOT_LEN * ph
		_camera(ph, lt / SHOT_LEN)
		for c: IntroCast in _casts[ph]:
			c.tick(dt, lt, _cam.global_position)
		# letterbox in, title slides in, everything eases out at the cut
		var bar_h := size.y * 0.1 * AnimMath.smooth01(clampf(t / 0.45, 0.0, 1.0))
		_bars[0].position = Vector2.ZERO
		_bars[0].size = Vector2(size.x, bar_h)
		_bars[1].position = Vector2(0, size.y - bar_h)
		_bars[1].size = Vector2(size.x, bar_h)
		var tin := AnimMath.back_out(clampf((lt - 0.35) / 0.45, 0.0, 1.0))
		var tout := AnimMath.smooth01(clampf((lt - (SHOT_LEN - 0.3)) / 0.3, 0.0, 1.0))
		_title_box.position = Vector2(lerpf(-size.x * 0.6, size.x * 0.05, tin) - tout * size.x * 0.6, size.y * 0.66)
		_skip.position = Vector2(size.x - 520.0, size.y - bar_h * 0.5 - 14.0)
		_skip.size = Vector2(500, 28)
		_skip.modulate.a = clampf((t - SKIP_GRACE) / 0.4, 0.0, 1.0) * 0.85
		if ph == 0:
			_flash.color = Color(0, 0, 0, maxf(0.0, 1.0 - t / 0.4))   # fade in from black
		else:
			_flash.color = Color(1, 1, 1, maxf(0.0, 0.45 - lt * 3.0) * (0.4 if Settings.reduced_flashing else 1.0))   # the cut
	else:
		var vt := t - SHOT_LEN * 2.0
		var k := AnimMath.back_out(clampf(vt / 0.35, 0.0, 1.0))
		for team in 2:
			var off := (-1.0 if team == 0 else 1.0) * (1.0 - k) * size.x * 0.5   # slide in from its side
			_vs_names[team].offset_left = off
			_vs_names[team].offset_right = off
			_vs_names[team].pivot_offset = _vs_names[team].size * 0.5
			_vs_names[team].scale = Vector2.ONE * 1.2
		var pop := AnimMath.back_out(clampf((vt - 0.15) / 0.3, 0.0, 1.0), 2.6)
		_vs_word.pivot_offset = _vs_word.size * 0.5
		_vs_word.scale = Vector2.ONE * maxf(pop, 0.01)
		_vs_mode.modulate.a = clampf((vt - 0.35) / 0.3, 0.0, 1.0)
		_flash.color = Color(1, 1, 1, maxf(0.0, 0.7 - vt * 3.5) * (0.4 if Settings.reduced_flashing else 1.0))


func _enter(ph: int) -> void:
	_phase = ph
	if ph < 2:
		var col := team_color(ph)
		_env.background_color = col.darkened(0.74)
		_env.fog_light_color = col.darkened(0.72)
		_env.ambient_light_color = Color(0.62, 0.6, 0.72).lerp(col, 0.18)
		_rim.light_color = col.lightened(0.2)
		_floor.material_override = _mat(col.darkened(0.84), 0.75)
		_platform.material_override = _mat(col.darkened(0.62), 0.55)
		_platform_rim.material_override = _mat(col, 0.4)
		for team in 2:
			for c: IntroCast in _casts[team]:
				c.pawn.visible = team == ph
		_title.text = tr(Teams.name_of(ph)).to_upper()
		_title.add_theme_color_override("font_color", col.lightened(0.2))
		_sub.text = "  ·  ".join(_names[ph])
		_title.position = Vector2.ZERO
		_title.size = Vector2(900, 80)
		_underline.color = col
		_underline.position = Vector2(4, 84)
		_underline.size = Vector2(420, 6)
		_sub.position = Vector2(4, 96)
		_sub.size = Vector2(1100, 30)
		play_sound("whoosh", -6.0)
		if ph == 1:
			play_sound("possess", -12.0)
	else:
		_enter_vs()


## Keeps the centre of the stage's last rendered frame (the hero, framed in the middle) as the team's VS
## picture: one GPU read-back per shot, a half-screen texture freed with the intro. A team never shown (skipped)
## keeps the plain team colour.
func _capture_hero(team: int) -> void:
	if _vp == null or not is_instance_valid(_vp) or DisplayServer.get_name() == "headless":
		return
	var img := _vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	var w := img.get_width()
	var h := img.get_height()
	var crop := img.get_region(Rect2i(w / 4, 0, w / 2, h))
	_vs_pics[team].texture = ImageTexture.create_from_image(crop)


## The card covers the screen: the stage (toys, lights, its world) is freed and the match views are created
## underneath, so they are drawn and warm when the card fades out.
func _enter_vs() -> void:
	_free_stage()
	for b in _bars:
		b.visible = false
	_title_box.visible = false
	_vs.visible = true
	play_sound("slam", -10.0)
	play_sound("vo_ready", -3.0)
	_reveal_views()


func _reveal_views() -> void:
	if views_revealed:
		return
	views_revealed = true
	if match_node and is_instance_valid(match_node):
		match_node.intro_reveal_views()


func _free_stage() -> void:
	for team in 2:
		for c: IntroCast in _casts[team]:
			c.free_actor()
		_casts[team].clear()
	if _container and is_instance_valid(_container):
		_container.queue_free()
	_container = null
	_vp = null
	_cam = null
	_mats.clear()


func _camera(team: int, u: float) -> void:
	if not dev_cam.is_empty():
		_cam.look_at_from_position(dev_cam.from, dev_cam.to)
		return
	var e := AnimMath.smooth01(clampf(u, 0.0, 1.0))
	var dir := -1.0 if team == 0 else 1.0
	var aspect := 16.0 / 9.0
	if _ui and _ui.size.y > 0.0:
		aspect = _ui.size.x / _ui.size.y
	# team photo framing: the lineup's width fills the frame, the camera a little above the heads looking down
	# (floor under the feet, little room above), then a push-in to the hero from the knees up
	var hh: float = _hero_h[team]
	var fov := lerpf(40.0, 34.0, e)
	var half_w := tan(deg_to_rad(40.0) * 0.5) * aspect
	var r_wide := maxf((float(_extent[team]) * 0.5 + 1.2) / half_w + 2.2, 14.0)
	var r_close := maxf(hh * 2.35, 10.0)
	var a := lerpf(0.5 * dir, -0.12 * dir, e)
	var r := lerpf(r_wide, r_close, e)
	var h := lerpf(hh * 0.95, hh * 0.78, e)
	var pos := Vector3(sin(a) * r, h, -cos(a) * r)
	pos += Vector3(sin(t * 1.3) * 0.12, sin(t * 1.9) * 0.08, 0.0)   # a little hand-held drift
	var look := Vector3(0.0, lerpf(hh * 0.42, hh * 0.7, e), lerpf(2.2, 0.0, e))
	_cam.fov = fov
	_cam.look_at_from_position(pos, look)


func _input(event: InputEvent) -> void:
	if done or t < SKIP_GRACE:
		return
	var pressed := false
	if event is InputEventKey:
		pressed = (event as InputEventKey).pressed and not (event as InputEventKey).echo
	elif event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventJoypadButton:
		pressed = (event as InputEventJoypadButton).pressed
	if pressed:
		get_viewport().set_input_as_handled()
		skip()


## First press: to the VS card. On the card: straight to the fight.
func skip() -> void:
	if done:
		return
	if t < SHOT_LEN * 2.0:
		t = LENGTH - VS_SKIPPED
		_update(0.0)
		play_sound("ui_select", -8.0)
	else:
		_finish()


## The server started the match (online clients) or the dev scenario wants out.
func finish_now() -> void:
	_finish()


func _finish() -> void:
	if done:
		return
	done = true
	_free_stage()
	_reveal_views()
	finished.emit()
	var tw := create_tween()
	tw.tween_property(_ui, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func() -> void:
		_ui.visible = false
		_drop_font_sizes()
		queue_free())


func _exit_tree() -> void:
	_free_stage()
	_drop_font_sizes()


## {"cache:size": true} for the display font's glyph caches.
static func _font_sizes() -> Dictionary:
	var out := {}
	var f := UiTheme.font() as FontFile
	if f == null:
		return out
	for c in f.get_cache_count():
		for sz: Vector2i in f.get_size_cache_list(c):
			out["%d:%s" % [c, sz]] = true
	return out


## Drops the big VS word's glyph cache (static memory kept all session otherwise). Only new caches at least
## that big go (the HUD's are smaller; one that is dropped by mistake is simply rasterised again).
func _drop_font_sizes() -> void:
	var f := UiTheme.font() as FontFile
	if f == null or _font_sizes0.is_empty():
		return
	for c in f.get_cache_count():
		for sz: Vector2i in f.get_size_cache_list(c):
			if sz.x >= VS_FONT * 0.8 and not _font_sizes0.has("%d:%s" % [c, sz]):
				f.remove_size_cache(c, sz)
	_font_sizes0 = {}
