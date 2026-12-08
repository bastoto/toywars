class_name MapLibrary
extends RefCounted
## Built-in rooms as plain dictionaries (the same format the room editor saves as JSON).
##
## {
##   name, room: {size: [w, h, d], wallpaper: [colA, colB], floor: "laminate"},
##   props:  [{type, pos: [x,y,z], rot: deg, params: {}}],
##   toys:   [{type, pos, rot}],
##   spawns: [{team, pos, rot}],     team -1 = any
##   flags:  [{team, pos}],
##   hill:   {pos, radius}
## }
## Room floor is y = 0, the room spans x in [-w/2, w/2], z in [-d/2, d/2]. Window on the north (-Z) wall.

const BUILTIN := ["bedroom"]


## Names of rooms saved by the room editor (user://rooms/*.json).
static func saved_rooms() -> Array:
	var out: Array = []
	var d := DirAccess.open("user://rooms")
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(f.get_basename())
	return out


static func save_room(name: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute("user://rooms")
	var f := FileAccess.open("user://rooms/%s.json" % name, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))


static func get_map(name: String) -> Dictionary:
	match name:
		"bedroom":
			return bedroom()
	var path := "user://rooms/%s.json" % name
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			return data
	return bedroom()


static func bedroom() -> Dictionary:
	return {
		"name": "Kid's Bedroom",
		"room": {"size": [144, 92, 112], "wallpaper": ["#9ecbee", "#b3dbf5"], "floor": "laminate"},
		"props": [
			{"type": "bed", "pos": [-53, 0, 8], "rot": 0},
			{"type": "desk", "pos": [38, 0, -43], "rot": 0},
			{"type": "chair", "pos": [32, 0, -22], "rot": 0},
			{"type": "lamp", "pos": [52, 28.2, -48], "rot": -20},  # faces the desk (light branch: at 200 it lit the wall it stands against)
			{"type": "cup", "pos": [25, 28.2, -49], "rot": 0},
			{"type": "bookshelf", "pos": [65, 0, 14], "rot": -90},
			{"type": "toy_chest", "pos": [-8, 0, 46], "rot": 180},
			{"type": "rug", "pos": [6, 0, 6], "rot": 0, "params": {"size": [64, 44], "color": "#f4b6c2"}},
			{"type": "track", "pos": [-8, 0, -2], "rot": 0, "params": {"length": 30.0, "height": 20.4}},
			{"type": "ramp", "pos": [60, 0, -22], "rot": -90, "params": {"length": 20.0, "height": 16.2}},
			{"type": "ramp", "pos": [-22, 0, -38], "rot": 90, "params": {"length": 35.0, "height": 28.4}},
			{"type": "castle", "pos": [30, 0, 30], "rot": 0},
			{"type": "block", "pos": [-12, 0, -30], "rot": 15, "params": {"size": 6.0, "color": 0}},
			{"type": "block", "pos": [-5, 0, -32], "rot": -10, "params": {"size": 6.0, "color": 1}},
			{"type": "block", "pos": [-8.5, 6, -31], "rot": 30, "params": {"size": 6.0, "color": 2}},
			{"type": "block", "pos": [52, 0, -12], "rot": 5, "params": {"size": 8.0, "color": 3}},
			{"type": "block", "pos": [20, 0, -30], "rot": 20, "params": {"size": 6.0, "color": 4}},
			{"type": "block", "pos": [-2, 0, -13], "rot": 40, "params": {"size": 5.0, "color": 5}},
			{"type": "book_stack", "pos": [-22, 0, -14], "rot": 10, "params": {"count": 5}},
			{"type": "book_stack", "pos": [48, 0, 44], "rot": -20, "params": {"count": 3}},
			{"type": "book", "pos": [24, 0.3, 4], "rot": 35},
			{"type": "pencil", "pos": [14, 0.3, 18], "rot": 60},
			{"type": "pencil", "pos": [40, 0, 5], "rot": -15},
			{"type": "ball", "pos": [22, 0, 46], "rot": 0, "params": {"radius": 6.0}},
			{"type": "crayon_box", "pos": [21, 28.2, -35], "rot": 15},
			{"type": "crayon", "pos": [44, 28.3, -36], "rot": 70},
			{"type": "crayon", "pos": [47, 28.3, -34], "rot": 35},
			{"type": "crayon", "pos": [16, 0.3, -18], "rot": 120},
			{"type": "crayon", "pos": [-30, 0.3, 30], "rot": 10},
			{"type": "crayon", "pos": [0, 0.6, 20], "rot": 80},
			{"type": "piggy", "pos": [65, 66.1, 4], "rot": -90},
			{"type": "trophy", "pos": [65, 66.1, 24], "rot": -90},
			{"type": "plant", "pos": [19, 33.7, -51], "rot": 0},
		],
		"toys": [
			{"type": "tank", "pos": [10, 0.4, -8], "rot": 90},
			{"type": "tank", "pos": [54, 0, 4], "rot": -90},
			{"type": "plane", "pos": [38, 28.4, -40], "rot": 180},
			{"type": "plane", "pos": [4, 0, -47], "rot": 180},
			{"type": "racer", "pos": [10, 0, 36], "rot": 0},
			{"type": "racer", "pos": [8, 0, -24], "rot": 90},
			# more dolls and teddies around the room (they walk, fight and carry their own weapons)
			{"type": "doll", "pos": [22, 0.3, -12], "rot": 200},
			{"type": "doll", "pos": [66, 0, -38], "rot": -60},
			{"type": "teddy", "pos": [-46, 0, 50], "rot": 160},
			{"type": "teddy", "pos": [42, 0, -9], "rot": 120},
			{"type": "doll", "pos": [50, 0, 30], "rot": -90},
			{"type": "teddy", "pos": [-53, 18.4, 22], "rot": 90},
			{"type": "robot", "pos": [-30, 0, 48], "rot": 180},
			# fighter figures (toys branch): knights, wind-up dinos, cymbal monkeys, ninjas
			{"type": "knight", "pos": [-10, 0, -22], "rot": -135},
			{"type": "knight", "pos": [32, 0.3, 10], "rot": 90},
			{"type": "dino", "pos": [-30, 0, -4], "rot": -90},
			{"type": "dino", "pos": [56, 0, 20], "rot": 90},
			{"type": "monkey", "pos": [16, 0, -24], "rot": 180},
			{"type": "monkey", "pos": [0, 0, 28], "rot": 0},
			{"type": "ninja", "pos": [46, 28.3, -43], "rot": 135},
			{"type": "ninja", "pos": [12, 0, -38], "rot": 180},
			{"type": "pirate", "pos": [50, 0, -28], "rot": 135},
		],
		"spawns": [
			{"team": 0, "pos": [-40, 0, -46], "rot": 200},
			{"team": 0, "pos": [-32, 0, -50], "rot": 200},
			{"team": 0, "pos": [-20, 0, -48], "rot": 190},
			{"team": 0, "pos": [-28, 0, -40], "rot": 200},
			{"team": 0, "pos": [-14, 0, -42], "rot": 190},
			{"team": 0, "pos": [-38, 0, -34], "rot": 210},
			{"team": 1, "pos": [56, 0, 46], "rot": 20},
			{"team": 1, "pos": [46, 0, 50], "rot": 20},
			{"team": 1, "pos": [62, 0, 38], "rot": 30},
			{"team": 1, "pos": [36, 0, 48], "rot": 10},
			{"team": 1, "pos": [64, 0, 48], "rot": 30},
			{"team": 1, "pos": [54, 0, 36], "rot": 20},
		],
		"flags": [
			{"team": 0, "pos": [-26, 0, -46]},
			{"team": 1, "pos": [56, 0, 42]},
		],
		"hill": {"pos": [6, 0.3, 6], "radius": 10.0},
	}
