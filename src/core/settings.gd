extends Node
## Autoload "Settings": user preferences, saved to user://settings.cfg.
## quality ("world detail"): 0 = Low ("Switch profile"), 1 = Medium, 2 = High. Graphics presets also set the
## individual render features below; anything changed by hand turns the preset into "Custom".
##
## Every option is a plain property (Settings.fov etc.) listed in KEYS with its config section. The
## settings menu (src/ui/settings_menu.gd) previews changes live through apply_live(); save_settings()
## writes them. Window changes go through apply_window(), which is skipped in test scenarios
## (--scenario=...) so tests never touch the real display: window_plan() shows what it would do.
## Tests also never write the player's file (they save to TEST_PATH).
##
## World features are applied without hooks in the world code: every WorldEnvironment, sun, Decal and
## GPUParticles3D entering the tree is adjusted here (_on_node_added), and again live on changes.

signal changed(key: String)          ## a setting changed (live preview or load); key "" = many
signal input_device_changed(pad: bool)

const PATH := "user://settings.cfg"
const TEST_PATH := "user://settings_test.cfg"   ## where test scenarios save (never the player's file)
const RESTART_EXIT_CODE := 42                    ## tools/play.ps1 relaunches the game on this exit code

## Settings that need a game restart / take effect from the next match.
const RESTART_KEYS := ["gpu_index", "rendering_driver", "rendering_method"]
const NEXT_MATCH_KEYS := ["quality", "colorblind"]
const DISPLAY_RISKY := ["window_mode", "monitor", "resolution"]

var quality := 2:
	set(v):
		quality = v
		if is_node_ready():
			apply_render_memory()
var render_scale := 1.0
var master_volume := 0.8
var music_volume := 0.6
var sfx_volume := 0.9
var mouse_sensitivity := 0.0022
var pad_look_speed := 3.4
var invert_y := false
var fullscreen := false              ## legacy (pre-window_mode configs); kept in sync with window_mode
var player_name := "Player"
## Rendering memory (perf): directional shadow atlas size in pixels, 0 = automatic from `quality`
## (4096 on Medium/High = 32 MB, 2048 on Low = 8 MB). A menu may expose it; call apply_render_memory().
var shadow_atlas_size := 0

# --- display ---
var window_mode := 0                 ## 0 windowed, 1 borderless window, 2 fullscreen (borderless), 3 exclusive fullscreen
var monitor := -1                    ## -1 = the screen the window is on
var resolution := Vector2i(1280, 720)
var vsync := 1                       ## DisplayServer.VSyncMode: 0 off, 1 on, 2 adaptive, 3 mailbox
var max_fps := 0                     ## 0 = unlimited
var upscaler := 0                    ## 0 bilinear, 1 FSR 1, 2 FSR 2
var fsr_sharpness := 0.2
var brightness := 1.0
var gamma := 1.0
var fov := 72.0
var ui_scale := 1.0
var show_fps := false
# --- graphics ---
var gfx_preset := 2                  ## 0 Low (Switch), 1 Medium, 2 High, 3 Ultra, 4 Custom
var shadow_quality := 2              ## 0 low .. 3 ultra
var sdfgi := true
var ssao := 2                        ## 0 off, 1 low, 2 medium, 3 high
var ssil := 2
var volumetric_fog := true
var glow := true
var decals := true
var particle_density := 1.0
var msaa := 1                        ## Viewport.MSAA: 0 off, 1 2x, 2 4x, 3 8x
var post_aa := 3                     ## 0 off, 1 FXAA, 2 SMAA, 3 TAA
var anisotropic := 4                 ## Viewport.AnisotropicFiltering: 0 off .. 4 16x (High preset)
var gpu_index := -1                  ## -1 = automatic (restart)
var gpu_name := ""
var rendering_driver := ""           ## "" default (Vulkan) | "vulkan" | "d3d12" (restart)
var rendering_method := ""           ## "" project default (Forward+) | "forward_plus" | "mobile" (restart)
# --- audio ---
var voice_volume := 0.9
var chatter := 0                     ## character barks (src/core/barks.gd): 0 full, 1 less, 2 off
var ambience_volume := 0.8           ## room ambience: birds, clocks, appliances (Ambience bus)
var radio_volume := 0.7              ## in-vehicle radio (Radio bus, docs/RADIO.md)
var radio_auto := true               ## the radio is on when you get into a vehicle (toggle it in the vehicle)
var radio_station := 0               ## last station listened to (0-based; remembered between vehicles and sessions)
var output_device := "Default"
var mute_unfocused := true
# --- controls ---
var deadzone := 0.18
var vibration := true
var sprint_toggle := false
var default_fps := false             ## start every life in first person
var pad_prompts := "auto"            ## auto | xbox | ps | nintendo
var bindings := {}
# --- gameplay ---
var crosshair_style := 0             ## 0 cross + dot, 1 cross, 2 dot, 3 circle, 4 chevron
var crosshair_color := 0             ## index into CROSSHAIR_COLORS
var crosshair_size := 1.0
var hud_scale := 1.0
var kill_feed := true
var hit_markers := true
var button_hints := true
# --- accessibility ---
var colorblind := 0                  ## 0 off, 1 deuteranopia/protanopia, 2 tritanopia
var screen_shake := 1.0
var reduced_flashing := false
var large_text := false
# --- language ---
var language := ""                   ## "" = system language, "en", "fr"
# --- remembered menu choices (not shown as settings) ---
var recent_servers: Array = []
var last_setup := {}
var host_port := 24680
var host_max_players := 8
var host_bots_fill := true
var server_name := ""

## key -> config section. Order = save order.
const KEYS := {
	"window_mode": "display", "monitor": "display", "resolution": "display", "vsync": "display", "max_fps": "display",
	"render_scale": "display", "upscaler": "display", "fsr_sharpness": "display", "brightness": "display", "gamma": "display",
	"fov": "display", "ui_scale": "display", "show_fps": "display",
	"gfx_preset": "graphics", "quality": "graphics", "shadow_quality": "graphics", "shadow_atlas_size": "graphics", "sdfgi": "graphics", "ssao": "graphics",
	"ssil": "graphics", "volumetric_fog": "graphics", "glow": "graphics", "decals": "graphics", "particle_density": "graphics",
	"msaa": "graphics", "post_aa": "graphics", "anisotropic": "graphics", "gpu_index": "graphics", "gpu_name": "graphics",
	"rendering_driver": "graphics", "rendering_method": "graphics",
	"master_volume": "audio", "music_volume": "audio", "sfx_volume": "audio", "voice_volume": "audio", "chatter": "audio", "ambience_volume": "audio",
	"radio_volume": "audio", "radio_auto": "audio", "radio_station": "audio", "output_device": "audio", "mute_unfocused": "audio",
	"mouse_sensitivity": "controls", "pad_look_speed": "controls", "invert_y": "controls", "deadzone": "controls",
	"vibration": "controls", "sprint_toggle": "controls", "default_fps": "controls", "pad_prompts": "controls", "bindings": "controls",
	"player_name": "gameplay", "crosshair_style": "gameplay", "crosshair_color": "gameplay", "crosshair_size": "gameplay",
	"hud_scale": "gameplay", "kill_feed": "gameplay", "hit_markers": "gameplay", "button_hints": "gameplay",
	"colorblind": "accessibility", "screen_shake": "accessibility", "reduced_flashing": "accessibility", "large_text": "accessibility",
	"language": "language",
	"recent_servers": "menu", "last_setup": "menu", "host_port": "menu", "host_max_players": "menu", "host_bots_fill": "menu",
	"server_name": "menu",
}

## Graphics presets (index = gfx_preset). Low/Medium/High reproduce the original quality levels exactly.
const PRESETS := [
	{"quality": 0, "shadow_quality": 0, "sdfgi": false, "ssao": 0, "ssil": 0, "volumetric_fog": false, "glow": true, "decals": false,
		"particle_density": 0.75, "msaa": 1, "post_aa": 1, "anisotropic": 2},
	{"quality": 1, "shadow_quality": 1, "sdfgi": false, "ssao": 2, "ssil": 0, "volumetric_fog": false, "glow": true, "decals": true,
		"particle_density": 1.0, "msaa": 1, "post_aa": 0, "anisotropic": 4},
	{"quality": 2, "shadow_quality": 2, "sdfgi": true, "ssao": 2, "ssil": 2, "volumetric_fog": true, "glow": true, "decals": true,
		"particle_density": 1.0, "msaa": 1, "post_aa": 3, "anisotropic": 4},
	{"quality": 2, "shadow_quality": 3, "sdfgi": true, "ssao": 3, "ssil": 3, "volumetric_fog": true, "glow": true, "decals": true,
		"particle_density": 1.0, "msaa": 2, "post_aa": 3, "anisotropic": 4},
]
const PRESET_KEYS := ["quality", "shadow_quality", "sdfgi", "ssao", "ssil", "volumetric_fog", "glow", "decals",
	"particle_density", "msaa", "post_aa", "anisotropic"]

const CROSSHAIR_COLORS := [Color(1, 1, 1), Color(0.45, 1.0, 0.35), Color(1.0, 0.9, 0.2), Color(0.3, 0.95, 1.0),
	Color(1.0, 0.45, 0.85), Color(1.0, 0.3, 0.25)]
const CROSSHAIR_COLOR_NAMES := ["White", "Green", "Yellow", "Cyan", "Pink", "Red"]

## Team colours for each colour-blind mode (Teams.color_of reads Teams.palette, set from here).
const TEAM_PALETTES := [
	[Color(0.30, 0.78, 0.22), Color(1.0, 0.52, 0.10)],   # default: green vs orange
	[Color(0.16, 0.55, 1.00), Color(1.0, 0.62, 0.05)],   # deuteranopia / protanopia: blue vs amber
	[Color(0.10, 0.70, 0.62), Color(0.92, 0.22, 0.42)],  # tritanopia: teal vs raspberry
]

var _defaults := {}
var save_path := PATH
var load_path := PATH
var test_mode := false
var title_seen := false              ## the press-start screen shows once per session
var last_input_pad := false          ## last input came from a gamepad (button prompts follow it)
var last_pad_device := 0
var _fps_layer: CanvasLayer
var _fps_label: Label
var _gamma_lut: ImageTexture
var _gamma_lut_value := -1.0


func _init() -> void:
	bindings = Bindings.defaults()
	for k in KEYS:
		_defaults[k] = _copy(get(k))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	test_mode = " ".join(args).contains("--scenario=")
	title_seen = test_mode   # scenarios start on the home menu (ui_menus shows the title on purpose)
	if test_mode:
		save_path = TEST_PATH   # tests read the player's file but never write it
	for a in args:
		if a.begins_with("--settings="):  # explicit settings file (tests: round-trip checks)
			load_path = a.get_slice("=", 1)
			save_path = load_path
	load_settings()
	# Switch-class export: add the custom feature tag "low_mem" to the export preset (project.godot has
	# matching .low_mem overrides: Mobile renderer, smaller atlases/buffers, 4 worker threads)
	if "--switch-profile" in args or OS.has_feature("low_mem"):
		quality = 0
		render_scale = 0.75
		_set_preset_values(0)
		gfx_preset = 0
	for a in args:
		if a.begins_with("--quality="): # testing: force a quality level (0 low, 1 medium, 2 high)
			var q := clampi(int(a.get_slice("=", 1)), 0, 2)
			_set_preset_values(q)
			gfx_preset = q
	_ensure_voice_bus()
	Ambience.ensure_buses()
	_ensure_pad_ui_actions()
	_load_translations()
	apply_locale()
	apply_audio()
	apply_window()
	apply_render_memory()
	apply_render_globals()
	apply_ui()
	apply_teams()
	if DisplayServer.get_name() != "headless":
		apply_viewport(get_viewport())
	get_tree().node_added.connect(_on_node_added)
	# see every event before any node can consume it (menus mark their input handled)
	get_tree().root.window_input.connect(_track_device)
	# perf: keep the shader variants of every scene alive across scene changes (see ShaderKeepAlive)
	get_tree().scene_changed.connect(_keep_shaders)
	get_tree().scene_changed.connect(apply_framerate) # split-screen frame cap follows the number of panes
	get_tree().process_frame.connect(_keep_shaders, CONNECT_ONE_SHOT) # first scene (no scene_changed)


func _copy(v: Variant) -> Variant:
	if v is Dictionary or v is Array:
		return v.duplicate(true)
	return v


func _keep_shaders() -> void:
	_scan_shaders.call_deferred()


func _scan_shaders() -> void:
	ShaderKeepAlive.scan(get_tree().root)


## Renderer memory per quality level (see docs/PERFORMANCE.md). The directional shadow atlas is
## global: 4096 (32 MB) on Medium/High, 2048 (8 MB) on Low/Switch; 8192 only with Ultra shadows.
func apply_render_memory() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var size := 4096 if quality >= 1 else 2048
	if shadow_quality == 0:
		size = 2048
	elif shadow_quality >= 3:
		size = 8192
	if shadow_atlas_size > 0:
		size = shadow_atlas_size   # explicit override (perf)
	RenderingServer.directional_shadow_atlas_set_size(size, true)


## Quit: release the session-wide static caches (effects, debris, sounds, procedural meshes and
## materials) while the renderer still exists; otherwise their GPU resources are reported as leaked
## RIDs at exit. Autoloads leave the tree after the scenes, before the servers shut down.
func _exit_tree() -> void:
	ShaderKeepAlive.clear()
	Fx.clear_caches()
	Debris.clear_caches()
	Corpse.clear_caches()
	Sfx.clear_caches()
	Mats._cache.clear()
	RoomMats.release()
	Mats._toy_shader = null
	MeshGen._cache.clear()
	# fonts held in static vars own glyph-atlas textures: freed after the renderer they were reported as
	# "7 RIDs of type Texture leaked" / "2 resources still in use at exit" (order-dependent, intermittent)
	MeshGen._toy_font = null
	UiTheme.release()
	GpuInfo.finish()
	_gamma_lut = null
	Hud._vignette_shader = null
	Scorch._marks.clear()
	Scorch._tex = null
	RigSkin._cache.clear()
	RigSkin._debris_mats.clear()
	Lighting.clear_caches()


# --- persistence ----------------------------------------------------------------------------------

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(load_path) != OK:
		return
	# legacy keys (first versions of the game)
	quality = cf.get_value("video", "quality", quality)
	render_scale = cf.get_value("video", "render_scale", render_scale)
	if cf.has_section_key("video", "fullscreen") and not cf.has_section_key("display", "window_mode"):
		window_mode = 2 if bool(cf.get_value("video", "fullscreen", false)) else 0
	master_volume = cf.get_value("audio", "master", master_volume)
	music_volume = cf.get_value("audio", "music", music_volume)
	sfx_volume = cf.get_value("audio", "sfx", sfx_volume)
	mouse_sensitivity = cf.get_value("input", "mouse_sensitivity", mouse_sensitivity)
	pad_look_speed = cf.get_value("input", "pad_look_speed", pad_look_speed)
	invert_y = cf.get_value("input", "invert_y", invert_y)
	player_name = cf.get_value("player", "name", player_name)
	# current keys
	for k in KEYS:
		if cf.has_section_key(KEYS[k], k):
			var v: Variant = cf.get_value(KEYS[k], k)
			var want := typeof(_defaults[k])
			if typeof(v) == want:
				set(k, v)
			elif want == TYPE_FLOAT and typeof(v) == TYPE_INT:
				set(k, float(v))
	if not cf.has_section_key("graphics", "gfx_preset"):
		_set_preset_values(clampi(quality, 0, 2))   # old config: the features follow its quality level
		gfx_preset = clampi(quality, 0, 2)
	elif gfx_preset >= 0 and gfx_preset < PRESETS.size():
		_set_preset_values(gfx_preset)   # a named preset always means its current values (tuned presets reach old configs)
	bindings = Bindings.sanitize(bindings)
	fullscreen = window_mode >= 2


func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in KEYS:
		cf.set_value(KEYS[k], k, get(k))
	fullscreen = window_mode >= 2
	var err := cf.save(save_path)
	if err != OK:
		push_warning("settings: could not save %s (%d)" % [save_path, err])


## Snapshot of every option (for Revert).
func snapshot() -> Dictionary:
	var s := {}
	for k in KEYS:
		s[k] = _copy(get(k))
	return s


func restore(s: Dictionary) -> void:
	for k in s:
		set(k, _copy(s[k]))
	apply_live("")


func default_of(key: String) -> Variant:
	return _copy(_defaults.get(key))


func reset_keys(keys: Array) -> void:
	for k in keys:
		if _defaults.has(k):
			set(k, _copy(_defaults[k]))
	apply_live("")


## Back to factory settings (tests use this for deterministic screenshots).
func reset_all() -> void:
	reset_keys(KEYS.keys())


# --- graphics presets ---------------------------------------------------------------------------------

func _set_preset_values(i: int) -> void:
	if i < 0 or i >= PRESETS.size():
		return
	var p: Dictionary = PRESETS[i]
	for k in p:
		set(k, p[k])


func apply_preset(i: int) -> void:
	gfx_preset = i
	_set_preset_values(i)
	apply_live("gfx_preset")


## Which preset the current graphics options match (4 = Custom).
func detect_preset() -> int:
	for i in PRESETS.size():
		var ok := true
		for k in PRESET_KEYS:
			if get(k) != PRESETS[i][k]:
				ok = false
				break
		if ok:
			return i
	return 4


func is_mobile_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() != "forward_plus"


# --- applying -----------------------------------------------------------------------------------------

## Apply one changed option immediately (live preview). Window options wait for apply_window().
func apply_live(key: String) -> void:
	match key:
		"master_volume", "music_volume", "sfx_volume", "voice_volume", "ambience_volume", "radio_volume", "output_device", "mute_unfocused":
			apply_audio()
		"language":
			apply_locale()
		"ui_scale", "show_fps", "large_text":
			apply_ui()
		"max_fps", "vsync":
			apply_framerate()
		"colorblind":
			apply_teams()
		"window_mode", "monitor", "resolution", "player_name", "bindings", "radio_auto", "radio_station", "chatter":
			pass
		"":
			apply_audio()
			apply_locale()
			apply_ui()
			apply_teams()
			apply_framerate()
			apply_graphics()
		_:
			apply_graphics()
	if key in PRESET_KEYS:
		gfx_preset = detect_preset()
	changed.emit(key)


func apply_graphics() -> void:
	apply_render_memory()
	apply_render_globals()
	var tree := get_tree()
	for n in tree.get_nodes_in_group("tt_env"):
		_apply_env(n as WorldEnvironment)
	for n in tree.get_nodes_in_group("tt_sun"):
		_apply_sun(n as DirectionalLight3D)
	for n in tree.get_nodes_in_group("tt_decal"):
		(n as Decal).visible = decals or n.has_meta("tt_keep")   # contact shadows stay on every tier
	for n in tree.get_nodes_in_group("tt_particles"):
		(n as GPUParticles3D).amount_ratio = particle_density
	for n in tree.get_nodes_in_group("tt_viewport"):
		apply_viewport(n as Viewport, true)
	if DisplayServer.get_name() != "headless":
		apply_viewport(get_viewport())


## Engine-wide render quality knobs (SSAO/SSIL quality, soft shadow filter, SDFGI rays).
## "Medium" = Godot's project defaults (the original look); Low/High around it.
func apply_render_globals() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ao_q := [RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH]
	RenderingServer.environment_set_ssao_quality(ao_q[clampi(ssao, 0, 3)], ssao < 3, 0.5, 2, 50.0, 300.0)
	var il_q := [RenderingServer.ENV_SSIL_QUALITY_LOW, RenderingServer.ENV_SSIL_QUALITY_LOW, RenderingServer.ENV_SSIL_QUALITY_MEDIUM, RenderingServer.ENV_SSIL_QUALITY_HIGH]
	RenderingServer.environment_set_ssil_quality(il_q[clampi(ssil, 0, 3)], ssil < 3, 0.5, 4, 50.0, 300.0)
	var soft := [RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft[clampi(shadow_quality, 0, 3)])
	RenderingServer.positional_soft_shadow_filter_set_quality(soft[clampi(shadow_quality, 0, 3)])
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_32 if shadow_quality >= 3 else RenderingServer.ENV_SDFGI_RAY_COUNT_16)


## Anti-aliasing, upscaling and texture filtering of a 3D viewport. game_view = a split-screen pane or
## the menu diorama (registered for live updates).
func apply_viewport(vp: Viewport, game_view := false) -> void:
	if vp == null:
		return
	if game_view and not vp.is_in_group("tt_viewport"):
		vp.add_to_group("tt_viewport")
	vp.msaa_3d = clampi(msaa, 0, 3) as Viewport.MSAA
	vp.screen_space_aa = (Viewport.SCREEN_SPACE_AA_FXAA if post_aa == 1 else (Viewport.SCREEN_SPACE_AA_SMAA if post_aa == 2 else Viewport.SCREEN_SPACE_AA_DISABLED))
	vp.scaling_3d_mode = scaling_mode()
	vp.scaling_3d_scale = render_scale
	vp.fsr_sharpness = fsr_sharpness
	vp.use_taa = post_aa == 3 and vp.scaling_3d_mode != Viewport.SCALING_3D_MODE_FSR2 and not is_mobile_renderer()
	vp.anisotropic_filtering_level = clampi(anisotropic, 0, 4) as Viewport.AnisotropicFiltering
	# toy-level camera: floors are seen at grazing angles from 2-5 cm. TAA already biases mips by -0.5;
	# another -0.5 keeps textures as crisp as SMAA while TAA still resolves the shimmer (tex lane, measured).
	vp.texture_mipmap_bias = -0.5 if vp.use_taa else 0.0
	vp.use_debanding = shadow_quality >= 3
	if game_view:
		vp.positional_shadow_atlas_size = 1024 if shadow_quality == 0 else (4096 if shadow_quality >= 3 else 2048)
		vp.use_occlusion_culling = WorldBatch.use_occluders() # perf: occluders built by WorldBatch


func scaling_mode() -> Viewport.Scaling3DMode:
	if upscaler == 2 and not is_mobile_renderer():
		return Viewport.SCALING_3D_MODE_FSR2
	if upscaler >= 1 and render_scale < 1.0:
		return Viewport.SCALING_3D_MODE_FSR
	return Viewport.SCALING_3D_MODE_BILINEAR


func _on_node_added(n: Node) -> void:
	if n is GPUParticles3D:
		n.add_to_group("tt_particles")
		(n as GPUParticles3D).amount_ratio = particle_density
	elif n is Decal:
		n.add_to_group("tt_decal")
		(n as Decal).visible = decals or n.has_meta("tt_keep")   # contact shadows stay on every tier
	elif n is WorldEnvironment:
		n.add_to_group("tt_env")
		_apply_env(n as WorldEnvironment)
	elif n is DirectionalLight3D:
		n.add_to_group("tt_sun")
		_apply_sun(n as DirectionalLight3D)


## The world builder sets the environment for the quality level; this applies the player's overrides on
## top (remembering the builder's values so a feature can be switched back on exactly as it was).
func _apply_env(we: WorldEnvironment) -> void:
	var env := we.environment
	if env == null:
		return
	if not env.has_meta("tt_base"):
		env.set_meta("tt_base", {"ssao": env.ssao_enabled, "ssil": env.ssil_enabled, "sdfgi": env.sdfgi_enabled,
			"fog": env.volumetric_fog_enabled, "glow": env.glow_enabled, "glow_i": env.glow_intensity,
			"ambient": env.ambient_light_energy, "bright": env.adjustment_brightness, "ccorr": env.adjustment_color_correction})
	var b: Dictionary = env.get_meta("tt_base")
	var mobile := is_mobile_renderer()
	env.ssao_enabled = ssao > 0 and not mobile
	if env.ssao_enabled and not b.ssao:   # same toy-scale values as Lighting.build
		env.ssao_radius = 1.5
		env.ssao_intensity = 2.4
		env.ssao_power = 1.6
		env.ssao_detail = 1.4
		env.ssao_light_affect = 0.3
	env.ssil_enabled = ssil > 0 and not mobile
	if env.ssil_enabled and not b.ssil:
		env.ssil_radius = 8.0
		env.ssil_intensity = 0.8
	env.sdfgi_enabled = sdfgi and not mobile
	if env.sdfgi_enabled and not b.sdfgi:
		env.sdfgi_use_occlusion = true
		env.sdfgi_cascades = 3
		env.sdfgi_min_cell_size = 0.6
		env.sdfgi_bounce_feedback = 0.6
		env.sdfgi_energy = 1.2
		env.sdfgi_normal_bias = 1.1
		env.sdfgi_probe_bias = 1.1
	# the builder brightens the ambient light when there is no GI; keep that pairing when GI is toggled
	# (Lighting stores both values for its mood: tt_amb_gi / tt_amb_nogi)
	if env.sdfgi_enabled == b.sdfgi:
		env.ambient_light_energy = b.ambient
	else:
		env.ambient_light_energy = float(env.get_meta("tt_amb_gi", 0.75)) if env.sdfgi_enabled else float(env.get_meta("tt_amb_nogi", 1.1))
	env.volumetric_fog_enabled = volumetric_fog and not mobile and not env.has_meta("tt_no_fog")   # Lighting: clear-air moods
	if env.volumetric_fog_enabled and not b.fog:
		var fg: Dictionary = env.get_meta("tt_fog", {"density": 0.0015, "albedo": Color(1.0, 0.97, 0.92), "anisotropy": 0.6, "length": 260.0})
		env.volumetric_fog_density = fg.density
		env.volumetric_fog_albedo = fg.albedo
		env.volumetric_fog_anisotropy = fg.anisotropy
		env.volumetric_fog_length = fg.length
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
	env.glow_enabled = glow
	if glow and not b.glow:
		env.glow_bloom = 0.05
		env.glow_hdr_threshold = 1.1
	env.glow_intensity = float(b.glow_i if b.glow else 0.35) * (0.55 if reduced_flashing else 1.0)
	env.adjustment_enabled = true
	env.adjustment_brightness = float(b.bright) * brightness
	if env.has_meta("tt_grade"):   # the room's colour grade (Lighting) with the gamma curve baked in
		env.adjustment_color_correction = Lighting.grade_texture(env.get_meta("tt_grade"), gamma)
	else:
		env.adjustment_color_correction = _gamma_texture() if absf(gamma - 1.0) > 0.01 else b.ccorr


func _apply_sun(sun: DirectionalLight3D) -> void:
	if not sun.has_meta("tt_base"):
		sun.set_meta("tt_base", {"shadow": sun.shadow_enabled, "blend": sun.directional_shadow_blend_splits})
	var b: Dictionary = sun.get_meta("tt_base")
	if not b.shadow:
		return
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if shadow_quality >= 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = shadow_quality >= 3 or bool(b.blend)


## 1D colour-correction LUT implementing the gamma curve (applied after tonemapping).
func _gamma_texture() -> ImageTexture:
	if _gamma_lut and is_equal_approx(_gamma_lut_value, gamma):
		return _gamma_lut
	var img := Image.create(256, 1, false, Image.FORMAT_RGB8)
	for x in 256:
		var v := pow(x / 255.0, 1.0 / gamma)
		img.set_pixel(x, 0, Color(v, v, v))
	_gamma_lut = ImageTexture.create_from_image(img)
	_gamma_lut_value = gamma
	return _gamma_lut


## What apply_window() does with the current options (tests log this instead of applying it).
func window_plan() -> Dictionary:
	var screen := monitor if monitor >= 0 and monitor < DisplayServer.get_screen_count() else DisplayServer.window_get_current_screen()
	var mode := DisplayServer.WINDOW_MODE_WINDOWED
	if window_mode == 2:
		mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	elif window_mode == 3:
		mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	var size := resolution
	var ss := DisplayServer.screen_get_size(screen)
	if ss.x > 0:
		size = Vector2i(mini(size.x, ss.x), mini(size.y, ss.y))
	return {"mode": mode, "borderless": window_mode == 1, "screen": screen, "size": size, "vsync": vsync, "max_fps": max_fps}


func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if test_mode:
		print("[settings] window plan (not applied in tests): ", window_plan())
		return
	var p := window_plan()
	var cur := DisplayServer.window_get_mode()
	if p.screen != DisplayServer.window_get_current_screen():
		if cur != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_current_screen(p.screen)
	if p.mode == DisplayServer.WINDOW_MODE_WINDOWED:
		if cur != DisplayServer.WINDOW_MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, p.borderless)
		DisplayServer.window_set_size(p.size)
		var r := DisplayServer.screen_get_usable_rect(p.screen)
		DisplayServer.window_set_position(r.position + (r.size - p.size) / 2)
	else:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		DisplayServer.window_set_mode(p.mode)
	fullscreen = window_mode >= 2
	apply_framerate()


## Frame cap actually used: on the Low ("Switch") profile, 3-4 local players share one screen and every
## pane renders the whole world, so the game holds a steady 30 fps instead of wobbling between 30 and
## 60 (the setting still wins when it is lower).
func effective_max_fps() -> int:
	var panes := Game.match_node.views.size() if Game.match_node and is_instance_valid(Game.match_node) else 1
	if quality == 0 and panes >= 3 and (max_fps == 0 or max_fps > SPLIT_FPS_CAP):
		return SPLIT_FPS_CAP
	return max_fps


const SPLIT_FPS_CAP := 30


func apply_framerate() -> void:
	if test_mode:
		if effective_max_fps() != max_fps:
			print("[settings] frame cap (not applied in tests): %d fps" % effective_max_fps())
		return
	Engine.max_fps = effective_max_fps()
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(vsync as DisplayServer.VSyncMode)


func apply_audio() -> void:
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)
	_set_bus("Voice", voice_volume)
	_set_bus(Ambience.BUS, ambience_volume)
	_set_bus("Radio", radio_volume)
	if DisplayServer.get_name() != "headless" and not test_mode:
		var want := output_device if output_device in AudioServer.get_output_device_list() else "Default"
		if AudioServer.output_device != want:
			AudioServer.output_device = want


func _set_bus(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)


## Announcer lines get their own bus (Voice volume); created at startup when the layout lacks it.
## Godot's default ui_accept / ui_cancel have no gamepad buttons: add A (south) and B (east) so every
## menu works with a controller alone.
func _ensure_pad_ui_actions() -> void:
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var has := false
		for e in InputMap.action_get_events(pair[0]):
			if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == pair[1]:
				has = true
		if not has:
			var jb := InputEventJoypadButton.new()
			jb.button_index = pair[1]
			jb.device = -1
			InputMap.action_add_event(pair[0], jb)


func _ensure_voice_bus() -> void:
	for bus in ["Voice", "Radio"]:   # Radio: the in-vehicle radio (src/core/radio.gd), its own volume slider
		if AudioServer.get_bus_index(bus) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mute_unfocused and not test_mode:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, master_volume <= 0.001)


func apply_teams() -> void:
	Teams.palette = TEAM_PALETTES[clampi(colorblind, 0, TEAM_PALETTES.size() - 1)]


## UI scale (whole interface), larger text, FPS counter.
func apply_ui() -> void:
	if DisplayServer.get_name() == "headless":
		return
	get_tree().root.content_scale_factor = clampf(ui_scale, 0.6, 2.0)
	UiTheme.set_text_scale(1.15 if large_text else 1.0)
	if show_fps and _fps_layer == null:
		_fps_layer = CanvasLayer.new()
		_fps_layer.layer = 125
		add_child(_fps_layer)
		_fps_label = Label.new()
		_fps_label.position = Vector2(8, 4)
		_fps_label.add_theme_font_size_override("font_size", 15)
		_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_fps_label.add_theme_constant_override("outline_size", 5)
		_fps_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_fps_layer.add_child(_fps_label)
	elif not show_fps and _fps_layer:
		_fps_layer.queue_free()
		_fps_layer = null
		_fps_label = null


func _process(_delta: float) -> void:
	if _fps_label:
		var fps := Engine.get_frames_per_second()
		_fps_label.text = "%d FPS  %.1f ms" % [fps, 1000.0 / maxf(fps, 1.0)]
		_fps_label.add_theme_color_override("font_color", Color(0.5, 1, 0.5) if fps >= 55 else (Color(1, 0.9, 0.3) if fps >= 30 else Color(1, 0.4, 0.35)))


# --- language -----------------------------------------------------------------------------------------

const LANGUAGES := ["", "en", "fr"]


func _load_translations() -> void:
	for loc in ["fr"]:
		var p := "res://assets/i18n/strings.%s.translation" % loc
		if ResourceLoader.exists(p):
			var t: Translation = load(p)
			if t:
				TranslationServer.add_translation(t)


func effective_language() -> String:
	if language != "":
		return language
	return "fr" if OS.get_locale_language() == "fr" else "en"


func apply_locale() -> void:
	TranslationServer.set_locale(effective_language())


# --- input devices ------------------------------------------------------------------------------------

func _track_device(event: InputEvent) -> void:
	var pad := last_input_pad
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		pad = true
		last_pad_device = event.device
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		pad = true
		last_pad_device = event.device
	elif event is InputEventKey or (event is InputEventMouseButton and (event as InputEventMouseButton).pressed):
		pad = false
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 6.0:
		pad = false
	if pad != last_input_pad:
		last_input_pad = pad
		input_device_changed.emit(pad)


## Button-prompt family for a gamepad (-1 = the last used one).
func pad_style(device := -1) -> String:
	if pad_prompts != "auto":
		return pad_prompts
	return Bindings.style_for_joy(device if device >= 0 else last_pad_device)


func binding_list(action: String, pad: bool) -> Array:
	var e: Dictionary = bindings.get(action, {})
	return e.get("pad" if pad else "kb", [])


# --- restart (GPU / renderer changes) -------------------------------------------------------------------

## Command-line arguments the launcher passes for the saved GPU / renderer choice.
func launch_args() -> PackedStringArray:
	var a := PackedStringArray()
	if gpu_index >= 0:
		a.append_array(["--gpu-index", str(gpu_index)])
	if rendering_driver != "":
		a.append_array(["--rendering-driver", rendering_driver])
	if rendering_method != "":
		a.append_array(["--rendering-method", rendering_method])
	return a


## Restart the game with the saved GPU/renderer. Under tools/play.ps1 (--launcher) the launcher relaunches
## it (keeping its RAM guard); otherwise Godot restarts itself with the new arguments.
func restart_game() -> void:
	save_settings()
	if test_mode:
		print("[settings] restart requested (skipped in tests): ", launch_args())
		return
	if "--launcher" in OS.get_cmdline_user_args():
		get_tree().quit(RESTART_EXIT_CODE)
		return
	var engine_args := PackedStringArray()
	var skip := 0
	for a in OS.get_cmdline_args():
		if skip > 0:
			skip -= 1
			continue
		if a in ["--gpu-index", "--rendering-driver", "--rendering-method"]:
			skip = 1
			continue
		engine_args.append(a)
	engine_args.append_array(launch_args())
	var user_args := OS.get_cmdline_user_args()
	if not user_args.is_empty():
		engine_args.append("--")
		engine_args.append_array(user_args)
	OS.set_restart_on_exit(true, engine_args)
	get_tree().quit()
