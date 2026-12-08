class_name ToyRegistry
extends RefCounted
## Toy type name -> pawn instance. Toys live in res://src/pawns/toys/<type>.gd,
## so adding a new toy is just adding a file.

const NAMES := {
	"tank": "RC Tank", "plane": "Prop Plane", "racer": "Monster Racer", "doll": "Glam Doll",
	"teddy": "Teddy Bear", "robot": "Wind-up Robot", "dino": "Wind-up Dino",
	"knight": "Knight", "monkey": "Cymbal Monkey", "ninja": "Ninja", "pirate": "Pirate Captain",
}


static func create(type: String) -> Pawn:
	var path := "res://src/pawns/toys/%s.gd" % type
	if not ResourceLoader.exists(path):
		return null
	var script: Script = load(path)
	var toy: Pawn = script.new()
	return toy


static func available() -> Array[String]:
	var out: Array[String] = []
	for t in NAMES.keys():
		if ResourceLoader.exists("res://src/pawns/toys/%s.gd" % t):
			out.append(t)
	return out
