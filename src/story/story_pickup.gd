class_name StoryPickup
extends Node3D
## A walk-over collectible (lost soldier, watch gear, sticker): spins and bobs, glints, and is picked
## up by walking (or driving) over it. StoryDirector places and records them.

var cat := "soldier"
var cid := ""
var _vis: Node3D
var _t := 0.0


func _ready() -> void:
	_t = randf() * 10.0
	_vis = Node3D.new()
	_vis.set_meta("no_merge", true)
	add_child(_vis)
	PickupLooks.build({"soldier": "soldier", "gear": "gear", "sticker": "sticker", "page": "page"}.get(cat, "orb"), _vis)
	_vis.scale = Vector3.ONE * (1.6 if cat == "soldier" else 1.3)
	var glow := MeshGen.torus(0.55, 0.7, Interactions_glow(), Vector3(0, 0.05, 0), self)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static var _glow_mat: Material


static func Interactions_glow() -> Material:
	if _glow_mat == null:
		_glow_mat = Mats.emissive(Color(1.0, 0.85, 0.4), 1.2)
	return _glow_mat


func _process(delta: float) -> void:
	_t += delta
	_vis.rotation.y = _t * 1.5
	_vis.position.y = 0.9 + sin(_t * 2.2) * 0.15


func collect() -> void:
	Fx.burst(global_position + Vector3.UP, Color(1.0, 0.9, 0.4), 0.8, false)
	var tw := create_tween()
	tw.tween_property(_vis, "position:y", 3.0, 0.3)
	tw.parallel().tween_property(_vis, "scale", Vector3.ONE * 0.1, 0.3)
	tw.tween_callback(queue_free)
