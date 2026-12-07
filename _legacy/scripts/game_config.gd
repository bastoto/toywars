extends Node

const CHARACTER_PATHS: Array[String] = [
	"res://assets/kenney_mini-characters/Models/GLB format/character-male-a.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-male-b.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-male-c.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-male-d.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-male-e.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-male-f.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-female-a.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-female-b.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-female-c.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-female-d.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-female-e.glb",
	"res://assets/kenney_mini-characters/Models/GLB format/character-female-f.glb",
]

const WEAPON_PATHS: Array[String] = [
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-a.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-b.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-c.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-d.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-e.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-f.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-g.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-h.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-i.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-j.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-k.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-l.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-m.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-n.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-o.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-p.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-q.glb",
	"res://assets/kenney_blaster-kit_2.1/Models/GLB format/blaster-r.glb",
]

const MIN_BOTS := 1
const MAX_BOTS := 7

var character_index: int = 0
var weapon_index: int = 0
var bot_count: int = 3

var character_path: String:
	get:
		return CHARACTER_PATHS[character_index]

var weapon_path: String:
	get:
		return WEAPON_PATHS[weapon_index]


func character_label() -> String:
	var p := CHARACTER_PATHS[character_index]
	return p.get_file().get_basename().capitalize().replace("Character ", "").replace("-", " ")


func weapon_label() -> String:
	var p := WEAPON_PATHS[weapon_index]
	return p.get_file().get_basename().capitalize().replace("-", " ")
