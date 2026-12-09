extends RefCounted
## How dark a room is, from its curtains and light switch (every peer, from replicated states):
##   curtains shut  -> the sunlight is cut: Sun, WindowFill, SunBounce, SunShafts, DustMotes hidden;
##   light off      -> the mood's ceiling lamps off (toggle.gd);
##   both           -> dark (the window probe off, ambient and GI lowered): lamps, screens, fire and
##                     glowing things light the room. Shut with the light on: lit by the ceiling lamp.
## Lights / environment keep their original values in metas, so this can be applied any number of times.

const SUN_NODES := ["Sun", "WindowFill", "SunBounce", "SunShafts", "DustMotes"]


static func refresh(from: Node) -> void:
	var m := Game.match_node
	if m == null or not from.is_inside_tree():
		return
	var interactable_id: String = str(from.get("id"))
	var room := interactable_id.get_slice(".", 0)
	var curtains_open := bool(Interact.get_state(room + ".curtains").get("open", true))
	var ls := Interact.get_state(room + ".light_switch")
	var lamp_on := bool(ls.get("on", false))
	# the room's root (apartment: the room node with meta room_id) or the whole world (single-room maps)
	var root: Node = from
	while root != null and not root.has_meta("room_id") and root != m.world_root:
		root = root.get_parent()
	if root == null:
		root = m.world_root
	var scope: Node = m.world_root
	for nm in SUN_NODES:
		for n in scope.find_children(nm + "*", "", true, false):
			if n is Node3D and _in_room(n as Node3D, root, m):
				(n as Node3D).visible = curtains_open
	# the ambient only drops with the curtains shut (by day the switch is off by default), and only on
	# single-room maps: in the house the environment is shared by every room
	var amb := 1.0
	if not curtains_open:
		amb = 1.0 if lamp_on else 0.85
	if root != m.world_root:
		return
	for we in scope.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (we as WorldEnvironment).environment
		if env == null:
			continue
		if not env.has_meta("ix_amb"):
			env.set_meta("ix_amb", env.ambient_light_energy)
			env.set_meta("ix_gi", env.sdfgi_energy)
			env.set_meta("ix_ssil", env.ssil_intensity)
			env.set_meta("ix_exp", env.tonemap_exposure)
		env.ambient_light_energy = float(env.get_meta("ix_amb")) * amb
		env.sdfgi_energy = float(env.get_meta("ix_gi")) * amb
		env.ssil_intensity = float(env.get_meta("ix_ssil")) * amb
		env.tonemap_exposure = float(env.get_meta("ix_exp")) * lerpf(0.8, 1.0, amb)
	# the reflection probe (interior) carries most of the sunny room's light: off with the curtains shut
	for pr in scope.find_children("ReflectionProbe", "ReflectionProbe", true, false):
		(pr as Node3D).visible = curtains_open
	# dark (shut, light off): a dim cool glow through the curtains keeps the toys readable as silhouettes
	var dark := not curtains_open and not lamp_on
	var fill := scope.get_node_or_null("IxDarkFill") as OmniLight3D
	if dark and fill == null:
		var size: Vector3 = m.info.get("size", Vector3(144, 92, 112))
		fill = OmniLight3D.new()
		fill.name = "IxDarkFill"
		fill.omni_range = maxf(size.x, size.z) * 1.1
		fill.omni_attenuation = 0.35
		fill.light_color = Color(0.62, 0.7, 1.0)
		fill.light_energy = 0.55
		fill.light_specular = 0.2
		fill.shadow_enabled = false
		fill.position = Vector3(0, size.y * 0.75, 0)
		scope.add_child(fill)
	if fill:
		fill.visible = dark


## Single-room maps: everything is "in the room". Apartment: only nodes under this room's root.
static func _in_room(n: Node3D, root: Node, m: Node) -> bool:
	return root == m.world_root or root.is_ancestor_of(n)
