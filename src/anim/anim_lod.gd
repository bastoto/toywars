class_name AnimLod
extends RefCounted
## Animation level of detail. Pawns ask how far the nearest local camera is and get an update
## interval + detail level: near = every frame with secondary motion and faces, mid = half rate,
## far = quarter rate without secondary motion. The Low ("Switch") profile shifts every band closer.
## A dedicated server (no cameras) always gets the cheapest level.

const NEAR := 0
const MID := 1
const FAR := 2

static var _frame := -1
static var _cams := PackedVector3Array()


static func _refresh(from: Node) -> void:
	_frame = Engine.get_process_frames()
	_cams.clear()
	var m := Game.match_node
	if m and is_instance_valid(m):
		for v in m.views:
			if v and v.rig and v.rig.camera and v.rig.camera.is_inside_tree():
				_cams.append(v.rig.camera.global_position)
	if _cams.is_empty() and from and from.is_inside_tree():
		var cam := from.get_viewport().get_camera_3d()
		if cam:
			_cams.append(cam.global_position)


## Distance from `pos` to the closest local camera (INF on a headless server).
static func cam_distance(pos: Vector3, from: Node = null) -> float:
	if Engine.get_process_frames() != _frame:
		_refresh(from)
	var best := INF
	for c in _cams:
		best = minf(best, c.distance_squared_to(pos))
	return sqrt(best) if best < INF else INF


## Detail level for something at `pos` whose size is roughly `size` units.
static func level(pos: Vector3, size := 2.0, from: Node = null) -> int:
	var d := cam_distance(pos, from) / maxf(size * 0.5, 0.5)
	var q: int = Settings.quality
	var near_d := 26.0 if q >= 1 else 15.0
	var mid_d := 70.0 if q >= 1 else 38.0
	if d < near_d:
		return NEAR
	if d < mid_d:
		return MID
	return FAR


## Seconds between pose updates for a level.
static func interval(lvl: int) -> float:
	match lvl:
		NEAR:
			return 0.0
		MID:
			return 1.0 / 30.0
	return 1.0 / 12.0
