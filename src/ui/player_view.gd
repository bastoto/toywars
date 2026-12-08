class_name PlayerView
extends Control
## One split-screen pane: SubViewport (sharing the match world) + camera rig + HUD.
## The 3D renders at the pane's real pixel size (the window may be larger than the 1280x720 canvas),
## times Settings.render_scale; anti-aliasing / upscaler / FOV follow the settings live.

var participant: Participant
var local_index := 0
var compact := false
var viewport: SubViewport
var rig: CameraRig
var hud: Hud
var _container: SubViewportContainer


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_container = SubViewportContainer.new()
	_container.stretch = true
	_container.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_container)
	viewport = SubViewport.new()
	viewport.own_world_3d = false
	viewport.audio_listener_enable_3d = true
	Settings.apply_viewport(viewport, true)
	_container.add_child(viewport)
	rig = CameraRig.new()
	rig.participant = participant
	rig.local_index = local_index
	rig.base_fov = Settings.fov
	viewport.add_child(rig)
	var vig := Lighting.vignette_rect()   # the room mood's subtle vignette, under the HUD
	if vig:
		add_child(vig)
	hud = Hud.new()
	hud.participant = participant
	hud.compact = compact
	hud.view_index = local_index
	add_child(hud)
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	Settings.changed.connect(_on_settings)
	_fit()


func _on_settings(_k: String) -> void:
	if rig:
		rig.base_fov = Settings.fov
	_fit()


## Render the 3D at physical pixels: the container is sized in screen pixels and scaled back down to
## the canvas, so the SubViewport isn't stuck at the 1280x720 canvas resolution on bigger windows.
func _fit() -> void:
	if _container == null:
		return
	var k := get_viewport().get_final_transform().get_scale().x if is_inside_tree() else 1.0
	k = maxf(k, 0.25)
	_container.scale = Vector2.ONE / k
	_container.position = Vector2.ZERO
	_container.size = (size * k).floor()
