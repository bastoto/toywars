class_name Apartment
extends RefCounted
## The connected apartment (story mode, MapLibrary map id "apartment"): the four rooms of the house around a
## new hallway hub, as in the story bible (docs/STORY.md §4). Every room keeps its own map data, layout and
## builder; here it only gets a place (offset + quarter turn), a real door opening on the wall that faces the
## hallway and its named markers. See docs/HOUSE.md.
##
##   world: y up, -Z = north. Interiors touch with 8 units of wall between them (4 per room).
##
##                    +-------------+
##                    |  BATHROOM   |  window north
##   +---------+   +--+------D------+--------+   +----------+
##   | BEDROOM D---D     HALLWAY (hub)       D---D KITCHEN  |
##   | window  |   +-------D-----------------+   | window   |
##   |  west   |   +-------D-------------------------+ east |
##   +---------+   |        LIVING ROOM             |------+
##                 |        window south            |
##                 +--------------------------------+

const HUB := "hallway"
const ROOMS := ["hallway", "bedroom", "kitchen", "bathroom", "living_room"]

## Room id -> [interior centre on the floor (world), turn (deg, Basis(UP, deg) like map props)].
## Each room's window stays on an outside wall and its door wall (local south) faces the hallway.
const PLACES := {
	"hallway": [Vector3(-30, 0, -40), 0.0],
	"bedroom": [Vector3(-174, 0, 4), 90.0],      # window west, door east
	"kitchen": [Vector3(120, 0, -88), -90.0],    # window east, door west
	"bathroom": [Vector3(-20, 0, -126), 0.0],    # window north, door south
	"living_room": [Vector3(0, 0, 85), 180.0],   # window south, door north
}

## Doors between a room and the hallway: the room's own door (room.door.x on its local south wall) opens
## into the hallway wall `hall_wall` at `at` (hallway-local). The leaf hangs on the hallway side (so no
## room's layout or spawns change), hinged at `hinge` (+1 / -1 along the hallway wall frame), ajar `ajar` deg.
const DOORS := [
	{"room": "bedroom", "hall_wall": "w", "at": 0.0, "hinge": 1.0, "ajar": 64.0},
	{"room": "kitchen", "hall_wall": "e", "at": 0.0, "hinge": -1.0, "ajar": 64.0},
	{"room": "bathroom", "hall_wall": "n", "at": 36.0, "hinge": 1.0, "ajar": 58.0},
	{"room": "living_room", "hall_wall": "s", "at": -40.0, "hinge": -1.0, "ajar": 58.0},
]

## Named markers per room, room-local (Transform3D or Vector3): `<room_id>.<name>` in House.marker().
## Spawns face into the room; "door" stands just inside the room's door. The hallway's are in hallway.gd.
const MARKERS := {
	"bedroom": {
		"spawn": [Vector3(-20, 0, 24), 180.0], "door": [Vector3(44, 0, 44), 180.0],
		"toy_chest": Vector3(-8, 0, 30), "bed_top": Vector3(-53, 18.4, 8), "desk_top": Vector3(38, 28.2, -40),
		"bookshelf_top": Vector3(65, 66.1, 14), "window_sill": Vector3(4, 33.6, -53), "play_mat": Vector3(6, 0.3, 6),
	},
	"kitchen": {
		"spawn": [Vector3(30, 0, 40), 180.0], "door": [Vector3(48, 0, 50), 180.0],
		"fridge_top": Vector3(50, 64.5, -50), "counter": Vector3(-22, 33, -46), "table_top": Vector3(0, 27, 16),
		"pet_corner": Vector3(-46, 0, 36), "sink": Vector3(-20, 33, -50), "window_sill": Vector3(-20, 41.6, -59),
	},
	"bathroom": {
		"spawn": [Vector3(10, 0, 20), 180.0], "door": [Vector3(26, 0, 36), 180.0],
		"bath_rim": Vector3(-25, 20.4, -18), "bath_water": Vector3(-25, 11.5, -32), "toilet_lid": Vector3(43, 16, -28),
		"vanity_top": Vector3(-47, 30, 14), "laundry": Vector3(46, 22.4, 36), "window_sill": Vector3(-24, 45.6, -43),
	},
	"living_room": {
		"spawn": [Vector3(60, 0, 60), 180.0], "door": [Vector3(70, 0, 74), 180.0],
		"sofa_seat": Vector3(-50, 16, -8), "coffee_table": Vector3(0, 16.3, -8), "hearth": Vector3(-89, 0.7, -8),
		"tv": Vector3(84, 0, -12), "piano_top": Vector3(68, 36, -74), "bookcase": Vector3(-71, 0, 70),
		"window_sill": Vector3(-10, 33.6, -81),
	},
}


## The apartment map dictionary (what Match / MapBuilder get for map id "apartment").
static func map() -> Dictionary:
	var hall := HallwayRoom.map()
	return {
		"name": "Apartment",
		"apartment": true,
		"start": HUB,
		# what the music and the menus read (MapBuilder.theme_of): the hub
		"room": {"size": hall.room.size, "theme": "hallway", "window": {"none": true}},
	}


## Room records: id -> {id, index, map (its own map data + openings + markers), room, size, xform, bit}.
static func rooms() -> Dictionary:
	var out := {}
	var idx := 0
	for id: String in ROOMS:
		var m: Dictionary = (HallwayRoom.map() if id == HUB else MapLibrary.get_map(id)).duplicate(true)
		var room: Dictionary = m.get("room", {})
		var place: Array = PLACES[id]
		var xform := Transform3D(Basis(Vector3.UP, deg_to_rad(float(place[1]))), place[0])
		var openings: Array = []
		for d: Dictionary in DOORS:
			if id == HUB:
				openings.append({"wall": d.hall_wall, "at": d.at, "leaf": _theme_of_room(str(d.room)), "hinge": d.hinge,
					"ajar": d.ajar, "threshold": true, "switch": d.room == "living_room", "to": d.room})
			elif d.room == id:
				openings.append({"wall": "s", "at": MapBuilder.door_of(room).x, "to": HUB})
		room["openings"] = openings
		var mk: Dictionary = (room.get("markers", m.get("markers", {})) as Dictionary).duplicate()
		for k in MARKERS.get(id, {}):
			if not mk.has(k):
				var v: Variant = MARKERS[id][k]
				mk[k] = Transform3D(Basis(Vector3.UP, deg_to_rad(float(v[1]))), v[0]) if v is Array else v
		room["markers"] = mk
		m["room"] = room
		out[id] = {"id": id, "index": idx, "map": m, "room": room, "size": MapBuilder.v3(room.get("size", [144, 92, 112])),
			"xform": xform, "bit": Layers.vis_room(idx)}
		idx += 1
	return out


static func _theme_of_room(id: String) -> String:
	return MapBuilder.theme_of(MapLibrary.get_map(id).get("room", {}))


## World doors: [{a: hallway, b: room, pos (floor, middle of the 8-deep opening), normal (a -> b), tangent, w, h}].
## Checks that each room's door and the hallway's opening line up (push_error if a layout edit broke it).
static func doors(recs: Dictionary) -> Array:
	var out: Array = []
	var hall: Dictionary = recs[HUB]
	for d: Dictionary in DOORS:
		var r: Dictionary = recs[d.room]
		var hf := HouseShell.frame_of(hall.size, str(d.hall_wall), float(d.at))
		var rf := HouseShell.frame_of(r.size, "s", MapBuilder.door_of(r.room).x)
		var hp: Vector3 = (hall.xform as Transform3D) * hf.origin
		var rp: Vector3 = (r.xform as Transform3D) * rf.origin
		var n: Vector3 = ((hall.xform as Transform3D).basis * hf.basis.z).normalized()   # out of the hallway, into the room
		if absf(hp.distance_to(rp) - MapBuilder.WALL_T * 2.0) > 0.5 or (rp - hp).normalized().dot(n) < 0.99:
			push_error("apartment: door %s does not line up (hallway %s, room %s)" % [d.room, hp, rp])
		out.append({"a": HUB, "b": str(d.room), "pos": (hp + rp) * 0.5, "normal": n, "tangent": Vector3.UP.cross(n).normalized(),
			"w": 30.0, "h": 72.0})
	return out
