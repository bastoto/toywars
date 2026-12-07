class_name PlayerView
extends Control
## One split-screen pane: SubViewport (sharing the match world) + camera rig + HUD.

var participant: Participant
var local_index := 0
var compact := false
var viewport: SubViewport
var rig: CameraRig
var hud: Hud


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	var container := SubViewportContainer.new()
	container.stretch = true
	container.set_anchors_preset(PRESET_FULL_RECT)
	container.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(container)
	viewport = SubViewport.new()
	viewport.own_world_3d = false
	viewport.audio_listener_enable_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X if Settings.quality >= 1 else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if Settings.quality == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_scale = Settings.render_scale
	viewport.use_taa = Settings.quality >= 2
	viewport.positional_shadow_atlas_size = 2048
	container.add_child(viewport)
	rig = CameraRig.new()
	rig.participant = participant
	rig.local_index = local_index
	viewport.add_child(rig)
	hud = Hud.new()
	hud.participant = participant
	hud.compact = compact
	add_child(hud)
