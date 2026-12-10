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

## Connections. Doors: a room's own door (room.door.x on its local south wall) opens into the hallway wall
## `hall_wall` at `at` (hallway-local); the leaf hangs on the hallway side (no room's layout or spawns
## change), hinged at `hinge` (+1 / -1 along the hallway wall frame), ajar `ajar` deg; it is the Interactable
## hallway.<id> with the default state {open, crawl} (the story sets its own, docs/HOUSE.md).
const DOORS := [
	{"room": "bedroom", "hall_wall": "w", "at": 0.0, "hinge": 1.0, "ajar": 64.0, "id": "door_bedroom", "open": false, "crawl": true},
	{"room": "kitchen", "hall_wall": "e", "at": 0.0, "hinge": -1.0, "ajar": 64.0, "id": "door_kitchen", "open": true, "crawl": true},
	{"room": "bathroom", "hall_wall": "n", "at": 36.0, "hinge": 1.0, "ajar": 58.0, "id": "door_bathroom", "open": false, "crawl": true},
	{"room": "living_room", "hall_wall": "s", "at": -40.0, "hinge": -1.0, "ajar": 58.0, "id": "door_living_room", "open": true, "crawl": true},
]

## Small passages between two rooms: [room a, wall, at (a-local), room b, wall, at (b-local), width, height, gap
## between the two inner faces, kind]. The object (cat flap / vent grille) belongs to room a.
## Cat flap: the kitchen's east wall (world z -8) against the living room's door wall, world x 103 (beside
## the living-room bookcase). Vent: a floor-level duct from the bathroom's east wall to the kitchen's west
## (door) wall, world z -104, across the 14-unit void between the two rooms (22 between the inner faces).
const PASSAGES := [
	{"kind": "cat_flap", "a": "kitchen", "a_wall": "e", "a_at": 17.0, "b": "living_room", "b_wall": "s", "b_at": -103.0, "w": 11.0, "h": 11.0, "gap": 8.0},
	{"kind": "vent", "a": "bathroom", "a_wall": "e", "a_at": 22.0, "b": "kitchen", "b_wall": "s", "b_at": -16.0, "w": 9.0, "h": 7.0, "gap": 22.0},
]

## Named markers per room, room-local (Transform3D = [position, yaw deg], or Vector3): `<room_id>.<name>`
## in House.marker(). The story bible's list (docs/STORY.md §13) with its suggested positions, plus a few
## extra ones. Spawns / arrivals face into the room. The hallway's are in hallway.gd.
const MARKERS := {
	"bedroom": {
		"start": [Vector3(-8, 0, 30), 180.0], "spawn": [Vector3(-20, 0, 24), 180.0], "door": [Vector3(44, 0, 50), 0.0],
		"desk_top": Vector3(30, 28.4, -40), "desk_edge": Vector3(24, 28.4, -36), "floor_desk": Vector3(28, 0, -24),
		"bookshelf": Vector3(56, 0, 14), "bed": Vector3(-53, 18.4, 18), "camp": Vector3(-8, 0, 36), "arena": Vector3(6, 0, 6),
		"cam_window": [Vector3(0, 40, 40), 0.0],
		"toy_chest": Vector3(-8, 0, 30), "bed_top": Vector3(-53, 18.4, 8), "bookshelf_top": Vector3(65, 66.1, 14),
		"window_sill": Vector3(4, 33.6, -53), "play_mat": Vector3(6, 0.3, 6),
	},
	"kitchen": {
		"start": [Vector3(30, 0, 40), 180.0], "spawn": [Vector3(30, 0, 40), 180.0], "door": [Vector3(48, 0, 50), 180.0],
		"fridge_front": [Vector3(50, 0, -32), 180.0], "counter": Vector3(-22, 33, -46), "pet_corner": Vector3(-46, 0, 36),
		"cat_flap": [Vector3(70, 0, 17), -90.0], "vent": [Vector3(-16, 0, 52), 180.0],
		"fridge_top": Vector3(50, 64.5, -50), "table_top": Vector3(0, 27, 16), "sink": Vector3(-20, 33, -50),
		"window_sill": Vector3(-20, 41.6, -59),
	},
	"bathroom": {
		"start": [Vector3(10, 0, 20), 180.0], "spawn": [Vector3(10, 0, 20), 180.0], "door": [Vector3(26, 0, 36), 180.0],
		"tub_rim": Vector3(-25, 20.4, -18), "tub_center": Vector3(-25, 11.5, -32), "washer": Vector3(44, 0, 26),
		"vent": [Vector3(46, 0, 22), -90.0],
		"bath_rim": Vector3(-25, 20.4, -18), "bath_water": Vector3(-25, 11.5, -32), "toilet_lid": Vector3(43, 16, -28),
		"vanity_top": Vector3(-47, 30, 14), "laundry": Vector3(46, 22.4, 36), "window_sill": Vector3(-24, 45.6, -43),
	},
	"living_room": {
		"start": [Vector3(60, 0, 60), 180.0], "spawn": [Vector3(60, 0, 60), 180.0], "door": [Vector3(70, 0, 74), 180.0],
		"tv_front": [Vector3(84, 0, -8), -90.0], "piano": [Vector3(54, 0, -62), 0.0], "bookcase_top": Vector3(-71, 66.4, 78.5),
		"under_sofa": Vector3(-50, 0, -8), "cake_table": Vector3(0, 16.3, -8), "cat_flap": [Vector3(-103, 0, 76), 180.0],
		"sofa_seat": Vector3(-50, 16, -8), "coffee_table": Vector3(0, 16.3, -8), "hearth": Vector3(-89, 0.7, -8),
		"tv": Vector3(84, 0, -12), "piano_top": Vector3(68, 36, -74), "bookcase": Vector3(-71, 0, 70),
		"window_sill": Vector3(-10, 33.6, -81),
		# on the mantel, in front of Grandpa's clock (living_room.clock is 44.8 up, reach 6): story climbs land here
		"mantel": Vector3(-98.5, 41.3, -8),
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
					"ajar": d.ajar, "threshold": true, "switch": false, "to": d.room,
					"door_id": d.id, "open": d.open, "crawl": d.crawl})
			elif d.room == id:
				openings.append({"wall": "s", "at": MapBuilder.door_of(room).x, "to": HUB})
		for ps: Dictionary in PASSAGES:
			for end in ["a", "b"]:
				if ps[end] == id:
					openings.append({"wall": ps[end + "_wall"], "at": ps[end + "_at"], "w": ps.w, "h": ps.h, "kind": ps.kind,
						"owner": end == "a", "switch": false, "to": ps["b" if end == "a" else "a"], "gap": ps.gap})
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


## World connections: [{a, b, kind, pos (floor, middle of the opening between the two inner faces), normal
## (a -> b), tangent, w, h, depth}]. Doors first (a = the hallway). Checks that both sides line up
## (push_error if a layout edit broke it).
static func doors(recs: Dictionary) -> Array:
	var out: Array = []
	var list: Array = []
	for d: Dictionary in DOORS:
		var r: Dictionary = recs[d.room]
		list.append({"kind": "door", "a": HUB, "a_wall": d.hall_wall, "a_at": d.at, "b": d.room, "b_wall": "s",
			"b_at": MapBuilder.door_of(r.room).x, "w": 30.0, "h": 72.0, "gap": MapBuilder.WALL_T * 2.0, "door_id": HUB + "." + str(d.id)})
	list.append_array(PASSAGES)
	for d: Dictionary in list:
		var ra: Dictionary = recs[d.a]
		var rb: Dictionary = recs[d.b]
		var fa := HouseShell.frame_of(ra.size, str(d.a_wall), float(d.a_at))
		var fb := HouseShell.frame_of(rb.size, str(d.b_wall), float(d.b_at))
		var pa: Vector3 = (ra.xform as Transform3D) * fa.origin
		var pb: Vector3 = (rb.xform as Transform3D) * fb.origin
		var n: Vector3 = ((ra.xform as Transform3D).basis * fa.basis.z).normalized()   # out of room a, into room b
		if absf(pa.distance_to(pb) - float(d.gap)) > 0.5 or (pb - pa).normalized().dot(n) < 0.99:
			push_error("apartment: %s %s-%s does not line up (%s, %s)" % [d.kind, d.a, d.b, pa, pb])
		out.append({"a": d.a, "b": d.b, "kind": d.kind, "pos": (pa + pb) * 0.5, "normal": n, "tangent": Vector3.UP.cross(n).normalized(),
			"w": float(d.w), "h": float(d.h), "depth": float(d.gap), "door_id": str(d.get("door_id", ""))})
	return out
