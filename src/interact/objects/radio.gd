extends RefCounted
## The retro radios (kitchen.radio, living_room.radio): a toggle that plays a station from its speaker.
## Kept apart from appliances.gd so a room with only a radio doesn't compile the microwave and washer.

## A retro radio (kitchen.radio, living_room.radio): toggle it and a station plays from its speaker.
static func make(b: Node3D, lid: String, at: Vector3, rot_y: float, track: String) -> Node3D:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = rot_y
	root.set_meta("no_merge", true)
	b.add_child(root)
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	root.add_child(body)
	var case := Mats.toy(Color(0.62, 0.38, 0.22), 0.4, "paint")
	var cream := Mats.toy(Color(0.93, 0.86, 0.7), 0.5, "satin")
	InteractFx.box(Vector3(11.0, 6.6, 4.6), 1.2, case, Vector3(0, 3.3, 0), root)
	PropCatalog.box_col(body, Vector3(11.0, 6.6, 4.6), Vector3(0, 3.3, 0))
	InteractFx.box(Vector3(5.6, 4.6, 0.3), 0.6, cream, Vector3(-2.2, 3.3, 2.35), root)
	for k in 5:
		InteractFx.box(Vector3(4.6, 0.25, 0.2), 0.08, Mats.toy(Color(0.4, 0.26, 0.16), 0.6, "matte"), Vector3(-2.2, 1.6 + k * 0.85, 2.55), root)
	InteractFx.box(Vector3(3.8, 1.2, 0.2), 0.1, Mats.toy(Color(0.95, 0.85, 0.55), 0.3, "gloss"), Vector3(2.8, 5.0, 2.4), root)
	MeshGen.cylinder(0.12, 7.0, Mats.toy(Color(0.8, 0.8, 0.82), 0.2, "metal"), Vector3(4.0, 9.8, -1.2), root).rotation.z = -0.4
	var t: Node3D = load("res://src/interact/objects/toggle.gd").make(root, lid, "Radio", Vector3(2.8, 2.6, 2.4), "Switch on the radio", "Switch off the radio")
	t.music_path = track
	t.snd_on = "radio_tune"
	t.snd_off = "switch_click"
	t.target_radius = 2.4
	t.knob = Node3D.new()
	t.add_child(t.knob)
	var k := MeshGen.rcyl(1.1, 0.8, 0.3, cream, Vector3(0, 0, 0.3), t.knob, 16)
	k.rotation.x = PI * 0.5
	InteractFx.box(Vector3(0.25, 1.2, 0.2), 0.08, case, Vector3(0, 0.4, 0.75), t.knob)
	t.knob_turn = Vector3(0, 0, -PI * 0.6)
	var dial_glow := InteractFx.box(Vector3(3.4, 0.9, 0.1), 0.05, Mats.emissive(Color(1.0, 0.75, 0.35), 0.8), Vector3(0.0, 2.4, 0.05), t)
	dial_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.on_nodes = [dial_glow]
	t.finish()
	return t
