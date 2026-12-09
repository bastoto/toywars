extends RefCounted
## Wall light switches with a pull cord (<room>.light_switch).

const OBJ := "res://src/interact/objects/"


## A wall light switch with a long pull cord a soldier can reach (bedroom / bathroom / kitchen light_switch).
## `wall` = the point on the wall at floor level, `rot` = facing into the room.
static func make(b: Node3D, lid: String, wall: Vector3, rot: float) -> Node3D:
	var root := Node3D.new()
	root.position = wall
	root.rotation.y = rot
	b.add_child(root)
	var plate := Mats.toy(Color(0.96, 0.94, 0.9), 0.4, "satin")
	InteractFx.box(Vector3(4.0, 6.0, 0.6), 0.3, plate, Vector3(0, 40.0, 0.3), root)
	InteractFx.box(Vector3(1.4, 2.4, 0.6), 0.3, Mats.toy(Color(0.9, 0.88, 0.84), 0.3, "gloss"), Vector3(0, 40.0, 0.8), root)
	MeshGen.cylinder(0.12, 35.0, Mats.toy(Color(0.95, 0.92, 0.85), 0.7, "matte"), Vector3(0, 21.5, 1.3), root, -1.0, 5).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var t: Node3D = load(OBJ + "toggle.gd").make(root, lid, "Light switch", Vector3.ZERO, "Pull the cord (light on)", "Pull the cord (light off)")
	t.room_light = true
	t.focus = Vector3(0, 3.8, 1.3)
	t.target_radius = 1.6
	t.knob = Node3D.new()
	t.knob.position = Vector3(0, 3.8, 1.3)
	t.add_child(t.knob)
	MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, -1.0), Vector2(0.6, -0.8), Vector2(0.75, 0.2), Vector2(0.3, 0.9), Vector2(0, 1.0)]), 12, "cord_pull"), Mats.toy(Color(0.95, 0.7, 0.2), 0.3, "gloss"), Vector3.ZERO, t.knob)
	t.knob_dip = Vector3(0, -0.8, 0)
	t.finish()
	return t
