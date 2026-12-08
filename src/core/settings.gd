extends Node
## Autoload "Settings": user preferences, saved to user://settings.cfg.
## quality: 0 = Low ("Switch profile"), 1 = Medium, 2 = High.

const PATH := "user://settings.cfg"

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
var fullscreen := false
var player_name := "Player"
## Rendering memory (perf): directional shadow atlas size in pixels, 0 = automatic from `quality`
## (4096 on Medium/High = 32 MB, 2048 on Low = 8 MB). A menu may expose it; call apply_render_memory().
var shadow_atlas_size := 0


func _ready() -> void:
	load_settings()
	# Switch-class export: add the custom feature tag "low_mem" to the export preset (project.godot has
	# matching .low_mem overrides: Mobile renderer, smaller atlases/buffers, 4 worker threads)
	if "--switch-profile" in OS.get_cmdline_user_args() or OS.has_feature("low_mem"):
		quality = 0
		render_scale = 0.75
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--quality="): # testing: force a quality level (0 low, 1 medium, 2 high)
			quality = clampi(int(a.get_slice("=", 1)), 0, 2)
	apply_audio()
	apply_window()
	apply_render_memory()
	# perf: keep the shader variants of every scene alive across scene changes (see ShaderKeepAlive)
	get_tree().scene_changed.connect(_keep_shaders)
	get_tree().process_frame.connect(_keep_shaders, CONNECT_ONE_SHOT) # first scene (no scene_changed)


func _keep_shaders() -> void:
	_scan_shaders.call_deferred()


func _scan_shaders() -> void:
	ShaderKeepAlive.scan(get_tree().root)


## Renderer memory per quality level (see docs/PERFORMANCE.md). The directional shadow atlas is
## global: 4096 (32 MB) on Medium/High, 2048 (8 MB) on Low/Switch.
func apply_render_memory() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var size := shadow_atlas_size if shadow_atlas_size > 0 else (4096 if quality >= 1 else 2048)
	RenderingServer.directional_shadow_atlas_set_size(size, true)


## Quit: release the session-wide static caches (effects, debris, sounds, procedural meshes and
## materials) while the renderer still exists; otherwise their GPU resources are reported as leaked
## RIDs at exit. Autoloads leave the tree after the scenes, before the servers shut down.
func _exit_tree() -> void:
	ShaderKeepAlive.clear()
	Fx.clear_caches()
	Debris.clear_caches()
	Sfx.clear_caches()
	Mats._cache.clear()
	Mats._toy_shader = null
	MeshGen._cache.clear()
	# fonts held in static vars own glyph-atlas textures: freed after the renderer they were reported as
	# "7 RIDs of type Texture leaked" / "2 resources still in use at exit" (order-dependent, intermittent)
	MeshGen._toy_font = null
	UiTheme._font = null
	UiTheme._tried = false
	Hud._vignette_shader = null
	Scorch._marks.clear()
	Scorch._tex = null
	RigSkin._cache.clear()


func apply_window() -> void:
	if DisplayServer.get_name() == "headless" or " ".join(OS.get_cmdline_user_args()).contains("--scenario="):
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	quality = cf.get_value("video", "quality", quality)
	render_scale = cf.get_value("video", "render_scale", render_scale)
	fullscreen = cf.get_value("video", "fullscreen", fullscreen)
	master_volume = cf.get_value("audio", "master", master_volume)
	music_volume = cf.get_value("audio", "music", music_volume)
	sfx_volume = cf.get_value("audio", "sfx", sfx_volume)
	mouse_sensitivity = cf.get_value("input", "mouse_sensitivity", mouse_sensitivity)
	pad_look_speed = cf.get_value("input", "pad_look_speed", pad_look_speed)
	invert_y = cf.get_value("input", "invert_y", invert_y)
	player_name = cf.get_value("player", "name", player_name)


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("video", "quality", quality)
	cf.set_value("video", "render_scale", render_scale)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("audio", "master", master_volume)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cf.set_value("input", "pad_look_speed", pad_look_speed)
	cf.set_value("input", "invert_y", invert_y)
	cf.set_value("player", "name", player_name)
	cf.save(PATH)


func apply_audio() -> void:
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)


func _set_bus(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
