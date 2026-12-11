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
## Other rooms of the same house set room.theme ("kitchen", "bathroom", "living_room") and may move the
## window (room.window = {x, w, sill, top}), the door (room.door = {x}) and the garden view (room.garden = {x}).
## "spectator" (optional) = an out-of-the-way spot for test scenarios.

const BUILTIN := ["bedroom", "kitchen", "bathroom", "living_room"]
## Display names (English keys of assets/i18n/strings.csv).
const NAMES := {"bedroom": "Kid's Bedroom", "kitchen": "Kitchen", "bathroom": "Bathroom", "living_room": "Living Room",
	"apartment": "Apartment", "hallway": "Hallway"}


## Untranslated display name of a built-in or saved room (pass it through tr()).
static func display_name(name: String) -> String:
	return str(NAMES.get(name, name.capitalize()))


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
		"kitchen":
			return kitchen()
		"bathroom":
			return bathroom()
		"living_room":
			return living_room()
		"apartment":
			return load("res://src/map/house/apartment.gd").map() # story mode: every room around the hallway, streamed (src/map/house)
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


## The kitchen (160 x 124): counters along the north wall are a long high lane (track ramp from the west,
## baking-tray ramp from the east), the table in the middle is the hill (meter-stick ramp west, chopping
## board east), chairs and a high chair for cover, pet corner south-west. Green west, Orange east.
static func kitchen() -> Dictionary:
	return {
		"name": "Kitchen",
		"room": {"size": [160, 92, 124], "theme": "kitchen", "floor": "checker",
			"window": {"x": -20, "w": 44, "sill": 40, "top": 76}, "door": {"x": 48}, "garden": {"x": -56},
			"curtains": {"w": 8.0, "off": 4.5},
			"backsplash": [[-80, -45, 33, 52], [5, 36.5, 33, 56], [-45, 5, 33, 37.6]], "lamps": [[0, 16]],
			"ceiling_lamp": [0, 60, 16], "clock": [-79, 66, 4]},
		"props": [
			{"type": "counter", "pos": [-22, 0, -51], "rot": 0, "params": {"length": 116.0, "sink": 2.0, "stove": 46.0}},
			{"type": "wall_cabinet", "pos": [-65.5, 52, -56], "rot": 0, "params": {"length": 29.0}},
			{"type": "range_hood", "pos": [24, 56, -56], "rot": 0, "params": {"flue": 26.0}},
			{"type": "fridge", "pos": [50, 0, -50], "rot": 0},
			{"type": "wall_cabinet", "pos": [50, 68, -56], "rot": 0, "params": {"length": 24.0, "height": 18.0}},
			{"type": "kitchen_table", "pos": [0, 0, 16], "rot": 0},
			{"type": "track", "pos": [-32, 0, -34.6], "rot": -90, "params": {"length": 38.0, "height": 32.8}},
			{"type": "board_ramp", "pos": [-4, 0, -35.1], "rot": 90, "params": {"length": 38.0, "height": 33.0, "width": 8.0, "style": "tray"}},
			{"type": "ramp", "pos": [-58, 0, 10], "rot": 90, "params": {"length": 34.0, "height": 27.0, "width": 8.0}},
			{"type": "board_ramp", "pos": [58, 0, 22], "rot": -90, "params": {"length": 34.0, "height": 27.0, "width": 9.0, "style": "cutting"}},
			# chairs tucked under the table: the lanes around it stay free (physics props are not in the nav mesh)
			{"type": "kchair", "pos": [-10, 0, 4.5], "rot": 0, "params": {"color": "#3f7f7a"}},
			{"type": "kchair", "pos": [10, 0, 4], "rot": 6, "params": {"color": "#d49a46"}},
			{"type": "kchair", "pos": [-10, 0, 27.5], "rot": 180, "params": {"color": "#d49a46"}},
			{"type": "kchair", "pos": [11, 0, 28], "rot": 174, "params": {"color": "#3f7f7a"}},
			{"type": "high_chair", "pos": [-70, 0, -14], "rot": 90},
			{"type": "dog_bed", "pos": [-60, 0, 46], "rot": 0},
			{"type": "pet_bowl", "pos": [-42, 0, 55], "rot": 0},
			{"type": "pet_bowl", "pos": [-33, 0, 54], "rot": 0, "params": {"water": true}},
			{"type": "trash_bin", "pos": [70, 0, -54], "rot": 0},
			{"type": "canister", "pos": [-77, 33, -57], "rot": 0, "params": {"label": 0}},
			{"type": "canister", "pos": [-71.6, 33, -57], "rot": 0, "params": {"label": 1}},
			{"type": "canister", "pos": [-66.2, 33, -57], "rot": 0, "params": {"label": 2}},
			{"type": "cereal_stack", "pos": [-54, 33, -57], "rot": 0, "params": {"count": 2}},
			{"type": "toaster", "pos": [-39.5, 33, -56], "rot": 0},
			{"type": "microwave", "pos": [4, 33, -54], "rot": 0}, # kitchen.microwave (the book stack moved to the floor)
			{"type": "radio", "pos": [-74, 33, -46], "rot": 0}, # kitchen.radio
			{"type": "book_stack", "pos": [-70, 0, 22], "rot": 8, "params": {"count": 3}},   # (was under the race track, inside one of its pillars: two books ended in the floor)
			{"type": "kettle", "pos": [19, 33.45, -56], "rot": -30},
			{"type": "pot", "pos": [29, 33.45, -47], "rot": 0},
			{"type": "mug", "pos": [-6, 33, -45], "rot": 40},
			{"type": "utensil_crock", "pos": [-6.5, 33, -57.5], "rot": 0},
			{"type": "fruit_bowl", "pos": [-6, 27, 22], "rot": 0},
			{"type": "milk", "pos": [9, 27, 9], "rot": 20},
			{"type": "mug", "pos": [-12, 27, 8], "rot": 0},
			{"type": "mug", "pos": [16, 27, 25], "rot": 70},
			{"type": "can_stack", "pos": [30, 0, -26], "rot": 0},
			{"type": "pot", "pos": [38, 0, 46], "rot": 0},
			{"type": "rolling_pin", "pos": [-34, 0, 40], "rot": 30},
			{"type": "cereal", "pos": [44, 0, -30], "rot": 70, "params": {"brand": 1}},
			{"type": "fruit", "pos": [-20, 0, -18], "rot": 0, "params": {"kind": "orange"}},
			{"type": "fruit", "pos": [28, 0, 4], "rot": 0, "params": {"kind": "apple"}},
			{"type": "block", "pos": [-22, 0, 50], "rot": 20, "params": {"size": 6.0, "color": 0}},
			{"type": "block", "pos": [-15, 0, 53], "rot": -15, "params": {"size": 6.0, "color": 2}},
			{"type": "block", "pos": [-18.5, 6, 51.5], "rot": 40, "params": {"size": 6.0, "color": 1}},
			{"type": "ball", "pos": [30, 0, 52], "rot": 0, "params": {"radius": 5.0}},
			{"type": "crayon", "pos": [4, 0.3, 30], "rot": 70},
			{"type": "cereal_stack", "pos": [-30, 0, -24], "rot": 25, "params": {"count": 3, "brand": 2}},
			{"type": "can", "pos": [-16, 0, -27], "rot": 0},
			{"type": "fruit", "pos": [12, 0, -28], "rot": 0, "params": {"kind": "pear"}},
		],
		"toys": [
			{"type": "tank", "pos": [-40, 0, 30], "rot": 90},
			{"type": "tank", "pos": [64, 0, -36], "rot": -90},
			{"type": "racer", "pos": [-22, 0, 36], "rot": 90},
			{"type": "racer", "pos": [14, 0, 52], "rot": -90},
			{"type": "plane", "pos": [-62, 33.0, -48], "rot": -90},
			{"type": "plane", "pos": [8, 0, -20], "rot": 180},
			{"type": "doll", "pos": [-54, 0, -22], "rot": -60},
			{"type": "doll", "pos": [46, 0, -22], "rot": 60},
			{"type": "teddy", "pos": [-46, 0, 38], "rot": 30},
			{"type": "teddy", "pos": [64, 0, 46], "rot": -30},
			{"type": "robot", "pos": [6, 33.0, -46], "rot": 0},
			{"type": "knight", "pos": [-6, 0, 52], "rot": 180},
			{"type": "knight", "pos": [36, 0, 32], "rot": 120},
			{"type": "dino", "pos": [-44, 0, -6], "rot": -90},
			{"type": "dino", "pos": [44, 0, 4], "rot": 90},
			{"type": "monkey", "pos": [6, 27.0, 6], "rot": 180},
			{"type": "ninja", "pos": [-44, 33.0, -44], "rot": 0},
			{"type": "ninja", "pos": [26, 0, 8], "rot": 90},
			{"type": "pirate", "pos": [-30, 0, 2], "rot": -90},
		],
		"spawns": [
			{"team": 0, "pos": [-74, 0, -26], "rot": -100},
			{"team": 0, "pos": [-74, 0, -4], "rot": -90},
			{"team": 0, "pos": [-60, 0, -4], "rot": -90},
			{"team": 0, "pos": [-62, 0, 16], "rot": -90},
			{"team": 0, "pos": [-74, 0, 20], "rot": -90},
			{"team": 0, "pos": [-74, 0, 32], "rot": -80},
			{"team": 1, "pos": [74, 0, -26], "rot": 100},
			{"team": 1, "pos": [74, 0, -8], "rot": 90},
			{"team": 1, "pos": [60, 0, -6], "rot": 90},
			{"team": 1, "pos": [64, 0, 16], "rot": 90},
			{"team": 1, "pos": [74, 0, 24], "rot": 90},
			{"team": 1, "pos": [74, 0, 38], "rot": 80},
		],
		"flags": [
			{"team": 0, "pos": [-72, 0, 6]},
			{"team": 1, "pos": [72, 0, 8]},
		],
		"hill": {"pos": [0, 27.3, 16], "radius": 10.0},
		"spectator": [50, 64.5, -50],
	}


## The bathroom (112 x 92, smaller than the bedroom, tight and vertical): bathtub of bubbly water along
## the north wall (towel ramp onto the rim, sloped end inside), toilet lid and tank (plank ramp), vanity
## top (towel ramp), bath-mat hill in the middle. Green south-west, Orange east.
static func bathroom() -> Dictionary:
	return {
		"name": "Bathroom",
		"room": {"size": [112, 92, 92], "theme": "bathroom", "floor": "tiles",
			"window": {"x": -24, "w": 30, "sill": 44, "top": 76}, "door": {"x": 26}, "garden": {"x": 30}},
		"props": [
			{"type": "bathtub", "pos": [-25, 0, -32], "rot": 0, "params": {"length": 62.0, "depth": 28.0, "water": 12.0}},
			{"type": "drape", "pos": [-30, 0, 5], "rot": 180, "params": {"length": 24.0, "height": 20.4, "width": 16.0, "color": "#e0604c"}},
			{"type": "toilet", "pos": [43.2, 0, -28], "rot": -90},
			{"type": "board_ramp", "pos": [12, 0, -28], "rot": 90, "params": {"length": 21.4, "height": 16.2, "width": 8.0, "style": "plank", "color": "#5fa84f"}},
			{"type": "vanity", "pos": [-47.5, 0, 14], "rot": 90},
			{"type": "drape", "pos": [-6.5, 0, 22], "rot": -90, "params": {"length": 33.0, "height": 30.4, "width": 12.0, "color": "#2b8f93"}},
			{"type": "laundry_basket", "pos": [46, 0, 36], "rot": 20},
			{"type": "washing_machine", "pos": [47, 0, -6], "rot": -90}, # bathroom.washing_machine (clear of the orange flag and spawns)
			{"type": "towel_rail", "pos": [-30, 36, 46], "rot": 180, "params": {"width": 24.0, "color": "#e0a83a"}},
			{"type": "towel_rail", "pos": [56, 34, 12], "rot": -90, "params": {"width": 20.0, "color": "#2b8f93"}},
			{"type": "wall_shelf", "pos": [56, 46, -28], "rot": -90, "params": {"width": 22.0}},
			{"type": "bath_scale", "pos": [-12, 0, -8], "rot": 15},
			{"type": "bath_mat", "pos": [8, 0, 6], "rot": 0, "params": {"size": [32, 22], "color": "#c4553b"}},
			{"type": "tp_stack", "pos": [24, 0, -12], "rot": 10, "params": {"rows": 4}},
			{"type": "tp_stack", "pos": [-18, 0, 41], "rot": -5, "params": {"rows": 2}},
			{"type": "tp_roll", "pos": [52.8, 29.2, -26.5], "rot": 0},
			{"type": "tp_roll", "pos": [6, 0, 30], "rot": 0},
			{"type": "shampoo", "pos": [-48, 20.4, -44.6], "rot": 0, "params": {"kind": 0}},
			{"type": "shampoo", "pos": [-42, 20.4, -44.6], "rot": 0, "params": {"kind": 1}},
			{"type": "shampoo", "pos": [-36.5, 20.4, -44.6], "rot": 0, "params": {"kind": 2}},
			{"type": "soap", "pos": [-46, 30, 3], "rot": 20},
			{"type": "toothbrush_cup", "pos": [-52, 30, 25], "rot": 0},
			{"type": "duck", "pos": [-36, 11.5, -32], "rot": 30, "params": {"size": 1.2}},
			{"type": "duck", "pos": [-20, 11.5, -26], "rot": 160, "params": {"size": 1.0}},
			{"type": "duck", "pos": [-8, 11.5, -36], "rot": -60, "params": {"size": 0.8}},
			{"type": "duck", "pos": [-28, 11.5, -40], "rot": 90, "params": {"size": 0.9}},
			{"type": "duck", "pos": [-24, 45.6, -43], "rot": 10, "params": {"size": 0.8}},
			{"type": "duck", "pos": [-6, 0, 30], "rot": -40, "params": {"size": 2.0}},
			{"type": "towel_stack", "pos": [46, 22.4, 36], "rot": 20},
			{"type": "towel_stack", "pos": [-30, 0, 40], "rot": -10},
			{"type": "toilet_brush", "pos": [50, 0, -40], "rot": 0},
			{"type": "shampoo", "pos": [-54, 20.4, -40], "rot": 30, "params": {"kind": 1}},
			{"type": "soap", "pos": [-54.4, 20.4, -34], "rot": 80},
			{"type": "shampoo", "pos": [-52, 30, 6], "rot": 0, "params": {"kind": 2}},
			{"type": "duck", "pos": [34, 0, -2], "rot": 120, "params": {"size": 1.1}},
			{"type": "duck", "pos": [-26, 0, 22], "rot": 200, "params": {"size": 0.9}},
			{"type": "tp_roll", "pos": [40, 0, 44], "rot": 0},
		],
		"toys": [
			{"type": "racer", "pos": [4, 0, 38], "rot": 90},
			{"type": "tank", "pos": [26, 0, 28], "rot": 180},
			{"type": "plane", "pos": [26, 0, 8], "rot": 180},
			{"type": "doll", "pos": [-4, 0, 22], "rot": 0},
			{"type": "teddy", "pos": [-28, 0, 10], "rot": -90},
			{"type": "robot", "pos": [36, 16.1, -28], "rot": 90},
			{"type": "knight", "pos": [10, 0, -12], "rot": 0},
			{"type": "dino", "pos": [36, 0, -2], "rot": 90},
			{"type": "monkey", "pos": [-40, 11.4, -28], "rot": 0},
			{"type": "ninja", "pos": [-44, 30.0, 25], "rot": 90},
			{"type": "pirate", "pos": [-14, 11.4, -32], "rot": -90},
		],
		"spawns": [
			{"team": 0, "pos": [-52, 0, 34], "rot": -45},
			{"team": 0, "pos": [-40, 0, 42], "rot": -30},
			{"team": 0, "pos": [-28, 0, 32], "rot": -30},
			{"team": 0, "pos": [-12, 0, 44], "rot": -15},
			{"team": 0, "pos": [-50, 0, -8], "rot": -90},
			{"team": 1, "pos": [50, 0, 24], "rot": 90},
			{"team": 1, "pos": [36, 0, 18], "rot": 100},
			{"team": 1, "pos": [50, 0, 2], "rot": 90},
			{"team": 1, "pos": [40, 0, -8], "rot": 80},
			{"team": 1, "pos": [28, 0, 42], "rot": 135},
		],
		"flags": [
			{"team": 0, "pos": [-46, 0, 40]},
			{"team": 1, "pos": [46, 0, 12]},
		],
		"hill": {"pos": [8, 0.4, 6], "radius": 10.0},
		"spectator": [-24, 45.8, -43],
	}


## The living room (220 x 170, the biggest room): open parquet for vehicles and planes, the sofa (throw
## blanket up to the back ridge, cushion ramp onto the seat, storybook bridge to the coffee table), the
## coffee table is the hill (game-board ramp from the east), TV stand (race track), piano keys perch
## (songbook ramps), fireplace hearth and TV are the flag bases. Green west, Orange east.
static func living_room() -> Dictionary:
	return {
		"name": "Living Room",
		"room": {"size": [220, 92, 170], "theme": "living_room", "floor": "parquet",
			"window": {"x": -10, "w": 62, "sill": 32, "top": 76}, "door": {"x": 70}, "garden": {"x": -40},
			"lamps": [[0, -8]], "ceiling_lamp": [0, 70, -8], "clock": [-101, 44, -8]},
		"props": [
			{"type": "big_rug", "pos": [-10, 0, -8], "rot": 0, "params": {"size": [136, 96]}},
			{"type": "fireplace", "pos": [-102, 0, -8], "rot": 90},
			{"type": "sofa", "pos": [-50, 0, -8], "rot": 90},
			{"type": "coffee_table", "pos": [0, 0, -8], "rot": 90},
			{"type": "board_ramp", "pos": [-35, 16, -8], "rot": 90, "params": {"length": 22.0, "height": 0.0, "width": 10.0, "style": "book", "color": "#c0392b"}},
			{"type": "board_ramp", "pos": [-14, 0, 20], "rot": -90, "params": {"length": 20.0, "height": 16.4, "width": 14.0, "style": "cushion", "color": "#e9a23b"}},
			{"type": "board_ramp", "pos": [36, 0, -8], "rot": -90, "params": {"length": 22.0, "height": 16.0, "width": 10.0, "style": "gameboard"}},
			{"type": "board_ramp", "pos": [-4, 0, -52], "rot": 0, "params": {"length": 22.0, "height": 16.0, "width": 10.0, "style": "book", "color": "#3a8a4a"}},
			{"type": "tv_stand", "pos": [102, 0, -8], "rot": -90},
			{"type": "track", "pos": [90.5, 0, 50], "rot": 180, "params": {"length": 30.0, "height": 17.8}},
			{"type": "piano", "pos": [68, 0, -74], "rot": 0},
			{"type": "piano_bench", "pos": [68, 0, -50], "rot": 0},
			{"type": "board_ramp", "pos": [103, 0, -50], "rot": -90, "params": {"length": 20.0, "height": 17.6, "width": 9.0, "style": "book", "color": "#2f6fc0"}},
			{"type": "board_ramp", "pos": [68, 17.4, -46], "rot": 180, "params": {"length": 11.0, "height": 9.6, "width": 10.0, "style": "book", "color": "#7a3fa0"}},
			{"type": "bookcase", "pos": [-71, 0, 78.5], "rot": 180},
			{"type": "armchair", "pos": [22, 0, 49.5], "rot": 180},   # (4.5 further from the wall: its back stood inside the toy chest)
			{"type": "floor_lamp", "pos": [-44, 0, -60], "rot": 0},
			{"type": "radio", "pos": [-84, 0, -44], "rot": 70}, # living_room.radio
			{"type": "big_plant", "pos": [-100, 0, -75], "rot": 0},
			{"type": "big_plant", "pos": [100, 0, 75], "rot": 40},
			{"type": "radiator", "pos": [-10, 0, -82], "rot": 0, "params": {"width": 44.0}},
			{"type": "toy_chest", "pos": [26, 0, 75], "rot": 180},   # (1 off the wall: its lid's back edge was 0.75 inside it, and the chest never slept)
			{"type": "game_stack", "pos": [-28, 0, 62], "rot": 15, "params": {"count": 3}},
			{"type": "game_stack", "pos": [44, 0, 27.5], "rot": -25, "params": {"count": 2, "kind": 1}},   # (clear of the armchair's new place)
			{"type": "brick_tower", "pos": [56, 0, 46], "rot": 10, "params": {"levels": 5}},
			{"type": "brick_tower", "pos": [-30, 0, -70], "rot": -20, "params": {"levels": 4}},
			{"type": "brick", "pos": [64, 0, 58], "rot": 30, "params": {"color": 1}},
			{"type": "brick", "pos": [48, 0, 60], "rot": -50, "params": {"color": 2}},
			{"type": "brick", "pos": [-20, 0, -60], "rot": 70, "params": {"color": 3}},
			{"type": "brick", "pos": [-12, 0, -66], "rot": 10, "params": {"color": 0}},
			{"type": "brick", "pos": [-12, 3.42, -66], "rot": 95, "params": {"color": 4}},
			{"type": "brick_tower", "pos": [-92, 0, 62], "rot": 30, "params": {"levels": 3}},
			{"type": "game_box", "pos": [60, 0, -18], "rot": 40, "params": {"kind": 2}},
			{"type": "cushion", "pos": [-24, 0, 44], "rot": 20, "params": {"color": "#e0735a"}},
			{"type": "cushion", "pos": [-44, 16.0, 12], "rot": 10, "params": {"color": "#f2c14e"}},
			{"type": "remote", "pos": [6, 16.0, 9], "rot": -20}, # clear of the book stack: its big buttons get jumped on (living_room.remote_*)
			{"type": "vase", "pos": [-101, 41.2, 18], "rot": 0},
			{"type": "book_stack", "pos": [8, 16.0, -2], "rot": 10, "params": {"count": 3}},
			{"type": "book_stack", "pos": [-18, 0, 58], "rot": -20, "params": {"count": 4}},
			{"type": "ball", "pos": [52, 0, 66], "rot": 0, "params": {"radius": 6.0}},
			{"type": "block", "pos": [70, 0, 20], "rot": 15, "params": {"size": 7.0, "color": 0}},
			{"type": "block", "pos": [76, 0, 27], "rot": -20, "params": {"size": 6.0, "color": 4}},
			{"type": "block", "pos": [-60, 0, -74], "rot": 30, "params": {"size": 7.0, "color": 5}},
		],
		"toys": [
			{"type": "plane", "pos": [-84, 0, -66], "rot": -90},
			{"type": "plane", "pos": [76, 0, 64], "rot": 90},
			{"type": "plane", "pos": [2, 16.0, -20], "rot": 90},
			{"type": "tank", "pos": [-84, 0, 40], "rot": -90},
			{"type": "tank", "pos": [64, 0, -36], "rot": 90},
			{"type": "tank", "pos": [0, 0, 50], "rot": 0},
			{"type": "racer", "pos": [-40, 0, -74], "rot": -90},
			{"type": "racer", "pos": [52, 0, 74], "rot": 90},
			{"type": "racer", "pos": [20, 0, -50], "rot": 90},
			{"type": "doll", "pos": [-60, 0, -66], "rot": -45},
			{"type": "doll", "pos": [66, 0, 30], "rot": 90},
			{"type": "teddy", "pos": [-44, 16.0, -30], "rot": -90},
			{"type": "teddy", "pos": [-4, 0, 30], "rot": 200},
			{"type": "robot", "pos": [60, 27.0, -62], "rot": 0},
			{"type": "knight", "pos": [-36, 0, 50], "rot": -90},
			{"type": "knight", "pos": [44, 0, -40], "rot": 90},
			{"type": "dino", "pos": [-72, 0, 20], "rot": -90},
			{"type": "dino", "pos": [60, 0, 16], "rot": 90},
			{"type": "monkey", "pos": [99, 18.2, 14], "rot": 90},
			{"type": "monkey", "pos": [-20, 0, -44], "rot": 0},
			{"type": "ninja", "pos": [-62.5, 30.0, -20], "rot": -90},
			{"type": "ninja", "pos": [30, 0, 20], "rot": 90},
			{"type": "pirate", "pos": [56, 18.2, -50], "rot": 180},
		],
		"spawns": [
			{"team": 0, "pos": [-102, 0, 34], "rot": -80},
			{"team": 0, "pos": [-90, 0, 44], "rot": -90},
			{"team": 0, "pos": [-76, 0, 36], "rot": -90},
			{"team": 0, "pos": [-102, 0, -50], "rot": -100},
			{"team": 0, "pos": [-90, 0, -56], "rot": -90},
			{"team": 0, "pos": [-76, 0, -52], "rot": -90},
			{"team": 0, "pos": [-78, 0, 6], "rot": -90},
			{"team": 0, "pos": [-78, 0, -24], "rot": -90},
			{"team": 1, "pos": [104, 0, -42], "rot": 90},
			{"team": 1, "pos": [90, 0, -34], "rot": 90},
			{"team": 1, "pos": [76, 0, -26], "rot": 90},
			{"team": 1, "pos": [72, 0, 6], "rot": 90},
			{"team": 1, "pos": [104, 0, 30], "rot": 90},
			{"team": 1, "pos": [104, 0, 46], "rot": 100},
			{"team": 1, "pos": [78, 0, 42], "rot": 90},
			{"team": 1, "pos": [100, 0, 60], "rot": 120},
		],
		"flags": [
			{"team": 0, "pos": [-89, 0.7, -8]},
			{"team": 1, "pos": [84, 0, -12]},
		],
		"hill": {"pos": [0, 16.3, -8], "radius": 10.0},
		"spectator": [68, 44.5, -79],
	}
