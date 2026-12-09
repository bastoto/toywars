class_name StoryMarkers
extends RefCounted
## Fallback named markers for the single-room maps (docs/STORY.md §13), used by HouseStub until the
## apartment provides `room.markers`. Value = [x, y, z, yaw_deg] in the room's local space.

const M := {
	"bedroom.start": [44, 28.4, -38, 90],
	"bedroom.desk_top": [44, 28.4, -38, 90],
	"bedroom.desk_walkie": [28, 28.4, -42, 90],
	"bedroom.desk_edge": [16, 28.4, -38, 90],
	"bedroom.floor_desk": [-24, 0, -38, 90],
	"bedroom.dash": [16, 0, 30, 180],
	"bedroom.nightlight": [-60, 4, 52, 180],
	"bedroom.clock": [44, 0, 50, 180],
	"bedroom.bookshelf": [54, 0, 14, -90],
	"bedroom.bed": [-50, 18.4, 18, 90],
	"bedroom.bed_floor": [-30, 0, 14, 90],
	"bedroom.camp": [-8, 0, 34, 0],
	"bedroom.arena": [6, 0, 6, 0],
	"bedroom.door": [44, 0, 49, 180],
	"bedroom.cam_window": [0, 40, 40, 0],
	"bedroom.castle": [30, 0, 22, 0],
	"bedroom.track_top": [-8, 20.4, -17, 0],
	"bedroom.under_bed": [-53, 0, 8, 90],
	"bedroom.race_1": [22, 0, -12, 0],
	"bedroom.race_2": [-26, 0, -24, 0],
	"bedroom.race_3": [2, 0, -46, 0],
	"bedroom.race_4": [42, 0, -12, 0],
	"bedroom.enemy_1": [-20, 0, -10, 0],
	"bedroom.enemy_2": [30, 0, 0, 0],
	"bedroom.enemy_3": [0, 0, 30, 0],
	"kitchen.start": [-60, 0, 20, -90],
	"kitchen.fridge_front": [50, 0, -30, 0],
	"kitchen.counter": [-20, 33, -45, 0],
	"kitchen.pet_corner": [-50, 0, 44, 0],
	"bathroom.start": [20, 0, 36, 180],
	"bathroom.tub_rim": [-25, 20.4, -18, 0],
	"bathroom.tub_center": [-25, 12, -32, 0],
	"living_room.start": [70, 0, 70, 180],
	"living_room.tv_front": [80, 0, -8, 90],
	"living_room.piano": [68, 0, -40, 0],
	"living_room.cake_table": [0, 16, -8, 0],
	"hallway.start": [0, 0, 0, 0],
}


static func has(name: String) -> bool:
	return M.has(name)


static func get_xform(name: String) -> Transform3D:
	var a: Array = M.get(name, [0, 0, 0, 0])
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(a[3]))), Vector3(float(a[0]), float(a[1]), float(a[2])))
