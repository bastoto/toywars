class_name AnimLod
extends RefCounted
## Animation level of detail. Pawns ask how far the nearest local camera is and get an update
## interval + detail level: near = every frame with secondary motion and faces, mid = half rate,
## far = quarter rate without secondary motion. The Low ("Switch") profile shifts every band closer.
## A dedicated server (no cameras) always gets the cheapest level.

const NEAR := 0
const MID := 1
const FAR := 2
const HIDDEN := 3          ## outside every local camera's view (its shadow may still show)

static var _frame := -1
static var _cams := PackedVector3Array()
static var _frustums: Array = []         ## per camera: Array[Plane] (world space, outward normals)
## Split-screen (perf, Switch): a pawn in a half-height pane looks as big as one twice as far away on a
## full screen, so distances are scaled by this (1 view 1.0, 2 views 1.4, 3-4 views 2.0).
static var _pane_scale := 1.0


static func _refresh(from: Node) -> void:
	_frame = Engine.get_process_frames()
	_cams.clear()
	_frustums.clear()
	var m := Game.match_node
	_pane_scale = 1.0
	if m and is_instance_valid(m):
		var nv := m.views.size()
		_pane_scale = 2.0 if nv >= 3 else (1.4 if nv == 2 else 1.0)
		for v in m.views:
			if v and v.rig and v.rig.camera and v.rig.camera.is_inside_tree():
				_cams.append(v.rig.camera.global_position)
				_frustums.append(v.rig.camera.get_frustum())
	if _cams.is_empty() and from and from.is_inside_tree():
		var cam := from.get_viewport().get_camera_3d()
		if cam:
			_cams.append(cam.global_position)
			_frustums.append(cam.get_frustum())


## Is a sphere visible to any local camera? (true when there are no cameras to ask)
static func in_view(center: Vector3, radius: float) -> bool:
	if _frustums.is_empty():
		return true
	for planes: Array in _frustums:
		var inside := true
		for pl: Plane in planes:
			if pl.distance_to(center) > radius:
				inside = false
				break
		if inside:
			return true
	return false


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
	var d := cam_distance(pos, from) / maxf(size * 0.5, 0.5) * _pane_scale
	if d < INF and not in_view(pos + Vector3.UP * size * 0.5, size * 0.75 + 1.0):
		return HIDDEN
	var q: int = Settings.quality
	var near_d := 26.0 if q >= 1 else 15.0
	var mid_d := 70.0 if q >= 1 else 38.0
	if d < near_d:
		return NEAR
	if d < mid_d:
		return MID
	return FAR


static var _headless := -1


## Seconds between pose updates for a level.
static func interval(lvl: int) -> float:
	if _headless < 0:
		_headless = 1 if DisplayServer.get_name() == "headless" else 0
	if _headless == 1:
		return 0.2 # dedicated server: only gameplay-facing pivots (muzzles) need to roughly follow
	match lvl:
		NEAR:
			return 0.0
		MID:
			return 1.0 / 30.0 if Settings.quality >= 1 else 1.0 / 20.0
		FAR:
			return 1.0 / 12.0 if Settings.quality >= 1 else 1.0 / 8.0
	return 1.0 / 6.0
